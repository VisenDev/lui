(in-package #:lui.backend)

(defvar *pdf-output* #p"lui.pdf" "Destination used by the :PDF backend of lui:RUN.")

(defstruct (pdf-renderer (:include renderer) (:constructor pdf-make-pdf-renderer) (:copier pdf-copy-pdf-renderer)) (clip nil :type (or null box)))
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
  "Render DRAW once to PATHNAME and return the pathname. Sizes are PDF points."
  (assert (and (plusp width) (plusp height)))
  (let ((*unit* 8))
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

(fn (run-pdf pathname) ((draw function) &key title width height interactive)
  "Run the application once through the PDF backend using its configured output path."
  (declare (ignore interactive))
  (render-pdf draw *pdf-output* :title title :width (or width 612)
              :height (or height 792)))

(defmethod backend-run ((name (eql :pdf)) draw &key title width height (interactive t))
  (run-pdf draw :title title :width width :height height :interactive interactive))
(pushnew :pdf *backend-names*)
