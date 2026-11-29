(in-package #:lui)

(defmethod backend-update ((context context) width height draw &key events)
  (let ((*active-backend* context))
    (call-with-frame context width height draw :events events)))

(defmethod backend-pending-input ((context context) events &optional width height)
  (pending-input-context context events width height))

(defmethod backend-text-input-p ((context context))
  (text-field-focused-p context))
(defmethod backend-activation-p ((context context))
  (activation-focused-p context))
(defmethod backend-cursor ((context context) x y)
  (cursor-at context x y))

(defmethod backend-posted-events ((context context)) (context-posted-events context))

(defmethod backend-take-page-scroll ((context context))
  (shiftf (context-requested-page-top context) nil))
(defmethod backend-page-viewport ((context context) page-p top)
  (setf (context-page-height-p context) page-p (context-page-top context) top))
