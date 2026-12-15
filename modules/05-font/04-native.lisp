(in-package #:lui.font)

(defstruct (native-font (:include font)
                        (:constructor native-make-native-font)
                        (:copier native-copy-native-font))
  "Built-in font data and caches; engine fonts need none of these slots."
  (loader nil :type t)
  (owner nil :type (or null native-font))
  (faces (make-array 4 :element-type '(or null native-font) :initial-element nil)
         :type (vector (or null native-font) 4))
  (metrics (make-hash-table :test 'equal) :type hash-table)
  (cache (make-hash-table) :type hash-table))

(defmethod font-open (&optional path (size 16))
  "Open a TrueType file at SIZE; a missing PATH uses the configured base face."
  #+lui-debug (assert (and (realp size) (>= size 0)) ()
          'configuration-error :operation :font-open :setting :font-size :value size
          :format-control "Font size must be a nonnegative real.")
  (let ((loader (zpb-ttf:open-font-loader (or path (native-default-font)))))
    (native-make-native-font :loader loader :units-per-em (zpb-ttf:units/em loader)
                             :size size)))

(defmethod font-close ((font native-font))
  "Release FONT and its cached faces; unlink a directly closed face from its owner."
  (when (native-font-owner font)
    (let ((faces (native-font-faces (native-font-owner font))))
      (dotimes (index (length faces))
        (when (eq font (aref faces index)) (setf (aref faces index) nil)))))
  (dotimes (index 4)
    (let ((face (aref (native-font-faces font) index)))
      (when face (font-close face))))
  (fill (native-font-faces font) nil)
  (when (native-font-loader font)
    (zpb-ttf:close-font-loader (native-font-loader font))
    (setf (native-font-loader font) nil))
  (clrhash (native-font-cache font))
  (clrhash (native-font-metrics font))
  (values))

(fn (native-check-font (values)) ((font native-font))
  "Reject closed loaders and invalid mutable metrics before native font access."
  #+lui-debug (assert (native-font-loader font) ()
          'font-error :backend :native :operation :font-access
          :request (list (font-family font) (font-weight font))
          :format-control "The native font has already been closed.")
  #+lui-debug (assert (plusp (zpb-ttf:units/em (native-font-loader font))) ()
          'font-error :backend :native :operation :font-access
          :request (list (font-family font) (font-weight font))
          :format-control "Native font units per em must be positive.")
  #+lui-debug (assert (>= (font-size font) 0) ()
          'configuration-error :operation :font-access :setting :font-size :value (font-size font)
          :format-control "Font size must be nonnegative.")
  (values))

(fn (native-scale-font real) ((font native-font))
  "Return the scale from font units to the current coordinate size."
  #+lui-debug (native-check-font font)
  (/ (font-size font) (zpb-ttf:units/em (native-font-loader font))))

(defmethod font-baseline ((font native-font))
  "Return the ascent from the top of a line to its font-baseline."
  (* (native-scale-font font) (zpb-ttf:ascender (native-font-loader font))))

(defmethod font-line-height ((font native-font))
  "Return baseline-to-baseline spacing including the font’s line gap."
  (* (native-scale-font font)
     (+ (zpb-ttf:ascender (native-font-loader font))
        (- (zpb-ttf:descender (native-font-loader font)))
        (zpb-ttf:line-gap (native-font-loader font)))))

(defstruct (native-glyph-metrics
             (:constructor native-make-glyph-metrics)
             (:copier native-copy-glyph-metrics))
  "Font-unit advance and kerning for a character and its predecessor."
  (advance 0 :type real)
  (kerning 0 :type real))

(defmethod font-glyph-metrics ((font native-font) char previous)
  "Return cached font-unit advance and predecessor kerning."
  #+lui-debug (native-check-font font)
  (let* ((key (+ (char-code char)
                 (* char-code-limit (if previous
                                        (1+ (char-code previous)) 0))))
         (cache (native-font-metrics font))
         (metrics (gethash key cache)))
    (unless metrics
      (when (>= (hash-table-count cache) 4096) (clrhash cache))
      (setf metrics
            (native-make-glyph-metrics
             :advance (zpb-ttf:advance-width (zpb-ttf:find-glyph char (native-font-loader font)))
             :kerning (if previous
                          (zpb-ttf:kerning-offset previous char (native-font-loader font)) 0))
            (gethash key cache) metrics))
    (values (native-glyph-metrics-advance metrics) (native-glyph-metrics-kerning metrics))))

(defmethod font-text-width ((font native-font) text)
  "Measure a string using glyph advances and pair kerning at the current size."
  (let ((previous nil)
        (width 0))
    (loop :for char :across text
          :do (multiple-value-bind (advance kerning)
                  (font-glyph-metrics font char previous)
                (incf width (+ advance kerning)))
          (setf previous char))
    (* (native-scale-font font) width)))

(defmethod font-wrap-text ((font native-font) text width)
  "Split TEXT at newlines and spaces; NIL width preserves explicit breaks."
  (wrap-lines text width
              (lambda (text start end)
                (font-text-width font (subseq text start end)))))

(defmethod font-glyph-polygons ((font native-font) char)
  "Flatten TrueType curves into shared, cached font-unit contours.
Copy the returned contours before modifying them."
  #+lui-debug (native-check-font font)
  (let ((cached (gethash char (native-font-cache font)))
        (polygons nil))
    (when cached (return-from font-glyph-polygons cached))

    (zpb-ttf:do-contours
        (contour (zpb-ttf:find-glyph char (native-font-loader font)))
      (let ((points nil))
        (zpb-ttf:do-contour-segments (p0 p1 p2) contour
                                     (if p1
                                         ;; Sample quadratic curves at the same twelve subdivisions.
                                         (loop :for i :from 1 :to 12
                                               :for u = (/ i 12.0f0)
                                               :for v = (- 1 u)
                                               :for x = (+ (* v v (zpb-ttf:x p0))
                                                           (* 2 u v (zpb-ttf:x p1))
                                                           (* u u (zpb-ttf:x p2)))
                                               :for y = (+ (* v v (zpb-ttf:y p0))
                                                           (* 2 u v (zpb-ttf:y p1))
                                                           (* u u (zpb-ttf:y p2)))
                                               :do (push (cons x y) points))

                                         ;; Straight segments contribute only their endpoint.
                                         (push (cons (zpb-ttf:x p2) (zpb-ttf:y p2)) points)))
        (when points
          (push (coerce (nreverse points) 'contour) polygons))))

    ;; Contour and point order must match the original font outline.
    (setf (gethash char (native-font-cache font))
          (coerce (nreverse polygons) 'contours))))

(defmethod font-face ((font native-font) family weight)
  "Resolve a sans-serif or monospace face at normal or bold weight.
Reuse the cached face until its owner is closed."
  #+lui-debug (native-check-font font)
  (let ((owner (or (native-font-owner font) font))
        (index (+ (ecase family (:sans-serif 0) (:monospace 2))
                  (ecase weight (:normal 0) (:bold 1)))))
    (if (zerop index) owner
        ;; else
        (or (aref (native-font-faces owner) index)
            (let ((face (font-open (native-resolve-face family weight) (font-size owner))))
              (setf (native-font-owner face) owner
                    (font-family face) family
                    (font-weight face) weight
                    (aref (native-font-faces owner) index) face))))))
