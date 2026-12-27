# Working on LUI

This file is the project guidance and maintenance reference. Consult the code
and current test results for exact APIs and platform support; historical
measurements are not current guarantees.

**Do not edit `README.md`. It is intentionally empty.** Keep project guidance
in `AGENTS.md` and application documentation in docstrings and
`examples/docs.lisp`; regenerate `docs/index.html` through the docs build.

## Project constraints and conventions

- Keep `modules/` below 10,200 physical lines. Examples, tests, and generated output
  are outside that budget. Prefer simplicity over artificial compression; flag
  any tradeoff that would reduce lines by making the implementation harder to
  understand. `make loc` reports cloc counts; also check physical line totals.
  The user approved exceeding this cap for the ECL/Emscripten web backend.
- This is a work-in-progress API. When replacing an API, remove the retired form
  and migrate its in-tree callers and documentation. Do not retain compatibility
  shims for obsolete APIs.
- Annotate FN parameters explicitly; use OR unions for nullable or multi-type
  inputs. Use `object-id` for widget identities; it intentionally expands to T.
- Use structures with typed slots and `lui.protocols:fn` with explicit
  return types for implementation functions. Do not reintroduce `destruct*` or an alternate
  structure API; use standard `defstruct`.
- Use precise vector element types in declarations and constructors. Keep T
  only for genuinely heterogeneous contents, such as unrestricted widget IDs.
- Collection APIs use vectors with declared element types: wrapped strings,
  events, layout children, contours, and colors. Configuration plists, control
  alists, Lisp forms, and internal pending-event queues can remain lists.
- Use one package per module: `lui.protocols`, `lui` (immediate UI),
  `lui.backend`, `lui.font`, `lui.key`, `lui.toolkit`, `lui.retained`, and `lui.files`.
  Each module declares its exports in `01-package.lisp`. Implementation packages may use `:use`.
  Identity packages may use `lui.protocols:defenum` with `:package` there to
  generate their package, self-valued constants, MEMBER type, and exports from
  one member list. Keep additional exports explicit in its package options.
- Define backend, font and renderer protocols with standard generic functions
  and methods on typed structures. Prefix protocol operations with `backend-`,
  `font-`, or `renderer-`. Keep implementation data in provider structures;
  do not introduce callback records or keyword capability dispatch tables.
  Demos and examples must use only Common Lisp in `:use`; qualify their LUI API
  references. Demos must not call internal LUI APIs or packages; use public
  APIs and ordinary DEFUN for example functions. `tests/demo-api.py` checks
  all example sources against the documented public API and explicit demo
  exports. Keep local variables and structure slot names ordinary local symbols.
  Qualify or explicitly import other external API symbols.
- Side-effect-only functions declare `(values)` and end with `(values)`,
  including early function exits; reserve `null` for an actual NIL result.
- Declare application API symbols in `lui`'s module package. Backend-neutral
  font, renderer and backend contracts belong to `lui.protocols`; platform
  implementations belong to `lui.backend`. Retained constructors belong to
  `lui.retained`. Do not create facade packages or mutate exports with macros;
  package-owning DEFENUM declarations in `01-package.lisp` are the exception,
  expanding to ordinary DEFPACKAGE declarations before their definitions.
- Access other modules through exported symbols. Keep local variables and
  structure slot names ordinary local symbols; qualify external APIs when the
  owning package is not used or imported.
- Use 120 columns as a ceiling for Lisp code, not a target; use keyword LOOP clauses.
  Keep short signatures and simple expressions together. Break compound
  predicates, keyword argument groups, and control-flow bodies where their
  logical structure is easier to scan. Do not join unrelated expressions or
  flatten nested forms merely to reduce physical LOC.
- Keep functions visually easy to scan: separate substantial conditional
  branches with blank lines and brief intent comments, and label major steps.
  Reduce nesting by moving shared local bindings to an enclosing scope where
  their lifetime and evaluation order permit it.
- Put each `let` and `let*` binding on its own line.
- Mark multiline `if` else branches with `;; else` on a separate line. Add a
  blank line before that comment when the then branch spans multiple lines.
  Single-line ternary-style forms do not need an else comment.
- Run `make lint` to normalize FN declarations and check strict Mallet rules,
  complexity, function length, and missing docstrings. Only `no-package-use`
  is disabled. Keep the defaults for all other rule thresholds.
- Use documented custom conditions for explicit LUI failures. Conditions use
  standard `define-condition`; ordinary application data still uses structures.
- Do not add dependencies as part of simplification work without discussing
  the dependency tradeoff with the user.

## Finishing updates

Work on the current branch by default. Do not create a new branch unless the
user explicitly asks for one.

After completing an update, run `make docs-pages` and commit any resulting
changes to `docs/index.html` along with the update. Commit as work is completed
and push finished updates, as requested by the user. Run checks appropriate to
the change and report material limitations instead of claiming untested support.

## Source organization

- Sources live in `modules/01-protocols`, `modules/02-key`,
  `modules/02-toolkit`, `modules/03-immediate`, `modules/04-backend`, `modules/05-font`,
  `modules/06-retained`, and optional `modules/07-files`.
  `lui/font` owns native font configuration, discovery, parsing and caches; it
  depends on protocols, never UI or host backends. Font contracts remain in
  `lui.protocols`; terminal and browser builds do not load native font parsing.
  `lui/protocols` owns backend-neutral input and runner
  dispatch; `lui/immediate` loads no platform backend. `lui/core` composes the
  portable UI. Retained builds on immediate. `lui/backend` and individual native
  backends depend on protocols, never immediate or retained. The aggregate `lui`
  composes host backends and UI. `lui/terminal-ui` is the optional immediate
  terminal adapter; browser UI adapters are explicit browser build components.
- Backend runners own their update loop and resource lifetime. The shared
  `lui.protocols:backend-run` generic invokes a platform method without
  constructing UI state; `lui:run` supplies immediate-mode scheduling policy.

- Number module directories by architectural layer: protocols, identities,
  immediate, backend, font, then retained. ASDF defines exact dependencies:
  native graphical backends need fonts, but terminal and browser backends do not. Directory numbers
  do not require loading optional modules.
- Number source files consecutively within each module in dependency order,
  starting with `01-package.lisp`. Optional components retain their position in
  that ordering without forcing applications to load them. Palette and toolkit
  support precede the application facade in `05-palette.lisp`,
  `06-toolkit.lisp`, and `08-lui.lisp`. The debugger and retained layer remain
  optional ASDF systems.
- Keyboard identities and their type are declared once with DEFENUM in
  `modules/02-key/01-package.lisp`; character conversion lives in `02-key.lisp`.
  These `lui.key` files are loaded by
  `lui/protocols` before input/frame support. Always qualify key symbols with
  `lui.key:`; do not use or import that package. Constants evaluate to themselves.
- Each module owns one package across its files. Tests use `%lui.tests.` and
  gallery packages use `%lui.example.`. Backend helper names include their
  platform when needed to avoid collisions within `lui.backend`.
- Keep each platform in `NN-backend-<platform>.lisp`. Native font discovery and
  parsing belong in `modules/05-font/` (`lui.font`), Canvas fonts in
  `11-backend-web-font.lisp`, OpenGL in `02-backend-common-gl.lisp`, and browser
  surfaces/input in `12-backend-common-web.lisp`.
- Built-in graphical painters and registrations belong in `NN-paint-<toolkit>.lisp`
  , loaded after the shared renderer. Keep toolkit names
  out of backend dispatch; backdrop effects are shared rendering capabilities.
- ECL Lisp interop belongs in `10-backend-ecl-emscripten.lisp`; C/JavaScript
  build support belongs in `scripts/ecl-web.c` and `scripts/ecl-web.js`.
  Update ASDF, the ECL browser build manifest, and the portable test runner
  when moving code.

## Architecture and contracts

- `lui.protocols` defines generic backend, font and renderer contracts without
  dependencies. Hosts call `backend-create`, `backend-update`, and
  `backend-draw`; they own input polling, presentation, waiting and cleanup.
  Raw backend state and immediate contexts share one structure's pacing and
  close state, and one implementation of deadlines and close guards.
- `lui:run` selects `:immediate` explicitly; `backend-open` defaults to `:raw`.
  Loading a module does not change that selection. Engine loops may implement
  `backend-run`, extend `font` and `renderer`, and specialize their named
  generic functions. `examples/engine.lisp` demonstrates dependency-free
  engine integration. `lui/glfw-demo` supplies its own GLFW window loop, font
  and renderer without loading built-in backends. `lui/tetris-demo` uses raw
  backend rendering without either UI module. These optional demos do not
  add dependencies to core or the aggregate library. There are no client records or capability-query tables.
- `lui/core` and `lui/immediate` load layout and widgets only. Graphical
  measurement and painters require `lui/graphics`, also dependency-free.
  Terminal UI requires `lui/terminal-ui`. The aggregate `lui` composes these
  adapters and host backends. Browser UI uses explicit build components.
- JSCL is unsupported by the structure-specialized generic protocols. Browser
  builds use ECL/Emscripten. Do not add JSCL dispatch workarounds.

