.DEFAULT_GOAL := help
.DELETE_ON_ERROR:
SHELL := bash
.SHELLFLAGS := -eu -o pipefail -c

SBCL ?= sbcl
SBCL_FLAGS ?= --noinform --non-interactive
RUNNER ?=
RUN_ARGS ?=
PYTHON ?= python3
ECL ?= $(if $(wildcard build/deps/ecl-host/bin/ecl),$(CURDIR)/build/deps/ecl-host/bin/ecl,ecl)
EMCC ?= emcc
ECL_WASM ?= $(CURDIR)/build/deps/ecl-wasm
PORT ?= 8000
BENCH_FRAMES ?= 240
WARMUP ?= 30
FUZZ_SEED ?= 20261211
FUZZ_CASES ?= 1000
COVERAGE_HOST ?= 0
export BENCH_FRAMES WARMUP
PLATFORM ?= $(shell if [ "$(OS)" = Windows_NT ]; then echo win32; \
	elif [ "$$(uname -s)" = Darwin ]; then echo cocoa; \
	elif [ -n "$$WAYLAND_DISPLAY" ]; then echo wayland; \
	elif [ -n "$$DISPLAY" ]; then echo x11; else echo terminal; fi)
export PLATFORM
# Separate cached objects from other development sessions and CFFI versions.
ASDF_OUTPUT_TRANSLATIONS ?= (:output-translations (t ("$(CURDIR)/build/cache/" :implementation)) :ignore-inherited-configuration)
export ASDF_OUTPUT_TRANSLATIONS

