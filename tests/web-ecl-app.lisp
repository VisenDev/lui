(defpackage #:%lui.tests.web-ecl-app
  (:use #:cl))
(in-package #:%lui.tests.web-ecl-app)

;; Compiled test entry point: the ordinary gallery remains the default page.
;; The fixture exercises editing, Unicode, GC, and teardown without evaluating
;; test Lisp in the browser or depending on JSCL's object representation.
(defvar *app* nil)
(defvar *count* 0)

(defun check-bridge ()
  (let* ((lui.backend:*ecl-owner* (list :bridge-check))
         (object (lui.backend:ecl-new (lui.backend:ecl-global
              "Object")))
         (nested (lui.backend:ecl-new (lui.backend:ecl-global
              "Object")))
         (opaque (list :lisp-object)))
    (unwind-protect
         (progn
           (assert (eq (lui.backend:ecl-global "window")
                       (lui.backend:ecl-global "window")))
           (assert (eq :undefined (lui.backend:ecl-oget object "missing")))
           (setf (lui.backend:ecl-oget object "nested") nested
                 (lui.backend:ecl-oget object "opaque") opaque)
           (assert (eq opaque (lui.backend:ecl-oget object "opaque")))
           (dolist (value (list 0 -42 1.25d0 :null :true :false :undefined
                               "café 漢字 😀" (string (code-char 0))))
             (setf (lui.backend:ecl-oget object "nested" "value") value)
             (assert (equalp value
                             (lui.backend:ecl-oget object "nested"
                  "value"))))
           ;; A synchronous browser call reenters Lisp, which calls JS again.
           (setf (lui.backend:ecl-oget object "callback")
                 (lambda (value)
                   (setf (lui.backend:ecl-oget object "nested" "value")
                value)))
           (lui.backend:ecl-invoke (lui.backend:ecl-oget object "callback") "nested")
           (assert (equal "nested"
                          (lui.backend:ecl-oget object "nested" "value")))
           (assert (handler-case
                       (progn (lui.backend:ecl-invoke 123) nil)
                     (error () t))))
      (lui.backend:ecl-release-owner lui.backend:*ecl-owner*))))

(check-bridge)

(defun draw-fixture ()
  (lui:with-toolkit (:qt)
    (lui:column (:width (lui:grow) :gap 8)
      (let ((value
            (lui:text-field
              :id 0
              :default-value "initial"
              :width (lui:grow)
              :accessible-name "Fixture text")))
        (lui:label (format nil "Value: ~A" value)))
      (when (lui:button "Increment" :id :count) (incf *count*))
      (lui:label (format nil "Count: ~D" *count*))
      (when (lui:button "Collect garbage" :id :gc)
        (ext:gc t)
        (setf (lui.backend:ecl-oget (lui.backend:ecl-global "window") "eclLiveRoots")
              (hash-table-count lui.backend:*ecl-roots*))))))

(if (equal (lui.backend:ecl-oget (lui.backend:ecl-global "location") "search")
           "?fixture")
    (progn
      (setf *app* (lui:run #'draw-fixture :width 500 :height 300))
      (setf (lui.backend:ecl-oget (lui.backend:ecl-global "window") "eclUnmount")
            (lambda ()
              (lui.backend:web-unmount *app*)
              (setf *app* nil)
              (ext:gc t)
              (setf (lui.backend:ecl-oget (lui.backend:ecl-global "window")
                                     "eclRemainingRoots")
                    (hash-table-count lui.backend:*ecl-roots*)))))
    (%lui.example.demo:main))
