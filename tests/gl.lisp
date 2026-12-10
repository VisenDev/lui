(defpackage #:%lui.tests.gl
  (:use #:cl #:lui #:lui.protocols #:lui.backend))
(in-package #:%lui.tests.gl)

#+sbcl
(let ((original (sb-int:get-floating-point-modes)))
  (unwind-protect
       (progn
         (sb-int:set-floating-point-modes
          :traps '(:invalid :divide-by-zero :overflow)
          :current-exceptions nil :accrued-exceptions nil)
         (let ((before (sb-int:get-floating-point-modes)))
           (assert
            (equal '(1 2)
                   (multiple-value-list
                    (gl-with-driver-float-mode
                      (assert (null (getf (sb-int:get-floating-point-modes)
                                         :traps)))
                      (sb-int:set-floating-point-modes :rounding-mode :zero)
                      (values 1 2)))))
           (assert (equal before (sb-int:get-floating-point-modes)))
           (assert (eq :escaped
                       (catch 'driver-exit
                         (gl-with-driver-float-mode
                           (sb-int:set-floating-point-modes :rounding-mode :zero)
                           (throw 'driver-exit :escaped)))))
           (assert (equal before (sb-int:get-floating-point-modes)))
           (handler-case
               (gl-with-driver-float-mode
                 (sb-int:set-floating-point-modes :rounding-mode :zero)
                 (error "Simulated driver initialization failure"))
             (simple-error () nil))
           (assert (equal before (sb-int:get-floating-point-modes)))))
    (apply #'sb-int:set-floating-point-modes original)))

(defun capture-frame ()
  (let ((pixels (cffi:foreign-alloc :uint8 :count (* 720 520 4))))
    (unwind-protect
         (progn
           (cffi:foreign-funcall "glReadPixels"
                                 :int 0 :int 0 :int 720 :int 520
                                 :uint #x1908 :uint #x1401
                                 :pointer pixels :void)
           (let ((bright 0))
             (dotimes (i (* 720 520))
               (when (> (cffi:mem-aref pixels :uint8 (* i 4)) 200)
                 (incf bright)))
             (assert (> bright 100)))
           (with-open-file (out "build/gl.ppm" :direction :output
                               :if-exists :supersede
                               :element-type '(unsigned-byte 8))
             (map nil (lambda (char) (write-byte (char-code char) out))
                  (format nil "P6~%720 520~%255~%"))
             (loop :for y :downfrom 519 :to 0
                   :do (dotimes (x 720)
                         (dotimes (channel 3)
                           (write-byte
                            (cffi:mem-aref pixels :uint8
                                           (+ (* 4 (+ (* y 720) x))
                                              channel))
                            out))))))
      (cffi:foreign-free pixels))))

(defun pixel-color (x y)
  (cffi:with-foreign-object (pixel :uint8 4)
    (cffi:foreign-funcall "glReadPixels"
                          :int x :int (- 519 y) :int 1 :int 1
                          :uint #x1908 :uint #x1401 :pointer pixel :void)
    (loop :for channel :below 4
          :collect (cffi:mem-aref pixel :uint8 channel))))

(defun test-opaque-compositing (gl-gpu renderer context)
  (cffi:with-foreign-object (bits :int)
    (cffi:foreign-funcall "glGetIntegerv" :uint #x0d55 :pointer bits :void)
    ;; An RGB-only target would hide destination-alpha regressions.
    (assert (>= (cffi:mem-ref bits :int) 8)))
  (flet ((button ()
        (motif-button
          "Hover"
          :id :alpha :width (fixed 160) :height (fixed 50))))
    (with-frame (context 720 520) (button))
    (gl-begin-gpu-frame gl-gpu)
    (%paint-frame renderer context)
    (let ((normal (pixel-color 130 25)))
      (with-frame (context 720 520
                           :events (list (event-make :kind :move
                                                     :x 130 :y 25)))
        (button))
      (assert (eq :alpha (widget-key (context-hover context))))
      (gl-begin-gpu-frame gl-gpu)
      (%paint-frame renderer context)
      (let ((hover (pixel-color 130 25)))
        (assert (> (first hover) (first normal)))
        (assert (= 255 (fourth hover))))))
  (with-frame (context 720 520)
    (glass-button
      "Glass"
      :id :glass
      :background "#c00000"
      :opacity 0.35
      :width (fixed 160)
      :height (fixed 50)))
  (gl-begin-gpu-frame gl-gpu)
  (renderer-clip renderer (box-make :width 720 :height 520))
  (renderer-polygons renderer '#(#((0 . 0) (720 . 0) (720 . 520) (0 . 520))) "#204060" 1)
  (%paint-frame renderer context)
  (let ((glass (pixel-color 130 25)))
    ;; Glass still blends with the app's backdrop, while the window stays opaque.
    (assert (< 32 (first glass) 190))
    (assert (> (third glass) 30))
    (assert (= 255 (fourth glass))))
  (assert (= 255 (fourth (pixel-color 600 450))))
  (format t "Opaque window alpha survives Motif hover and Glass tint.~%"))

(defun test-backdrop-frost (gl-gpu renderer context)
  ;; No built-in toolkit parent: the backdrop is an independent capability.
  (register-toolkit :test-backdrop
    :geometry (lambda (widget)
                (declare (ignore widget)) (make-geometry))
    :paint (lambda (target node)
             (let ((widget (element-content node)) (box (element-box node)))
               ;; Draw the backdrop after the frame's opaque background clear.
               (dotimes (stripe 90)
                 (let ((x (* stripe 8)))
                   (renderer-polygons target (vector (vector (cons x 0) (cons (+ x 8) 0)
                                            (cons (+ x 8) 520) (cons x 520))) (if (evenp stripe) "#000000" "#ffffff") 1)))
               (renderer-backdrop-effect target box 0 (widget-frost widget))
               (renderer-shape target box 0 (widget-background widget)
                      (widget-opacity widget)))))
  (labels ((contrast (frost opacity)
             (with-frame (context 720 520)
               (column (:width (grow) :height (grow))
                 (with-toolkit (:test-backdrop)
                   (panel
                    (:position :absolute :offset-x 40 :offset-y 40
                     :width (fixed 200) :height (fixed 120)
                     :background "#606060" :opacity opacity
                     :frost frost :radius 0)))))
             (gl-begin-gpu-frame gl-gpu)
             (renderer-clip renderer (box-make :width 720 :height 520))
             (%paint-frame renderer context)
             (let ((samples (loop :for x :from 80 :below 144
                                  :collect (first (pixel-color x 100)))))
               (assert (= 255 (fourth (pixel-color 100 100))))
               (- (reduce #'max samples) (reduce #'min samples)))))
    (let ((sharp (contrast 0 0.2))
          (frosted (contrast 24 0.2))
          (opaque (contrast 0 0.85)))
      (assert (> sharp 150))
      (assert (< frosted (* sharp 0.7)))
      (assert (< opaque (* sharp 0.3)))
      (format t "Custom toolkit backdrop blurs pixels; opacity controls tint.~%"))))

(defun test-translated-geometry-cache (gl-gpu renderer)
  (gl-clear-geometry gl-gpu)
  (let ((builds (gl-gpu-geometry-builds gl-gpu)))
    (flet ((cells (color)
             (gl-begin-gpu-frame gl-gpu)
             (renderer-clip renderer (box-make :width 720 :height 520))
             (dotimes (index 600)
               (let* ((x (* 20 (mod index 30)))
                      (y (* 20 (floor index 30)))
                      (outer (rounded-polygon
                              (box-make :x x :y y :width 10 :height 10) 0))
                      (inner (rounded-polygon
                              (box-make :x (1+ x) :y (1+ y)
                                        :width 8 :height 8) 0)))
                 (renderer-polygons renderer (vector outer) color 1)
                 (renderer-polygons renderer (vector outer (reverse inner)) "#20c040" 1)))))
      (cells "#c04020")
      ;; More than 512 positions must reuse two shapes, not flush the cache.
      (assert (= (+ builds 2) (gl-gpu-geometry-builds gl-gpu)))
      (assert (= 2 (hash-table-count (gl-gpu-geometry gl-gpu))))
      (dolist (point '((5 5) (25 5) (585 385)))
        (let ((pixel (apply #'pixel-color point)))
          (assert (> (first pixel) 180))
          (assert (< (third pixel) 40))))
      (assert (> (second (pixel-color 0 5)) 180))
      (assert (< (first (pixel-color 15 5)) 50))
      (cells "#2040c0")
      (assert (= (+ builds 2) (gl-gpu-geometry-builds gl-gpu)))
      (assert (> (third (pixel-color 585 385)) 180))
      (assert (< (first (pixel-color 585 385)) 40))))
  (format t "Translated cell geometry stays cached across 600 positions.~%"))

(defun frame-pixels ()
  (let* ((count (* 720 520 4))
         (pixels (make-array count :element-type '(unsigned-byte 8))))
    (cffi:with-pointer-to-vector-data (data pixels)
      (cffi:foreign-funcall "glReadPixels"
                            :int 0 :int 0 :int 720 :int 520
                            :uint #x1908 :uint #x1401 :pointer data :void))
    pixels))

(defun test-surface-cache (gl-gpu renderer)
  ;; Compare the direct surface path with the original polygon fallback.
  (let ((fallback (%lui.tests.render-support:make-forward-renderer :font (renderer-font renderer) :target renderer)))
    (dolist (parameters '((10 20 90 60 0 nil)
                          (120 20 90 60 0 nil)
                          (10 20 90 60 7 nil)
                          (10 20 90 60 7 2)
                          (10 20 100 60 7 2)
                          (10 20 90 70 7 3)
                          (21/2 41/2 90 60 7 2)))
      (let ((box (box-make :x (first parameters) :y (second parameters)
                           :width (third parameters)
                           :height (fourth parameters)))
            (radius (fifth parameters))
            (thickness (sixth parameters)))
        (flet ((scene (target)
                 (gl-begin-gpu-frame gl-gpu)
                 (if thickness
                     (renderer-outline target box radius "#20c040" 0.7 thickness)
                     ;; else
                     (renderer-shape target box radius "#20c040" 0.7))
                 (frame-pixels)))
          (let ((expected (scene fallback)))
            (assert (equalp expected (scene renderer)))
            (assert (equalp expected (scene renderer))))))))
  (format t "Cached surfaces match polygon fills, borders and translations.~%"))

(defun test-fractional-resolution (gl-gpu renderer)
  (setf (gl-gpu-logical-width gl-gpu) 480
        (gl-gpu-logical-height gl-gpu) (/ 1040 3))
  (test-surface-cache gl-gpu renderer)
  (gl-begin-gpu-frame gl-gpu)
  (renderer-clip renderer (box-make :x 10 :y 10 :width 20 :height 20))
  (cffi:with-foreign-object (clip :int 4)
    (cffi:foreign-funcall "glGetIntegerv" :uint #x0c10 :pointer clip :void)
    (assert (equal '(15 475 30 30)
                   (loop :for i :below 4
                         :collect (cffi:mem-aref clip :int i)))))
  (renderer-polygons renderer '#(#((0 . 0) (40 . 0) (40 . 40) (0 . 40))) "#ffffff" 1)
  (cffi:with-foreign-object (pixel :uint8 4)
    (flet ((red-at (x)
             (cffi:foreign-funcall "glReadPixels"
                                   :int x :int 490 :int 1 :int 1
                                   :uint #x1908 :uint #x1401
                                   :pointer pixel :void)
             (cffi:mem-aref pixel :uint8)))
      (assert (> (red-at 16) 250))
      (assert (< (red-at 12) 50))
      (assert (< (red-at 46) 50))))
  (setf (gl-gpu-logical-width gl-gpu) 720 (gl-gpu-logical-height gl-gpu) 520))

(defun test-backdrop-cache (gl-gpu renderer)
  (let ((text (copy-seq "CASE"))
        (color (copy-seq "#20c040"))
        (contours (vector (vector (cons 35 40) (cons 180 40)
                                  (cons 180 85) (cons 35 85))))
        (extra t)
        (clip-width 240))
    (labels ((scene ()
               (gl-begin-gpu-frame gl-gpu)
               (renderer-clip renderer (box-make :width clip-width :height 130))
               (when extra
                 (renderer-polygons renderer contours color 1))
               (renderer-text renderer (renderer-font renderer) text 40 70 "#ffffff")
               (dolist (x '(30 400 185 60))
                 (let ((box (box-make :x x :y 30 :width 160 :height 80)))
                   (renderer-clip renderer (intersect-boxes
                             box (box-make :width 620 :height 85)))
                   (renderer-backdrop-effect renderer box 12 18)
                   (renderer-shape renderer box 12 "#405080" 0.3)))
               (frame-pixels))
             (check ()
               ;; Every warmed frame must match the same scene with no history.
               (let ((cached (scene)))
                 (gl-clear-backdrops gl-gpu)
                 (assert (equalp cached (scene)))
                 (let ((revision (gl-gpu-backdrop-revision gl-gpu)))
                   (assert (equalp cached (scene)))
                   (assert (= revision
                              (gl-gpu-backdrop-revision gl-gpu))))
                 ;; Regional texture coordinates must preserve the original
                 ;; full-frame sampling, apart from one channel's rounding bit.
                 (let ((area (symbol-function 'gl-backdrop-area)))
                   (unwind-protect
                        (progn
                          (setf (symbol-function 'gl-backdrop-area)
                                (lambda (target box frost)
                                  (declare (ignore box frost))
                                  (box-make :width (gl-gpu-width target)
                                            :height (gl-gpu-height target))))
                          (assert (every (lambda (a b) (<= (abs (- a b)) 1))
                                         cached (scene))))
                     (setf (symbol-function 'gl-backdrop-area)
                           area))))))
      (check)
      ;; Mutate the same input objects to catch aliases in retained cache keys.
      (setf (char text 0) #\c)
      (check)
      (setf (char color 1) #\e)
      (check)
      (incf (car (aref (aref contours 0) 0)) 15)
      (check)
      (setf extra nil)
      (check)
      (setf clip-width 110)
      (check)
      (setf (gl-gpu-logical-width gl-gpu) 480
            (gl-gpu-logical-height gl-gpu) (/ 1040 3))
      (check)
      (setf (gl-gpu-width gl-gpu) 360 (gl-gpu-height gl-gpu) 260)
      (check)
      (setf (gl-gpu-width gl-gpu) 720 (gl-gpu-height gl-gpu) 520
            (gl-gpu-logical-width gl-gpu) 720 (gl-gpu-logical-height gl-gpu) 520)
      (check)))
  (format t "Cached backdrops match fresh text, geometry, clip and resize draws.~%"))

(defun test-backdrop-cache-bounds (gl-gpu)
  (gl-clear-backdrops gl-gpu)
  (let ((area (box-make :width 512 :height 512)))
    ;; Each region is 1 MiB; exceeding the budget must release old textures.
    (dotimes (index 33)
      (gl-allocate-backdrop gl-gpu area (list index)))
    (assert (<= (gl-gpu-backdrop-bytes gl-gpu) (* 32 1024 1024))))
  (let ((textures
          (loop :for entry :being :the :hash-values
                  :of (gl-gpu-backdrops gl-gpu)
                :collect (gl-backdrop-texture entry))))
    (gl-clear-backdrops gl-gpu)
    (dolist (texture textures)
      (assert (zerop (cffi:foreign-funcall "glIsTexture"
                                         :uint texture :unsigned-char)))))
  (assert (zerop (gl-gpu-backdrop-bytes gl-gpu)))
  (assert (zerop (hash-table-count (gl-gpu-backdrops gl-gpu))))
  (format t "Backdrop texture storage is bounded and released.~%"))

(defun test-gallery-backdrop-cache (gl-gpu renderer context gallery)
  (setf (%lui.example.demo::gallery-toolkit gallery) lui.toolkit:glass)
  (dolist (page '(:controls :editing :layout :scroll :styles :menus))
    (setf (%lui.example.demo::gallery-page gallery) page)
    (dolist (point '((20 120) (180 120) (100 210) (500 210)))
      (with-frame (context 720 520
                   :events (vector (event-make :kind :move
                                                :x (first point)
                                                :y (second point))))
        (%lui.example.demo:draw gallery))
      (gl-begin-gpu-frame gl-gpu)
      (%paint-frame renderer context)
      (let ((expected (frame-pixels)))
        (gl-clear-backdrops gl-gpu)
        (gl-begin-gpu-frame gl-gpu)
        (%paint-frame renderer context)
        (assert (equalp expected (frame-pixels))))))
  (format t "Glass gallery pages match cached and fresh rendering.~%"))

(defun test-gallery-stipple (gl-gpu renderer context gallery)
  ;; Exercise the actual painter fallback, including its clipped scroll page.
  (let ((fallback (%lui.tests.render-support:make-forward-renderer :font (renderer-font renderer) :target renderer :surface-p t :clip-p t :text-p t :backdrop-p t)))
    (unwind-protect
         (progn
           (setf (%lui.example.demo::gallery-toolkit gallery)
             lui.toolkit:garnet)
           (dolist (scale '(1 3/2))
             (setf (gl-gpu-logical-width gl-gpu) (/ 720 scale)
                   (gl-gpu-logical-height gl-gpu) (/ 520 scale))
             (dolist (page '(:controls :editing :layout :scroll :styles :menus))
               (setf (%lui.example.demo::gallery-page gallery) page)
               (with-frame (context (/ 720 scale) (/ 520 scale))
                 (%lui.example.demo:draw gallery))
               (gl-begin-gpu-frame gl-gpu)
               (%paint-frame fallback context)
               (let ((expected (frame-pixels)))
                 (dotimes (i 2)
                   (gl-begin-gpu-frame gl-gpu)
                   (%paint-frame renderer context)
                   (assert (equalp expected (frame-pixels))))))))
      (setf (gl-gpu-logical-width gl-gpu) 720
            (gl-gpu-logical-height gl-gpu) 520)))
  (format t "Garnet stipples match polygon fallback at 1x and 1.5x.~%"))

(load "tests/gl-damage.lisp")

(let* ((font (font-open))
       #+sbcl (modes (sb-int:get-floating-point-modes))
       (gl-gpu (gl-open-gpu nil nil font 720 520))
       (renderer (gl-gpu-renderer gl-gpu))
       (context (make-context
                 :measure (lambda (widget width)
                            (%measure-widget renderer widget width))))
       (gallery (%lui.example.demo:make-gallery))
       (*unit* 8))
  (unwind-protect
       (progn
         #+sbcl
         (assert (equal modes (sb-int:get-floating-point-modes)))
         (test-surface-cache gl-gpu renderer)
         (test-opaque-compositing gl-gpu renderer context)
         (test-fractional-resolution gl-gpu renderer)
         (test-backdrop-frost gl-gpu renderer context)
         (test-backdrop-cache gl-gpu renderer)
         (test-backdrop-cache-bounds gl-gpu)
         (test-gallery-backdrop-cache gl-gpu renderer context gallery)
         (test-gallery-stipple gl-gpu renderer context gallery)
         (test-translated-geometry-cache gl-gpu renderer)
         (test-fractional-clip-damage gl-gpu renderer)
         (test-buffer-damage gl-gpu renderer context gallery)
         (with-frame (context 720 520) (%lui.example.demo:draw gallery))
         (gl-begin-gpu-frame gl-gpu)
         (%paint-frame renderer context)
         (assert (zerop (cffi:foreign-funcall "glGetError" :uint)))
         (capture-frame)
         (let ((builds (gl-gpu-geometry-builds gl-gpu)))
           (gl-begin-gpu-frame gl-gpu)
           (%paint-frame renderer context)
           (assert (= builds (gl-gpu-geometry-builds gl-gpu))))
         (gl-present-gpu gl-gpu)
         (format t "EGL/OpenGL shared demo and glass shader passed.~%"))
    (gl-close-gpu gl-gpu)
    (font-close font)))