NATIVE_PLATFORMS := terminal x11 wayland win32 cocoa
TEST_PLATFORMS := $(NATIVE_PLATFORMS) web-ecl core native gl
SOURCES := $(wildcard modules/*/*.lisp examples/*.lisp examples/daw/*.lisp) lui.asd \
	scripts/setup.lisp scripts/build.lisp
SUFFIX := $(if $(filter win32,$(PLATFORM)),.exe,)
DEMO := build/bin/demo-$(PLATFORM)$(SUFFIX)
RETAINED_DEMO := build/bin/retained-demo-$(PLATFORM)$(SUFFIX)
MANUAL_DEMO := build/bin/manual-demo-$(PLATFORM)$(SUFFIX)

DOC_SOURCES := $(wildcard modules/*/*.lisp examples/*.lisp examples/daw/*.lisp) lui.asd
DOC_DATA := build/docs-data.lisp
DOC_BIN := build/bin/docs-$(PLATFORM)$(SUFFIX)

.PHONY: retained-demo manual-demo docs docs-html docs-pages test-docs test-terminal-parity help check-platform build demo pdf pdf-demo test test-platform \
	test-backend-web test-backend-modules test-modules test-core test-native test-native-clipboard test-fonts test-macos test-executables terminal-demo loc benchmark benchmark-platform benchmark-retained benchmark-wayland benchmark-wayland-uncapped
help:
	@echo 'make docs                 Build and open the native documentation browser'
	@echo 'make docs-html            Build standalone build/docs.html with ECL/wasm'
	@echo 'make docs-pages           Build the Pages landing page, docs, demo, and DAW'
	@echo 'make demo                 Build and run the tabbed demo executable'
	@echo 'make retained-demo        Run the retained data playground'
	@echo 'make daw-demo             Run the piano-roll DAW (optional MIDI, MP3)'
	@echo 'make daw-web-build        Build the standalone browser DAW'
	@echo 'make test-daw-web         Check browser audio, files and editor'
	@echo 'make segment-web-build    Build the browser four-segment designer'
	@echo 'make test-segment-web     Check browser designer files and editing'
	@echo 'make manual-demo          Run the explicit-position-only native demo'
	@echo 'make build                Save the demo executable in build/bin/'
	@echo 'make pdf                  Build and open build/pdf-demo.pdf'
	@echo 'make test                 Test platform; progress/results in build/logs/'
	@echo 'make test-fuzz            Seeded core fuzzing (FUZZ_SEED, FUZZ_CASES)'
	@echo 'make test-ui-mutations    Audit retained layout/input/render oracles with injected faults (EGL)'
	@echo 'make test-ui-fuzz         Retained trees/input (UI_FUZZ_DEPTH, UI_FUZZ_FRAMES, UI_FUZZ_NODES)'
	@echo '                         UI_FUZZ_NATIVE=1 adds native fonts and graphical painters'
	@echo '                         UI_FUZZ_PIXELS=1 adds offscreen GL pixel comparisons (requires EGL)'
	@echo 'make test-coverage        SBCL expression/branch report (COVERAGE_HOST=1 adds Linux host tests)'
	@echo 'make test-terminal-parity Compare terminal rendering against the pre-merge backend (SBCL)'
	@echo 'make test-macos           Run Cocoa checks and saved executable smoke'
	@echo 'make benchmark            Measure throughput and frame times'
	@echo 'make benchmark-wayland    Measure active rendering separately from presentation'
	@echo 'make benchmark-wayland-uncapped  Measure continuous uncapped Wayland frames'
	@echo 'make benchmark-retained   Compare immediate/retained core time and allocation'
	@echo 'make loc                  Report source line counts with cloc'
	@echo 'make glfw-demo           Custom GLFW backend with ordinary widgets'
	@echo 'make tetris-demo         Raw backend Tetris (PLATFORM selects host)'
	@echo 'make test-modular-demos  Verify demo logic and module isolation'
	@echo 'make terminal-demo        Build and run the terminal demo'
	@echo 'make web-ecl-build        Compile the ECL / Emscripten browser demo'
	@echo 'PLATFORM=terminal|x11|wayland|win32|cocoa|web|web-ecl (auto-detected by default)'
	@echo 'Test-only platforms: core native gl. Options: SBCL, SBCL_FLAGS, PYTHON'

check-platform:
	@case ' $(TEST_PLATFORMS) ' in *' $(PLATFORM) '*) ;; \
	  *) echo 'Unknown PLATFORM=$(PLATFORM)' >&2; exit 2;; esac

ifeq ($(PLATFORM),web-ecl)
build: web-ecl-build
demo: web-ecl-demo
else
build: $(DEMO)
demo: $(DEMO)
	$(RUNNER) "$(DEMO)" $(RUN_ARGS)
endif

retained-demo: $(RETAINED_DEMO)
	$(RUNNER) "$(RETAINED_DEMO)" $(RUN_ARGS)

$(RETAINED_DEMO): $(SOURCES) | check-platform
	@case ' $(NATIVE_PLATFORMS) ' in *' $(PLATFORM) '*) ;; \
	  *) echo 'retained-demo needs a native PLATFORM (including terminal)' >&2; exit 2;; esac
	@mkdir -p build/bin
	LUI_DEMO=retained-demo LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build.lisp

manual-demo: $(MANUAL_DEMO)
	$(RUNNER) "$(MANUAL_DEMO)" $(RUN_ARGS)

$(MANUAL_DEMO): $(SOURCES) | check-platform
	@case ' $(NATIVE_PLATFORMS) ' in *' $(PLATFORM) '*) ;; \
	  *) echo 'manual-demo needs a native PLATFORM (including terminal)' >&2; exit 2;; esac
	@mkdir -p build/bin
	LUI_DEMO=manual-demo LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build.lisp

.PHONY: daw-demo test-daw
daw-demo: build/bin/daw-demo-$(PLATFORM)$(SUFFIX)
	$(RUNNER) "$<" $(RUN_ARGS)

build/bin/daw-demo-$(PLATFORM)$(SUFFIX): $(SOURCES) | check-platform
	@case ' $(NATIVE_PLATFORMS) ' in *' $(PLATFORM) '*) ;; \
	  *) echo 'daw-demo needs a native PLATFORM (including terminal)' >&2; exit 2;; esac
	@mkdir -p build/bin
	LUI_DEMO=daw-demo LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build.lisp

test-daw: build/daw-midi-test.so
	LUI_DAW_MIDI_LIBRARY="$(CURDIR)/build/daw-midi-test.so" \
		SDL_AUDIODRIVER=dummy SDL_VIDEODRIVER=dummy $(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
		--eval '(asdf:load-system "lui/daw-demo")' \
		--load tests/support.lisp --load tests/daw.lisp \
		--eval '(%lui.tests.daw:run-tests)' \
		--load tests/daw-editor.lisp \
		--eval '(%lui.tests.daw-editor:run-tests)' \
		--load tests/daw-files.lisp \
		--eval '(%lui.tests.daw-files:run-tests)' \
		--load tests/daw-audio.lisp \
		--eval '(%lui.tests.daw-audio:run-tests)'

build/daw-midi-test.so: tests/daw-midi.c
	@mkdir -p build
	$(CC) -shared -fPIC -Wall -Wextra -Werror -o "$@" "$<"

.PHONY: test-daw-midi-abi
test-daw: test-daw-midi-abi
test-daw-midi-abi: build/daw-midi-new-test.so
	LUI_DAW_MIDI_LIBRARY="$(CURDIR)/build/daw-midi-new-test.so" \
		SDL_AUDIODRIVER=dummy SDL_VIDEODRIVER=dummy $(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
		--eval '(asdf:load-system "lui/daw-demo")' \
		--load tests/support.lisp --load tests/daw.lisp \
		--eval '(%lui.tests.daw:test-native-midi)'

build/daw-midi-new-test.so: tests/daw-midi.c
	@mkdir -p build
	$(CC) -shared -fPIC -DDAW_NEW_ABI -Wall -Wextra -Werror -o "$@" "$<"

pdf pdf-demo: build/pdf-demo.pdf
ifeq ($(OS),Windows_NT)
	MSYS2_ARG_CONV_EXCL='*' cmd.exe /d /c start "" "build\pdf-demo.pdf"
else ifeq ($(shell uname -s),Darwin)
	open "$<"
else
	xdg-open "$<"
endif

build/pdf-demo.pdf: examples/pdf-demo.lisp scripts/setup.lisp lui.asd $(wildcard modules/*/*.lisp)
	@mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --load examples/pdf-demo.lisp

