(defpackage #:%lui.build.docs (:use #:cl))
(in-package #:%lui.build.docs)

(load "scripts/setup.lisp")
(defparameter *platform* (uiop:getenv "PLATFORM"))
(asdf:load-system (concatenate 'string "lui/" *platform*))
(cond ((string= *platform* "terminal") (asdf:load-system "lui/terminal-ui"))
      ((not (string= *platform* "core")) (asdf:load-system "lui/graphics")))
(asdf:load-system "lui/debug")
(load "examples/docs.lisp")
(load "build/docs-data.lisp")

(defun main ()
  (let ((backend (intern (string-upcase *platform*) :keyword)))
    (if (member "--smoke-test" (uiop:command-line-arguments) :test #'string=)
        (lui:run (%lui.docs:make-docs) :backend backend :interactive nil)
        (%lui.docs:main :backend backend))))

(sb-ext:save-lisp-and-die (uiop:getenv "LUI_OUTPUT")
                          :toplevel #'main :executable t
                          :save-runtime-options t)
