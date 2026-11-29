"""Run a browser backend with no immediate or retained module compiled in."""
import functools
import http.server
from pathlib import Path
import shutil
import threading

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def main():
    server = http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), functools.partial(QuietHandler, directory=ROOT))
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        with sync_playwright() as playwright:
            browser = playwright.chromium.launch(
                executable_path=shutil.which("chromium"), args=["--no-sandbox"])
            try:
                page = browser.new_page()
                errors = []
                page.on("pageerror", lambda error: errors.append(str(error)))
                page.goto(f"http://127.0.0.1:{server.server_port}/build/backend-web-ecl/index.html")
                page.wait_for_function("window.rawReady === true")
                canvas = page.locator("canvas")
                pixel = canvas.evaluate("""c => Array.from(
                    c.getContext('2d').getImageData(5,5,1,1).data)""")
                assert pixel == [255, 0, 0, 255]
                canvas.click(position={"x": 10, "y": 10})
                page.wait_for_function("window.rawLastEvent === 'RELEASE'")
                canvas.press("Control+ArrowLeft")
                page.wait_for_function(
                    "window.rawLastEvent === 'KEY' && window.rawModifiers === 2")
                assert errors == [], errors
            finally:
                browser.close()
    finally:
        server.shutdown()
        server.server_close()
        thread.join()
    print("Independent browser backend painted and routed pointer input.")


if __name__ == "__main__":
    main()
