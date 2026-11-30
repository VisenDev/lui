(in-package #:lui.backend)

(defvar *pdf-output* #p"lui.pdf" "Destination used by the :PDF backend of lui:RUN.")

(defstruct (pdf-renderer (:include renderer) (:constructor pdf-make-pdf-renderer) (:copier pdf-copy-pdf-renderer)) (clip nil :type (or null box)))

(fn (pdf-character-hex string) ((char character))
  "Encode one Unicode scalar as a BOM-prefixed UTF-16BE PDF hex string."
  (let ((code (char-code char)))
    (if (< code #x10000)
        (format nil "FEFF~4,'0X" code)
        ;; else
        (let ((offset (- code #x10000)))
          (format nil "FEFF~4,'0X~4,'0X"
                  (+ #xd800 (ash offset -10))
                  (+ #xdc00 (logand offset #x3ff)))))))

(fn (pdf-search-character (values))
    ((char character) (x real) (y real) (width real) (size real))
  "Attach Unicode replacement text to an invisible, positioned text glyph.
cl-pdf has no public marked-content API; keep its stream access here only."
  ;; ActualText preserves supplementary characters which cl-pdf's native
  ;; Unicode font encoder cannot represent. Outlines remain the visible ink.
  (format pdf::*page-stream* "/Span << /ActualText <~A> >> BDC~%"
          (pdf-character-hex char))
  (unwind-protect
       (pdf:in-text-mode
         (pdf:set-font (pdf:get-font "Helvetica") size)
         (pdf:set-text-rendering-mode 3)
         (pdf:set-text-matrix 1 0 0 -1 x y)
         (pdf:set-text-x-scale (* 100 (/ (max width 0.01f0)
                                        (* size 0.5f0))))
         (pdf:draw-text "x"))
    (write-line "EMC" pdf::*page-stream*))
  (values))

(defmethod renderer-text ((renderer pdf-renderer) font text x y color)
  "Paint outlines and add a searchable Unicode text layer at matching positions."
  (call-next-method)
  (let ((scale (/ (font-size font) (font-units-per-em font)))
        (cursor x)
        (previous nil)
        (clip (pdf-renderer-clip renderer)))
    (when (plusp (font-size font))
      (pdf:with-saved-state
        (loop :for char :across text :do
          (multiple-value-bind (advance kerning)
              (font-glyph-metrics font char previous)
            (incf cursor (* scale kerning))
            (let ((width (* scale advance)))
              ;; Do not expose completely clipped text to search/extraction.
              (when (or (null clip)
                        (and (< cursor (box-right clip))
                             (> (+ cursor (max width 0.01f0)) (box-x clip))
                             (< (- y (font-baseline font)) (box-bottom clip))
                             (> (+ y (- (font-line-height font)
                                        (font-baseline font))) (box-y clip))))
                (pdf-search-character char cursor y width (font-size font)))
              (incf cursor width)))
          (setf previous char))))))
(defmethod renderer-clip ((renderer pdf-renderer) box)
  (setf (pdf-renderer-clip renderer) box))
(defmethod renderer-polygons ((renderer pdf-renderer) contours color alpha)

       (when (plusp (length contours))
         (pdf:with-saved-state
             (when (pdf-renderer-clip renderer)
               (pdf:basic-rect (box-x (pdf-renderer-clip renderer)) (box-y (pdf-renderer-clip renderer))
                               (box-width (pdf-renderer-clip renderer)) (box-height (pdf-renderer-clip renderer)))
               (pdf:clip-path)
               (pdf:end-path-no-op))
           (let ((rgba (color-components color alpha)))
             (pdf:set-rgb-fill (aref rgba 0) (aref rgba 1) (aref rgba 2))
             (unless (= (aref rgba 3) 1)
               (pdf:set-fill-transparency (aref rgba 3))))
           (loop :for points :across contours :do
                 (when (plusp (length points))
                   (pdf:move-to (car (aref points 0)) (cdr (aref points 0)))
                   (loop :for i :from 1 :below (length points) :for point :=
                         (aref points i) :do
                         (pdf:line-to (car point) (cdr point)))
                   (pdf:close-path)))
           (pdf:fill-path))))

(fn (render-pdf pathname) ((draw function) pathname &key ((kind symbol) *backend-kind*)
                                                      ((width real) 612)
                                                      ((height real) 792)
                                                      ((title string) "LUI")
                                                      (background "#1f2430"))
  "Render DRAW once to PATHNAME and return the pathname. Sizes are PDF points.
Text keeps its visible outlines and a searchable Unicode replacement layer."
  (assert (and (plusp width) (plusp height)))
  ;; Span marked-content ActualText requires PDF 1.5. cl-pdf exposes no
  ;; document-version option; bind its header without changing global state.
  (let ((*unit* 8)
        (pdf::+pdf-header+ "%PDF-1.5"))
    (declare (special pdf::+pdf-header+))
    (let ((font (font-open)))
      (unwind-protect
           (let* ((renderer (pdf-make-pdf-renderer :font font))
                  (context (backend-create kind renderer)))
             (backend-update context width height draw)
             (pdf:with-document (:title title)
               (pdf:with-page
                   (:bounds (make-array 4 :element-type 'real
                                         :initial-contents
                                         (list 0 0 width height)))
                 (pdf:translate 0 height)
                 (pdf:scale 1 -1)
                 (let ((rgba (color-components background)))
                   (pdf:set-rgb-fill
                    (aref rgba 0) (aref rgba 1) (aref rgba 2)))
                 (pdf:basic-rect 0 0 width height)
                 (pdf:fill-path)
                 (backend-draw context renderer))
               (pdf:write-document (pathname pathname)))
             (pathname pathname))
        (font-close font)))))

(defmethod backend-run ((name (eql :pdf)) draw
                        &key title width height (interactive t))
  "Run the application once through the PDF backend using its configured output path."
  (declare (ignore interactive))
  (render-pdf draw *pdf-output* :title title :width (or width 612)
              :height (or height 792)))

(pushnew :pdf *backend-names*)
