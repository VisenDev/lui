"""Keep every example on documented LUI APIs and external package symbols."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from lisp_source import children, form_at, skip_space


def forms(source):
    cursor = 0
    while (cursor := skip_space(source, cursor)) < len(source):
        form = form_at(source, cursor)
        yield form
        cursor = form.end


def atoms(source, form):
    text = form.text(source)
    if text.startswith('('):
        for child in children(source, form):
            yield from atoms(source, child)
    elif text.startswith(('#+', '#-')):
        feature = form_at(source, form.start + 2)
        yield from atoms(source, form_at(source, feature.end))
    elif text.startswith(("#'", ',@', '#(')):
        offset = 1 if text.startswith('#(') else 2
        yield from atoms(source, form_at(source, form.start + offset))
    elif text.startswith(("'", '`', ',')):
        yield from atoms(source, form_at(source, form.start + 1))
    elif not text.startswith(('"', '#\\')):
        yield form


def public_api():
    source = (ROOT / 'scripts/docs-data.lisp').read_text()
    for form in forms(source):
        parts = list(children(source, form))
        if len(parts) > 2 and parts[1].text(source) == '*public-api*':
            table = form_at(source, parts[2].start + 1)
            result = {}
            for row in children(source, table):
                values = [item.text(source).strip('"').lower()
                          for item in children(source, row)]
                result[values[0]] = set(values[1:])
            return result
    raise AssertionError('Missing public API table')


def declarations(paths):
    packages = {}
    for path in paths:
        source = path.read_text()
        for form in forms(source):
            parts = list(children(source, form))
            head = parts[0].text(source).lower().split(':')[-1]
            exports = []
            if head == 'defenum':
                clauses = {next(children(source, part)).text(source).lower(): part
                           for part in parts[2:]}
                if ':package' not in clauses:
                    continue
                exports.append(parts[1].text(source))
                for member in list(children(source, clauses[':members']))[1:]:
                    if member.text(source).startswith('('):
                        member = next(children(source, member))
                    exports.append(member.text(source))
                parts = list(children(source, clauses[':package']))
            elif head != 'defpackage':
                continue
            name = parts[1].text(source).removeprefix('#:').strip('"').lower()
            options = {}
            for option in parts[2:]:
                items = [item.text(source).removeprefix('#:').lower()
                         for item in children(source, option)]
                options.setdefault(items[0], []).extend(items[1:])
            options.setdefault(':export', []).extend(name.removeprefix('#:').lower() for name in exports)
            packages[name] = options
    return packages


def violations(source, public):
    for form in forms(source):
        for atom in atoms(source, form):
            token = atom.text(source).lower()
            match = re.fullmatch(r'([^:#]+)(::?)(.+)', token)
            if not match:
                continue
            package, separator, symbol = match.groups()
            if separator == '::' or (
                    package.startswith(('lui', '%lui')) and
                    symbol not in public.get(package, set())):
                line = source.count('\n', 0, atom.start) + 1
                yield f'{line}: non-public reference {token}'


def main():
    paths = sorted((ROOT / 'examples').rglob('*.lisp'))
    public = public_api()
    modules = declarations((ROOT / 'modules').glob('*/01-package.lisp'))
    assert set(modules['lui.key'][':export']) == public['lui.key']
    assert set(modules['lui.toolkit'][':export']) == public['lui.toolkit']
    # Shared protocol symbols are documented under their application reexports.
    shared = set(modules['lui.protocols'][':export'])
    reexports = shared & set(modules['lui'][':export']) & public['lui']
    public['lui.protocols'].update(reexports)
    for package, options in modules.items():
        for nickname in options.get(':nicknames', []):
            public[nickname] = public[package]
    examples = declarations(paths)
    for package, options in examples.items():
        assert options.get(':use') == ['cl'], (package, 'must only use CL')
        public[package] = set(options.get(':export', []))
    failures = []
    for path in paths:
        source = path.read_text()
        failures.extend(f'{path.relative_to(ROOT)}:{item}'
                        for item in violations(source, public))
        for form in forms(source):
            if not form.text(source).lower().startswith('(defpackage '):
                continue
            for option in list(children(source, form))[2:]:
                items = [item.text(source).removeprefix('#:').lower()
                         for item in children(source, option)]
                if items[0] in (':import-from', ':shadowing-import-from'):
                    assert set(items[2:]) <= public.get(items[1], set()), items
    assert list(violations('(lui::hidden)', public))
    assert list(violations('(lui:%paint-frame)', public))
    assert list(violations('(lui.backend:terminal-cell-style)', public))
    assert not list(violations('(lui:button "::") ; lui::hidden\n', public))
    if failures:
        raise SystemExit('\n'.join(failures))
    print(f'Public API audit passed for all {len(paths)} example Lisp files.')


if __name__ == '__main__':
    main()
