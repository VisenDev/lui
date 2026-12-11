;; Fresh-process XIM protocol checks; no display or running input method needed.
(asdf:load-system "lui/x11")
(defpackage #:%lui.tests.native-ime (:use #:cl))
(in-package #:%lui.tests.native-ime)

(defun check-x11-lookup ()
  "Check UTF-8 commits, overflow retries and undefined keysym/status outputs."
  (let* ((lookup (find-symbol "X11-UTF8-LOOKUP" :lui.backend))
         (decode (find-symbol "X11-LOOKUP-KEY" :lui.backend))
         (original (symbol-function lookup))
         (text (concatenate 'string (make-string 100 :initial-element #\λ) "日本語😀"))
         (calls 0)
         (result 2))
    (unwind-protect
         (progn
           (setf (symbol-function lookup)
                 (lambda (context event buffer size keysym status)
                   (declare (ignore context event))
                   (incf calls)
                   (setf (cffi:mem-ref keysym :ulong) #xdeadbeef)
                   (cffi:with-foreign-string ((bytes count) text
                                              :encoding :utf-8)
                     (cond
                       ((< size (1- count))
                        (setf (cffi:mem-ref status :int) -1))
                       (t
                        (setf (cffi:mem-ref status :int) result)
                        (dotimes (index (1- count))
                          (setf (cffi:mem-aref buffer :uint8 index)
                                (cffi:mem-aref bytes :uint8 index)))))
                     (1- count))))
           (multiple-value-bind (decoded symbol)
               (funcall decode (cffi:null-pointer) (cffi:make-pointer 1))
             (assert (string= text decoded))
             (assert (zerop symbol))
             (assert (= calls 2)))
           (setf result 1)
           (multiple-value-bind (decoded symbol)
               (funcall decode (cffi:null-pointer) (cffi:make-pointer 1))
             (assert (string= "" decoded))
             (assert (zerop symbol)))
           (setf result 3)
           (multiple-value-bind (decoded symbol)
               (funcall decode (cffi:null-pointer) (cffi:make-pointer 1))
             (assert (string= "" decoded))
             (assert (= #xdeadbeef symbol))))
      (setf (symbol-function lookup) original))))

(defun check-x11-invalid-lookup ()
  "Reject invalid foreign counts/statuses before reading uninitialized bytes or retrying."
  (let* ((lookup (find-symbol "X11-UTF8-LOOKUP" :lui.backend))
         (decode (find-symbol "X11-LOOKUP-KEY" :lui.backend))
         (original (symbol-function lookup)))
    (unwind-protect
         (dolist (case '((2 -1) (2 65) (-1 64) (-1 -1) (0 0) (5 0)))
           (setf (symbol-function lookup)
                 (lambda (context event buffer size keysym status)
                   (declare (ignore context event buffer size keysym))
                   (setf (cffi:mem-ref status :int) (first case))
                   (second case)))
           (assert
            (handler-case
                (progn (funcall decode (cffi:null-pointer) (cffi:make-pointer 1)) nil)
              (lui.protocols:backend-error (condition)
                (and (eq :x11 (lui.protocols:error-backend condition))
                     (eq :lookup-key (lui.protocols:error-operation condition)))))))
      (setf (symbol-function lookup) original))))

(check-x11-invalid-lookup)
(check-x11-lookup)
(format t "XIM UTF-8, long commits and status handling passed.~%")