$(DEMO): $(SOURCES) | check-platform
	@mkdir -p build/bin
	LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build.lisp

docs: $(DOC_BIN)
	$(RUNNER) "$(DOC_BIN)" $(RUN_ARGS)

test-docs: build/docs.html
	LUI_DOCS_LIBRARY_ONLY=1 $(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
		--load scripts/docs-data.lisp --load tests/docs-data.lisp \
		--eval '(%lui.tests.docs-data:run-tests)' \
		--eval '(asdf:load-system "lui/debug")' \
		--load examples/docs.lisp --load tests/support.lisp --load tests/docs.lisp \
		--eval '(%lui.tests.docs:run-tests)'
	$(PYTHON) -u tests/docs-web.py

docs-html: build/docs.html

.PHONY: test-pages
test-pages: docs-pages
	$(PYTHON) tests/pages-web.py

docs-pages: build/docs.html build/daw.html build/segment.html web-ecl-build
	@mkdir -p docs/docs docs/demo docs/daw docs/segment-designer
	@cmp -s examples/pages.html docs/index.html || cp examples/pages.html docs/index.html
	@cmp -s build/docs.html docs/docs/index.html || cp build/docs.html docs/docs/index.html
	@cmp -s build/web-ecl/index.html docs/demo/index.html || cp build/web-ecl/index.html docs/demo/index.html
	@cmp -s build/daw.html docs/daw/index.html || cp build/daw.html docs/daw/index.html
	@cmp -s build/segment.html docs/segment-designer/index.html || cp build/segment.html docs/segment-designer/index.html

$(DOC_DATA): scripts/docs-data.lisp scripts/setup.lisp $(DOC_SOURCES)
	@mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp --load scripts/docs-data.lisp

build/docs.html: $(DOC_DATA) $(DOC_SOURCES) scripts/start-docs-web.lisp \
		scripts/build-web-ecl.sh scripts/build-web-ecl.lisp scripts/ecl-web-passes.txt \
		scripts/ecl-web-reader.lisp scripts/package-web-ecl.py \
		modules/04-backend/10-backend-ecl-emscripten.lisp scripts/ecl-web.c scripts/ecl-web.js \
		examples/web-ecl.html
	ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh docs

$(DOC_BIN): $(DOC_DATA) $(DOC_SOURCES) scripts/build-docs.lisp
	@mkdir -p build/bin
	LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build-docs.lisp

test-macos:
	$(MAKE) --no-print-directory test PLATFORM=cocoa

terminal-demo:
	$(MAKE) --no-print-directory demo PLATFORM=terminal

test-backend-web: test-bridge-invariants
	ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh backend
	$(PYTHON) tests/backend-web.py

.PHONY: web-ecl-toolchain web-ecl-build web-ecl-demo
web-ecl-toolchain:
	bash scripts/build-ecl-toolchain.sh

web-ecl-build:
	ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh

web-ecl-demo: web-ecl-build
	@echo 'Open http://localhost:$(PORT)/'
	$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build/web-ecl

test benchmark: check-platform
	@mkdir -p build/logs
	@log="build/logs/$@-$(PLATFORM)-$$(date +%Y%m%d-%H%M%S)-$$$$.log"; \
	{ echo "START $@ platform=$(PLATFORM) log=$$log"; \
	  $(MAKE) --no-print-directory loc; \
	  if $(MAKE) --no-print-directory $@-platform; then \
	    echo 'RESULT PASS platform=$(PLATFORM)'; \
	  else status=$$?; echo "RESULT FAIL platform=$(PLATFORM) exit=$$status"; \
	    exit "$$status"; fi; } 2>&1 | tee "$$log"

test-backend-modules:
	$(SBCL) $(SBCL_FLAGS) --load tests/backend-modules.lisp

test-modules:
	$(PYTHON) tests/demo-api.py
	$(SBCL) $(SBCL_FLAGS) --load tests/modules.lisp

test-core: test-modules
	@echo '[core] RUN'
	LUI_TEST=core $(SBCL) $(SBCL_FLAGS) --load scripts/test.lisp
	@echo '[core] PASS'

test-native: test-backend-modules
	@echo '[native] RUN'
	LUI_TEST=native $(SBCL) $(SBCL_FLAGS) --load scripts/test.lisp
	@echo '[native] PASS'

test-native-clipboard:
	LUI_TEST=native-clipboard $(SBCL) $(SBCL_FLAGS) --load scripts/test.lisp

.PHONY: test-native-ime
test-native-ime:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp --load tests/native-ime.lisp

test-fonts:
	$(SBCL) --script tests/font-search.lisp
ifeq ($(shell uname -s),Linux)
	LUI_FONT_TEST_MODE=darwin $(SBCL) --script tests/font-discovery-image.lisp
	@mkdir -p build/bin
	LUI_OUTPUT=build/bin/test-font-discovery $(SBCL) --script tests/font-discovery-image.lisp
	build/bin/test-font-discovery
endif

test-terminal-parity:
	$(PYTHON) -u tests/terminal-parity.py

test-platform: check-platform
ifeq ($(PLATFORM),web-ecl)
	ECL_WEB_APP=tests/web-ecl-app.lisp $(MAKE) --no-print-directory web-ecl-build
	$(PYTHON) -u tests/web-ecl.py
	$(PYTHON) -u tests/web-ecl-startup.py
else
	$(MAKE) --no-print-directory test-core
ifneq ($(filter $(PLATFORM),x11 wayland win32 cocoa gl native),)
	$(MAKE) --no-print-directory test-native
endif
ifeq ($(PLATFORM),terminal)
	LUI_TEST=terminal $(SBCL) $(SBCL_FLAGS) --load scripts/test.lisp
ifeq ($(OS),Windows_NT)
	@echo '[terminal PTY] SKIP: POSIX-only; portable core tested'
else
	@echo '[terminal PTY] RUN (installed SBCL)'
	$(PYTHON) -u tests/terminal.py --lisp sbcl
	@echo '[terminal PTY] PASS'
endif
else ifeq ($(PLATFORM),x11)
	@echo '[X11 windows] RUN (installed SBCL)'
	$(PYTHON) -u tests/x11.py
	@echo '[X11 windows] PASS'
else ifneq ($(filter $(PLATFORM),wayland win32 cocoa gl),)
	@echo '[$(PLATFORM)] RUN'
	LUI_TEST=$(PLATFORM) $(SBCL) $(SBCL_FLAGS) --load scripts/test.lisp
	@echo '[$(PLATFORM)] PASS'
endif
ifneq ($(filter $(PLATFORM),$(NATIVE_PLATFORMS)),)
ifeq ($(PLATFORM)-$(shell uname -s),cocoa-Linux)
	@echo '[saved executables] SKIP: AppKit requires macOS'
else
	$(MAKE) --no-print-directory test-executables
endif
endif
endif

# Test restored executables too: source-loading cannot catch stale C pointers.
test-executables: build
	@echo '[saved executables] RUN'
	$(RUNNER) "$(DEMO)" --smoke-test
	@echo '[saved executables] PASS'

loc:
	@mkdir -p build/logs
	cloc modules --by-file --report-file=build/logs/modules-loc.txt
	@cat build/logs/modules-loc.txt

benchmark-wayland-uncapped: export BENCH_UNCAPPED = 1
benchmark-wayland-uncapped: benchmark-wayland

benchmark-wayland: BENCH_FRAMES = 1300
benchmark-wayland: WARMUP = 260
benchmark-wayland:
	@mkdir -p build/logs
	PLATFORM=wayland LUI_BENCH_LIBRARY_ONLY=1 $(SBCL) $(SBCL_FLAGS) \
		--load scripts/benchmark-wayland.lisp 2>&1 | \
		tee "build/logs/benchmark-wayland-$$(date +%Y%m%d-%H%M%S)-$$$$.log"

benchmark-retained: BENCH_FRAMES = 2000
benchmark-retained: WARMUP = 300
benchmark-retained:
	@mkdir -p build/logs
	$(SBCL) $(SBCL_FLAGS) --load scripts/benchmark-retained.lisp 2>&1 | \
		tee "build/logs/benchmark-retained-$$(date +%Y%m%d-%H%M%S)-$$$$.log"

benchmark-platform: check-platform
ifeq ($(PLATFORM),web-ecl)
	$(MAKE) --no-print-directory web-ecl-build
	$(PYTHON) -u tests/benchmark-web.py
else
	$(SBCL) $(SBCL_FLAGS) --load scripts/benchmark.lisp
endif

.PHONY: lint
lint:
	$(PYTHON) scripts/lint.py

.PHONY: glfw-demo tetris-demo test-modular-demos
glfw-demo:
	LUI_MODULAR_DEMO=glfw \
	  LUI_SMOKE_TEST=$(if $(filter --smoke-test,$(RUN_ARGS)),1,0) \
	  $(SBCL) $(SBCL_FLAGS) --load scripts/run-modular-demo.lisp

tetris-demo:
	LUI_MODULAR_DEMO=tetris \
	  LUI_SMOKE_TEST=$(if $(filter --smoke-test,$(RUN_ARGS)),1,0) \
	  $(SBCL) $(SBCL_FLAGS) --load scripts/run-modular-demo.lisp

test-modular-demos:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
	  --eval '(asdf:load-system "lui/tetris-demo")' --load tests/tetris-demo.lisp
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
	  --eval '(asdf:load-system "lui/glfw-demo")' --load tests/glfw-demo.lisp

.PHONY: daw-web-build test-daw-web
daw-web-build: build/daw.html

build/daw.html: $(DOC_SOURCES) scripts/build-web-ecl.sh scripts/build-web-ecl.lisp \
        scripts/ecl-web-passes.txt \
        scripts/start-daw-web.lisp scripts/daw-web.c scripts/daw-web.js \
        scripts/files-web.c scripts/files-web.js \
        scripts/ecl-web.c scripts/ecl-web.js scripts/ecl-web-reader.lisp \
        scripts/package-web-ecl.py examples/web-ecl.html
	ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh daw

test-daw-web: build/daw.html
	$(PYTHON) tests/daw-web.py

.PHONY: test-fuzz
test-fuzz:
	FUZZ_SEED="$(FUZZ_SEED)" FUZZ_CASES="$(FUZZ_CASES)" $(SBCL) $(SBCL_FLAGS) \
		--load scripts/setup.lisp --eval '(asdf:load-system "lui/core")' \
		--load tests/fuzz.lisp --load scripts/fuzz.lisp

.PHONY: test-coverage
test-coverage:
	@mkdir -p build/coverage
	ASDF_OUTPUT_TRANSLATIONS='(:output-translations (t ("$(CURDIR)/build/coverage-cache/" :implementation)) :ignore-inherited-configuration)' \
		FUZZ_SEED="$(FUZZ_SEED)" FUZZ_CASES="$(FUZZ_CASES)" COVERAGE_HOST="$(COVERAGE_HOST)" \
		$(SBCL) $(SBCL_FLAGS) --load scripts/coverage.lisp
	$(PYTHON) scripts/coverage-summary.py

.PHONY: test-bridge-invariants
test-bridge-invariants:
	node tests/bridge-invariants.js

.PHONY: test-os-invariants
test-os-invariants:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp --load tests/os-invariants.lisp

.PHONY: test-stress-invariants
test-stress-invariants:
	FUZZ_SEED="$(FUZZ_SEED)" FUZZ_CASES="$(FUZZ_CASES)" $(SBCL) $(SBCL_FLAGS) \
		--load scripts/setup.lisp --load tests/stress-invariants.lisp

.PHONY: test-bridge-fuzz
test-bridge-fuzz:
	FUZZ_SEED="$(FUZZ_SEED)" FUZZ_CASES="$(FUZZ_CASES)" node tests/bridge-fuzz.js

.PHONY: test-ui-fuzz
test-ui-fuzz:
	FUZZ_SEED="$(FUZZ_SEED)" FUZZ_CASES="$(FUZZ_CASES)" $(SBCL) $(SBCL_FLAGS) \
		--load scripts/setup.lisp --load tests/ui-fuzz.lisp

.PHONY: test-ui-mutations
test-ui-mutations:
	UI_FUZZ_LIBRARY_ONLY=1 UI_FUZZ_PIXELS=1 $(SBCL) $(SBCL_FLAGS) \
		--load scripts/setup.lisp --load tests/ui-mutations.lisp

# Invariant/fuzz suites compile checked libraries without contaminating release FASLs.
DEBUG_TEST_TARGETS = test-modules test-backend-modules test-core test-native test-native-clipboard test-native-ime \
                     test-fuzz test-coverage test-os-invariants test-stress-invariants \
                     test-ui-fuzz test-ui-mutations
$(DEBUG_TEST_TARGETS): SBCL_FLAGS += --eval '(pushnew :lui-debug *features*)'
$(DEBUG_TEST_TARGETS): ASDF_OUTPUT_TRANSLATIONS = (:output-translations (t ("$(CURDIR)/build/debug-cache/" :implementation)) :ignore-inherited-configuration)

.PHONY: test-debug-feature
test-debug-feature:
	SBCL="$(SBCL)" $(PYTHON) tests/debug-feature.py

.PHONY: segment-designer
segment-designer: build/bin/segment-designer-$(PLATFORM)$(SUFFIX)
	$(RUNNER) "$<" $(RUN_ARGS)

build/bin/segment-designer-$(PLATFORM)$(SUFFIX): $(SOURCES) | check-platform
	@case '$(PLATFORM)' in x11|wayland|cocoa|win32) ;; *) echo 'segment-designer needs a graphical native PLATFORM' >&2; exit 2;; esac
	@mkdir -p build/bin
	LUI_DEMO=segment-designer LUI_OUTPUT="$@" $(SBCL) $(SBCL_FLAGS) --load scripts/build.lisp

