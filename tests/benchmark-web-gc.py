"""Compare supplied browser builds without including GC stress hooks or pacing in frame timings."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import shutil
import statistics
import wave

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]
INSTRUMENT = """(() => {
  const raf = requestAnimationFrame.bind(window);
  const transform = CanvasRenderingContext2D.prototype.setTransform;
  let painted = false, run = null, sequence = 0;
  CanvasRenderingContext2D.prototype.setTransform = function(...args) {
    if (this.canvas.closest('main')) painted = true;
    return transform.apply(this, args);
  };
  window.requestAnimationFrame = callback => raf(time => {
    painted = false;
    const start = performance.now();
    callback(time);
    if (run && painted && (!run.width || innerWidth === run.width)) {
      document.querySelector('main').getBoundingClientRect();
      const ms = performance.now() - start;
      if (run.warmup-- <= 0) run.samples.push(ms);
      if (run.samples.length === run.count) {
        const done = run; run = null; done.resolve(done.samples);
      } else run.wake();
    }
  });
  window.armFrame = width => {
    window.pendingFrame = new Promise(resolve => {
      run = {count:1, warmup:0, samples:[], resolve, width};
    });
  };
  window.measureDrag = (count, warmup, cx, cy) => new Promise(resolve => {
    sequence = 0;
    const canvas = document.querySelector('main canvas');
    const wake = () => {
      const t = sequence++ * Math.PI / 20;
      canvas.dispatchEvent(new PointerEvent('pointermove', {
        clientX:cx + 65 * Math.sin(t), clientY:cy + 40 * Math.cos(t),
        pointerId:1, pointerType:'mouse', isPrimary:true, button:-1, buttons:1, bubbles:true
      }));
    };
    run = {count, warmup, samples:[], resolve, wake}; wake();
  });
})();"""


def settle(page):
    page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")


def click(page, name):
    settle(page)
    button = page.get_by_role("button", name=name, exact=True)
    expect(button).to_be_visible()
    box = button.bounding_box()
    page.mouse.move(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
    settle(page)
    if button.get_attribute("aria-haspopup") == "menu" and button.get_attribute("aria-expanded") == "true":
        return
    page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)


def new_page(browser, filename, viewport):
    page = browser.new_page(viewport=viewport, device_scale_factor=1)
    page.set_default_timeout(180000)
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("console", lambda message: errors.append(message.text)
            if "LUI browser callback:" in message.text else None)
    page.add_init_script(INSTRUMENT)
    page.goto((ROOT / filename).resolve().as_uri())
    expect(page.locator("#loading")).to_have_count(0, timeout=180000)
    assert page.evaluate("typeof Module._lui_gc_stress_enable === 'undefined'"), "Do not benchmark forced GC"
    return page, errors


def result(page, samples, errors, filename):
    assert not errors, errors
    ordered = sorted(samples)
    return {"samples_ms": samples, "mean_ms": statistics.mean(samples),
            "median_ms": statistics.median(samples), "p95_ms": ordered[int(.95 * (len(ordered) - 1))],
            "wasm_memory_bytes": page.evaluate("HEAPU8.byteLength"),
            "html_bytes": (ROOT / filename).stat().st_size, "viewport": page.viewport_size}


def segment(browser, filename, args):
    page, errors = new_page(browser, filename, {"width": 1180, "height": 1100})
    try:
        help_text = page.get_by_text(
            "Gold handle: drag an existing point. Elsewhere, click to extend. Freehand replaces the line.", exact=True)
        box = help_text.bounding_box()
        cx, cy = box["x"] + box["width"] / 2, box["y"] - 8 - 130
        page.mouse.click(cx, cy)
        expect(page.get_by_text("3 points", exact=True)).to_be_visible()
        def save():
            with page.expect_download() as pending:
                click(page, "Save")
            return Path(pending.value.path()).read_bytes()
        before = save()
        click(page, "Move line")
        page.mouse.move(cx, cy)
        page.mouse.down()
        samples = page.evaluate("([n,w,x,y]) => measureDrag(n,w,x,y)", [args.frames, args.warmup, cx, cy])
        page.mouse.up()
        assert save() != before, "The timed pointer events did not move the path"
        return result(page, samples, errors, filename)
    finally:
        page.close()


def reflow(browser, filename, args):
    page, errors = new_page(browser, filename, {"width": 900, "height": 700})
    try:
        expect(page.get_by_text("Toolkit: Qt", exact=True)).to_be_visible()
        page.get_by_role("button", name="Layout", exact=True).evaluate("button => button.click()")
        settle(page)
        samples = []
        for i in range(args.warmup + args.frames):
            width = 900 + ((i + 1) * 37) % 241
            page.evaluate("width => armFrame(width)", width)
            page.set_viewport_size({"width": width, "height": 700})
            ms = page.evaluate("pendingFrame")[0]
            if i >= args.warmup:
                samples.append(ms)
        return result(page, samples, errors, filename)
    finally:
        page.close()


def export_wav(browser, filename, args):
    page, errors = new_page(browser, filename, {"width": 1440, "height": 1000})
    try:
        page.evaluate("""() => {
          window.exportTimes = [];
          document.addEventListener('pointerup', () => window.exportStart = performance.now(), true);
          const operation = LuiFiles.operation;
          LuiFiles.operation = (code, value, text) => {
            if (code === 6 && text.endsWith('.wav')) {
              exportTimes.push(performance.now() - exportStart);
              window.lastExportPath = text;
            }
            return operation(code, value, text);
          };
        }""")
        hashes = []
        for _ in range(args.exports + 1):
            click(page, "File")
            click(page, "Export")
            with page.expect_download(timeout=180000) as pending:
                click(page, "Export WAV…")
            download = pending.value
            assert download.failure() is None
            data = Path(download.path()).read_bytes()
            with wave.open(io.BytesIO(data)) as wav:
                assert wav.getnframes() == 1568000 and wav.getframerate() == 44100
            hashes.append(hashlib.sha256(data).hexdigest())
            # Each timed export starts with no existing output, avoiding the
            # overwrite-confirmation dialog in this isolated browser filesystem.
            page.evaluate("FS.unlink(lastExportPath)")
        samples = page.evaluate("exportTimes.slice(1)")
        assert len(samples) == args.exports
        measured = result(page, samples, errors, filename)
        measured["wav_sha256"] = hashes
        return measured
    finally:
        page.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", required=True, type=Path,
                        help="JSON mapping build labels to segment, gallery and daw HTML paths")
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--frames", type=int, default=180)
    parser.add_argument("--warmup", type=int, default=30)
    parser.add_argument("--rounds", type=int, default=3)
    parser.add_argument("--exports", type=int, default=3)
    args = parser.parse_args()
    assert args.frames >= 2 and args.warmup >= 0 and args.rounds >= 1 and args.exports >= 1
    variants = json.loads(args.manifest.read_text())
    labels = list(variants)
    output = {"host": platform.platform(), "configuration": vars(args) | {"manifest": str(args.manifest),
              "output": str(args.output)}, "results": []}
    cpuinfo = Path("/proc/cpuinfo")
    if cpuinfo.exists():
        output["cpu"] = next((line.split(":", 1)[1].strip() for line in cpuinfo.read_text().splitlines()
                              if line.startswith("model name")), "unknown")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with sync_playwright() as runtime:
        browser = runtime.chromium.launch(executable_path=os.environ.get("WEB_BROWSER")
                                          or shutil.which("chromium-browser") or shutil.which("chromium"),
                                          args=["--no-sandbox"])
        output["browser"] = browser.version
        try:
            for round_index in range(args.rounds):
                order = labels[round_index % len(labels):] + labels[:round_index % len(labels)]
                for label in order:
                    for workload, key, measure in [("segment-drag", "segment", segment),
                                                   ("gallery-reflow", "gallery", reflow),
                                                   ("wav-export", "daw", export_wav)]:
                        if key not in variants[label]:
                            continue
                        data = measure(browser, variants[label][key], args)
                        row = {"round": round_index + 1, "variant": label, "workload": workload, **data}
                        output["results"].append(row)
                        args.output.write_text(json.dumps(output, indent=2) + "\n")
                        print(json.dumps({k: v for k, v in row.items()
                                          if k not in ("samples_ms", "wav_sha256")}), flush=True)
        finally:
            browser.close()


if __name__ == "__main__":
    main()