- LUI is a Common Lisp UI library with an immediate-mode core and an optional
  data-driven retained layer (`lui/retained`). Applications own their model
  state; value controls retain local state unless `:value` is supplied.
  `lui:run` selects the UI client; the backend owns its loop and lifecycle. The same gallery and widget logic
  run on native windows, the browser, and the terminal. Avoid demo-only fixes
  for behavior that should apply to all applications.
- `lui/core` is dependency-free. All terminal output, including plain snapshots,
  belongs to `lui/terminal` and requires Plisp/uncursed. Uncursed owns cell storage,
  Unicode widths, ANSI styles, and incremental screen updates; LUI owns layout,
  widget presentation, input translation, and lifecycle. Snapshots are escape-free.
- Native backends use LUI's own Xlib/GLX, libwayland/EGL, Win32/GDI+, and Cocoa
  bindings. X11 shares one display connection for windowing and direct GL
  rendering. The CLX/Wayflan/FTW migration experiments were reverted; uncursed
  was retained. There is no application software pixel renderer.
- Toolkits must remain independently definable. Rendering and geometry are
  registered toolkit callbacks, not hard-coded toolkit cases in backends or
  generic drawing dispatch. Built-ins may reuse shared painting primitives.
- Built-in graphical panels reserve 2 backend coordinates of padding by default
  through toolkit `:panel-options`. Explicit panel padding overrides that inset;
  zero opts into edge-to-edge contents. Terminal layout keeps its existing
  defaults. Keep panel-only options out of ordinary control defaults.
- Shared toolkit geometry governs measurement, text painting, caret placement,
  and selection. Keep those paths consistent, including padding and pressed
  offsets. A widget's own painter takes precedence over its toolkit painter.
- Palettes are independent of geometry. Each widget captures its resolved
  palette; explicit widget color options take precedence over defaults. Do not
  override a requested background inside the painter (the macOS white-surface
  shortcut previously made white Styles labels invisible). Dynamic palette
  providers and changes within a frame must keep working.
- Demo and docs start in Qt, with independent toolkit and palette switching.
  macOS styling is Ventura-inspired, not the retired classic double-outline
  appearance. The presets are Default, Light, Dark, Ocean, and Forest.
- Terminal border characters are toolkit settings, independent of graphical
  corner radius: top-left, top-right, bottom-left, bottom-right, horizontal,
  vertical. Preserve Unicode borders. Restore terminal attributes, mouse modes,
  cursor visibility, and the alternate screen on normal exit and Lisp errors;
  retain the line-input fallback for redirected/non-TTY input.

### Frame and layout contract

- `with-frame` executes the application body once and returns its solved root.
  Input is routed against the previous completed layout. IDs use `equal`:
  keep them stable and do not mutate compound IDs after declaration. Duplicate
  non-NIL IDs within one container scope are errors. Containers automatically
  scope child identities. Container call sites supply default IDs. Use stable
  keys for repeated instances, including scrolling containers.
- Resize invalidates old pointer geometry. Removed widgets lose focus/capture;
  an aborted frame invalidates geometry. Layout structures are frame-local and
  should not be mutated after completion.
- Measurement receives `(widget available-content-width)` and returns width
  and height. NIL width requests intrinsic measurement. Dimensions must be
  nonnegative; measured leaves cannot have children. The low-level `element`
  measure callback receives `(element-content available-content-width)`;
  widget elements use the context measurer directly without a wrapper closure.
- Widgets accept `:position :automatic`, `:absolute`, or `:fixed`.
  `:fixed` uses `:offset-x` and `:offset-y` in logical client-surface coordinates.
  It ignores ancestor scrolling but obeys ancestor clips. `lui:parent-scroll-position`
  returns the current parent's retained offsets for explicit compensation.
- `:position :absolute` uses parent-relative offsets and scrolls with content.
  Both manual positioning forms are outside normal flow: they do not affect
  sibling positions or FIT container sizes. There is no obstacle avoidance.
  Use an automatic container to reserve space explicitly. Offsets on automatic
  widgets shift their drawing without changing their normal flow slot.
- Horizontal sizing precedes width-dependent measurement and vertical layout.
  Percentages exclude padding and inter-child gaps. Fixed sizes and minimum
  bounds may overflow rather than silently shrink.
- `lui:units` constructs a read-only deferred spacing structure. Resolve it at
  declaration/layout time, never at construction/load time. Dimensional options
  accept real coordinates or units; width/height also accept sizing policies.
  Keep numeric widget values, fractions, and IDs distinct from dimensions.
  `lui:resolve-units` explicitly converts to coordinates for arithmetic.
- Control macros use quoted call-site IDs, combined with WITH-KEY scopes and
  `:id` instance keys (including numbers). `:default-value` initializes
  owned values once; absent widgets lose owned state after a completed frame.
  Value widgets return the new value, a changed flag, and resolved ID.
  Preserve release
  activation, pointer capture, disabled behavior, and keyboard-only focus rings.
- `cell` is selectable text; general tables use `table`, `table-row`, and
  `table-cell` for arbitrary contents. Columns share widths across rows; column
  spanning is supported, row spanning is not.
- Panels enable scrolling by default; `:scroll-p nil` opts out. Rows, columns
  and tables opt in with `:scroll-p t`. All scrolling containers show a vertical
  scrollbar when overflowing unless `:scrollbar-p nil` is supplied. Use
  `:height (lui:grow)` to bound a top-level panel to the available window height.
- Searchable comboboxes accept arbitrary strings and show autocomplete choices
  in overlays without reshuffling layout. Date pickers are date-only, open from
  the whole field, accept MM/DD/YYYY, and return YYYY-MM-DD or NIL.
- The debugger reads the previous completed frame and is excluded from its own
  tree. Closing it should stop tree collection and formatting.

### Browser behavior and performance

- The browser uses ECL/Emscripten and one high-DPI Canvas 2D surface per window, with
  read-only native HTML labels for selection/accessibility. Preserve native
  text selection, normal browser context menus, and accessible control actions.
  Occluded labels may be painted on canvas; a shared textarea handles editing,
  composition, and clipboard events.
- Toolkit `:paint`, `:geometry`, and `:native-labels` policies inherit. Overriding
  paint or geometry defaults to canvas labels unless native-label support is
  explicitly declared. Do not assume arbitrary custom painters support overlays.
- Touch-first standalone apps without an explicit height default to page
  scrolling. `lui.backend:web-mount` shares that behavior. `:scroll-mode :viewport`
  selects a bounded embedded view; `:page` expands on any device. Paint the next
  canvas viewport before moving the page to avoid blank areas during scrolling.
- Preserve DOM label reuse and avoid needless style/layout work. Profile before
  optimizing; do not sacrifice selection or accessibility to improve FPS.
Host selection uses `trivial-features` as an ASDF definition dependency; core
source loading remains dependency-free. Native font lookup searches configured
directories and filenames, then uses upstream `font-discovery`/Fontconfig on
Linux only. Never load or invoke its CoreText backend on macOS: upstream issue
6 reports a fatal CFNumber-to-CFString conversion. Windows keeps directory
search. The dependency is conditional in `lui/font`; `lui/core` stays isolated.

## Build and validation workflow

### Optional assertion builds

Library Common Lisp ASSERT forms are compiled only with `:lui-debug` in
`*features*`. Normal builds omit these assertions and repeated invariant-only
helper calls; explicit error handling and compiler type checks remain enabled.
Test assertions themselves are always enabled. The core/native invariant and
fuzz Make targets enable this feature and use `build/debug-cache/`; coverage
keeps its separate instrumented cache. `tests/run.lisp` enables the feature
before source loading. `make test-debug-feature` checks both build modes.

For direct ASDF use, add `(pushnew :lui-debug *features*)` before loading LUI.
Use a separate ASDF output cache for debug builds, or recompile **all loaded LUI
systems and their LUI dependencies** when switching modes. A cached FASL retains
its original assertion mode; changing `*features*` after loading is not a runtime
switch. Restarting with a fresh cache is the simplest way to switch reliably.
Applications should supply valid input in either mode; assertion-specific error
conditions and recovery tests require the debug build.


Run commands from the repository root. GNU Make, Bash, and SBCL drive the
launchers; Python 3 drives integration tests. `PYTHON`, `SBCL`, and `SBCL_FLAGS`
are configurable. `cloc` is needed for source reports and aggregate test and
benchmark targets. Scripts discover optional dependency checkouts under
`build/deps/`; direct ASDF callers must register dependencies themselves.

