(in-package #:lui)

(defstruct input-session
  "Browser input resources and gesture state owned by one mounted application."
  (host nil :type t)
  (canvas nil :type t)
  (context (make-context) :type context)
  (queue #'identity :type function)
  (page-scroll-p nil :type boolean)
  (scroll-page nil :type (or null function))
  (sink nil :type t)
  (listeners nil :type list)
  (pending nil :type list)
  (pending-root nil :type (or null element))
  (pointer nil :type t)
  (touch-start nil :type list)
  (touch-motion nil :type symbol)
  (touch-y nil :type (or null real))
  (touch-native nil :type t)
  (touch-time nil :type (or null real))
  (touch-velocity 0 :type real)
  (composing nil :type boolean)
  (modifiers 0 :type (unsigned-byte 4))
  (alive t :type boolean)
  (old-copy nil :type (or null function))
  (old-tab nil :type t)
  (old-touch nil :type t)
  (old-cursor nil :type t))

(fn (input-listen (values))
    ((session input-session) node (name string) (handler function))
  "Register a session event handler and retain its callback for cleanup."
  (let ((options (lui.backend:ecl-new #j:Object))
        (callback (lambda (event) (funcall handler session event))))
    (setf (lui.backend:ecl-oget options "passive") #j:false)
    ((lui.backend:ecl-oget node "addEventListener")
     (lui.backend:ecl-jsstring name) callback options)
    (push (list node name callback) (input-session-listeners session)))
  (values))

(fn (pending-session-context context) ((session input-session))
  "Resolve pending input against the current completed frame."
  (let ((context (input-session-context session)))
    (unless (eq (input-session-pending-root session) (context-root context))
      (setf (input-session-pending session) nil
            (input-session-pending-root session) (context-root context)))
    (pending-input-context context (input-session-pending session))))

(fn (input-send t)
    ((session input-session) event)
  "Queue input only while the session is alive, retaining pending focus changes."
  (when (input-session-alive session)
    (pending-session-context session)
    (push event (input-session-pending session))
    (funcall (input-session-queue session) event)))

(fn (input-stop t)
    (event)
  "Prevent the browser default action for an input event."
  ((lui.backend:ecl-oget event "preventDefault")))

(fn (input-flag boolean)
    (event (name string))
  "Read a JavaScript event flag as a Lisp boolean."
  (lui.backend:ecl-clbool (lui.backend:ecl-oget event name)))

(fn (input-focus-without-scroll t)
    (element)
  "Focus a native input element without moving its scroll container."
  (let ((options (lui.backend:ecl-new #j:Object)))
    (setf (lui.backend:ecl-oget options "preventScroll") #j:true)
    ((lui.backend:ecl-oget element "focus") options)))

(fn (input-release t)
    ((session input-session))
  "Release the session's captured pointer if capture is still held."
  (let ((id (input-session-pointer session)))
    (setf (input-session-pointer session) nil)
    (when (and id (lui.backend:ecl-clbool
                   ((lui.backend:ecl-oget (input-session-canvas session) "hasPointerCapture")
                    id)))
      ((lui.backend:ecl-oget (input-session-canvas session) "releasePointerCapture")
       id))))

(fn (input-cancel t)
    ((session input-session))
  "Cancel gesture state, release capture, and queue a cancellation event."
  (setf (input-session-touch-start session) nil
        (input-session-touch-motion session) nil
        (input-session-touch-y session) nil)
  (input-release session)
  (input-send session (event-make :kind :cancel :buttons 0)))

(fn (input-current-p boolean)
    ((session input-session) event)
  "Test whether EVENT belongs to the session's current pointer."
  (or (null (input-session-pointer session))
      (eql (input-session-pointer session) (lui.backend:ecl-oget event
                                                 "pointerId"))))

(fn (input-position-event event)
    ((session input-session) event kind &rest arguments)
  "Translate browser client coordinates into a LUI event relative to the host."
  (let ((rect ((lui.backend:ecl-oget (input-session-host session) "getBoundingClientRect"))))
    (apply #'event-make :kind kind
           :x (- (lui.backend:ecl-oget event "clientX")
                 (lui.backend:ecl-oget rect "left"))
           :y (- (lui.backend:ecl-oget event "clientY")
                 (lui.backend:ecl-oget rect "top")) arguments)))

(fn (input-pointer-event t)
    ((session input-session) event kind)
  "Queue pointer input and update the canvas cursor for its target."
  (let ((input (input-position-event session
                                     event kind
                                     :buttons (lui.backend:ecl-oget event "buttons")
                                     :button (if (= 2 (lui.backend:ecl-oget event "button"))
                                                 :secondary
                                                 ;; else
                                                 :primary)
                                     :clicks (max 1 (lui.backend:ecl-oget event "detail")))))
    (setf (lui.backend:ecl-oget (input-session-canvas session) "style" "cursor")
          (lui.backend:ecl-jsstring
           (case (cursor-at (input-session-context session) (event-x input)
                            (event-y input))
             (:pointer "pointer") (:text "text")
             (:not-allowed "not-allowed")
             (:resize-horizontal "ew-resize")
             (:resize-vertical "ns-resize")
             (otherwise "default"))))
    (input-send session input)))

(fn (input-text t)
    ((session input-session) value)
  "Queue nonempty text supplied by browser editing or clipboard events."
  (when (and value (not (eq value #j:null))
             (not (eq value #j:undefined)))
    (let ((value (lui.backend:ecl-clstring value)))
      (unless (zerop (length value))
        (input-send session
                    (event-make :kind :text :value value
                                :modifiers (input-session-modifiers session)))))))

(fn (dispose-input-session t) ((session input-session))
  "Remove listeners and the IME sink once, restoring the canvas and clipboard callback."
  (when (input-session-alive session)
    (input-cancel session)
    (setf (input-session-alive session) nil)
    (dolist (listener (input-session-listeners session))
      (destructuring-bind (node name callback) listener
        ((lui.backend:ecl-oget node "removeEventListener")
         (lui.backend:ecl-jsstring name) callback)))
    ((lui.backend:ecl-oget (input-session-sink session) "remove"))
    (if (eq (input-session-old-tab session) #j:null)
        ((lui.backend:ecl-oget (input-session-canvas session) "removeAttribute") #j"tabindex")
        ;; else
        ((lui.backend:ecl-oget (input-session-canvas session) "setAttribute") #j"tabindex"
         (input-session-old-tab session)))
    (setf (lui.backend:ecl-oget (input-session-canvas session) "style"
                "touchAction") (input-session-old-touch session)
                (lui.backend:ecl-oget (input-session-canvas session)
                      "style" "cursor")
                (input-session-old-cursor session))
    (setf (input-session-listeners session) nil (context-copy
                                                 (input-session-context
                                                  session))
          (input-session-old-copy session))))

(fn (configure-input-session (values)) ((session input-session))
  "Install the shared IME sink and clipboard writer for the session."
  ((lui.backend:ecl-oget (input-session-sink session) "setAttribute") #j"aria-label"
   #j"Text input")
  (setf (lui.backend:ecl-oget (input-session-sink session) "tabIndex") -1
        (lui.backend:ecl-oget (input-session-sink session) "style" "cssText")
        #j"position:absolute;left:0;top:0;width:1px;height:1px;opacity:0;pointer-events:none"
        (lui.backend:ecl-oget (input-session-canvas session) "tabIndex") 0
        (lui.backend:ecl-oget (input-session-canvas session) "style" "touchAction")
        (if (input-session-page-scroll-p session) #j"pinch-zoom" #j"none"))
  ((lui.backend:ecl-oget (input-session-host session) "appendChild")
   (input-session-sink session))
  (setf (context-copy (input-session-context session))
        (lambda (value)
          (let ((clipboard (lui.backend:ecl-oget #j:navigator "clipboard")))
            (unless (eq clipboard #j:undefined)
              (let ((promise ((lui.backend:ecl-oget clipboard "writeText")
                              (lui.backend:ecl-jsstring value))))
                ((lui.backend:ecl-oget promise "catch")
                 (lambda (error) (declare (ignore error)))))))))
  (values))

(fn (listen-input-session (values)) ((session input-session))
  "Register pointer, keyboard, composition, clipboard, and focus listeners."
  (flet ((attach (node bindings)
           (dolist (binding bindings)
             (input-listen session node (car binding)
                           (symbol-function (cdr binding))))))
    (attach (input-session-canvas session)
            '(("focus" . handle-browser-focus)
              ("pointerleave" . handle-browser-pointerleave)))
    (attach (input-session-host session)
            '(("contextmenu" . handle-browser-contextmenu)
              ("pointerdown" . handle-browser-pointerdown)
              ("pointermove" . handle-browser-pointermove)
              ("pointerup" . handle-browser-pointerup)
              ("pointercancel" . handle-browser-cancel)
              ("lostpointercapture" . handle-browser-cancel)
              ("wheel" . handle-browser-wheel)
              ("keydown" . handle-browser-keydown)))
    (attach (input-session-sink session)
            '(("compositionstart" . handle-browser-compositionstart)
              ("compositionend" . handle-browser-compositionend)
              ("beforeinput" . handle-browser-beforeinput)
              ("input" . handle-browser-input)
              ("paste" . handle-browser-paste)
              ("copy" . handle-browser-clipboard)
              ("cut" . handle-browser-clipboard)
              ("blur" . handle-browser-blur))))
  (input-listen session #j:window "blur" #'handle-browser-window-blur)
  (values))

(fn (handle-browser-focus t)
    ((session input-session) event)
  "Handle the browser focus event for this input session."
  (declare (ignore event))
  (unless (input-session-page-scroll-p session)
    (input-focus-without-scroll (input-session-sink session))))

(fn (handle-browser-contextmenu t) ((session input-session) event)
  "Replace the browser menu only when a widget supplies a LUI context menu."
  (let ((input (input-position-event session event :press :button :secondary)))
    (when (%context-menu-at-p (input-session-context session)
                                  (event-x input) (event-y input))
      (input-stop event)
      (input-send session input)))
  t)

(fn (handle-browser-pointerdown t)
    ((session input-session) event)
  "Handle the browser pointerdown event for this input session."
  (when (= 2 (lui.backend:ecl-oget event "button"))
    (let ((input (input-position-event session event :press)))
      (when (%context-menu-at-p (input-session-context session)
                                    (event-x input) (event-y input))
        (return-from handle-browser-pointerdown t))))
  (when (and (input-current-p session event)
             (or (eq (lui.backend:ecl-oget event "target") (input-session-canvas
                                            session))
                 (and (input-session-page-scroll-p session)
                      (not (eq (lui.backend:ecl-oget event "target")
                               (input-session-sink session)))
                      (equal (lui.backend:ecl-oget event "pointerType") #j"touch"))))
    (setf (input-session-touch-native session)
          (not (eq (lui.backend:ecl-oget event "target") (input-session-canvas session))))
    (let ((touch (and (input-session-page-scroll-p session)
                      (equal (lui.backend:ecl-oget event "pointerType") #j"touch"))))
      (when touch (funcall (input-session-scroll-page session) 0))
      (setf (input-session-touch-start session) (when touch
                                                  (cons (lui.backend:ecl-oget event "clientX")
                                                        (lui.backend:ecl-oget event
                                                              "clientY"))))
      ;; Suppress the compatibility mouse click that would refocus
      ;; the canvas after we focus the editor.
      (setf (input-session-touch-time session) (lui.backend:ecl-oget event "timeStamp")
            (input-session-touch-velocity session) 0
            (input-session-touch-motion session) (when touch :pending)
            (input-session-touch-y session) (when touch (lui.backend:ecl-oget event
                                                              "clientY")))
      (unless (input-session-touch-native session) (input-stop event))
      (unless touch (input-focus-without-scroll (input-session-sink
                                                 session)))
      (setf (input-session-pointer session) (lui.backend:ecl-oget event "pointerId"))
      (unless (input-session-touch-native session)
        ((lui.backend:ecl-oget (input-session-canvas session) "setPointerCapture")
         (input-session-pointer session))
        (input-pointer-event session event :press)))))

(fn (native-touch-selection-p boolean)
    ((session input-session) selection event)
  "Test whether this touch is extending native browser text selection."
  (and (input-session-touch-native session)
       (not (eq selection #j:null))
       (lui.backend:ecl-clbool
        ((lui.backend:ecl-oget selection "containsNode")
         (lui.backend:ecl-oget event "target") #j:true))
       (not (lui.backend:ecl-clbool
             (lui.backend:ecl-oget selection "isCollapsed")))))

(fn (resolve-touch-direction (values))
    ((session input-session) (dx real) (dy real))
  "Resolve a pending gesture direction and cancel control activation when it becomes a pan."
  (when (and (eq (input-session-touch-motion session) :pending)
             (>= (max (abs dx) (abs dy)) 8))
    (setf (input-session-touch-motion session)
          (if (and (input-session-scroll-page session) (> (abs dy) (abs dx)))
              :pan
              ;; else
              :horizontal))
    (when (and (eq (input-session-touch-motion session) :pan)
               (not
                (input-session-touch-native session)))
      (input-send session (event-make :kind :cancel :buttons 0))))
  (values))

(fn (handle-touch-move t) ((session input-session) (event t))
  "Resolve a touch gesture and route it to page panning or control dragging."
  (let* ((x (lui.backend:ecl-oget event "clientX"))
         (y (lui.backend:ecl-oget event "clientY"))
         (dx (- x (car (input-session-touch-start session))))
         (dy (- y (cdr (input-session-touch-start session))))
         (selection (#j:window:getSelection))
         (selecting (native-touch-selection-p session selection event)))
    ;; Wait for a direction; native text selection takes precedence over drag.
    (when selecting
      (setf (input-session-touch-motion session) :selection))
    (resolve-touch-direction session dx dy)

    (case (input-session-touch-motion session)
      (:pan
       (input-stop event)
       (let ((elapsed (- (lui.backend:ecl-oget event "timeStamp")
                         (input-session-touch-time session)))
             (distance (- (input-session-touch-y session) y)))
         (when (plusp elapsed)
           (setf (input-session-touch-velocity session) (/ distance elapsed)))
         (funcall (input-session-scroll-page session) distance)))

      (:horizontal
       (unless (input-session-touch-native session)
         (input-pointer-event session event :move)))
      (otherwise nil))

    ;; Keep the last resolved sample for the next movement and release fling.
    (unless (eq (input-session-touch-motion session) :pending)
      (setf (input-session-touch-y session) y
            (input-session-touch-time session) (lui.backend:ecl-oget event "timeStamp")))))

(fn (handle-browser-pointermove t)
    ((session input-session) event)
  "Handle the browser pointermove event for this input session."
  (unless (and (input-current-p session event)
               (or (input-session-pointer session)
                   (eq (lui.backend:ecl-oget event "target") (input-session-canvas session))))
    (return-from handle-browser-pointermove nil))

  (if (input-session-touch-start session)
      (handle-touch-move session event)
      ;; else
      (input-pointer-event session event :move)))

(fn (handle-browser-pointerup t)
    ((session input-session) event)
  "Handle the browser pointerup event for this input session."
  (when (and (input-session-pointer session) (input-current-p session event))

    ;; Finish a page pan with velocity only when its last sample is recent.
    (when (eq (input-session-touch-motion session) :pan)
      (funcall (input-session-scroll-page session) 0
               (if (< (- (lui.backend:ecl-oget event "timeStamp")
                         (input-session-touch-time session)) 100)
                   (input-session-touch-velocity session)
                   ;; else
                   0)))

    ;; Native selection and page pans must not activate the pressed control.
    (unless (or (input-session-touch-native session)
                (eq
                 (input-session-touch-motion session) :pan))
      (input-pointer-event session event :release))

    ;; A tap focuses the editing sink without moving the browser page.
    (when (and (not (input-session-touch-native session))
               (not
                (eq
                 (input-session-touch-motion session) :pan))
               (input-session-touch-start session)
               (< (abs (-
                        (car
                         (input-session-touch-start session))
                        (lui.backend:ecl-oget event "clientX"))) 8)
               (< (abs (-
                        (cdr
                         (input-session-touch-start session))
                        (lui.backend:ecl-oget event "clientY"))) 8))
      (let ((input (pending-session-context session))
            (position
                                                       (input-position-event
                                                        session event
                                                        :release)))
        (input-focus-without-scroll (if
                                     (and (text-field-focused-p input)
                                          (equal (context-focus input)
                                                 (hit input
                                                                 (event-x
                                                                  position)
                                                                 (event-y
                                                                  position))))
                                     (input-session-sink session)
                                     ;; else
                                     (input-session-canvas session)))))

    ;; Clear gesture state before releasing native pointer capture.
    (setf (input-session-touch-start session) nil
          (input-session-touch-motion session) nil
          (input-session-touch-y session) nil
          (input-session-touch-native session) nil)
    (input-release session)))

(fn (handle-browser-cancel t)
    ((session input-session) event)
  "Handle pointer capture cancellation."
  (when (and (input-session-pointer session) (input-current-p session event))
    (input-cancel session)))

(fn (handle-browser-pointerleave t)
    ((session input-session) event)
  "Handle the browser pointerleave event for this input session."
  (unless (input-session-pointer session) (input-pointer-event session event
                                                               :move)))

(fn (handle-browser-wheel t)
    ((session input-session) event)
  "Handle the browser wheel event for this input session."
  (unless (and (input-session-page-scroll-p session) (input-flag event "ctrlKey"))
    (input-stop event)
    (let* ((mode (lui.backend:ecl-oget event "deltaMode"))
           (delta (lui.backend:ecl-oget event "deltaY"))
           (pixels (* delta (case mode
                              (1 16)
                              (2 (context-height (input-session-context
                                                  session)))
                              (otherwise 1)))))
      (if (and (input-session-page-scroll-p session)
               (input-session-scroll-page session))
          (funcall (input-session-scroll-page session) pixels)
          ;; else
          (input-send session (input-position-event session
                                                    event :scroll
                                                    :scroll-mode
                                                    (if
                                                     (and
                                                      (zerop
                                                       mode)
                                                      (<
                                                       (abs
                                                        delta) 20))
                                                     :immediate
                                                        ;; else
                                                        :smooth)
                                                    :value pixels))))))

(fn (browser-key-command symbol)
    ((key string) editing meta control alt shift)
  "Resolve Readline commands and browser navigation key names."
  (or (when (and editing (not meta)
                 (not (and control alt)))
        (readline-key key :control control
                      :alt alt :shift shift))
      (cdr (assoc key
                  '(("ArrowLeft" . lui.key:left)
                    ("ArrowRight" . lui.key:right)
                    ("ArrowUp" . lui.key:up)
                    ("ArrowDown" . lui.key:down)
                    ("Home" . lui.key:home) ("End" . lui.key:end)
                    ("PageUp" . lui.key:page-up)
                    ("PageDown" . lui.key:page-down)
                    ("Backspace" . lui.key:backspace)
                    ("Delete" . lui.key:delete)
                    ("Escape" . lui.key:escape))
                  :test #'string=))))

(fn (send-browser-key t)
    ((session input-session) (event t) (key lui.key:key))
  "Queue a translated key while suppressing its duplicate browser action."
  (input-stop event)
  (input-send session (event-make :kind :key :key key)))

(fn (browser-menu-key boolean)
    ((session input-session) (event t) (key string) (context context))
  "Handle menu keys while preserving browser actions on unconfigured targets."
  (let ((translated (cond ((string= key "ContextMenu") lui.key:kb-menu)
                          ((string= key "F10") lui.key:f10))))
    (when translated
      (when (and (or (eq translated lui.key:kb-menu)
                     (= *event-modifiers* 1))
                 (%context-menu-focus-p context))
        (send-browser-key session event translated))
      t)))

(fn (browser-key-target-p boolean) ((session input-session) (event t))
  "Accept input from this canvas/editor outside composition sessions."
  (and (or (eq (lui.backend:ecl-oget event "target") (input-session-canvas session))
           (eq (lui.backend:ecl-oget event "target") (input-session-sink session)))
       (not (input-session-composing session))
       (not (input-flag event "isComposing"))
       (not (eql 229 (lui.backend:ecl-oget event "keyCode")))))

(fn (handle-browser-keydown t)
    ((session input-session) event)
  "Handle the browser keydown event for this input session."

  ;; Leave composition and keys from other DOM elements to the browser.
  (when (browser-key-target-p session event)
    (let* ((key (lui.backend:ecl-clstring
                 (lui.backend:ecl-oget event "key")))
           (control (input-flag event "ctrlKey"))
           (alt (input-flag event "altKey"))
           (meta (input-flag event "metaKey"))
           (shift (input-flag event "shiftKey"))
           (*event-modifiers* (modifier-mask shift control alt meta))
           (input (pending-session-context session))
           (editing (text-field-focused-p input))
           ;; Shift extends an editor selection instead of changing ordinary movement.
           (command
            (browser-key-command key editing meta control alt shift))
           (shortcut (unless command
                       (modified-character-key key *event-modifiers*))))
      (setf (input-session-modifiers session) *event-modifiers*)
      (cond
        ;; Unconfigured targets retain the browser's keyboard context menu.
        ((browser-menu-key session event key input))

        ;; Clipboard shortcuts must reach browser clipboard events.
        ((and editing (or control meta) (not alt)
              (member (string-downcase key) '("c" "v" "x")
                      :test #'string=)))

        ;; Custom controls receive chords instead of browser default actions.
        (shortcut (send-browser-key session event shortcut))

        ;; Route navigation and activation while suppressing duplicate DOM actions.
        ((string= key "Tab")
         (input-stop event)
         (input-send session (event-make :kind :tab
                                         :key (when shift lui.key:backward))))
        ((or (string= key "Enter")
             (and (string= key " ")
                  (activation-focused-p input)))
         (input-stop event)
         (input-send session (event-make :kind
                                         :activate
                                         :key (if (string= key "Enter")
                                                  lui.key:enter nil))))
        (command
         (input-stop event)
         (input-send session (event-make
                              :kind :key
                              :key (if (and editing shift)
                                       (case command
                                         (lui.key:left lui.key:shift-left)
                                         (lui.key:right lui.key:shift-right)
                                         (lui.key:home lui.key:shift-home)
                                         (lui.key:end lui.key:shift-end)
                                         (otherwise command))

                                       ;; else
                                       command))))))))

(fn (handle-browser-compositionstart t)
    ((session input-session) event)
  "Handle the browser compositionstart event for this input session."
  (declare (ignore event))
  (setf (input-session-composing session) t))

(fn (handle-browser-compositionend t)
    ((session input-session) event)
  "Handle the browser compositionend event for this input session."
  (setf (input-session-composing session) nil)
  (input-text session (lui.backend:ecl-oget event "data"))
  (setf (lui.backend:ecl-oget (input-session-sink session) "value") #j""))

(fn (handle-browser-beforeinput t)
    ((session input-session) event)
  "Handle the browser beforeinput event for this input session."
  (unless (or (input-session-composing session) (input-flag event "isComposing"))
    (input-stop event)
    ;; Composition text was committed by COMPOSITIONEND.
    (unless (member
             (lui.backend:ecl-clstring
              (lui.backend:ecl-oget event "inputType"))
             '("insertCompositionText" "insertFromComposition"
               "insertFromPaste") :test #'string=)
      (input-text session (lui.backend:ecl-oget event "data")))))

(fn (handle-browser-input t)
    ((session input-session) event)
  "Handle the browser input event for this input session."
  (declare (ignore event))
  (unless (input-session-composing session)
    (setf (lui.backend:ecl-oget (input-session-sink session) "value") #j"")))

(fn (handle-browser-paste t)
    ((session input-session) event)
  "Handle the browser paste event for this input session."
  (input-stop event)
  (input-text session ((lui.backend:ecl-oget event "clipboardData" "getData")
                       #j"text/plain")))

(fn (handle-browser-clipboard t)
    ((session input-session) event)
  "Handle browser copy and cut using the shared LUI selection."
  (input-stop event)
  ;; Shared selection handling owns both editor and label text.
  (let ((nodes (%selectable-nodes (input-session-context session)))
        (copied nil))
    (let ((original (context-copy (input-session-context session))))
      (unwind-protect
           (progn
             (setf (context-copy (input-session-context session))
                   (lambda (value)
                     (setf copied t)
                     ((lui.backend:ecl-oget
                       event "clipboardData" "setData")
                      #j"text/plain"
                      (lui.backend:ecl-jsstring value))))
             (%copy-selection
              (input-session-context session) nodes
              (or (context-selection (input-session-context session))
                  (%make-text-selection))))
        (setf (context-copy (input-session-context session)) original)))
    (when (and copied (text-field-focused-p (input-session-context session))
               (string= "cut"
                        (lui.backend:ecl-clstring
                         (lui.backend:ecl-oget event "type"))))
      (let ((state (gethash (context-focus (input-session-context session))
                            (context-state (input-session-context session)))))
        (when (and (typep state 'edit-state)
                   (/= (edit-state-anchor state)
                       (edit-state-cursor state)))
          (input-send session (event-make :kind :key
                                          :key lui.key:backspace)))))))

(fn (handle-browser-blur t)
    ((session input-session) event)
  "Handle the browser blur event for this input session."
  (declare (ignore event))
  (setf (input-session-composing session) nil)
  (setf (lui.backend:ecl-oget (input-session-sink session) "value") #j"")
  (input-cancel session))

(fn (handle-browser-window-blur t)
    ((session input-session) event)
  "Handle the browser blur event for this input session."
  (declare (ignore event)) (input-cancel session))

(fn (install-input function)
    (host canvas (context context) (queue function) &key page-scroll-p
                                                      scroll-page)
  "Install canvas input and one shared IME sink. Return an idempotent cleanup."
  (let ((session (make-input-session :host host :canvas canvas :context
                                     context
                                     :queue queue :page-scroll-p page-scroll-p
                                     :scroll-page scroll-page
                                     :sink (#j:document:createElement #j"textarea")
                                     :pending-root (context-root context)
                                     :old-copy (context-copy context)
                                     :old-tab ((lui.backend:ecl-oget canvas "getAttribute")
                                               #j"tabindex")
                                     :old-touch (lui.backend:ecl-oget canvas "style"
                                                      "touchAction")
                                     :old-cursor (lui.backend:ecl-oget canvas
                                                       "style" "cursor"))))
    (configure-input-session session)
    (listen-input-session session)
    (values (lambda () (dispose-input-session session)))))

(defmethod backend-accessibility ((context context) canvas)
  "Describe the focused canvas control through the shared browser input sink."
  (let* ((host (lui.backend:ecl-oget canvas "parentNode"))
         (sink ((lui.backend:ecl-oget host "querySelector") #j"textarea"))
         (node (gethash (context-focus context)
                        (context-ids context)))
         (widget (when node (element-content node))))
    (unless (eq sink #j:null)
      (let ((label
             (cond
               ((and node (element-clickable-p node))
                (or (element-accessible-name node)
                    (princ-to-string
                     (widget-key (context-focus context)))))
               ((widget-p widget)
                (or (widget-accessible-name widget)
                    (let ((text (widget-text widget)))
                      (if (plusp (length text)) text
                          ;; else
                          (princ-to-string
                           (widget-key (context-focus context)))))))
               (t "Canvas application")))
            (value (if (and widget (widget-p widget)
                            (eq (widget-kind widget) :text-field))
                       (widget-display-value widget)
                       ;; else
                       "")))
        (setf (lui.backend:ecl-oget sink "spellcheck")
              (if (and (widget-p widget) (widget-password-p widget))
                  #j:false
                  ;; else
                  #j:true))
        ((lui.backend:ecl-oget sink "setAttribute") #j"autocorrect" #j"off")
        ((lui.backend:ecl-oget sink "setAttribute") #j"autocapitalize" #j"off")
        ((lui.backend:ecl-oget sink "setAttribute") #j"aria-label"
         (lui.backend:ecl-jsstring label))
        ((lui.backend:ecl-oget sink "setAttribute") #j"aria-valuetext"
         (lui.backend:ecl-jsstring value))
        ((lui.backend:ecl-oget canvas "setAttribute") #j"aria-label"
         (lui.backend:ecl-jsstring label))))))