.PHONY: test-segment-designer
test-segment-designer:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
	  --eval '(asdf:load-system "lui/segment-designer")' \
	  --load tests/support.lisp --load tests/segment-designer.lisp \
	  --eval '(%lui.tests.segment-designer:run-tests)'

.PHONY: test-segment-designer-native
test-segment-designer-native:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp \
	  --eval '(asdf:load-system "lui/native")' \
	  --eval '(asdf:load-system "lui/segment-designer")' \
	  --load tests/support.lisp --load tests/segment-designer.lisp \
	  --eval '(%lui.tests.segment-designer:test-native-layout)'

.PHONY: segment-web-build test-segment-web
segment-web-build: build/segment.html

build/segment.html: $(DOC_SOURCES) scripts/build-web-ecl.sh scripts/build-web-ecl.lisp \
        scripts/ecl-web-passes.txt \
        scripts/start-segment-web.lisp scripts/files-web.c scripts/files-web.js \
        scripts/ecl-web.c scripts/ecl-web.js scripts/ecl-web-reader.lisp \
        scripts/package-web-ecl.py examples/web-ecl.html
	ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh segment

test-segment-web: build/segment.html
	$(PYTHON) tests/segment-web.py

.PHONY: test-web-gc-roots test-segment-web-gc
test-web-gc-roots:
	node tests/web-gc-roots.js

test-segment-web-gc: test-web-gc-roots
	WEB_GC_STRESS=1 ECL="$(ECL)" EMCC="$(EMCC)" ECL_WASM="$(ECL_WASM)" PYTHON="$(PYTHON)" \
		bash scripts/build-web-ecl.sh segment
	WEB_GC_STRESS=1 SEGMENT_WEB_HTML=build/segment-gc-stress.html $(PYTHON) tests/segment-web.py \
		SegmentWebTests.test_drag_add_points_and_freehand SegmentWebTests.test_mobile_layout

.PHONY: test-files
test-files:
	$(SBCL) $(SBCL_FLAGS) --load scripts/setup.lisp --eval '(asdf:test-system "lui/files")' \
	  --eval '(assert (null (find-package :lui)))'
	$(SBCL) --script tests/files-web.lisp