| Task | Command / notes |
| --- | --- |
| Core and native drawing | `make test-core test-native` |
| Seeded property fuzzing | `make test-fuzz FUZZ_SEED=20261211 FUZZ_CASES=1000` |
| Instrumented coverage | `make test-coverage`; `COVERAGE_HOST=1` adds Linux host tests |
| Linux clipboard queues | `make test-native-clipboard` (X11 protocol mocks and Wayland pipes; no display server) |
| Native input methods | `make test-native-ime` (XIM UTF-8/status/overflow mocks; real IME interaction still needs desktop validation) |
| OS boundary invariants | `make test-os-invariants` (Linux/SBCL; Wayland/Cocoa structures and extracted Win32 input functions, no window server) |
| Boundary stress | `make test-stress-invariants FUZZ_SEED=500000000 FUZZ_CASES=100000` (Linux/SBCL; Unicode/focus, editor, retained mutation, Wayland sizes, Cocoa rectangles) |
| Retained UI mutation audit | `make test-ui-mutations`; requires native fonts and offscreen EGL/GL. Twenty-nine scoped runtime faults must be reached and killed by named oracles; clean controls and restoration checks guard against false kills. This is a selected mutation set, not a whole-library mutation score. |
| Combined UI-tree/input fuzz | `make test-ui-fuzz FUZZ_SEED=0 FUZZ_CASES=1000`; `UI_FUZZ_NATIVE=1` adds native fonts/painters; `UI_FUZZ_PIXELS=1` adds offscreen EGL/GL RGBA comparisons with fresh redraws, rotating buffers and fractional DPI. RGBA mismatches save `build/ui-pixels/{expected,actual}.ppm`. `UI_FUZZ_DEPTH`, `UI_FUZZ_FRAMES`, `UI_FUZZ_NODES` default to 6, 200, 96 (control budget excludes table wrappers). Each seed also checks padded multirow tables at intrinsic, compressed and expanded widths against independently generated column widths. A forced deep branch, live option/ownership edits, bounded child insertion/removal/replacement/reordering/clearing, mixed input and geometry assertions are replayable from failure output; calendar today is fixed for reproducibility. |
| Bridge stress | `make test-bridge-fuzz FUZZ_SEED=2500000000 FUZZ_CASES=100000` (Node.js; JS reference/frame lifetimes and embedded C/JS Unicode transfers) |
| Browser bridge invariants | `make test-bridge-invariants` (Node.js; runs the shipped JS and embedded C/JS string transfer body) |
| Font lookup | `make test-fonts` (fresh process, Linux saved executable and simulated Darwin exclusion) |
| Portable source runner | `sbcl --script tests/run.lisp`, `clisp -q -q tests/run.lisp`, `ecl -shell tests/run.lisp` |
| Browser build / serve | `make web-ecl-build` / `make web-ecl-demo`; `PORT` defaults to 8000 |
| ECL browser | `make web-ecl-build` / `make web-ecl-demo`; see ECL/WebAssembly setup below for the matching host and wasm toolchain |
| Backend isolation | `make test-modules test-backend-modules test-backend-web` |
| Browser tests | `make test PLATFORM=web-ecl` or, after building, `python3 tests/web-ecl.py`; requires Playwright and Chromium |
| WebAssembly GC roots | `make test-web-gc-roots`; Node and wasm-opt exercise ten local/operand-stack root cases using the production linker passes, with unprotected and spill-only controls. `WASM_OPT` selects another optimizer. |
| Segment browser GC regression | `make test-segment-web-gc`; forces GC every 257 cons allocations after startup while dragging, adding points, drawing freehand, saving, and resizing. Produces a separate `build/segment-gc-stress.html`; the test hook is absent from published builds. Set `WEB_BROWSER` to a browser executable to test Brave or another Chromium browser. |
| Docs | `make docs-pages`; `make test-docs` checks extraction, examples, and offline browser behavior; `make test-pages` checks the published app links |
| Custom GLFW demo | `make glfw-demo`; requires Shinmera's `glfw` ASDF system, loads graphics/UI but no built-in backend module |
| Raw Tetris demo | `make tetris-demo PLATFORM=...`; loads host backends, no immediate or retained UI; arrows move, Up/X/Z rotate, Space drops, P pauses, R restarts, Q quits |
| Modularity demo tests | `make test-modular-demos`; fresh-process isolation, game rules, raw drawing and GLFW input/font checks; no display required |
| Manual-only demo | `make manual-demo` (or `PLATFORM=x11`, `terminal`, etc.); all widgets use explicit positions outside normal flow; heights fit measured content |
| Native executable | `make demo PLATFORM=x11` (or another backend); `RUN_ARGS=--smoke-test` renders one frame and exits |
| Terminal | `make test PLATFORM=terminal`; `python3 tests/terminal.py --lisp sbcl` runs POSIX PTY checks |
| Terminal parity | `make test-terminal-parity`; requires historical commit `16f79dd`, compares reconstructed styled cells and I/O against current layout/widgets/examples |
| X11 | `python3 tests/x11.py`; needs a real X display, SBCL, Pillow, and backend libraries |
| Cocoa runtime | `make test-macos` on macOS |
| PDF | `make pdf` generates and opens the document; `make build/pdf-demo.pdf` only generates; `(asdf:test-system "lui/pdf")` tests the backend |

`PLATFORM` defaults to Win32 on Windows, Cocoa on macOS, otherwise Wayland when
`WAYLAND_DISPLAY` is set, X11 when `DISPLAY` is set, then terminal. It does not
start a display server. `core`, `native`, and `gl` are non-windowed test targets.
`make test` also tests saved native executables: source loading alone cannot
detect stale foreign pointers. `RUNNER` can prefix launches (e.g. Wine); Make
does not install a Windows Lisp, Wine, or dependencies. PTY/X11 harnesses launch
installed SBCL themselves rather than honoring a custom `SBCL` command prefix.

The docs browser opens directly to the API reference, with package filters,
search, and per-entry live previews; it has no Guides section or embedded
gallery. The gallery is built and published separately at `demo/`.
The docs reference is generated from signatures/docstrings and an explicit
public-symbol allowlist in `scripts/docs-data.lisp`. Internal exports used
between modules are not automatically public documentation. Reexports belong
under their application-facing package. `build/docs.html` uses ECL/Emscripten
and embeds the WebAssembly runtime and app for offline use;
`docs/docs/index.html` is its committed Pages copy. `make docs-pages` also
publishes the gallery at `docs/demo/index.html` and Pocket Studio at
`docs/daw/index.html`. The lightweight root `docs/index.html` comes from
`examples/pages.html` and links to all four applications, each with its own GitHub Pages URL
(`docs/`, `demo/`, `daw/`, and `segment-designer/` below the project URL).
The designer build is `build/segment.html`, published as `docs/segment-designer/index.html`.

Core tests and the portable source runner include 100 deterministic fuzz cases.
`make test-fuzz` runs 1,000 cases by default; `FUZZ_SEED` (unsigned 32-bit) and
`FUZZ_CASES` (positive integer) select larger campaigns. Eight suites cover
nested measured/scrolling layout and resize stability, fixed flow geometry,
model-based editing, batched editing with selection/kill/yank and Unicode,
text wrapping, intersections, Gregorian dates, and changing widget frames.
Each randomized case includes 200 generated editor events and 30 widget frames.
Every invocation also exhausts 4,734 short editor states, all 256 exact shortcut
modifier combinations, and 184,800 date inputs over the 2000–2399 Gregorian
cycle (including invalid months/days). These are bounded exhaustive domains,
not exhaustive testing of arbitrary strings, trees, or event sequences.
Random failures print the suite and an independent single-case replay command;
keep the same checkout when replaying. Bounded exhaustive failures report their
input rather than a seed. The portable generator adds no dependencies.

`make test-coverage` uses SBCL's bundled SB-COVER with an isolated ASDF cache
under `build/coverage-cache/`. It runs core, retained, native, and fuzz tests,
then writes annotated expression/branch coverage to
`build/coverage/cover-index.html` and machine-readable counts plus the explicit
uninstrumented module list to `build/coverage/summary.json`. Counts exclude
load-time execution and describe instrumented expressions, not physical lines;
macro-expansion-only code can therefore appear uncovered. `COVERAGE_HOST=1`
adds Linux X11/Wayland clipboard and XIM mocks, host selection, terminal, PDF,
real offscreen EGL/OpenGL tests, Cocoa ABI mocks, and Win32 key translation,
requiring their usual dependencies.
It does not establish native macOS/Windows behavior, live display/IME behavior,
or browser coverage. The random core suite does not fuzz foreign parsers or
claim full Unicode grapheme correctness. More cases cannot establish that
all possible inputs have been tested. See `tests/fuzz-results.txt` for measured
campaign results and remaining coverage gaps.

### Dependencies and platform limits

- Native measurement/painting requires CFFI, zpb-ttf, and an available TrueType
  font. Set font configuration before opening a window. Saved executables accept
  `LUI_FONT`; font faces are cached and closed with the base
  font. Browser measurement and painting must use matching family/weight.
- Use uncursed 0.7.0 or later; Quicklisp 0.3.0 is too old. Its source is
  https://github.com/Plisp/uncursed. It requires CFFI grovel and a C compiler;
  Unix terminal support uses
  terminfo. Recorded tested revision: `89f9cb6f21bc7e981a04ce0d6361ae73dde49c4f`.
