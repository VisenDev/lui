(defpackage #:%lui.tests.files
  (:use #:cl)
  (:export #:run-tests))
(in-package #:%lui.tests.files)

(defun run-tests ()
  "Check the optional native provider without loading UI or opening a desktop dialog."
  (let ((received :not-called)
        (lui.files::*picker*
         (lambda (open-p title default type)
           (assert (not open-p))
           (assert (string= title "Save design"))
           (assert (pathnamep default))
           (assert (string= type "lisp"))
           #P"chosen-design")))
    (lui.files:request-file nil "Save design" "default.lisp" "lisp"
                           (lambda (path) (setf received path)))
    (assert (equal received #P"chosen-design.lisp"))
    (assert (not (lui.files:poll-files))))
  (let ((received :not-called)
        (lui.files::*picker* (lambda (&rest args) (declare (ignore args)) nil)))
    (lui.files:request-file t "Open" "default.lisp" "lisp" (lambda (path) (setf received path)))
    (assert (null received)))
  (let ((called nil)
        (lui.files::*picker* (lambda (&rest args) (declare (ignore args)) (error "Provider failure"))))
    (handler-case
        (progn
          (lui.files:request-file t "Open" "default.lisp" "lisp"
                                 (lambda (path) (declare (ignore path)) (setf called t)))
          (error "Expected a file service error"))
      (lui.files:file-service-error (condition)
        (assert (eq :request-file (lui.protocols:error-operation condition)))))
    (assert (not called)))
  (assert (string= "\"a\\\"b\\\\c\"" (lui.files::apple-string "a\"b\\c")))
  (assert (search "on error number -128"
                  (lui.files::macos-script nil "Save" #P"/tmp/design.lisp" "lisp")))
  (format t "Optional file service tests passed.~%"))
