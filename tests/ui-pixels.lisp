;;; Loaded by ui-fuzz only when UI_FUZZ_PIXELS=1. Requires offscreen EGL/OpenGL.
(asdf:load-system "lui/gl")
(load "tests/gl-support.lisp")
(in-package #:%lui.tests.ui-fuzz)

(defun write-pixels (path pixels)
  "Save bottom-up OpenGL RGBA data as a portable, top-down RGB image."
  (ensure-directories-exist path)
  (with-open-file (out path :direction :output :if-exists :supersede :element-type '(unsigned-byte 8))
    (map nil (lambda (ch) (write-byte (char-code ch) out)) (format nil "P6~%720 520~%255~%"))
    (loop :for y :downfrom 519 :to 0 :do
      (dotimes (x 720)
        (dotimes (channel 3)
          (write-byte (aref pixels (+ (* 4 (+ (* y 720) x)) channel)) out))))))

(defun assert-pixels (expected actual serial age &optional (save t))
  "Compare every RGBA byte, preserving images and the first mismatch on failure."
  (let ((offset (mismatch expected actual)))
    (when offset
      (when save
        (write-pixels "build/ui-pixels/expected.ppm" expected)
        (write-pixels "build/ui-pixels/actual.ppm" actual))
      (error "Pixel mismatch: frame ~D age ~D at (~D,~D) channel ~D: ~D versus ~D"
             serial age (mod (floor offset 4) 720) (- 519 (floor offset (* 720 4)))
             (mod offset 4) (aref expected offset) (aref actual offset)))))

(defun check-pixel-oracle ()
  "Prove that a one-channel, one-pixel corruption cannot pass comparison."
  (let ((expected (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
        (actual (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0)))
    (assert-pixels expected actual 0 0 nil)
    (setf (aref actual 7) 1)
    (assert (handler-case (progn (assert-pixels expected actual 0 0 nil) nil)
              (simple-error () t)))))

(defun check-solid-pixels ()
  "Check known circle colors, ancestor clipping and removal independently of redraw parity."
  (let* ((context (make-context :measure (lambda (widget width) (%measure-widget *renderer* widget width))))
         (canvas (lui.retained:make-canvas '((:circle 35 20 20 nil "#ff0000"))
                                           :width (fixed 80) :height (fixed 40) :background "#ffffff"))
         (tree (lui.retained:make-column :width (fixed 40) :height (fixed 40)
                                         :clip-p t :scrollbar-p nil :padding 0
                                         :children (vector canvas (lui.retained:make-label ""
                                                          :width (fixed 0) :height (fixed 0))))))
    (labels ((check (visible)
               (setf (lui.retained::node-visible-p canvas) visible)
               (call-with-frame context 240 120
                 (lambda () (call-with-palette (make-palette :window-background "#ffffff")
                              (lambda () (lui.retained:draw tree)))))
               (multiple-value-bind (pixels scale) (funcall *paint-check* context)
                 (dolist (x '(25 35 50))
                   (let* ((offset (* 4 (+ (* (- 519 (floor (* 20 scale))) 720) (floor (* x scale)))))
                          (red (and visible (< x 40))))
                     (assert (equal (loop :for c :below 4 :collect (aref pixels (+ offset c)))
                                    (if red '(255 0 0 255) '(255 255 255 255)))))))))
      (dotimes (i 24) (check (evenp i))))))

(defun check-stipple-eviction ()
  "Exercise the fallback pattern cache at capacity and verify it rebuilds the same contours."
  (let* ((batches nil)
         (renderer (%lui.tests.render-support:make-test-renderer
                    :polygons (lambda (paths color alpha)
                                (declare (ignore color alpha)) (push paths batches))))
         (widget (lui::make-widget :palette '(:outline "#000000")))
         (first (box-make :width 8 :height 8)))
    (lui::garnet-stipple renderer widget first)
    (let ((expected (first batches)))
      (loop :for x :from 1 :below 257 :do
        (lui::garnet-stipple renderer widget (box-make :x x :width 8 :height 8)))
      (assert (= 1 (hash-table-count (renderer-patterns renderer))))
      (lui::garnet-stipple renderer widget first)
      (assert (equalp expected (first batches))))))

(defun check-painter-states ()
  "Keep controls visible while exercising state, zero/tiny size and selection branches."
  (dolist (toolkit (list lui.toolkit:qt lui.toolkit:macos lui.toolkit:garnet
                        lui.toolkit:motif lui.toolkit:glass))
    (dolist (kind '(:button :tab :checkbox :radio :slider :text-field :gauge :spinner :panel :cell :list-item))
      (let* ((context (make-context :measure (lambda (widget width) (%measure-widget *renderer* widget width))))
             (node (case kind
                     (:button (lui.retained:make-button "Button λ"))
                     (:tab (lui.retained:make-tab "Selected" :selected-p t))
                     (:checkbox (lui.retained:make-checkbox "Check" :value t))
                     (:radio (lui.retained:make-radio :choice "Radio" :value :choice))
                     (:slider (lui.retained:make-slider :value 0.5))
                     (:text-field (lui.retained:make-text-field :value (format nil "Select λ 😀~%second line")))
                     (:cell (lui.retained:make-cell "Cell" :selected-p t))
                     (:list-item (lui.retained:make-list-item "Item" :selected-p t))
                     (:gauge (lui.retained:make-gauge 0.5))
                     (:spinner (lui.retained:make-spinner))
                     (:panel (lui.retained:make-panel :padding 0)))))
        (labels ((frame (&optional events)
                   (call-with-frame context 240 120
                     (lambda () (call-with-toolkit toolkit (lambda () (lui.retained:draw node)))) :events events)
                   (check-layout (context-root context) 240 120)
                   (funcall *paint-check* context)))
          (dolist (size '(100 1 0 24))
            (setf (lui.retained::node-width node) (fixed size)
                  (lui.retained::node-height node) (fixed size))
            (frame)
            (frame (vector (event-make :kind :move :x 10 :y 10)))
            (frame (vector (event-make :kind :press :x 10 :y 10 :button :primary)))
            (frame (vector (event-make :kind :release :x 10 :y 10 :button :primary)))
            (frame (vector (event-make :kind :tab)))
            (frame (vector (event-make :kind :key :key lui.key:select-all)))
            (funcall (fdefinition (list 'setf (find-symbol (format nil "~A-DISABLED-P" kind) :lui.retained))) t node)
            (frame)
            (funcall (fdefinition (list 'setf (find-symbol (format nil "~A-DISABLED-P" kind) :lui.retained)))
                     nil node)))))))

(defun call-with-pixel-checks (font run)
  "Compare fresh direct painting to cached painting with rotating buffer ages and DPI."
  (let* ((gpu (lui.backend:gl-open-gpu nil nil font 720 520))
         (*renderer* (lui.backend:gl-gpu-renderer gpu))
         (direct (%lui.tests.render-support:make-forward-renderer
                  :font font :target *renderer* :surface-p t :clip-p t :text-p t :backdrop-p t))
         (shown (vector nil nil nil))
         (serial 0)
         (frame 0)
         (previous nil))
    (unwind-protect
         (%lui.tests.gl::call-with-test-buffers
          (lambda (bind)
            (let ((*paint-check*
                    (lambda (context)
                      ;; A seed replay starts with the same buffer history and DPI schedule.
                      (unless (eq previous context)
                        (setf previous context frame 0)
                        (fill shown nil)
                        (lui.backend::gl-release-frame gpu))
                      (let* ((slot (if (< (mod frame 17) 10) 0 (mod frame 3)))
                             (age (if (and (aref shown slot) (not (zerop (mod frame 23))))
                                      (- frame (aref shown slot)) 0))
                             (scale (aref #(1 5/4 3/2) (mod (floor frame 7) 3))))
                        (setf (lui.backend:gl-gpu-logical-width gpu) (/ 720 scale)
                              (lui.backend:gl-gpu-logical-height gpu) (/ 520 scale))
                        (funcall bind 3)
                        (lui.backend:gl-begin-gpu-frame gpu)
                        (%paint-frame direct context)
                        (let ((expected (%lui.tests.gl::frame-pixels)))
                          (funcall bind slot)
                          (lui.backend:gl-begin-gpu-frame gpu age)
                          (%paint-frame *renderer* context)
                          (let ((actual (%lui.tests.gl::frame-pixels)))
                            (assert-pixels expected actual serial age)
                            (assert (zerop (cffi:foreign-funcall "glGetError" :uint)))
                            (setf (aref shown slot) frame)
                            (incf serial)
                            (incf frame)
                            (values actual scale)))))))
              (check-pixel-oracle)
              (check-stipple-eviction)
              (check-solid-pixels)
              (check-painter-states)
              (funcall run))))
      (lui.backend:gl-close-gpu gpu))
    (format t "Pixel fuzz PASS: ~D full RGBA comparisons, rotating buffers, scales 1/1.25/1.5.~%" serial)))