- X11 needs Xlib and GLX/OpenGL; Wayland needs libwayland, xkbcommon, EGL/OpenGL,
  and a compositor. Win32 uses User32/GDI32/Kernel32/GDI+. Cocoa is SBCL-only
  and requires AppKit/Objective-C. PDF uses cl-pdf and native font outlines;
  visible text uses vector outlines with a positioned Unicode ActualText layer
  for selection/search. PDF extraction tests require Poppler's `pdftotext`.
- Native IME/clipboard coverage and Wayland text-input support remain incomplete.
  Full native complex-script shaping is deferred by user decision: keep the
  existing dependencies rather than add HarfBuzz/FriBidi or platform shapers.
  Terminal grapheme display/width limitations belong to uncursed; the user
  requested leaving that dependency's behavior unchanged. Do not infer support from a
  successful build. A browser long-press check can skip when the engine also
  fails to select an ordinary HTML paragraph; report that limitation.

### Cocoa auto-hide crash safeguard

Do not remove the temporary empty-stacktrace guard as cosmetic compatibility
code. The user confirmed that without it the application crashes at startup
when macOS menu-bar auto-hide is enabled. The reported failure reaches
`HIPrintBacktrace` / `MenuBarInstance::IsAutoShowHideAllowed` and raises an
empty-array `NSRangeException`.

The guard substitutes one diagnostic entry only for an empty
`NSThread.callStackSymbols` result, preserves real traces, and restores the
original method on exit. It must not change the user's system preferences.
Cocoa also masks floating-point traps at native initialization, event handling,
cleanup, and callback boundaries, restoring the caller's full settings on exit.
Relevant upstream reports: https://github.com/MakieOrg/Makie.jl/issues/2629 and
https://github.com/python/cpython/issues/101067.

`tests/cocoa.lisp` checks ABI, UTF-8, event routing, callback safety, FP state,
and isolated null/empty/nonempty stacktrace behavior. On Linux it compiles a
test-only Objective-C ABI double with `cc` (`CC` overrides it); that fixture must
never be linked into applications or loaded into an AppKit test process.
Passing Linux ABI tests or saving an executable does not establish macOS runtime
success. Use the real macOS smoke test and retain its OS/Lisp-version log.
Cocoa uses a double-buffered OpenGL view and the shared GL renderer, requesting
a zero swap interval. If an accelerated pixel format is unavailable, it warns
and falls back to AppKit drawing; test the actual path rather than assuming GL.

## Performance evidence

- Use matching toolkit/page, viewport, sample count, warmup, and pacing settings.
  Historical timings were machine-specific and often used older backends;
  they are not targets or evidence about the current checkout.
- `make benchmark PLATFORM=...` writes timestamped logs under `build/logs/`.
  Native/core use `BENCH_CASE` (e.g. `garnet/seven/cells`); web uses
  `BENCH_TOOLKITS` and `BENCH_PAGES`. `BENCH_WIDTH`, `BENCH_HEIGHT`, `BENCH_FRAMES`,
  and `WARMUP` make workloads reproducible. Web frame and warmup counts apply
  separately to every selected toolkit/page.
- Web timings measure active redraw work plus a browser layout flush, excluding
  GPU rasterization; idle animation ticks are not rendering FPS.
  `BENCH_OUTPUT=path.json` saves results; `PROFILE=1` captures CPU profiles.
- Native window results include event processing, presentation, and pacing.
  Offscreen GL uses `glFinish`; core uses deterministic metrics; terminal uses
  snapshot output. Do not compare these as equivalent display FPS. The gallery's
  frame interval also includes idle/pacing time.
- `make benchmark-wayland` (SBCL/Linux) separately measures active frame work
  across all 65 gallery cases: construction/layout, clear, and painting with
  `glFinish`. Presentation keeps its normal pacing and is reported separately.
  Defaults are 720×520, 1300 measured and 260 warmup frames. Build/layout and
  GPU-finish columns are nested timings; do not add them to the active total.
  `LUI_PROFILE=1` enables diagnostic CPU sampling; use unprofiled runs for
  comparisons. The reciprocal of active time estimates uncapped throughput,
  not delivered display FPS. Demo millisecond labels show layout time only,
  now with two decimal places.
- `make benchmark-wayland-uncapped` requests every next frame, sets
  `:max-fps nil`, and disables EGL swap pacing. It reports both completed-frame
  throughput and active time. Compare matching capped or uncapped workloads;
  compositor/driver throttling may still apply. The gallery's Uncap FPS button
  also requests continuous redraws, so its FPS display shows maximum throughput
  without input. Restoring the cap restores ordinary idle scheduling.
- Native GL immediate frames record renderer commands and repair back buffers
  using EGL/GLX buffer age. Unknown ages, resized surfaces, and interrupted
  frames repaint fully; backdrop effects also repaint fully. Raw backend loops
  retain their ordinary clear/draw behavior. Standard deterministic painters
  may reuse command groups, but custom painters and geometry still execute.
  `renderer-call-with-frame` defines complete-frame replacement;
  `renderer-call-with-cache` explicitly opts pure drawing callbacks into reuse.
  Cache keys must include all drawing inputs. See `tests/gl-damage.lisp` for
  pixel comparisons against full redraws with rotating buffers and mutations,
  and `tests/supersonic-native.txt` for the measured performance and limits.
- SBCL allocation counters are process-wide; GC CPU time is not a wall-clock
  pause. Unrelated threads can contribute. Foreign/GPU allocations are excluded;
  exact per-frame GC counts are unsupported. Unsupported implementations should
  report that fact, not zero. Browser retained-heap deltas are not allocations.
- `make benchmark-retained` compares immediate declarations with retained object
  and explicit-key identities on SBCL. It verifies content/geometry parity for
  styled labels, nested controls and changing text, then rotates sample order.
  Defaults: 300 warmup frames, seven samples of 2,000 frames. `BENCH_FRAMES`,
  `WARMUP`, and the `BENCH_SAMPLES` environment variable override these values.
  Measurements include core construction/layout and GC during samples, excluding
  setup, painting, input, presentation and pacing. Logs include the retained
  source hash; timings are machine-specific, and allocated bytes are not live
  heap usage. The benchmark's stored trees and sizing objects are prebuilt.
- Interactive runners default to 1 idle FPS and 240 maximum active FPS; input
  wakes rendering and animation deadlines schedule work. Confirm benchmark
  settings instead of attributing a pacing limit to rendering cost.

## Application API maintenance notes

- Load `lui` for host backends, `lui/core` for dependency-free use, and
  `lui/demo` for the gallery. Optional systems include `lui/debug`, `lui/native`,
  `lui/terminal`, `lui/pdf`, `lui/gl`, `lui/x11`, `lui/wayland`, `lui/win32`, and
  `lui/cocoa`. `lui:backend-names` lists loaded backends; `lui:run :backend`
  chooses one. Width/height use backend coordinates; omission uses defaults.
- `lui:run :max-fps nil` removes the active frame limit. During drawing,
  `lui:frame-rate-limit` reads it and `lui:set-frame-rate-limit` changes it.
  A numeric limit must be at least `:min-fps`; NIL leaves idle scheduling
  unchanged. Wayland requests EGL swap interval zero when uncapped; X11
  requests zero through GLX EXT/MESA swap control when supported. Browser
  animation callbacks and platform presentation may still constrain throughput.
- Application layout, controls, palettes, toolkits, graphical widget helpers,
  debugger and terminal UI helpers use `lui:`. Generic rendering and fonts use
  `lui.protocols:`; PDF and browser hosting use `lui.backend:`. Load
  `lui/graphics`, `lui/debug`, `lui/terminal-ui`, or the platform backend as
  needed. Control macros cannot be passed to FUNCALL/APPLY.
- Built-in toolkit identities are self-valued constants without earmuffs:
  `lui.toolkit:glass`, `lui.toolkit:motif`, `lui.toolkit:garnet`,
  `lui.toolkit:macos`, and `lui.toolkit:qt`. Retired keyword identities are
  not registered. `modules/02-toolkit` owns the identity-only `lui.toolkit`
  package, loaded by immediate UI, not protocols or backends. Always qualify
  toolkit identities; do not use or import the package. Palette objects and
  toolkit registration remain in `lui`.
  Its `01-package.lisp` uses DEFENUM to define the five identities and the
  `lui.toolkit:builtin-toolkit` type. That type is only the built-in subset;
  registration and custom-toolkit APIs must continue accepting other symbols.
  Palette constants retain `+palette-...+` names because they hold immutable
  palette objects; palette keyword lookup remains supported.
- Palette and toolkit APIs live together in `lui`, including built-in defaults
  such as `lui:*qt-defaults*`. Widgets retain their own captured palettes and
  toolkit rendering policies remain independently definable.
- Each control call site has a stable ID. Instance keys are combined with that
  site, so different control sites may share a key. Use stable item keys rather
  than indices when rows can move. Repeated unkeyed sites or duplicate instance
  keys signal `configuration-error` before state is reused. Recompiling a call
  site creates a new identity. IDs are scoped to their parent container and may be any object.
- `widget-id` resolves a unique key in the current key scope; ambiguous keys
  signal `configuration-error`. `widget-key` extracts the declared key;
  `focus-widget` requests focus; `reset-editor` resets owned text and caret.
  Use the third returned control value when a resolved ID is needed.
