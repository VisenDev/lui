(in-package #:lui.backend)

;; Win64 uses the platform calling convention for both C and WinAPI calls.
;; Explicit STDCALL also permits 32-bit Common Lisp implementations.
(cffi:define-foreign-library win32-user32 (:windows "user32.dll"))
(cffi:define-foreign-library win32-gdi32 (:windows "gdi32.dll"))
(cffi:define-foreign-library win32-kernel32 (:windows "kernel32.dll"))
(cffi:define-foreign-library win32-gdiplus (:windows "gdiplus.dll"))
(cffi:define-foreign-library win32-imm32 (:windows "imm32.dll"))
(cffi:use-foreign-library win32-user32)
(cffi:use-foreign-library win32-gdi32)
(cffi:use-foreign-library win32-kernel32)
(cffi:use-foreign-library win32-gdiplus)
(cffi:use-foreign-library win32-imm32)

(defmacro win32-api (name result &rest args)
  "Declare a Windows API function with its calling convention and foreign types."
  `(cffi:defcfun (,@name :convention :stdcall) ,result ,@args))

(win32-api ("ImmGetContext" win32-imm-context) :pointer (window :pointer))
(win32-api ("ImmReleaseContext" win32-imm-release) :int
  (window :pointer) (context :pointer))
(win32-api ("ImmGetCompositionStringW" win32-imm-string) :long
  (context :pointer) (index :uint32) (buffer :pointer) (size :uint32))
(win32-api ("ImmSetCandidateWindow" win32-imm-candidate) :int
  (context :pointer) (form :pointer))
(win32-api ("ImmAssociateContextEx" win32-imm-associate) :int
  (window :pointer) (context :pointer) (flags :uint32))
(win32-api ("ImmNotifyIME" win32-imm-notify) :int
  (context :pointer) (action :uint32) (index :uint32) (value :uint32))

(win32-api ("MsgWaitForMultipleObjectsEx" wait-messages) :uint
     (count :uint) (handles :pointer) (timeout :uint) (mask :uint) (flags
                                                                    :uint))

(win32-api ("OpenClipboard" open-clipboard) :int (window :pointer))
(win32-api ("CloseClipboard" close-clipboard) :int)
(win32-api ("EmptyClipboard" empty-clipboard) :int)
(win32-api ("SetClipboardData" set-clipboard-data) :pointer
     (format :uint) (memory :pointer))
(win32-api ("GetClipboardData" get-clipboard-data) :pointer (format :uint))
(win32-api ("GlobalAlloc" global-alloc) :pointer (flags :uint) (bytes :size))
(win32-api ("GlobalLock" global-lock) :pointer (memory :pointer))
(win32-api ("GlobalUnlock" global-unlock) :int (memory :pointer))
(win32-api ("GlobalFree" global-free) :pointer (memory :pointer))

(fn (win32-copy-text (or null cffi:foreign-pointer)) (window (text string))
  "Publish TEXT as Unicode clipboard data owned by WINDOW."
  (let* ((bytes (* 2 (1+ (loop :for char :across text
                               :sum (if (> (char-code char) #xffff) 2 1)))))
         (memory (global-alloc #x42 bytes)))
    (unless (cffi:null-pointer-p memory)
      (unwind-protect
           (let ((pointer (global-lock memory)))
             (unless (cffi:null-pointer-p pointer)
               (unwind-protect
                    (cffi:lisp-string-to-foreign text pointer bytes
                                                 :encoding :utf-16le)
                 (global-unlock memory))
               (unless (zerop (open-clipboard window))
                 (unwind-protect
                      (progn
                        (empty-clipboard)
                        (unless (cffi:null-pointer-p
                                 (set-clipboard-data 13 memory))
                          (setf memory (cffi:null-pointer))))
                   (close-clipboard)))))
        (unless (cffi:null-pointer-p memory) (global-free memory))))))

(fn (win32-paste-text (values))
    ((window cffi:foreign-pointer) (receive function))
  "Read Unicode clipboard text while retaining and unlocking its global handle."
  (unless (zerop (open-clipboard window))
    (unwind-protect
         (let ((memory (get-clipboard-data 13)))
           (unless (cffi:null-pointer-p memory)
             (let ((pointer (global-lock memory)))
               (unless (cffi:null-pointer-p pointer)
                 (unwind-protect
                      (funcall receive (cffi:foreign-string-to-lisp
                                        pointer :encoding :utf-16le))
                   (global-unlock memory))))))
      (close-clipboard)))
  (values))

(win32-api ("GetModuleHandleW" module-handle) :pointer (name :pointer))
(win32-api ("RegisterClassW" register-class) :ushort (class :pointer))
(win32-api ("UnregisterClassW" unregister-class) :int
     (class :pointer) (instance :pointer))
(win32-api ("CreateWindowExW" create-window) :pointer
     (ex-style :uint32) (class :pointer) (title :pointer) (style :uint32)
     (x :int) (y :int) (width :int) (height :int) (parent :pointer)
     (menu :pointer) (instance :pointer) (param :pointer))
(win32-api ("DefWindowProcW" default-procedure) :intptr
     (window :pointer) (message :uint32) (wparam :uintptr) (lparam :intptr))
(win32-api ("DestroyWindow" destroy-window) :int (window :pointer))
(win32-api ("ShowWindow" show-window) :int (window :pointer) (command :int))
(win32-api ("GetClientRect" client-rect) :int (window :pointer) (rect :pointer))
(win32-api ("AdjustWindowRect" adjust-rect) :int
     (rect :pointer) (style :uint32) (menu :int))
(win32-api ("ValidateRect" validate-rect) :int
     (window :pointer) (rect :pointer))
(win32-api ("GetDC" get-dc) :pointer (window :pointer))
(win32-api ("ReleaseDC" release-dc) :int (window :pointer) (dc :pointer))
(win32-api ("PeekMessageW" peek-message) :int
     (message :pointer) (window :pointer) (first :uint32)
     (last :uint32) (remove :uint32))
(win32-api ("TranslateMessage" translate-message) :int (message :pointer))
(win32-api ("DispatchMessageW" dispatch-message) :intptr (message :pointer))
(win32-api ("SetCapture" set-capture) :pointer (window :pointer))
(win32-api ("ReleaseCapture" release-capture) :int)
(win32-api ("ScreenToClient" screen-to-client) :int
     (window :pointer) (point :pointer))
(win32-api ("GetKeyState" key-state) :short (key :int))
(win32-api ("TrackMouseEvent" track-mouse-event) :int (tracking :pointer))
(win32-api ("LoadCursorW" load-cursor) :pointer
     (instance :pointer) (name :pointer))
(win32-api ("SetCursor" set-cursor) :pointer (cursor :pointer))
(win32-api ("GetCursorPos" cursor-position) :int (point :pointer))

(win32-api ("CreateCompatibleDC" compatible-dc) :pointer (dc :pointer))
(win32-api ("CreateCompatibleBitmap" compatible-bitmap) :pointer
     (dc :pointer) (width :int) (height :int))
(win32-api ("SelectObject" select-object) :pointer
     (dc :pointer) (object :pointer))
(win32-api ("DeleteObject" delete-object) :int (object :pointer))
(win32-api ("DeleteDC" delete-dc) :int (dc :pointer))
(win32-api ("BitBlt" bit-blt) :int
     (dest :pointer) (x :int) (y :int) (width :int) (height :int)
     (source :pointer) (sx :int) (sy :int) (operation :uint32))
(win32-api ("GdiplusStartup" startup) :int
     (token :pointer) (input :pointer) (output :pointer))
(win32-api ("GdiplusShutdown" shutdown) :void (token :uintptr))
(win32-api ("GdipCreateFromHDC" create-graphics) :int
     (dc :pointer) (graphics :pointer))
(win32-api ("GdipDeleteGraphics" delete-graphics) :int (graphics :pointer))
(win32-api ("GdipSetSmoothingMode" smoothing-mode) :int
     (graphics :pointer) (mode :int))
(win32-api ("GdipGraphicsClear" clear-graphics) :int
     (graphics :pointer) (win32-argb :uint32))
(win32-api ("GdipCreatePath" create-path) :int (mode :int) (path :pointer))
(win32-api ("GdipAddPathPolygon" add-polygon) :int
     (path :pointer) (points :pointer) (count :int))
(win32-api ("GdipDeletePath" delete-path) :int (path :pointer))
(win32-api ("GdipCreateSolidFill" solid-fill) :int
     (win32-argb :uint32) (brush :pointer))
(win32-api ("GdipDeleteBrush" delete-brush) :int (brush :pointer))
(win32-api ("GdipFillPath" fill-path) :int
     (graphics :pointer) (brush :pointer) (path :pointer))
(win32-api ("GdipResetClip" reset-clip) :int (graphics :pointer))
(win32-api ("GdipSetClipRect" set-clip) :int
     (graphics :pointer) (x :float) (y :float) (width :float)
     (height :float) (mode :int))
(win32-api ("GdipFlush" flush-graphics) :int (graphics :pointer) (intent :int))

(win32-api ("GdipGetDC" graphics-dc) :int
     (graphics :pointer) (dc :pointer))
(win32-api ("GdipReleaseDC" release-graphics-dc) :int
     (graphics :pointer) (dc :pointer))
(win32-api ("GdipCreateBitmapFromScan0" create-image) :int
     (width :int) (height :int) (stride :int) (format :int)
     (pixels :pointer) (image :pointer))
(win32-api ("GdipGetImageGraphicsContext" image-graphics) :int
     (image :pointer) (graphics :pointer))
(win32-api ("GdipDisposeImage" dispose-image) :int (image :pointer))
(win32-api ("GdipSetInterpolationMode" interpolation-mode) :int
     (graphics :pointer) (mode :int))
(win32-api ("GdipDrawImageRectRectI" draw-image) :int
     (graphics :pointer) (image :pointer) (dx :int) (dy :int)
     (dw :int) (dh :int) (sx :int) (sy :int) (sw :int) (sh :int)
     (unit :int) (attributes :pointer) (callback :pointer) (data :pointer))
(win32-api ("GdipSaveGraphics" save-graphics) :int
     (graphics :pointer) (state :pointer))
(win32-api ("GdipRestoreGraphics" restore-graphics) :int
     (graphics :pointer) (state :uint32))
(win32-api ("GdipSetClipPath" clip-path) :int
     (graphics :pointer) (path :pointer) (mode :int))

(cffi:defcstruct window-class
    (style :uint32) (procedure :pointer) (class-extra :int)
    (window-extra :int) (instance :pointer) (icon :pointer)
    (cursor :pointer) (background :pointer) (menu :pointer) (name :pointer))
(cffi:defcstruct message
    (window :pointer) (message :uint32) (wparam :uintptr) (lparam :intptr)
    (time :uint32) (x :int) (y :int) (private :uint32))
(cffi:defcstruct mouse-tracking
    (size :uint32) (flags :uint32) (window :pointer) (hover-time :uint32))
(cffi:defcstruct startup-input
    (version :uint32) (callback :pointer) (thread :int) (codecs :int))

(defstruct (win32-win-window (:constructor win32-make-win-window) (:copier win32-copy-win-window))
  redraw-p
  (handle (cffi:null-pointer))
  (dc (cffi:null-pointer))
  (bitmap (cffi:null-pointer))
  (old-bitmap (cffi:null-pointer))
  (graphics (cffi:null-pointer))
  (width 0 :type integer) (height 0 :type integer)
  (events nil :type list)
  quit error surrogate context suppress-system-char tracking-p
  (suppressed-spaces 0 :type integer)
  (capture-p nil :type boolean)
  (ime-source nil :type (or null text-input))
  (ime-enabled-p t :type boolean))

(defvar *win32-windows* (make-hash-table))
(defvar *win32-class-counter* 0)
(defvar *win32-window-hook* nil "Test hook called once after creating a window.")

(fn (win32-checked (values)) ((status integer))
  "Signal BACKEND-ERROR for a nonzero GDI+ status."
  (unless (zerop status) (error 'backend-error
                                :backend :win32
                                :operation :checked
                                :format-control "GDI+ status ~D."
                                :format-arguments (list status)))
  (values))

(fn (win32-nonnull cffi:foreign-pointer) (pointer)
  "Return a non-null foreign pointer or signal BACKEND-ERROR with the Windows status."
  (when (cffi:null-pointer-p pointer) (error 'backend-error
                                             :backend :win32
                                             :operation :nonnull
                                             :format-control "Win32 allocation failed."))
  pointer)

(fn (win32-signed-word integer) ((value integer))
  "Interpret the low sixteen bits of VALUE as a signed coordinate."
  (let ((word (logand value #xffff)))
    (if (logbitp 15 word) (- word #x10000) word)))

(fn (win32-queue-input (values)) ((window win32-win-window) (event event))
  "Append EVENT to WINDOW's pending input queue."
  (push event (win32-win-window-events window))
  (values))

(fn (win32-character-input (values)) ((window win32-win-window) (code integer))
  "Assemble UTF-16 character messages into Unicode text events."
  (cond
    ((<= #xd800 code #xdbff) (setf (win32-win-window-surrogate window) code))
    ((<= #xdc00 code #xdfff)
     (when (win32-win-window-surrogate window)
       (win32-character-input window
                        (+ #x10000 (* (- (win32-win-window-surrogate window)
                                         #xd800) 1024)
                           (- code #xdc00)))))
    (t
     (setf (win32-win-window-surrogate window) nil)
     (when (>= code 32)
       (let ((char (code-char code)))
         (when char
           (win32-queue-input window
                        (event-make :kind :text :value (string char))))))))
  (values))

(fn (win32-key-name string) ((code integer))
  "Name editor keys and actual ASCII virtual keys, never navigation or F keys."
  (case code
    (37 "ArrowLeft") (39 "ArrowRight") (8 "Backspace")
    (otherwise
     (if (or (= code 32) (<= 48 code 57) (<= 65 code 90))
         (string (code-char code))
         ;; else
         ""))))

(fn (win32-key-input (or null event)) ((code integer) control alt shift text-p
                                 &optional activation-p super-p)
  "Translate a Windows virtual key and modifiers into a LUI input event."
  (let* ((*event-modifiers* (modifier-mask shift control alt super-p))
         (key (cdr (assoc code
                          '((37 . lui.key:left) (38 . lui.key:up)
                            (39 . lui.key:right) (40 . lui.key:down)
                            (36 . lui.key:home) (35 . lui.key:end)
                            (8 . lui.key:backspace) (46 . lui.key:delete)
                            (27 . lui.key:escape) (93 . lui.key:kb-menu)
                            (121 . lui.key:f10)))))
         (name (win32-key-name code))
         (shortcut (modified-character-key name *event-modifiers*))
         (clipboard (clipboard-shortcut-key name *event-modifiers*))
         (command (when (and text-p (not (and control alt)))
                    (readline-key name :control control
                                              :alt alt :shift shift))))
    (cond (clipboard (event-make :kind :key :key clipboard))
          ((or command shortcut)
             (event-make :kind :key :key (or command shortcut)))
          ((and (not alt) (= code 9))
           (event-make :kind :tab :key (when shift lui.key:backward)))
          ((and (= code 32) activation-p (not control) (not alt))
           (event-make :kind :activate))
          ((and (not alt) (= code 13))
           (event-make :kind :activate :key lui.key:enter))
          ((and key (not alt))
           (event-make
            :kind :key :key
            (horizontal-selection-key
             key (and text-p shift)))))))

(fn (win32-cursor-id integer) ((kind symbol))
  "Map a LUI cursor kind to a standard Windows cursor resource."
  (case kind (:not-allowed 32648) (:pointer 32649) (:text 32513)
        (:resize-horizontal 32644) (:resize-vertical 32645)
        (otherwise 32512)))

(fn (win32-update-cursor (or null cffi:foreign-pointer)) ((window win32-win-window))
  "Set WINDOW's native cursor from its current pointer target."
  (when (win32-win-window-context window)
    (cffi:with-foreign-object (point :int 2)
      (when (and (plusp (cursor-position point))
                 (plusp (screen-to-client (win32-win-window-handle window) point)))
        (let ((x (cffi:mem-aref point :int 0))
              (y (cffi:mem-aref point :int 1)))
          (when (and (<= 0 x) (< x (win32-win-window-width window))
                     (<= 0 y) (< y (win32-win-window-height window)))
            (set-cursor
             (load-cursor
              (cffi:null-pointer)
              (cffi:make-pointer
               (win32-cursor-id (backend-cursor
                           (win32-win-window-context window) x y)))))))))))

(fn (win32-pointer-message (values))
    ((window win32-win-window) handle (message integer) (wparam integer)
     (x integer) (y integer))
  "Track pointer entry and capture, then queue the translated Windows mouse event."
  (when (and (= message #x200) (not (win32-win-window-tracking-p window)))
    (cffi:with-foreign-object (tracking '(:struct mouse-tracking))
      (cffi:with-foreign-slots
          ((size flags window hover-time) tracking
           (:struct mouse-tracking))
        (setf size (cffi:foreign-type-size '(:struct mouse-tracking))
              flags 2 window handle hover-time 0))
      (setf (win32-win-window-tracking-p window)
            (not (zerop (track-mouse-event tracking))))))
  (when (and (= message #x200) (win32-win-window-capture-p window)
             (not (logbitp 0 wparam)))
    (setf (win32-win-window-capture-p window) nil)
    (release-capture))
  (when (= message #x201)
    (setf (win32-win-window-capture-p window) t)
    (set-capture handle))
  (when (= message #x202)
    ;; ReleaseCapture synchronously sends WM_CAPTURECHANGED. This is a
    ;; normal button-up, so do not turn that notification into :CANCEL.
    (let ((owned (win32-win-window-capture-p window)))
      (setf (win32-win-window-capture-p window) nil)
      (when owned (release-capture))))
  (win32-queue-input window
               (event-make :kind
                           (case message ((#x201 #x204) :press)
                                 ((#x202 #x205) :release) (otherwise :move))
                           :button (if (member message '(#x204 #x205))
                                       :secondary
                                       ;; else
                                       :primary)
                           :buttons (logand wparam 3) :x x :y y))
  (values))

(fn (win32-ime-string (or null string))
    ((context cffi:foreign-pointer) (index integer))
  "Read a counted UTF-16 composition string without requiring a terminator."
  (let ((size (win32-imm-string context index (cffi:null-pointer) 0)))
    (when (and (>= size 0) (evenp size))
      (cffi:with-foreign-object (buffer :uint8 (max size 2))
        (let ((count (win32-imm-string context index buffer size)))
          (when (and (<= 0 count size) (evenp count))
            (cffi:foreign-string-to-lisp buffer :count count
                                         :encoding :utf-16le)))))))

(fn (win32-ime-event (values))
    ((window win32-win-window) (phase symbol) (text string) (offset integer))
  "Queue preedit or committed UTF-16 input using the shared character-index model."
  (let ((source (win32-win-window-ime-source window)))
    (when source
      (let ((cursor (text-encoding-index text offset :utf-16))
            (start (min (text-input-cursor source) (text-input-anchor source)))
            (end (max (text-input-cursor source) (text-input-anchor source))))
        (when cursor
          (win32-queue-input window
            (event-make :kind :composition :id (text-input-id source)
              :value (text-composition-make
                      :source source :phase phase :text text
                      :start start :end end :cursor cursor :anchor cursor)))
          (when (eq phase :commit)
            (setf (win32-win-window-ime-source window)
                  (text-input-replace source start end text)))))))
  (values))

(fn (win32-ime-compose (values))
    ((window win32-win-window) (flags integer))
  "Consume committed and preedit strings, leaving candidate UI to Windows."
  (let ((context (win32-imm-context (win32-win-window-handle window))))
    (unless (cffi:null-pointer-p context)
      (unwind-protect
           (progn
             (when (logtest flags #x800)
               (let ((text (win32-ime-string context #x800)))
                 (when text
                   (win32-ime-event window :commit text
                     (text-encoding-offset text (length text) :utf-16)))))
             (when (logtest flags #x8)
               (let ((text (win32-ime-string context #x8))
                     (cursor (win32-imm-string context #x80
                                               (cffi:null-pointer) 0)))
                 (when text
                   (win32-ime-event window :preedit text (max 0 cursor)))))
             (when (zerop flags) (win32-ime-event window :cancel "" 0)))
        (win32-imm-release (win32-win-window-handle window) context))))
  (values))

(fn (win32-sync-ime (values)) ((window win32-win-window) (backend backend))
  "Enable the IME only for an editor and position its candidate window at the caret."
  (let* ((source (backend-text-input backend))
         (previous (win32-win-window-ime-source window))
         (enabled (not (null source)))
         (handle (win32-win-window-handle window)))
    (when (and previous
               (or (null source)
                   (not (eq (text-input-token previous) (text-input-token source)))
                   (not (string= (text-input-text previous) (text-input-text source)))
                   (/= (text-input-cursor previous) (text-input-cursor source))
                   (/= (text-input-anchor previous) (text-input-anchor source))))
      (let ((context (win32-imm-context handle)))
        (unless (cffi:null-pointer-p context)
          (unwind-protect
               (win32-imm-notify context #x15 4 0)
            (win32-imm-release handle context)))))
    (unless (eq enabled (win32-win-window-ime-enabled-p window))
      (win32-imm-associate handle (cffi:null-pointer) (if enabled #x10 0))
      (setf (win32-win-window-ime-enabled-p window) enabled))
    (setf (win32-win-window-ime-source window) source)
    (when source
      (let ((context (win32-imm-context handle))
            (caret (text-input-caret source)))
        (unless (cffi:null-pointer-p context)
          (unwind-protect
               ;; CANDIDATEFORM uses eight 32-bit words on both Win32 and Win64.
               (cffi:with-foreign-object (form :int32 8)
                 (dotimes (i 8) (setf (cffi:mem-aref form :int32 i) 0))
                 (setf (cffi:mem-aref form :int32 1) #x40
                       (cffi:mem-aref form :int32 2) (floor (box-x caret))
                       (cffi:mem-aref form :int32 3) (ceiling (box-bottom caret)))
                 (win32-imm-candidate context form))
            (win32-imm-release handle context))))))
  (values))

(fn (win32-keyboard-message integer)
    ((window win32-win-window) handle (message integer) (wparam integer)
     (lparam integer))
  "Translate queued keyboard input and retain native handling for unrecognized system keys."
  (let* ((context (win32-win-window-context window))
         (predicted
          (when context
            (backend-pending-input
             context (win32-win-window-events window)
             (win32-win-window-width window) (win32-win-window-height window))))
         (input (win32-key-input
                 wparam (minusp (key-state 17))
                 (minusp (key-state 18)) (minusp (key-state 16))
                 (and predicted
                      (backend-text-input-p predicted))
                 (and predicted
                      (backend-activation-p predicted))
                 (or (minusp (key-state 91)) (minusp (key-state 92))))))
    (when input
      (win32-queue-input window input)
      (when (and (= wparam 32) (eq (event-kind input) :activate))
        (incf (win32-win-window-suppressed-spaces window)))
      (when (= message #x104)
        (setf (win32-win-window-suppress-system-char window) t)))
    (when (and (= message #x104) (null input))
      (return-from win32-keyboard-message
        (default-procedure handle message wparam lparam))))
  0)

(fn (win32-cancel-window-capture (values))
    ((window win32-win-window) (message integer))
  "Release native capture and queue cancellation except for an already-released capture notification."
  (let ((owned (win32-win-window-capture-p window)))
    (when (or (/= message #x215) owned)
      (setf (win32-win-window-capture-p window) nil)
      (when (and owned (/= message #x215)) (release-capture))
      (win32-queue-input window (event-make :kind :cancel :buttons 0))))
  (values))

(fn (win32-wheel-message (values))
    ((window win32-win-window) handle (wparam integer) (x integer) (y integer))
  "Translate screen-relative Windows wheel coordinates into a LUI scroll event."
  (cffi:with-foreign-object (point :int 2)
    (setf (cffi:mem-aref point :int 0) x
          (cffi:mem-aref point :int 1) y)
    (screen-to-client handle point)
    (win32-queue-input window
                 (event-make :kind :scroll
                             :x (cffi:mem-aref point :int 0)
                             :y (cffi:mem-aref point :int 1)
                             :value (* -32 (/ (win32-signed-word (ash wparam
                                                                -16)) 120)))))
  (values))

(fn (win32-character-message (values))
    ((window win32-win-window) (code integer))
  "Consume activation spaces or deliver a character with the current modifiers."
  (if (and (= code 32) (plusp (win32-win-window-suppressed-spaces window)))
      (decf (win32-win-window-suppressed-spaces window))
      ;; else
      (let ((*event-modifiers*
              (modifier-mask (minusp (key-state 16))
                             (minusp (key-state 17))
                             (minusp (key-state 18))
                             (or (minusp (key-state 91))
                                 (minusp (key-state 92))))))
        (win32-character-input window code)))
  (values))

(fn (win32-ime-message integer)
    ((window win32-win-window) (message integer) (wparam integer)
     (lparam integer))
  "Handle native composition while retaining Windows candidate-window UI."
  (case message
    (#x281
     (return-from win32-ime-message
       (default-procedure (win32-win-window-handle window) message wparam
                          (logand lparam (lognot #x80000000)))))
    (#x10d
     (when (win32-win-window-context window)
       (win32-sync-ime window
         (backend-pending-input (win32-win-window-context window)
                               (win32-win-window-events window)))))
    (#x10f (win32-ime-compose window lparam))
    (#x10e (win32-ime-event window :cancel "" 0))
    (otherwise nil))
  0)

(fn (win32-window-message integer)
    ((window win32-win-window) (message integer) (wparam integer)
     (lparam integer))
  "Dispatch a native window message, updating lifecycle, dimensions, and input state."
  (when (member message '(#x281 #x10d #x10f #x10e))
    (return-from win32-window-message
      (win32-ime-message window message wparam lparam)))
  (let ((handle (win32-win-window-handle window))
        (x (win32-signed-word lparam))
        (y (win32-signed-word (ash lparam -16))))

    ;; Lifecycle and paint messages update state without building a frame here.
    (case message
      (#x10 (setf (win32-win-window-quit window) t))
      (#x05 (setf (win32-win-window-redraw-p window) t))
      (#x0f (setf (win32-win-window-redraw-p window) t)
            (validate-rect handle (cffi:null-pointer)))
      (#x14 (return-from win32-window-message 1))
      (#x20
       (cond ((= (logand lparam #xffff) 1)
              (win32-update-cursor window) (return-from win32-window-message 1))
             (t (return-from win32-window-message
                  (default-procedure handle message wparam lparam)))))

      ;; Focus loss and pointer messages maintain capture and hover state.
      ((#x8 #x1f #x215)
       (when (= message #x8)
         (win32-ime-event window :cancel "" 0)
         (setf (win32-win-window-ime-source window) nil))
       (win32-cancel-window-capture window message))
      (#x2a3
       (setf (win32-win-window-tracking-p window) nil)
       ;; Captured WM_MOUSEMOVE retains real out-of-window drag coordinates.
       (unless (win32-win-window-capture-p window)
         (win32-queue-input window (event-make :kind :move :x -1 :y -1
                                         :buttons 0))))
      ((#x200 #x201 #x202 #x204 #x205)
       (win32-pointer-message window handle message wparam x y))
      (#x20a
       (win32-wheel-message window handle wparam x y))

      ;; Translate key messages before their associated character messages.
      ((#x100 #x104)
       (return-from win32-window-message
         (win32-keyboard-message window handle message wparam lparam)))
      (#x105
       (setf (win32-win-window-suppress-system-char window) nil)
       (return-from win32-window-message
         (default-procedure handle message wparam lparam)))
      (#x106
       (unless (shiftf (win32-win-window-suppress-system-char window) nil)
         (return-from win32-window-message
           (default-procedure handle message wparam lparam))))
      (#x102 (win32-character-message window wparam))
      (otherwise
       (return-from win32-window-message
         (default-procedure handle message wparam lparam)))))
  0)

(cffi:defcallback (window-procedure :convention :stdcall) :intptr
  ((handle :pointer) (message :uint32) (wparam :uintptr) (lparam :intptr))
  (let ((window (gethash (cffi:pointer-address handle) *win32-windows*)))
    (if window
        (handler-case (win32-window-message window message wparam lparam)
          (error (condition)
            (setf (win32-win-window-error window) condition
                  (win32-win-window-quit window) t)
            0))

        ;; else
        (default-procedure handle message wparam lparam))))

(fn (win32-free-buffer cffi:foreign-pointer) ((window win32-win-window))
  "Release WINDOW's backing bitmap, graphics object, and memory device context."
  (unless (cffi:null-pointer-p (win32-win-window-graphics window))
    (delete-graphics (win32-win-window-graphics window)))
  (unless (cffi:null-pointer-p (win32-win-window-old-bitmap window))
    (select-object (win32-win-window-dc window) (win32-win-window-old-bitmap window)))
  (unless (cffi:null-pointer-p (win32-win-window-bitmap window))
    (delete-object (win32-win-window-bitmap window)))
  (unless (cffi:null-pointer-p (win32-win-window-dc window))
    (delete-dc (win32-win-window-dc window)))
  (setf (win32-win-window-graphics window) (cffi:null-pointer)
        (win32-win-window-dc window) (cffi:null-pointer)
        (win32-win-window-bitmap window) (cffi:null-pointer)
        (win32-win-window-old-bitmap window) (cffi:null-pointer)))

(fn (win32-resize-buffer (values))
    ((window win32-win-window) (width integer) (height integer))
  "Recreate the backing drawing surface for the requested dimensions."
  (win32-free-buffer window)
  (let ((dc (win32-nonnull (get-dc (win32-win-window-handle window)))))
    (unwind-protect
         (progn
           (setf (win32-win-window-width window) (max 1 width)
                 (win32-win-window-height window) (max 1 height)
                 (win32-win-window-dc window) (win32-nonnull (compatible-dc dc))
                 (win32-win-window-bitmap window)
                 (win32-nonnull (compatible-bitmap dc (max 1 width) (max 1 height)))
                 (win32-win-window-old-bitmap window)
                 (select-object (win32-win-window-dc window) (win32-win-window-bitmap
                                                        window)))
           (cffi:with-foreign-object (out :pointer)
             (win32-checked (create-graphics (win32-win-window-dc window) out))
             (setf (win32-win-window-graphics window) (cffi:mem-ref out :pointer)))
           (win32-checked (smoothing-mode (win32-win-window-graphics window) 4)))
      (release-dc (win32-win-window-handle window) dc)))
  (values))

(fn (win32-argb integer) ((color string) (alpha real))
  "Pack a hexadecimal color and alpha into a GDI+ ARGB integer."
  (logior (ash (round (* 255 (max 0 (min 1 alpha)))) 24)
          (parse-integer color :start 1 :radix 16)))

(fn (win32-draw-polygons (values))
    ((window win32-win-window) (contours contours) (color string) (alpha real))
  "Fill polygon contours on WINDOW's graphics surface."
  (cffi:with-foreign-objects ((path-out :pointer) (brush-out :pointer))
    (win32-checked (create-path 1 path-out))
    (let ((path (cffi:mem-ref path-out :pointer))
          (brush nil))
      (unwind-protect
           (progn
             (loop :for points :across contours :do
                   (when (>= (length points) 3)
                     (cffi:with-foreign-object (data :float (* 2 (length
                                                                  points)))
                       (loop :for point :across points :for i :from 0 :by 2
                             :do
                             (setf (cffi:mem-aref data :float i)
                                   (float (car point) 1.0f0)
                                   (cffi:mem-aref data :float (1+ i))
                                   (float (cdr point) 1.0f0)))
                       (win32-checked (add-polygon path data (length points))))))
             (win32-checked (solid-fill (win32-argb color alpha) brush-out))
             (setf brush (cffi:mem-ref brush-out :pointer))
             (win32-checked (fill-path (win32-win-window-graphics window) brush path)))
        (when brush (delete-brush brush))
        (delete-path path))))
  (values))

(fn (win32-clip-window (values)) ((window win32-win-window) (box box))
  "Set WINDOW's GDI+ clip rectangle from logical bounds."
  (win32-checked (reset-clip (win32-win-window-graphics window)))
  (win32-checked
   (set-clip (win32-win-window-graphics window)
             (float (box-x box) 1.0f0) (float (box-y box) 1.0f0)
             (float (max 0 (box-width box)) 1.0f0)
             (float (max 0 (box-height box)) 1.0f0) 0))
  (values))

(fn (win32-blit-image (values))
    (graphics image (x integer) (y integer) (width integer) (height integer)
     (sx integer) (sy integer) (sw integer) (sh integer))
  "Draw a bitmap into the requested destination rectangle."
  (win32-checked
   (draw-image graphics image x y width height sx sy sw sh 2
               (cffi:null-pointer) (cffi:null-pointer) (cffi:null-pointer)))
  (values))

(fn (win32-capture-backdrop cffi:foreign-pointer)
    ((window win32-win-window) (x integer) (y integer)
     (width integer) (height integer))
  "Capture a clipped portion of WINDOW's backing surface for a glass effect."
  (let ((image nil)
        (target nil)
        (source-dc nil)
        (target-dc nil)
        (complete nil)
        (source (win32-win-window-graphics window)))
    (cffi:with-foreign-object (out :pointer)
      (unwind-protect
           (progn
             ;; Native RGB storage avoids undefined alpha from GDI BitBlt.
             (win32-checked
              (create-image width height 0 #x21808 (cffi:null-pointer) out))
             (setf image (cffi:mem-ref out :pointer))
             (win32-checked (image-graphics image out))
             (setf target (cffi:mem-ref out :pointer))
             (win32-checked (graphics-dc target out))
             (setf target-dc (cffi:mem-ref out :pointer))
             (win32-checked (graphics-dc source out))
             (setf source-dc (cffi:mem-ref out :pointer))
             (unless (plusp
                      (bit-blt target-dc 0 0 width height
                               source-dc x y #x00cc0020))
               (error 'backend-error
                      :backend :win32
                      :operation :capture-backdrop
                      :format-control "Native backdrop capture failed."))
             (setf complete t)
             image)
        (when source-dc (release-graphics-dc source source-dc))
        (when target-dc (release-graphics-dc target target-dc))
        (when target (delete-graphics target))
        (when (and image (not complete)) (dispose-image image))))))

(fn (win32-add-rounded-clip-path (values))
    (path (box box) (radius real))
  "Append a rounded rectangle contour to an owned GDI+ clipping path."
  (let ((points (rounded-polygon box radius)))
    (cffi:with-foreign-object (data :float (* 2 (length points)))
      (loop :for point :across points :for i :from 0 :by 2 :do
            (setf (cffi:mem-aref data :float i)
                  (float (car point) 1.0f0)
                  (cffi:mem-aref data :float (1+ i))
                  (float (cdr point) 1.0f0)))
      (win32-checked (add-polygon path data (length points)))))
  (values))

(fn (win32-backdrop-sample-bounds (values integer integer integer integer))
    ((window win32-win-window) (box box) (blur real))
  "Return a blur-expanded sampling rectangle clipped to the native surface."
  (let ((left (max 0 (floor (- (box-x box) (* 2 blur)))))
        (top (max 0 (floor (- (box-y box) (* 2 blur)))))
        (right (min (win32-win-window-width window)
                    (ceiling (+ (box-x box) (box-width box) (* 2 blur)))))
        (bottom (min (win32-win-window-height window)
                     (ceiling (+ (box-y box) (box-height box) (* 2 blur))))))
    (values left top (- right left) (- bottom top))))

(fn (win32-blur-backdrop (values))
    ((window win32-win-window) (box box) (radius real) (blur real))
  "Approximate backdrop blur with native filtered downsampling and upsampling.
GDI+ owns all image storage, filtering, clipping, and rasterization. This is a
compact tent-like blur rather than a Gaussian kernel; it also works in Wine."
  (when (<= blur 0) (return-from win32-blur-backdrop (values)))
  (multiple-value-bind (left top width height)
      (win32-backdrop-sample-bounds window box blur)
    (let* ((graphics (win32-win-window-graphics window))
           (factor (max 1 (ceiling blur 2)))
           (small-width (max 1 (ceiling width factor)))
           (small-height (max 1 (ceiling height factor)))
           (snapshot nil)
           (small nil)
           (small-graphics nil)
           (path nil)
           (saved nil))
      (unless (and (plusp width) (plusp height))
        (return-from win32-blur-backdrop (values)))
      (cffi:with-foreign-objects ((out :pointer) (state :uint32))
        (unwind-protect
             (progn

               ;; Capture the already painted surface before filtered downsampling.
               (win32-checked (flush-graphics graphics 1))
               (setf snapshot (win32-capture-backdrop window left top width height))
               ;; NULL asks GDI+ to allocate storage; Lisp never supplies pixels.
               (win32-checked
                (create-image small-width small-height 0 #x26200a
                              (cffi:null-pointer) out))
               (setf small (cffi:mem-ref out :pointer))
               (win32-checked (image-graphics small out))
               (setf small-graphics (cffi:mem-ref out :pointer))
               (win32-checked (interpolation-mode small-graphics 7))
               (win32-blit-image small-graphics snapshot
                           0 0 small-width small-height 0 0 width height)
               (win32-checked (delete-graphics small-graphics))
               (setf small-graphics nil)

               ;; Upsample only inside the rounded widget and inherited ancestor clip.
               (win32-checked (create-path 1 out))
               (setf path (cffi:mem-ref out :pointer))
               (win32-add-rounded-clip-path path box radius)
               (win32-checked (save-graphics graphics state))
               (setf saved (cffi:mem-ref state :uint32))
               ;; Intersect with the current widget/ancestor clip.
               (win32-checked (clip-path graphics path 1))
               (win32-checked (interpolation-mode graphics 7))
               (win32-blit-image graphics small left top width height
                           0 0 small-width small-height))

          ;; Restore drawing state before releasing temporary GDI+ resources.
          (when saved (restore-graphics graphics saved))
          (when path (delete-path path))
          (when small-graphics (delete-graphics small-graphics))
          (when small (dispose-image small))
          (when snapshot (dispose-image snapshot))))))
  (values))

(fn (win32-pump-messages (values)) ((window win32-win-window))
  "Dispatch messages, finishing earlier edits before an IME transaction."
  (cffi:with-foreign-object (message '(:struct message))
    (loop :while
          (plusp (peek-message message (win32-win-window-handle window) 0 0 0)) :do
          ;; Commit before a following pointer event can change its selection.
          (when (find :composition (win32-win-window-events window)
                      :key #'event-kind)
            (return))
          ;; The next frame publishes the caret/model resulting from these
          ;; events before the IME takes its replacement snapshot.
          (when (and (win32-win-window-events window)
                     (member (cffi:foreign-slot-value
                              message '(:struct message) 'message)
                             '(#x10d #x10f)))
            (return))
          (unless (plusp (peek-message message
                          (win32-win-window-handle window) 0 0 1))
            (return))
          (translate-message message)
          (dispatch-message message)))
  (when (win32-win-window-error window) (error (win32-win-window-error window)))
  (values))

(fn (wait-win32 (values)) ((window win32-win-window) (context backend) input)
  "Wait for Windows input or the next frame deadline."
  (loop
   (win32-pump-messages window)
   (let ((delay (backend-wait context input)))
     (when (or (zerop delay) (win32-win-window-events window)
               (win32-win-window-redraw-p window) (win32-win-window-quit window))
       (return))
     (wait-messages 0 (cffi:null-pointer) (ceiling (* 1000 delay))
                    #x4ff 0)))
  (unless (win32-win-window-quit window) (backend-limit-rate context))
  (values))

(fn (win32-render-frame backend)
    ((window win32-win-window) (renderer renderer) (context backend)
     (draw function))
  "Build and paint one application frame into WINDOW's backing surface."
  (cffi:with-foreign-object (rect :int 4)
    (unless (plusp (client-rect (win32-win-window-handle window) rect))
      (error 'backend-error
             :backend :win32
             :operation :render-frame
             :format-control "GetClientRect failed."))
    (let ((width (max 1 (cffi:mem-aref rect :int 2)))
          (height (max 1 (cffi:mem-aref rect :int 3))))
      (unless (and (= width (win32-win-window-width window))
                   (= height (win32-win-window-height window)))
        (win32-resize-buffer window width height))))
  (backend-update context (win32-win-window-width window) (win32-win-window-height window) draw :events (nreverse (shiftf (win32-win-window-events window) nil)))
  (win32-sync-ime window context)
  (win32-checked (reset-clip (win32-win-window-graphics window)))
  (win32-checked (clear-graphics (win32-win-window-graphics window) #xff202532))
  (when (win32-win-window-tracking-p window) (win32-update-cursor window))
  (backend-draw context renderer)
  (win32-checked (flush-graphics (win32-win-window-graphics window) 1))
  (let ((dc (win32-nonnull (get-dc (win32-win-window-handle window)))))
    (unwind-protect
         (unless (plusp
                  (bit-blt dc 0 0 (win32-win-window-width window)
                           (win32-win-window-height window) (win32-win-window-dc window)
                           0 0 #x00cc0020))
           (error 'backend-error
                  :backend :win32
                  :operation :render-frame
                  :format-control "BitBlt failed."))
      (release-dc (win32-win-window-handle window) dc)))
  context)

(fn (win32-register-window-class (eql t))
    ((class-name string))
  "Register a unique Win32 window class, releasing its temporary UTF-16 name."
  (cffi:with-foreign-object (class '(:struct window-class))
    (loop :for i :below
          (cffi:foreign-type-size '(:struct window-class)) :do
          (setf (cffi:mem-aref class :uint8 i) 0))
    (cffi:with-foreign-slots
        ((procedure cursor name instance) class (:struct window-class))
      (setf procedure (cffi:callback window-procedure)
            cursor (load-cursor (cffi:null-pointer)
                                (cffi:make-pointer 32512))
            name (cffi:foreign-string-alloc class-name
                                            :encoding :utf-16le)
            instance (module-handle (cffi:null-pointer)))
      (unwind-protect
           (unless (plusp (register-class class))
             (error 'backend-error
                    :backend :win32
                    :operation :run-win32
                    :format-control "RegisterClassW failed."))
        (cffi:foreign-string-free name)))
    t))

(defstruct (win32-win-renderer (:include renderer) (:constructor win32-make-win-renderer) (:copier win32-copy-win-renderer)) (window nil :type (or null win32-win-window)))
(defmethod renderer-polygons ((renderer win32-win-renderer) paths color alpha)
  (win32-draw-polygons (win32-win-renderer-window renderer) paths color alpha))
(defmethod renderer-clip ((renderer win32-win-renderer) box)
  (win32-clip-window (win32-win-renderer-window renderer) box))
(defmethod renderer-backdrop-effect ((renderer win32-win-renderer) box radius blur)
  (win32-blur-backdrop (win32-win-renderer-window renderer) box radius blur))

(fn (win32-run-win32-frames backend)
    ((window win32-win-window) (font font) (draw function) interactive)
  "Create renderer callbacks and process Windows messages and application frames."
  (let* ((renderer
          (win32-make-win-renderer :font font :window window))
         (context
          (backend-create *backend-kind* renderer :paste (lambda (receive)
                                        (win32-paste-text (win32-win-window-handle window)
                                                    receive)) :copy (lambda (text)
                                 (win32-copy-text
                                  (win32-win-window-handle window) text)))))
    (setf (win32-win-window-context window) context)
    (when *win32-window-hook* (funcall *win32-window-hook* window))
    (loop
     (win32-pump-messages window)
     (when (win32-win-window-error window) (error (win32-win-window-error window)))
     (let ((input (win32-win-window-events window)))
       (setf (win32-win-window-redraw-p window) nil)
       (win32-render-frame window renderer context draw)
       (unless interactive (return context))
       (when (backend-close-p context (shiftf (win32-win-window-quit window) nil))
         (return context))
       (wait-win32 window context input)))))

(fn (win32-start-gdi-plus integer)
    ()
  "Start GDI+ and return its shutdown token."
  (cffi:with-foreign-objects
      ((input '(:struct startup-input)) (out :uintptr))
    (loop :for i :below
          (cffi:foreign-type-size '(:struct startup-input)) :do
          (setf (cffi:mem-aref input :uint8 i) 0))
    (setf (cffi:foreign-slot-value input
                                   '(:struct startup-input) 'version) 1)
    (win32-checked (startup out input (cffi:null-pointer)))
    (cffi:mem-ref out :uintptr)))

(defmethod backend-run ((name (eql :win32)) draw
                        &key title width height (interactive t))
  "Open a Win32 window and run the shared DRAW callback; INTERACTIVE NIL renders a single frame."
  (let ((window (win32-make-win-window))
        (font nil)
        (token nil)
        (registered nil)
        (*unit* 8)
        (instance (module-handle (cffi:null-pointer)))
        (class-name (format nil "LUI-~D" (incf *win32-class-counter*))))
    (cffi:with-foreign-string (name class-name :encoding :utf-16le)
      (unwind-protect
           (progn

             ;; Register a private window class and allocate the requested client area.
             (setf token (win32-start-gdi-plus))
             (setf registered (win32-register-window-class class-name))
             (cffi:with-foreign-string (caption title :encoding :utf-16le)
               (cffi:with-foreign-object (rect :int 4)
                 (setf (cffi:mem-aref rect :int 0) 0
                       (cffi:mem-aref rect :int 1) 0
                       (cffi:mem-aref rect :int 2) (or width 720)
                       (cffi:mem-aref rect :int 3) (or height 520))
                 (unless (plusp (adjust-rect rect #x00cf0000 0))
                   (error 'backend-error
                          :backend :win32
                          :operation :run-win32
                          :format-control "AdjustWindowRect failed."))
                 (setf (win32-win-window-handle window)
                       (win32-nonnull
                        (create-window 0 name caption #x00cf0000
                                       80 80
                                       (- (cffi:mem-aref rect :int 2)
                                          (cffi:mem-aref rect :int 0))
                                       (- (cffi:mem-aref rect :int 3)
                                          (cffi:mem-aref rect :int 1))
                                       (cffi:null-pointer)
                                       (cffi:null-pointer) instance
                                       (cffi:null-pointer))))))

             ;; Publish the handle for callbacks, then enter the normal frame loop.
             (setf (gethash (cffi:pointer-address (win32-win-window-handle window))
                            *win32-windows*) window
                            font (font-open))
             (show-window (win32-win-window-handle window) 5)
             (win32-run-win32-frames window font draw interactive))

        ;; Unwind in ownership order, even when window or font setup failed.
        (when font (font-close font))
        (win32-free-buffer window)
        (unless (cffi:null-pointer-p (win32-win-window-handle window))
          (destroy-window (win32-win-window-handle window))
          (remhash (cffi:pointer-address (win32-win-window-handle window))
                   *win32-windows*))
        (when registered (unregister-class name instance))
        (when token (shutdown token))))))

(pushnew :win32 *backend-names*)
