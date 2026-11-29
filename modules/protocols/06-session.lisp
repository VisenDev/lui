(defpackage #:lui.session
  (:use #:cl #:%lui.fn #:lui.runtime)
  (:export #:*options* #:request-session-frame #:request-session-close
           #:*clients* #:session #:session-state #:session-renderer
           #:session-width
           #:session-height #:session-ready-p #:session-events #:*session*
           #:*client*
           #:client #:make-client #:make-session #:update-session
           #:paint-session #:session-query #:session-wait #:limit-session-rate
           #:session-close-p #:session-pending-input #:session-text-input-p
           #:session-activation-p #:session-cursor
           #:session-frame-rate-limit))
(in-package #:lui.session)

(defstruct client
  "Application adapter. CREATE receives the renderer and a configuration plist.
UPDATE receives state, width, height, DRAW and events. PAINT receives renderer,
state and extra paint arguments. QUERY receives state, an operation and arguments.
The backend owns scheduling, presentation and resource cleanup."
  (create nil :type (or null function))
  (update nil :type (or null function))
  (paint nil :type (or null function))
  (query nil :type (or null function)))

(defvar *options* nil "Default window options passed by the application layer.")

(defvar *clients* (make-hash-table :test 'eq)
  "Optional adapters indexed by non-graphical surface kind.")

(defvar *client* nil "Client adapter captured by newly opened sessions.")
(defvar *session* nil "The session currently being updated or painted.")

(defstruct (session (:constructor %make-session))
  "A backend-owned surface and opaque application state, with no UI dependency."
  (client nil :type (or null client))
  (state nil :type t)
  (renderer nil :type t)
  (width 0 :type real)
  (height 0 :type real)
  (events #() :type (vector event))
  (draw nil :type (or null function))
  (ready-p nil :type boolean)
  (min-fps 1 :type real)
  (max-fps 240 :type (or null real))
  (on-close nil :type (or null function))
  (close-requested-p nil :type boolean)
  (next-frame nil :type (or null real))
  (time 0 :type real))

(fn (make-session session) ((renderer t) &rest (options list))
  "Create a surface session using the dynamically selected client adapter.
With no client, DRAW executes directly with *SESSION* bound to this session."
  (let ((options (append options *options*))
        (client (if (and *client* (symbolp renderer))
                    (gethash renderer *clients*)
                    ;; else
                    *client*)))
    (unless (and (plusp (getf options :min-fps 1))
                 (or (null (getf options :max-fps 240))
                     (<= (getf options :min-fps 1)
                         (getf options :max-fps 240))))
      (error '%lui.conditions:configuration-error
             :operation :make-session :setting :frame-rate :value options
             :format-control "Frame rates must satisfy 0 < MIN-FPS <= MAX-FPS,
 or MAX-FPS must be NIL."))
    (%make-session :renderer renderer :client client
                   :min-fps (getf options :min-fps 1)
                   :max-fps (getf options :max-fps 240)
                   :on-close (getf options :on-close)
                   :state (when (and client (client-create client))
                            (funcall (client-create client) renderer options)))))


(fn (update-session t)
    ((session session) (width real) (height real) (draw function)
     &key ((events sequence) #()))
  "Deliver input and dimensions, then perform one application update."
  (setf (session-ready-p session) t
        (session-next-frame session) nil
        (session-draw session) draw
        (session-width session) width
        (session-height session) height
        (session-events session) (map '(vector event) #'identity events)
        (session-time session)
        (/ (get-internal-real-time) internal-time-units-per-second))
  (let ((*session* session)
        (client (session-client session)))
    (if (and client (client-update client))
        (funcall (client-update client) (session-state session)
                 width height draw events)
        ;; else
        nil)))

(fn (paint-session t)
    ((renderer t) (session session) &rest (arguments list))
  "Paint the client after the backend has prepared its drawing surface."
  (setf (session-renderer session) renderer)
  (let ((*session* session)
        (client (session-client session)))
    (if client
        (when (client-paint client)
          (funcall (client-paint client) renderer (session-state session) arguments))
        ;; else
        (when (session-draw session) (funcall (session-draw session))))))

(fn (session-query t)
    ((session session) (operation symbol) &rest (arguments list))
  "Query optional client capabilities; a raw session has none."
  (let ((client (session-client session)))
    (if (and client (client-query client))
        (funcall (client-query client) (session-state session) operation arguments)
        ;; else
        (case operation
          (:on-close (session-on-close session))
          (:close-requested
           (setf (session-close-requested-p session) (first arguments)))
          (:frame-rate-limit (session-max-fps session))
          (otherwise nil)))))

(fn (session-wait real)
    ((session session) &optional ((urgent (or boolean list)) nil))
  "Return the client's next frame delay, or a raw surface's configured frame delay."
  (or (session-query session :wait urgent)
      (let* ((maximum (session-max-fps session))
             (first (+ (session-time session) (if maximum (/ 1 maximum) 0)))
             (idle (+ (session-time session) (/ 1 (session-min-fps session))))
             (due (min idle (or (session-next-frame session) idle))))
        (max 0 (- (if urgent first (max first due))
                  (/ (get-internal-real-time) internal-time-units-per-second))))))


#-(or jscl lui-ecl-web)
(fn (limit-session-rate (values)) ((session session))
  "Wait for the active frame deadline. The backend decides when to call this."
  (let ((remaining (session-wait session t)))
    (when (plusp remaining) (sleep remaining)))
  (values))

(fn (session-close-p boolean) ((session session) &optional ((requested t) nil))
  "Consult the client close guard; raw sessions accept a platform close request."
  (if (and (session-client session)
           (client-query (session-client session)))
      (not (null (session-query session :close requested)))
      ;; else
      (and (not (null (or requested
                           (shiftf (session-close-requested-p session) nil))))
           (or (null (session-on-close session))
               (let ((*session* session))
                 (not (null (funcall (session-on-close session)))))))))

(fn (session-pending-input session)
    ((session session) (events sequence) &optional
     ((width (or null real)) nil) ((height (or null real)) nil))
  "Obtain an input-query snapshot without constructing another application frame."
  (let ((state (session-query session :pending events width height)))
    (if state
        (let ((copy (copy-session session)))
          (setf (session-state copy) state)
          copy)
        ;; else
        session)))

(fn (session-text-input-p boolean) ((session session))
  "Whether the client currently accepts text editing commands."
  (not (null (session-query session :text-input))))

(fn (session-activation-p boolean) ((session session))
  "Whether Space should activate the focused client action."
  (not (null (session-query session :activation))))

(fn (session-cursor symbol) ((session session) (x real) (y real))
  "Return the client cursor intent at surface coordinates X/Y."
  (or (session-query session :cursor x y) :default))

(fn (session-frame-rate-limit (or null real)) ()
  "Return the active client's frame-rate policy."
  (if *session* (session-query *session* :frame-rate-limit) 60))

(fn (request-session-frame real) (&optional ((delay real) 0))
  "Request another raw frame after DELAY seconds from the active draw callback."
  (assert (and *session* (>= delay 0)))
  (let ((deadline (+ (/ (get-internal-real-time) internal-time-units-per-second)
                     delay)))
    (setf (session-next-frame *session*)
          (min deadline (or (session-next-frame *session*) deadline)))))

(fn (request-session-close (values)) ()
  "Queue a guarded close request for the active raw backend session."
  (assert *session*)
  (setf (session-close-requested-p *session*) t)
  (values))
