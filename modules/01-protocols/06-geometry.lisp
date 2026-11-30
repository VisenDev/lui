(in-package #:lui.protocols)

(deftype point () "An X/Y coordinate pair." '(cons real real))

(deftype contour () "A vector of ordered polygon points." '(vector point))

(deftype contours () "A vector of polygon contours." '(vector contour))

(defstruct (box (:constructor box-make) (:copier box-copy))
  "Axis-aligned bounds in backend coordinates: X, Y, WIDTH, and HEIGHT."
  (x 0 :type real)
  (y 0 :type real)
  (width 0 :type real)
  (height 0 :type real))

(declaim (inline box-right box-bottom))

(fn (box-right real) ((box box))
  "Return the exclusive right edge of BOX."
  (+ (box-x box) (box-width box)))

(fn (box-bottom real) ((box box))
  "Return the exclusive bottom edge of BOX."
  (+ (box-y box) (box-height box)))

(fn (intersect-boxes box) ((a box) (b box))
  "Return the axis-aligned intersection of A and B; disjoint boxes have zero size."
  (let ((x (max (box-x a) (box-x b)))
        (y (max (box-y a) (box-y b))))
    (box-make :x x :y y
              :width (max 0 (- (min (box-right a)
                                    (box-right b))
                               x))
              :height (max 0 (- (min (box-bottom a)
                                     (box-bottom b))
                                y)))))

(defvar *unit* 1
  "Backend coordinates per spacing unit, bound while declaring a frame.")
