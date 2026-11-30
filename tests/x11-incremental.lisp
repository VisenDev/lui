;; Run with scripts/setup.lisp and a live DISPLAY. Uses a private selection,
;; never the user's desktop CLIPBOARD.
(asdf:load-system "lui/x11")
(defpackage #:%lui.tests.x11-incremental (:use #:cl))
(in-package #:%lui.tests.x11-incremental)

(defun test-live-incremental ()
  "Exchange a large selection through the real X server and survive a dead peer."
  (let* ((display (lui.backend::open-display (cffi:null-pointer)))
         (root (cffi:foreign-funcall "XDefaultRootWindow" :pointer display :ulong))
         (owner 0)
         (requestor 0)
         (text (make-string 200000 :initial-element #\λ))
         (received nil))
    (assert (not (cffi:null-pointer-p display)))
    (unwind-protect
         (progn
           (flet ((window ()
                    (cffi:foreign-funcall "XCreateSimpleWindow"
                      :pointer display :ulong root :int 0 :int 0
                      :uint 1 :uint 1 :uint 0 :ulong 0 :ulong 0 :ulong)))
             (setf owner (window) requestor (window)))
           (let* ((selection (lui.backend::intern-atom display "LUI_TEST_INCR" 0))
                  (sender (lui.backend::x11-make-x-window
                           :display display :window owner :clipboard selection))
                  (receiver (lui.backend::x11-make-x-window
                             :display display :window requestor :clipboard selection))
                  (deadline (+ (get-internal-real-time)
                               (* 10 internal-time-units-per-second))))
             (lui.backend::select-input display requestor #x400000)
             (lui.backend::x11-copy-clipboard sender text)
             (lui.backend::x11-paste-clipboard
              receiver (lambda (value) (setf received value)))
             (cffi:with-foreign-object (event :long 24)
               (loop :until received :do
                 (assert (< (get-internal-real-time) deadline))
                 (lui.backend::sync-display display 0)
                 (loop :while (plusp (lui.backend::pending display)) :do
                   (lui.backend::next-event display event)
                   (case (cffi:mem-ref event :int)
                     (30 (lui.backend::x11-selection-request sender event))
                     (31 (lui.backend::x11-receive-clipboard receiver event))
                     (28 (lui.backend::x11-send-incremental sender event)
                         (lui.backend::x11-receive-clipboard receiver event))))))
             (assert (string= text received))
             (assert (zerop (length (lui.backend::x11-x-window-transfers sender))))
             (lui.backend::destroy-window display requestor)
             (assert (not (lui.backend::x11-clipboard-operation display
                            (lambda ()
                              (lui.backend::select-input display requestor 0)))))
             (setf requestor 0)
             (assert (lui.backend::x11-clipboard-operation display
                       (lambda () (lui.backend::select-input display owner 0))))))
      (when (plusp requestor) (lui.backend::destroy-window display requestor))
      (when (plusp owner) (lui.backend::destroy-window display owner))
      (lui.backend::close-display display))))

(test-live-incremental)
(format t "Real X11 400,000-byte UTF-8 INCR transfer and vanished-peer checks passed.~%")
