(error "JSCL structure-specialized generics are unsupported; use make web-ecl-build.")

(defpackage #:%lui.build.web
  (:use #:cl))

(in-package #:%lui.build.web)

(jscl:compile-application
 '("modules/protocols/package.lisp"
    "modules/protocols/01-fn.lisp"
   "modules/protocols/02-conditions.lisp"
   "modules/protocols/02-key.lisp"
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
   "modules/immediate/16-debug.lisp"
   "modules/backend/package.lisp"
    "modules/backend/backend-common.lisp"
    "modules/immediate/paint-glass.lisp"
    "modules/immediate/paint-motif.lisp"
    "modules/immediate/paint-macos.lisp"
    "modules/immediate/paint-qt.lisp"
    "modules/immediate/paint-garnet.lisp"
   "modules/backend/backend-common-web.lisp"
    "modules/immediate/web-input.lisp"
    "modules/immediate/web-ui.lisp"
   "examples/seven-model.lisp" "examples/seven-circles.lisp"
   "examples/seven-cells.lisp" "examples/seven.lisp"
   "examples/demo.lisp" "scripts/start-demo.lisp")
 "build/lui-web.js")
