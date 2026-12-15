(in-package #:lui.protocols)

(defmacro %typed-vector (type &rest elements)
  "Construct a typed vector without an intermediate list of its elements."
  (let ((result (gensym "VECTOR")))
    (if (null elements)
        `(make-array 0 :element-type ',type)
        ;; else
        `(let ((,result (make-array ,(length elements) :element-type ',type
                                    :initial-element ,(first elements))))
           ,@(loop :for element :in (rest elements) :for i :from 1
                   :collect `(setf (aref ,result ,i) ,element))
           ,result))))

(defstruct (renderer (:constructor renderer-make) (:copier renderer-copy))
  "Drawing target extended by engine and native renderer implementations."
  (font nil :type (or null font))
  (patterns (make-hash-table :test 'equal) :type hash-table))

(defgeneric renderer-call-with-cache (renderer key draw)
  (:documentation "Draw deterministic output for KEY, optionally reusing commands.
KEY is a zero-argument function returning a flat list of immutable values or
strings, compared with EQUAL. Uncached renderers never evaluate KEY.
Include every drawing input; DRAW may only issue operations on RENDERER.
Implementations may skip DRAW when its key and incoming clip match. No values
are returned; renderers without caching call DRAW every time."))
(defmethod renderer-call-with-cache ((renderer renderer) key draw)
  (declare (ignore key))
  (funcall draw)
  (values))

(defgeneric renderer-call-with-frame (renderer draw)
  (:documentation "Call DRAW once to replace the complete renderer surface.
DRAW must redraw the entire surface and may only draw through RENDERER.
Implementations may defer commands and reuse unchanged pixels. No values
are returned. On failure, the next complete frame must repaint everything."))
(defmethod renderer-call-with-frame ((renderer renderer) draw)
  (funcall draw)
  (values))

(defgeneric renderer-polygons (renderer paths color alpha)
  (:documentation "Fill polygon contours with COLOR and ALPHA."))
(defgeneric renderer-clip (renderer box)
  (:documentation "Replace the target's clipping rectangle."))
(defmethod renderer-clip ((renderer renderer) box)
  (declare (ignore box)) (values))
(defgeneric renderer-backdrop-effect (renderer box radius frost)
  (:documentation "Apply an optional backdrop effect to the existing surface."))
(defmethod renderer-backdrop-effect ((renderer renderer) box radius frost)
  (declare (ignore box radius frost)) (values))
(defgeneric renderer-stipple (renderer box border color)
  (:documentation "Draw a checkerboard and return true, or NIL for the shared fallback."))
(defmethod renderer-stipple ((renderer renderer) box border color)
  (declare (ignore box border color)) nil)
(defgeneric renderer-surface (renderer box radius color alpha &optional thickness)
  (:documentation "Fill or stroke a rounded rectangle, falling back to polygons."))
(defmethod renderer-surface ((renderer renderer) box radius color alpha &optional thickness)
  (renderer-polygons renderer
                     (if thickness
                         (%typed-vector contour (rounded-polygon box radius)
                                        (reverse (rounded-polygon (inset-box box thickness)
                                                                  (max 0 (- radius thickness)))))
                         ;; else
                         (%typed-vector contour (rounded-polygon box radius))) color alpha))
(defgeneric renderer-text (renderer font text x y color)
  (:documentation "Draw TEXT at baseline X/Y using FONT; default uses glyph outlines."))
(defmethod renderer-text ((renderer renderer) (font font) text x y color)
  #+lui-debug (assert (plusp (font-units-per-em font)) ()
          'configuration-error :operation :renderer-text :setting :units-per-em :value (font-units-per-em font)
          :format-control "Glyph outline units per em must be positive.")
  #+lui-debug (assert (>= (font-size font) 0) ()
          'configuration-error :operation :renderer-text :setting :font-size :value (font-size font)
          :format-control "Font size must be nonnegative.")
  (let ((scale (/ (font-size font) (font-units-per-em font)))
        (cursor x)
        (previous nil))
    (loop :for char :across text :do
          (multiple-value-bind (advance kerning) (font-glyph-metrics font char previous)
            (incf cursor (* scale kerning))
            (renderer-polygons renderer
                               (map 'contours
                                    (lambda (points)
                                      (map 'contour
                                           (lambda (point) (cons (+ cursor (* scale (car point)))
                                                                 (- y (* scale (cdr point))))) points))
                                    (font-glyph-polygons font char)) color 1)
            (incf cursor (* scale advance)))
          (setf previous char))))

(fn (color-components (vector single-float 4)) ((color string) &optional ((alpha real) 1))
  "Return normalized red, green, blue, and clamped alpha in a four-float vector.
COLOR must be exactly #RRGGBB; malformed channels signal CONFIGURATION-ERROR."
  #+lui-debug (assert (and (= (length color) 7) (char= (char color 0) #\#)) ()
          'configuration-error :operation :color-components :setting :color :value color
          :format-control "Color must have the form #RRGGBB.")
  #+lui-debug (assert (loop :for index :from 1 :below 7 :always (digit-char-p (char color index) 16)) ()
          'configuration-error :operation :color-components :setting :color :value color
          :format-control "Color channels must contain hexadecimal digits only.")
  (let ((rgba (make-array 4 :element-type 'single-float)))
    (dotimes (i 3)
      (setf (aref rgba i) (/ (parse-integer color :start (1+ (* i 2))
                                            :end (+ 3 (* i 2)) :radix 16)
                             255.0f0)))
    (setf (aref rgba 3) (coerce (max 0 (min 1 alpha)) 'single-float))
    rgba))

(fn (rounded-polygon contour) ((box box) (radius real))
  "Return contour points for BOX with corners rounded by RADIUS."
  (let* ((x (box-x box))
         (y (box-y box))
         (w (box-width box))
         (h (box-height box))
         (r (max 0 (min radius (/ w 2) (/ h 2)))))
    (when (zerop r)
      (return-from rounded-polygon
        (%typed-vector point (cons (+ x w) y) (cons (+ x w) (+ y h)) (cons x (+ y h)) (cons x y))))
    (make-array 36 :element-type 'point :initial-contents
                (loop :for (cx cy base)
                      :in (list (list (+ x w (- r)) (+ y r) -90)
                                (list (+ x w (- r)) (+ y h (- r)) 0)
                                (list (+ x r) (+ y h (- r)) 90)
                                (list (+ x r) (+ y r) 180))
                      :append (loop :for i :from 0 :to 8
                                    :for angle := (* (+ base (* i 11.25f0)) (/ pi 180))
                                    :collect
                                    (cons (+ cx (* r (cos angle)))
                                          (+ cy (* r (sin angle)))))))))

(fn (%edge-x real) ((edge cons) (y real))
  "Interpolate the X coordinate of a nonhorizontal EDGE at Y."
  (+ (caar edge)
     (* (- y (cdar edge))
        (/ (- (cadr edge) (caar edge)) (- (cddr edge) (cdar edge))))))

(fn (%edge-crossing-y (or null real)) ((a cons) (b cons))
  "Return an interior crossing height, excluding parallel and touching edges."
  (let ((top (max (min (cdar a) (cddr a)) (min (cdar b) (cddr b))))
        (bottom (min (max (cdar a) (cddr a)) (max (cdar b) (cddr b)))))
    (when (< top bottom)
      (let ((above (- (%edge-x a top) (%edge-x b top)))
            (below (- (%edge-x a bottom) (%edge-x b bottom))))
        (when (minusp (* above below))
          (+ top (* (- bottom top) (/ above (- above below)))))))))

(fn (%trapezoids (values)) ((contours contours) (emit function))
  "Convert contours into nonzero-winding trapezoids for native triangle APIs."
  (let ((edges nil)
        (ys nil))

    ;; Collect nonhorizontal edges and the horizontal boundaries between slabs.
    (loop :for points :across contours :do
          (loop :for i :below (length points)
                :for a := (aref points i)
                :for b := (aref points (mod (1+ i) (length points)))
                :unless (= (cdr a) (cdr b))
                :do (push (cons a b) edges)
                (push (cdr a) ys)))
    ;; Edge order can change inside a vertex slab. Split at every crossing.
    (loop :for tail :on edges
          :do (dolist (edge (cdr tail))
                (let ((crossing (%edge-crossing-y (car tail) edge)))
                  (when crossing (push crossing ys)))))
    (setf ys (sort (remove-duplicates ys :test #'=) #'<))

    ;; Sort active crossings within each slab before applying the winding rule.
    (loop :for (top bottom) :on ys
          :for middle := (when bottom (/ (+ top bottom) 2))
          :while bottom
          :do (let ((active
                     (sort
                      ;; Each slab must retain the full original EDGES list.
                      (loop :for edge :in edges
                            :when (< (min (cdar edge) (cddr edge))
                                     middle
                                     (max (cdar edge) (cddr edge)))
                            :collect edge)
                      #'< :key (lambda (edge) (%edge-x edge middle))))
                    (winding 0)
                    (left nil))

                ;; A return to zero winding closes one filled trapezoid.
                (dolist (edge active)
                  (when (zerop winding) (setf left edge))
                  (incf winding (if (< (cdar edge) (cddr edge)) 1 -1))
                  (when (and left (zerop winding))
                    (funcall emit
                             (%typed-vector point (cons (%edge-x left top) top)
                                            (cons (%edge-x edge top) top)
                                            (cons (%edge-x edge bottom) bottom)
                                            (cons (%edge-x left bottom) bottom))))))))
  (values))

(fn (inset-box box) ((box box) (inset real))
  "Return a new box inset on every edge, clamping dimensions to zero."
  (box-make :x (+ (box-x box) inset) :y (+ (box-y box) inset)
            :width (max 0 (- (box-width box) (* 2 inset)))
            :height (max 0 (- (box-height box) (* 2 inset)))))

(fn (renderer-shape t) ((renderer renderer) (box box) (radius real) (color string) (alpha real))
  "Fill a rounded rectangle on RENDERER."
  (renderer-surface renderer box radius color alpha))

(fn (renderer-outline t) ((renderer renderer) (box box) (radius real) (color string) (alpha real) (thickness real))
  "Stroke a rounded rectangle inside its bounds."
  (renderer-surface renderer box radius color alpha thickness))

(fn (%rectangle-path contour) ((box box))
  "Return a polygon contour tracing a rectangular box."
  (let ((x (box-x box))
        (y (box-y box))
        (right (box-right box))
        (bottom (box-bottom box)))
    (%typed-vector point (cons x y) (cons right y) (cons right bottom) (cons x bottom))))

(fn (renderer-paint-text t) ((renderer renderer) (text string) (x real) (y real) (color string))
  "Draw text using the renderer's current font."
  (unless (zerop (length text))
    (renderer-text renderer (renderer-font renderer) text x y color)))
