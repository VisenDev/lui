(in-package #:lui.backend)

(cffi:define-foreign-library wl-wayland-client
    (:unix (:or "libwayland-client.so.0" "libwayland-client.so")))
(cffi:use-foreign-library wl-wayland-client)

(cffi:defcstruct wl-message
    (name :pointer)
  (signature :pointer)
  (types :pointer))
(cffi:defcstruct wl-interface
    (name :pointer)
  (version :int)
  (method-count :int)
  (methods :pointer)
  (event-count :int)
  (events :pointer))
(cffi:defcunion argument
    (i :int32) (u :uint32) (s :pointer) (o :pointer) (h :int32))
(cffi:defcstruct pollfd
    (fd :int) (events :short) (revents :short))

(cffi:defcfun ("wl_display_connect" wl-connect-display) :pointer
  "Connect to NAME (a C string pointer), or the default display for a null pointer.
Return a display pointer, or a null pointer when the connection fails."
  (name :pointer))
(cffi:defcfun ("wl_display_disconnect" wl-disconnect-display) :void
  "Disconnect DISPLAY and release its client-side connection resources."
  (display :pointer))
(cffi:defcfun ("wl_display_roundtrip" wl-roundtrip) :int
  "Flush DISPLAY and dispatch callbacks until a synchronization reply arrives.
Return the dispatched event count, or -1 on error; this call blocks."
  (display :pointer))
(cffi:defcfun ("wl_display_dispatch" wl-dispatch-display) :int
  "Read and dispatch DISPLAY callbacks, blocking until events are available.
Return the dispatched event count, or -1 on error."
  (display :pointer))
(cffi:defcfun ("wl_display_flush" wl-flush-display) :int
  "Send buffered DISPLAY requests without blocking for compositor replies.
Return bytes written, or -1 when the connection is not writable or has failed."
  (display :pointer))
(cffi:defcfun ("wl_proxy_destroy" wl-destroy-proxy) :void
  "Release the client-side PROXY without sending a protocol destructor request."
  (proxy :pointer))
(cffi:defcfun ("wl_proxy_add_listener" add-listener) :int
  (proxy :pointer) (listeners :pointer) (data :pointer))
(cffi:defcfun ("wl_proxy_get_version" proxy-version) :uint32
  (proxy :pointer))
(cffi:defcfun ("wl_proxy_marshal_array_flags" marshal) :pointer
  (proxy :pointer) (opcode :uint32) (wl-interface :pointer)
  (version :uint32) (flags :uint32) (args :pointer))

(defvar *wl-interfaces*)
(defvar *wl-interface-storage*)

(fn (wl-allocate-metadata cffi:foreign-pointer) (type &rest options)
  "Allocate foreign protocol metadata and register it for scoped cleanup."
  (let ((pointer (apply #'cffi:foreign-alloc type options)))
    (push pointer *wl-interface-storage*)
    pointer))

(fn (wl-metadata-string cffi:foreign-pointer) ((text string))
  "Allocate a protocol string whose lifetime follows the interface metadata scope."
  (let ((pointer (cffi:foreign-string-alloc text)))
    (push pointer *wl-interface-storage*)
    pointer))

(fn (wl-interface cffi:foreign-pointer) ((name string))
  "Return connection-scoped extension metadata or a core interface pointer by NAME."
  (or (gethash name *wl-interfaces*)
      (cffi:foreign-symbol-pointer
       (concatenate 'string name "_interface"))))

(fn (wl-make-messages cffi:foreign-pointer) ((descriptions list))
  "Build foreign Wayland message descriptors from protocol descriptions."
  (let ((messages
         (wl-allocate-metadata '(:struct wl-message)
                            :count (max 1 (length descriptions)))))
    (loop :for (name signature types) :in descriptions
          :for i :from 0
          :for message :=
          (cffi:mem-aptr messages '(:struct wl-message) i)
          :do
          (let ((type-array
                 (wl-allocate-metadata :pointer
                                    :count (max 1 (length types)))))
            (loop :for type :in types :for j :from 0
                  :do (setf (cffi:mem-aref type-array :pointer j)
                            (if type (wl-interface type)
                                ;; else
                                (cffi:null-pointer))))
            (setf
             (cffi:foreign-slot-value message '(:struct wl-message) 'name)
             (wl-metadata-string name)
             (cffi:foreign-slot-value message '(:struct wl-message)
                                      'signature)
             (wl-metadata-string signature)
             (cffi:foreign-slot-value message '(:struct wl-message) 'types)
             type-array)))
    messages))

(fn (wl-define-interfaces (values)) ((descriptions list))
  "Allocate and connect the interface descriptions needed by Wayland requests."
  ;; Metadata belongs to the active connection, never to a saved Lisp image.
  (dolist (description descriptions)
    (setf (gethash (first description) *wl-interfaces*)
          (wl-allocate-metadata '(:struct wl-interface))))
  (dolist (description descriptions)
    (destructuring-bind (name methods events) description
      (let ((pointer (wl-interface name)))
        (setf
         (cffi:foreign-slot-value pointer '(:struct wl-interface) 'name)
         (wl-metadata-string name)
         (cffi:foreign-slot-value pointer '(:struct wl-interface) 'version)
         1
         (cffi:foreign-slot-value pointer '(:struct wl-interface)
                                  'method-count)
         (length methods)
         (cffi:foreign-slot-value pointer '(:struct wl-interface) 'methods)
         (wl-make-messages methods)
         (cffi:foreign-slot-value pointer '(:struct wl-interface)
                                  'event-count)
         (length events)
         (cffi:foreign-slot-value pointer '(:struct wl-interface) 'events)
         (wl-make-messages events)))))
  (values))

(fn (wl-request cffi:foreign-pointer) (proxy (opcode integer) result-interface
                                    (args list)
                                    &optional version (destroy-p nil))
  "Marshal a Wayland request OPCODE to PROXY with typed argument conses ARGS.
RESULT-INTERFACE names a created proxy type or is NIL. VERSION defaults to the
proxy version; DESTROY-P tells libwayland to destroy the sending proxy."
  (let ((strings nil))
    (unwind-protect
         (cffi:with-foreign-object (arguments '(:union argument)
                                              (max 1 (length args)))
           (loop :for (type . value) :in args :for i :from 0
                 :for pointer :=
                 (cffi:mem-aptr arguments '(:union argument) i)
                 :do
                 (if (eq type :string)
                     (let ((text (cffi:foreign-string-alloc value)))
                       (push text strings)
                       (setf (cffi:mem-ref pointer :pointer) text))

                     ;; else
                     (setf (cffi:mem-ref pointer type) value)))
           (marshal proxy opcode
                    (if result-interface (wl-interface result-interface)
                        ;; else
                        (cffi:null-pointer))
                    (or version (proxy-version proxy))
                    (if destroy-p 1 0) arguments))
      (dolist (string strings) (cffi:foreign-string-free string)))))

(fn (wl-listen-proxy cffi:foreign-pointer) (proxy (callbacks list))
  "Return listener storage; caller frees it after destroying the proxy."
  (let ((listeners (cffi:foreign-alloc :pointer :count (length callbacks))))
    (loop :for callback :in callbacks :for i :from 0
          :do (setf (cffi:mem-aref listeners :pointer i) callback))
    (unless (zerop (add-listener proxy listeners (cffi:null-pointer)))
      (cffi:foreign-free listeners)
      (error 'backend-error
             :backend :wayland
             :operation :listen-proxy
             :format-control "Cannot install Wayland listener."))
    listeners))

(fn (wl-pump-display (values)) (display &optional (timeout 16))
  "Flush requests, wait briefly for readable input, and dispatch pending callbacks.
Signal an error when the display disconnects or its read/dispatch operation fails."

  ;; Drain queued callbacks until Wayland allows a prepared read.
  (loop :while
        (not (zerop
              (cffi:foreign-funcall "wl_display_prepare_read"
                                    :pointer display :int)))
        :do
        (setf timeout 0)

        (when (minusp (cffi:foreign-funcall "wl_display_dispatch_pending"
                                            :pointer display :int))
          (error 'backend-error
                 :backend :wayland
                 :operation :pump-display
                 :format-control "Wayland display disconnected.")))

  ;; Flush requests before polling; an unread reservation must be cancelled.
  (wl-flush-display display)
  (cffi:with-foreign-object (poll '(:struct pollfd))
    (cffi:with-foreign-slots ((fd events revents) poll (:struct pollfd))
      (setf fd (cffi:foreign-funcall "wl_display_get_fd"
                                     :pointer display :int)
            events 1 revents 0)
      (let ((ready (cffi:foreign-funcall "poll" :pointer poll
                                         :ulong 1 :int timeout :int)))
        (if (and (plusp ready) (logtest revents 1))
            (when (minusp
                   (cffi:foreign-funcall "wl_display_read_events"
                                         :pointer display :int))
              (error 'backend-error
                     :backend :wayland
                     :operation :pump-display
                     :format-control "Wayland read failed."))

            ;; else
            (cffi:foreign-funcall "wl_display_cancel_read"
                                  :pointer display :void))))
    ;; Dispatch newly read callbacks and report connection failures.
    (when (minusp (cffi:foreign-funcall "wl_display_dispatch_pending"
                                        :pointer display :int))
      (error 'backend-error
             :backend :wayland
             :operation :pump-display
             :format-control "Wayland dispatch failed.")))
  (values))

;; XDG shell and optional desktop extensions. See NOTICE for licenses.
(defparameter *wl-xdg-interfaces*
  '(("xdg_wm_base"
     (("destroy" "" ())
      ("create_positioner" "n" ("xdg_positioner"))
      ("get_xdg_surface" "no" ("xdg_surface" "wl_surface"))
      ("pong" "u" (nil)))
     (("ping" "u" (nil))))
    ("xdg_positioner"
     (("destroy" "" ())
      ("set_size" "ii" (nil nil))
      ("set_anchor_rect" "iiii" (nil nil nil nil))
      ("set_anchor" "u" (nil))
      ("set_gravity" "u" (nil))
      ("set_constraint_adjustment" "u" (nil))
      ("set_offset" "ii" (nil nil)))
     ())
    ("xdg_surface"
     (("destroy" "" ())
      ("get_toplevel" "n" ("xdg_toplevel"))
      ("get_popup" "n?oo" ("xdg_popup" "xdg_surface" "xdg_positioner"))
      ("set_window_geometry" "iiii" (nil nil nil nil))
      ("ack_configure" "u" (nil)))
     (("configure" "u" (nil))))
    ("xdg_toplevel"
     (("destroy" "" ())
      ("set_parent" "?o" ("xdg_toplevel"))
      ("set_title" "s" (nil))
      ("set_app_id" "s" (nil))
      ("show_window_menu" "ouii" ("wl_seat" nil nil nil))
      ("move" "ou" ("wl_seat" nil))
      ("resize" "ouu" ("wl_seat" nil nil))
      ("set_max_size" "ii" (nil nil))
      ("set_min_size" "ii" (nil nil))
      ("set_maximized" "" ())
      ("unset_maximized" "" ())
      ("set_fullscreen" "?o" ("wl_output"))
      ("unset_fullscreen" "" ())
      ("set_minimized" "" ()))
     (("configure" "iia" (nil nil nil))
      ("close" "" ())))
    ("xdg_popup"
     (("destroy" "" ())
      ("grab" "ou" ("wl_seat" nil)))
     (("configure" "iiii" (nil nil nil nil))
      ("popup_done" "" ())))
    ("zxdg_decoration_manager_v1"
     (("destroy" "" ())
      ("get_toplevel_decoration" "no"
                                 ("zxdg_toplevel_decoration_v1"
                                  "xdg_toplevel")))
     ())
    ("zxdg_toplevel_decoration_v1"
     (("destroy" "" ())
      ("set_mode" "u" (nil))
      ("unset_mode" "" ()))
     (("configure" "u" (nil))))
    ("wp_viewporter"
     (("destroy" "" ())
      ("get_viewport" "no" ("wp_viewport" "wl_surface")))
     ())
    ("wp_viewport"
     (("destroy" "" ())
      ("set_source" "ffff" (nil nil nil nil))
      ("set_destination" "ii" (nil nil)))
     ())
    ("wp_fractional_scale_manager_v1"
     (("destroy" "" ())
      ("get_fractional_scale" "no" ("wp_fractional_scale_v1" "wl_surface")))
     ())
    ("wp_fractional_scale_v1"
     (("destroy" "" ()))
     (("preferred_scale" "u" (nil))))
    ("wp_cursor_shape_manager_v1"
     (("destroy" "" ())
      ("get_pointer" "no" ("wp_cursor_shape_device_v1" "wl_pointer"))
      ;; Tablet tools are not bound by this backend; leave that object untyped.
      ("get_tablet_tool_v2" "no" ("wp_cursor_shape_device_v1" nil)))
     ())
    ("wp_cursor_shape_device_v1"
     (("destroy" "" ()) ("set_shape" "uu" (nil nil)))
     ())
    ("zwp_text_input_manager_v3"
     (("destroy" "" ())
      ("get_text_input" "no" ("zwp_text_input_v3" "wl_seat")))
     ())
    ("zwp_text_input_v3"
     (("destroy" "" ()) ("enable" "" ()) ("disable" "" ())
      ("set_surrounding_text" "sii" (nil nil nil))
      ("set_text_change_cause" "u" (nil))
      ("set_content_type" "uu" (nil nil))
      ("set_cursor_rectangle" "iiii" (nil nil nil nil))
      ("commit" "" ()))
     (("enter" "o" ("wl_surface")) ("leave" "o" ("wl_surface"))
      ("preedit_string" "?sii" (nil nil nil))
      ("commit_string" "?s" (nil))
      ("delete_surrounding_text" "uu" (nil nil))
      ("done" "u" (nil))))))

(fn (wl-call-with-interfaces t) ((function function))
  "Call FUNCTION with fresh dynamically scoped Wayland extension metadata.
Free all interface allocations on return or error; proxies must not outlive it."
  (let ((*wl-interfaces* (make-hash-table :test 'equal))
        (*wl-interface-storage* nil))
    (unwind-protect
         (progn
           (wl-define-interfaces *wl-xdg-interfaces*)
           (funcall function))
      (dolist (pointer *wl-interface-storage*)
        (cffi:foreign-free pointer)))))

(in-package #:lui.backend)

(cffi:define-foreign-library wayland-egl
    (:unix (:or "libwayland-egl.so.1" "libwayland-egl.so")))
(cffi:define-foreign-library wayland-xkbcommon
    (:unix (:or "libxkbcommon.so.0" "libxkbcommon.so")))
(cffi:use-foreign-library wayland-egl)
(cffi:use-foreign-library wayland-xkbcommon)

(cffi:define-foreign-library wayland-cursor
    (:unix (:or "libwayland-cursor.so.0" "libwayland-cursor.so")))
(cffi:defcstruct themed-cursor
    (count :uint) (images :pointer) (name :pointer))
(cffi:defcstruct cursor-image
    (width :uint) (height :uint) (hotspot-x :uint) (hotspot-y :uint)
    (delay :uint))

(defstruct (wayland-clipboard-offer (:constructor wayland-make-clipboard-offer) (:copier wayland-copy-clipboard-offer))
  "Incoming Wayland offer and its independently owned listener storage."
  (proxy (cffi:null-pointer) :type cffi:foreign-pointer)
  (listener (cffi:null-pointer) :type cffi:foreign-pointer)
  (mime nil :type (or null string)))

(defstruct wayland-ime
  "Text-input-v3 resources, focus lifetime, and double-buffered composition."
  (manager nil :type (or null cffi:foreign-pointer))
  (input nil :type (or null cffi:foreign-pointer))
  (entered-p nil :type boolean)
  (source nil :type (or null text-input))
  (sent nil :type (or null text-input))
  (serial 0 :type (unsigned-byte 32))
  (sources (make-hash-table) :type hash-table)
  (sync-p t :type boolean)
  (preedit "" :type string)
  (commit nil :type (or null string))
  (cursor 0 :type integer)
  (anchor 0 :type integer)
  (before 0 :type integer)
  (after 0 :type integer))

(defstruct (wayland-wl-window (:constructor wayland-make-wl-window) (:copier wayland-copy-wl-window))
  (ime (make-wayland-ime) :type wayland-ime)
  display registry compositor shell seat surface xdg toplevel
  decoration-manager decoration decoration-mode pending-decoration-mode
  viewporter viewport fractional-manager fractional-object
  cursor-manager cursor-device cursor-serial cursor-kind
  shm cursor-theme cursor-theme-attempted-p cursor-surface
  (compositor-version 1 :type integer)
  (scale120 120 :type integer) (buffer-scale 1 :type integer)
  applied-buffer-scale
  (viewport-width 0 :type integer) (viewport-height 0 :type integer)
  clipboard-manager clipboard-device clipboard-source clipboard-listener
  clipboard-text clipboard-serial
  (clipboard-incoming nil :type (or null wayland-clipboard-offer))
  (clipboard-offers (make-hash-table :test 'eql) :type hash-table)
  (paste-fd nil :type (or null integer))
  (paste-receiver nil :type (or null function))
  (pending-pastes (make-array 0 :element-type 'function)
                  :type (vector function))
  (paste-deadline 0 :type real)
  (paste-bytes (make-array 0 :element-type '(unsigned-byte 8)
                            :adjustable t :fill-pointer 0)
               :type (vector (unsigned-byte 8)))
  pointer keyboard native gpu font xkb-context keymap key-state
  (seat-version 1 :type integer)
  ;; Older keyboards have no repeat_info; use conventional client defaults.
  (repeat-rate 25 :type integer) (repeat-delay 600 :type integer)
  repeat-code repeat-at
  (width 720 :type integer) (height 520 :type integer)
  (x 0 :type real) (y 0 :type real) (buttons 0 :type integer)
  (configured-p nil :type boolean) (quit-p nil :type boolean)
  (events nil :type list) (listeners nil :type list))
(defvar *wayland-window*)

(fn (wayland-attach-listener (values)) (proxy (callbacks list))
  "Attach callback pointers to a proxy for the active window."
  (push (wl-listen-proxy proxy callbacks) (wayland-wl-window-listeners *wayland-window*))
  (values))

(defmacro wayland-callback (name arguments &body body)
  "Define a Wayland callback using the protocol ABI and declared arguments."
  `(cffi:defcallback ,name :void
     ((data :pointer) (proxy :pointer) ,@arguments)
     (declare (ignore data) (ignorable proxy))
     ,@body))

(fn (wayland-queue-input (values)) ((kind symbol) &rest options)
  "Append a translated input event to the active Wayland window's queue."
  (push (apply #'event-make :kind kind options)
        (wayland-wl-window-events *wayland-window*))
  (values))

(fn (wayland-release-clipboard-source (values)) ((window wayland-wl-window))
  "Destroy WINDOW's current clipboard data source and clear its ownership."
  (when (wayland-wl-window-clipboard-source window)
    (wl-request (wayland-wl-window-clipboard-source window) 1 nil nil nil t)
    (setf (wayland-wl-window-clipboard-source window) nil
          (wayland-wl-window-clipboard-text window) nil))
  (when (wayland-wl-window-clipboard-listener window)
    (cffi:foreign-free (wayland-wl-window-clipboard-listener window))
    (setf (wayland-wl-window-clipboard-listener window) nil))
  (values))

(fn (wayland-write-clipboard-fd (values)) ((text string) (fd integer))
  "Write UTF-8 clipboard text to a compositor-supplied descriptor and close it."
  (unwind-protect
       (cffi:with-foreign-string ((bytes byte-size) text :encoding :utf-8)
         (let ((size (1- byte-size))
               (offset 0))
           (loop :while (< offset size)
                 :for count :=
                 (cffi:foreign-funcall "write" :int fd
                                       :pointer (cffi:inc-pointer bytes
                                                                  offset)
                                       :size (- size offset) :long)
                 :do (cond ((plusp count) (incf offset count))
                           ((and (minusp count)
                                 (= 4 (cffi:mem-ref
                                       (cffi:foreign-funcall
                                        "__errno_location" :pointer) :int))))
                           (t (return nil))))))
    (cffi:foreign-funcall "close" :int fd :int))
  (values))

(wayland-callback clipboard-target ((mime :pointer))
          (declare (ignore mime)))
(wayland-callback clipboard-send ((mime :string) (fd :int))
          ;; FD belongs to this event; close it even for an unsupported target.
          (handler-case
              (wayland-write-clipboard-fd
               (if (and (wayland-wl-window-clipboard-source *wayland-window*)
                        (cffi:pointer-eq proxy
                                         (wayland-wl-window-clipboard-source
                                          *wayland-window*))
                        (member mime '("text/plain;charset=utf-8"
                                       "text/plain")
                                :test #'string=))
                   (or (wayland-wl-window-clipboard-text *wayland-window*) "")
                   ;; else
                   "") fd)
            (error () nil)))
(wayland-callback clipboard-cancelled ()
          (when (and (wayland-wl-window-clipboard-source *wayland-window*)
                     (cffi:pointer-eq proxy (wayland-wl-window-clipboard-source
                                             *wayland-window*)))
            (wayland-release-clipboard-source *wayland-window*)))

(wayland-callback offer-mime ((mime :string))
          (let ((offer (gethash (cffi:pointer-address proxy)
                               (wayland-wl-window-clipboard-offers *wayland-window*))))
            (when (and offer
                       (member mime '("text/plain;charset=utf-8" "text/plain")
                               :test #'string=))
              (setf (wayland-clipboard-offer-mime offer) mime))))

(wayland-callback wayland-clipboard-offer ((offer :pointer))
          (setf (gethash (cffi:pointer-address offer)
                         (wayland-wl-window-clipboard-offers *wayland-window*))
                (wayland-make-clipboard-offer
                 :proxy offer
                 :listener (wl-listen-proxy offer (list (cffi:callback offer-mime))))))

(fn (wayland-release-incoming-offers (values))
    ((window wayland-wl-window) (keep (or null wayland-clipboard-offer)))
  "Destroy incoming offers except KEEP and release their listener arrays."
  (maphash (lambda (key offer)
             (unless (eq offer keep)
               (wl-request (wayland-clipboard-offer-proxy offer) 2 nil nil nil t)
               (cffi:foreign-free (wayland-clipboard-offer-listener offer))
               (remhash key (wayland-wl-window-clipboard-offers window))))
           (wayland-wl-window-clipboard-offers window))
  (values))

(wayland-callback clipboard-enter
          ((serial :uint32) (surface :pointer) (x :int32) (y :int32)
           (offer :pointer))
          (declare (ignore serial surface x y offer)))
(wayland-callback clipboard-leave ())
(wayland-callback clipboard-motion ((time :uint32) (x :int32) (y :int32))
          (declare (ignore time x y)))
(wayland-callback clipboard-drop ())
(wayland-callback clipboard-selection ((offer :pointer))
          (let ((incoming (gethash (cffi:pointer-address offer)
                                   (wayland-wl-window-clipboard-offers *wayland-window*))))
            (setf (wayland-wl-window-clipboard-incoming *wayland-window*) incoming)
            (wayland-release-incoming-offers *wayland-window* incoming)))

(fn (wayland-close-paste (values)) ((window wayland-wl-window))
  "Close a pending clipboard descriptor and discard its callback and bytes."
  (when (wayland-wl-window-paste-fd window)
    (cffi:foreign-funcall "close" :int (wayland-wl-window-paste-fd window) :int))
  (setf (wayland-wl-window-paste-fd window) nil
        (wayland-wl-window-paste-receiver window) nil
        (fill-pointer (wayland-wl-window-paste-bytes window)) 0)
  (values))

(fn (wayland-paste-clipboard (values)) ((window wayland-wl-window) (receive function))
  "Receive clipboard text through a nonblocking pipe without stalling rendering."
  (when (wayland-wl-window-paste-receiver window)
    (setf (wayland-wl-window-pending-pastes window)
          (concatenate '(vector function) (wayland-wl-window-pending-pastes window)
                       (vector receive)))
    (return-from wayland-paste-clipboard (values)))
  (when (wayland-wl-window-clipboard-text window)
    (funcall receive (wayland-wl-window-clipboard-text window))
    (return-from wayland-paste-clipboard (values)))
  (let ((offer (wayland-wl-window-clipboard-incoming window)))
    (when (and offer (wayland-clipboard-offer-mime offer))
      (cffi:with-foreign-object (fds :int 2)
        (when (zerop (cffi:foreign-funcall "pipe2" :pointer fds
                                          :int #o2000000 :int))
          (let ((reader (cffi:mem-aref fds :int 0))
                (writer (cffi:mem-aref fds :int 1)))
            (cffi:foreign-funcall "fcntl" :int reader :int 4 :int #o4000 :int)
            (unwind-protect
                 (wl-request (wayland-clipboard-offer-proxy offer) 1 nil
                          (list (cons :string (wayland-clipboard-offer-mime offer))
                                (cons :int writer)))
              (cffi:foreign-funcall "close" :int writer :int))
            (setf (wayland-wl-window-paste-fd window) reader
                  (wayland-wl-window-paste-receiver window) receive
                  (wayland-wl-window-paste-deadline window)
                  (+ (get-internal-real-time)
                     (* 5 internal-time-units-per-second))))))))
  (values))

(fn (wayland-start-pending-paste (values)) ((window wayland-wl-window))
  "Start queued clipboard requests in order after the active transfer ends."
  (loop :while (and (null (wayland-wl-window-paste-receiver window))
                    (plusp (length (wayland-wl-window-pending-pastes window))))
        :do (let ((receive (aref (wayland-wl-window-pending-pastes window) 0)))
              (setf (wayland-wl-window-pending-pastes window)
                    (subseq (wayland-wl-window-pending-pastes window) 1))
              (wayland-paste-clipboard window receive)))
  (values))

(fn (wayland-poll-paste (values)) ((window wayland-wl-window))
  "Drain a bounded incoming UTF-8 transfer, delivering only after EOF."
  (wayland-start-pending-paste window)
  (when (wayland-wl-window-paste-fd window)
    (when (> (get-internal-real-time) (wayland-wl-window-paste-deadline window))
      (wayland-close-paste window)
      (wayland-start-pending-paste window)
      (return-from wayland-poll-paste (values)))
    (cffi:with-foreign-object (buffer :uint8 4096)
      (loop :for count := (cffi:foreign-funcall
                           "read" :int (wayland-wl-window-paste-fd window)
                           :pointer buffer :size 4096 :long)
            :do (cond
                  ((minusp count) (return))
                  ((zerop count)
                   (unwind-protect
                        (handler-case
                            (funcall (wayland-wl-window-paste-receiver window)
                                     (cffi:with-pointer-to-vector-data
                                         (bytes (coerce
                                                 (wayland-wl-window-paste-bytes window)
                                                 '(simple-array
                                                   (unsigned-byte 8) (*))))
                                       (cffi:foreign-string-to-lisp
                                        bytes :count
                                        (length (wayland-wl-window-paste-bytes window))
                                        :encoding :utf-8)))
                          (error () nil))
                     (wayland-close-paste window))
                   (return))
                  ((> (+ count (length (wayland-wl-window-paste-bytes window)))
                      #x1000000)
                   (wayland-close-paste window) (return))
                  (t (dotimes (i count)
                       (vector-push-extend (cffi:mem-aref buffer :uint8 i)
                                           (wayland-wl-window-paste-bytes window))))))))
  (wayland-start-pending-paste window)
  (values))

(fn (wayland-create-clipboard-device (values)) ((window wayland-wl-window))
  "Create WINDOW's clipboard device when the compositor supports it."
  ;; Core protocol v1 is enough for clipboard ownership on older compositors.
  (when (and (wayland-wl-window-clipboard-manager window) (wayland-wl-window-seat window))
    (let ((device
           (wl-request (wayland-wl-window-clipboard-manager window) 1 "wl_data_device"
                    (list (cons :pointer (cffi:null-pointer))
                          (cons :pointer (wayland-wl-window-seat window))) 1)))
      (setf (wayland-wl-window-clipboard-device window) device)
      (wayland-attach-listener device
                       (list (cffi:callback wayland-clipboard-offer)
                             (cffi:callback clipboard-enter)
                             (cffi:callback clipboard-leave)
                             (cffi:callback clipboard-motion)
                             (cffi:callback clipboard-drop)
                             (cffi:callback clipboard-selection)))))
  (values))

(fn (wayland-copy-clipboard (or null integer)) ((window wayland-wl-window) (text string))
  "Publish TEXT as the current Wayland clipboard selection when available."
  (when (and (wayland-wl-window-clipboard-device window)
             (wayland-wl-window-clipboard-serial window))
    (wayland-release-clipboard-source window)
    (let ((source
           (wl-request (wayland-wl-window-clipboard-manager window) 0 "wl_data_source"
                    (list (cons :pointer (cffi:null-pointer))) 1)))
      (setf (wayland-wl-window-clipboard-source window) source
            (wayland-wl-window-clipboard-text window) (copy-seq text)
            (wayland-wl-window-clipboard-listener window)
            (wl-listen-proxy source (list (cffi:callback clipboard-target)
                                       (cffi:callback clipboard-send)
                                       (cffi:callback clipboard-cancelled))))
      (dolist (mime '("text/plain;charset=utf-8" "text/plain"))
        (wl-request source 0 nil (list (cons :string mime))))
      (wl-request (wayland-wl-window-clipboard-device window) 1 nil
               (list (cons :pointer source)
                     (cons :uint32 (wayland-wl-window-clipboard-serial window))))
      (wl-flush-display (wayland-wl-window-display window)))))

(fn (wayland-cursor-shape integer) ((kind symbol))
  "Map a LUI cursor kind to the Wayland cursor-shape protocol value."
  (case kind (:not-allowed 15) (:pointer 4) (:text 9)
        (:resize-horizontal 26) (:resize-vertical 27) (otherwise 1)))

(fn (wayland-cursor-image-for (or null cffi:foreign-pointer)) ((window wayland-wl-window)
                                                       (kind symbol))
  "Find a theme cursor image for KIND, loading a theme for WINDOW when needed."
  (when (and (wayland-wl-window-shm window)
             (not (wayland-wl-window-cursor-theme-attempted-p window)))
    (setf (wayland-wl-window-cursor-theme-attempted-p window) t)
    (handler-case
        (progn
          (cffi:use-foreign-library wayland-cursor)
          (let ((theme (cffi:foreign-funcall
                        "wl_cursor_theme_load" :pointer (cffi:null-pointer)
                        :int 24 :pointer (wayland-wl-window-shm window) :pointer)))
            (unless (cffi:null-pointer-p theme)
              (setf (wayland-wl-window-cursor-theme window) theme))))
      (cffi:load-foreign-library-error () nil)))
  (when (wayland-wl-window-cursor-theme window)
    (loop :for name :in (case kind
                          (:not-allowed '("not-allowed" "crossed_circle"))
                          (:pointer '("pointer" "hand2"))
                          (:text '("text" "xterm"))
                          (:resize-horizontal
                           '("ew-resize" "sb_h_double_arrow"
                             "h_double_arrow"))
                          (:resize-vertical
                           '("ns-resize" "sb_v_double_arrow"
                             "v_double_arrow"))
                          (otherwise '("default" "left_ptr")))
          :for cursor :=
          (cffi:foreign-funcall "wl_cursor_theme_get_cursor"
                                :pointer (wayland-wl-window-cursor-theme window)
                                :string name :pointer)
          :unless (cffi:null-pointer-p cursor)
          :do (return
                (cffi:mem-ref
                 (cffi:foreign-slot-value
                  cursor '(:struct themed-cursor) 'images) :pointer)))))

(fn (wayland-set-themed-cursor boolean) ((kind symbol))
  "Apply a cursor theme image and report whether a suitable image was available."
  (let ((image (wayland-cursor-image-for *wayland-window* kind)))
    (when image
      (unless (wayland-wl-window-cursor-surface *wayland-window*)
        (setf (wayland-wl-window-cursor-surface *wayland-window*)
              (wl-request (wayland-wl-window-compositor *wayland-window*) 0 "wl_surface"
                       (list (cons :pointer (cffi:null-pointer)))))
        (wayland-attach-listener
         (wayland-wl-window-cursor-surface *wayland-window*)
         (list (cffi:callback surface-enter) (cffi:callback surface-leave)
               (cffi:callback preferred-buffer-scale)
               (cffi:callback preferred-buffer-transform))))
      (cffi:with-foreign-slots
          ((width height hotspot-x hotspot-y) image (:struct cursor-image))
        (wl-request (wayland-wl-window-pointer *wayland-window*) 0 nil
                 (list (cons :uint32 (wayland-wl-window-cursor-serial *wayland-window*))
                       (cons :pointer (wayland-wl-window-cursor-surface *wayland-window*))
                       (cons :int32 hotspot-x) (cons :int32 hotspot-y)))
        (wl-request (wayland-wl-window-cursor-surface *wayland-window*) 1 nil
                 (list (cons :pointer
                             (cffi:foreign-funcall
                              "wl_cursor_image_get_buffer"
                              :pointer image :pointer))
                       (cons :int32 0) (cons :int32 0)))
        (wl-request (wayland-wl-window-cursor-surface *wayland-window*) 2 nil
                 (list (cons :int32 0) (cons :int32 0)
                       (cons :int32 width) (cons :int32 height)))
        (wl-request (wayland-wl-window-cursor-surface *wayland-window*) 6 nil nil))
      t)))

(fn (wayland-update-cursor symbol) ()
  "Select the native cursor for the current pointer target."
  (when (and (wayland-wl-window-pointer *wayland-window*)
             (wayland-wl-window-cursor-serial *wayland-window*))
    (let ((kind (if *active-backend*
                    (backend-cursor
                     *active-backend* (wayland-wl-window-x *wayland-window*) (wayland-wl-window-y *wayland-window*))

                    ;; else
                    :default)))
      (unless (eq kind (wayland-wl-window-cursor-kind *wayland-window*))
        (when (cond ((wayland-wl-window-cursor-device *wayland-window*)
                     (wl-request
                      (wayland-wl-window-cursor-device *wayland-window*) 1 nil
                      (list (cons :uint32 (wayland-wl-window-cursor-serial *wayland-window*))
                            (cons :uint32 (wayland-cursor-shape kind))))
                     t)
                    (t (wayland-set-themed-cursor kind)))
          (setf (wayland-wl-window-cursor-kind *wayland-window*) kind))))))

(fn (wayland-create-cursor-device symbol) ()
  "Create cursor-shape support for the active pointer when the protocol is available."
  (when (and (wayland-wl-window-cursor-manager *wayland-window*)
             (wayland-wl-window-pointer *wayland-window*)
             (null (wayland-wl-window-cursor-device *wayland-window*)))
    (setf (wayland-wl-window-cursor-device *wayland-window*)
          (wl-request (wayland-wl-window-cursor-manager *wayland-window*) 1
                   "wp_cursor_shape_device_v1"
                   (list (cons :pointer (cffi:null-pointer))
                         (cons :pointer (wayland-wl-window-pointer *wayland-window*))))
          (wayland-wl-window-cursor-kind *wayland-window*) nil)
    (wayland-update-cursor)))

(fn (wayland-cancel-pointer (values)) ((window wayland-wl-window))
  "Cancel active pointer input and clear WINDOW's pressed-button state."
  (setf (wayland-wl-window-buttons window) 0)
  (push (event-make :kind :cancel :buttons 0) (wayland-wl-window-events window))
  (values))

(wayland-callback pointer-enter
          ((serial :uint32) (surface :pointer) (x :int32) (y :int32))
          (declare (ignore surface))
          (setf (wayland-wl-window-buttons *wayland-window*) 0
                (wayland-wl-window-cursor-serial *wayland-window*) serial
                (wayland-wl-window-cursor-kind *wayland-window*) nil
                (wayland-wl-window-x *wayland-window*) (/ x 256.0f0)
                (wayland-wl-window-y *wayland-window*) (/ y 256.0f0))
          (wayland-queue-input :move :buttons 0
                       :x (wayland-wl-window-x *wayland-window*) :y (wayland-wl-window-y *wayland-window*))
          (wayland-update-cursor))

(wayland-callback pointer-leave ((serial :uint32) (surface :pointer))
          (declare (ignore serial surface))
          (wayland-cancel-pointer *wayland-window*)
          (setf (wayland-wl-window-cursor-serial *wayland-window*) nil
                (wayland-wl-window-cursor-kind *wayland-window*) nil
                (wayland-wl-window-x *wayland-window*) -1 (wayland-wl-window-y *wayland-window*) -1)
          (wayland-queue-input :move :buttons 0 :x -1 :y -1))

(wayland-callback pointer-motion ((time :uint32) (x :int32) (y :int32))
          (declare (ignore time))
          (setf (wayland-wl-window-x *wayland-window*) (/ x 256.0f0)
                (wayland-wl-window-y *wayland-window*) (/ y 256.0f0))
          (wayland-queue-input :move :buttons (wayland-wl-window-buttons *wayland-window*)
                       :x (wayland-wl-window-x *wayland-window*) :y (wayland-wl-window-y *wayland-window*))
          (wayland-update-cursor))

(wayland-callback pointer-button
          ((serial :uint32) (time :uint32) (button :uint32) (state :uint32))
          (declare (ignore time))
          (setf (wayland-wl-window-clipboard-serial *wayland-window*) serial)
          (when (member button '(#x110 #x111))
            (let ((bit (if (= button #x111) 2 1)))
              (setf (wayland-wl-window-buttons *wayland-window*)
                    (if (zerop state) (logandc2 (wayland-wl-window-buttons *wayland-window*)
                                                bit)

                        ;; else
                        (logior (wayland-wl-window-buttons *wayland-window*) bit))))
            (wayland-queue-input (if (zerop state) :release :press)
                         :button (if (= button #x111) :secondary :primary)
                         :buttons (wayland-wl-window-buttons *wayland-window*)
                         :x (wayland-wl-window-x *wayland-window*) :y (wayland-wl-window-y
                                                       *wayland-window*))))

(wayland-callback pointer-axis ((time :uint32) (axis :uint32) (value :int32))
          (declare (ignore time))
          (when (zerop axis)
            (wayland-queue-input :scroll :x (wayland-wl-window-x *wayland-window*)
                         :y (wayland-wl-window-y *wayland-window*) :value (/ value 256.0f0))))

(fn (wayland-stop-key-repeat (values)) ((window wayland-wl-window))
  "Clear WINDOW's repeating key and repeat deadline."
  (setf (wayland-wl-window-repeat-code window) nil
        (wayland-wl-window-repeat-at window) nil)
  (values))

(fn (wayland-start-key-repeat (or null real)) ((code integer)
                                       &optional ((now real)
                                                  (get-internal-real-time)))
  "Schedule key repeat for CODE using the compositor's rate and delay."
  (when (and (plusp (wayland-wl-window-repeat-rate *wayland-window*))
             (wayland-wl-window-keymap *wayland-window*)
             (plusp (cffi:foreign-funcall
                     "xkb_keymap_key_repeats"
                     :pointer (wayland-wl-window-keymap *wayland-window*)
                     :uint (+ code 8) :int)))
    (setf (wayland-wl-window-repeat-code *wayland-window*) code
          (wayland-wl-window-repeat-at *wayland-window*)
          (+ now (* (/ internal-time-units-per-second 1000)
                    (wayland-wl-window-repeat-delay *wayland-window*))))))

(fn (wayland-release-keymap (values)) ((window wayland-wl-window))
  "Release WINDOW's XKB state, keymap, and context."
  (wayland-stop-key-repeat window)
  (when (wayland-wl-window-key-state window)
    (cffi:foreign-funcall "xkb_state_unref"
                          :pointer (wayland-wl-window-key-state window) :void)
    (setf (wayland-wl-window-key-state window) nil))
  (when (wayland-wl-window-keymap window)
    (cffi:foreign-funcall "xkb_keymap_unref"
                          :pointer (wayland-wl-window-keymap window) :void)
    (setf (wayland-wl-window-keymap window) nil))
  (values))

(wayland-callback keyboard-map ((format :uint32) (fd :int32) (size :uint32))
          (unwind-protect
               (when (and (= format 1) (< 0 size (* 16 1024 1024)))
                 (cffi:with-foreign-object (text :char (1+ size))
                   (loop :with offset := 0
                         :for count :=
                         (when (< offset size)
                           (cffi:foreign-funcall
                            "read" :int fd
                            :pointer (cffi:inc-pointer text offset)
                            :size (- size offset) :long))
                         :while (< offset size)
                         :do (when (<= count 0) (return))
                         (incf offset count)
                         :finally
                         (setf (cffi:mem-aref text :char size) 0)
                         (wayland-release-keymap *wayland-window*)
                         (let ((keymap
                                (cffi:foreign-funcall
                                 "xkb_keymap_new_from_string"
                                 :pointer (wayland-wl-window-xkb-context *wayland-window*)
                                 :pointer text :uint 1 :uint 0 :pointer)))
                           (unless (cffi:null-pointer-p keymap)
                             (setf (wayland-wl-window-keymap *wayland-window*) keymap
                                   (wayland-wl-window-key-state *wayland-window*)
                                   (cffi:foreign-funcall "xkb_state_new"
                                                         :pointer keymap
                                                         :pointer)))))))
            (cffi:foreign-funcall "close" :int fd :int)))

(wayland-callback keyboard-enter
          ((serial :uint32) (surface :pointer) (keys :pointer))
          (declare (ignore serial surface keys))
          (wayland-stop-key-repeat *wayland-window*))
(wayland-callback keyboard-leave ((serial :uint32) (surface :pointer))
          (declare (ignore serial surface))
          (wayland-stop-key-repeat *wayland-window*)
          (wayland-cancel-pointer *wayland-window*))

(fn (wayland-modifier-active-p boolean) (state (name string))
  "Test whether a named XKB modifier is active in STATE."
  (plusp (cffi:foreign-funcall
          "xkb_state_mod_name_is_active" :pointer state
          :string name :uint 8 :int)))

(fn (wayland-editor-command symbol) (state (symbol integer) context)
  "Resolve a modified key symbol to the platform's editor command."
  (when (and context (backend-text-input-p context))
    (cffi:with-foreign-object (name :char 64)
      (let ((length (cffi:foreign-funcall
                     "xkb_keysym_get_name" :uint symbol
                     :pointer name :size 64 :int)))
        (when (< 0 length 64)
          (readline-key
           (cffi:foreign-string-to-lisp name :count length)
           :control (wayland-modifier-active-p state "Control")
           :alt (wayland-modifier-active-p state "Mod1")
           :shift (wayland-modifier-active-p state "Shift")))))))

(fn (wayland-emit-key-text (values)) ((state cffi:foreign-pointer) (key integer))
  "Queue the UTF-8 text produced by the current XKB state."
  (cffi:with-foreign-object (text :char 64)
    (let ((length (cffi:foreign-funcall "xkb_state_key_get_utf8"
                                     :pointer state :uint key
                                     :pointer text :size 64 :int)))
      (when (< 0 length 64)
        (wayland-queue-input :text :value
                     (cffi:foreign-string-to-lisp text :count length
                                                 :encoding :utf-8)))))
  (values))

(fn (wayland-emit-key-input (values)) ((code integer))
  "Translate CODE through the active XKB state and enqueue keyboard or text input."
  (when (wayland-wl-window-key-state *wayland-window*)

    ;; Predict focus from queued pointer input before interpreting XKB keys.
    (let* ((context
            (when (and *active-backend* *active-backend*)
              (backend-pending-input
               *active-backend* (wayland-wl-window-events *wayland-window*)
               (wayland-wl-window-width *wayland-window*) (wayland-wl-window-height *wayland-window*))))
           (state (wayland-wl-window-key-state *wayland-window*))
           (*event-modifiers*
            (modifier-mask (wayland-modifier-active-p state "Shift")
                           (wayland-modifier-active-p state "Control")
                           (wayland-modifier-active-p state "Mod1")
                           (wayland-modifier-active-p state "Mod4")))
           (key (+ code 8))
           (symbol (cffi:foreign-funcall "xkb_state_key_get_one_sym"
                                         :pointer state :uint key :uint))
           (shortcut (modified-character-key
                      (if (<= 32 symbol 126) (string (code-char symbol)) "")
                      *event-modifiers*))
           (editor (wayland-editor-command state symbol context))
           (command
            (cdr (assoc symbol
                        '((#xff51 . lui.key:left) (#xff53 . lui.key:right)
                          (#xff52 . lui.key:up) (#xff54 . lui.key:down)
                          (#xff50 . lui.key:home) (#xff57 . lui.key:end)
                          (#xff08 . lui.key:backspace) (#xffff .
                                                        lui.key:delete)
                          (#xff1b . lui.key:escape)
                          (#xff67 . lui.key:kb-menu)
                          (#xffc7 . lui.key:f10))))))

      ;; Shared editor commands and activation take precedence over text.
      (cond ((and (member symbol '(#x63 #x43 #x76 #x56))
                  (wayland-modifier-active-p state "Control")
                  (not (wayland-modifier-active-p state "Mod1")))
             (wayland-queue-input :key :key (if (member symbol '(#x63 #x43))
                                       lui.key:copy lui.key:paste)))
            (editor (wayland-queue-input :key :key editor))
            (shortcut (wayland-queue-input :key :key shortcut))
            ((member symbol '(#xff09 #xfe20))
             (wayland-queue-input :tab :key
                          (when (or (= symbol #xfe20)
                                    (wayland-modifier-active-p state "Shift"))
                            lui.key:backward)))
            ((and (= symbol 32) context
                  (backend-activation-p context))
             (wayland-queue-input :activate))
            ((= symbol #xff0d) (wayland-queue-input :activate :key lui.key:enter))
            (command (wayland-queue-input :key :key command))
            (t

             ;; Only the remaining keys use XKB's UTF-8 text conversion.
             (wayland-emit-key-text state key)))))
  (values))

(wayland-callback keyboard-key
          ((serial :uint32) (time :uint32) (code :uint32) (pressed :uint32))
          (declare (ignore time))
          (setf (wayland-wl-window-clipboard-serial *wayland-window*) serial)
          (case pressed
            (0
             (when (eql code (wayland-wl-window-repeat-code *wayland-window*))
               (wayland-stop-key-repeat *wayland-window*)))
            (1
             (wayland-emit-key-input code)
             (wayland-start-key-repeat code)) (otherwise nil)))

(wayland-callback keyboard-repeat-info ((rate :int32) (delay :int32))
          (setf (wayland-wl-window-repeat-rate *wayland-window*) (max 0 rate)
                (wayland-wl-window-repeat-delay *wayland-window*) (max 0 delay))
          (let ((code (wayland-wl-window-repeat-code *wayland-window*)))
            (wayland-stop-key-repeat *wayland-window*)
            (when code (wayland-start-key-repeat code))))

(fn (wayland-repeat-input (or null real)) (&optional ((now real)
                                              (get-internal-real-time)))
  "Emit a due repeated key and advance its repeat deadline."
  (when (and (wayland-wl-window-repeat-code *wayland-window*)
             (wayland-wl-window-repeat-at *wayland-window*)
             (plusp (wayland-wl-window-repeat-rate *wayland-window*)))
    (let ((interval (/ internal-time-units-per-second
                       (wayland-wl-window-repeat-rate *wayland-window*))))
      ;; Bound catch-up after a stalled frame so one held key cannot flood UI.
      (loop :repeat 8
            :while (<= (wayland-wl-window-repeat-at *wayland-window*) now)
            :do (wayland-emit-key-input (wayland-wl-window-repeat-code *wayland-window*))
            (incf (wayland-wl-window-repeat-at *wayland-window*) interval))
      (when (<= (wayland-wl-window-repeat-at *wayland-window*) now)
        (setf (wayland-wl-window-repeat-at *wayland-window*) (+ now interval))))))

(wayland-callback keyboard-modifiers
          ((serial :uint32) (depressed :uint32) (latched :uint32)
           (locked :uint32) (group :uint32))
          (declare (ignore serial))
          (when (wayland-wl-window-key-state *wayland-window*)
            (cffi:foreign-funcall "xkb_state_update_mask"
                                  :pointer (wayland-wl-window-key-state *wayland-window*)
                                  :uint depressed :uint latched :uint locked
                                  :uint 0 :uint 0 :uint group :uint)))

(wayland-callback seat-name ((name :string))
          (declare (ignore name)))

(fn (wayland-release-keyboard (values)) ((window wayland-wl-window))
  "Stop repetition and release the window's keyboard and keymap resources."
  (wayland-release-keymap window)
  (when (wayland-wl-window-keyboard window)
    (wayland-cancel-pointer window)
    (if (>= (wayland-wl-window-seat-version window) 3)
        (wl-request (wayland-wl-window-keyboard window) 0 nil nil nil t)
        ;; else
        (wl-destroy-proxy (wayland-wl-window-keyboard window)))
    (setf (wayland-wl-window-keyboard window) nil))
  (values))

(wayland-callback seat-capabilities ((capabilities :uint32))
          (when (and (not (logtest capabilities 1))
                     (or (wayland-wl-window-pointer *wayland-window*)
                         (plusp (wayland-wl-window-buttons *wayland-window*))))
            (wayland-cancel-pointer *wayland-window*))
          (unless (logtest capabilities 1)
            (when (wayland-wl-window-cursor-device *wayland-window*)
              (wl-request (wayland-wl-window-cursor-device *wayland-window*) 0 nil nil nil t)
              (setf (wayland-wl-window-cursor-device *wayland-window*) nil))
            (when (wayland-wl-window-pointer *wayland-window*)
              (if (>= (wayland-wl-window-seat-version *wayland-window*) 3)
                  (wl-request (wayland-wl-window-pointer *wayland-window*) 1 nil nil nil t)
                  ;; else
                  (wl-destroy-proxy (wayland-wl-window-pointer *wayland-window*)))
              (setf (wayland-wl-window-pointer *wayland-window*) nil))
            (setf (wayland-wl-window-cursor-serial *wayland-window*) nil
                  (wayland-wl-window-cursor-kind *wayland-window*) nil))
          (unless (logtest capabilities 2) (wayland-release-keyboard *wayland-window*))
          (when (and (logtest capabilities 1) (null (wayland-wl-window-pointer
                                                     *wayland-window*)))
            (let ((pointer
                   (wl-request proxy 0 "wl_pointer"
                            (list (cons :pointer (cffi:null-pointer)))
                            (wayland-wl-window-seat-version *wayland-window*))))
              (setf (wayland-wl-window-pointer *wayland-window*) pointer)
              (wayland-attach-listener
               pointer (list (cffi:callback pointer-enter)
                             (cffi:callback pointer-leave)
                             (cffi:callback pointer-motion)
                             (cffi:callback pointer-button)
                             (cffi:callback pointer-axis)))
              (wayland-create-cursor-device)))
          (when (and (logtest capabilities 2) (null (wayland-wl-window-keyboard
                                                     *wayland-window*)))
            (let ((keyboard
                   (wl-request proxy 1 "wl_keyboard"
                            (list (cons :pointer (cffi:null-pointer)))
                            (wayland-wl-window-seat-version *wayland-window*))))
              (setf (wayland-wl-window-keyboard *wayland-window*) keyboard)
              (wayland-attach-listener
               keyboard (list (cffi:callback keyboard-map)
                              (cffi:callback keyboard-enter)
                              (cffi:callback keyboard-leave)
                              (cffi:callback keyboard-key)
                              (cffi:callback keyboard-modifiers)
                              (cffi:callback keyboard-repeat-info))))))

(wayland-callback shell-ping ((serial :uint32))
          (wl-request proxy 3 nil (list (cons :uint32 serial))))

(fn (wayland-ime-reset (values)) ((ime wayland-ime))
  "Reset double-buffered text events after DONE or focus loss."
  (setf (wayland-ime-preedit ime) "" (wayland-ime-commit ime) nil
        (wayland-ime-cursor ime) 0 (wayland-ime-anchor ime) 0
        (wayland-ime-before ime) 0 (wayland-ime-after ime) 0)
  (values))

(fn (wayland-ime-event (values))
    ((source text-input) (phase symbol) (text string) (start integer)
     (end integer) (cursor integer) (anchor integer) (visible boolean))
  "Queue a typed composition update bound to the originating editor lifetime."
  (wayland-queue-input :composition :id (text-input-id source)
    :value (text-composition-make
            :source source :phase phase :text text :start start :end end
            :cursor cursor :anchor anchor :cursor-visible-p visible))
  (values))

(fn (wayland-ime-apply (values)) ((ime wayland-ime) (serial integer))
  "Apply a compositor transaction in delete, commit, then preedit order."
  (let* ((known (gethash serial (wayland-ime-sources ime)))
         (source (wayland-ime-source ime)))
    (setf (wayland-ime-sync-p ime) (= serial (wayland-ime-serial ime)))
    (unwind-protect
         (when (and known source
                    (eq (text-input-token known) (text-input-token source)))
           (let* ((text (text-input-text source))
                  (left (min (text-input-cursor source) (text-input-anchor source)))
                  (right (max (text-input-cursor source) (text-input-anchor source)))
                  (start (text-encoding-index text
                           (- (text-encoding-offset text left :utf-8)
                              (wayland-ime-before ime)) :utf-8))
                  (end (text-encoding-index text
                         (+ (text-encoding-offset text right :utf-8)
                            (wayland-ime-after ime)) :utf-8))
                  (commit (wayland-ime-commit ime)))
             ;; Reject malformed byte counts rather than splitting a character.
             (when (and start end)
               (when (or commit (plusp (wayland-ime-before ime))
                         (plusp (wayland-ime-after ime)))
                 ;; A deletion without COMMIT preserves the selected text and
                 ;; its direction; an explicit empty commit deletes it.
                 (let* ((replacement (or commit (subseq text left right)))
                        (cursor (if commit (length commit)
                                    (- (text-input-cursor source) left)))
                        (anchor (if commit (length commit)
                                    (- (text-input-anchor source) left))))
                   (wayland-ime-event source :commit replacement start end
                                      cursor anchor t)
                   (setf source (text-input-replace source start end replacement)
                         (text-input-cursor source) (+ start cursor)
                         (text-input-anchor source) (+ start anchor)
                         (wayland-ime-source ime) source
                         left (min (text-input-cursor source)
                                   (text-input-anchor source))
                         right (max (text-input-cursor source)
                                    (text-input-anchor source)))))
               (let* ((preedit (wayland-ime-preedit ime))
                      (hidden (and (= -1 (wayland-ime-cursor ime))
                                   (= -1 (wayland-ime-anchor ime))))
                      (cursor (if hidden 0 (text-encoding-index preedit
                                             (wayland-ime-cursor ime) :utf-8)))
                      (anchor (if hidden 0 (text-encoding-index preedit
                                             (wayland-ime-anchor ime) :utf-8))))
                 (when (and cursor anchor)
                   (wayland-ime-event source
                     (if (zerop (length preedit)) :cancel :preedit)
                     preedit left right cursor anchor (not hidden)))))))
      (wayland-ime-reset ime)
      ;; Wayland events are ordered. Older acknowledged snapshots are no
      ;; longer needed; retain newer requests until the compositor catches up.
      (maphash (lambda (request source)
                 (declare (ignore source))
                 (when (< 0 (ldb (byte 32 0) (- serial request)) #x80000000)
                   (remhash request (wayland-ime-sources ime))))
               (wayland-ime-sources ime))))
  (values))

(wayland-callback wayland-text-enter ((surface :pointer))
  (when (cffi:pointer-eq surface (wayland-wl-window-surface *wayland-window*))
    (setf (wayland-ime-entered-p (wayland-wl-window-ime *wayland-window*)) t)))

(wayland-callback wayland-text-leave ((surface :pointer))
  (declare (ignore surface))
  (let* ((ime (wayland-wl-window-ime *wayland-window*))
         (source (wayland-ime-source ime)))
    (when source
      (wayland-ime-event source :cancel "" 0 0 0 0 t))
    (setf (wayland-ime-entered-p ime) nil
          (wayland-ime-source ime) nil (wayland-ime-sent ime) nil)
    (wayland-ime-reset ime)))

(wayland-callback wayland-text-preedit
    ((text :string) (cursor :int32) (anchor :int32))
  (let ((ime (wayland-wl-window-ime *wayland-window*)))
    (setf (wayland-ime-preedit ime) (or text "")
          (wayland-ime-cursor ime) cursor (wayland-ime-anchor ime) anchor)))

(wayland-callback wayland-text-commit ((text :string))
  (setf (wayland-ime-commit (wayland-wl-window-ime *wayland-window*))
        (or text "")))

(wayland-callback wayland-text-delete ((before :uint32) (after :uint32))
  (let ((ime (wayland-wl-window-ime *wayland-window*)))
    (setf (wayland-ime-before ime) before (wayland-ime-after ime) after)))

(wayland-callback wayland-text-done ((serial :uint32))
  (wayland-ime-apply (wayland-wl-window-ime *wayland-window*) serial))

(fn (wayland-create-text-input (values)) ((window wayland-wl-window))
  "Bind the optional input method protocol after registry discovery."
  (let ((ime (wayland-wl-window-ime window)))
    (when (and (wayland-ime-manager ime) (wayland-wl-window-seat window))
      (setf (wayland-ime-input ime)
            (wl-request (wayland-ime-manager ime) 1 "zwp_text_input_v3"
              (list (cons :pointer (cffi:null-pointer))
                    (cons :pointer (wayland-wl-window-seat window)))))
      (wayland-attach-listener (wayland-ime-input ime)
        (list (cffi:callback wayland-text-enter)
              (cffi:callback wayland-text-leave)
              (cffi:callback wayland-text-preedit)
              (cffi:callback wayland-text-commit)
              (cffi:callback wayland-text-delete)
              (cffi:callback wayland-text-done)))))
  (values))

(fn (wayland-ime-surrounding (values string integer integer))
    ((source text-input))
  "Bound surrounding UTF-8 text to the protocol limit without splitting characters."
  (let* ((text (text-input-text source))
         (left (min (text-input-cursor source) (text-input-anchor source)))
         (right (max (text-input-cursor source) (text-input-anchor source)))
         (start left)
         (end right)
         (size (text-encoding-offset (subseq text left right) (- right left) :utf-8)))
    (when (or (text-input-password-p source) (> size 3990))
      (return-from wayland-ime-surrounding (values "" 0 0)))
    (loop :while (and (> start 0) (< size 1990)) :do
      (decf start)
      (incf size (text-encoding-offset (string (char text start)) 1 :utf-8)))
    (loop :while (and (< end (length text)) (< size 3990)) :do
      (incf size (text-encoding-offset (string (char text end)) 1 :utf-8))
      (incf end))
    (let ((slice (subseq text start end)))
      (values slice
              (text-encoding-offset slice (- (text-input-cursor source) start) :utf-8)
              (text-encoding-offset slice (- (text-input-anchor source) start) :utf-8)))))

(fn (wayland-ime-send-state (values))
    ((ime wayland-ime) (source text-input) (cause integer))
  "Publish surrounding text, privacy hints and candidate-window geometry."
  (multiple-value-bind (text cursor anchor) (wayland-ime-surrounding source)
    (wl-request (wayland-ime-input ime) 3 nil
      (list (cons :string text) (cons :int32 cursor) (cons :int32 anchor))))
  (wl-request (wayland-ime-input ime) 4 nil (list (cons :uint32 cause)))
  (wl-request (wayland-ime-input ime) 5 nil
    (list (cons :uint32 (if (text-input-password-p source) #xc0 0))
          (cons :uint32 (if (text-input-password-p source) 8 0))))
  (let ((caret (text-input-caret source)))
    (wl-request (wayland-ime-input ime) 6 nil
      (list (cons :int32 (floor (box-x caret)))
            (cons :int32 (floor (box-y caret)))
            (cons :int32 (ceiling (box-width caret)))
            (cons :int32 (ceiling (box-height caret))))))
  (values))

(fn (wayland-ime-same-document-p boolean)
    ((a (or null text-input)) (b (or null text-input)))
  "Distinguish native edits already predicted locally from application changes."
  (and a b (eq (text-input-token a) (text-input-token b))
       (string= (text-input-text a) (text-input-text b))
       (= (text-input-cursor a) (text-input-cursor b))
       (= (text-input-anchor a) (text-input-anchor b))))

(fn (wayland-sync-text-input (values))
    ((window wayland-wl-window) (context backend))
  "Synchronize the focused editor without changing raw-backend input defaults."
  (let* ((ime (wayland-wl-window-ime window))
         (source (when (wayland-ime-entered-p ime) (backend-text-input context)))
         (old (wayland-ime-sent ime)))
    (when (and (wayland-ime-input ime)
               (or (null old) (null source)
                   (not (equalp old source)))
               (or (null source) (wayland-ime-sync-p ime)))
      (when (or (null old) (null source)
                (not (eq (text-input-token old) (text-input-token source))))
        (when old (wl-request (wayland-ime-input ime) 2 nil nil))
        (when source (wl-request (wayland-ime-input ime) 1 nil nil))
        (wayland-ime-reset ime))
      (let ((predicted (wayland-ime-same-document-p
                        source (wayland-ime-source ime))))
        (unless predicted (clrhash (wayland-ime-sources ime)))
        (when source (wayland-ime-send-state ime source (if predicted 0 1))))
      (when (or old source)
        (wl-request (wayland-ime-input ime) 7 nil nil)
        (setf (wayland-ime-serial ime)
              (ldb (byte 32 0) (1+ (wayland-ime-serial ime))))
        (setf (gethash (wayland-ime-serial ime) (wayland-ime-sources ime)) source))
      (setf (wayland-ime-source ime) source (wayland-ime-sent ime) source)))
  (values))

(wayland-callback registry-global
          ((name :uint32) (interface-name :string) (version :uint32))
          (when (member interface-name
                        '("wl_compositor" "xdg_wm_base" "wl_seat" "wl_shm"
                          "zwp_text_input_manager_v3"
                          "wl_data_device_manager"
                          "zxdg_decoration_manager_v1" "wp_viewporter"
                          "wp_fractional_scale_manager_v1"
                          "wp_cursor_shape_manager_v1")
                        :test #'string=)
            (let* ((version
                    (min version
                         (cond ((string= interface-name "wl_compositor") 6)
                               ((string= interface-name "wl_seat") 4)
                               (t 1))))
                   (object
                    (wl-request proxy 0 interface-name
                             (list (cons :uint32 name)
                                   (cons :string interface-name)
                                   (cons :uint32 version)
                                   (cons :pointer (cffi:null-pointer)))
                             version)))
              (cond ((string= interface-name "wl_compositor")
                     (setf (wayland-wl-window-compositor *wayland-window*) object
                           (wayland-wl-window-compositor-version *wayland-window*) version))
                    ((string= interface-name "zwp_text_input_manager_v3")
                     (setf (wayland-ime-manager
                            (wayland-wl-window-ime *wayland-window*)) object))
                    ((string= interface-name "wl_data_device_manager")
                     (setf (wayland-wl-window-clipboard-manager *wayland-window*) object))
                    ((string= interface-name "wl_shm")
                     (setf (wayland-wl-window-shm *wayland-window*) object))
                    ((string= interface-name "wp_cursor_shape_manager_v1")
                     (setf (wayland-wl-window-cursor-manager *wayland-window*) object)
                     (wayland-create-cursor-device))
                    ((string= interface-name "wp_viewporter")
                     (setf (wayland-wl-window-viewporter *wayland-window*) object))
                    ((string= interface-name "wp_fractional_scale_manager_v1")
                     (setf (wayland-wl-window-fractional-manager *wayland-window*) object))
                    ((string= interface-name "zxdg_decoration_manager_v1")
                     (setf (wayland-wl-window-decoration-manager *wayland-window*) object))
                    ((string= interface-name "xdg_wm_base")
                     (setf (wayland-wl-window-shell *wayland-window*) object)
                     (wayland-attach-listener object (list (cffi:callback
                                                    shell-ping))))
                    (t
                     (setf (wayland-wl-window-seat *wayland-window*) object
                           (wayland-wl-window-seat-version *wayland-window*) version)
                     (wayland-attach-listener
                      object (list (cffi:callback seat-capabilities)
                                   (cffi:callback seat-name))))))))

(wayland-callback registry-remove ((name :uint32))
          (declare (ignore name)))

(wayland-callback surface-enter ((output :pointer))
          (declare (ignore output)))

(wayland-callback surface-leave ((output :pointer))
          (declare (ignore output)))

(wayland-callback preferred-buffer-scale ((scale :int32))
          (when (and (plusp scale)
                     (or (null (wayland-wl-window-surface *wayland-window*))
                         (cffi:pointer-eq proxy (wayland-wl-window-surface
                                                 *wayland-window*))))
            (setf (wayland-wl-window-buffer-scale *wayland-window*) scale)))

(wayland-callback preferred-buffer-transform ((transform :uint32))
          ;; Upright buffers remain valid; the compositor handles output transforms.
          (declare (ignore transform)))

(wayland-callback fractional-preferred-scale ((scale :uint32))
          (when (plusp scale) (setf (wayland-wl-window-scale120 *wayland-window*) scale)))

(fn (wayland-create-scaling (values)) ((window wayland-wl-window))
  "Create optional viewport and fractional-scale protocol objects for WINDOW."
  (wayland-attach-listener
   (wayland-wl-window-surface window)
   (list (cffi:callback surface-enter) (cffi:callback surface-leave)
         (cffi:callback preferred-buffer-scale)
         (cffi:callback preferred-buffer-transform)))
  (when (and (wayland-wl-window-viewporter window)
             (wayland-wl-window-fractional-manager window))
    (setf (wayland-wl-window-viewport window)
          (wl-request (wayland-wl-window-viewporter window) 1 "wp_viewport"
                   (list (cons :pointer (cffi:null-pointer))
                         (cons :pointer (wayland-wl-window-surface window))))
          (wayland-wl-window-fractional-object window)
          (wl-request (wayland-wl-window-fractional-manager window) 1
                   "wp_fractional_scale_v1"
                   (list (cons :pointer (cffi:null-pointer))
                         (cons :pointer (wayland-wl-window-surface window)))))
    (wayland-attach-listener (wayland-wl-window-fractional-object window)
                     (list (cffi:callback fractional-preferred-scale))))
  (values))

(fn (wayland-surface-scale real) ((window wayland-wl-window))
  "Return WINDOW's effective fractional or integer surface scale."
  (if (wayland-wl-window-fractional-object window)
      (/ (wayland-wl-window-scale120 window) 120)
      ;; else
      (wayland-wl-window-buffer-scale window)))

(fn (wayland-framebuffer-size (values integer integer)) ((window wayland-wl-window))
  "Return WINDOW's scaled framebuffer width and height in pixels."
  (let ((scale (wayland-surface-scale window)))
    (values (max 1 (ceiling (* (wayland-wl-window-width window) scale)))
            (max 1 (ceiling (* (wayland-wl-window-height window) scale))))))

(fn (wayland-sync-window-size (values)) ((window wayland-wl-window))
  "Apply configured logical size and scaling to the surface and EGL window."
  (let ((gl-gpu (wayland-wl-window-gpu window))
        (width (wayland-wl-window-width window))
        (height (wayland-wl-window-height window))
        (buffer-scale (if (wayland-wl-window-viewport window)
                          1
                          ;; else
                          (wayland-wl-window-buffer-scale window))))
    (when (and (>= (wayland-wl-window-compositor-version window) 3)
               (not (eql buffer-scale
                         (wayland-wl-window-applied-buffer-scale window))))
      (wl-request (wayland-wl-window-surface window) 8 nil
               (list (cons :int32 buffer-scale)))
      (setf (wayland-wl-window-applied-buffer-scale window) buffer-scale))
    (when (and (wayland-wl-window-viewport window)
               (or (/= width (wayland-wl-window-viewport-width window))
                   (/= height (wayland-wl-window-viewport-height window))))
      (wl-request (wayland-wl-window-viewport window) 2 nil
               (list (cons :int32 width) (cons :int32 height)))
      (setf (wayland-wl-window-viewport-width window) width
            (wayland-wl-window-viewport-height window) height))
    (setf (gl-gpu-logical-width gl-gpu) width (gl-gpu-logical-height gl-gpu) height)
    (multiple-value-bind (pixel-width pixel-height) (wayland-framebuffer-size window)
      (unless (and (= pixel-width (gl-gpu-width gl-gpu))
                   (= pixel-height (gl-gpu-height gl-gpu)))
        (setf (gl-gpu-width gl-gpu) pixel-width (gl-gpu-height gl-gpu) pixel-height)
        (cffi:foreign-funcall
         "wl_egl_window_resize" :pointer (wayland-wl-window-native window)
         :int pixel-width :int pixel-height :int 0 :int 0 :void))))
  (values))

(wayland-callback decoration-configure ((mode :uint32))
          ;; This pending state belongs to the next xdg_surface.configure sequence.
          (setf (wayland-wl-window-pending-decoration-mode *wayland-window*) mode))

(fn (wayland-accept-surface-configure (eql t)) ((window wayland-wl-window))
  "Apply the latest surface configuration and mark WINDOW ready to render."
  (when (wayland-wl-window-pending-decoration-mode window)
    (setf (wayland-wl-window-decoration-mode window)
          (wayland-wl-window-pending-decoration-mode window)
          (wayland-wl-window-pending-decoration-mode window) nil))
  (setf (wayland-wl-window-configured-p window) t))

(wayland-callback surface-configure ((serial :uint32))
          (wl-request proxy 4 nil (list (cons :uint32 serial)))
          (wayland-accept-surface-configure *wayland-window*))

(fn (wayland-create-decoration (or null cffi:foreign-pointer)) ((window wayland-wl-window))
  "Request server-side decorations when the compositor supports them."
  (when (wayland-wl-window-decoration-manager window)
    (setf (wayland-wl-window-decoration window)
          (wl-request (wayland-wl-window-decoration-manager window) 1
                   "zxdg_toplevel_decoration_v1"
                   (list (cons :pointer (cffi:null-pointer))
                         (cons :pointer (wayland-wl-window-toplevel window)))))
    (wayland-attach-listener (wayland-wl-window-decoration window)
                     (list (cffi:callback decoration-configure)))
    ;; Version 1 requires this before the first surface commit or buffer.
    (wl-request (wayland-wl-window-decoration window) 1 nil (list (cons :uint32 2)))))

(fn (wayland-destroy-extension (or null cffi:foreign-pointer)) (proxy)
  "Destroy a non-NIL extension proxy through its protocol destructor."
  (when proxy (wl-request proxy 0 nil nil nil t)))

(fn (wayland-release-extensions (values)) ((window wayland-wl-window))
  "Release WINDOW's optional decoration, scaling, clipboard, and cursor resources."
  (wayland-close-paste window)
  (let ((ime (wayland-wl-window-ime window)))
    (wayland-destroy-extension (wayland-ime-input ime))
    (wayland-destroy-extension (wayland-ime-manager ime))
    (setf (wayland-ime-input ime) nil (wayland-ime-manager ime) nil))
  (wayland-release-incoming-offers window nil)
  (wayland-release-clipboard-source window)
  (dolist (proxy (list (wayland-wl-window-clipboard-device window)
                       (wayland-wl-window-clipboard-manager window)))
    (when proxy (wl-destroy-proxy proxy)))
  (setf (wayland-wl-window-clipboard-device window) nil
        (wayland-wl-window-clipboard-manager window) nil
        (wayland-wl-window-clipboard-serial window) nil)
  ;; Children disappear before their xdg_toplevel/wl_surface and managers.
  (dolist (proxy (list (wayland-wl-window-cursor-surface window)
                       (wayland-wl-window-cursor-device window)
                       (wayland-wl-window-decoration window)
                       (wayland-wl-window-viewport window)
                       (wayland-wl-window-fractional-object window)))
    (wayland-destroy-extension proxy))
  (when (wayland-wl-window-cursor-theme window)
    (cffi:foreign-funcall "wl_cursor_theme_destroy"
                          :pointer (wayland-wl-window-cursor-theme window) :void))
  (setf (wayland-wl-window-cursor-surface window) nil
        (wayland-wl-window-cursor-theme window) nil
        (wayland-wl-window-cursor-device window) nil
        (wayland-wl-window-decoration window) nil
        (wayland-wl-window-viewport window) nil
        (wayland-wl-window-fractional-object window) nil)
  (dolist (proxy (list (wayland-wl-window-cursor-manager window)
                       (wayland-wl-window-decoration-manager window)
                       (wayland-wl-window-viewporter window)
                       (wayland-wl-window-fractional-manager window)))
    (wayland-destroy-extension proxy))
  (setf (wayland-wl-window-cursor-manager window) nil
        (wayland-wl-window-decoration-manager window) nil
        (wayland-wl-window-viewporter window) nil
        (wayland-wl-window-fractional-manager window) nil)
  (values))

(wayland-callback toplevel-configure
          ((width :int32) (height :int32) (states :pointer))
          (declare (ignore states))
          (when (and (plusp width) (plusp height))
            (setf (wayland-wl-window-width *wayland-window*) width
                  (wayland-wl-window-height *wayland-window*) height)))

(wayland-callback toplevel-close ()
          (setf (wayland-wl-window-quit-p *wayland-window*) t))

(fn (wayland-take-input list) ((window wayland-wl-window))
  "Keep composition transactions separate from pointer-selection mutations."
  (let* ((events (nreverse (shiftf (wayland-wl-window-events window) nil)))
         (composition (position :composition events :key #'event-kind))
         (end (if (eql composition 0)
                  (position-if (lambda (event)
                                 (not (eq :composition (event-kind event)))) events)
                  ;; else
                  composition)))
    (when end
      (setf (wayland-wl-window-events window) (reverse (nthcdr end events))
            events (subseq events 0 end)))
    events))

(fn (wait-wayland (values)) (display (context backend) events)
  "Wait for display input, key repetition, or the context's next frame deadline."
  (loop :for delay := (backend-wait context events)
        :for repeat := (wayland-wl-window-repeat-at *wayland-window*)
        :when repeat
        :do (let ((ticks (- repeat (get-internal-real-time))))
              (setf delay
                    (min delay (/ (max 0 ticks)
                                  internal-time-units-per-second))))
        :when (wayland-wl-window-paste-fd *wayland-window*)
        :do (setf delay (min delay 0.01f0))
        :do (wl-pump-display display (ceiling (* 1000 delay)))
        :until (or (wayland-wl-window-paste-fd *wayland-window*)
                   (backend-posted-events context)
                   (zerop delay) (wayland-wl-window-events *wayland-window*)
                   (wayland-wl-window-quit-p *wayland-window*)
                   (/= (wayland-wl-window-width *wayland-window*) (backend-width context))
                   (/= (wayland-wl-window-height *wayland-window*) (backend-height context))))
  (backend-limit-rate context)
  (values))

(fn (wayland-close-wayland-window (values)) (display)
  "Release the active window's graphics, input, proxies, listeners, and display."
  (when (wayland-wl-window-gpu *wayland-window*)
    (gl-close-gpu (wayland-wl-window-gpu *wayland-window*)))
  (when (wayland-wl-window-native *wayland-window*)
    (cffi:foreign-funcall "wl_egl_window_destroy"
                          :pointer (wayland-wl-window-native *wayland-window*) :void))
  (when (wayland-wl-window-font *wayland-window*)
    (font-close (wayland-wl-window-font *wayland-window*)))
  (wayland-release-keymap *wayland-window*)
  (when (wayland-wl-window-xkb-context *wayland-window*)
    (cffi:foreign-funcall "xkb_context_unref"
                          :pointer (wayland-wl-window-xkb-context *wayland-window*)
                          :void))
  (wayland-release-extensions *wayland-window*)
  (dolist (proxy (list (wayland-wl-window-keyboard *wayland-window*)
                       (wayland-wl-window-pointer *wayland-window*)
                       (wayland-wl-window-seat *wayland-window*)
                       (wayland-wl-window-shm *wayland-window*)
                       (wayland-wl-window-toplevel *wayland-window*)
                       (wayland-wl-window-xdg *wayland-window*)
                       (wayland-wl-window-surface *wayland-window*)
                       (wayland-wl-window-shell *wayland-window*)
                       (wayland-wl-window-compositor *wayland-window*)
                       (wayland-wl-window-registry *wayland-window*)))
    (when proxy (wl-destroy-proxy proxy)))
  (dolist (listener (wayland-wl-window-listeners *wayland-window*))
    (cffi:foreign-free listener))
  (wl-disconnect-display display)
  (values))

(fn (wayland-run-wayland-frames (or null backend))
    ((draw function) display interactive)
  "Render frames and process input until the active Wayland window closes."
  (let* ((gl-gpu (wayland-wl-window-gpu *wayland-window*))
         (renderer (gl-gpu-renderer gl-gpu))
         (context
          (backend-create *backend-kind* renderer :paste (when (wayland-wl-window-clipboard-device *wayland-window*)
             (let ((window *wayland-window*))
               (lambda (receive) (wayland-paste-clipboard window receive)))) :copy (when (wayland-wl-window-clipboard-device *wayland-window*)
             (let ((window *wayland-window*))
               (lambda (text) (wayland-copy-clipboard window text))))))
         (*active-backend* context))
    (loop :with events
          :do
          (wayland-poll-paste *wayland-window*)
          (wayland-sync-window-size *wayland-window*)
          (wayland-repeat-input)
          (setf events (wayland-take-input *wayland-window*))
          (backend-update context (wayland-wl-window-width *wayland-window*) (wayland-wl-window-height *wayland-window*) draw :events events)
          (wayland-sync-text-input *wayland-window* context)
          (wayland-update-cursor)
          (gl-begin-gpu-frame gl-gpu)
          (backend-draw context renderer)
          (gl-present-gpu gl-gpu (not (null (backend-max-fps *active-backend*))))
          (unless interactive (return context))
          (when (backend-close-p context (shiftf (wayland-wl-window-quit-p *wayland-window*) nil))
            (return context))
          (wait-wayland display context events))))

(fn (wayland-discover-wayland-globals (values)) (display)
  "Bind registry globals and require the compositor and desktop shell protocols."
  (setf (wayland-wl-window-xkb-context *wayland-window*)
        (cffi:foreign-funcall "xkb_context_new" :uint 0 :pointer)
        (wayland-wl-window-registry *wayland-window*)
        (wl-request display 1 "wl_registry"
                 (list (cons :pointer (cffi:null-pointer))) 1))
  (wayland-attach-listener (wayland-wl-window-registry *wayland-window*)
                   (list (cffi:callback registry-global)
                         (cffi:callback registry-remove)))
  (when (minusp (wl-roundtrip display))
    (error 'backend-error
           :backend :wayland
           :operation :run-window
           :format-control "Wayland registry roundtrip failed."))
  (wayland-create-clipboard-device *wayland-window*)
  (wayland-create-text-input *wayland-window*)
  (unless (and (wayland-wl-window-compositor *wayland-window*)
               (wayland-wl-window-shell *wayland-window*))
    (error 'backend-error
           :backend :wayland
           :operation :run-window
           :format-control "Wayland compositor requires wl_compositor and xdg_wm_base."))
  (values))

(fn (wayland-configure-wayland-surface (values)) (display title)
  "Create the desktop surface, install listeners, and wait for initial configuration."
  (setf (wayland-wl-window-surface *wayland-window*)
        (wl-request (wayland-wl-window-compositor *wayland-window*) 0 "wl_surface"
                 (list (cons :pointer (cffi:null-pointer))))
        (wayland-wl-window-xdg *wayland-window*)
        (wl-request (wayland-wl-window-shell *wayland-window*) 2 "xdg_surface"
                 (list (cons :pointer (cffi:null-pointer))
                       (cons :pointer (wayland-wl-window-surface *wayland-window*))))
        (wayland-wl-window-toplevel *wayland-window*)
        (wl-request (wayland-wl-window-xdg *wayland-window*) 1 "xdg_toplevel"
                 (list (cons :pointer (cffi:null-pointer)))))
  (wayland-attach-listener (wayland-wl-window-xdg *wayland-window*)
                   (list (cffi:callback surface-configure)))
  (wayland-attach-listener (wayland-wl-window-toplevel *wayland-window*)
                   (list (cffi:callback toplevel-configure)
                         (cffi:callback toplevel-close)))
  (wayland-create-decoration *wayland-window*)
  (wayland-create-scaling *wayland-window*)
  (wl-request (wayland-wl-window-toplevel *wayland-window*) 2 nil
           (list (cons :string title)))
  (wl-request (wayland-wl-window-toplevel *wayland-window*) 3 nil
           (list (cons :string "lui")))
  (wl-request (wayland-wl-window-surface *wayland-window*) 6 nil nil)
  (loop :until (wayland-wl-window-configured-p *wayland-window*)
        :do (when (minusp (wl-dispatch-display display))
              (error 'backend-error
                     :backend :wayland
                     :operation :run-window
                     :format-control "Wayland initial configure failed.")))
  (values))

(fn (wayland-run-window (or null backend)) ((draw function) &key title width height
                                                      (interactive t))
  "Run one Wayland application window and release its native resources on exit."
  (let* ((display (wl-connect-display (cffi:null-pointer)))
         (*wayland-window* (wayland-make-wl-window :display display
                                   :width (or width 720)
                                   :height (or height 520)))
         (*unit* 8))
    (when (cffi:null-pointer-p display)
      (error 'backend-error
             :backend :wayland
             :operation :run-window
             :format-control "Cannot connect to the Wayland display."))
    (unwind-protect
         (progn
           (wayland-discover-wayland-globals display)
           (wayland-configure-wayland-surface display title)
           (multiple-value-bind (pixel-width pixel-height)
               (wayland-framebuffer-size *wayland-window*)
             (setf (wayland-wl-window-native *wayland-window*)
                   (cffi:foreign-funcall
                    "wl_egl_window_create"
                    :pointer (wayland-wl-window-surface *wayland-window*)
                    :int pixel-width :int pixel-height :pointer)
                   (wayland-wl-window-font *wayland-window*) (font-open)
                   (wayland-wl-window-gpu *wayland-window*)
                   (gl-open-gpu display (wayland-wl-window-native *wayland-window*)
                             (wayland-wl-window-font *wayland-window*)
                             pixel-width pixel-height)))
           (wayland-run-wayland-frames draw display interactive))
      (wayland-close-wayland-window display))))

(defmethod backend-run ((name (eql :wayland)) draw
                        &key title width height (interactive t))
  "Run DRAW in a Wayland window using EGL and the shared OpenGL renderer.
TITLE, WIDTH, and HEIGHT configure the window; INTERACTIVE NIL draws one frame.
Own and release the display, protocol metadata, input devices, and GPU resources."
  (wl-call-with-interfaces
   (lambda ()
     (wayland-run-window draw :title title :width width :height height
                 :interactive interactive))))

(pushnew :wayland *backend-names*)
