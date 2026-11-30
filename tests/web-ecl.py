"""Exercise the compiled ECL gallery through real browser events."""
import functools
import http.server
from pathlib import Path
import shutil
import threading
import unittest

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


class ECLWebTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = http.server.ThreadingHTTPServer(
            ("127.0.0.1", 0), functools.partial(
                QuietHandler, directory=ROOT / "build/web-ecl"))
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.playwright = sync_playwright().start()
        cls.browser = cls.playwright.chromium.launch(
            executable_path=shutil.which("chromium-browser") or shutil.which("chromium"),
            args=["--no-sandbox"])

    @classmethod
    def tearDownClass(cls):
        cls.browser.close()
        cls.playwright.stop()
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join()

    def setUp(self):
        self.page = self.browser.new_page(viewport={"width": 1000, "height": 800})
        self.errors = []
        self.page.on("pageerror", lambda error: self.errors.append(str(error)))
        suffix = "?fixture" if "fixture" in self._testMethodName else ""
        self.page.goto(f"http://127.0.0.1:{self.server.server_port}/{suffix}")
        self.page.wait_for_selector("main canvas", timeout=60000)
        name = "Increment" if suffix else "Say hello"
        expect(self.page.get_by_role("button", name=name, exact=True)).to_have_count(1)

    def tearDown(self):
        self.assertEqual(self.page.evaluate("LuiECL.frames.size"), 0)
        self.page.close()
        self.assertEqual(self.errors, [])

    def press(self, name):
        button = self.page.get_by_role("button", name=name, exact=True)
        box = button.bounding_box()
        self.page.mouse.click(box["x"] + box["width"] / 2,
                              box["y"] + box["height"] / 2)
        self.frames()

    def frames(self):
        self.page.evaluate("""() => new Promise(resolve =>
            requestAnimationFrame(() => requestAnimationFrame(resolve)))""")

    def test_compiled_gallery_input_and_resize(self):
        self.assertTrue(self.page.evaluate("typeof jscl === 'undefined'"))
        self.press("Say hello")
        expect(self.page.get_by_text("Hello Common Lisp (1)", exact=True)).to_have_count(1)
        # Assistive technology activation follows the shared :activate path.
        self.page.get_by_role("button", name="Reset", exact=True).evaluate("b => b.click()")
        expect(self.page.get_by_text("Hello Common Lisp (0)", exact=True)).to_have_count(1)
        self.page.set_viewport_size({"width": 760, "height": 600})
        self.frames()
        self.press("Say hello")
        expect(self.page.get_by_text("Hello Common Lisp (1)", exact=True)).to_have_count(1)
        self.assertGreater(self.page.locator("canvas").first.evaluate("c => c.width"), 0)

    def test_fixture_unicode_keyboard_gc_and_unmount(self):
        self.page.mouse.click(80, 12)
        self.page.keyboard.press("Control+Shift+A")
        value = 'café 漢字 😀 "quoted" \\ #.(error "never evaluated")'
        self.page.keyboard.insert_text(value)
        expect(self.page.get_by_text("Value: " + value, exact=True)).to_have_count(1)
        self.page.keyboard.press("Tab")
        self.page.keyboard.press("Space")
        expect(self.page.get_by_text("Count: 1", exact=True)).to_have_count(1)
        self.press("Collect garbage")
        self.page.wait_for_function("window.eclLiveRoots > 0")
        initial_roots = self.page.evaluate("window.eclLiveRoots")
        for _ in range(10):
            self.press("Collect garbage")
            self.press("Increment")
        expect(self.page.get_by_text("Count: 11", exact=True)).to_have_count(1)
        self.assertLessEqual(self.page.evaluate("window.eclLiveRoots"), initial_roots + 2)
        self.page.evaluate("window.eclUnmount()")
        expect(self.page.locator("main canvas")).to_have_count(0)
        # Only the fixture's explicit JavaScript test hook remains rooted.
        self.assertEqual(self.page.evaluate("window.eclRemainingRoots"), 1)
        self.page.wait_for_timeout(1100)

    def test_canvas_recording_replays_pixels_and_rejects_backdrops(self):
        self.assertTrue(self.page.evaluate("""() => {
          for (const scale of [1, 1.5, 2]) {
            const canvas = document.createElement('canvas');
            canvas.width = 120 * scale; canvas.height = 80 * scale;
            const context = canvas.getContext('2d');
            const graphics = LuiECL.canvasRecorder(context);
            const reset = () => {
              canvas.width = canvas.width;
              context.scale(scale, scale); context.save();
            };
            reset();
            LuiECL.canvasBegin(graphics);
            LuiECL.canvasClip(graphics, .3, .7, 112.4, 74.6);
            LuiECL.canvasSurface(graphics, 2, 3, 90, 50, 8, '#234567', .7, null);
            LuiECL.canvasText(graphics, '16px sans-serif', 'café 漢字', 5, 30, '#fff');
            const commands = LuiECL.canvasEnd(graphics);
            const expected = context.getImageData(0, 0, canvas.width, canvas.height).data;
            reset();
            LuiECL.canvasReplay(graphics, commands);
            const actual = context.getImageData(0, 0, canvas.width, canvas.height).data;
            if (!actual.every((value, index) => value === expected[index])) return false;
            LuiECL.canvasBegin(graphics);
            graphics.drawImage(document.createElement('canvas'), 0, 0);
            if (LuiECL.canvasEnd(graphics) !== null) return false;
          }
          return true;
        }"""))

    def test_canvas_primitives_match_direct_pixels(self):
        """Bridge primitives retain clip, stroke, alpha, text and DPI semantics."""
        self.assertTrue(self.page.evaluate("""() => {
          for (const scale of [1, 1.5, 2]) {
            const canvases = [0, 1].map(() => {
              const c = document.createElement('canvas');
              c.width = 160 * scale; c.height = 120 * scale; return c;
            });
            for (let i = 0; i < 2; i++) {
              const g = canvases[i].getContext('2d');
              g.scale(scale, scale); g.save();
              if (i === 0) {
                g.restore(); g.save(); g.beginPath();
                g.roundRect(3.25, 2.5, 140.5, 100.75, 0); g.clip();
                g.globalAlpha = 0.6; g.fillStyle = '#d24682';
                g.beginPath(); g.roundRect(0, 0, 80, 60, 7); g.fill();
                g.globalAlpha = 0.8; g.strokeStyle = '#2858b4';
                g.lineWidth = 3;
                g.beginPath(); g.roundRect(31.5, 21.5, 87, 47, 6.5);
                g.stroke();
                g.globalAlpha = 1; g.fillStyle = '#339944';
                g.fillRect(80, 0, 40, 20);
                g.globalAlpha = 1; g.font = '16px sans-serif';
                g.fillStyle = '#111111'; g.fillText('café 漢字 😀', 5, 90);
              } else {
                LuiECL.canvasClip(g, 3.25, 2.5, 140.5, 100.75);
                LuiECL.canvasSurface(g, 0, 0, 80, 60, 7, '#d24682', 0.6, null);
                LuiECL.canvasSurface(g, 30, 20, 90, 50, 8, '#2858b4', 0.8, 3);
                LuiECL.canvasSurface(g, 80, 0, 40, 20, 0, '#339944', 1, null);
                LuiECL.canvasText(g, '16px sans-serif', 'café 漢字 😀', 5, 90,
                                  '#111111');
              }
              g.restore();
            }
            const data = canvases.map(c => c.getContext('2d')
              .getImageData(0, 0, c.width, c.height).data);
            if (!data[0].every((v, i) => v === data[1][i])) return false;
          }
          return true;
        }"""))


if __name__ == "__main__":
    unittest.main()
