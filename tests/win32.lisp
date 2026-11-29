(defpackage #:%lui.tests.win32
  (:use #:cl #:lui))

(in-package #:%lui.tests.win32)

(load "tests/win32-keys.lisp")

(cffi:defcfun ("GetPixel" get-pixel :convention :stdcall) :uint32
  (dc :pointer) (x :int) (y :int))
(cffi:defcfun ("GetCapture" capture-window :convention :stdcall) :pointer)
(cffi:defcfun ("PostMessageW" post-message :convention :stdcall) :int
  (window :pointer) (message :uint32) (wparam :uintptr) (lparam :intptr))
(cffi:defcfun ("SetWindowPos" set-window-position :convention :stdcall) :int
  (window :pointer) (after :pointer) (x :int) (y :int) (width :int)
  (height :int) (flags :uint32))

(defun rectangle (x y width height)
  (vector (cons x y) (cons (+ x width) y)
    (cons (+ x width) (+ y height)) (cons x (+ y height))))

(defun pixel (window x y)
  (lui.backend:win32-checked
    (lui.backend:flush-graphics (lui.backend:win32-win-window-graphics window) 1))
  (get-pixel (lui.backend:win32-win-window-dc window) x y))

(lui.protocols:fn test-readline-keys ()
  (dolist (entry '((65 . lui.protocols:key-home) (69 . lui.protocols:key-end) (66 . lui.protocols:key-left)
                   (70 . lui.protocols:key-right)
                   (68 . lui.protocols:key-delete) (72 . lui.protocols:key-backspace) (75 .
                                                                   lui.protocols:key-kill-end)
                   (85 . lui.protocols:key-kill-start) (87 . lui.protocols:key-kill-word) (89 .
                                                                       lui.protocols:key-yank)
                   (84 . lui.protocols:key-transpose)))
    (assert (eq (cdr entry)
                (lui.protocols:event-key (lui.backend:win32-key-input (car entry) t nil nil t)))))
  (assert (eq lui.protocols:key-select-all
              (lui.protocols:event-key (lui.backend:win32-key-input 65 t nil t t))))
  (assert (eq lui.protocols:key-word-left
              (lui.protocols:event-key (lui.backend:win32-key-input 66 nil t nil t))))
  (assert (eq lui.protocols:key-word-right
              (lui.protocols:event-key (lui.backend:win32-key-input 39 t nil nil t))))
  (assert (lui.protocols:event-shortcut-p (lui.backend:win32-key-input 65 t nil nil nil)
                                lui.protocols:key-a :primary t))
  (assert (lui.protocols:event-shortcut-p (lui.backend:win32-key-input 90 t nil t nil)
                                lui.protocols:key-z :primary t :shift t))
  (assert (null (lui.backend:win32-key-input 13 nil t nil nil)))
  (assert (null (lui.backend:win32-key-input 66 t t nil t))))

(lui.protocols:fn test-batched-focus ()
  (let ((context (make-context
                  :measure (lambda (widget width)
                             (declare (ignore widget width))
                             (values 160 30)))))
    (with-frame (context 400 200)
      (glass-text-field :id :edit :value "value"))
    (let* ((lui.protocols:box (element-box
                  (gethash (widget-id :edit context)
                    (context-ids context))))
           (events (list (lui.protocols:event-make :kind :press :x (+ 1 (lui.protocols:box-x lui.protocols:box))
                                     :y (+ 1 (lui.protocols:box-y lui.protocols:box)))))
           (predicted (pending-input-context context events 400 200)))
      (assert (null (widget-key (context-focus context))))
      (assert (eq :edit (widget-key (context-focus predicted))))
      (assert (eq lui.protocols:key-select-all
                  (lui.protocols:event-key
                   (lui.backend:win32-key-input
                    65 t nil t
                    (text-field-focused-p predicted)))))
      ;; Resizing invalidates pointer regions before the next solved frame.
      (assert (eq context (pending-input-context context events 500 200))))))

(test-batched-focus)

(defun test-copy (window)
  (let ((text "Selected Unicode: lambda λ and face 🙂"))
    (funcall (context-copy (lui.backend:win32-win-window-context window)) text)
    (assert (plusp (lui.backend:open-clipboard
                    (lui.backend:win32-win-window-handle window))))
    (unwind-protect
         (let* ((memory (cffi:foreign-funcall
                         ("GetClipboardData" :convention :stdcall)
                         :uint 13 :pointer))
                (pointer (lui.backend:global-lock memory)))
           (assert (not (cffi:null-pointer-p pointer)))
           (unwind-protect
                (assert (equal text (cffi:foreign-string-to-lisp
                                     pointer :encoding :utf-16le)))
             (lui.backend:global-unlock memory)))
      (lui.backend:close-clipboard))))


(lui.protocols:fn test-pointer-state (window)
  (let ((saved (lui.backend:win32-win-window-events window)))
    (unwind-protect
         (progn
           (setf (lui.backend:win32-win-window-events window) nil)
           (lui.backend:win32-window-message window #x201 1 #x140014)
           (lui.backend:win32-window-message window #x200 0 #x150015)
           (assert (not (lui.backend:win32-win-window-capture-p window)))
           (assert (zerop (lui.protocols:event-buttons
                           (first (lui.backend:win32-win-window-events window)))))
           (lui.backend:win32-window-message window #x202 0 #x150015)
           (assert (not (find :cancel (lui.backend:win32-win-window-events window)
                                   :key #'lui.protocols:event-kind)))
           ;; Losing focus in another window must not release our capture.
           (lui.backend:win32-window-message window #x201 1 #x140014)
           (let ((other (lui.backend:win32-make-win-window)))
             (dolist (message '(#x8 #x1f #x202))
               (lui.backend:win32-window-message other message 0 0)
               (assert (cffi:pointer-eq (capture-window)
                                        (lui.backend:win32-win-window-handle
                                         window)))))
           (lui.backend:win32-window-message window #x202 0 #x140014)
           (dolist (message '(#x215 #x8 #x1f))
             (lui.backend:win32-window-message window #x201 1 #x140014)
             (assert (lui.backend:win32-win-window-capture-p window))
             (if (= message #x215)
                 (lui.backend:release-capture)
                 (lui.backend:win32-window-message window message 0 0))
             (assert (eq :cancel
                         (lui.protocols:event-kind
                          (first (lui.backend:win32-win-window-events window)))))
             (assert (not (lui.backend:win32-win-window-capture-p window)))))
      (setf (lui.backend:win32-win-window-capture-p window) nil)
      (lui.backend:release-capture)
      (setf (lui.backend:win32-win-window-events window) saved))))

(lui.protocols:fn test-navigation-and-cursors ()
  (assert (eq lui.protocols:key-backward
              (lui.protocols:event-key (lui.backend:win32-key-input 9 nil nil t nil))))
  (assert (eq :activate
              (lui.protocols:event-kind (lui.backend:win32-key-input 32 nil nil nil nil t))))
  (assert (null (lui.backend:win32-key-input 32 nil nil nil t)))
  (let ((window (lui.backend:win32-make-win-window :suppressed-spaces 1)))
    ;; A Space activation must not also become text through WM_CHAR.
    (lui.backend:win32-window-message window #x102 32 0)
    (assert (null (lui.backend:win32-win-window-events window)))
    (lui.backend:win32-window-message window #x102 32 0)
    (assert (equal " " (lui.protocols:event-value
                       (first (lui.backend:win32-win-window-events window))))))
  (assert (= 32645 (lui.backend:win32-cursor-id :resize-vertical)))
  (dolist (kind '(:default :pointer :text :not-allowed
                  :resize-horizontal :resize-vertical))
    (assert (not (cffi:null-pointer-p
                  (lui.backend:load-cursor
                   (cffi:null-pointer)
                   (cffi:make-pointer (lui.backend:win32-cursor-id kind))))))))

(test-navigation-and-cursors)

(test-readline-keys)

(let ((window nil) (frames 0) (gallery (%lui.example.demo:make-gallery))
      (lui.protocols:*font-path*
        (or lui.protocols:*font-path*
          (find-if #'probe-file
            '("Z:/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf"
              "Z:/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"))
          (lui.backend:native-default-font))))
  (let ((lui.backend:*win32-window-hook*
          (lambda (native)
            (setf window native)
            (let ((handle (lui.backend:win32-win-window-handle native)))
              (assert (plusp (post-message handle #x201 0 #x140014)))
              (assert (plusp (post-message handle #x202 0 #x140014)))
              (assert (plusp (post-message handle #x100 9 0)))
              (assert (plusp (post-message handle #x102 #x3bb 0))))
            (lui.backend:win32-pump-messages native)
            (lui.backend:win32-window-message native #x2a3 0 0)
            (let ((events (lui.backend:win32-win-window-events native)))
              (assert (member :press (mapcar #'lui.protocols:event-kind events)))
              (assert (member :release (mapcar #'lui.protocols:event-kind events)))
              (assert (find-if (lambda (lui.protocols:event)
                                 (and (eq :move (lui.protocols:event-kind lui.protocols:event))
                                      (= -1 (lui.protocols:event-x lui.protocols:event))))
                               events))
              (assert (find "λ" events
                        :key #'lui.protocols:event-value :test #'equal))))))
    (let ((context
            (run
              (lambda ()
                (incf frames)
                (test-copy window)
                (test-pointer-state window)
                (%lui.example.demo:draw gallery)
                (let ((graphics (lui.backend:win32-win-window-graphics window)))
                  (lui.backend:win32-checked
                    (lui.backend:clear-graphics graphics #xff000000))
                  (lui.backend:win32-draw-polygons window
                    (vector (rectangle 10 10 80 80)
                      (reverse (rectangle 30 30 40 40))) "#ffffff" 1)
                  (assert (= #xffffff (pixel window 20 20)))
                  (assert (= 0 (pixel window 50 50)))
                  (lui.backend:win32-clip-window window
                    (lui.protocols:box-make :x 0 :y 0 :width 30 :height 30))
                  (lui.backend:win32-draw-polygons window
                    (vector (rectangle 0 0 100 100)) "#ff0000" 0.5)
                  (assert (= #xffffff (pixel window 40 20)))
                  (assert (<= 126 (logand #xff (pixel window 5 5)) 129))
                  (lui.backend:win32-checked (lui.backend:reset-clip graphics))
                  ;; A sharp edge must become intermediate gray inside glass.
                  (lui.backend:win32-checked
                    (lui.backend:clear-graphics graphics #xff000000))
                  (lui.backend:win32-draw-polygons window
                    (vector (rectangle 50 0 50 100)) "#ffffff" 1)
                  (lui.backend:win32-blur-backdrop window
                    (lui.protocols:box-make :x 20 :y 20 :width 60 :height 60) 16 12)
                  (assert (< 5 (logand #xff (pixel window 48 50)) 250))
                  (assert (= 0 (pixel window 20 20)))
                  (assert (= #xffffff (pixel window 60 10)))
                  ;; The glass operation must restore the previous clip.
                  (lui.backend:win32-draw-polygons window
                    (vector (rectangle 0 0 10 10)) "#ff0000" 1)
                  (assert (= #xff (pixel window 5 5)))))
              :backend :win32 :width 720 :height 520 :interactive nil)))
      (assert (= 720 (lui.protocols:box-width (element-box (context-root context)))))
      (assert (= 1 frames))))
  (assert (zerop (hash-table-count lui.backend:*win32-windows*)))
  (assert (cffi:null-pointer-p (lui.backend:win32-win-window-dc window)))
  ;; A normal interactive loop must observe native resizes and WM_CLOSE.
  (let ((lui.backend:*win32-window-hook*
          (lambda (native)
            (setf window native)
            (assert (plusp
                      (set-window-position
                        (lui.backend:win32-win-window-handle native)
                        (cffi:null-pointer) 0 0 900 700 #x16))))))
    (setf frames 0)
    (run (lambda ()
           (incf frames)
           (%lui.example.demo:draw gallery)
           (when (= frames 2)
             (assert (> (lui.backend:win32-win-window-width window) 720))
             (assert (plusp
                       (post-message (lui.backend:win32-win-window-handle window)
                         #x10 0 0)))))
      :backend :win32 :width 720 :height 520))
  (assert (= frames 2))
  (assert (zerop (hash-table-count lui.backend:*win32-windows*)))
  (format t "Win32 native paths, holes, alpha, clip, glass blur, input, resize, demo, and disposal passed.~%"))
