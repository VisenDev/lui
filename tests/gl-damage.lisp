(in-package #:%lui.tests.gl)

(defun call-with-test-buffers (draw)
  ;; Four identical single-sample targets: three retained back buffers and an
  ;; independent full-redraw oracle. No compositor or driver age is assumed.
  (cffi:with-foreign-objects ((frames :uint 4) (colors :uint 4) (old :int))
    (cffi:foreign-funcall "glGetIntegerv" :uint #x8ca6 :pointer old :void)
    (cffi:foreign-funcall "glGenFramebuffers" :int 4 :pointer frames :void)
    (cffi:foreign-funcall "glGenRenderbuffers" :int 4 :pointer colors :void)
    (unwind-protect
         (progn
           (dotimes (i 4)
             (cffi:foreign-funcall "glBindFramebuffer" :uint #x8d40
                                   :uint (cffi:mem-aref frames :uint i) :void)
             (cffi:foreign-funcall "glBindRenderbuffer" :uint #x8d41
                                   :uint (cffi:mem-aref colors :uint i) :void)
             (cffi:foreign-funcall "glRenderbufferStorage" :uint #x8d41
                                   :uint #x8058 :int 720 :int 520 :void)
             (cffi:foreign-funcall "glFramebufferRenderbuffer" :uint #x8d40
                                   :uint #x8ce0 :uint #x8d41
                                   :uint (cffi:mem-aref colors :uint i) :void)
             (assert (= #x8cd5 (cffi:foreign-funcall
                                "glCheckFramebufferStatus" :uint #x8d40 :uint))))
           (funcall draw (lambda (i)
                           (cffi:foreign-funcall "glBindFramebuffer"
                                                 :uint #x8d40 :uint (cffi:mem-aref frames :uint i)
                                                 :void))))
      (cffi:foreign-funcall "glBindFramebuffer" :uint #x8d40
                            :uint (cffi:mem-ref old :int) :void)
      (cffi:foreign-funcall "glDeleteFramebuffers" :int 4 :pointer frames :void)
      (cffi:foreign-funcall "glDeleteRenderbuffers" :int 4 :pointer colors :void))))

(defun test-buffer-damage (gpu renderer context gallery)
  (let ((direct (%lui.tests.render-support:make-forward-renderer
                 :font (renderer-font renderer) :target renderer
                 :surface-p t :clip-p t :text-p t :backdrop-p t))
        (serial 0)
        (shown (vector nil nil nil))
        (text (copy-seq "Mutable text"))
        (color (copy-seq "#a04070")))
    (unwind-protect
         (call-with-test-buffers
          (lambda (bind)
            (labels ((check (draw &optional (slot (mod serial 3)) force)
                       (with-frame (context (gl-gpu-logical-width gpu) (gl-gpu-logical-height gpu))
                         (funcall draw))
                       (funcall bind 3)
                       (gl-begin-gpu-frame gpu)
                       (%paint-frame direct context)
                       (let ((expected (frame-pixels))
                             (age (if (and (aref shown slot) (not force))
                                      (- serial (aref shown slot)) 0)))
                         (funcall bind slot)
                         (gl-begin-gpu-frame gpu age)
                         (%paint-frame renderer context)
                         (assert (equalp expected (frame-pixels))
                                 () "Retained buffer mismatch at frame ~D, age ~D"
                                 serial age)
                         (setf (aref shown slot) serial)
                         (incf serial))))
              ;; Every gallery page, repeated and rotated across three buffers.
              (dolist (toolkit %lui.example.demo::*toolkits*)
                (setf (%lui.example.demo::gallery-toolkit gallery) toolkit)
                (dolist (page %lui.example.demo::*pages*)
                  (setf (%lui.example.demo::gallery-page gallery) (first page))
                  (dolist (task (if (eq (first page) :seven)
                                    (mapcar #'first %lui.example.seven::*tasks*)
                                    '(nil)))
                    (when task
                      (setf (%lui.example.seven:state-task
                             (%lui.example.demo::gallery-seven gallery)) task))
                    (dotimes (i 3)
                      (check (lambda () (%lui.example.demo:draw gallery)))))))
              ;; Mutable strings, text size, fractional geometry, removal,
              ;; overlap, changed clips, forced discard, and ages 1/2/3/12.
              (dotimes (i 24)
                (setf (char text 0) (if (evenp i) #\m #\M)
                      (char color 1) (if (evenp i) #\a #\3))
                (check (lambda ()
                         (lui::qt-label text :id :text :foreground color
                                        :font-size (+ 12 (mod i 3)))
                         (lui::qt-button "Overlap" :id :button :position :fixed :offset-x (+ 20 (/ i 3))
                                         :offset-y 40 :width (fixed 100)
                                         :height (fixed 35))
                         (when (< (mod i 4) 2)
                           (lui::qt-label "Transient" :id :transient :position :fixed :offset-x 25
                                          :offset-y 43)))
                       (cond ((< i 12) 0) ((< i 14) 1) (t (mod i 3)))
                       (= i 15)))
              ;; Custom painters must run every time, even for identical nodes.
              ;; Translucent overlap must be rebuilt, not blended repeatedly.
              (let ((calls 0))
                (dotimes (i 6)
                  (check
                   (lambda ()
                     (canvas nil :id :custom :width (fixed 200)
                             :height (fixed 100)
                             :painter
                             (lambda (target node)
                               (incf calls)
                               (renderer-clip target (element-clip node))
                               (renderer-surface target
                                                 (box-make :x (+ 5 i) :y 10
                                                           :width 100 :height 40)
                                                 4 "#ff0011" 0.5)
                               (renderer-surface target
                                                 (box-make :x 20 :y 20 :width 100 :height 40)
                                                 2 "#0044ff" 0.35))))))
                (assert (= calls 12)))
              ;; An inherited standard painter must respect dynamic geometry.
              (let ((offset 0))
                (register-toolkit :test-damage-geometry :parent lui.toolkit:qt
                                  :geometry (lambda (widget)
                                              (declare (ignore widget))
                                              (make-geometry :left offset)))
                (dotimes (i 6)
                  (setf offset (* i 3))
                  (check (lambda ()
                           (with-toolkit (:test-damage-geometry)
                             (label "Changing geometry" :id :geometry :width (fixed 250)
                                    :height (fixed 50)))))))
              ;; An interrupted recording cannot validate the old raster.
              (handler-case
                  (renderer-call-with-frame renderer
                                            (lambda ()
                                              (renderer-surface renderer (box-make :width 40 :height 40) 0 "#ff0000" 1)
                                              (error "Interrupted paint")))
                (simple-error () nil))
              (assert (zerop (length (lui.backend::gl-gpu-commands gpu))))
              (check (lambda () (lui::qt-label "Recovered")))
              ;; Logical size changes invalidate history at fractional DPI.
              (setf (gl-gpu-logical-width gpu) 480
                    (gl-gpu-logical-height gpu) (/ 1040 3))
              (dotimes (i 6)
                (check (lambda ()
                         (lui::qt-label text :font-size 17)
                         (lui::qt-button "Scaled" :width (fixed (+ 75 i)))))))))
      (setf (gl-gpu-logical-width gpu) 720
            (gl-gpu-logical-height gpu) 520)
      (lui.backend::gl-release-frame gpu)))
  (assert (zerop (cffi:foreign-funcall "glGetError" :uint)))
  (format t "Buffer-age repairs match full redraws across gallery and mutations.~%"))

(defun test-fractional-clip-damage (gpu renderer)
  ;; The original scissor rounds outward in physical pixels. A logical clip
  ;; may miss a shape completely while still allowing its edge pixel to draw.
  (let ((direct (%lui.tests.render-support:make-forward-renderer
                 :font (renderer-font renderer) :target renderer
                 :surface-p t :clip-p t))
        (serial 0))
    (unwind-protect
         (call-with-test-buffers
          (lambda (bind)
            (dolist (scale '(1 5/4 3/2))
              (setf (gl-gpu-logical-width gpu) (/ 720 scale)
                    (gl-gpu-logical-height gpu) (/ 520 scale))
              (labels ((rectangle (coordinates)
                         (destructuring-bind (x y width height) coordinates
                           (box-make :x (/ x scale) :y (/ y scale)
                                     :width (/ width scale)
                                     :height (/ height scale))))
                       (check (shape clip color &optional marker)
                         (flet ((draw (target)
                                  (let ((surface
                                         (rectangle '(0 0 720 520))))
                                    (renderer-clip target surface)
                                    (renderer-surface target surface 0 "#ffffff" 1)
                                    (when marker
                                      (renderer-surface target
                                                        (box-make :x 9 :y 0 :width 1 :height 40)
                                                        0 marker 1))
                                    (renderer-clip target clip)
                                    (renderer-surface target shape 0 color 0.5))))
                           (funcall bind 3)
                           (gl-begin-gpu-frame gpu)
                           (draw direct)
                           (let ((expected (frame-pixels)))
                             (funcall bind 0)
                             (gl-begin-gpu-frame gpu (if (zerop serial) 0 1))
                             (renderer-call-with-frame renderer (lambda () (draw renderer)))
                             (assert (equalp expected (frame-pixels)) ()
                                     "Fractional scissor mismatch: scale ~S, frame ~D"
                                     scale serial)
                             (incf serial)))))
                (dolist (pair '(((0 10 53/5 10) (107/10 0 30 40))
                                ((52/5 10 10 10) (0 0 103/10 40))
                                ((10 0 10 53/5) (0 107/10 40 30))
                                ((10 52/5 10 10) (0 0 40 103/10))))
                  (dolist (color '("#ff0000" "#ff0000" "#0000ff" "#0000ff"))
                    (check (rectangle (first pair))
                           (rectangle (second pair)) color)))
                ;; Repainting a neighbor must neither omit nor blend twice the
                ;; pixels shared by outward-rounded damage and widget clips.
                (dolist (start '(101/10 109/10))
                  (dolist (marker '("#00ff00" "#ff00ff" "#00ff00"))
                    (check (box-make :x 10 :y 10 :width 2 :height 20)
                           (box-make :x start :y 0 :width 20 :height 40)
                           "#ff0000" marker)))))))
      (setf (gl-gpu-logical-width gpu) 720
            (gl-gpu-logical-height gpu) 520)
      (lui.backend::gl-release-frame gpu)))
  (format t "Fractional clips match direct painting on every edge and DPI.~%"))
