"""Exercise ahead-of-time Coalton code through the actual ECL browser backend."""
from pathlib import Path
import shutil
import unittest
from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]


class CoaltonWebTests(unittest.TestCase):
    def test_typed_state_and_native_browser_input(self):
        with sync_playwright() as pw:
            browser = pw.chromium.launch(
                executable_path=shutil.which('chromium-browser') or shutil.which('chromium'),
                args=['--no-sandbox'])
            page = browser.new_page(viewport={'width': 800, 'height': 600})
            errors = []
            page.on('pageerror', lambda error: errors.append(str(error)))
            try:
                page.goto((ROOT / 'build/coalton-web-ecl/index.html').as_uri())
                expect(page.get_by_text('Coalton browser bindings', exact=True)).to_be_visible(timeout=60000)
                expect(page.get_by_text('Native interop ready', exact=True)).to_be_visible()
                expect(page.get_by_text('Count: 0', exact=True)).to_be_visible()
                button = page.get_by_role('button', name='Increment', exact=True)
                box = button.bounding_box()
                page.mouse.click(box['x'] + box['width']/2,
                                 box['y'] + box['height']/2)
                expect(page.get_by_text('Count: 1', exact=True)).to_be_visible()
                # Accessible activation follows the same typed callback path.
                button.evaluate('element => element.click()')
                expect(page.get_by_text('Count: 2', exact=True)).to_be_visible()
                page.set_viewport_size({'width': 420, 'height': 700})
                expect(page.get_by_text('Count: 2', exact=True)).to_be_visible()
                self.assertEqual(errors, [])
                self.assertEqual(page.evaluate('LuiECL.frames.size'), 0)
            finally:
                browser.close()


if __name__ == '__main__':
    unittest.main()
