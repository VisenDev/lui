(defpackage #:%lui.tests.win32-ime (:use #:cl #:lui.protocols))
(in-package #:%lui.tests.win32-ime)

(defun load-ime-functions ()
  "Compile the production IME translation on Linux without loading Windows DLLs."
  (let ((*package* *package*))
    (with-open-file (stream "modules/backend/backend-win32.lisp")
      (loop :for form := (read stream nil stream) :until (eq form stream) :do
        (cond
          ((eq (first form) 'in-package) (eval form))
          ((and (eq (first form) 'defstruct)
                (consp (second form))
                (string= "WIN32-WIN-WINDOW" (symbol-name (first (second form)))))
           (unless (find-class (first (second form)) nil) (eval form)))
          ((and (eq (first form) 'lui.protocols:fn)
                (consp (second form))
                (member (symbol-name (first (second form)))
                        '("WIN32-QUEUE-INPUT" "WIN32-IME-EVENT" "WIN32-IME-STRING"
                          "WIN32-IME-COMPOSE" "WIN32-IME-MESSAGE")
                        :test #'string=))
           (eval form)))))))

#-windows (load-ime-functions)

(defun test-win32-ime ()
  "Check supplementary UTF-16 cursor offsets and ordered composition commits."
  (let* ((window (funcall (find-symbol "WIN32-MAKE-WIN-WINDOW" :lui.backend)))
         (source (text-input-make :id :field :token (gensym) :text "ab"
                                  :cursor 1 :anchor 2))
         (send (find-symbol "WIN32-IME-EVENT" :lui.backend))
         (slot (find-symbol "WIN32-WIN-WINDOW-IME-SOURCE" :lui.backend))
         (events (find-symbol "WIN32-WIN-WINDOW-EVENTS" :lui.backend)))
    (funcall (fdefinition (list 'setf slot)) source window)
    (funcall send window :preedit "😀日" 2)
    (assert (= 1 (text-composition-cursor (event-value (first (funcall events window))))))
    (funcall send window :commit "😀日" 3)
    (assert (string= "a😀日" (text-input-text (funcall slot window))))
    (assert (= 3 (text-input-cursor (funcall slot window))))
    (funcall send window :preedit "😀" 1)
    (assert (= 2 (length (funcall events window))))))

(test-win32-ime)
(format t "Win32 IME UTF-16 offsets, selection replacement and commit ordering passed.~%")

(defun test-win32-transaction ()
  "A result and next preedit in one IMM message must use successive snapshots."
  (let* ((window (funcall (find-symbol "WIN32-MAKE-WIN-WINDOW" :lui.backend)))
         (source (text-input-make :id :field :token (gensym) :text "ab"
                                  :cursor 1 :anchor 2))
         (source-slot (find-symbol "WIN32-WIN-WINDOW-IME-SOURCE" :lui.backend))
         (events-slot (find-symbol "WIN32-WIN-WINDOW-EVENTS" :lui.backend))
         (saved nil)
         (released nil))
    (funcall (fdefinition (list 'setf source-slot)) source window)
    (flet ((mock (name function)
             (let ((symbol (find-symbol name :lui.backend)))
               (push (cons symbol (and (fboundp symbol) (symbol-function symbol))) saved)
               (setf (symbol-function symbol) function))))
      (unwind-protect
           (progn
             (mock "WIN32-IMM-CONTEXT"
                   (lambda (window) (declare (ignore window)) (cffi:make-pointer 1)))
             (mock "WIN32-IMM-RELEASE"
                   (lambda (window context) (declare (ignore window context))
                     (setf released t) 1))
             (mock "WIN32-IMM-STRING"
                   (lambda (context index buffer size)
                     (declare (ignore context buffer size)) (assert (= index #x80)) 2))
             (mock "WIN32-IME-STRING"
                   (lambda (context index) (declare (ignore context))
                     (if (= index #x800) "日" "😀")))
             (funcall (find-symbol "WIN32-IME-MESSAGE" :lui.backend)
                      window #x10f 0 #x808)
             (let* ((events (reverse (funcall events-slot window)))
                    (commit (event-value (first events)))
                    (preview (event-value (second events))))
               (assert (= 2 (length events)))
               (assert (eq :commit (text-composition-phase commit)))
               (assert (eq :preedit (text-composition-phase preview)))
               (assert (string= "a日" (text-input-text (text-composition-source preview))))
               (assert (= 1 (text-composition-cursor preview))))
             (assert released)
             (mock "DEFAULT-PROCEDURE"
                   (lambda (handle message wparam lparam)
                     (declare (ignore handle))
                     (assert (= message #x281)) (assert (= wparam 1))
                     (assert (= lparam #x3)) 123))
             (assert (= 123 (funcall (find-symbol "WIN32-IME-MESSAGE" :lui.backend)
                                    window #x281 1 #x80000003))))
        (dolist (entry saved)
          (if (cdr entry) (setf (symbol-function (car entry)) (cdr entry))
              (fmakunbound (car entry))))))))

(test-win32-transaction)
(format t "Win32 combined commit/preedit transaction and HIMC release passed.~%")
