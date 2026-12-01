(in-package #:lui.backend)

(defstruct web-text-metrics
  "Lisp-owned Canvas metrics; cache numeric values instead of browser handles."
  (width 0 :type real)
  (ascent nil :type (or null real))
  (descent nil :type (or null real)))

(defstruct (web-font (:include font)
                         (:constructor web-make-web-font)
                         (:copier web-copy-web-font))
  "Canvas font measurement and face caches."
  (loader nil :type t)
  (owner nil :type (or null web-font))
  (faces (make-array 4 :element-type '(or null web-font) :initial-element nil)
         :type (vector (or null web-font) 4))
  (css-value nil :type (or null string))
  (css-size nil :type (or null real))
  (metrics (make-hash-table :test 'equal) :type hash-table)
  (wrapped (make-hash-table :test 'equal) :type hash-table))

(defmethod font-open (&optional path (size 16))
  "Create a browser font at SIZE; PATH is accepted for API compatibility."
  (declare (ignore path))
  (let ((canvas (#j:document:createElement #j"canvas")))
    (web-make-web-font :loader ((ecl-oget canvas "getContext") #j"2d")
               :size size)))

(defmethod font-close ((font web-font))
  (dotimes (index (length (web-font-faces font)))
    (setf (aref (web-font-faces font) index) nil))
  (clrhash (web-font-metrics font))
  (clrhash (web-font-wrapped font))
  (setf (web-font-loader font) nil)
  (values))

(defmethod font-css ((font web-font))
  "Return the CSS font shorthand used by measurement and drawing."
  (unless (eql (web-font-css-size font) (font-size font))
    (setf (web-font-css-size font) (font-size font)
          (web-font-css-value font)
          (format nil "~A ~Apx ~A"
                  (if (eq (font-weight font) :bold) "bold" "normal")
                  (ecl-clstring (#j:String (font-size font)))
                  (if (eq (font-family font) :monospace)
                      "monospace"
                      ;; else
                      "sans-serif"))))
  (web-font-css-value font))

(fn (web-measure-text web-text-metrics) ((font web-font) (text string))
  "Measure TEXT on Canvas, caching metrics by size and content."
  (let ((cache (web-font-metrics font))
        (key (list (font-size font) text)))
    (or (gethash key cache)
        (let ((context (web-font-loader font)))
          (when (>= (hash-table-count cache) 2048) (clrhash cache))
          (setf (ecl-oget context "font") (ecl-jsstring (font-css font)))
          (let* ((metrics ((ecl-oget context "measureText") (ecl-jsstring text)))
                 (ascent (ecl-oget metrics "fontBoundingBoxAscent"))
                 (descent (ecl-oget metrics "fontBoundingBoxDescent")))
            (setf (gethash (list (font-size font) (copy-seq text)) cache)
                  (make-web-text-metrics
                   :width (ecl-oget metrics "width")
                   :ascent (when (numberp ascent) ascent)
                   :descent (when (numberp descent) descent))))))))

(defmethod font-text-width ((font web-font) text)
  (web-text-metrics-width (web-measure-text font text)))

(defmethod font-line-height ((font web-font))
  (let* ((metrics (web-measure-text font "Mg"))
         (ascent (web-text-metrics-ascent metrics))
         (descent (web-text-metrics-descent metrics)))
    (if (and (numberp ascent) (numberp descent)
             (plusp (+ ascent descent)))
        (max (* (font-size font) 1.2f0) (+ ascent descent))
        ;; else
        (* (font-size font) 1.2f0))))

(defmethod font-baseline ((font web-font))
  "Match the font-baseline of a native label with the same CSS line height."
  (let* ((metrics (web-measure-text font "Mg"))
         (ascent (web-text-metrics-ascent metrics))
         (descent (web-text-metrics-descent metrics)))
    (if (and (numberp ascent) (plusp ascent) (numberp descent))
        (+ ascent (/ (- (font-line-height font) ascent descent) 2))
        ;; else
        (* (font-size font) 0.8f0))))

(defmethod font-glyph-polygons ((font web-font) char)
  (declare (ignore font char))
  (error 'backend-error
         :backend :web
         :operation :font-glyph-polygons
         :format-control "Browser text is drawn by the renderer text callback."))

(fn (web-uncached-wrap-text (vector string))
  ((font web-font) (text string) (width (or null real)))
  "Split TEXT at newlines and spaces; NIL width preserves explicit breaks."
  (wrap-lines text width
                       (lambda (text start end)
                         (font-text-width font (subseq text start end)))))

(defmethod font-wrap-text ((font web-font) text width)
  (let ((cache (web-font-wrapped font))
        (key (list (font-size font) text width)))
    (cond ((gethash key cache))
          (t
           (when (>= (hash-table-count cache) 512) (clrhash cache))
           (setf (gethash (list (font-size font) (copy-seq text) width) cache)
                 (web-uncached-wrap-text font text width))))))

(defmethod font-face ((font web-font) family weight)
  "Resolve a sans-serif or monospace face at normal or bold weight.
Reuse the cached face until its owner is closed."
  (let ((owner (or (web-font-owner font) font))
        (index (+ (ecase family (:sans-serif 0) (:monospace 2))
                  (ecase weight (:normal 0) (:bold 1)))))
    (if (zerop index) owner
        ;; else
        (or (aref (web-font-faces owner) index)
            (let ((face
                   (web-make-web-font :loader (web-font-loader owner)
                              :size (font-size owner)
                              :family family :weight weight)))
              (setf (web-font-owner face) owner
                    (aref (web-font-faces owner) index) face))))))
