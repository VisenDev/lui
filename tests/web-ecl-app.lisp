(defpackage #:%lui.tests.web-ecl-app
  (:use #:cl))
(in-package #:%lui.tests.web-ecl-app)

;; Compiled test entry point: the ordinary gallery remains the default page.
;; The fixture exercises editing, Unicode, GC, and teardown without evaluating
;; test Lisp in the browser or depending on JSCL's object representation.
(defvar *app* nil)
(defvar *count* 0)

(let ((cleaned nil))
  (assert (eq :escaped
              (catch 'exit
                (unwind-protect
                     (funcall (lambda () (throw 'exit :escaped)))
                  (setf cleaned t)))))
  (assert cleaned))

(defun checked-box-x (object)
  "Exercise checked compiler-expanded structure access in the wasm bundle."
  (lui.protocols:box-x object))

(assert (= 7 (checked-box-x (lui.protocols:box-make :x 7))))
(assert (handler-case (progn (checked-box-x "wrong structure") nil)
          (type-error () t)))

(defun checked-element-content (object)
  "Exercise checked readers in the application package as well as protocols."
  (lui:element-content object))

(assert (eq :checked (checked-element-content (lui:make-element :content :checked))))
(assert (handler-case (progn (checked-element-content "wrong structure") nil)
          (type-error () t)))

(defun check-bridge-failure-cleanup ()
  "Argument conversion and unsupported results must release their bridge frames."
  (let* ((frames (lui.backend:ecl-global "LuiECL:frames"))
         (before (lui.backend:ecl-oget frames "size")))
    ;; Force ECL-TO-INT to reject an object handle before JS execution.
    (assert (handler-case
                (progn
                  (lui.backend:ecl-call-global
                   "Array" (lui.backend::ecl-make-reference :id (expt 2 100)))
                  nil)
              (error () t)))
    (assert (= before (lui.backend:ecl-oget frames "size")))
    (assert (handler-case
                (progn (lui.backend:ecl-call-global "BigInt" "123") nil)
              (error () t)))
    (assert (= before (lui.backend:ecl-oget frames "size")))
    (assert (= 3 (lui.backend:ecl-call-global "Math:abs" -3)))))

(check-bridge-failure-cleanup)

(defun check-bridge-batches ()
  "Transport multiple chunks, long Unicode strings, and rooted Lisp values."
  (let* ((text (concatenate 'string (make-string 2048 :initial-element #\é)
                            (string (code-char 0)) "漢字 😀"))
         (opaque (list :batched-object))
         (arguments (loop for i below 40 collect
                          (case (mod i 4)
                            (0 text) (1 i) (2 opaque) (3 :false))))
         (array (apply #'lui.backend:ecl-call-global "Array" arguments)))
    (ext:gc t)
    (assert (= 40 (lui.backend:ecl-oget array "length")))
    (loop for expected in arguments for index from 0 do
          (assert (equal expected (lui.backend:ecl-oget array index))))))

(defun check-bridge ()
  (let* ((lui.backend:*ecl-owner* (list :bridge-check))
         (object (lui.backend:ecl-new (lui.backend:ecl-global "Object")))
         (nested (lui.backend:ecl-new (lui.backend:ecl-global "Object")))
         (opaque (list :lisp-object)))
    (unwind-protect
         (progn
           (check-bridge-batches)
           (dotimes (i 40)
             (declare (ignorable i))
             (assert (= 1 (length (multiple-value-list (lui.backend:ecl-global "window"))))))
           (assert (eq (lui.backend:ecl-global "window") (lui.backend:ecl-global "window")))
           (assert (eq :undefined (lui.backend:ecl-oget object "missing")))
           (setf (lui.backend:ecl-oget object "nested") nested
                 (lui.backend:ecl-oget object "opaque") opaque)
           (assert (eq opaque (lui.backend:ecl-oget object "opaque")))
           (dolist (value (list 0 -42 1.25d0 :null :true :false :undefined "café 漢字 😀" (string (code-char 0))))
             (setf (lui.backend:ecl-oget object "nested" "value") value)
             (assert (equalp value (lui.backend:ecl-oget object "nested" "value"))))
           ;; A synchronous browser call reenters Lisp, which calls JS again.
           (setf (lui.backend:ecl-oget object "callback")
                 (lambda (value)
                   (setf (lui.backend:ecl-oget object "nested" "value")
                         value)))
           (lui.backend:ecl-invoke (lui.backend:ecl-oget object "callback") "nested")
           (assert (equal "nested" (lui.backend:ecl-oget object "nested" "value")))
           (assert (equal "123" (lui.backend:ecl-call-global "String" 123)))
           (assert (equal "SPAN"
                          (lui.backend:ecl-oget
                           (lui.backend:ecl-call-global "document:createElement"
                                                        "span") "tagName")))
           (assert (handler-case
                       (progn (lui.backend:ecl-call-global "missingFunction") nil)
                     (error () t)))
           (assert (handler-case
                       (progn (lui.backend:ecl-invoke 123) nil)
                     (error () t))))
      (lui.backend:ecl-release-owner lui.backend:*ecl-owner*))))

(check-bridge)

(defun draw-fixture ()
  (lui:with-toolkit (lui.toolkit:qt)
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

(if (equal (lui.backend:ecl-oget (lui.backend:ecl-global "location") "search") "?fixture")
    (progn
      (setf *app* (lui:run #'draw-fixture :width 500 :height 300))
      (setf (lui.backend:ecl-oget (lui.backend:ecl-global "window") "eclUnmount")
            (lambda ()
              (lui.backend:web-unmount *app*)
              (setf *app* nil)
              (ext:gc t)
              (setf (lui.backend:ecl-oget (lui.backend:ecl-global "window") "eclRemainingRoots")
                    (hash-table-count lui.backend:*ecl-roots*)))))
    (%lui.example.demo:main))