- `with-key`, `with-toolkit`, `with-palette`, and `with-frame` are thin macros
  over `call-with-` functions. The first three functions take the scope value
  and a zero-argument function and preserve its return values.
  `(lui:call-with-frame context width height draw :events events)` calls DRAW
  once and returns the solved root. Preserve cleanup on errors/nonlocal exits.
- Buttons return activation. Value controls return value, changed flag, and ID.
  `:default-value` initializes owned state once; `:value` supplies an external
  model each frame. Radio controls take their own choice and a shared `:value`.
  Button clicks preserve keyboard focus; fields acquire editing focus on click.
  Tab groups wrap Left/Right, support Home/End, and skip disabled tabs.
- Native text selection supports double-click words and triple-click paragraphs
  separated by newlines, with whole-unit drag extension. Blank-space label
  selection stays inside container content and honors clipping/occlusion.
  All widgets and containers accept `:context-menu`: a zero-argument menu
  drawer, `:default` for inherited/default behavior, or NIL to suppress it.
  Retained constructors accept the same option; `node-context-menu` mutates it.
  Generic frame routing owns right-click and Menu/Shift+F10 invocation.
  Native Copy/Paste menus are default providers, with no separate right-click
  handler. `lui:default-context-menu` includes standard actions in custom menus.
  Browser custom menus replace the browser menu only on configured targets;
  ordinary browser text selection and native menus remain available elsewhere.
  `lui:run :context-menu-p nil` disables LUI context menus for that window.
  Clipboard reads use callback delivery; keep async paste bound to its
  original, still-focused editor. Ctrl-V/Command-V uses the system clipboard;
  Ctrl-Y keeps the editor kill buffer.
- Combobox Up/Down selects suggestions; Enter accepts a highlighted suggestion.
  Enter without a highlight, Escape, and Tab preserve typed text. Suggestions
  are overlays; `:max-results` bounds their count.
- Custom controls can use `event-shortcut-p` for exact keyboard chords.
  `:primary t` accepts Control or Super/Command; Shift must be explicit.
  `event-modifiers` uses bits 0=Shift, 1=Control, 2=Alt, 3=Super/Command.
  Keep text-field Readline/clipboard handling and AltGr text entry intact.
- `run :on-close` (and browser `mount :on-close`) accepts a zero-argument
  guard; NIL vetoes closing. Native guards run after queued input, outside
  foreign callbacks. `request-close` queues another guarded close from the
  current window's draw/guard callback. Browser tab close uses the browser's
  restricted beforeunload prompt; `unmount` remains unconditional cleanup.
  Forced teardown, terminal EOF and noninteractive snapshots bypass guards.
  `confirm :alternate-label` adds a third action returning `:alternate`.
- Controls take widget-specific keywords directly. Containers such as
  `row`, `panel`, and `table` group keywords before their bodies. Use
  `(lui:row (:gap 1) ...)` or `(lui:row (:options options) ...)`. Direct
  keywords take precedence over the computed plist.
- `spacer` reserves empty space with sizing and padding keywords. Use
  `:width (grow)` in rows or `:height (grow)` in columns. `hr` and `vr` are noninteractive rules:
  the long axis grows, thickness defaults to one backend coordinate, and
  `:foreground` overrides the captured palette border color.
- All six layout containers (`row`, `column`, `panel`, `table`, `table-row`,
  `table-cell`) accept `:clickable-p` and `:disabled-p`. They return activation
  and resolved ID as two values, never BODY values. Clickable bounds include
  padding, gaps and passive descendants, subject to clipping. The deepest
  interactive target wins; activation does not bubble. Primary release over
  the captured target activates; Tab and Enter/Space work as for buttons.
  Disabling a container blocks ancestor clicks but does not disable children.
  Retained containers expose the same slots plus `:on-activate`, which implies
  clickability and uses the usual deferred callback dispatch. Keyboard focus
  is outlined graphically and underlined in terminal cells. Browser containers
  expose native accessible actions; `:accessible-name` names the action, with
  the declared ID as fallback. Disabled descendants block ancestor clicks.
- Table columns use the widest content across rows. Extra width is shared;
  narrow tables shrink columns proportionally before row-height measurement.
  Short rows may omit trailing cells. `:column-gap` belongs to the table and
  `:column-span` to a cell; table option forms may be expressions or stored lists.
- `:password-p t` masks built-in painting, copied selections, accessibility,
  and debugger values with one asterisk per character. Storage is not encrypted;
  custom painters still receive the original value.
- `define-toolkit` takes explicit `(lui:control local-macro)` aliases after
  its name and defaults, e.g. `(lui:button my-button)` or `(lui:panel my-panel)`.
  Alias order has no meaning; malformed mappings and duplicate names are errors.
- Custom toolkits use `register-toolkit` with optional parent, defaults, controls,
  paint, geometry, and native-label policy. Geometry callbacks return text
  insets, minimum size, alignment, and pressed displacement. `text-box` exposes
  the same text area to custom painters. `shape`, `outline`, and `paint-text`
  use the active renderer. `renderer-backdrop-effect` is an optional generic operation
  taking bounds, corner radius, and blur radius; paint the tint afterward.
- Palette presets are returned by `available-palettes` as a vector. `with-palette`
  and public widget `:palette` options accept preset names/constants or
  `make-palette` instances, not raw plists. A panel palette scopes its children.
  Palette slots are read-only; NIL slots inherit. Toolkit defaults accept
  palette objects, preset names or internal role plists, and `widget-color` resolves its roles. Keep disabled, selection,
  on-accent, border, light/shadow, track, bevel, and cell colors consistent.
- `:terminal-label` is a widget-to-string callback. `:terminal-border` is a
  six-character string; Glass uses "╭╮╰╯─│", other built-ins use "++++-|".
  Terminal button delimiters follow widget radius. Backdrop rendering differs:
  Canvas uses clipped blur; GL adds approximate edge refraction; Win32 uses
  filtered blur without refraction; Cocoa's AppKit fallback uses tint only.
- `spinner` schedules animation only while declared; `:disabled-p` pauses it.
  `menu-bar` uses toolkit framing: Motif has an inset beveled panel;
  other built-ins use a borderless row. `menu` opens on click/hover and nests beside
  its parent; `menu-item` actions dismiss the chain. Direct `menu-item` children
  of a menu bar are compact, hover-highlighted actions with button-style
  activation; they do not open popups. `floating-expander` accepts
  arbitrary controls, with optional hover opening and constrained popup sizes.
  Child IDs are scoped to their expander. Escape closes one level, arrow keys
  navigate menus, and Tab or outside presses dismiss them. Hover-opened panes
  close when the pointer leaves their trigger and popup descendants; click-
  and keyboard-opened panes remain open until explicitly dismissed.
  Toolkit defaults may set `:menu-bar-options` to a plist with `:border-p`
  and layout/appearance options (Motif uses `:border-p t :padding 2`).
- The gallery covers Controls, Editing, Layout, Scroll, Styles, Menus, and all 7GUIs.
  Its A0:Z99 sheet uses a safe formula parser and incremental dependencies.
  FPS includes pacing; layout time is a 30-frame rolling average including
  measurement but excluding construction, painting, presentation, and pacing.
  `1000 / layout-ms` is only a layout throughput ceiling.

### Retained nodes

Load `lui/retained` separately from the host backend. The `lui.retained` package
has the nickname `luir`. Each widget has its own
standard typed DEFSTRUCT and constructor: `make-label`, `make-button`,
`make-text-field`, `make-slider`, `make-column`, etc. Each exposes only relevant slots, with
SETF accessors such as `label-text`, `text-field-value`, `slider-minimum`, and
`column-children`. Constructors take the same required arguments in the same
order as immediate controls: `(make-label text &key ...)`,
`(make-radio choice text &key ...)`, and so on. Remaining options are keywords.
Use explicit DEFSTRUCT :CONSTRUCTOR lambda lists for required arguments.
Placement and appearance slots are shared through structure
inclusion; concrete widgets also expose their inherited accessors. NODE is a
common identity/placement base type with no constructor. There is no KIND slot
or generic NODE constructor. CHILDREN accepts a single node, a vector of
nodes or a list of nodes; use #() or NIL for no children. DRAW also
accepts a single root, a vector or a list of roots; NIL draws no roots. List nodes and :options constructor
plists are retired. Node mutation does not mutate completed frame layouts.
Use `luir:children` and its SETF form for any container; leaves have no
children and are rejected. Existing per-container accessors remain available.

All retained nodes accept :VISIBLE-P, defaulting to T. `luir:visible-p` and
its SETF form read/change the local flag. NIL omits the whole subtree from
layout, input, painting and animation, without altering descendant flags.
Hiding follows removal semantics for focus, capture and scoped LUI-owned
state; stored nodes and slots remain intact. Sibling identity validation still
includes hidden siblings. Callback edits appear on the next frame.

