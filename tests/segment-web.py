"""Exercise Segment Studio editing and file pickers in the compiled browser app."""
from pathlib import Path
import shutil
import unittest

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]


class SegmentWebTests(unittest.TestCase):
    def setUp(self):
        self.runtime = sync_playwright().start()
        self.browser = self.runtime.chromium.launch(
            executable_path=shutil.which("chromium-browser") or shutil.which("chromium"),
            args=["--no-sandbox"])
        self.page = self.browser.new_page(viewport={"width": 1180, "height": 900})
        self.errors = []
        self.page.on("pageerror", lambda error: self.errors.append(str(error)))
        self.page.on("console", lambda message: self.errors.append(message.text)
                     if "LUI browser callback:" in message.text else None)
        self.page.goto((ROOT / "build/segment.html").as_uri())
        expect(self.page.get_by_text("SEGMENT STUDIO", exact=True)).to_be_visible(timeout=60000)

    def tearDown(self):
        self.browser.close()
        self.runtime.stop()
        self.assertEqual(self.errors, [])

    def click(self, name):
        self.page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")
        button = self.page.get_by_role("button", name=name, exact=True)
        expect(button).to_be_visible()
        box = button.bounding_box()
        self.page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)

    def download(self, name):
        with self.page.expect_download() as pending:
            self.click(name)
        download = pending.value
        self.assertIsNone(download.failure())
        return download.suggested_filename, Path(download.path()).read_bytes()

    def upload(self, content, filename="design.lisp"):
        with self.page.expect_file_chooser() as pending:
            self.click("Open…")
        pending.value.set_files({"name": filename, "mimeType": "text/plain", "buffer": content})

    def test_edit_save_open_export(self):
        expect(self.page.get_by_role("textbox", name="Project file path")).to_have_count(0)
        name, original = self.download("Save")
        self.assertEqual(name, "segment-design.lisp")
        self.assertIn(b":VERSION 1", original.upper())
        self.click("Clear")
        expect(self.page.get_by_text("0 points", exact=True)).to_be_visible()
        self.click("Undo")
        expect(self.page.get_by_text("2 points", exact=True)).to_be_visible()
        self.click("Redo")
        expect(self.page.get_by_text("0 points", exact=True)).to_be_visible()
        _, changed = self.download("Save")
        self.assertNotEqual(original, changed)
        self.upload(original, "restored.lisp")
        expect(self.page.get_by_text("restored.lisp", exact=True)).to_be_visible()
        expect(self.page.get_by_text("2 points", exact=True)).to_be_visible()
        name, restored = self.download("Save As…")
        self.assertEqual(name, "restored.lisp")
        self.assertEqual(restored, original)
        name, svg = self.download("Export print sheet…")
        self.assertEqual(name, "restored-test-sheet.svg")
        self.assertIn(b"<svg", svg)
        self.assertIn(b"<polyline", svg)
        expect(self.page.get_by_text("restored.lisp", exact=True)).to_be_visible()

    def test_rejected_and_canceled_uploads_preserve_design(self):
        _, original = self.download("Save")
        self.upload(b'#.(error "must not execute")')
        expect(self.page.get_by_text("Load failed:", exact=False)).to_be_visible()
        _, unchanged = self.download("Save")
        self.assertEqual(original, unchanged)
        with self.page.expect_file_chooser():
            self.click("Open…")
        self.page.locator('input[type="file"]').dispatch_event("cancel")
        expect(self.page.get_by_role("button", name="Open…", exact=True)).to_be_enabled()
        _, unchanged = self.download("Save")
        self.assertEqual(original, unchanged)

    def test_mobile_layout(self):
        self.page.set_viewport_size({"width": 320, "height": 700})
        expect(self.page.get_by_role("button", name="Save As…", exact=True)).to_be_visible()
        self.assertTrue(self.page.evaluate("document.documentElement.scrollWidth <= innerWidth"))
        for name in ("Open…", "Save", "Save As…", "Export print sheet…"):
            box = self.page.get_by_role("button", name=name, exact=True).bounding_box()
            self.assertGreaterEqual(box["x"], 0)
            self.assertLessEqual(box["x"] + box["width"], 320)


if __name__ == "__main__":
    unittest.main(verbosity=2)
