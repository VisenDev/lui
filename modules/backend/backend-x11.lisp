(in-package #:lui.backend)

(cffi:define-foreign-library x11-xlib (:unix (:or "libX11.so.6" "libX11.so")))

(cffi:use-foreign-library x11-xlib)

(cffi:define-foreign-library x11-xcursor
    (:unix (:or "libXcursor.so.1" "libXcursor.so")))
(handler-case (cffi:use-foreign-library x11-xcursor)
  (cffi:load-foreign-library-error () nil))

(defmacro x11-binding (name result &rest args)
  "Declare an Xlib or GLX foreign function with its Lisp name and ABI types."
  `(cffi:defcfun ,name ,result ,@args))

(x11-binding ("XOpenDisplay" open-display) :pointer (name :pointer))

(x11-binding ("XCloseDisplay" close-display) :int (display :pointer))

(x11-binding ("XDefaultScreen" default-screen) :int (display :pointer))

(x11-binding ("XRootWindow" root-window) :ulong (display :pointer) (screen :int))

(cffi:defcstruct visual-info
    (visual :pointer) (visual-id :ulong) (screen :int) (depth :int)
    (class :int) (red :ulong) (green :ulong) (blue :ulong)
    (map-size :int) (bits :int))

(cffi:defcstruct window-attributes
    (background-pixmap :ulong) (background :ulong) (border-pixmap :ulong)
    (border :ulong) (bit-gravity :int) (win-gravity :int) (backing-store :int)
    (backing-planes :ulong) (backing-pixel :ulong) (save-under :int)
    (event-mask :long) (propagate :long) (override :int) (colormap :ulong)
    (cursor :ulong))

(x11-binding ("glXChooseVisual" choose-visual) :pointer
         (display :pointer) (screen :int) (attributes :pointer))
(x11-binding ("glXCreateContext" %create-glx) :pointer
         (display :pointer) (visual :pointer) (share :pointer) (direct :int))
(x11-binding ("glXMakeCurrent" %make-current) :int
         (display :pointer) (window :ulong) (context :pointer))
(x11-binding ("glXSwapBuffers" swap-buffers) :void
         (display :pointer) (window :ulong))
(x11-binding ("glXDestroyContext" destroy-glx) :void
         (display :pointer) (context :pointer))
(x11-binding ("XCreateColormap" create-colormap) :ulong
         (display :pointer) (window :ulong) (visual :pointer) (alloc :int))
(x11-binding ("XFreeColormap" free-colormap) :int
         (display :pointer) (colormap :ulong))
(x11-binding ("XCreateWindow" create-window) :ulong
         (display :pointer) (parent :ulong) (x :int) (y :int)
         (width :uint) (height :uint) (border :uint) (depth :int) (class
                                                                   :uint)
         (visual :pointer) (mask :ulong) (attributes :pointer))

(x11-binding ("XDestroyWindow" destroy-window)
         :int
         (display :pointer)
         (window :ulong))

(x11-binding ("XStoreName" store-name)
         :int
         (display :pointer)
         (window :ulong)
         (name :string))

(x11-binding ("XSelectInput" select-input)
         :int
         (display :pointer)
         (window :ulong)
         (mask :long))

(x11-binding ("XMapWindow" map-window) :int (display :pointer) (window :ulong))

(x11-binding ("XPending" pending) :int (display :pointer))

(x11-binding ("XNextEvent" next-event) :int (display :pointer) (event :pointer))

(x11-binding ("XFlush" flush-display) :int (display :pointer))

(x11-binding ("XSync" sync-display) :int (display :pointer) (discard :int))

(x11-binding ("XInternAtom" intern-atom)
         :ulong
         (display :pointer)
         (name :string)
         (only :int))

(x11-binding ("XSetWMProtocols" set-protocols)
         :int
         (display :pointer)
         (window :ulong)
         (atoms :pointer)
         (count :int))

(x11-binding ("XLookupString" lookup-string)
         :int
         (event :pointer)
         (buffer :pointer)
         (size :int)
         (keysym :pointer)
         (compose :pointer))

(x11-binding ("XFree" free-memory) :int (data :pointer))

(x11-binding ("Xutf8LookupString" x11-utf8-lookup) :int
  (context :pointer) (event :pointer) (buffer :pointer) (size :int)
  (keysym :pointer) (status :pointer))
(x11-binding ("XFilterEvent" x11-filter-event) :int
  (event :pointer) (window :ulong))
(x11-binding ("XSetICFocus" x11-set-input-focus) :void (context :pointer))
(x11-binding ("XUnsetICFocus" x11-unset-input-focus) :void (context :pointer))
(x11-binding ("XDestroyIC" x11-destroy-input-context) :void (context :pointer))
(x11-binding ("XCloseIM" x11-close-input-method) :int (method :pointer))

(x11-binding ("XCreateFontCursor" create-font-cursor) :ulong
         (display :pointer) (shape :uint))
(x11-binding ("XDefineCursor" define-cursor) :int
         (display :pointer) (window :ulong) (cursor :ulong))
(x11-binding ("XFreeCursor" free-cursor) :int (display :pointer) (cursor :ulong))

(x11-binding ("XConvertSelection" convert-selection) :int
         (display :pointer) (selection :ulong) (target :ulong)
         (property :ulong) (requestor :ulong) (time :ulong))
(x11-binding ("XDeleteProperty" delete-property) :int
         (display :pointer) (window :ulong) (property :ulong))
(x11-binding ("XGetWindowProperty" get-property) :int
         (display :pointer) (window :ulong) (property :ulong)
         (offset :long) (length :long) (delete :int) (requested-type :ulong)
         (actual-type :pointer) (format :pointer) (items :pointer)
         (remaining :pointer) (data :pointer))

(x11-binding ("XSetSelectionOwner" set-selection-owner) :int
         (display :pointer) (selection :ulong) (owner :ulong) (time :ulong))
(x11-binding ("XChangeProperty" change-property) :int
         (display :pointer) (window :ulong) (property :ulong) (type :ulong)
         (format :int) (mode :int) (data :pointer) (count :int))
(x11-binding ("XSendEvent" send-event) :int
         (display :pointer) (window :ulong) (propagate :int) (mask :long)
         (event :pointer))
(x11-binding ("XSetErrorHandler" x11-set-error-handler) :pointer
             (handler :pointer))
(x11-binding ("XMaxRequestSize" max-request-size) :long (display :pointer))

(cffi:defcstruct property-notify
    (type :int) (serial :ulong) (send :int) (display :pointer)
    (window :ulong) (atom :ulong) (time :ulong) (state :int))
(cffi:defcstruct x11-selection-request
    (type :int) (serial :ulong) (send :int) (display :pointer)
    (owner :ulong) (requestor :ulong) (selection :ulong) (target :ulong)
    (property :ulong) (time :ulong))
(cffi:defcstruct selection-notify
    (type :int) (serial :ulong) (send :int) (display :pointer)
    (requestor :ulong) (selection :ulong) (target :ulong) (property :ulong)
    (time :ulong))

(cffi:defcstruct key-event
    (type :int)
  (serial :ulong)
  (send :int)
  (display :pointer)
  (window :ulong)
  (root :ulong)
  (subwindow :ulong)
  (time :ulong)
  (x :int)
  (y :int)
  (root-x :int)
  (root-y :int)
  (state :uint)
  (code :uint)
  (same-screen :int))

(cffi:defcstruct configure-event
    (type :int)
  (serial :ulong)
  (send :int)
  (display :pointer)
  (event :ulong)
  (window :ulong)
  (x :int)
  (y :int)
  (width :int)
  (height :int)
  (border :int)
  (above :ulong)
  (override :int))

(cffi:defcstruct client-event
    (type :int)
  (serial :ulong)
  (send :int)
  (display :pointer)
  (window :ulong)
  (message-type :ulong)
  (format :int)
  (data :long :count 5))

(fn (x11-call-glx t) ((function function) &rest arguments)
  "Call FUNCTION with floating-point traps masked, restoring the caller's settings."
  ;; Mesa worker threads inherit the caller's FP exception mask when a context
  ;; starts. Keep native GLX initialization independent of Lisp's trap settings.
  #+sbcl
  (let ((modes (sb-int:get-floating-point-modes)))
    (unwind-protect
         (sb-int:with-float-traps-masked
             (:invalid :divide-by-zero :overflow :underflow :inexact)
           (apply function arguments))
      (apply #'sb-int:set-floating-point-modes modes)))
  #-sbcl (apply function arguments))

(fn (x11-create-glx cffi:foreign-pointer) (display visual share direct)
  "Create a GLX context with floating-point traps masked during initialization."
  (x11-call-glx #'%create-glx display visual share direct))

(fn (x11-make-current integer) (display window context)
  "Bind a GLX context to its window with floating-point traps masked."
  (x11-call-glx #'%make-current display window context))

(defstruct x11-transfer
  (requestor 0 :type integer) (property 0 :type integer) (target 0 :type integer)
  (bytes (make-array 0 :element-type '(unsigned-byte 8))
         :type (vector (unsigned-byte 8)))
  (offset 0 :type integer)
  (time (get-internal-real-time) :type integer))

(defstruct (x11-x-window (:constructor x11-make-x-window) (:copier x11-copy-x-window))
  display context
  (input-method (cffi:null-pointer) :type cffi:foreign-pointer)
  (input-context (cffi:null-pointer) :type cffi:foreign-pointer)
  (input-event-mask 0 :type integer)
  (window 0 :type integer) (colormap 0 :type integer)
  (paste-receiver nil :type (or null function))
  (pending-pastes (make-array 0 :element-type 'function)
                  :type (vector function))
  (paste-incremental-p nil :type boolean)
  (paste-bytes (make-array 0 :element-type '(unsigned-byte 8)
                            :adjustable t :fill-pointer 0)
               :type (vector (unsigned-byte 8)))
  (transfers (make-array 0 :element-type 'x11-transfer)
             :type (vector x11-transfer))
  (clipboard 0 :type integer) (clipboard-text nil :type (or null string))
  (width 720 :type integer) (height 520 :type integer)
  (cursors (make-hash-table :test 'eq) :type hash-table)
  cursor-kind (pointer-x -1 :type real) (pointer-y -1 :type real))

(fn (x11-open-input-method (values)) ((window x11-x-window))
  "Open an XIM context with composition UI owned by the input method."
  (cffi:foreign-funcall "XSetLocaleModifiers" :string "" :pointer)
  (let ((method (cffi:foreign-funcall "XOpenIM"
                  :pointer (x11-x-window-display window)
                  :pointer (cffi:null-pointer) :pointer (cffi:null-pointer)
                  :pointer (cffi:null-pointer) :pointer)))
    (setf (x11-x-window-input-method window) method)
    (unless (cffi:null-pointer-p method)
      (setf (x11-x-window-input-context window)
            (cffi:foreign-funcall "XCreateIC" :pointer method
              :string "inputStyle" :ulong (logior #x8 #x400)
              :string "clientWindow" :ulong (x11-x-window-window window)
              :string "focusWindow" :ulong (x11-x-window-window window)
              :pointer (cffi:null-pointer) :pointer))
      (unless (cffi:null-pointer-p (x11-x-window-input-context window))
        (cffi:with-foreign-object (mask :long)
          (setf (cffi:mem-ref mask :long) 0)
          (when (cffi:null-pointer-p
                 (cffi:foreign-funcall "XGetICValues"
                   :pointer (x11-x-window-input-context window)
                   :string "filterEvents" :pointer mask
                   :pointer (cffi:null-pointer) :pointer))
            (setf (x11-x-window-input-event-mask window)
                  (cffi:mem-ref mask :long)))))))
  (values))

(fn (x11-lookup-key (values string integer))
    ((event cffi:foreign-pointer) (input-context cffi:foreign-pointer))
  "Decode an X key, retrying UTF-8 commits that exceed the initial buffer."
  (cffi:with-foreign-objects ((symbol :ulong) (status :int))
    (loop :with size = 64 :do
      (cffi:with-foreign-object (buffer :char size)
        (setf (cffi:mem-ref symbol :ulong) 0)
        (let* ((legacy (cffi:null-pointer-p input-context))
               (count (if legacy
                          (lookup-string event buffer size symbol
                                         (cffi:null-pointer))
                          ;; else
                          (x11-utf8-lookup input-context event buffer size
                                           symbol status)))
               (result (if legacy 4 (cffi:mem-ref status :int))))
          (if (= result -1)
              (setf size (max (1+ size) count))
              ;; else
              (return-from x11-lookup-key
                (values
                 (if (and (member result '(2 4)) (plusp count))
                     (cffi:foreign-string-to-lisp buffer :count count
                       :encoding (if legacy :iso-8859-1 :utf-8))
                     ;; else
                     "")
                 (if (member result '(3 4))
                     (cffi:mem-ref symbol :ulong) 0)))))))))

(fn (x11-copy-clipboard integer) ((window x11-x-window) (text string))
  "Retain TEXT and claim the X clipboard selection for WINDOW."
  (setf (x11-x-window-clipboard-text window) (copy-seq text))
  (set-selection-owner (x11-x-window-display window) (x11-x-window-clipboard window)
                       (x11-x-window-window window) 0)
  (flush-display (x11-x-window-display window)))

(fn (x11-paste-clipboard (values)) ((window x11-x-window) (receive function))
  "Request UTF-8 clipboard text asynchronously from the X selection owner."
  (when (x11-x-window-paste-receiver window)
    (setf (x11-x-window-pending-pastes window)
          (concatenate '(vector function) (x11-x-window-pending-pastes window)
                       (vector receive)))
    (return-from x11-paste-clipboard (values)))
  (setf (x11-x-window-paste-receiver window) receive
        (x11-x-window-paste-incremental-p window) nil
        (fill-pointer (x11-x-window-paste-bytes window)) 0)
  (convert-selection
   (x11-x-window-display window) (x11-x-window-clipboard window)
   (intern-atom (x11-x-window-display window) "UTF8_STRING" 0)
   (intern-atom (x11-x-window-display window) "LUI_PASTE" 0)
   (x11-x-window-window window) 0)
  (values))

(fn (x11-start-pending-paste (values)) ((window x11-x-window))
  "Start queued clipboard requests in order after the active transfer ends."
  (loop :while (and (null (x11-x-window-paste-receiver window))
                    (plusp (length (x11-x-window-pending-pastes window))))
        :do (let ((receive (aref (x11-x-window-pending-pastes window) 0)))
              (setf (x11-x-window-pending-pastes window)
                    (subseq (x11-x-window-pending-pastes window) 1))
              (x11-paste-clipboard window receive)))
  (values))

(fn (x11-finish-paste (values)) ((window x11-x-window))
  "Decode a complete UTF-8 transfer once, including split multibyte characters."
  (let ((receive (shiftf (x11-x-window-paste-receiver window) nil))
        (bytes (coerce (x11-x-window-paste-bytes window)
                       '(simple-array (unsigned-byte 8) (*)))))
    (setf (x11-x-window-paste-incremental-p window) nil
          (fill-pointer (x11-x-window-paste-bytes window)) 0)
    (when receive
      (handler-case
          (cffi:with-pointer-to-vector-data (pointer bytes)
            (funcall receive (cffi:foreign-string-to-lisp
                              pointer :count (length bytes) :encoding :utf-8)))
        (error () nil))))
  (values))

(fn (x11-clipboard-chunk (values))
    ((window x11-x-window) (pointer cffi:foreign-pointer) (type integer)
     (format integer) (count integer) (remaining integer))
  "Accept direct text or an INCR chunk, bounding accumulated data to sixteen MiB."
  (cond
    ((= type (intern-atom (x11-x-window-display window) "INCR" 0))
     (setf (x11-x-window-paste-incremental-p window) t))
    ((and (= type (intern-atom (x11-x-window-display window) "UTF8_STRING" 0))
          (= format 8) (zerop remaining)
          (<= (+ count (length (x11-x-window-paste-bytes window))) #x1000000))
     (dotimes (i count)
       (vector-push-extend (cffi:mem-aref pointer :uint8 i)
                           (x11-x-window-paste-bytes window)))
     (when (or (zerop count) (not (x11-x-window-paste-incremental-p window)))
       (x11-finish-paste window)))
    (t (setf (x11-x-window-paste-receiver window) nil
             (x11-x-window-paste-incremental-p window) nil
             (fill-pointer (x11-x-window-paste-bytes window)) 0)))
  (values))

(fn (x11-read-clipboard-property (values))
    ((window x11-x-window) (property integer))
  "Read and delete a clipboard property to acknowledge direct or INCR delivery."
  (cffi:with-foreign-objects ((type :ulong) (format :int) (items :ulong)
                              (remaining :ulong) (data :pointer))
    (when (zerop (get-property (x11-x-window-display window)
                              (x11-x-window-window window) property
                              0 #x400000 1 0 type format items remaining data))
      (let ((pointer (cffi:mem-ref data :pointer)))
        (unwind-protect
             (x11-clipboard-chunk window pointer (cffi:mem-ref type :ulong)
                              (cffi:mem-ref format :int)
                              (cffi:mem-ref items :ulong)
                              (cffi:mem-ref remaining :ulong))
          (unless (cffi:null-pointer-p pointer) (free-memory pointer))
          (delete-property (x11-x-window-display window)
                           (x11-x-window-window window) property)))))
  (values))

(fn (x11-receive-clipboard (values))
    ((window x11-x-window) (event cffi:foreign-pointer))
  "Start a matching selection reply or read its next incremental text chunk."
  (let* ((incremental (= (cffi:mem-ref event :int) 28))
         (property (if incremental
                       (cffi:foreign-slot-value event '(:struct property-notify)
                                                'atom)
                       ;; else
                       (cffi:foreign-slot-value event '(:struct selection-notify)
                                                'property))))
    ;; Outgoing INCR transfers also subscribe to foreign PropertyNotify events.
    (unless (= (x11-x-window-window window)
               (if incremental
                   (cffi:foreign-slot-value event '(:struct property-notify) 'window)
                   (cffi:foreign-slot-value event '(:struct selection-notify) 'requestor)))
      (return-from x11-receive-clipboard (values)))
    (when (and (not incremental) (zerop property))
      (setf (x11-x-window-paste-receiver window) nil))
    (when (and (x11-x-window-paste-receiver window)
               (= property (intern-atom (x11-x-window-display window) "LUI_PASTE" 0))
               (or (not incremental)
                   (and (x11-x-window-paste-incremental-p window)
                        (zerop (cffi:foreign-slot-value
                                event '(:struct property-notify) 'state)))))
      (x11-read-clipboard-property window property)))
  (x11-start-pending-paste window)
  (values))

(fn (x11-notify-selection integer)
    (display (requestor integer) (selection integer) (target integer)
     (result integer) (time integer))
  "Send the X selection notification, using a zero property to indicate failure."
  (cffi:with-foreign-object (reply :long 24)
    (dotimes (index 24) (setf (cffi:mem-aref reply :long index) 0))
    (setf
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'type) 31
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'display) display
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'requestor) requestor
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'selection) selection
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'target) target
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'property) result
     (cffi:foreign-slot-value reply '(:struct selection-notify)
                              'time) time)
    (send-event display requestor 0 0 reply)
    (flush-display display)))

(defvar *x11-clipboard-display* (cffi:null-pointer))
(defvar *x11-clipboard-error* nil)
(defvar *x11-previous-error-handler* (cffi:null-pointer))

(cffi:defcallback x11-clipboard-error :int ((display :pointer) (error :pointer))
  (cond
    ((cffi:pointer-eq display *x11-clipboard-display*)
     (setf *x11-clipboard-error* t) 0)
    (t (cffi:foreign-funcall-pointer *x11-previous-error-handler* ()
                                   :pointer display :pointer error :int))))

(fn (x11-clipboard-operation boolean)
    ((display cffi:foreign-pointer) (operation function))
  "Check clipboard X requests without letting vanished requestors abort the process.
Flush preceding requests before temporarily trapping this display's X errors."
  (sync-display display 0)
  (let ((*x11-clipboard-display* display)
        (*x11-clipboard-error* nil)
        (*x11-previous-error-handler*
         (x11-set-error-handler (cffi:callback x11-clipboard-error))))
    (unwind-protect
         (progn (funcall operation) (sync-display display 0)
                (not *x11-clipboard-error*))
      (unwind-protect (sync-display display 0)
        (x11-set-error-handler *x11-previous-error-handler*)))))

(fn (x11-start-incremental boolean)
    ((window x11-x-window) (requestor integer) (property integer)
     (target integer) (bytes cffi:foreign-pointer) (count integer))
  "Announce an INCR transfer and retain its encoded bytes until acknowledged."
  (let* ((display (x11-x-window-display window))
         (data (make-array count :element-type '(unsigned-byte 8)))
         (transfer (make-x11-transfer :requestor requestor :property property
                                     :target target :bytes data)))
    (dotimes (i count) (setf (aref data i) (cffi:mem-aref bytes :uint8 i)))
    (when (x11-clipboard-operation display
            (lambda ()
              ;; Our own window already subscribes to property changes.
              (unless (= requestor (x11-x-window-window window))
                (select-input display requestor #x400000))
              (cffi:with-foreign-object (size :ulong)
                (setf (cffi:mem-ref size :ulong) count)
                (change-property display requestor property
                  (intern-atom display "INCR" 0) 32 0 size 1))))
      (setf (x11-x-window-transfers window)
            (concatenate '(vector x11-transfer)
              (remove-if (lambda (old)
                           (and (= requestor (x11-transfer-requestor old))
                                (= property (x11-transfer-property old))))
                         (x11-x-window-transfers window))
              (vector transfer)))
      t)))

(fn (x11-finish-transfer (values))
    ((window x11-x-window) (transfer x11-transfer))
  "Release transfer storage and the now-unused foreign property subscription."
  (setf (x11-x-window-transfers window)
        (remove transfer (x11-x-window-transfers window)))
  (let ((requestor (x11-transfer-requestor transfer))
        (display (x11-x-window-display window)))
    (unless (or (= requestor (x11-x-window-window window))
                (find requestor (x11-x-window-transfers window)
                      :key #'x11-transfer-requestor))
      (x11-clipboard-operation display
        (lambda () (select-input display requestor 0)))))
  (values))

(fn (x11-send-incremental (values)) ((window x11-x-window) (event cffi:foreign-pointer))
  "Send one bounded chunk per PropertyDelete acknowledgement, then a terminator."
  (let* ((display (x11-x-window-display window))
         (requestor (cffi:foreign-slot-value event '(:struct property-notify) 'window))
         (property (cffi:foreign-slot-value event '(:struct property-notify) 'atom))
         (transfer (find-if
                    (lambda (item)
                      (and (= requestor (x11-transfer-requestor item))
                           (= property (x11-transfer-property item))))
                    (x11-x-window-transfers window))))
    (when (and transfer
               (= 1 (cffi:foreign-slot-value event '(:struct property-notify) 'state)))
      (let* ((data (x11-transfer-bytes transfer))
             (offset (x11-transfer-offset transfer))
             (count (min (- (length data) offset)
                         (max 1 (- (* 4 (max-request-size display)) 64))
                         65536))
             (success
              (x11-clipboard-operation display
                (lambda ()
                  (cffi:with-foreign-object (bytes :uint8 (max 1 count))
                    (dotimes (i count) (setf (cffi:mem-aref bytes :uint8 i)
                                            (aref data (+ offset i))))
                    (change-property display requestor property
                      (x11-transfer-target transfer) 8 2 bytes count))))))
        (incf (x11-transfer-offset transfer) count)
        (setf (x11-transfer-time transfer) (get-internal-real-time))
        (when (or (not success) (zerop count))
          (x11-finish-transfer window transfer)))))
  (values))

(fn (x11-expire-transfers (values)) ((window x11-x-window))
  "Release encoded buffers when a requestor abandons an incremental transfer."
  (let ((now (get-internal-real-time)))
    (loop :for transfer :across (x11-x-window-transfers window)
          :when (> (- now (x11-transfer-time transfer))
                   (* 30 internal-time-units-per-second))
            :do (x11-finish-transfer window transfer)))
  (values))

(fn (x11-selection-request integer) ((window x11-x-window) event)
  "Serve supported clipboard targets and send a selection notification."
  (let* ((display (x11-x-window-display window))
         (targets (intern-atom display "TARGETS" 0))
         (utf8 (intern-atom display "UTF8_STRING" 0))
         (text-atom (intern-atom display "TEXT" 0))
         (text (x11-x-window-clipboard-text window))
         (result 0))
    (cffi:with-foreign-slots
        ((requestor selection target property time) event
         (:struct x11-selection-request))
      (let ((destination (if (zerop property) target property)))

        ;; Serve only the clipboard selection currently owned by this window.
        (when (and text (= selection (x11-x-window-clipboard window)))
          (cond

            ;; Advertise the text encodings accepted by the direct-transfer path.
            ((= target targets)
             (cffi:with-foreign-object (atoms :ulong 4)
               (loop :for atom :in (list targets utf8 text-atom 31)
                     :for index :from 0
                     :do (setf (cffi:mem-aref atoms :ulong index) atom))
               (when (x11-clipboard-operation display
                       (lambda ()
                         (change-property display requestor destination
                                          4 32 0 atoms 4)))
                 (setf result destination))))

            ;; Encode text for the requested target, replacing non-Latin-1 characters.
            ((member target (list utf8 text-atom 31))
             (let ((legacy (= target 31)))
               (cffi:with-foreign-string
                   ((bytes byte-size)
                    (if legacy
                        (map 'string (lambda (char)
                                       (if (< (char-code char) 256) char #\?))
                             text)

                        ;; else
                        text)
                    :encoding (if legacy :iso-8859-1 :utf-8))
                 (when (if (< byte-size (- (* 4 (max-request-size display)) 64))
                           (x11-clipboard-operation display
                             (lambda ()
                               (change-property display requestor destination
                                 (if legacy 31 utf8) 8 0 bytes (1- byte-size))))
                           ;; else
                           (x11-start-incremental window requestor destination
                             (if legacy 31 utf8) bytes (1- byte-size)))
                   (setf result destination)))))))

        ;; Notify the requestor even when the target or transfer was rejected.
        (x11-clipboard-operation display
          (lambda ()
            (x11-notify-selection display requestor selection target result time)))
        0))))

(fn (x11-key-name string) ((code integer))
  "Name an X keysym for shared editor commands and printable shortcuts."
  (case code
    (#xff51 "ArrowLeft") (#xff53 "ArrowRight") (#xff08 "Backspace")
    (otherwise (if (<= 32 code 126) (string (code-char code)) ""))))

(fn (x11-key-input (or null event))
    ((event cffi:foreign-pointer) &optional ((context (or null backend)) nil)
           ((input-context cffi:foreign-pointer) (cffi:null-pointer)))
  "Translate an X key event into LUI keyboard or text input."
  (multiple-value-bind (text code) (x11-lookup-key event input-context)
    (let* ((state (cffi:foreign-slot-value event '(:struct key-event) 'state))
           (control (logtest state 4))
           (alt (logtest state 8))
           (shift (logtest state 1))
           (*event-modifiers* (modifier-mask shift control alt
                                               (logtest state 64)))
           (text-p (and context (backend-text-input-p context)))
           (key (cdr (assoc code
                            '((#xff51 . lui.key:left) (#xff53 . lui.key:right)
                              (#xff52 . lui.key:up) (#xff54 . lui.key:down)
                              (#xff50 . lui.key:home) (#xff57 . lui.key:end)
                              (#xff08 . lui.key:backspace) (#xffff .
                                                            lui.key:delete)
                              (#xff1b . lui.key:escape)
                              (#xff67 . lui.key:kb-menu)
                              (#xffc7 . lui.key:f10)))))
           (name (x11-key-name code))
           (shortcut (modified-character-key name *event-modifiers*))
           (clipboard (clipboard-shortcut-key name *event-modifiers*))
           (command (when text-p
                      (readline-key name :control control
                                                :alt alt :shift shift))))

      ;; Clipboard and editor commands take precedence over ordinary key input.
      (cond (clipboard (event-make :kind :key :key clipboard))
            ((or command shortcut)
             (event-make :kind :key :key (or command shortcut)))

            ;; Tab, activation, and navigation stay separate from text insertion.
            ((member code '(#xff09 #xfe20))
             (event-make :kind :tab
                         :key (when (or shift (= code #xfe20))
                                 lui.key:backward)))
            ((and (= code 32) context
                  (backend-activation-p context))
             (event-make :kind :activate))
            ((= code #xff0d) (event-make :kind :activate :key lui.key:enter))
            (key (event-make :kind :key
                             :key
                             (horizontal-selection-key key
                               (and text-p shift))))

            ;; Unmodified printable input becomes text only after command routing.
            ((and (plusp (length text))
                  (or (and (not control) (not alt)) (and control alt)))
             (event-make :kind :text :value text))))))

(fn (x11-cursor-for integer) ((window x11-x-window) (kind symbol))
  "Find or create the native cursor matching a LUI cursor kind."
  (or (gethash kind (x11-x-window-cursors window))
      (setf (gethash kind (x11-x-window-cursors window))
            (let ((cursor
                   (if (cffi:foreign-symbol-pointer
                        "XcursorLibraryLoadCursor")
                       (cffi:foreign-funcall
                        "XcursorLibraryLoadCursor"
                        :pointer (x11-x-window-display window)
                        :string (case kind
                                  (:not-allowed "not-allowed")
                                  (:pointer "pointer") (:text "text")
                                  (:resize-horizontal "ew-resize")
                                  (:resize-vertical "ns-resize")
                                  (otherwise "default"))
                        :ulong)

                       ;; else
                       0)))
              (if (plusp cursor) cursor
                  ;; else
                  (create-font-cursor
                   (x11-x-window-display window)
                   (case kind (:not-allowed 0) (:pointer 60)
                         (:text 152) (:resize-horizontal 108)
                         (:resize-vertical 116)
                         (otherwise 68))))))))

(fn (x11-update-cursor symbol) ((window x11-x-window))
  "Update WINDOW's native cursor from the current pointer target."
  (let ((kind (if (x11-x-window-context window)
                  (backend-cursor
                   (x11-x-window-context window)
                   (x11-x-window-pointer-x window) (x11-x-window-pointer-y window))

                  ;; else
                  :default)))
    (unless (eq kind (x11-x-window-cursor-kind window))
      (define-cursor (x11-x-window-display window) (x11-x-window-window window)
        (x11-cursor-for window kind))
      (setf (x11-x-window-cursor-kind window) kind))))

(fn (x11-pointer-buttons integer) ((state integer))
  "Translate X button-state bits to LUI's pointer button mask."
  (logior (if (logtest state #x100) 1 0)
          (if (logtest state #x400) 2 0)))

(fn (x11-pointer-input-events list)
    ((window x11-x-window) event (events list))
  "Translate an X pointer event and prepend any generated input to EVENTS."
  (cffi:with-foreign-slots
      ((type x y code state) event (:struct key-event))
    (cond
      ((and (= type 4) (member code '(4 5)))
       (push (event-make :kind :scroll :x x :y y
                         :value (if (= code 4) -32 32))
             events))
      ((or (member type '(6 7)) (member code '(1 3)))
       (setf (x11-x-window-pointer-x window) x
             (x11-x-window-pointer-y window) y)
       (push (event-make
              :kind (case type
                      (4 :press)
                      (5 :release)
                      (otherwise :move))
              :button (if (and (member type '(4 5))
                               (= code 3))
                          :secondary
                          ;; else
                          :primary)
              :buttons
              (unless (= type 7)
                (let ((buttons (x11-pointer-buttons state))
                      (bit (if (= code 3) 2 1)))
                  (case type
                    (4 (logior buttons bit))
                    (5 (logandc2 buttons bit))
                    (otherwise buttons))))
              :x x :y y)
             events))))
  events)

(fn (x11-focus-input (values)) ((window x11-x-window) (focused boolean))
  "Keep the input method's focus synchronized with its native window."
  (let ((context (x11-x-window-input-context window)))
    (unless (cffi:null-pointer-p context)
      (if focused (x11-set-input-focus context) (x11-unset-input-focus context))))
  (values))

(fn (x11-pending-key (or null event))
    ((window x11-x-window) (event cffi:foreign-pointer) (events list))
  "Translate a key using the focus predicted from earlier input in this batch."
  (let* ((context (x11-x-window-context window))
         (predicted (when context
                      (backend-pending-input
                       context events (x11-x-window-width window)
                       (x11-x-window-height window)))))
    (x11-key-input event predicted (x11-x-window-input-context window))))

(fn (x11-read-events (values (vector event) boolean))
    ((window x11-x-window) (delete
                        integer))
  "Drain pending X events, translating input and tracking window resize and closure."
  (x11-expire-transfers window)
  (let ((display (x11-x-window-display window))
        (events nil)
        (quit nil))
    (cffi:with-foreign-object (event :long 24)

      ;; Drain the native queue once, preserving arrival order for the frame.
      (loop :while (plusp (pending display))
            :do (next-event display event)
            :unless (and (not (cffi:null-pointer-p
                              (x11-x-window-input-context window)))
                         (not (zerop (x11-filter-event event 0))))
            :do
            (case (cffi:mem-ref event :int)
              (9 (x11-focus-input window t))
              (8
               (setf (x11-x-window-pointer-x window) -1
                     (x11-x-window-pointer-y window) -1)
               (push (event-make :kind :move :x -1 :y -1) events))
              ((10 18)
               (x11-focus-input window nil)
               (push (event-make :kind :cancel :buttons 0) events))

              ;; Predict focus from earlier queued pointer events before translating keys.
              (2
               (let ((input (x11-pending-key window event events)))
                 (when input (push input events))))
              ((4 5 6 7)
               (setf events (x11-pointer-input-events window event events)))

              ;; Resize, clipboard ownership, and close requests update window state.
              (22
               (cffi:with-foreign-slots
                   ((width height) event (:struct configure-event))
                 (setf (x11-x-window-width window) (max 1 width)
                       (x11-x-window-height window) (max 1 height))))
              (29 (setf (x11-x-window-clipboard-text window) nil))
              (30 (x11-selection-request window event))
              (28 (x11-send-incremental window event)
                  (x11-receive-clipboard window event))
              (31 (x11-receive-clipboard window event))
              (33
               (when (= (cffi:mem-ref
                         (cffi:foreign-slot-pointer
                          event '(:struct client-event) 'data)
                         :long)
                        delete)
                 (setf quit t)))
              (otherwise nil))))

    ;; Publish a typed event vector and the independent close-request flag.
    (values (coerce (nreverse events) '(vector event)) quit)))

(fn (x11-glx-visual cffi:foreign-pointer) (display screen)
  "Choose an OpenGL-capable visual or signal BACKEND-ERROR."
  ;; Prefer multisampling; servers without it still get double-buffered RGB.
  (cffi:with-foreign-object (attrs :int 13)
    (loop :for v :in '(4 5 8 8 9 8 10 8 100000 1 100001 4 0)
          :for i :from 0 :do (setf (cffi:mem-aref attrs :int i) v))
    (let ((visual (choose-visual display screen attrs)))
      (when (cffi:null-pointer-p visual)
        (setf (cffi:mem-aref attrs :int 8) 0
              visual (choose-visual display screen attrs)))
      (when (cffi:null-pointer-p visual)
        (error 'backend-error
               :backend :x11
               :operation :glx-visual
               :format-control "No double-buffered OpenGL visual on this X display."))
      visual)))

(fn (x11-open-window integer) ((window x11-x-window) info parent)
  "Create an X window, colormap, and GLX context with cleanup on initialization failure."
  (let ((display (x11-x-window-display window))
        (visual (cffi:foreign-slot-value
                 info '(:struct visual-info) 'visual))
        (depth (cffi:foreign-slot-value info '(:struct visual-info) 'depth)))
    (setf (x11-x-window-colormap window)
          (create-colormap display parent visual 0))
    (cffi:with-foreign-object (attrs '(:struct window-attributes))
      (cffi:with-foreign-slots ((colormap border) attrs
                                (:struct window-attributes))
        (setf colormap (x11-x-window-colormap window) border 0))
      (setf (x11-x-window-window window)
            (create-window display parent 0 0
                           (x11-x-window-width window) (x11-x-window-height window)
                           0 depth 1 visual #x2008 attrs)))))

(cffi:defcstruct poll-fd (fd :int) (events :short) (revents :short))

(fn (wait-x11 (values)) (display (context backend) events)
  "Wait for input or the next frame deadline without busy polling."
  (when (zerop (pending display))
    (cffi:with-foreign-object (p '(:struct poll-fd))
      (cffi:with-foreign-slots ((fd events) p (:struct poll-fd))
        (setf fd (cffi:foreign-funcall "XConnectionNumber"
                                       :pointer display :int)
              events 1))
      (cffi:foreign-funcall "poll" :pointer p :ulong 1
                            :int
        (ceiling (* 1000
                                             (backend-wait
                                              context
                                               (plusp
                                                 (length
                                                   events))))) :int)))
  (backend-limit-rate context)
  (values))

(fn (x11-draw-window backend) ((window x11-x-window) (gl-gpu gl-gpu) (context backend)
                           (draw function) interactive delete)
  "Draw and present one X11 frame using WINDOW's current dimensions."
  (loop
   (multiple-value-bind (events quit) (x11-read-events window delete)
     (let ((w (x11-x-window-width window))
           (h (x11-x-window-height window)))
       (setf (gl-gpu-width gl-gpu) w (gl-gpu-height gl-gpu) h
             (gl-gpu-logical-width gl-gpu) w (gl-gpu-logical-height gl-gpu) h)
       (backend-update context w h draw :events events))
     (x11-update-cursor window)
     (gl-begin-gpu-frame gl-gpu)
     (backend-draw context (gl-gpu-renderer gl-gpu))
     (swap-buffers (x11-x-window-display window) (x11-x-window-window window))
     (cffi:foreign-funcall "glFinish" :void)
     (unless interactive (return context))
     (when (backend-close-p context quit) (return context))
     (wait-x11 (x11-x-window-display window) context events))))

(fn (x11-close-x11-window (values))
    ((window x11-x-window) display glx gl-gpu font)
  "Release rendering resources, native cursors, the window, and its display connection."
  (unless (cffi:null-pointer-p (x11-x-window-input-context window))
    (x11-destroy-input-context (x11-x-window-input-context window)))
  (unless (cffi:null-pointer-p (x11-x-window-input-method window))
    (x11-close-input-method (x11-x-window-input-method window)))
  (when gl-gpu (gl-close-gpu gl-gpu))
  (when font (font-close font))
  (unless (cffi:null-pointer-p glx)
    (x11-make-current display 0 (cffi:null-pointer))
    (destroy-glx display glx))
  (maphash (lambda (kind cursor)
             (declare (ignore kind)) (free-cursor display cursor))
           (x11-x-window-cursors window))
  (when (plusp (x11-x-window-window window))
    (destroy-window display (x11-x-window-window window)))
  (when (plusp (x11-x-window-colormap window))
    (free-colormap display (x11-x-window-colormap window)))
  (close-display display)
  (values))

(defmethod backend-run ((name (eql :x11)) draw
                        &key title width height (interactive t))
  "Run DRAW in an Xlib window using the shared OpenGL renderer via GLX."
  (let* ((display (open-display (cffi:null-pointer)))
         (w (or width 720))
         (h (or height 520))
         (window (x11-make-x-window :display display :width w :height h))
         (glx (cffi:null-pointer))
         (font nil)
         (gl-gpu nil)
         (*unit* 8))
    (when (cffi:null-pointer-p display) (error 'backend-error
                                               :backend :x11
                                               :operation :run-x11
                                               :format-control "Cannot open X11 display."))

    ;; Choose a matching visual and release its descriptor after window setup.
    (unwind-protect
         (let* ((screen (default-screen display))
                (info (x11-glx-visual display screen))
                (delete (intern-atom display "WM_DELETE_WINDOW" 0)))
           (unwind-protect
                (progn
                  (x11-open-window window info (root-window display screen))
                  (setf glx (x11-create-glx display info (cffi:null-pointer) 1)))
             (free-memory info))
           (when (or (cffi:null-pointer-p glx)
                     (zerop (x11-make-current display (x11-x-window-window window)
                                          glx)))
             (error 'backend-error
                    :backend :x11
                    :operation :run-x11
                    :format-control
                    "Cannot activate the X11 OpenGL context."))

           ;; Attach fonts and GPU resources, then register input and close handling.
           (setf font (font-open) gl-gpu (gl-attach-gpu font w h)
                 (x11-x-window-clipboard window)
                 (intern-atom display "CLIPBOARD" 0))
           (store-name display (x11-x-window-window window) title)
           (x11-open-input-method window)
           (select-input display (x11-x-window-window window)
                         (logior 1 4 8 16 32 64 #x8000 #x20000 #x200000
                                 #x400000 (x11-x-window-input-event-mask window)))
           (cffi:with-foreign-object (atom :ulong)
             (setf (cffi:mem-ref atom :ulong) delete)
             (set-protocols display (x11-x-window-window window) atom 1))
           (map-window display (x11-x-window-window window))

           ;; Share the live display and clipboard callback with the frame loop.
           (let ((context
                  (backend-create *backend-kind* (gl-gpu-renderer gl-gpu) :paste (lambda (receive) (x11-paste-clipboard window receive)) :copy (lambda (text) (x11-copy-clipboard window text)))))
             (setf (x11-x-window-context window) context)
             (x11-draw-window window gl-gpu context draw interactive delete)))

      ;; Release the window, GL context, font, and display on every exit path.
      (x11-close-x11-window window display glx gl-gpu font))))

(pushnew :x11 *backend-names*)
