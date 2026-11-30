(in-package #:lui)

(defmethod backend-update ((context context) width height draw &key events)
  (let ((*active-backend* context))
    (call-with-frame context width height draw :events events)))

(defmethod backend-pending-input ((context context) events &optional width height)
  (pending-input-context context events width height))

(defmethod backend-text-input-p ((context context))
  (text-field-focused-p context))

(defmethod backend-text-input ((context context))
  "Snapshot the focused editor for a native input method without exposing preedit."
  (when (text-field-focused-p context)
    (let* ((id (context-focus context))
           (widget (focused-widget-data context))
           (state (gethash id (context-state context)))
           (text (widget-value widget)))
      (when (and (typep state 'edit-state) (stringp text))
        (editor-set-input-active state t)
        (text-input-make
         :id id :token (edit-state-input-token state) :text (copy-seq text)
         :cursor (max 0 (min (length text) (edit-state-cursor state)))
         :anchor (max 0 (min (length text) (edit-state-anchor state)))
         :password-p (widget-password-p widget)
         :caret (backend-text-caret context id))))))
(defmethod backend-activation-p ((context context))
  (activation-focused-p context))
(defmethod backend-cursor ((context context) x y)
  (cursor-at context x y))

(defmethod backend-posted-events ((context context)) (context-posted-events context))

(defmethod backend-take-page-scroll ((context context))
  (shiftf (context-requested-page-top context) nil))
(defmethod backend-page-viewport ((context context) page-p top)
  (setf (context-page-height-p context) page-p (context-page-top context) top))
