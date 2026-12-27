"""Exercise the standalone browser DAW with canvas input and real Web Audio."""
from pathlib import Path
import io
import math
import re
import shutil
import unittest
import wave

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]
PROJECT = b'''(:LUI-DAW 2 120 4 0.6
 (("Browser tone" :SINE 0.8 NIL NIL 0.0 20000.0 0.0 0.0 ((69 0 1 100)))))'''


class DawWebTests(unittest.TestCase):
    def setUp(self):
        self.runtime = sync_playwright().start()
        self.browser = self.runtime.chromium.launch(
            executable_path=shutil.which('chromium-browser') or shutil.which('chromium'),
            args=['--no-sandbox'])
        self.page = self.browser.new_page(viewport={'width': 1440, 'height': 1000})
        self.errors = []
        self.page.on('pageerror', lambda error: self.errors.append(str(error)))
        self.page.on('console', lambda message: self.errors.append(message.text)
                     if 'LUI browser callback:' in message.text else None)
        self.page.goto((ROOT / 'build/daw.html').as_uri())
        expect(self.page.get_by_role('button', name='Play', exact=True)).to_be_visible(timeout=30000)

    def tearDown(self):
        self.browser.close()
        self.runtime.stop()
        self.assertEqual(self.errors, [])

    def click(self, name):
        self.page.evaluate('() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))')
        button = self.page.get_by_role('button', name=name, exact=True)
        routes = {
            'New': ['File'], 'Open…': ['File'], 'Save': ['File'], 'Save As…': ['File'],
            'Export WAV…': ['File', 'Export'],
            'Instrument track': ['Track', 'Add track'], 'Drum track': ['Track', 'Add track'],
            'Undo': ['Edit'], 'Redo': ['Edit'],
        }
        if not button.is_visible():
            for menu in routes.get(name, []):
                if not self.page.get_by_role('button', name=menu, exact=True).get_attribute('aria-expanded') == 'true':
                    self.click(menu)
        expect(button).to_be_visible()
        # Accessibility mirrors sit underneath the canvas; click physical geometry.
        box = button.bounding_box()
        x, y = box['x'] + box['width'] / 2, box['y'] + box['height'] / 2
        if button.get_attribute('aria-haspopup') == 'menu':
            self.page.mouse.move(x, y)
            self.page.evaluate('() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))')
            if button.get_attribute('aria-expanded') == 'true':
                return
        self.page.mouse.click(x, y)

    def upload(self, content, filename='browser.lisp'):
        with self.page.expect_file_chooser() as choice:
            self.click('Open…')
        choice.value.set_files({'name': filename, 'mimeType': 'text/plain', 'buffer': content})

    def download(self, name):
        with self.page.expect_download(timeout=60000) as event:
            self.click(name)
        download = event.value
        self.assertIsNone(download.failure())
        return Path(download.path()).read_bytes()

    def test_default_playback_pause_and_resume(self):
        expect(self.page.get_by_role('button', name='Record MIDI', exact=True)).to_be_disabled()
        expect(self.page.get_by_role('button', name='Export MP3…', exact=True)).to_have_count(0)
        self.page.evaluate("""() => {
            window.firstAudioDelay = null;
            document.addEventListener('pointerup', () => window.playReleased = performance.now(),
                                      {capture: true});
            const queue = DawWeb.queue;
            DawWeb.queue = (id, samples) => {
                if (firstAudioDelay === null) firstAudioDelay = performance.now() - playReleased;
                return queue(id, samples);
            };
        }""")
        self.click('Play')
        self.page.wait_for_function('DawWeb.snapshot().blocks > 12' , timeout=60000)
        self.assertLess(self.page.evaluate('firstAudioDelay'), 750)
        before = self.page.evaluate('DawWeb.snapshot()')
        self.assertEqual(before['state'], 'running')
        self.assertGreater(before['peak'], 0.01)
        self.page.wait_for_function('(n) => DawWeb.snapshot().blocks > n + 8', arg=before['blocks'])
        self.click('Pause')
        self.page.wait_for_function('DawWeb.snapshot().players === 0')
        self.click('Play')
        self.page.wait_for_function('DawWeb.snapshot().players === 1', timeout=60000)
        self.click('Stop')
        self.page.wait_for_function('DawWeb.snapshot().players === 0')
        # Exercise the full startup song's allocating export path as well.
        with wave.open(io.BytesIO(self.download('Export WAV…'))) as wav:
            self.assertEqual(wav.getnframes(), 1568000)
            self.assertEqual(wav.getframerate(), 44100)

    def test_piano_roll_auditions(self):
        self.upload(PROJECT)
        expect(self.page.get_by_role('button', name='Browser tone', exact=True)).to_be_visible()
        self.page.evaluate("""() => {
            window.auditions = {};
            const queue = DawWeb.queue;
            DawWeb.queue = (id, samples) => {
                (auditions[id] ??= []).push(...samples);
                return queue(id, samples);
            };
        }""")
        # Resolve canvas geometry so menu/toolbar spacing can evolve independently.
        toolbar = self.page.get_by_role('button', name='Draw', exact=True).bounding_box()
        surface = self.page.locator('canvas').bounding_box()
        # The custom-painted roll has no DOM control: its fixed 330px canvas follows the toolbar.
        box = {'x': surface['x'] + 8, 'y': toolbar['y'] + toolbar['height'] + 4,
               'width': surface['width'] - 16, 'height': 330}
        row = (box['height'] - 26) / 24
        x = box['x'] + 58 + (box['width'] - 58) * 2 / 8
        y = box['y'] + 26 + 11.5 * row
        self.page.mouse.click(box['x'] + 20, y)  # C4 key: audition only.
        self.page.wait_for_function('Object.keys(auditions).length === 1')
        self.page.wait_for_function('DawWeb.snapshot().players === 0')
        self.click('Edit')
        expect(self.page.get_by_role('button', name='Undo', exact=True)).to_be_disabled()
        self.page.keyboard.press('Escape')
        self.page.mouse.click(x, y)
        self.page.wait_for_function('Object.keys(auditions).length === 2')
        self.page.wait_for_function('DawWeb.snapshot().players === 0')
        self.page.mouse.move(x, y)
        self.page.mouse.down()
        self.page.mouse.move(x, y - 2 * row)
        self.page.wait_for_function('Object.keys(auditions).length === 3')
        self.page.mouse.move(x + 10, y - 2 * row)
        self.page.mouse.up()
        self.page.wait_for_function('DawWeb.snapshot().players === 0')
        sounds = self.page.evaluate('Object.values(auditions)')
        self.assertEqual(len(sounds), 3)  # Same-pitch motion/release must not retrigger.
        for samples, pitch in zip(sounds, [60, 60, 62]):
            crossings = [i - samples[i] / (samples[i + 1] - samples[i])
                         for i in range(len(samples) - 1)
                         if samples[i] < 0 <= samples[i + 1]]
            frequency = (len(crossings) - 1) * 22050 / (crossings[-1] - crossings[0])
            self.assertAlmostEqual(frequency, 440 * math.pow(2, (pitch - 69) / 12), delta=1)
        expect(self.page.get_by_role('button', name='Play', exact=True)).to_be_visible()
        expect(self.page.get_by_text('Bar 1 / Beat 1.00', exact=True)).to_be_visible()

    def test_project_roundtrip_wav_and_invalid_upload(self):
        self.upload(PROJECT)
        expect(self.page.get_by_role('button', name='Browser tone', exact=True)).to_be_visible()
        saved = self.download('Save')
        self.assertIn(b':LUI-DAW', saved.upper())
        self.assertIn(b'Browser tone', saved)
        data = self.download('Export WAV…')
        with wave.open(io.BytesIO(data)) as wav:
            self.assertEqual((wav.getnchannels(), wav.getsampwidth()), (1, 2))
            self.assertEqual(wav.getframerate(), 44100)
            self.assertEqual(wav.getnframes(), 88200)
            self.assertNotEqual(set(wav.readframes(44100)), {0})
        self.upload(b'#.(error "must not evaluate")', 'invalid.lisp')
        expect(self.page.get_by_role('button', name='Browser tone', exact=True)).to_be_visible()
        expect(self.page.get_by_text(re.compile('Cannot evaluate the form|READ-EVAL|read-eval|read-time'))).to_be_visible()
        # A canceled picker releases the pending callback and permits another open.
        with self.page.expect_file_chooser():
            self.click('Open…')
        self.page.locator('input[type=file]').dispatch_event('cancel')
        self.page.wait_for_function("!document.querySelector('input[type=file]')")
        self.upload(saved, 'roundtrip.lisp')
        expect(self.page.get_by_text('Project loaded.', exact=True)).to_be_visible()
        expect(self.page.get_by_role('button', name='Browser tone', exact=True)).to_be_visible()

    def test_edit_undo_and_mobile_layout(self):
        self.upload(PROJECT)
        expect(self.page.get_by_role('button', name='Browser tone', exact=True)).to_be_visible()
        self.click('Instrument track')
        self.click('Edit')
        expect(self.page.get_by_role('button', name='Undo', exact=True)).to_be_enabled()
        self.click('Undo')
        self.click('Edit')
        expect(self.page.get_by_role('button', name='Redo', exact=True)).to_be_enabled()
        self.page.keyboard.press('Escape')
        self.page.set_viewport_size({'width': 390, 'height': 844})
        expect(self.page.get_by_role('button', name='Play', exact=True)).to_be_visible()
        self.assertLessEqual(self.page.evaluate('document.documentElement.scrollWidth'), 390)
        expect(self.page.get_by_role('navigation', name='Related pages')).to_have_count(0)
        self.page.screenshot(path=str(ROOT / 'build/daw-mobile.png'), full_page=True)


if __name__ == '__main__':
    unittest.main(verbosity=2)
