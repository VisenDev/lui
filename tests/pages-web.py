"""Check published Pages links under a project prefix and start every app."""

from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import tempfile
import threading
import unittest

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]


class PagesTests(unittest.TestCase):
    def test_project_links(self):
        with tempfile.TemporaryDirectory() as directory:
            Path(directory, "lui").symlink_to(ROOT / "docs", target_is_directory=True)
            handler = partial(SimpleHTTPRequestHandler, directory=directory)
            server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                with sync_playwright() as pw:
                    browser = pw.chromium.launch(
                        executable_path=shutil.which("chromium-browser") or shutil.which("chromium"),
                        args=["--no-sandbox"])
                    page = browser.new_page()
                    errors = []
                    page.on("pageerror", lambda error: errors.append(str(error)))
                    base = f"http://127.0.0.1:{server.server_port}/lui/"
                    for path, title in (("demo", "Widget demo"), ("docs", "Documentation"),
                                        ("daw", "Pocket Studio"), ("segment-designer", "Segment Studio")):
                        page.goto(base)
                        expect(page.locator("canvas")).to_have_count(0)
                        link = page.get_by_role("link", name=title)
                        expect(link).to_have_attribute("href", path + "/")
                        link.click()
                        expect(page).to_have_url(base + path + "/")
                        expect(page.locator("main canvas")).to_be_visible(timeout=60000)
                        expect(page.locator("#loading")).to_have_count(0, timeout=60000)
                        expect(page.get_by_role("navigation", name="Related pages")).to_have_count(0)
                    page.goto(base)
                    page.set_viewport_size({"width": 320, "height": 640})
                    self.assertTrue(page.evaluate(
                        "document.documentElement.scrollWidth <= innerWidth"))
                    self.assertEqual(errors, [])
                    browser.close()
            finally:
                server.shutdown()
                server.server_close()
                thread.join()


if __name__ == "__main__":
    unittest.main()
