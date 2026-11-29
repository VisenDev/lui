(defpackage #:%lui.example.engine
  (:use #:cl)
  (:export #:run-example))
(in-package #:%lui.example.engine)

(defstruct (engine-font (:include lui.protocols:font)))
(defmethod lui.protocols:font-text-width ((font engine-font) text)
  (* 8 (length text)))
(defmethod lui.protocols:font-line-height ((font engine-font)) 16)
(defmethod lui.protocols:font-baseline ((font engine-font)) 12)
(defmethod lui.protocols:font-face ((font engine-font) family weight)
  (declare (ignore family weight)) font)

(defstruct (engine-renderer (:include lui.protocols:renderer))
  (commands (make-array 0 :element-type 'list :adjustable t :fill-pointer 0)
            :type (vector list)))
(defmethod lui.protocols:renderer-clip ((renderer engine-renderer) box)
  (vector-push-extend (list :clip box) (engine-renderer-commands renderer)))
(defmethod lui.protocols:renderer-polygons
    ((renderer engine-renderer) paths color alpha)
  (vector-push-extend (list :fill paths color alpha)
                      (engine-renderer-commands renderer)))
(defmethod lui.protocols:renderer-text
    ((renderer engine-renderer) font text x y color)
  (declare (ignore font))
  (vector-push-extend (list :text text x y color)
                      (engine-renderer-commands renderer)))

(defmethod lui.protocols:backend-run
    ((name (eql :example-engine)) draw &key title width height interactive)
  "Record two frames using engine-owned metrics, rendering and update timing."
  (declare (ignore title interactive))
  (let* ((renderer (make-engine-renderer :font (make-engine-font)))
         (backend (lui.protocols:backend-create :immediate renderer)))
    ;; The engine polls events, prepares its surface, draws, then presents.
    (dotimes (frame 2)
      (lui.protocols:backend-update backend (or width 320) (or height 200) draw)
      (lui.protocols:backend-draw backend renderer))
    (engine-renderer-commands renderer)))

(defun run-example ()
  "Render ordinary toolkit controls in an engine without any built-in backend."
  (lui:run (lambda ()
             (lui:column ()
               (lui:label "Engine-owned loop")
               (lui:button "Launch")))
           :backend :example-engine :width 320 :height 200))
