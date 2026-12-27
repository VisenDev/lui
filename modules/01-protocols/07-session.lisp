(in-package #:lui.protocols)

(defvar *backend-kind* :raw "Client kind selected explicitly by the application entry point.")
(defvar *backend-options* nil "Options captured by a newly created backend state.")
(defvar *active-backend* nil "Backend state active during drawing and close guards.")

(defstruct native-menu-item
  "Backend-neutral native menu declaration; a submenu owns a typed child vector."
  (id nil :type object-id)
  (text "" :type string)
  (disabled-p nil :type boolean)
  (kind :action :type (member :action :submenu :separator))
  (children #() :type (vector native-menu-item)))

(defstruct native-menu-host
  "Optional host-owned menu service; actions are consumed by the next frame."
  (pending nil :type object-id))

(defgeneric backend-install-menu (host items)
  (:documentation "Publish a completed vector of NATIVE-MENU-ITEM declarations.
An empty vector removes the application's menu. Providers own native resources."))
(defmethod backend-install-menu ((host native-menu-host) items)
  (declare (ignore items))
  (values))

(defstruct (backend (:constructor backend-make) (:copier backend-copy))
  "Shared surface, pacing and close state. UI contexts extend this structure."
  (renderer nil :type t)
  (menu-host nil :type (or null native-menu-host))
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
(fn (backend-check-rates (values)) ((minimum real) (maximum (or null real)))
  "Validate pacing limits at application and direct backend entry points."
  (unless (and (plusp minimum) (or (null maximum) (<= minimum maximum)))
    (error 'configuration-error :operation :backend-check-rates :setting :frame-rate :value (list minimum maximum)
           :format-control "Frame rates must satisfy 0 < MIN-FPS <= MAX-FPS."))
  (values))

(defmethod backend-create :around (kind renderer &rest options)
  (let ((options (append options *backend-options*)))
    (backend-check-rates (getf options :min-fps 1) (getf options :max-fps 240))
    (apply #'call-next-method kind renderer options)))

(defgeneric backend-update (backend width height draw &key events)
  (:documentation "Deliver nonnegative surface dimensions and an event sequence before drawing.
Invalid dimensions or event entries signal CONFIGURATION-ERROR before replacing
stored callbacks or input. Mutable pacing limits are rechecked by BACKEND-WAIT."))
(fn (backend-begin-frame (values)) ((backend backend))
  "Invalidate incomplete drawing and reset the shared clock and deadline."
  (setf (backend-ready-p backend) nil
        (backend-next-frame backend) nil
        (backend-time backend)
        (/ (get-internal-real-time) internal-time-units-per-second))
  (values))

(defmethod backend-update :before ((backend backend) width height draw &key events)
  #+lui-debug (assert (and (realp width) (>= width 0)) ()
          'configuration-error :operation :backend-update :setting :width :value width
          :format-control "Backend width must be a nonnegative real.")
  #+lui-debug (assert (and (realp height) (>= height 0)) ()
          'configuration-error :operation :backend-update :setting :height :value height
          :format-control "Backend height must be a nonnegative real.")
  ;; Stage the input copy before publishing either part of this update.
  (let ((input (map '(vector event)
                    (lambda (event)
                      #+lui-debug (assert (event-p event) ()
                              'configuration-error :operation :backend-update :setting :events :value event
                              :format-control "Backend input must contain only events.")
                      event)
                    events)))
    (setf (backend-callback backend) draw
          (backend-input-events backend) input)))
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
  (backend-check-rates (backend-min-fps backend) (backend-max-fps backend))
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
  #+lui-debug (assert (and (realp delay) (>= delay 0)) ()
          'configuration-error :operation :backend-request-frame :setting :delay :value delay
          :format-control "Frame delay must be a nonnegative real.")
  (let ((deadline (+ (coerce (backend-time backend) 'double-float) (coerce delay 'double-float))))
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
  (:documentation "Return whether BACKEND currently directs keyboard input to a text editor.
Backend adapters use this to distinguish text entry from control activation."))
(defmethod backend-text-input-p ((backend backend))
  nil)

(defgeneric backend-activation-p (backend)
  (:documentation "Backend capability: activation p."))
(defmethod backend-activation-p ((backend backend))
  nil)

(defgeneric backend-cursor (backend x y)
  (:documentation "Backend capability: cursor."))
(defmethod backend-cursor ((backend backend) x y)
  (declare (ignore x y)) :default)

(defgeneric backend-pending-input (backend events &optional width height)
  (:documentation "Return an input-routing view after EVENTS, without committing a frame.
EVENTS is a list in arrival order. Optional WIDTH and HEIGHT describe a pending
resize. Backend adapters use the result with BACKEND-TEXT-INPUT-P to translate
keys following a queued pointer press; raw backends return themselves."))
(defmethod backend-pending-input ((backend backend) events &optional width height)
  (declare (ignore events width height)) backend)
