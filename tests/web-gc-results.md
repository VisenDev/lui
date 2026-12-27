# WebAssembly GC roots and compiler optimization

Measured on 2026-12-27. These results describe the pinned ECL/Emscripten build,
not a guarantee about other compilers, browsers, machines, or allocation patterns.

## Root cause and correction

Binaryen 123 (`version_123-262-gfc6a7977c`, bundled with Emscripten 4.0.12)
spills live locals but misses pointers held on the WebAssembly operand stack
while another operand calls the collector. Boehm can scan the linear-memory C
stack, but cannot see that VM operand stack. For example:

```wat
(call $consume (call $allocate) (call $collect))
```

The final link now runs `--flatten,--spill-pointers,-O3`: expose operand values
as locals, spill roots to memory, then optimize the explicit stores. All Lisp
sources use the same `-O3` C settings. The font, DAW model/audio, and segment
designer `-O0` exceptions have been removed. Collection remains enabled with
the same runtime and thresholds.

`make test-web-gc-roots` tests ten forms with a deterministic scanning collector:
local, nested argument, store address, binary operand, overwritten local,
indirect argument, indirect target, block value, select operands, nested callee.
The unprotected control passes 0/10, the old spill-only pipeline 1/10, and the
new production pipeline 10/10. This regression uses the actual linker pass file.

The optimized Segment Studio build also passed editing, undo/redo, point
insertion, freehand, save, and mobile resize tests with GC forced every 257 cons
allocations: 31,369 collections in Chromium and 32,063 in Brave. Normal browser
bridge/startup tests, DAW playback/export/project tests, published application
boot checks, and lint passed. The four published HTML applications were rebuilt.
These are bounded regressions, not a proof of all GC behavior.

## Performance method

Three variants separate the workaround cost from the GC pipeline change:

- **Shipped:** commit `1b46ce3`, four `-O0` exceptions, spill-only final pass.
- **Fixed + exceptions:** the same saved application object archives relinked
  with the corrected root pipeline, retaining the four exceptions.
- **Fixed + optimized:** corrected root pipeline, every application source `-O3`.

The latter two isolate the effect of removing the exceptions. Shipped versus
fixed + optimized measures the complete update. Runtime libraries are identical.
Inputs contain no forced-GC hook. Builds and stress tests were stopped before
timing. Run order rotates across three rounds, with a fresh page per workload.

Host: AMD Ryzen 7 7800X3D, Linux 7.3.6, Chromium 157.0.8103.78, headless, device
scale factor 1. Each UI workload has 30 warmup and 180 measured frames per round
(540 measured samples per variant). WAV export has one warmup and three timed
exports per round (nine measured samples per variant).

- Segment dragging: 1180×1100, three-point path, continuous pointer movement;
  saved model changes are checked.
- Gallery text reflow: Qt/Layout, 700 high, widths vary from 900 to 1140 without
  repeating during each round. Each sample waits for the requested width.
- WAV export: 1440×1000, default song, 1,568,000 frames at 44,100 Hz. Timing
  starts on the final menu pointer release and ends at download preparation;
  it includes application scheduling but excludes prior menu navigation.

UI times include the rendering callback and a DOM layout flush, exclude idle
pacing, and do not measure completed GPU rasterization or represent display FPS.
Wasm memory figures are allocated linear memory, not live heap usage.

## Results

Mean elapsed time; lower is better:

| Workload | Shipped | Fixed + exceptions | Fixed + optimized | Removing exceptions | Complete update |
| --- | ---: | ---: | ---: | ---: | ---: |
| Segment drag frame | 35.774 ms | 26.927 ms | 27.060 ms | +0.5% | −24.4% |
| Gallery reflow frame | 3.768 ms | 3.864 ms | 3.983 ms | +3.1% | +5.7% |
| Full-song WAV export | 3.531 s | 3.605 s | 3.897 s | +8.1% | +10.4% |

The exceptions did **not** impose a measured runtime penalty in these workloads.
Removing them made dragging effectively unchanged, reflow slightly slower, and
WAV export consistently slower. The drag difference is smaller than the observed
round variation; three rounds do not establish statistical significance for small
differences. The full update improves drag time because of the pipeline change,
not because the source exceptions were expensive. Keep the correctness fix and
uniform compilation; audio optimization is a separate performance opportunity.
These timings do not identify the cause of the WAV slowdown.

Round mean ranges, in the same variant order:

| Workload | Shipped | Fixed + exceptions | Fixed + optimized |
| --- | ---: | ---: | ---: |
| Segment drag | 35.386–36.263 ms | 26.833–27.081 ms | 26.864–27.204 ms |
| Gallery reflow | 3.684–3.812 ms | 3.790–3.913 ms | 3.933–4.038 ms |
| WAV export | 3.521–3.540 s | 3.590–3.619 s | 3.862–3.955 s |

All 36 exports, including warmups, have identical SHA-256:
`bd69daa17fd4dcbd80d48dc87bf6df95b4a9bbb158861de82d767e7984adf70f`.

UI workloads ended at 23,199,744 bytes of Wasm linear memory for every variant.
WAV export ended at 69,337,088 bytes for shipped, 59,899,904–91,095,040 for fixed
with exceptions, and 75,890,688–91,095,040 for fixed optimized. These are final
allocated capacities; they do not establish peak live-object retention.

HTML sizes (segment / gallery / DAW), bytes:

- Shipped: 9,261,582 / 9,558,777 / 9,986,164.
- Fixed + exceptions: 9,375,162 / 9,672,297 / 10,111,452.
- Fixed + optimized: 9,404,858 / 9,670,921 / 10,138,756.

## Reproduction

`tests/benchmark-web-gc.py --manifest builds.json --output results.json` accepts
a JSON object mapping each build label to `segment`, `gallery`, and `daw` HTML
paths. `WEB_BROWSER` selects another Chromium-family executable. Save historical
HTML and object archives before rebuilding; relink the old archives with the new
pass list for the intermediate variant. Never time the forced-GC artifact.

Raw timings, build fingerprints, and configuration accompany this report in
`web-gc-benchmark.json`. Paths there identify local measurement inputs; generated
benchmark copies are not required for ordinary builds or tests.
