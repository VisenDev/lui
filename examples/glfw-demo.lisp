(defpackage #:%lui.example.glfw-demo
  (:use #:cl)
  (:local-nicknames (#:glfw #:org.shirakumo.fraf.glfw))
  (:export #:main))
(in-package #:%lui.example.glfw-demo)

;; A tiny demo-owned font keeps this backend independent of native LUI fonts.
(defparameter *glyphs*
  '((#\A 14 17 17 31 17 17 17) (#\B 30 17 17 30 17 17 30)
    (#\C 14 17 16 16 16 17 14) (#\D 30 17 17 17 17 17 30)
    (#\E 31 16 16 30 16 16 31) (#\F 31 16 16 30 16 16 16)
    (#\G 14 17 16 23 17 17 15) (#\H 17 17 17 31 17 17 17)
    (#\I 14 4 4 4 4 4 14) (#\J 7 2 2 2 2 18 12)
    (#\K 17 18 20 24 20 18 17) (#\L 16 16 16 16 16 16 31)
    (#\M 17 27 21 21 17 17 17) (#\N 17 25 21 19 17 17 17)
    (#\O 14 17 17 17 17 17 14) (#\P 30 17 17 30 16 16 16)
    (#\Q 14 17 17 17 21 18 13) (#\R 30 17 17 30 20 18 17)
    (#\S 15 16 16 14 1 1 30) (#\T 31 4 4 4 4 4 4)
    (#\U 17 17 17 17 17 17 14) (#\V 17 17 17 17 17 10 4)
    (#\W 17 17 17 21 21 21 10) (#\X 17 17 10 4 10 17 17)
    (#\Y 17 17 10 4 4 4 4) (#\Z 31 1 2 4 8 16 31)
    (#\0 14 17 19 21 25 17 14) (#\1 4 12 4 4 4 4 14)
    (#\2 14 17 1 2 4 8 31) (#\3 30 1 1 14 1 1 30)
    (#\4 2 6 10 18 31 2 2) (#\5 31 16 16 30 1 1 30)
    (#\6 14 16 16 30 17 17 14) (#\7 31 1 2 4 8 8 8)
    (#\8 14 17 17 14 17 17 14) (#\9 14 17 17 15 1 1 14)
    (#\Space 0 0 0 0 0 0 0) (#\- 0 0 0 31 0 0 0)
    (#\. 0 0 0 0 0 12 12) (#\, 0 0 0 0 0 4 8)
    (#\: 0 12 12 0 12 12 0) (#\/ 1 2 2 4 8 8 16)
    (#\! 4 4 4 4 4 0 4) (#\? 14 17 1 2 4 0 4)
    (#\+ 0 4 4 31 4 4 0) (#\= 0 0 31 0 31 0 0)
    (#\( 2 4 8 8 8 4 2) (#\) 8 4 2 2 2 4 8)
    (#\% 17 2 4 4 8 16 17) (#\_ 0 0 0 0 0 0 31))
  "Five by seven glyph rows. Lowercase is displayed in uppercase.")

(defstruct (pixel-font (:include lui.protocols:font)))
(defmethod lui.protocols:font-text-width ((font pixel-font) text)
  (* (length text) (lui.protocols:font-size font) 3/4))
(defmethod lui.protocols:font-line-height ((font pixel-font))
  (lui.protocols:font-size font))
(defmethod lui.protocols:font-baseline ((font pixel-font))
  (* 7/8 (lui.protocols:font-size font)))
(defmethod lui.protocols:font-face ((font pixel-font) family weight)
  (declare (ignore family weight))
  font)

(defstruct (glfw-renderer (:include lui.protocols:renderer))
  "Demo-owned OpenGL renderer in logical window coordinates."
  (width 1 :type real)
  (height 1 :type real)
  (pixel-width 1 :type integer)
  (pixel-height 1 :type integer))

(defun set-color (color alpha)
  "Convert the protocol's color format to OpenGL components."
  (let ((rgba (lui.protocols:color-components color alpha)))
    (gl:color (aref rgba 0) (aref rgba 1) (aref rgba 2) (aref rgba 3)))
  (values))

(defmethod lui.protocols:renderer-clip ((renderer glfw-renderer) box)
  (let* ((sx (/ (glfw-renderer-pixel-width renderer) (glfw-renderer-width renderer)))
         (sy (/ (glfw-renderer-pixel-height renderer) (glfw-renderer-height renderer)))
         (left (floor (* sx (lui.protocols:box-x box))))
         (right (ceiling (* sx (lui.protocols:box-right box))))
         (top (floor (* sy (lui.protocols:box-y box))))
         (bottom (ceiling (* sy (lui.protocols:box-bottom box)))))
    (gl:scissor left (- (glfw-renderer-pixel-height renderer) bottom)
                (max 0 (- right left)) (max 0 (- bottom top)))))

(defmethod lui.protocols:renderer-polygons
    ((renderer glfw-renderer) paths color alpha)
  ;; Signed triangle fans accumulate nonzero winding in the stencil buffer.
  ;; Reversed inner contours therefore leave holes, including rounded outlines.
  (gl:enable :stencil-test)
  (gl:stencil-mask #xff)
  (gl:clear-stencil 0)
  (gl:clear :stencil-buffer-bit)
  (gl:color-mask nil nil nil nil)
  (unwind-protect
       (progn
         (gl:stencil-func :always 0 #xff)
         (gl:stencil-op-separate :front :keep :keep :incr-wrap)
         (gl:stencil-op-separate :back :keep :keep :decr-wrap)
         (loop :for path :across paths
               :do (gl:with-primitives :triangle-fan
                     (loop :for point :across path
                           :do (gl:vertex (car point) (cdr point)))))
         (gl:color-mask t t t t)
         (gl:stencil-func :notequal 0 #xff)
         (gl:stencil-op :keep :keep :zero)
         (set-color color alpha)
         (gl:rect 0 0 (glfw-renderer-width renderer) (glfw-renderer-height renderer)))
    (gl:color-mask t t t t)
    (gl:disable :stencil-test)))

(defmethod lui.protocols:renderer-text
    ((renderer glfw-renderer) (font pixel-font) text x y color)
  (declare (ignore renderer))
  (set-color color 1)
  (let ((unit (/ (lui.protocols:font-size font) 8)))
    (loop :for character :across text
          :for origin :from x :by (* 6 unit)
          :for rows := (cdr (or (assoc (char-upcase character) *glyphs*)
                                (assoc #\? *glyphs*)))
          :do (loop :for row :in rows :for dy :from 0
                    :do (dotimes (dx 5)
                          (when (logbitp (- 4 dx) row)
                            (let ((left (+ origin (* dx unit)))
                                  (top (+ y (* (- dy 7) unit))))
                              (gl:rect left top (+ left unit) (+ top unit)))))))))

(defstruct input-state
  "Queued input and errors delivered after GLFW's foreign callbacks return."
  (events nil :type list)
  (buttons 0 :type (unsigned-byte 2))
  (modifiers 0 :type (unsigned-byte 4))
  (backend nil :type (or null lui.protocols:backend))
  (failure nil :type (or null error)))

;; GLFW requires a window subclass for its documented callback extension API.
;; Application input data remains in a typed structure.
(defclass demo-window (glfw:window)
  ((input :initform (make-input-state) :reader window-input)))

(defun callback (window function)
  "Keep Lisp errors out of foreign callbacks; re-signal from the owning loop."
  (handler-case (funcall function (window-input window))
    (error (condition)
      (setf (input-state-failure (window-input window)) condition)))
  (values))

(defun modifiers-mask (modifiers)
  "Map GLFW modifier keywords to the shared four-bit protocol mask."
  (lui.protocols:modifier-mask (not (null (member :shift modifiers)))
                               (not (null (member :control modifiers)))
                               (not (null (member :alt modifiers)))
                               (not (null (member :super modifiers)))))

(defun queue-event (input event)
  "Append one event to this window's pending batch."
  (push event (input-state-events input))
  (values))

(defun translated-key (key)
  "Resolve GLFW key names without importing protocol constants."
  (when (keywordp key)
    (let* ((name (case key
                   (:apostrophe "QUOTE") (:grave-accent "BACKTICK")
                   (:menu "KB-MENU")
                   (otherwise (symbol-name key))))
           (symbol (find-symbol name :lui.key)))
      (when (typep symbol 'lui.key:key) symbol))))

(defun key-event (input key modifiers)
  "Translate navigation, activation, and editor chords using pending focus."
  (let* ((mask (modifiers-mask modifiers))
         (backend (input-state-backend input))
         (editing (and backend
                       (lui.protocols:backend-text-input-p
                        (lui.protocols:backend-pending-input
                         backend (reverse (input-state-events input))))))
         (command (or (lui.protocols:clipboard-shortcut-key (symbol-name key) mask)
                      (when editing
                        (lui.protocols:readline-key (symbol-name key)
                                                    :control (logtest mask 2) :alt (logtest mask 4)
                                                    :shift (logtest mask 1)))
                      (translated-key key))))
    (setf (input-state-modifiers input) mask)
    (cond
      ((eq key :tab)
       (lui.protocols:event-make :kind :tab :modifiers mask
                                 :key (when (logtest mask 1) lui.key:backward)))
      ((eq key :enter)
       (lui.protocols:event-make :kind :activate :modifiers mask
                                 :key lui.key:enter))
      ((and (eq key :space) (not editing))
       (lui.protocols:event-make :kind :activate :modifiers mask
                                 :key lui.key:space))
      ((and command (or (logtest mask 14)
                        (member key '(:left :right :up :down :home :end
                                      :delete :backspace :escape :page-up :page-down))))
       (lui.protocols:event-make :kind :key :modifiers mask
                                 :key (if editing
                                          (lui.protocols:horizontal-selection-key command (logtest mask 1))
                                          ;; else
                                          command))))))

(defmethod glfw:key-changed
    ((window demo-window) key scan-code action modifiers)
  (declare (ignore scan-code))
  (callback window
            (lambda (input)
              (setf (input-state-modifiers input) (modifiers-mask modifiers))
              (when (and (member action '(:press :repeat)) (keywordp key))
                (let ((event (key-event input key modifiers)))
                  (when event (queue-event input event)))))))

(defmethod glfw:char-entered ((window demo-window) code-point)
  (callback window
            (lambda (input)
              (when (code-char code-point)
                (queue-event input
                             (lui.protocols:event-make :kind :text :value (string (code-char code-point))
                                                       :modifiers (input-state-modifiers input)))))))

(defmethod glfw:mouse-moved ((window demo-window) x y)
  (callback window
            (lambda (input)
              (queue-event input (lui.protocols:event-make :kind :move :x x :y y
                                                           :buttons (input-state-buttons input))))))

(defmethod glfw:mouse-button-changed
    ((window demo-window) button action modifiers)
  (callback window
            (lambda (input)
              (when (member button '(:left :right))
                (let ((bit (if (eq button :left) 1 2))
                      (point (glfw:cursor-location window)))
                  (setf (input-state-buttons input)
                        (if (eq action :press)
                            (logior bit (input-state-buttons input))
                            ;; else
                            (logandc2 (input-state-buttons input) bit)))
                  (queue-event input
                               (lui.protocols:event-make
                                :kind (if (eq action :press) :press :release)
                                :button (if (eq button :left) :primary :secondary)
                                :buttons (input-state-buttons input)
                                :modifiers (modifiers-mask modifiers)
                                :x (first point) :y (second point))))))))

(defmethod glfw:mouse-scrolled ((window demo-window) x y)
  (declare (ignore x))
  (callback window
            (lambda (input)
              (let ((point (glfw:cursor-location window)))
                (queue-event input
                             (lui.protocols:event-make :kind :scroll :value (* -32 y)
                                                       :x (first point) :y (second point)))))))

(defmethod glfw:window-focused ((window demo-window) focused)
  (unless focused
    (callback window
              (lambda (input)
                (setf (input-state-buttons input) 0)
                (queue-event input (lui.protocols:event-make :kind :cancel :buttons 0))))))

(defun prepare-surface (window renderer)
  "Reset the GL surface, accounting for the framebuffer's device-pixel scale."
  (let ((pixels (glfw:framebuffer-size window)))
    (setf (glfw-renderer-width renderer) (max 1 (glfw:width window))
          (glfw-renderer-height renderer) (max 1 (glfw:height window))
          (glfw-renderer-pixel-width renderer) (first pixels)
          (glfw-renderer-pixel-height renderer) (second pixels))
    (gl:viewport 0 0 (first pixels) (second pixels)))
  (gl:disable :scissor-test :depth-test :cull-face :stencil-test)
  (gl:clear-color 0.06 0.09 0.14 1)
  (gl:clear :color-buffer-bit :stencil-buffer-bit)
  (gl:matrix-mode :projection)
  (gl:load-identity)
  (gl:ortho 0 (glfw-renderer-width renderer)
            (glfw-renderer-height renderer) 0 -1 1)
  (gl:matrix-mode :modelview)
  (gl:load-identity)
  (gl:enable :blend :scissor-test)
  (gl:blend-func :src-alpha :one-minus-src-alpha)
  (lui.protocols:renderer-clip renderer
                               (lui.protocols:box-make :width (glfw-renderer-width renderer)
                                                       :height (glfw-renderer-height renderer)))
  (values))

(defun run-window (window draw interactive)
  "Own event polling, UI updates, presentation, pacing and close decisions."
  (let* ((renderer (make-glfw-renderer :font (make-pixel-font)))
         (input (window-input window))
         (backend
          (lui.protocols:backend-create :immediate renderer
                                        :copy (lambda (text) (setf (glfw:clipboard-string window) text))
                                        :paste (lambda (receive)
                                                 (funcall receive (or (glfw:clipboard-string window) "")))))
         (lui:*unit* 8))
    (setf (input-state-backend input) backend
          (glfw:swap-interval window) 0)
    (loop
     (glfw:poll-events)
     (when (input-state-failure input) (error (input-state-failure input)))
     (let ((events (nreverse (shiftf (input-state-events input) nil))))
       (lui.protocols:backend-update backend (max 1 (glfw:width window))
                                     (max 1 (glfw:height window)) draw :events events)
       (prepare-surface window renderer)
       (lui.protocols:backend-draw backend renderer)
       (glfw:swap-buffers window)
       (unless interactive (return backend))
       (when (lui.protocols:backend-close-p backend (glfw:should-close-p window))
         (return backend))
       (setf (glfw:should-close-p window) nil)
       (let ((wait (lui.protocols:backend-wait backend (not (null events)))))
         (when (plusp wait) (glfw:poll-events :timeout wait)))))))

(defmethod lui.protocols:backend-run
    ((name (eql :example-glfw)) draw &key title width height (interactive t))
  "Run an immediate application on a custom GLFW window and OpenGL renderer."
  (let ((window nil))
    (unwind-protect
         (progn
           (glfw:init)
           (setf window
                 (make-instance 'demo-window :title title :width (or width 720)
                                :height (or height 440) :stencil-bits 8 :visible interactive
                                :context-version-major 2 :context-version-minor 1))
           (run-window window draw interactive))
      (when window (glfw:destroy window))
      (glfw:shutdown))))

(defun main (&key (interactive t))
  "Show ordinary widgets on a custom backend with no LUI host backend loaded.
The demo owns a deliberately small uppercase bitmap font and OpenGL painter."
  (let ((count 0)
        (name "GLFW")
        (volume 0.5)
        (enabled t))
    (lui:run
     (lambda ()
       (lui:with-toolkit (lui.toolkit:qt)
         (lui:column (:padding 24 :gap 14 :width (lui:grow))
           (lui:label "CUSTOM GLFW BACKEND" :font-size 24)
           (lui:label "WINDOW, INPUT, FONT AND RENDERER ARE OWNED BY THIS DEMO")
           (lui:label "NO LUI BACKEND MODULE IS LOADED" :foreground "#286450")
           (setf name (lui:text-field :value name :width 300))
           (setf enabled (lui:checkbox "ENABLE BUTTON" :value enabled))
           (setf volume (lui:slider :value volume :width 300))
           (lui:row (:gap 12)
             (when (lui:button "COUNT" :disabled-p (not enabled)) (incf count))
             (when (lui:button "RESET") (setf count 0))
             (when (lui:button "CLOSE") (lui:request-close)))
           (lui:label (format nil "HELLO ~A / COUNT ~D / LEVEL ~D%"
                              name count (round (* 100 volume)))))))
     :backend :example-glfw :title "LUI - custom GLFW backend"
     :interactive interactive)))
