"""Summarize SB-COVER expression/branch coverage and explicitly list uninstrumented modules."""
from html.parser import HTMLParser
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]


class CoverageTable(HTMLParser):
    def __init__(self):
        super().__init__()
        self.rows = []
        self.row = []
        self.cell = None

    def handle_starttag(self, tag, attrs):
        if tag == 'tr':
            self.row = []
        elif tag == 'td':
            self.cell = ''

    def handle_data(self, data):
        if self.cell is not None:
            self.cell += data

    def handle_endtag(self, tag):
        if tag == 'td':
            self.row.append(self.cell.strip())
            self.cell = None
        elif tag == 'tr':
            self.rows.append(self.row)


def main():
    report = ROOT / 'build/coverage'
    parser = CoverageTable()
    parser.feed((report / 'cover-index.html').read_text())
    directory = None
    files = {}
    for row in parser.rows:
        if len(row) == 1 and '/modules/' in row[0]:
            directory = Path(row[0])
        elif len(row) == 7 and directory and row[0].endswith('.lisp'):
            path = str((directory / row[0]).relative_to(ROOT))
            files[path] = dict(expressions_hit=int(row[1]), expressions_total=int(row[2]),
                               branches_hit=int(row[4]), branches_total=int(row[5]))
    if not files:
        raise SystemExit('No instrumented module coverage found; refusing an empty report.')
    totals = {key: sum(row[key] for row in files.values()) for key in next(iter(files.values()))}
    absent = sorted(str(path.relative_to(ROOT)) for path in (ROOT / 'modules').glob('*/*.lisp')
                    if str(path.relative_to(ROOT)) not in files)
    data = dict(metric='SB-COVER expressions and branch outcomes, not physical lines',
                scope='Instrumented regression tests and seeded fuzzing; load-time hits reset',
                totals=totals, files=files, uninstrumented_modules=absent)
    (report / 'summary.json').write_text(json.dumps(data, indent=2) + '\n')
    for name in ('expressions', 'branches'):
        hit, total = totals[name + '_hit'], totals[name + '_total']
        print(f'{name}: {hit}/{total} ({100 * hit / total:.2f}%)')
    print(f'{len(files)} instrumented module files; {len(absent)} uninstrumented (listed in summary.json).')
    print('Coverage details: build/coverage/cover-index.html')


if __name__ == '__main__':
    main()
