(defpackage #:%lui.test
  (:use #:cl))
(in-package #:%lui.test)

(load "scripts/setup.lisp")

(let ((test (uiop:getenv "LUI_TEST")))
  (cond
    ((string= test "core")
     (asdf:test-system "lui/core")
     (asdf:load-system "lui/backend-base")
     (load "modules/04-backend/08-backend-host.lisp")
     (load "tests/host.lisp"))
    ((string= test "native") (asdf:test-system "lui/native") (load "tests/win32-keys.lisp"))
    ((string= test "native-clipboard") (load "tests/native-clipboard.lisp"))
    ((string= test "terminal") (asdf:test-system "lui/terminal"))
    ((member test '("wayland" "win32" "cocoa" "gl") :test #'string=)
     #+darwin
     (when (string= test "cocoa")
       (uiop:run-program '("sw_vers") :output t)
       (format t "Lisp: ~A ~A~%" (lisp-implementation-type) (lisp-implementation-version)))
     (asdf:load-system (concatenate 'string "lui/" test))
     (asdf:load-system "lui/demo")
     (asdf:load-system "lui/graphics")
     (when (string= test "wayland") (load "tests/support.lisp"))
     (when (string= test "gl") (load "tests/render-support.lisp"))
     (load (format nil "tests/~A.lisp" test)))
    (t (error "Unknown test platform ~S." test))))
