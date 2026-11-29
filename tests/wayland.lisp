(defpackage #:%lui.tests.wayland
  (:use #:cl #:lui))
(in-package #:%lui.tests.wayland)



(cffi:defcstruct keymap-names
  (rules :pointer) (model :pointer) (layout :pointer)
  (variant :pointer) (options :pointer))

(defun install-us-keymap (window)
  (lui.backend:wayland-release-keymap window)
  (cffi:with-foreign-object (names '(:struct keymap-names))
    (cffi:with-foreign-string (layout-name "us")
      (cffi:with-foreign-slots
          ((rules model layout variant options) names (:struct keymap-names))
        (setf rules (cffi:null-pointer) model (cffi:null-pointer)
              layout layout-name variant (cffi:null-pointer)
              options (cffi:null-pointer)))
      (setf (lui.backend:wayland-wl-window-keymap window)
            (cffi:foreign-funcall
             "xkb_keymap_new_from_names"
             :pointer (lui.backend:wayland-wl-window-xkb-context window)
             :pointer names :uint 0 :pointer))))
  (assert (not (cffi:null-pointer-p
                (lui.backend:wayland-wl-window-keymap window))))
  (setf (lui.backend:wayland-wl-window-key-state window)
        (cffi:foreign-funcall
         "xkb_state_new" :pointer (lui.backend:wayland-wl-window-keymap window)
         :pointer))
  (assert (not (cffi:null-pointer-p
                (lui.backend:wayland-wl-window-key-state window)))))

(defun keyboard-key (code pressed)
  (let ((null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:keyboard-key) ()
     :pointer null :pointer null :uint32 0 :uint32 0
     :uint32 code :uint32 pressed :void)))

(defun repeat-info (rate delay)
  (let ((null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:keyboard-repeat-info) ()
     :pointer null :pointer null :int32 rate :int32 delay :void)))

(defun take-input ()
  (nreverse (shiftf
             (lui.backend:wayland-wl-window-events lui.backend:*wayland-window*) nil)))

(defun pointer-motion (x y)
  (let ((null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:pointer-motion) ()
     :pointer null :pointer null :uint32 0
     :int32 (round (* x 256)) :int32 (round (* y 256)) :void)))

(defun pointer-button (pressed)
  (let ((null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:pointer-button) ()
     :pointer null :pointer null :uint32 0 :uint32 0
     :uint32 #x110 :uint32 pressed :void)))

(defun test-pointer-cancellation ()
  (let* ((lui.protocols:*unit* 1) (context (%lui.tests.support:make-test-context))
         (state (make-debugger-state))
         (lui.backend:*wayland-window* (lui.backend:wayland-make-wl-window)))
    (set-debugger-enabled t :context context :state state)
    (labels ((frame ()
               (with-frame (context 200 80 :events (take-input))
                 (button "Target" :id :target)))
             (node (name)
               (gethash (widget-id (id name) context)
                        (context-ids context)))
             (height () (lui.protocols:box-height (element-box (node :property-pane)))))
      (frame)
      (setf (debugger-state-selected state)
            (list :id (widget-id :target context)))
      (frame)
      (dolist (mode '(:leave :keyboard :enter :device))
        (let* ((lui.protocols:box (element-box (node :details-resize)))
               (x (+ (lui.protocols:box-x lui.protocols:box) 2)) (y (+ (lui.protocols:box-y lui.protocols:box) 0.5)))
          (pointer-motion x y)
          (pointer-button 1)
          (assert (= 1 (lui.protocols:event-buttons
                        (first (lui.backend:wayland-wl-window-events
                                lui.backend:*wayland-window*)))))
          (frame)
          (assert (equal (widget-key (context-active context))
                         (id :details-resize)))
          (let ((before (height)))
            (pointer-motion x (- y 2))
            (frame)
            (assert (= (+ before 2) (height))))
          (let ((null (cffi:null-pointer)) (before (height)))
            (case mode
              (:enter
               ;; A new enter re-synchronizes buttons after a lost release.
               (cffi:foreign-funcall-pointer
                (cffi:callback lui.backend:pointer-enter) ()
                :pointer null :pointer null :uint32 0 :pointer null
                :int32 (round (* x 256)) :int32 (round (* (- y 2) 256))
                :void))
              (:device
               (cffi:foreign-funcall-pointer
                (cffi:callback lui.backend:seat-capabilities) ()
                :pointer null :pointer null :uint32 0 :void))
              (otherwise
               (cffi:foreign-funcall-pointer
                (if (eq mode :leave)
                    (cffi:callback lui.backend:pointer-leave)
                    (cffi:callback lui.backend:keyboard-leave)) ()
                :pointer null :pointer null :uint32 0 :pointer null :void)))
            (frame)
            (assert (null (widget-key (context-active context))))
            (assert (null (debugger-state-details-grab state)))
            (pointer-motion x (- y 5))
            (frame)
            (assert (= before (height)))
            (assert (equal (list :id (widget-id :target context))
                           (debugger-state-selected state))))))
      (format t "Wayland pointer ABI cancellation and re-entry passed.~%"))))

(defun test-key-repeat ()
  (let* ((context (cffi:foreign-funcall "xkb_context_new" :uint 0 :pointer))
         (lui.backend:*wayland-window*
           (lui.backend:wayland-make-wl-window :xkb-context context)))
    (assert (not (cffi:null-pointer-p context)))
    (unwind-protect
         (progn
           (install-us-keymap lui.backend:*wayland-window*)
           (repeat-info 20 100)
           (keyboard-key 30 1)
           (assert (equal '("a") (mapcar #'lui.protocols:event-value (take-input))))
           (let* ((deadline
                    (lui.backend:wayland-wl-window-repeat-at lui.backend:*wayland-window*))
                  (interval (/ internal-time-units-per-second 20)))
             (lui.backend:wayland-repeat-input (1- deadline))
             (assert (null (take-input)))
             (lui.backend:wayland-repeat-input deadline)
             (assert (equal '("a") (mapcar #'lui.protocols:event-value (take-input))))
             (lui.backend:wayland-repeat-input (+ deadline (* 3 interval)))
             (assert (= 3 (length (take-input))))
             ;; Modifier presses do not take over the held repeatable key.
             (keyboard-key 42 1)
             (assert (= 30 (lui.backend:wayland-wl-window-repeat-code
                            lui.backend:*wayland-window*)))
             (let ((null (cffi:null-pointer)))
               (cffi:foreign-funcall-pointer
                (cffi:callback lui.backend:keyboard-modifiers) ()
                :pointer null :pointer null :uint32 0 :uint32 1
                :uint32 0 :uint32 0 :uint32 0 :void))
             (lui.backend:wayland-repeat-input (+ deadline (* 4 interval)))
             (assert (equal '("A") (mapcar #'lui.protocols:event-value (take-input))))
             (keyboard-key 48 0)
             (assert (= 30 (lui.backend:wayland-wl-window-repeat-code
                            lui.backend:*wayland-window*)))
             (keyboard-key 30 0)
             (lui.backend:wayland-repeat-input (+ deadline (* 10 interval)))
             (assert (null (take-input))))
           ;; Editing commands repeat through the same event translation.
           (keyboard-key 14 1)
           (lui.backend:wayland-repeat-input
            (lui.backend:wayland-wl-window-repeat-at lui.backend:*wayland-window*))
           (assert (equal '(lui.protocols:key-backspace lui.protocols:key-backspace)
                          (mapcar #'lui.protocols:event-key (take-input))))
           (keyboard-key 48 1)
           (keyboard-key 14 0)
           (assert (= 48 (lui.backend:wayland-wl-window-repeat-code
                          lui.backend:*wayland-window*)))
           (take-input)
           ;; Catch-up is bounded after a slow frame or suspended process.
           (let ((late (+ (lui.backend:wayland-wl-window-repeat-at
                           lui.backend:*wayland-window*)
                          (* 100 internal-time-units-per-second))))
             (lui.backend:wayland-repeat-input late)
             (assert (= 8 (length (take-input))))
             (assert (> (lui.backend:wayland-wl-window-repeat-at
                         lui.backend:*wayland-window*) late)))
           ;; A compositor can disable repeat while a key remains down.
           (repeat-info 0 100)
           (assert (null (lui.backend:wayland-wl-window-repeat-code
                          lui.backend:*wayland-window*)))
           (keyboard-key 30 1)
           (assert (= 1 (length (take-input))))
           (assert (null (lui.backend:wayland-wl-window-repeat-at
                          lui.backend:*wayland-window*)))
           (repeat-info 20 100)
           (keyboard-key 30 1)
           (let ((null (cffi:null-pointer)))
             (cffi:foreign-funcall-pointer
              (cffi:callback lui.backend:keyboard-leave) ()
              :pointer null :pointer null :uint32 0 :pointer null :void))
           (assert (null (lui.backend:wayland-wl-window-repeat-code
                          lui.backend:*wayland-window*)))
           (keyboard-key 30 1)
           (lui.backend:wayland-release-keymap lui.backend:*wayland-window*)
           (assert (null (lui.backend:wayland-wl-window-repeat-at
                          lui.backend:*wayland-window*)))
           (install-us-keymap lui.backend:*wayland-window*)
           (keyboard-key 30 1)
           (let ((null (cffi:null-pointer)))
             (cffi:foreign-funcall-pointer
              (cffi:callback lui.backend:seat-capabilities) ()
              :pointer null :pointer null :uint32 0 :void))
           (assert (null (lui.backend:wayland-wl-window-repeat-code
                          lui.backend:*wayland-window*))))
      (lui.backend:wayland-release-keymap lui.backend:*wayland-window*)
      (cffi:foreign-funcall "xkb_context_unref" :pointer context :void)))
  (format t "Wayland keyboard repeat timing, modifiers, and cancellation passed.~%"))

(defun test-clipboard-transfer ()
  (let* ((source (cffi:make-pointer 1))
         (text "Clipboard café 🦊")
         (lui.backend:*wayland-window*
           (lui.backend:wayland-make-wl-window :clipboard-source source
                                       :clipboard-text text)))
    (dolist (mime '("text/plain;charset=utf-8" "text/plain" "image/png"))
      (cffi:with-foreign-object (fds :int 2)
        (assert (zerop (cffi:foreign-funcall "pipe" :pointer fds :int)))
        (let ((read-fd (cffi:mem-aref fds :int 0))
              (write-fd (cffi:mem-aref fds :int 1)))
          (unwind-protect
               (progn
                 (cffi:with-foreign-string (type mime)
                   (cffi:foreign-funcall-pointer
                    (cffi:callback lui.backend:clipboard-send) ()
                    :pointer (cffi:null-pointer) :pointer source
                    :pointer type :int write-fd :void))
                 (cffi:with-foreign-object (bytes :char 128)
                   (let ((count (cffi:foreign-funcall
                                 "read" :int read-fd :pointer bytes
                                 :size 128 :long)))
                     (assert (>= count 0))
                     (assert (string=
                              (if (string= mime "image/png") "" text)
                              (cffi:foreign-string-to-lisp
                               bytes :count count :encoding :utf-8))))
                   ;; The callback owns and closes the transferred write FD.
                   (assert (zerop (cffi:foreign-funcall
                                   "read" :int read-fd :pointer bytes
                                   :size 128 :long)))))
            (cffi:foreign-funcall "close" :int read-fd :int))))))
  (format t "Wayland clipboard UTF-8 transfer and descriptor cleanup passed.~%"))

(test-clipboard-transfer)

(defun test-clipboard-source (window context)
  (if (lui.backend:wayland-wl-window-clipboard-device window)
      (let ((serial (lui.backend:wayland-wl-window-clipboard-serial window))
            (text (copy-seq "Native café 🦊")))
        (assert (functionp (context-copy context)))
        (unwind-protect
             (progn
               ;; No user input serial: exercise the actual protocol lifecycle
               ;; without claiming that this synthetic request gains ownership.
               (setf (lui.backend:wayland-wl-window-clipboard-serial window) 0)
               (funcall (context-copy context) text)
               (setf (char text 0) #\X)
               (assert (string= "Native café 🦊"
                                (lui.backend:wayland-wl-window-clipboard-text
                                 window)))
               (let ((first-id
                       (cffi:foreign-funcall "wl_proxy_get_id" :pointer
                         (lui.backend:wayland-wl-window-clipboard-source window)
                         :uint32)))
                 (funcall (context-copy context) "Replacement")
                 (assert (/= first-id
                             (cffi:foreign-funcall "wl_proxy_get_id" :pointer
                               (lui.backend:wayland-wl-window-clipboard-source
                                window) :uint32))))
               (assert (not (minusp
                             (lui.backend:wl-roundtrip
                              (lui.backend:wayland-wl-window-display window)))))
               (let ((source
                       (lui.backend:wayland-wl-window-clipboard-source window)))
                 (when source
                   (cffi:foreign-funcall-pointer
                    (cffi:callback lui.backend:clipboard-cancelled) ()
                    :pointer (cffi:null-pointer) :pointer source :void)))
               (assert (null (lui.backend:wayland-wl-window-clipboard-source
                              window)))
               (assert (null (lui.backend:wayland-wl-window-clipboard-listener
                              window))))
          (setf (lui.backend:wayland-wl-window-clipboard-serial window) serial)
          (lui.backend:wayland-release-clipboard-source window)))
      (assert (null (context-copy context)))))

(defun test-themed-cursor (window)
  (when (lui.backend:wayland-wl-window-shm window)
    (let ((image (lui.backend:wayland-cursor-image-for window :not-allowed))
          (serial (lui.backend:wayland-wl-window-cursor-serial window)))
      (assert image)
      (assert (lui.backend:wayland-cursor-image-for window :resize-horizontal))
      (assert (lui.backend:wayland-cursor-image-for window :resize-vertical))
      (assert (plusp (cffi:foreign-slot-value
                      image '(:struct lui.backend:cursor-image)
                      'lui.backend:width)))
      (when (lui.backend:wayland-wl-window-pointer window)
        ;; Serial 0 cannot change the real pointer. Still exercise native
        ;; theme-buffer attachment/commit and check server protocol errors.
        (unwind-protect
             (progn
               (setf (lui.backend:wayland-wl-window-cursor-serial window) 0)
               (assert (lui.backend:wayland-set-themed-cursor :not-allowed))
               (assert (lui.backend:wayland-set-themed-cursor :resize-horizontal))
               (assert (lui.backend:wayland-set-themed-cursor :resize-vertical)))
          (setf (lui.backend:wayland-wl-window-cursor-serial window) serial))
        (assert (not (minusp
                      (lui.backend:wl-roundtrip
                       (lui.backend:wayland-wl-window-display window)))))))))

(defun test-pointer-cursor-state ()
  (let ((lui.backend:*wayland-window* (lui.backend:wayland-make-wl-window))
        (null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:pointer-enter) ()
     :pointer null :pointer null :uint32 41 :pointer null
     :int32 768 :int32 1024 :void)
    (let ((lui.protocols:event (first (take-input))))
      (assert (eq :move (lui.protocols:event-kind lui.protocols:event)))
      (assert (= 3 (lui.protocols:event-x lui.protocols:event)))
      (assert (= 4 (lui.protocols:event-y lui.protocols:event))))
    (dolist (state '(1 0))
      (cffi:foreign-funcall-pointer
       (cffi:callback lui.backend:pointer-button) ()
       :pointer null :pointer null :uint32 42 :uint32 0
       :uint32 #x110 :uint32 state :void)
      (assert (= 42 (lui.backend:wayland-wl-window-clipboard-serial
                     lui.backend:*wayland-window*)))
      ;; Cursor-shape requests require ENTER's serial, never BUTTON's serial.
      (assert (= 41 (lui.backend:wayland-wl-window-cursor-serial
                     lui.backend:*wayland-window*))))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:pointer-leave) ()
     :pointer null :pointer null :uint32 43 :pointer null :void)
    (assert (null (lui.backend:wayland-wl-window-cursor-serial
                   lui.backend:*wayland-window*)))
    (assert (= 15 (lui.backend:wayland-cursor-shape :not-allowed)))
    (assert (= 26 (lui.backend:wayland-cursor-shape :resize-horizontal)))
    (assert (= 27 (lui.backend:wayland-cursor-shape :resize-vertical)))))

(defun test-surface-scaling ()
  (let ((lui.backend:*wayland-window*
          (lui.backend:wayland-make-wl-window :width 101 :height 55))
        (null (cffi:null-pointer)))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:preferred-buffer-scale) ()
     :pointer null :pointer null :int32 2 :void)
    (assert (equal '(202 110)
                   (multiple-value-list
                    (lui.backend:wayland-framebuffer-size lui.backend:*wayland-window*))))
    ;; Fractional scaling overrides the integer fallback without rounding
    ;; logical input/layout coordinates or truncating physical coverage.
    (setf (lui.backend:wayland-wl-window-fractional-object lui.backend:*wayland-window*)
          (cffi:make-pointer 1))
    (cffi:foreign-funcall-pointer
     (cffi:callback lui.backend:fractional-preferred-scale) ()
     :pointer null :pointer null :uint32 150 :void)
    (assert (equal '(127 69)
                   (multiple-value-list
                    (lui.backend:wayland-framebuffer-size lui.backend:*wayland-window*))))
    (assert (= 101 (lui.backend:wayland-wl-window-width lui.backend:*wayland-window*)))
    (assert (= 55 (lui.backend:wayland-wl-window-height lui.backend:*wayland-window*)))))

(defun test-readline-translation ()
  (let* ((xkb (cffi:foreign-funcall "xkb_context_new" :uint 0 :pointer))
         (lui.backend:*wayland-window*
           (lui.backend:wayland-make-wl-window :xkb-context xkb))
         (context (make-context
                   :measure (lambda (widget width)
                              (declare (ignore widget width))
                              (values 160 30))))
         (*context* context)
         (lui.protocols:*active-backend* context)
         (null (cffi:null-pointer)))
    (with-frame (context 400 200)
      (glass-text-field :id :edit :value "value"))
    (setf (context-focus context) (widget-id :edit context))
    (unwind-protect
         (progn
           (install-us-keymap lui.backend:*wayland-window*)
           (flet ((modifiers (mask)
                    (cffi:foreign-funcall-pointer
                     (cffi:callback lui.backend:keyboard-modifiers) ()
                     :pointer null :pointer null :uint32 0 :uint32 mask
                     :uint32 0 :uint32 0 :uint32 0 :void))
                  (expect (code command)
                    (keyboard-key code 1)
                    (let ((events (take-input)))
                      (assert (= 1 (length events)))
                      (assert (eq :key (lui.protocols:event-kind (first events))))
                      (assert (eq command (lui.protocols:event-key (first events)))))))
             (modifiers 4)
             (loop :for (code command)
                   :in '((30 lui.protocols:key-home) (18 lui.protocols:key-end)
                         (48 lui.protocols:key-left) (33 lui.protocols:key-right)
                         (32 lui.protocols:key-delete) (35 lui.protocols:key-backspace)
                         (37 lui.protocols:key-kill-end) (22 lui.protocols:key-kill-start)
                         (17 lui.protocols:key-kill-word) (21 lui.protocols:key-yank)
                         (20 lui.protocols:key-transpose))
                   :do (expect code command))
             (expect 46 lui.protocols:key-copy)
             (modifiers 5)
             (expect 30 lui.protocols:key-select-all)
             (modifiers 8)
             (expect 48 lui.protocols:key-word-left)
             (expect 33 lui.protocols:key-word-right)
             (expect 32 lui.protocols:key-kill-word-forward)
             (modifiers 1)
             (keyboard-key 68 1)
             (assert (lui.protocols:event-shortcut-p (first (take-input))
                                          lui.protocols:key-f10 :shift t))
             (keyboard-key 15 1)
             (let ((lui.protocols:event (first (take-input))))
               (assert (eq :tab (lui.protocols:event-kind lui.protocols:event)))
               (assert (eq lui.protocols:key-backward (lui.protocols:event-key lui.protocols:event))))
             (modifiers 0)
             (expect 127 lui.protocols:key-kb-menu)
             (expect 1 lui.protocols:key-escape)
             (with-frame (context 400 200)
               (glass-button "Button" :id :edit))
             (setf (context-focus context) (widget-id :edit context))
             (modifiers 4)
             (keyboard-key 44 1)
             (assert (lui.protocols:event-shortcut-p (first (take-input))
                                           lui.protocols:key-z :primary t))
             (modifiers 5)
             (keyboard-key 44 1)
             (assert (lui.protocols:event-shortcut-p (first (take-input))
                                           lui.protocols:key-z :primary t :shift t))
             (modifiers 0)
             (keyboard-key 57 1)
             (assert (eq :activate (lui.protocols:event-kind (first (take-input)))))
             (with-frame (context 400 200)
               (glass-text-field :id :edit :value "value"))
             (setf (context-focus context) (widget-id :edit context))
             (keyboard-key 57 1)
             (assert (equal " " (lui.protocols:event-value (first (take-input)))))
             (modifiers 4)
          (setf (context-focus context) (widget-id :another-widget
                                          context))
             (keyboard-key 30 1)
             (assert (not (find lui.protocols:key-home (take-input) :key
                                #'lui.protocols:event-key)))))
      (lui.backend:wayland-release-keymap lui.backend:*wayland-window*)
      (cffi:foreign-funcall "xkb_context_unref" :pointer xkb :void))))

(defun test-batched-focus ()
  (let* ((xkb (cffi:foreign-funcall "xkb_context_new" :uint 0 :pointer))
         (lui.backend:*wayland-window*
           (lui.backend:wayland-make-wl-window :xkb-context xkb
                                       :width 400 :height 200))
         (context (make-context
                   :measure (lambda (widget width)
                              (declare (ignore widget width))
                              (values 160 30))))
         (draw (lambda ()
                 (glass-text-field :id :edit :value "value")))
         (*context* context)
         (lui.protocols:*active-backend* context)
         (null (cffi:null-pointer)))
    (unwind-protect
         (progn
           (install-us-keymap lui.backend:*wayland-window*)
           (with-frame (context 400 200)
             (funcall draw))
           (let ((lui.protocols:box (element-box
                     (gethash (widget-id :edit context)
                       (context-ids context)))))
             (setf (lui.backend:wayland-wl-window-x lui.backend:*wayland-window*)
                   (+ 1 (lui.protocols:box-x lui.protocols:box))
                   (lui.backend:wayland-wl-window-y lui.backend:*wayland-window*)
                   (+ 1 (lui.protocols:box-y lui.protocols:box)))
             (dolist (pressed '(1 0))
               (cffi:foreign-funcall-pointer
                (cffi:callback lui.backend:pointer-button) ()
                :pointer null :pointer null :uint32 42 :uint32 0
                :uint32 #x110 :uint32 pressed :void)))
           (cffi:foreign-funcall-pointer
            (cffi:callback lui.backend:keyboard-modifiers) ()
            :pointer null :pointer null :uint32 0 :uint32 5
            :uint32 0 :uint32 0 :uint32 0 :void)
           (keyboard-key 30 1)
        (assert (null (widget-key (context-focus context))))
           (let ((events (take-input)))
             (assert (eq lui.protocols:key-select-all (lui.protocols:event-key (car (last events)))))
             (with-frame (context 400 200 :events events)
               (funcall draw)))
        (assert (eq :edit (widget-key (context-focus context))))
        (let ((state (gethash (widget-id :edit context) (context-state
                    context))))
             (assert (= 0 (edit-state-anchor state)))
             (assert (= 5 (edit-state-cursor state)))))
      (lui.backend:wayland-release-keymap lui.backend:*wayland-window*)
      (cffi:foreign-funcall "xkb_context_unref" :pointer xkb :void)))
  (format t "Wayland batched pointer/Readline focus passed.~%"))

(test-batched-focus)

(defun test-decoration-configure ()
  (let ((lui.backend:*wayland-window* (lui.backend:wayland-make-wl-window))
        (null (cffi:null-pointer)))
    ;; Missing manager is a valid compositor configuration.
    (lui.backend:wayland-create-decoration lui.backend:*wayland-window*)
    (assert (null (lui.backend:wayland-wl-window-decoration
                   lui.backend:*wayland-window*)))
    (dolist (mode '(2 1))
      (let ((old (lui.backend:wayland-wl-window-decoration-mode
                  lui.backend:*wayland-window*)))
        (cffi:foreign-funcall-pointer
         (cffi:callback lui.backend:decoration-configure) ()
         :pointer null :pointer null :uint32 mode :void)
        (assert (eql old (lui.backend:wayland-wl-window-decoration-mode
                         lui.backend:*wayland-window*)))
        (assert (= mode (lui.backend:wayland-wl-window-pending-decoration-mode
                         lui.backend:*wayland-window*)))
        (lui.backend:wayland-accept-surface-configure lui.backend:*wayland-window*)
        (assert (= mode (lui.backend:wayland-wl-window-decoration-mode
                         lui.backend:*wayland-window*)))))))

(test-pointer-cursor-state)
(test-decoration-configure)
(test-pointer-cancellation)
(test-surface-scaling)
(test-readline-translation)

(test-key-repeat)

(let ((frames 0) (native nil) (gallery (%lui.example.demo:make-gallery)))
  (catch 'done
    (run
     (lambda ()
       (incf frames)
       (when (= frames 1)
         (setf native lui.backend:*wayland-window*)
         (test-clipboard-source native *context*)
         (test-themed-cursor native)
         (let ((gpu (lui.backend:wayland-wl-window-gpu native)))
           (assert (= (context-width *context*)
                      (lui.backend:wayland-wl-window-width native)))
           (assert (= (lui.backend:gl-gpu-logical-width gpu)
                      (lui.backend:wayland-wl-window-width native)))
           (assert (equal
                    (list (lui.backend:gl-gpu-width gpu) (lui.backend:gl-gpu-height gpu))
                    (multiple-value-list
                     (lui.backend:wayland-framebuffer-size native))))
           (when (lui.backend:wayland-wl-window-viewport native)
             (assert (= 1 (lui.backend:wayland-wl-window-applied-buffer-scale
                           native)))
             (assert (= (lui.backend:wayland-wl-window-viewport-width native)
                        (lui.backend:wayland-wl-window-width native))))
           (format t "Wayland logical ~Dx~D, framebuffer ~Dx~D, scale ~A.~%"
                   (lui.backend:gl-gpu-logical-width gpu)
                   (lui.backend:gl-gpu-logical-height gpu)
                   (lui.backend:gl-gpu-width gpu) (lui.backend:gl-gpu-height gpu)
                   (lui.backend:wayland-surface-scale native)))
         (if (lui.backend:wayland-wl-window-decoration-manager native)
             (progn
               (assert (lui.backend:wayland-wl-window-decoration native))
                (assert (member (lui.backend:wayland-wl-window-decoration-mode
                      native)
                               '(1 2)))
               (format t "Wayland negotiated ~A decorations.~%"
                       (if (= 2 (lui.backend:wayland-wl-window-decoration-mode
                                 native))
                           "server-side" "client-side")))
             (assert (null (lui.backend:wayland-wl-window-decoration native)))))
       (%lui.example.demo:draw gallery)
       (when (= frames 2)
          (setf (context-focus *context*) (widget-id :name *context*))
         ;; Exercise the actual C callback ABI without moving the user's mouse.
         (let* ((lui.protocols:box (previous-box :hello))
                (x (round (* 256 (+ (lui.protocols:box-x lui.protocols:box) 3))))
                (y (round (* 256 (+ (lui.protocols:box-y lui.protocols:box) 3))))
                (null (cffi:null-pointer)))
           (cffi:foreign-funcall-pointer
            (cffi:callback lui.backend:pointer-motion) ()
            :pointer null :pointer null :uint32 0
            :int32 x :int32 y :void)
           (dolist (state '(1 0))
             (cffi:foreign-funcall-pointer
              (cffi:callback lui.backend:pointer-button) ()
              :pointer null :pointer null :uint32 0 :uint32 0
              :uint32 #x110 :uint32 state :void))))
       (when (= frames 3)
         (assert (= (%lui.example.demo::gallery-count gallery) 1))
          (assert (eq :name (widget-key (context-focus *context*))))
         (assert (not (context-focus-visible-p *context*)))
         (install-us-keymap lui.backend:*wayland-window*)
         (repeat-info 20 100)
         (keyboard-key 30 1)
         (setf (lui.backend:wayland-wl-window-repeat-at lui.backend:*wayland-window*)
               (get-internal-real-time)))
       (when (= frames 4)
         ;; Both initial and repeated input must reach the next shared frame.
         (assert (>= (count :text (events-for :name) :key #'lui.protocols:event-kind) 2))
         (keyboard-key 30 0))
       (when (= frames 5)
         (throw 'done t)))
     :backend :wayland))
  (assert (= frames 5))
  (assert (null (lui.backend:wayland-wl-window-clipboard-source native)))
  (assert (null (lui.backend:wayland-wl-window-clipboard-listener native)))
  (assert (null (lui.backend:wayland-wl-window-clipboard-device native)))
  (assert (null (lui.backend:wayland-wl-window-clipboard-manager native)))
  (assert (null (lui.backend:wayland-wl-window-decoration native)))
  (assert (null (lui.backend:wayland-wl-window-decoration-manager native)))
  (assert (null (lui.backend:wayland-wl-window-cursor-theme native)))
  (assert (null (lui.backend:wayland-wl-window-cursor-surface native)))
  (assert (null (lui.backend:wayland-wl-window-cursor-device native)))
  (assert (null (lui.backend:wayland-wl-window-cursor-manager native)))
  (assert (null (lui.backend:wayland-wl-window-viewport native)))
  (assert (null (lui.backend:wayland-wl-window-fractional-object native)))
  (format t "Wayland compositor, pointer callbacks, and cleanup passed.~%"))
