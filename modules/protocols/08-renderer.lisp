(defpackage #:lui.renderer
  (:use #:cl #:%lui.fn #:lui.geometry #:lui.font)
  (:export #:paint-text #:%*paint-font-text* #:renderer #:make-renderer
           #:renderer-font #:renderer-polygons
           #:renderer-clip #:renderer-backdrop-effect #:renderer-text
           #:%typed-vector #:%renderer-patterns #:%renderer-surface
           #:%renderer-stipple #:color-components #:rounded-polygon
           #:%trapezoids #:inset-box #:shape #:outline #:%rectangle-path))
(in-package #:lui.renderer)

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

(defstruct (renderer (:constructor make-renderer))
  "Native drawing callbacks and font shared by the graphical backends."
  (font nil :type (or null font))
  ;; POLYGONS takes contours, #rrggbb color, and opacity. Native API does rasterization.
  (polygons nil :type (or null function))
  (clip nil :type (or null function))
  ;; Optional toolkit-independent backdrop effect: bounds, corner radius,
  ;; blur radius. Sample the existing surface before painting its tint.
  (backdrop-effect nil :type (or null function))
  ;; Optional native glyph cache: font, text, baseline x/y, and color.
  (text nil :type (or null function))
  ;; Optional rectangle primitives avoid contour allocation in browser APIs.
  (surface nil :type (or null function))
  (stipple nil :type (or null function))
  (patterns (make-hash-table :test 'equal) :type hash-table))

(fn (%renderer-patterns hash-table) ((renderer renderer))
  "Return the renderer's internal paint-pattern cache."
  (renderer-patterns renderer))

(fn (%renderer-surface (or null function)) ((renderer renderer))
  "Return the backend's optional rectangle primitive."
  (renderer-surface renderer))

(fn (%renderer-stipple (or null function)) ((renderer renderer))
  "Return the backend's optional stippled-rectangle primitive."
  (renderer-stipple renderer))

(fn (color-components (vector single-float 4))
    ((color string) &optional
                      ((alpha real) 1))
  "Return normalized red, green, blue, and alpha in a four-float vector."
  (assert (and (= (length color) 7) (char= (char color 0) #\#)))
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
        (%typed-vector point (cons (+ x w) y) (cons (+ x w) (+ y h))
                      (cons x (+ y h)) (cons x y))))
    (make-array 36 :element-type 'point :initial-contents
                (loop :for (cx cy base)
                      :in (list (list (+ x w (- r)) (+ y r) -90)
                                (list (+ x w (- r)) (+ y h (- r)) 0)
                                (list (+ x r) (+ y h (- r)) 90)
                                (list (+ x r) (+ y r) 180))
                      :append (loop :for i :from 0 :to 8
                                    :for angle := (* (+ base (* i 11.25f0))
                                                     (/ pi 180))
                                    :collect
                                    (cons (+ cx (* r #-jscl (cos angle)
                                                   #+jscl (#j:Math:cos
                                                           angle)))
                                          (+ cy (* r #-jscl (sin angle)
                                                   #+jscl (#j:Math:sin
                                                           angle)))))))))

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
    (setf ys (sort (remove-duplicates ys :test #'=) #'<))
    (labels ((at-y (edge y)
               (+ (caar edge)
                  (* (- y (cdar edge))
                     (/ (- (cadr edge) (caar edge))
                        (- (cddr edge) (cdar edge)))))))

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
                        #'< :key (lambda (edge) (at-y edge middle))))
                      (winding 0)
                      (left nil))

                  ;; A return to zero winding closes one filled trapezoid.
                  (dolist (edge active)
                    (when (zerop winding) (setf left edge))
                    (incf winding (if (< (cdar edge) (cddr edge)) 1 -1))
                    (when (and left (zerop winding))
                      (funcall emit
                               (%typed-vector point (cons (at-y left top) top)
                                             (cons (at-y edge top) top)
                                             (cons (at-y edge bottom) bottom)
                                             (cons (at-y left bottom)
                                                   bottom)))))))))
  (values))

(fn (inset-box box) ((box box) (inset real))
  "Return a new box inset on every edge, clamping dimensions to zero."
  (make-box :x (+ (box-x box) inset) :y (+ (box-y box) inset)
            :width (max 0 (- (box-width box) (* 2 inset)))
            :height (max 0 (- (box-height box) (* 2 inset)))))

(fn (shape t) ((renderer renderer) (box box) (radius real) (color string)
               (alpha real))
  "Fill BOX with COLOR at ALPHA opacity using rounded corners of RADIUS."
  (if (renderer-surface renderer)
      (funcall (renderer-surface renderer) box radius color alpha)
      ;; else
      (funcall (renderer-polygons renderer)
               (make-array 1 :element-type 'contour :initial-element
                           (rounded-polygon box radius)) color alpha)))

(fn (outline t) ((renderer renderer) (box box) (radius real) (color string)
                 (alpha real) (thickness real))
  "Stroke the inside edge of BOX with the given THICKNESS and corner RADIUS."
  (if (renderer-surface renderer)
      (funcall (renderer-surface renderer)
               box radius color alpha thickness)

      ;; else
      (funcall (renderer-polygons renderer)
               (%typed-vector contour (rounded-polygon box radius)
                             (reverse
                               (rounded-polygon (inset-box box
                                                                  thickness)
                                                       (max 0
                                                         (- radius
                                                           thickness)))))
               color alpha)))

(fn (%rectangle-path contour) ((box box))
  "Return a polygon contour tracing a rectangular box."
  (let ((x (box-x box))
        (y (box-y box))
        (right (box-right box))
        (bottom (box-bottom box)))
    (%typed-vector point (cons x y) (cons right y) (cons right bottom)
                  (cons x
                        bottom))))

(defvar %*paint-font-text* nil "Optional host outline painter.")

(fn (paint-text t) ((renderer renderer) (text string) (x real) (y real)
                    (color string))
  "Draw text with the renderer callback, falling back to a loaded host painter."
  (cond ((zerop (length text)) nil)
        ((renderer-text renderer)
         (funcall (renderer-text renderer) (renderer-font renderer)
                  text x y color))
        (%*paint-font-text* (funcall %*paint-font-text* renderer text x y color))
        (t (error '%lui.conditions:configuration-error
                  :operation :paint-text :setting :text-renderer :value nil
                  :format-control "No text renderer is installed."))))