Unkeyed node objects retain identity across sibling reordering. Explicit IDs
support reconstruction and must remain unique and stable within a parent.
A node may not occur twice among siblings or form an ancestor cycle. Moving a
node to another parent changes its scoped identity. Absent nodes lose owned
state after a completed frame. Supply different DRAW :id values for multiple
trees in one parent. Value slots automatically mirror the current control
result before callbacks run, even without ON-CHANGE.

Sensible defaults are a retained-mode requirement: value slots must be usable
immediately after construction, before the first DRAW. Text fields and
searchable comboboxes default to the empty string, sliders to 0, checkboxes to
NIL (unchecked), radio controls to NIL (initial selection), and date pickers
to NIL (no date). New value controls must define and document an appropriate
domain default. Constructor defaults must not count as explicit :VALUE inputs
or override :DEFAULT-VALUE initialization.

Omitting :VALUE uses scoped LUI-owned state initialized by
DEFAULT-VALUE; any explicit :VALUE or SETF of a value accessor supplies an
application value, including NIL and assignments equal to the current value.
Use `luir:use-owned-value` to return to scoped owned state without resetting it.
Track automatic write-back separately from application assignments.
A node shared across scopes exposes its last drawn value. Boolean slots are
concrete T/NIL flags and always override toolkit defaults; their predicates
never return inheritance markers. SCROLLBAR-P and KEYBOARD-FOCUS-P default to T,
as do VISIBLE-P and table-cell clipping. Other flags default to NIL. Other
optional slots use NIL to restore defaults.

Retained explicit IDs use core parent scoping directly; do not repeat them in
per-node WITH-KEY scopes. Unkeyed objects keep their own key scope. Sibling
validation distinguishes explicit keys from object identities, including an
explicit key that is itself another node. Its hash tables are local to DRAW
and reused by traversal depth, cleared between sibling containers. Do not
cache identity tables across frames or contexts without lifecycle tests.

Callbacks are functions or symbol names resolved through SYMBOL-FUNCTION at
dispatch. DRAW invokes them after successful traversal and requests a redraw;
they can mutate slots or replace children directly. The current frame
uses the declarations already made, and edits appear on the next frame.

`make retained-demo` (including PLATFORM=terminal) demonstrates a global
DEFPARAMETER tree, top-level callbacks, typed child vectors and mutable slots.
Dimensional slots accept `(lui:units NUMBER)` structures, resolved per backend
during declaration. Width/height accept real coordinates, units, or sizing
policies; FIXED values and FIT/GROW bounds may also contain units. Stored units
and sizing policies are not mutated. The quoted `(:units NUMBER)` form is
retired. Use `lui:resolve-units` for arithmetic at the active backend scale.
The demo has toolkit/palette cycle buttons and the gallery FPS/layout
readout; FPS includes pacing. Test with `(asdf:test-system "lui/retained")`.
Load `lui/retained-demo` and call `%lui.example.retained-demo:main` with a backend
loaded. Structure storage removes list-node parsing but does not imply a
measured speedup on every backend.

### Future navigation work

- Explore text-based keyboard navigation inspired by Motif mnemonics:
  underline a letter in menu labels, use Alt+letter to open a top-level menu,
  and use mnemonic letters within an open menu. The user requested pursuing
  this in the future; exact API, scope beyond menus, and backend behavior
  remain to be designed. This is planned work, not a current capability.

### Editing and debugger behavior

Readline-style editing is shared across backends: Ctrl-A/E moves to line ends,
Ctrl-B/F by character, Alt-B/F or Ctrl-Left/Right by word, Ctrl-D/H deletes,
Ctrl-K/U kills to line end/start, Ctrl-W or Alt-D kills a word, Ctrl-Y yanks,
and Ctrl-T transposes. Shift-arrows extend selection; Ctrl-Shift-A selects all
(Command-A also works on macOS). Consecutive kills combine in a per-field
buffer. Ctrl-P/N navigates existing lines where supported, not command history.
Terminal modifiers require distinguishable key sequences. Tab/Shift-Tab moves
focus; Enter/Space activates controls; Space inserts text in editors. Ctrl-Q/C
exits terminal mode; Ctrl-D deletes. Redirected input uses `:next`, empty-line
activation, text edits, and `:quit`.

The debugger attaches to the current context through `set-debugger-enabled`;
subsequent frames draw it automatically. Tree rows are virtualized, and hover
highlights bounds/clip without intercepting input. Stable IDs preserve selection;
anonymous nodes use paths under the closest ID, so identical reordered siblings
have positional identity. Removed selections clear. Clip/offscreen badges are
geometry information, not errors; duplicate-ID failures cannot yield a completed
frame for inspection. Drag the left sidebar edge or use Left/Right/Home/End on
its separator; `debugger-state-width` uses LUI spacing units. Drag the property
pane's top edge or use Up/Down/Home/End on its divider. Dragging to the bottom,
End, the close button, or reselecting its row dismisses the properties.

### Setup and build details

For direct ASDF use, load `lui.asd` or add
`(:directory "/absolute/path/to/lui/")` to
`~/.config/common-lisp/source-registry.conf.d/lui.conf`. Register optional
checkouts too. With Quicklisp, load `scripts/setup.lisp` and then
`(ql:quickload "lui")` for host dependencies. A missing `zpb-ttf` component means
the dependency must be installed/registered, not that the backend is broken.

Native builds use `scripts/build.lisp` and `save-lisp-and-die` to produce
`build/bin/demo-PLATFORM` (`.exe` on Windows). `make build` saves it; `make demo`
runs it; `RUN_ARGS=--smoke-test` renders one frame. `make terminal-demo` selects
the terminal. `make docs` opens the native documentation browser;
`make docs-html` produces the standalone HTML; `make docs-pages` copies changed
output into `docs/index.html`. GitHub Pages serves the repository's `/docs` folder.
`make loc` writes `build/logs/src-loc.txt`. Strict lint requires Mallet and writes
`build/logs/mallet-normalized.json`, failing on informational findings as well
as warnings. Logs are timestamped; Bash pipefail preserves pipeline failures.

For fonts, set `*font-path*` for the base face, `*font-paths*` for exact
family/weight overrides. `*font-directories*` and `*font-names*` configure the
ordered directory and family/weight filename search. `LUI_FONT_DIR` prepends a
search directory; `LUI_FONT` overrides the base face. Direct filename matches
precede recursive search. Linux also searches `/usr/share/fonts/`,
`/usr/share/Fonts/`, `/usr/local/share/fonts/`, `~/.fonts/`, and
`$XDG_DATA_HOME/fonts/` (default `~/.local/share/fonts/`) at runtime.
When filename search fails, Linux uses upstream `font-discovery:list-fonts`
to match family/weight, rejecting collections, OpenType/CFF, and files zpb-ttf
cannot open. `*font-discovery-p*` disables that fallback when NIL. Traversal
skips inaccessible directories and symlink cycles. SBCL image restoration
recreates upstream backend instances so stale Fontconfig pointers cannot
survive a save/restart; this small adapter relies on upstream 1.0.0
`*BACKENDS*` representation. Other Lisp saved-image discovery is unverified.
Supported families are
`:sans-serif`/`:monospace`, weights `:normal`/`:bold`. PDF uses points (72/inch),
defaults to 612×792, and renders one display-free frame. Use `render-pdf` directly
or bind `*pdf-output*` (default `lui.pdf`) and run with `:backend :pdf`.

Legacy JSCL launchers have been removed. Use the
ECL browser targets below.
Windows testing can prefix launches with `RUNNER=wine` and an existing Windows
SBCL command/core in `SBCL`; configure WINEPREFIX and ASDF dependencies first.
`scripts/test-win32.lisp` is the direct Windows SBCL test launcher. Portable
Wayland callback checks live in `tests/wayland.lisp`; load `lui/wayland` and
`lui/demo` first. Offscreen GL checks similarly use `lui/gl`, `lui/demo`, and
`tests/gl.lisp`. Ensure `build/` exists.

### ECL/WebAssembly setup

The ECL browser build compiles Lisp to C, then links with Emscripten; it does not
use JSCL. `build/web-ecl/index.html` embeds its loader and WebAssembly and opens
as one static file without a server. `examples/web-ecl.html` is the development
template, not the standalone artifact. Browser interaction support is implemented by the immediate web adapter.

On a fresh Linux host, install Git, GNU Make, Bash, Python 3, a native C/C++
toolchain, and ECL's native prerequisites; SBCL generates the docs reference.
Run `make web-ecl-toolchain`, then `make web-ecl-build` or `make docs-pages`.
Setup downloads tested tools into `build/deps/`, makes no system-wide changes,
and preserves existing source checkouts when rerun. Other setup hosts remain
untested. The tested source is ECL `855f93431` with Emscripten `4.0.12`.
ECL needs `compile-file :target` support and a matching non-threaded host build
(`--disable-threads`); the same version string alone is insufficient. Host/target
structure macro behavior must match. Upstream references:
https://gitlab.com/embeddable-common-lisp/ecl/-/blob/develop/INSTALL and
https://ecl.common-lisp.dev/static/manual/System-building.html.

