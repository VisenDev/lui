(in-package #:lui.backend)

(cffi:define-foreign-library gl-egl
    (:unix (:or "libEGL.so.1" "libEGL.so")))
(cffi:define-foreign-library gl-opengl
    (:darwin (:framework "OpenGL"))
  (:unix (:or "libGL.so.1" "libGL.so")))
(cffi:use-foreign-library gl-opengl)

(defmacro gl-with-driver-float-mode (&body body)
  "Initialize native drivers with traps masked, restoring the caller's FP state."
  ;; Mesa worker threads inherit their creator's floating-point environment.
  ;; Mask before EGL creates them; masking only later drawing calls is too late.
  #+sbcl
  (let ((modes (gensym "MODES")))
    `(let ((,modes (sb-int:get-floating-point-modes)))
       (unwind-protect
            (sb-int:with-float-traps-masked
                (:invalid :divide-by-zero :overflow :underflow :inexact)
              ,@body)
         (apply #'sb-int:set-floating-point-modes ,modes))))
  #-sbcl `(progn ,@body))

(defmacro call-gl (name &rest args)
  "Call a named OpenGL entry point through CFFI with explicit foreign argument types."
  `(cffi:foreign-funcall ,name ,@args))

(defmacro gl-call-egl (name &rest args)
  "Call a named EGL entry point through CFFI with explicit foreign argument types."
  ;; Resolve EGL only when using an EGL context, including on early-binding
  ;; FFI implementations. GLX needs libGL but does not require libEGL.
  `(cffi:foreign-funcall-pointer
    (cffi:foreign-symbol-pointer ,name :library 'gl-egl) () ,@args))

(defstruct (gl-ink (:constructor gl-make-gl-ink) (:copier gl-copy-gl-ink))
  "An immutable drawing command and its conservative physical scissor bounds."
  (bounds (box-make) :type box)
  (key nil :type list))

(defstruct (gl-backdrop (:constructor gl-make-gl-backdrop) (:copier gl-copy-gl-backdrop))
  "A regional background texture and the drawing commands that produced it."
  (texture 0 :type integer)
  (sources (make-array 0 :element-type 'gl-ink) :type (vector gl-ink))
  (revision 0 :type integer))

(defstruct (gl-gpu (:constructor gl-make-gpu) (:copier gl-copy-gpu))
  "GL drawing resources and viewport dimensions for a current compatibility context."
  (swap-interval -1 :type integer)
  display surface context renderer
  (geometry (make-hash-table :test 'equalp) :type hash-table)
  (glyphs (make-hash-table :test 'eq) :type hash-table)
  (geometry-builds 0 :type integer)
  (program 0 :type integer)
  (clip (box-make) :type box)
  (ink (make-array 0 :element-type 'gl-ink :adjustable t :fill-pointer 0)
       :type (vector gl-ink))
  (backdrops (make-hash-table :test 'equal) :type hash-table)
  (backdrop-bytes 0 :type integer)
  (backdrop-revision 0 :type integer)
  (backdrop-size nil :type list)
  (width 1 :type integer)
  (height 1 :type integer)
  (logical-width 1 :type real)
  (logical-height 1 :type real))

(defparameter *gl-vertex-source*
  "#version 120
void main() { gl_Position = ftransform(); }")

(defparameter *gl-backdrop-fragment-source*
  "#version 120
uniform sampler2D backdrop;
uniform vec2 resolution;
uniform vec2 origin;
uniform vec4 bounds;
uniform float frost;
uniform float pixelScale;
void main() {
  vec2 p = gl_FragCoord.xy;
  vec2 lo = bounds.xy;
  vec2 hi = bounds.xy + bounds.zw;
  vec2 center = (lo + hi) * 0.5;
  float edge = min(min(p.x-lo.x, hi.x-p.x),
                   min(p.y-lo.y, hi.y-p.y));
  vec2 bend = normalize(p-center+vec2(0.001))
              * (3.0*pixelScale)
              * (1.0-smoothstep(0.0,12.0*pixelScale,edge));
  vec3 color = vec3(0.0);
  for (int x=-2; x<=2; ++x)
    for (int y=-2; y<=2; ++y)
      color += texture2D(backdrop,
        (p-origin+bend+vec2(float(x),float(y))*frost*0.25)
        /resolution).rgb;
  color /= 25.0;
  float luma = dot(color,vec3(0.2126,0.7152,0.0722));
  gl_FragColor = vec4(mix(vec3(luma),color,1.3),1.0);
}")

(fn (gl-compile-shader integer) ((kind integer) (source string))
  "Compile SOURCE as KIND and signal BACKEND-ERROR with the shader log on failure."
  (let ((shader (call-gl "glCreateShader" :uint kind :uint)))
    (cffi:with-foreign-string (text source)
      (cffi:with-foreign-object (strings :pointer)
        (setf (cffi:mem-ref strings :pointer) text)
        (call-gl "glShaderSource" :uint shader :int 1
                 :pointer strings :pointer (cffi:null-pointer) :void)))
    (call-gl "glCompileShader" :uint shader :void)
    (cffi:with-foreign-object (status :int)
      (call-gl "glGetShaderiv" :uint shader :uint #x8b81
               :pointer status :void)
      (when (zerop (cffi:mem-ref status :int))
        (cffi:with-foreign-object (log :char 4096)
          (call-gl "glGetShaderInfoLog" :uint shader :int 4096
                   :pointer (cffi:null-pointer) :pointer log :void)
          (call-gl "glDeleteShader" :uint shader :void)
          (error 'backend-error
                 :backend :gl
                 :operation :compile-shader
                 :format-control "GL shader: ~A"
                 :format-arguments (list (cffi:foreign-string-to-lisp
                                          log))))))
    shader))

(fn (gl-make-program integer) ()
  "Link the backdrop shader program and signal BACKEND-ERROR on link failure."
  (let ((vertex (gl-compile-shader #x8b31 *gl-vertex-source*))
        (fragment 0)
        (program (call-gl "glCreateProgram" :uint)))
    (unwind-protect
         (progn
           (setf fragment (gl-compile-shader #x8b30 *gl-backdrop-fragment-source*))
           (call-gl "glAttachShader" :uint program :uint vertex :void)
           (call-gl "glAttachShader" :uint program :uint fragment :void)
           (call-gl "glLinkProgram" :uint program :void)
           (cffi:with-foreign-object (status :int)
             (call-gl "glGetProgramiv" :uint program :uint #x8b82
                      :pointer status :void)
             (when (zerop (cffi:mem-ref status :int))
               (call-gl "glDeleteProgram" :uint program :void)
               (error 'backend-error
                      :backend :gl
                      :operation :make-program
                      :format-control "Cannot link the GL backdrop shader.")))
           program)
      (call-gl "glDeleteShader" :uint vertex :void)
      (when (plusp fragment)
        (call-gl "glDeleteShader" :uint fragment :void)))))

(fn (gl-clear-geometry hash-table)
    ((gl-gpu gl-gpu) &optional ((cache hash-table) (gl-gpu-geometry gl-gpu)))
  "Delete cached OpenGL display lists and clear the selected geometry cache."
  (maphash (lambda (key display-list)
             (declare (ignore key))
             (call-gl "glDeleteLists" :uint display-list :int 1 :void))
           cache)
  (clrhash cache))

(fn (gl-color (values)) ((color string) (alpha real))
  "Set the current OpenGL color from a hexadecimal color and alpha."
  (let ((rgba (color-components color alpha)))
    (call-gl "glColor4f" :float (aref rgba 0) :float (aref rgba 1)
             :float (aref rgba 2) :float (aref rgba 3) :void))
  (values))

(fn (gl-geometry (values))
    ((gl-gpu gl-gpu) (contours (or contours function))
     &optional ((cache hash-table) (gl-gpu-geometry gl-gpu))
     ((key (or list contours function)) contours))
  "Cache filled contours or a triangle emitter in an OpenGL display list."
  (let ((display-list (gethash key cache)))
    (unless display-list
      ;; Keep resize/animation variants bounded; glyphs use font-unit contours.
      (when (>= (hash-table-count cache) 512)
        (gl-clear-geometry gl-gpu cache))
      (setf display-list (call-gl "glGenLists" :int 1 :uint))
      (when (zerop display-list) (error 'backend-error
                                        :backend :gl
                                        :operation :gl-geometry
                                        :format-control "Cannot allocate GL geometry."))
      (call-gl "glNewList" :uint display-list :uint #x1300 :void)
      (unwind-protect
           (progn
             (call-gl "glBegin" :uint 4 :void)
             (unwind-protect
                  (if (functionp contours)
                      (funcall contours)
                      ;; else
                      (%trapezoids
                       contours
                       (lambda (quad)
                         (dolist (index '(0 1 2 0 2 3))
                           (let ((point (aref quad index)))
                             (call-gl "glVertex2f"
                                      :float (float (car point) 1.0f0)
                                      :float (float (cdr point) 1.0f0) :void))))))
               (call-gl "glEnd" :void)))
        (call-gl "glEndList" :void))
      (incf (gl-gpu-geometry-builds gl-gpu))
      (setf (gethash key cache) display-list))
    (call-gl "glCallList" :uint display-list :void))
  (values))

(fn (gl-polygons (values))
    ((gl-gpu gl-gpu) (contours contours) (color string) (alpha real))
  "Set fill color and draw contour geometry through GPU."
  (gl-color color alpha)
  (gl-geometry gl-gpu contours)
  (values))

(fn (gl-record-ink (values)) ((gl-gpu gl-gpu) (key list))
  "Record immutable drawing data so cached backgrounds detect content changes."
  (let ((clip (gl-gpu-clip gl-gpu)))
    (vector-push-extend
     (gl-make-gl-ink :bounds clip
                  :key (list (box-x clip) (box-y clip)
                             (box-width clip) (box-height clip) key))
     (gl-gpu-ink gl-gpu)))
  (values))

(fn (gl-shape (values))
    ((gl-gpu gl-gpu) (contours contours) (color string) (alpha real))
  "Paint a rounded surface or outline using cached contour geometry."
  (gl-record-ink gl-gpu
              (list :shape
                    (map 'list (lambda (contour)
                                 (map 'list #'copy-list contour))
                         contours)
                    (copy-seq color) alpha))
  ;; Stipples reuse large contour batches in screen coordinates.
  ;; Submit them directly instead of copying thousands of points per frame.
  (when (> (length contours) 8)
    (return-from gl-shape (gl-polygons gl-gpu contours color alpha)))
  ;; Cache the shape, not every screen position of a cell or debugger row.
  (let ((origin (let ((contour (find-if (lambda (points) (plusp (length
                                                                 points)))
                                        contours)))
                  (when contour (aref contour 0)))))
    (when origin
      (let* ((x (car origin))
             (y (cdr origin))
             (local (map 'contours (lambda (contour)
                                     (map 'contour (lambda (point)
                                                     (cons (- (car point) x)
                                                           (- (cdr point) y)))
                                          contour))
                         contours)))
        (call-gl "glPushMatrix" :void)
        (unwind-protect
             (progn
               (call-gl "glTranslatef" :float (float x 1.0f0)
                        :float (float y 1.0f0) :float 0.0f0 :void)
               (gl-polygons gl-gpu local color alpha))
          (call-gl "glPopMatrix" :void)))))
  (values))

(fn (gl-surface-contours contours)
    ((width real) (height real) (radius real) (thickness (or null real)))
  "Build local fill or border contours for a previously unseen surface size."
  (let* ((box (box-make :width width :height height))
         (outer (rounded-polygon box radius)))
    (if thickness
        (%typed-vector contour outer
                       (reverse (rounded-polygon
                                 (inset-box box thickness)
                                 (max 0 (- radius thickness)))))

        ;; else
        (%typed-vector contour outer))))

(fn (gl-surface (values))
    ((gl-gpu gl-gpu) (box box) (radius real) (color string) (alpha real)
     &optional ((thickness (or null real)) nil))
  "Draw a cached local surface without rebuilding or copying its contour points."
  (let* ((key (list :surface (box-width box) (box-height box)
                    radius thickness))
         (display-list (gethash key (gl-gpu-geometry gl-gpu))))
    (gl-record-ink gl-gpu (list key (box-x box) (box-y box)
                         (copy-seq color) alpha))
    (gl-color color alpha)
    (call-gl "glPushMatrix" :void)
    (unwind-protect
         (progn
           (call-gl "glTranslatef" :float (float (box-x box) 1.0f0)
                    :float (float (box-y box) 1.0f0) :float 0.0f0 :void)
           (if display-list
               (call-gl "glCallList" :uint display-list :void)
               ;; else
               (gl-geometry gl-gpu
                            (gl-surface-contours (box-width box)
                                              (box-height box)
                                              radius thickness)
                            (gl-gpu-geometry gl-gpu) key)))
      (call-gl "glPopMatrix" :void)))
  (values))

(fn (gl-text (values)) ((gl-gpu gl-gpu) (font font) (text string)
                        (x real) (y real) (color string))
  "Paint font glyph outlines at the requested font-baseline and color."
  (gl-record-ink gl-gpu (list :text (native-font-loader font) (font-size font)
                        (copy-seq text) x y (copy-seq color)))
  (let* ((loader (native-font-loader font))
         (scale (float (/ (font-size font) (zpb-ttf:units/em loader)) 1.0f0))
         (advance 0)
         (previous nil))
    (gl-color color 1)
    (call-gl "glPushMatrix" :void)
    (unwind-protect
         (progn
           (call-gl "glTranslatef" :float (float x 1.0f0)
                    :float (float y 1.0f0) :float 0.0f0 :void)
           (call-gl "glScalef" :float scale :float (- scale) :float 1.0f0
                    :void)
           (loop :for char :across text
                 :do (multiple-value-bind (width kerning)
                         (font-glyph-metrics font char previous)
                       (when previous
                         (call-gl "glTranslatef"
                                  :float (float (+ advance kerning) 1.0f0)
                                  :float 0.0f0 :float 0.0f0 :void))
                       ;; Font-unit outlines are stable objects.
                       (gl-geometry gl-gpu (font-glyph-polygons font char)
                                    (gl-gpu-glyphs gl-gpu))
                       (setf advance width previous char))))
      (call-gl "glPopMatrix" :void)))
  (values))

(fn (gl-stipple (values))
    ((gl-gpu gl-gpu) (box box) (border (or null real)) (color string))
  "Draw cached checkerboard triangles without allocating or hashing contours."
  (let* ((left (ceiling (box-x box)))
         (top (ceiling (box-y box)))
         (right (floor (box-right box)))
         (bottom (floor (box-bottom box)))
         (key (list :stipple left top right bottom border)))
    (gl-record-ink gl-gpu (list key (copy-seq color)))
    (gl-color color 1)
    (gl-geometry
     gl-gpu
     (lambda ()
       (loop :for y :from top :below bottom
             :do (loop :for x :from (+ left (mod (+ left y) 2))
                       :below right :by 2
                       :when (or (null border)
                                 (< x (+ left border)) (>= x (- right border))
                                 (< y (+ top border)) (>= y (- bottom border)))
                       :do (dolist (corner '((0 . 0) (1 . 0) (1 . 1)
                                             (0 . 0) (1 . 1) (0 . 1)))
                             (call-gl "glVertex2f"
                                      :float (float (+ x (car corner)) 1.0f0)
                                      :float (float (+ y (cdr corner)) 1.0f0)
                                      :void)))))
     (gl-gpu-geometry gl-gpu) key))
  (values))

(fn (gl-pixel-box box) ((gl-gpu gl-gpu) (box box))
  "Scale logical BOX coordinates to framebuffer pixels."
  (let ((sx (/ (gl-gpu-width gl-gpu) (gl-gpu-logical-width gl-gpu)))
        (sy (/ (gl-gpu-height gl-gpu) (gl-gpu-logical-height gl-gpu))))
    (box-make :x (* sx (box-x box)) :y (* sy (box-y box))
              :width (* sx (box-width box))
              :height (* sy (box-height box)))))

(fn (gl-clip (values)) ((gl-gpu gl-gpu) (box box))
  "Set OpenGL scissoring from a logical clip rectangle."
  (let* ((pixels (gl-pixel-box gl-gpu box))
         (left (floor (box-x pixels)))
         (top (floor (box-y pixels)))
         (right (ceiling (box-right pixels)))
         (bottom (ceiling (box-bottom pixels))))
    (setf (gl-gpu-clip gl-gpu)
          (box-make :x left
                    :y (min top (- (gl-gpu-height gl-gpu)
                                   (max 0 (- bottom top))))
                    :width (max 0 (- right left))
                    :height (max 0 (- bottom top))))
    (call-gl "glScissor" :int left
             :int (max 0 (- (gl-gpu-height gl-gpu) bottom))
             :int (max 0 (- right left))
             :int (max 0 (- bottom top)) :void))
  (values))

(fn (gl-uniform integer) ((gl-gpu gl-gpu) (name string))
  "Look up a named uniform location in GPU's backdrop shader program."
  (call-gl "glGetUniformLocation" :uint (gl-gpu-program gl-gpu)
           :string name :int))

(fn (gl-backdrop-area box) ((gl-gpu gl-gpu) (box box) (frost real))
  "Bound the visible background and all refraction, blur, and bilinear samples."
  (let* ((w (gl-gpu-width gl-gpu))
         (h (gl-gpu-height gl-gpu))
         (area (intersect-boxes (gl-pixel-box gl-gpu box) (gl-gpu-clip gl-gpu)))
         (scale (/ w (gl-gpu-logical-width gl-gpu)))
         ;; Refraction, the outer blur taps, and bilinear interpolation.
         (margin (ceiling (+ 2 (* scale (+ 3 (/ (abs frost) 2))))))
         (x (max 0 (- (floor (box-x area)) margin)))
         (top (max 0 (- (floor (box-y area)) margin)))
         (right (min w (+ (ceiling (box-right area))
                          margin)))
         (bottom (min h (+ (ceiling (box-bottom area)) margin))))
    (box-make :x x :y top :width (max 0 (- right x))
              :height (max 0 (- bottom top)))))

(fn (gl-clear-backdrops (values)) ((gl-gpu gl-gpu))
  "Delete cached regional textures and their retained drawing dependencies."
  (cffi:with-foreign-object (texture :uint)
    (maphash (lambda (key entry)
               (declare (ignore key))
               (setf (cffi:mem-ref texture :uint) (gl-backdrop-texture entry))
               (call-gl "glDeleteTextures" :int 1 :pointer texture :void))
             (gl-gpu-backdrops gl-gpu)))
  (clrhash (gl-gpu-backdrops gl-gpu))
  (setf (gl-gpu-backdrop-bytes gl-gpu) 0)
  (values))

(fn (gl-allocate-backdrop gl-backdrop) ((gl-gpu gl-gpu) (area box) (key list))
  "Allocate a regional texture, bounding retained storage to 32 MiB or one region."
  (let ((bytes (* 4 (box-width area) (box-height area)))
        (entry (gl-make-gl-backdrop)))
    (when (or (>= (hash-table-count (gl-gpu-backdrops gl-gpu)) 128)
              (> (+ (gl-gpu-backdrop-bytes gl-gpu) bytes) (* 32 1024 1024)))
      (gl-clear-backdrops gl-gpu))
    (cffi:with-foreign-object (texture :uint)
      (call-gl "glGenTextures" :int 1 :pointer texture :void)
      (setf (gl-backdrop-texture entry) (cffi:mem-ref texture :uint)))
    (setf (gethash key (gl-gpu-backdrops gl-gpu)) entry)
    (incf (gl-gpu-backdrop-bytes gl-gpu) bytes)
    (call-gl "glBindTexture" :uint #x0de1
             :uint (gl-backdrop-texture entry) :void)
    (dolist (parameter '(#x2801 #x2800))
      (call-gl "glTexParameteri" :uint #x0de1
               :uint parameter :int #x2601 :void))
    (dolist (parameter '(#x2802 #x2803))
      (call-gl "glTexParameteri" :uint #x0de1
               :uint parameter :int #x812f :void))
    (call-gl "glTexImage2D" :uint #x0de1 :int 0 :int #x8058
             :int (box-width area) :int (box-height area)
             :int 0 :uint #x1908 :uint #x1401
             :pointer (cffi:null-pointer) :void)
    entry))

(fn (gl-select-backdrop-sources (vector gl-ink)) ((gl-gpu gl-gpu) (area box))
  "Select earlier commands whose scissor can affect this background's samples."
  (remove-if-not
   (lambda (ink)
     (let ((box (gl-ink-bounds ink)))
       (and (< (box-x box) (box-right area))
            (< (box-x area) (box-right box))
            (< (box-y box) (box-bottom area))
            (< (box-y area) (box-bottom box)))))
   (gl-gpu-ink gl-gpu)))

(fn (gl-cached-backdrop gl-backdrop) ((gl-gpu gl-gpu) (area box))
  "Copy a background only when its preceding drawing commands changed."
  (let* ((key (list (box-x area) (box-y area)
                    (box-width area) (box-height area)))
         (entry (or (gethash key (gl-gpu-backdrops gl-gpu))
                    (gl-allocate-backdrop gl-gpu area key)))
         (sources (gl-select-backdrop-sources gl-gpu area))
         (previous (gl-backdrop-sources entry)))
    (call-gl "glBindTexture" :uint #x0de1
             :uint (gl-backdrop-texture entry) :void)
    ;; EQUAL is intentional: EQUALP would miss case-only text/color changes.
    (unless (and (plusp (gl-backdrop-revision entry))
                 (= (length sources) (length previous))
                 (every (lambda (a b) (equal (gl-ink-key a) (gl-ink-key b)))
                        sources previous))
      (call-gl "glCopyTexSubImage2D" :uint #x0de1 :int 0 :int 0 :int 0
               :int (box-x area) :int (- (gl-gpu-height gl-gpu) (box-bottom area))
               :int (box-width area) :int (box-height area) :void)
      (setf (gl-backdrop-sources entry) sources
            (gl-backdrop-revision entry) (incf (gl-gpu-backdrop-revision gl-gpu))))
    entry))

(fn (gl-backdrop-effect (values))
    ((gl-gpu gl-gpu) (box box) (radius real) (frost real))
  "Sample and blur the existing framebuffer behind a rounded translucent surface."
  (let ((area (gl-backdrop-area gl-gpu box frost)))
    (unless (and (plusp (box-width area)) (plusp (box-height area)))
      (return-from gl-backdrop-effect (values)))
    (let ((entry (gl-cached-backdrop gl-gpu area)))
      (gl-record-ink gl-gpu (list :backdrop (gl-backdrop-revision entry)
                            (box-x box) (box-y box) (box-width box)
                            (box-height box) radius frost)))

    ;; Configure the blur shader in physical pixels, then paint its contour.
    (call-gl "glUseProgram" :uint (gl-gpu-program gl-gpu) :void)
    (unwind-protect
         (progn
           (call-gl "glUniform1i" :int (gl-uniform gl-gpu "backdrop")
                    :int 0 :void)
           (call-gl "glUniform2f" :int (gl-uniform gl-gpu "resolution")
                    :float (float (box-width area) 1.0f0)
                    :float (float (box-height area) 1.0f0) :void)
           (call-gl "glUniform2f" :int (gl-uniform gl-gpu "origin")
                    :float (float (box-x area) 1.0f0)
                    :float (float (- (gl-gpu-height gl-gpu) (box-bottom area))
                                  1.0f0) :void)
           (let ((scale (/ (gl-gpu-width gl-gpu) (gl-gpu-logical-width gl-gpu))))
             (call-gl "glUniform1f" :int (gl-uniform gl-gpu "pixelScale")
                      :float (float scale 1.0f0) :void)
             (call-gl "glUniform1f" :int (gl-uniform gl-gpu "frost")
                      :float (float (* frost scale) 1.0f0) :void))
           (let ((box (gl-pixel-box gl-gpu box)))
             (call-gl "glUniform4f" :int (gl-uniform gl-gpu "bounds")
                      :float (float (box-x box) 1.0f0)
                      :float (float (- (gl-gpu-height gl-gpu) (box-y box)
                                       (box-height box)) 1.0f0)
                      :float (float (box-width box) 1.0f0)
                      :float (float (box-height box) 1.0f0) :void))
           (gl-polygons gl-gpu
                        (make-array 1 :element-type 'contour
                                      :initial-element
                                      (rounded-polygon box radius))
                        "#ffffff" 1))
      (call-gl "glUseProgram" :uint 0 :void)))
  (values))

(fn (gl-egl-check t) (result (operation string))
  "Return a successful EGL result or signal BACKEND-ERROR with the EGL status."
  (when (or (null result) (eql result 0)
            (and (cffi:pointerp result) (cffi:null-pointer-p result)))
    (error 'backend-error
           :backend :gl
           :operation :egl-check
           :format-control "~A failed (EGL ~X)."
           :format-arguments (list operation (gl-call-egl "eglGetError" :int))))
  result)

(defstruct (gl-renderer (:include renderer) (:constructor gl-make-gl-renderer) (:copier gl-copy-gl-renderer)) (gpu nil :type (or null gl-gpu)))
(defmethod renderer-surface ((renderer gl-renderer) box radius color alpha &optional thickness)
  (gl-surface (gl-renderer-gpu renderer) box radius color alpha thickness))
(defmethod renderer-stipple ((renderer gl-renderer) box border color)
  (gl-stipple (gl-renderer-gpu renderer) box border color) t)
(defmethod renderer-polygons ((renderer gl-renderer) paths color alpha)
  (gl-shape (gl-renderer-gpu renderer) paths color alpha))
(defmethod renderer-text ((renderer gl-renderer) font text x y color)
  (gl-text (gl-renderer-gpu renderer) font text x y color))
(defmethod renderer-clip ((renderer gl-renderer) box)
  (gl-clip (gl-renderer-gpu renderer) box))
(defmethod renderer-backdrop-effect ((renderer gl-renderer) box radius frost)
  (gl-backdrop-effect (gl-renderer-gpu renderer) box radius frost))

(fn (gl-initialize-gpu gl-gpu) ((gl-gpu gl-gpu) (font font))
  "Initialize GPU drawing state and its renderer."
  (setf (gl-gpu-program gl-gpu) (gl-make-program)
        (gl-gpu-renderer gl-gpu) (gl-make-gl-renderer :font font :gpu gl-gpu))
  gl-gpu)

(fn (gl-attach-gpu gl-gpu) ((font font) (width integer) (height integer))
  "Attach the shared renderer to a current OpenGL compatibility context."
  (let ((gl-gpu (gl-make-gpu :width width :height height
                       :logical-width width :logical-height height))
        (done nil))
    (unwind-protect
         (prog1 (gl-initialize-gpu gl-gpu font) (setf done t))
      (unless done (gl-close-gpu gl-gpu)))))

(fn (gl-choose-egl-config (values))
    (display native-window attributes config count)
  "Choose a multisampled EGL configuration, falling back when unavailable."
  (loop :for value :in
        (list #x3024 8 #x3023 8 #x3022 8 #x3021 8
              #x3033 (if native-window 4 1) #x3040 8
              #x3032 1 #x3031 4 #x3038)
        :for i :from 0
        :do (setf (cffi:mem-aref attributes :int i) value))
  (gl-egl-check
   (gl-call-egl "eglChooseConfig" :pointer display
             :pointer attributes :pointer config
             :int 1 :pointer count :uint)
   "eglChooseConfig")
  (when (zerop (cffi:mem-ref count :int))
    ;; Multisampling is optional; retain the same rendering API.
    (setf (cffi:mem-aref attributes :int 12) #x3038)
    (gl-egl-check
     (gl-call-egl "eglChooseConfig" :pointer display
               :pointer attributes :pointer config
               :int 1 :pointer count :uint)
     "eglChooseConfig without multisampling"))
  (assert (plusp (cffi:mem-ref count :int)))
  (values))

(fn (gl-create-egl-surface (values))
    ((gl-gpu gl-gpu) display native-window (width integer) (height integer))
  "Choose an EGL configuration and attach its context and surface to GPU."
  (cffi:with-foreign-objects ((attributes :int 17)
                              (config :pointer) (count :int))
    (gl-choose-egl-config display native-window attributes
                       config count)
    (setf (gl-gpu-context gl-gpu)
          (gl-egl-check
           (gl-call-egl "eglCreateContext" :pointer display
                     :pointer (cffi:mem-ref config :pointer)
                     :pointer (cffi:null-pointer)
                     :pointer (cffi:null-pointer) :pointer)
           "eglCreateContext"))
    (setf (cffi:mem-aref attributes :int 0) #x3057
          (cffi:mem-aref attributes :int 1) width
          (cffi:mem-aref attributes :int 2) #x3056
          (cffi:mem-aref attributes :int 3) height
          (cffi:mem-aref attributes :int 4) #x3038)
    (setf (gl-gpu-surface gl-gpu)
          (gl-egl-check
           (if native-window
               (gl-call-egl "eglCreateWindowSurface"
                         :pointer display
                         :pointer (cffi:mem-ref config :pointer)
                         :pointer native-window
                         :pointer (cffi:null-pointer) :pointer)

               ;; else
               (gl-call-egl "eglCreatePbufferSurface"
                         :pointer display
                         :pointer (cffi:mem-ref config :pointer)
                         :pointer attributes :pointer))
           "eglCreateSurface")))
  (values))

(fn (gl-open-gpu gl-gpu) (native-display native-window font
                    (width integer) (height integer))
  "Use a Wayland EGL window, or NIL/NIL for a surfaceless test buffer."
  (gl-with-driver-float-mode
    (cffi:use-foreign-library gl-egl)
    (let* ((display
            (if native-display
                (gl-call-egl "eglGetDisplay" :pointer native-display :pointer)
                ;; else
                (gl-call-egl "eglGetPlatformDisplay" :uint #x31dd
                          :pointer (cffi:null-pointer)
                          :pointer (cffi:null-pointer) :pointer)))
           (gl-gpu (gl-make-gpu :display display :width width :height height
                          :logical-width width :logical-height height))
           (complete nil))
      (unwind-protect
           (progn
             (gl-egl-check display "eglGetDisplay")
             (gl-egl-check
              (gl-call-egl "eglInitialize" :pointer display
                        :pointer (cffi:null-pointer)
                        :pointer (cffi:null-pointer) :uint)
              "eglInitialize")
             (gl-egl-check (gl-call-egl "eglBindAPI" :uint #x30a2 :uint)
                        "eglBindAPI")
             (gl-create-egl-surface gl-gpu display native-window width height)
             (gl-egl-check
              (gl-call-egl "eglMakeCurrent" :pointer display
                        :pointer (gl-gpu-surface gl-gpu) :pointer (gl-gpu-surface gl-gpu)
                        :pointer (gl-gpu-context gl-gpu) :uint)
              "eglMakeCurrent")
             (gl-initialize-gpu gl-gpu font)
             (setf complete t)
             gl-gpu)
        (unless complete (gl-close-gpu gl-gpu))))))

(fn (gl-begin-gpu-frame (values)) ((gl-gpu gl-gpu))
  "Clear the back buffer and set the viewport, projection, clipping, and blending."
  (let ((size (list (gl-gpu-width gl-gpu) (gl-gpu-height gl-gpu)
                    (gl-gpu-logical-width gl-gpu) (gl-gpu-logical-height gl-gpu))))
    (unless (equal size (gl-gpu-backdrop-size gl-gpu))
      (gl-clear-backdrops gl-gpu)
      (setf (gl-gpu-backdrop-size gl-gpu) size)))
  (setf (fill-pointer (gl-gpu-ink gl-gpu)) 0)
  (call-gl "glViewport" :int 0 :int 0 :int (gl-gpu-width gl-gpu)
           :int (gl-gpu-height gl-gpu) :void)
  (call-gl "glDisable" :uint #x0c11 :void)
  (call-gl "glClearColor" :float 0.12f0 :float 0.14f0
           :float 0.19f0 :float 1.0f0 :void)
  (call-gl "glClear" :uint #x4000 :void)
  ;; Glyphs and rounded borders are polygons; use available sample coverage.
  (call-gl "glEnable" :uint #x809d :void)
  (call-gl "glEnable" :uint #x0be2 :void)
  ;; Keep the opaque destination alpha while blending translucent RGB overlays.
  (call-gl "glBlendFuncSeparate" :uint #x0302 :uint #x0303
           :uint 1 :uint #x0303 :void)
  (call-gl "glEnable" :uint #x0c11 :void)
  (gl-clip gl-gpu (box-make :width (gl-gpu-logical-width gl-gpu)
                         :height (gl-gpu-logical-height gl-gpu)))
  (call-gl "glMatrixMode" :uint #x1701 :void)
  (call-gl "glLoadIdentity" :void)
  (call-gl "glOrtho" :double 0.0d0
           :double (float (gl-gpu-logical-width gl-gpu) 1.0d0)
           :double (float (gl-gpu-logical-height gl-gpu) 1.0d0)
           :double 0.0d0 :double -1.0d0 :double 1.0d0 :void)
  (call-gl "glMatrixMode" :uint #x1700 :void)
  (call-gl "glLoadIdentity" :void)
  (values))

(fn (gl-present-gpu integer) ((gl-gpu gl-gpu) &optional ((vsync-p boolean) t))
  "Swap an EGL surface, requesting swap pacing only when VSYNC-P is true."
  (let ((interval (if vsync-p 1 0)))
    (unless (= interval (gl-gpu-swap-interval gl-gpu))
      (gl-egl-check (gl-call-egl "eglSwapInterval" :pointer (gl-gpu-display gl-gpu)
                           :int interval :uint) "eglSwapInterval")
      (setf (gl-gpu-swap-interval gl-gpu) interval)))
  (gl-egl-check
   (gl-call-egl "eglSwapBuffers" :pointer (gl-gpu-display gl-gpu)
             :pointer (gl-gpu-surface gl-gpu) :uint)
   "eglSwapBuffers"))

(fn (gl-close-gpu (or null integer)) ((gl-gpu gl-gpu))
  "Release cached geometry, shader, and texture; also release an owned EGL context."
  (gl-clear-geometry gl-gpu)
  (gl-clear-geometry gl-gpu (gl-gpu-glyphs gl-gpu))
  (gl-clear-backdrops gl-gpu)
  (when (plusp (gl-gpu-program gl-gpu))
    (call-gl "glDeleteProgram" :uint (gl-gpu-program gl-gpu) :void))
  (when (gl-gpu-display gl-gpu)
    (gl-call-egl "eglMakeCurrent" :pointer (gl-gpu-display gl-gpu)
              :pointer (cffi:null-pointer) :pointer (cffi:null-pointer)
              :pointer (cffi:null-pointer) :uint)
    (when (gl-gpu-surface gl-gpu)
      (gl-call-egl "eglDestroySurface" :pointer (gl-gpu-display gl-gpu)
                :pointer (gl-gpu-surface gl-gpu) :uint))
    (when (gl-gpu-context gl-gpu)
      (gl-call-egl "eglDestroyContext" :pointer (gl-gpu-display gl-gpu)
                :pointer (gl-gpu-context gl-gpu) :uint))
    (gl-call-egl "eglTerminate" :pointer (gl-gpu-display gl-gpu) :uint)))
