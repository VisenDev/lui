;;; Loaded in fresh processes by debug-feature.py with separate compiled caches.
(load "scripts/setup.lisp")
(asdf:load-system "lui/retained")
(asdf:load-system "lui/font")
(load "tests/support.lisp")

(defpackage #:%lui.tests.debug-feature (:use #:cl))
(in-package #:%lui.tests.debug-feature)

(defun rejected-p (thunk)
  "Return whether an operation was rejected by an assertion."
  (handler-case (progn (funcall thunk) nil)
    (error () t)))

(defun check-feature-mode ()
  "Exercise actual compiled library checks and valid frames in both modes."
  (let ((debug-p (not (null (member :lui-debug *features*))))
        (context (%lui.tests.support:make-test-context)))
    ;; Invalid percentages are assertion-only validation, safe to construct here.
    (assert (eq debug-p (rejected-p (lambda () (lui:percent 2)))))
    ;; Non-assertion error handling must remain enabled in release builds.
    (assert (rejected-p (lambda () (lui.protocols:backend-check-rates 0 -1))))
    (let ((tree (lui.retained:make-column
                 :children (list (lui.retained:make-label "Hello")
                                 (lui.retained:make-text-field :default-value "Retained")))))
      (dotimes (frame 3)
        (lui:call-with-frame context 100 50 (lambda () (lui.retained:draw tree))))
      (assert (lui:context-root context)))
    ;; Poison helper entry points to prove release callers omit the calls, rather
    ;; than merely invoking empty validators. Debug callers must reach each one.
    (dolist (probe
              (list (cons 'lui::check-resolved-sizing
                          (lambda () (lui::resolve-sizing (lui:fit))))
                    (cons 'lui::check-editor-state
                          (lambda () (lui::edit-text "abc" (lui::make-edit-state) #())))
                    (cons 'lui.retained::check-child-list
                          (lambda ()
                            (lui:call-with-frame context 100 50
                              (lambda () (lui.retained:draw nil)))))))
      (let ((original (symbol-function (car probe)))
            (reached nil))
        (unwind-protect
             (progn
               (setf (symbol-function (car probe))
                     (lambda (&rest arguments)
                       (declare (ignore arguments))
                       (setf reached t)
                       (values)))
               (funcall (cdr probe))
               (assert (eq reached debug-p)))
          (setf (symbol-function (car probe)) original))))
    (let* ((font (lui.protocols:font-open nil 16))
           (original (symbol-function 'lui.font::native-check-font))
           (calls 0))
      (unwind-protect
           (progn
             (setf (symbol-function 'lui.font::native-check-font)
                   (lambda (font)
                     (incf calls)
                     (funcall original font)))
             (assert (plusp (lui.protocols:font-text-width font "Native text")))
             (assert (eq debug-p (plusp calls))))
        (setf (symbol-function 'lui.font::native-check-font) original)
        (lui.protocols:font-close font)))
    (format t "DEBUG-FEATURE ~A PASS~%" (if debug-p "enabled" "disabled"))))

(check-feature-mode)
