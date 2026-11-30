(in-package #:lui.protocols)

(defvar *backend-kind* :raw "Client kind selected explicitly by the application entry point.")
(defvar *backend-options* nil "Options captured by a newly created backend state.")
(defvar *active-backend* nil "Backend state active during drawing and close guards.")

(defstruct (backend (:constructor backend-make) (:copier backend-copy))
  "Shared surface, pacing and close state. UI contexts extend this structure."
  (renderer nil :type t)
  (width 0 :type real)
  (height 0 :type real)
  (input-events #() :type (vector event))
  (callback nil :type (or null function))
  (ready-p nil :type boolean)
  (min-fps 1 :type real)
  (max-fps 240 :type (or null real))
  (on-close nil :type (or null function))
  (close-requested-p nil :type boolean)
  (next-frame nil :type (or null real))
  (time 0 :type real))

(defgeneric backend-create (kind renderer &rest options)
  (:documentation "Create raw or UI backend state for RENDERER and window OPTIONS."))
(defmethod backend-create ((kind (eql :raw)) renderer &rest options)
  (apply #'backend-make :renderer renderer :allow-other-keys t options))
(fn (backend-check-rates (values))
    ((minimum real) (maximum (or null real)))
  "Validate pacing limits at application and direct backend entry points."
  (unless (and (plusp minimum) (or (null maximum) (<= minimum maximum)))
    (error 'configuration-error :operation :backend-check-rates
           :setting :frame-rate :value (list minimum maximum)
           :format-control "Frame rates must satisfy 0 < MIN-FPS <= MAX-FPS."))
  (values))

(defmethod backend-create :around (kind renderer &rest options)
  (let ((options (append options *backend-options*)))
    (backend-check-rates (getf options :min-fps 1) (getf options :max-fps 240))
    (apply #'call-next-method kind renderer options)))

(defgeneric backend-update (backend width height draw &key events)
  (:documentation "Deliver surface dimensions and input before preparing the drawing surface."))
(fn (backend-begin-frame (values)) ((backend backend))
  "Invalidate incomplete drawing and reset the shared clock and deadline."
  (setf (backend-ready-p backend) nil
        (backend-next-frame backend) nil
        (backend-time backend)
        (/ (get-internal-real-time) internal-time-units-per-second))
  (values))

(defmethod backend-update :before ((backend backend) width height draw &key events)
  (setf (backend-callback backend) draw
        (backend-input-events backend) (map '(vector event) #'identity events)))
(defmethod backend-update ((backend backend) width height draw &key events)
  (declare (ignore draw events))
  (backend-begin-frame backend)
  (setf (backend-width backend) width
        (backend-height backend) height
        (backend-ready-p backend) t))

(defgeneric backend-draw (backend renderer &rest arguments)
  (:documentation "Draw after the host prepares its surface; presentation remains host-owned."))
(defmethod backend-draw :around ((backend backend) renderer &rest arguments)
  (declare (ignore arguments))
  (let ((*active-backend* backend))
    (setf (backend-renderer backend) renderer)
    (call-next-method)))
(defmethod backend-draw ((backend backend) renderer &rest arguments)
  (declare (ignore renderer arguments))
  (when (backend-callback backend) (funcall (backend-callback backend))))

(defgeneric backend-wait (backend &optional urgent now)
  (:documentation "Return seconds until the next frame, respecting active and idle limits."))
(defmethod backend-wait ((backend backend) &optional urgent
                        (now (/ (get-internal-real-time) internal-time-units-per-second)))
  (let* ((maximum (backend-max-fps backend))
         (first (+ (backend-time backend) (if maximum (/ 1 maximum) 0)))
         (idle (+ (backend-time backend) (/ 1 (backend-min-fps backend))))
         (due (min idle (or (backend-next-frame backend) idle))))
    (max 0 (- (if urgent first (max first due)) now))))

(fn (backend-limit-rate (values)) ((backend backend))
  "Wait for the active frame deadline when the host supports blocking waits."
  (let ((remaining (backend-wait backend t)))
    (when (plusp remaining) (sleep remaining)))
  (values))

(defgeneric backend-request-frame (backend &optional delay)
  (:documentation "Request another frame after DELAY seconds; earliest request wins."))
(defmethod backend-request-frame ((backend backend) &optional (delay 0))
  (assert (>= delay 0))
  (let ((deadline (+ (coerce (backend-time backend) 'double-float)
                     (coerce delay 'double-float))))
    (setf (backend-next-frame backend)
          (min deadline (or (backend-next-frame backend) deadline)))))

(defgeneric backend-request-close (backend)
  (:documentation "Queue a guarded close request and wake the backend."))
(defmethod backend-request-close ((backend backend))
  (setf (backend-close-requested-p backend) t)
  (backend-request-frame backend)
  (values))

(defgeneric backend-close-p (backend &optional requested)
  (:documentation "Consume a close request and consult the application's close guard."))
(defmethod backend-close-p ((backend backend) &optional requested)
  (when (or requested (backend-close-requested-p backend))
    (setf (backend-close-requested-p backend) nil)
    (backend-request-frame backend)
    (let ((*active-backend* backend))
      (or (null (backend-on-close backend))
          (not (null (funcall (backend-on-close backend))))))))

(defgeneric backend-posted-events (backend)
  (:documentation "Backend capability: posted events."))
(defmethod backend-posted-events ((backend backend))
  nil)

(defgeneric backend-take-page-scroll (backend)
  (:documentation "Backend capability: take page scroll."))
(defmethod backend-take-page-scroll ((backend backend))
  nil)

(defgeneric backend-page-viewport (backend page-p top)
  (:documentation "Backend capability: page viewport."))
(defmethod backend-page-viewport ((backend backend) page-p top)
  (declare (ignore page-p top)) nil)

(defgeneric backend-install-input (backend app page-p)
  (:documentation "Backend capability: install input."))
(defmethod backend-install-input ((backend backend) app page-p)
  (declare (ignore app page-p)) nil)

(defgeneric backend-overlay (backend app)
  (:documentation "Backend capability: overlay."))
(defmethod backend-overlay ((backend backend) app)
  (declare (ignore app)) nil)

(defgeneric backend-accessibility (backend canvas)
  (:documentation "Backend capability: accessibility."))
(defmethod backend-accessibility ((backend backend) canvas)
  (declare (ignore canvas)) nil)

(defgeneric backend-slider-input (backend input event)
  (:documentation "Backend capability: slider input."))
(defmethod backend-slider-input ((backend backend) input event)
  (declare (ignore input event)) nil)

(defgeneric backend-focus (backend screen)
  (:documentation "Backend capability: focus."))
(defmethod backend-focus ((backend backend) screen)
  (declare (ignore screen)) nil)

(defgeneric backend-text-input-p (backend)
  (:documentation "Backend capability: text input p."))
(defmethod backend-text-input-p ((backend backend))
  nil)

(defstruct (text-input (:constructor text-input-make))
  "Snapshot of a focused editor. Offsets count Lisp characters, not UTF bytes.
TOKEN identifies this editor lifetime; PASSWORD-P forbids sharing TEXT with IMEs."
  (id nil :type object-id)
  (token nil :type object-id)
  (text "" :type string)
  (cursor 0 :type integer)
  (anchor 0 :type integer)
  (caret (box-make) :type box)
  (password-p nil :type boolean))

(defstruct (text-composition (:constructor text-composition-make))
  "An IME update bound to a snapshot, with a replacement range in its TEXT.
PREEDIT is visual only; COMMIT changes the application value; CANCEL clears it.
CURSOR and ANCHOR are character offsets within the replacement TEXT."
  (source (text-input-make) :type text-input)
  (phase :preedit :type (member :preedit :commit :cancel))
  (text "" :type string)
  (start 0 :type integer)
  (end 0 :type integer)
  (cursor 0 :type integer)
  (anchor 0 :type integer)
  (cursor-visible-p t :type boolean))

(fn (text-input-replace text-input)
    ((source text-input) (start integer) (end integer) (replacement string))
  "Predict a committed edit for subsequent events in the same native batch."
  (assert (<= 0 start end (length (text-input-text source))))
  (text-input-make
   :id (text-input-id source) :token (text-input-token source)
   :text (concatenate 'string (subseq (text-input-text source) 0 start)
                      replacement (subseq (text-input-text source) end))
   :cursor (+ start (length replacement)) :anchor (+ start (length replacement))
   :caret (text-input-caret source) :password-p (text-input-password-p source)))

(defgeneric backend-text-input (backend)
  (:documentation "Return a focused editor snapshot or NIL for native IME state."))
(defmethod backend-text-input ((backend backend)) nil)

(defgeneric backend-text-caret (backend id)
  (:documentation "Return the editor caret in logical client coordinates."))
(defmethod backend-text-caret ((backend backend) id)
  (declare (ignore id)) (box-make))

(defgeneric backend-activation-p (backend)
  (:documentation "Backend capability: activation p."))
(defmethod backend-activation-p ((backend backend))
  nil)

(defgeneric backend-cursor (backend x y)
  (:documentation "Backend capability: cursor."))
(defmethod backend-cursor ((backend backend) x y)
  (declare (ignore x y)) :default)

(defgeneric backend-pending-input (backend events &optional width height)
  (:documentation "Backend capability: pending input."))
(defmethod backend-pending-input ((backend backend) events &optional width height)
  (declare (ignore events width height)) backend)
