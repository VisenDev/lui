"""Package the Emscripten single-file loader into a standalone HTML page."""
from pathlib import Path
import re
import argparse
import html as html_module

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--javascript", default="build/web-ecl/lui.js")
parser.add_argument("--output", default="build/web-ecl/index.html")
parser.add_argument("--title", default="LUI — ECL / WebAssembly")
args = parser.parse_args()
template = (ROOT / "examples/web-ecl.html").read_text()
javascript = (ROOT / args.javascript).read_text()
# HTML recognizes closing script tags even inside JavaScript string literals.
javascript = re.sub(r"</script", lambda match: r"<\/" + match[0][2:],
                    javascript, flags=re.IGNORECASE)
html, count = re.subn(
    r'<script src="\.\./build/web-ecl/lui\.js"\s+onerror="[^"]*"></script>',
    lambda match: "<script>\n" + javascript + "\n</script>", template)
if count != 1:
    raise SystemExit("Expected exactly one ECL loader script in the HTML template")
html = re.sub(r"<title>.*?</title>",
              lambda match: "<title>" + html_module.escape(args.title) + "</title>", html)
if Path(args.output).name in ('docs.html', 'daw.html'):
    href, label = ('daw.html', 'Open Pocket Studio demo') if Path(args.output).name == 'docs.html' else ('index.html', 'LUI documentation')
    navigation = (
        '<nav aria-label="Related pages" style="position:fixed;bottom:8px;right:12px;'
        'z-index:1000;font:13px system-ui;background:#fff;border:1px solid #999;'
        'border-radius:5px;padding:7px 10px">'
        f'<a href="{href}" style="color:#174f85">{label}</a></nav>')
    html = html.replace('</html>', navigation + '\n</html>')
(ROOT / args.output).write_text(html)
