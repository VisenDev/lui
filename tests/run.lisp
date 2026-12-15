(defpackage #:%lui.tests.run
  (:use #:cl))

(in-package #:%lui.tests.run)

(pushnew :lui-debug *features*)

;; Source-loading runner for implementations without a configured ASDF registry.

(dolist (file '("modules/01-protocols/01-package.lisp"
                "modules/01-protocols/02-fn.lisp"
                "modules/01-protocols/03-conditions.lisp"
                "modules/02-key/01-package.lisp"
                "modules/02-key/02-key.lisp"
                "modules/01-protocols/04-text.lisp"
                "modules/01-protocols/05-runtime.lisp"
                "modules/01-protocols/06-geometry.lisp"
                "modules/01-protocols/07-session.lisp"
                "modules/01-protocols/08-font.lisp"
                "modules/01-protocols/09-renderer.lisp"
                "modules/02-toolkit/01-package.lisp"
                "modules/03-immediate/01-package.lisp"
                "modules/03-immediate/02-layout.lisp"
                "modules/03-immediate/03-frame.lisp"
                "modules/03-immediate/04-widgets.lisp"
                "modules/03-immediate/05-palette.lisp"
                "modules/03-immediate/06-toolkit.lisp"
                "modules/03-immediate/07-session.lisp"
                "modules/03-immediate/08-lui.lisp"
                "modules/03-immediate/09-interaction.lisp"
                "modules/03-immediate/10-glass.lisp"
                "modules/03-immediate/11-motif.lisp"
                "modules/03-immediate/12-macos.lisp"
                "modules/03-immediate/13-qt.lisp"
                "modules/03-immediate/14-garnet.lisp"
                "modules/03-immediate/15-draw.lisp"
                "tests/support.lisp"
                "tests/core.lisp"))
  (load file))

(load "tests/enum.lisp")

(%lui.tests.core:run-tests)

(load "tests/widgets.lisp")

(%lui.tests.widgets:run-tests)

(load "tests/interaction.lisp")
(%lui.tests.interaction:run-tests)

(load "tests/fuzz.lisp")
(%lui.tests.fuzz:run-tests)
(load "tests/invariants.lisp")
(%lui.tests.invariants:run-tests)

(load "examples/seven-model.lisp")
(load "modules/03-immediate/21-debug.lisp")
(load "tests/debug.lisp")
(%lui.tests.debug:run-tests)

(load "examples/seven-circles.lisp")
(load "examples/seven-cells.lisp")
(load "examples/seven.lisp")
(load "examples/demo.lisp")
(load "examples/manual-demo.lisp")
(load "tests/gallery.lisp")
(%lui.tests.gallery:run-tests)

(load "tests/seven-model.lisp")
(%lui.tests.seven.model:run-tests)
(load "tests/seven.lisp")
(%lui.tests.seven:run-tests)

(load "tests/seven-circles.lisp")
(%lui.tests.seven.circles:run-tests)
(load "tests/seven-cells.lisp")
(%lui.tests.seven.cells:run-tests)

(load "modules/06-retained/01-package.lisp")
(load "modules/06-retained/02-retained.lisp")
(load "tests/retained.lisp")
(%lui.tests.retained:run-tests)

(load "examples/retained-demo.lisp")
(load "tests/retained-demo.lisp")
(%lui.tests.retained-demo:run-tests)