To reuse tools, set `ECL_SOURCE=/path/to/ecl` and
`EMSDK_ENV=/path/to/emsdk/emsdk_env.sh` before `make web-ecl-toolchain`.
`JOBS` sets parallelism; `ECL_WASM` selects the
installed target prefix (default `build/deps/ecl-wasm`), `ECL_TARGET_INFO` its
optional target-info override, and `EMCC` the compiler. Subsequent builds activate
`build/deps/emsdk/emsdk_env.sh` when emcc is missing; external SDKs require
EMSDK_ENV again or shell activation. Explicit EMCC overrides are respected;
compiler paths recorded in target info must remain available.

The setup script builds the ECL runtime and collector with `-O3 -g0`, overriding
upstream's appended `-O0` through `EMCC_CFLAGS`. Rerun `make web-ecl-toolchain`
to upgrade an older local runtime; changed flags trigger a clean target build.
Explicit `EMCC_CFLAGS` overrides remain supported. Application C and final
WebAssembly also use `-O3 -g0`; Lisp uses speed 3, safety 2. Every Lisp source uses
the same C optimization settings. The final passes in `scripts/ecl-web-passes.txt`
flatten operand values into locals before pointer spilling, then optimize the
explicit root stores. The pinned Binaryen spill pass tracks locals but misses
pointers held on the WebAssembly operand stack across nested calls; the collector
only scans linear memory. Run both `make test-web-gc-roots` and
`make test-segment-web-gc` when changing these passes or upgrading the SDK. Externally supplied
ECL/GMP/GC libraries retain their toolchain settings. The pinned ECL compiler
needs the build script's checked structure-reader expansion for both `LUI` and
its implementation packages; browser fixtures verify wrong-type rejection.
The browser collector uses an 8 MiB minimum allocation interval to amortize
tracing of transient frame data. Explicit GC remains available; report measured
linear-memory size alongside timings, rather than treating it as live heap use. Preserve the
pointer-spilling linker pass, larger stack, and persistent callback runtime.
The interop bridge transfers numbers, Unicode strings, and object identities
through imports; separate argument frames permit synchronous DOM reentrancy
without JavaScript generation or Lisp text parsing. Set
`ECL_WEB_APP=/absolute/path/start.lisp` for an application entry that calls
`lui:run`. `make web-ecl-demo` serves the standalone output on localhost.

### Additional performance workflows

- `tests/benchmark-web-gc.py --manifest builds.json --output results.json` compares
  supplied production builds for continuous segment dragging, changing-width gallery
  text reflow, and full-song WAV export. The manifest maps variant names to `segment`,
  `gallery`, and `daw` HTML paths. Defaults are three rotated-order rounds, 30 warmup
  and 180 measured redraws, and one warmup plus three measured exports per round.
  Frame timings include a DOM layout flush and exclude idle pacing; export latency
  runs from pointer release to download preparation. Forced-GC builds are rejected.
  Results retain raw samples, browser/host details, linear-memory sizes and WAV hashes.
  See `tests/web-gc-results.md` and its raw data for the measured root-fix comparison.

- Default benchmark dimensions: native/GL 720×520, web 900×700, core/terminal
  100×40 cells. The native/core 240-frame/30-warmup default spans 65 cases; require
  at least one measured frame per selected case and nonnegative warmup. Per-case results include
  mean, median, p95, maximum, and FPS.
- `make benchmark PLATFORM=web-ecl` builds the ECL gallery and measures steady
  redraws with matching viewports. BENCH_FRAMES/WARMUP are per case.
  `BENCH_CPU_RATE` sets Chromium CPU throttling (default 1), and
  `BENCH_DEVICE_SCALE` sets device pixel ratio (default 1). These are laboratory
  controls, not a substitute for testing the actual mobile browser. Compare
  mean active milliseconds, with matching warmup, page mix, and sample counts;
  presented FPS is separately limited by animation-frame scheduling.
  `PROFILE=1` saves CPU profiles under `build/profiles/`. These measurements
  exclude GPU rasterization and do not measure input latency or scrolling.
- Measurement/caption reuse is limited to matching previous-frame inputs.
  Geometry callbacks still execute; custom context measurement callbacks are
  not cached. Text, font, width, and resolved geometry changes invalidate reuse.
- Allocation regression checks: set `LUI_BENCH_LIBRARY_ONLY=1`, load
  `scripts/benchmark.lisp` and `tests/benchmark.lisp` with SBCL, then call
  `(%lui.tests.benchmark:run-tests)`. ALLOC rows report bytes total/mean/p95 and GC
  CPU milliseconds, with unsupported GC counts explicitly marked.
- Historical performance logs include `build/profile-wayland-before.log`,
  `profile-wayland-after.log`, `benchmark-wayland-after.log`,
  `benchmark-gl-after.log`, `web-raw-before.log`, and `web-final-benchmark.log`.
  The removed README's historical tables remain in Git history; do not present
  their machine-specific numbers as current results.

### Condition handling

`lui.protocols:defenum`, defined alongside FN in `02-fn.lisp`, accepts one
`:members` clause, optional type `:documentation`, and a default
`:member-documentation` FORMAT string. Members are symbols or `(name docstring)`
pairs. Type and member symbols are name designators: their SYMBOL-NAME determines
the target symbol, regardless of their original package or value. Without
`:package`, the target is the current package and exports are unchanged.
Inherited or imported target symbols are rejected; explicitly shadow those
names first when local identities are intended. With `:package`, uninterned
names such as `#:t` are convenient; the generated
package shadows enum names before constants and the type are compiled. Keep the
declaration at top level, before qualified references. Identical reloads preserve
identities; use a fresh image after removing members to discard stale exports.
Do not use DEFENUM for numeric flags or introduce it for already self-valued
keywords merely to replace a small MEMBER type. The docs extractor and public
API audit understand DEFENUM declarations without evaluating source files.

`lui-error` inherits `simple-error` formatting and exposes `error-operation`.
`configuration-error` exposes `error-setting`/`error-value`; `backend-error`
exposes `error-backend`; its `font-error` subtype adds `error-font-request`.
`frame-state-error` indicates an operation requiring a completed frame. Catch
specific conditions and configure missing capabilities before retrying. Cleanup
still runs on unwinding. Invalid-argument assertions and application callback
errors retain their own condition types; do not wrap them indiscriminately.

### Pocket Studio DAW example

`make daw-demo` builds the separate native DAW (`lui/daw-demo`). Its files live
under `examples/daw/`: `daw-model.lisp` owns notes, persistence and synthesis;
`daw-state.lisp` owns selections, clipboard and bounded undo history;
`daw-roll.lisp` paints and handles captured pointer/keyboard gestures through
public LUI APIs; `daw-demo.lisp` owns the application and transport. Include this
subdirectory in native executable prerequisites when changing build manifests.
`lui/files` is an optional dependency of the DAW and segment designer. Its
native `file-select` dependency is never added to `lui`, `lui/native` or `lui/core`.
Install it with `(ql:quickload "file-select")` before building either app if missing. `modules/07-files/03-native.lisp` owns file selection: Windows/Linux
use file-select; macOS uses the system `osascript` native Open/Save panels to
avoid file-select's application-global Cocoa changes and Save-panel selector
issues. This adapter does not alter LUI's Cocoa bindings or startup safeguards.
Linux requires a supported desktop helper such as Zenity or KDialog. Terminal
mode retains an explicit destination field instead of opening desktop dialogs.
Graphical Open, first Save, Save As and exports select paths through dialogs.
Ordinary Save uses the established project path without a replacement prompt.
Save As and Open commit the new path only after successful I/O; exports never
change the project path. Picker cancellation preserves the model and dirty
state. Existing destinations require replacement confirmation. A canceled or
failed save during close keeps the window open. New resets to an untitled
project. Headless dialog workflow regressions live in `tests/daw-files.lisp`;
they do not establish actual desktop picker behavior on macOS or Windows.
The graphical editor supports continuous blocks, right-click deletion,
move/resize, marquee selection and musical snapping. Terminal editing uses a
compact button grid. New/Open and file replacement have explicit confirmations.
Graphical editor shortcuts use Ctrl/Command+A/C/V/D/Z and Shift+Z for redo;
Ctrl+Y is also redo, and Ctrl/Command+S saves. Closing a dirty project stops
transport and offers Save/Discard/Cancel. Save failures keep the project open.
MIDI shutdown errors are reported without bypassing that confirmation.
Coarser grids must not mutate idle inspector values or resize notes past the
song end. Sliders clamp supplied values but snap only after slider input.
The graphical arrangement shows full-song note lanes on a shared time scale,
with the selected editor range shaded and the playhead repeated across tracks.
Click a lane to select its track and reveal that bar in the piano roll; while
playing, navigation does not seek. Activity labels follow scheduled notes,
respect mute/solo and gain, and are not measured audio meters. Track volume,
master volume, mute/solo and track effects update during playback.
The editor's top-right × closes it for a taller track list; clicking a lane
reopens it. Track deletion requires confirmation and remains undoable.
Right-click a track header for Open editor, Duplicate, Mute/Unmute,
Solo/Unsolo, and confirmed Remove actions targeting that track.
Tempo is explicitly labeled separately from the bar/beat position.
DAW toolbar groups stack at text-unit breakpoints using stable panel identities,
so resizing does not discard editor focus. The page scrolls vertically in short
windows; project paths and help text wrap. Track captions are shortened while
their full names remain in the inspector and accessibility labels. Native-font
layout tests cover 320–1800 pixel widths, long names, scrolling to export actions,
and small-window close-dialog buttons.
Control gaps use half a text unit in both directions, including wrapped drum
steps; the page inset is one text unit and arrangement lanes remain contiguous.
Piano and drum bar arrows share release-only navigation, with both arrows before
the position label so the label reflects the change in the activation frame.
The DAW opens at 1200×880 logical pixels. The initial three-track project fits
without page scrolling with native font metrics. MIDI setup and instructions
are available through the collapsed-by-default MIDI & Help toggle; expanding
it or using a smaller window retains normal vertical scrolling.
The startup song is a 16-bar, 108 BPM G-minor passacaglia-inspired arrangement
with broken chords, ground bass and an upper voice. It uses original variations
inspired by Handel's HWV 432, with a denser second cycle and a final cadence.
Editing tests use an explicit short fixture; composition tests and startup
layout checks exercise the actual default song.

