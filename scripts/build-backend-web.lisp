(error "JSCL structure-specialized generics are unsupported; use make web-ecl-build.")

(defpackage #:%lui.build-backend-web
  (:use #:cl))
(in-package #:%lui.build-backend-web)

;; Deliberately exclude all immediate and retained sources.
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
   "modules/backend/package.lisp"
    "modules/backend/backend-common.lisp"
   "modules/backend/backend-common-web.lisp"
   "tests/backend-web-app.lisp")
 "build/lui-backend-web.js")
