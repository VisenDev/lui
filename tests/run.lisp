(defpackage #:%lui.tests.run
  (:use #:cl))

(in-package #:%lui.tests.run)

;; Source-loading runner for implementations without a configured ASDF registry.

(dolist (file '("modules/protocols/package.lisp"
    "modules/protocols/01-fn.lisp"
                "modules/protocols/02-conditions.lisp"
                "modules/key/package.lisp"
    "modules/key/02-key.lisp"
                "modules/protocols/03-text.lisp"
    "modules/protocols/04-runtime.lisp"
    "modules/protocols/05-geometry.lisp"
    "modules/protocols/06-session.lisp"
    "modules/protocols/07-font.lisp"
    "modules/protocols/08-renderer.lisp"
                "modules/immediate/package.lisp"
    "modules/immediate/04-layout.lisp"
                "modules/immediate/05-frame.lisp"
                "modules/immediate/06-widgets.lisp"
                "modules/immediate/07-palette.lisp"
                "modules/immediate/08-toolkit.lisp"
                "modules/immediate/session.lisp"
    "modules/immediate/09-lui.lisp"
                "modules/immediate/10-interaction.lisp"
                "modules/immediate/11-glass.lisp"
                "modules/immediate/12-motif.lisp"
                "modules/immediate/13-macos.lisp"
                "modules/immediate/14-qt.lisp"
                "modules/immediate/15-garnet.lisp"
    "modules/immediate/draw.lisp"
                "tests/support.lisp"
                "tests/core.lisp"))
  (load file))

(%lui.tests.core:run-tests)

(load "tests/widgets.lisp")
(load "tests/composition.lisp")

(%lui.tests.widgets:run-tests)

(load "tests/interaction.lisp")
(%lui.tests.interaction:run-tests)

(load "examples/seven-model.lisp")
(load "modules/immediate/16-debug.lisp")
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

(load "modules/retained/package.lisp")
(load "modules/retained/17-retained.lisp")
(load "tests/retained.lisp")
(%lui.tests.retained:run-tests)

(load "examples/retained-demo.lisp")
(load "tests/retained-demo.lisp")
(%lui.tests.retained-demo:run-tests)