macOS (SBCL/Cocoa) and Windows (Win32) are intended native targets, but the
complete DAW has only been validated on Linux. Playback needs an SDL2 shared
library (SDL2.dll on Windows, libSDL2.dylib/framework on macOS);
`LUI_DAW_AUDIO_LIBRARY` can select its full path. Put ffmpeg on PATH for MP3
export. MIDI additionally needs an
architecture-matched RtMidi shared library (dylib on macOS, rtmidi.dll on
Windows). Editing, project persistence and Lisp WAV rendering do not need
those external audio tools. A successful portable test does not establish
working audio devices, MIDI hardware or window behavior on either platform.

Native MIDI uses Common Lisp CFFI bindings in `daw-midi.lisp` and the RtMidi
shared library; `LUI_DAW_MIDI_LIBRARY` can select a full library path. There is
no Python runtime in native MIDI handling. The demo loads `lui/native` for
public drawing APIs; no core dependencies are added. `daw-audio.lisp` owns
shared dry-note synthesis and live Lisp mixing/effects; `daw-audio-native.lisp`
queues its float samples through SDL2. The queue targets about 93 ms, plus device and UI latency;
long UI stalls can underrun. Cycle can be disabled live to continue through
the song without replacing the device. Export excludes the metronome and
uses the same distortion, low-pass cutoff/resonance, reverb and gains.
The playhead/record backing timing is approximate, with no live monitoring or
sample-synchronized overdubbing. CLM is not integrated. `daw-drums.lisp`
provides four synthesized voices and a 16-step pattern editor with a basic
beat preset. Project format 2 stores master gain and effects and reads format 1
with neutral defaults.

`make daw-web-build` creates standalone `build/daw.html`; `make docs-pages`
ships it as `docs/daw/index.html`, linked from the Pages landing page. The browser
build shares the editor, model and mixer, with demo-owned ECL/C/JavaScript
adapters in `daw-web.lisp`, `scripts/daw-web.c`, and `scripts/daw-web.js`.
It uses no internal LUI APIs and introduces no core dependencies. The wasm
build compiles `daw-model.lisp` and `daw-audio.lisp` with C optimization disabled:
`-O3` loses a live Lisp object during full-song allocation/GC on this toolchain,
even with spill-pointers. Preserve this demo-local workaround unless repeated
playback/export tests establish a safe replacement. UI code remains optimized.
Web Audio plays mono 22,050 Hz blocks, with a roughly 370 ms queue. Play
snapshots notes, then synthesizes only upcoming blocks; edits take effect on
the next Play while gain/effects remain live. Oscillators use double-float PI
to avoid ECL/WebAssembly software-emulated extended precision. Piano-roll
insertion, pitch moves, and primary clicks on the left-hand piano keys audition
a short note on a separate player without moving the transport. Key clicks keep
their pitch-selection behavior and do not insert notes or edit history; repeated
motion within one pitch does not retrigger. Project Open uploads validated Lisp data into the virtual
filesystem. Save and WAV export download files; these must be saved by the
user before leaving the page, since the virtual filesystem is not persistent.
File selection uses callback delivery on both hosts; browser completions are
polled on the UI thread. Cancellation and errors preserve the current model.
Browser MIDI recording and MP3 export are unavailable; their native providers
are excluded from the build. The page exposes this limit in its Help panel.
`make test-daw-web` checks real browser audio scheduling with nonzero samples,
stop/resume, project upload/download, rejected executable reader forms, WAV
headers/audio, editing, and mobile sizing in Chromium. This does not establish
audible device output, Safari/Firefox support, or hardware MIDI support.

`make test-daw` covers native MIDI ABI doubles, real LUI pointer routing, capture
cancellation, undo/redo, clipboard, project handling, WAV timing/pitch, MP3
encoding/decoding, live mixing/effects and cycle exit through SDL's silent
output, drum editing, editor dismissal and confirmed track deletion. Tests use
Lisp and a test-only C library. Do not treat simulated input or silent playback
as evidence of hardware MIDI support or audible device output.
`make test-native` also checks the production Win32 key translator without
loading Windows DLLs; the same assertions run in native Windows tests.

### Four-segment display designer

`make segment-designer PLATFORM=x11` (or wayland/cocoa/win32) opens the separate
`lui/segment-designer` application. Select segment A–D, click to append vertices,
drag white handles, draw a replacement freehand line, or move the whole path.
A gold halo highlights the point within the editor's ten-pixel drag hit area,
and stays on that point while dragging. Moving away clears the highlight.
Each segment is one continuous open polyline. Click paths in each digit preview
to toggle its segments; gray paths remain clickable when off. A-D keys toggle
segments in the focused preview, including overlapping or empty paths. Initial
patterns are editable examples, not a claim of conventional numeral shapes.
Segment Studio uses a dark, responsive workspace with a drawing grid and a live
readability lab. Open chooses a project through a file picker. First Save and
Save As choose a destination (default `segment-design.lisp`); subsequent Save uses that destination.
Shapes, digit masks, stroke width and sample text persist across sessions.
Files are versioned plain Lisp data, read with evaluation and reader dispatch
disabled and validated before replacing the current design. Saving writes a sibling
temporary file before replacing the destination. File errors appear in the toolbar.
Undo/Redo retain up to 100 edits during the session; a full pointer or stroke-width
gesture is one edit, and loading is undoable. Segment assignments do not add undo
steps or clear redo; assignment changes are preserved across existing undo/redo
history, while still participating in saving and unsaved-change detection.
Ctrl/Command+S saves; outside text
fields, Ctrl/Command+Z undoes and Shift+Z or Ctrl/Command+Y redoes. History is not
stored in the project. Numeric sample text accepts up to 32 digits and spaces,
decimal points, colons or minus signs. Export print sheet chooses a destination
for a standalone `<project-name>-test-sheet.svg`, with three labeled number
samples on white paper. Open it in a browser to print; export does not mark
the project saved. `make test-segment-designer` covers file round trips, rejected input,
failed-write preservation, toolbar actions, history and real pointer routing.
`make test-segment-designer-native` checks real-font layouts at 320–1600 pixels.
The designer supports graphical native backends and ECL/WebAssembly.
`make segment-web-build` creates `build/segment.html`; `make docs-pages` publishes
it at `segment-designer/`. Browser Open uploads validated data; Save, Save As
and Export download files. Download completion means handoff to the browser,
not confirmation that the user kept the file. Virtual files do not persist
across reloads. `make test-segment-web` checks editing, upload rejection and
cancellation, project/SVG downloads and narrow layout in Chromium. Native
picker behavior on macOS/Windows still needs platform validation.

### Optional file services

`lui/files` owns public `lui.files:request-file`, `poll-files`, `publish-file`,
and `replace-file`. It depends on protocols, not on UI or demos. Native builds
load file-select; explicit ECL browser builds instead load `04-web.lisp` with
`scripts/files-web.c` and `scripts/files-web.js`. The core portable runner does
not load this optional module or its native dependency. Applications call
REQUEST-FILE with an open/save flag, title, default path, extension and callback.
The callback receives a pathname or NIL on cancellation. Native callbacks are
synchronous; browser completions are delivered by POLL-FILES on the UI thread.
Keep scheduling frames while polling reports pending work. Browser providers
allow one pending picker. Applications retain responsibility for unsaved-change
and overwrite decisions. PUBLISH-FILE offers a browser download and is a native
no-op. REPLACE-FILE replaces a completed temporary file in the same filesystem.
Explicit service errors use `lui.files:file-service-error`. The optional
`(asdf:test-system "lui/files")` suite checks native provider contracts without
opening desktop dialogs. `make test-files` also checks browser callback lifetime
and reentrant retry in a fresh host process; app/browser suites cover UI routing.
