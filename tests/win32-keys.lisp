(defpackage #:%lui.tests.win32-keys
  (:use #:cl))
(in-package #:%lui.tests.win32-keys)

(defun load-key-translator ()
  "Load the production's pure key functions on hosts without Windows DLLs."
  (let ((package (find-package :lui.backend)))
    (unless (and package (fboundp (find-symbol "WIN32-KEY-INPUT" package)))
      (let ((*package* *package*))
        (with-open-file (stream "modules/backend/backend-win32.lisp")
          (loop :for form := (read stream nil stream)
                :until (eq form stream)
                :do (cond
                      ((member (first form) '(defpackage in-package))
                       (eval form))
                      ((and (eq (first form) 'lui.protocols:fn)
                            (consp (second form))
                            (member (symbol-name (first (second form)))
                                    '("WIN32-KEY-NAME" "WIN32-KEY-INPUT") :test #'string=))
                       (eval form)))))))))

(load-key-translator)

(defun run-tests ()
  "Reject virtual-key/ASCII collisions while retaining genuine chords."
  (let ((translate (symbol-function (find-symbol "WIN32-KEY-INPUT" :lui.backend))))
    (dolist (editing '(nil t))
      (assert (eq lui.protocols:key-kb-menu
                  (lui.protocols:event-key
                   (funcall translate 93 nil nil nil editing))))
      (assert (lui.protocols:event-shortcut-p
               (funcall translate 121 nil nil t editing)
               lui.protocols:key-f10 :shift t))
      (dolist (entry '((36 . lui.protocols:key-home) (35 . lui.protocols:key-end)
                       (38 . lui.protocols:key-up) (40 . lui.protocols:key-down)
                       (46 . lui.protocols:key-delete)))
        (dolist (shift '(nil t))
          (let ((event (funcall translate (car entry) t nil shift editing)))
            (assert (eq (cdr entry) (lui.protocols:event-key event)))
            (assert (= (if shift 3 2) (lui.protocols:event-modifiers event)))))))
    ;; Unsupported F keys/navigation must never alias Ctrl+letters/digits.
    (dolist (code (append '(33 34 45) (loop :for code :from 112 :to 135
                                           :unless (= code 121)
                                           :collect code)))
      (assert (null (funcall translate code t nil nil nil))))
    (dolist (entry '((48 . lui.protocols:key-zero) (57 . lui.protocols:key-nine)
                     (65 . lui.protocols:key-a) (83 . lui.protocols:key-s) (90 . lui.protocols:key-z)))
      (assert (lui.protocols:event-shortcut-p
               (funcall translate (car entry) t nil nil nil)
               (cdr entry) :control t)))
    (assert (eq lui.protocols:key-home
                (lui.protocols:event-key (funcall translate 65 t nil nil t))))
    (assert (eq lui.protocols:key-word-left
                (lui.protocols:event-key (funcall translate 37 t nil nil t))))
    (assert (null (funcall translate 66 t t nil t))))
  (format t "Win32 navigation/character shortcut separation passed.~%"))

(run-tests)
