;; Native boundary checks without a compositor, AppKit, or Windows DLLs.
(asdf:load-system "lui/wayland")
(asdf:load-system "lui/cocoa")

(defpackage #:%lui.tests.os-invariants (:use #:cl))
(in-package #:%lui.tests.os-invariants)

(defun backend-failure-p (backend operation thunk)
  "Require the specific platform failure, rather than any incidental error."
  (handler-case (progn (funcall thunk) nil)
    (lui.protocols:backend-error (condition)
      (and (eq backend (lui.protocols:error-backend condition))
           (eq operation (lui.protocols:error-operation condition))))))

(defun load-win32-input ()
  "Load production structure and pure input functions, without Windows FFI declarations."
  (unless (fboundp (find-symbol "WIN32-CHARACTER-INPUT" :lui.backend))
    (let ((*package* (find-package :lui.backend)))
      (with-open-file (stream "modules/04-backend/05-backend-win32.lisp")
        (loop :for form := (read stream nil stream) :until (eq form stream)
              :do (when
                      (or (and (eq (first form) 'defstruct)
                               (eq (first (second form)) (find-symbol "WIN32-WIN-WINDOW" :lui.backend)))
                          (and (eq (first form) 'lui.protocols:fn)
                               (member (symbol-name (first (second form)))
                                       '("WIN32-QUEUE-INPUT" "WIN32-CHARACTER-INPUT"
                                         "WIN32-CANCEL-WINDOW-CAPTURE") :test #'string=)))
                    (eval form)))))))

(load-win32-input)

(let ((window (lui.backend::win32-make-win-window)))
  (dolist (code '(-1 #x110000))
    (assert (backend-failure-p
             :win32 :character-input (lambda () (lui.backend::win32-character-input window code)))))
  (setf (lui.backend::win32-win-window-surrogate window) 65)
  (assert (backend-failure-p
           :win32 :character-input (lambda () (lui.backend::win32-character-input window #xdc00))))
  (setf (lui.backend::win32-win-window-surrogate window) nil)
  (lui.backend::win32-character-input window #xd83d)
  (lui.backend::win32-character-input window #xde00)
  (assert (string= (lui.protocols:event-value (first (lui.backend::win32-win-window-events window)))
                   (string (code-char #x1f600))))
  (setf (lui.backend::win32-win-window-events window) nil)
  (lui.backend::win32-character-input window #xd83d)
  (setf (lui.backend::win32-win-window-suppressed-spaces window) 2
        (lui.backend::win32-win-window-suppress-system-char window) t)
  ;; Capture notifications do not end a keyboard input stream.
  (lui.backend::win32-cancel-window-capture window #x215)
  (assert (= #xd83d (lui.backend::win32-win-window-surrogate window)))
  (assert (= 2 (lui.backend::win32-win-window-suppressed-spaces window)))
  (lui.backend::win32-cancel-window-capture window #x8)
  (assert (null (lui.backend::win32-win-window-surrogate window)))
  (assert (zerop (lui.backend::win32-win-window-suppressed-spaces window)))
  (assert (null (lui.backend::win32-win-window-suppress-system-char window)))
  (lui.backend::win32-character-input window #xde00)
  (assert (= 1 (length (lui.backend::win32-win-window-events window))))
  (assert (eq :cancel (lui.protocols:event-kind (first (lui.backend::win32-win-window-events window))))))

(let ((window (lui.backend::wayland-make-wl-window)))
  (assert (equal '(720 520) (multiple-value-list (lui.backend::wayland-framebuffer-size window))))
  (setf (lui.backend::wayland-wl-window-fractional-object window) (cffi:make-pointer 1)
        (lui.backend::wayland-wl-window-scale120 window) 150)
  (assert (equal '(900 650) (multiple-value-list (lui.backend::wayland-framebuffer-size window))))
  (dolist (scale '(0 -120))
    (setf (lui.backend::wayland-wl-window-scale120 window) scale)
    (assert (backend-failure-p
             :wayland :framebuffer-size (lambda () (lui.backend::wayland-framebuffer-size window)))))
  (setf (lui.backend::wayland-wl-window-scale120 window) 120)
  (dolist (width '(0 -1 #x80000000))
    (setf (lui.backend::wayland-wl-window-width window) width)
    (assert (backend-failure-p
             :wayland :framebuffer-size (lambda () (lui.backend::wayland-sync-window-size window))))
    (assert (null (lui.backend::wayland-wl-window-applied-buffer-scale window))))
  ;; Logical dimensions fit, but scaling can still overflow the EGL integer ABI.
  (setf (lui.backend::wayland-wl-window-width window) #x7fffffff
        (lui.backend::wayland-wl-window-scale120 window) 240)
  (assert (backend-failure-p
           :wayland :framebuffer-size (lambda () (lui.backend::wayland-framebuffer-size window))))
  (setf (lui.backend::wayland-wl-window-scale120 window) 120)
  (dolist (height '(0 -1 #x80000000))
    (setf (lui.backend::wayland-wl-window-height window) height)
    (assert (backend-failure-p
             :wayland :framebuffer-size (lambda () (lui.backend::wayland-framebuffer-size window)))))
  (setf (lui.backend::wayland-wl-window-width window) 1
        (lui.backend::wayland-wl-window-height window) #x7fffffff)
  (assert (equal '(1 2147483647) (multiple-value-list (lui.backend::wayland-framebuffer-size window)))))

(let ((called nil)
      (huge (expt 10 400)))
  (dolist (rect (list (list huge 0 1 1) (list 0 huge 1 1)
                     '(0 0 -1 1) '(0 0 1 -1) (list 0 0 huge 1) (list 0 0 1 huge)))
    (assert (backend-failure-p
             :cocoa :rectangle
             (lambda ()
               (apply #'lui.backend::cocoa-call-with-rect
                      (append rect (list (lambda (native) (declare (ignore native)) (setf called t)))))))))
  (assert (not called))
  (assert (equal '(1 2)
                 (multiple-value-list
                  (lui.backend::cocoa-call-with-rect
                   -1 0 0 0 (lambda (native) (declare (ignore native)) (values 1 2)))))))
(format t "Wayland, Cocoa, and Win32 boundary invariants passed (no native window systems).~%")
