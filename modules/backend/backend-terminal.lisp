(defpackage #:lui.terminal
  (:use #:cl #:%lui.fn #:lui.geometry #:lui.runtime #:lui.session)
  (:import-from #:uncursed #:character-width)
  (:export #:*rect* #:%run-terminal #:character-width #:terminal-text-width #:text-lines #:cell-edge #:make-buffer #:cell-style #:cell-visible-p #:paint-character #:slice-cells #:input #:input-events #:screen-cursor #:terminal-screen))

(in-package #:lui.terminal)

(fn (terminal-text-width integer) ((text string))
  "Return the terminal cell width of TEXT, including wide characters."
  (uncursed:display-width text))

(fn (text-lines (vector string)) ((text string) width)
  "Wrap TEXT to WIDTH terminal cells; NIL preserves its explicit line breaks."
  (%lui.text:wrap-lines text (and width (max 1 (floor width)))
                       (lambda (string start end)
                         (loop :for index :from start :below end
                               :sum (character-width (char string index))))))

(defvar *rect*)

(fn (make-buffer array) ((width integer) (height integer))
  "Create a terminal cell array with WIDTH columns and HEIGHT rows."
  ;; Uncursed exposes drawing and redisplay, but buffer construction is internal.
  (let ((buffer (make-array (list height width))))
    (uncursed::clear-buffer buffer)
    buffer))

(fn (cell-style uncursed:style) (foreground background &optional bold
                                                         underline)
  "Construct an uncursed style from foreground, background, and emphasis options."
  (flet ((color (value)
           (if (stringp value)
               (and (= (length value) 7) (char= (char value 0) #\#)
                    (parse-integer value :start 1 :radix 16))

               ;; else
               value)))
    (uncursed:make-style :fg (color foreground) :bg (color background)
                         :boldp bold :underlinep underline)))


(fn (cell-edge integer) ((position real))
  "Snap every box and clip edge to the same nearest terminal-cell boundary."
  (floor (+ position 0.5f0)))

(fn (cell-visible-p boolean) ((clip box) (x integer) (y integer)
                              (width integer))
  "Test whether a cell span is contained in the solved clip rectangle."
  (and (>= x (cell-edge (box-x clip)))
       (<= (+ x width) (cell-edge (box-right clip)))
       (>= y (cell-edge (box-y clip)))
       (<= (1+ y) (cell-edge (box-bottom clip)))))

(fn (paint-character (or null integer)) ((cells array) style (row integer)
                                         (column integer)
                                         (left integer) (character character)
                                         (width integer))
  "Write a character and style into a visible terminal cell span."
  (when (or (plusp width) (> column left))
    (when (zerop width)
      (decf column)
      (when (and (> column left)
                 (zerop (length (uncursed::cell-string (aref cells row
                                                             column)))))
        (decf column)))
    (handler-bind ((uncursed:wide-char-overwrite-error
                    (lambda (condition) (declare (ignore condition))
                      (invoke-restart 'uncursed:overwrite-char))))
      (uncursed:put character (1+ row) (1+ column) *rect* style cells))))


(fn (terminal-line (or null string (eql :quit))) ((context session) buffer)
  "Read a fallback terminal command, update focus, and return text or a quit request."
  (loop :for char := (read-char-no-hang *standard-input* nil :eof)
        :do (cond ((or (eql char #\Newline) (eq char :eof))
                   (when (and (eq char :eof) (zerop (length buffer)))
                     (return :quit))
                   (return (prog1 (copy-seq buffer)
                             (setf (fill-pointer buffer) 0))))
                  (char (vector-push-extend char buffer))
                  (t (let ((delay (session-wait context)))
                       (when (zerop delay) (return nil))
                       (sleep (min delay 0.02f0)))))))

(fn (run-line-terminal session) ((draw function) &key title width height
                                                   (interactive t))
  "Plain snapshots and line-oriented input for redirected or limited terminals."
  (declare (ignore title))
  (let ((context (make-session :terminal))
        (*unit* 1)
        (events nil)
        (buffer (make-array 32 :element-type 'character
                            :adjustable t :fill-pointer 0))
        (width (or width 80))
        (height (or height 24)))
    (loop
     (update-session context width height draw :events events)
     (when interactive (format t "~C[H~C[2J" #\Escape #\Escape))
     (let ((cells (make-buffer width height)))
       (paint-session cells context)
       (write-string (buffer-string cells)))
     (finish-output)
     (unless interactive (return context))
     (when (session-close-p context) (return context))
     ;; Portable line-input fallback. Native terminal raw input is added separately.
     (let ((line (terminal-line context buffer)))
       (when (eq line :quit) (return context))
       (when (equal line ":quit")
         (when (session-close-p context t) (return context))
         (setf line nil))
       (limit-session-rate context)
       (setf events
             (cond ((null line) nil)
                   ((string= line ":next") (list (make-event :kind :tab)))
                   ((string= line "")
                    (list (make-event :kind :activate :key lui.key:enter)))
                   (t (list (make-event :kind :text :value line)))))))))

;; Terminal state, terminal capabilities and input decoding belong to uncursed.
(defstruct input
  (pending "" :type string)
  (escape-time nil)
  (events nil :type list)
  (quit-p nil :type boolean)
  (eof-p nil :type boolean))

(fn (show-cursor (values)) ()
  "Restore cursor visibility on the terminal output stream."
  ;; Uncursed has no visibility-only API; its shape API and terminfo
  ;; cnorm/cvvis also change blinking.
  ;; Visibility alone preserves the user's inherited shape and blink mode.
  (format *terminal-io* "~C[?25h" #\Escape)
  (values))

(fn (terminal-size (values integer integer)) ()
  "Return the terminal's current column and row counts."
  (let ((size (uncursed:terminal-dimensions)))
    (values (max 1 (cdr size)) (max 1 (car size)))))


(fn (editing-input-p boolean) ((input input) (context session))
  "Test whether the current input target is a text editor."
  (session-text-input-p (session-pending-input context (input-events input))))

(fn (key-event (values)) ((input input) (key lui.key:key))
  "Queue a semantic keyboard event in the terminal input state."
  (push (make-event :kind :key :key key) (input-events input))
  (values))


(fn (mouse-event (values))
    ((input input) (data uncursed:mouse-data) &optional context)
  "Translate terminal mouse coordinates, button state, and wheel actions into input."
  (let* ((button (uncursed:mouse-data-button data))
         (state (uncursed:mouse-data-state data))
         (wheel (member button '(:wheel-up :wheel-down)))
         (release (eq state :release))
         (move (or (eq state :drag) (eq button :hover))))
    (push (make-event
           :kind (cond (wheel :scroll) (release :release) (move :move)
                       (t :press))
           :x (- (uncursed:mouse-data-col data) 0.500001d0)
           :y (- (uncursed:mouse-data-row data) 0.500001d0)
           :button (if (eq button :right) :secondary :primary)
           :buttons (unless wheel
                      (if release 0
                          ;; else
                          (case button (:left 1) (:middle 4) (:right 2)
                                (otherwise 0))))
           :dragging-p (and move (eq button :left))
           :scroll-mode :smooth :value (if (eq button :wheel-down) 3 -3))
          (input-events input))
    (when (and context (eq button :left) (not release))
      (session-query context :terminal-slider input (first (input-events input)))))
  (values))

(fn (terminal-character-input (values))
    ((input input) (context session) (kind character))
  "Queue text or activate a focused client action on Space."
  (push (if (and (eql kind #\Space)
                 (session-activation-p
                  (session-pending-input context (input-events input))))
            (make-event :kind :activate)
            ;; else
            (make-event :kind :text :value (string kind)))
        (input-events input))
  (values))

(fn (terminal-key-name (or null string))
    (kind key)
  "Return the textual key name used by shared editor shortcut translation."
  (if (characterp kind) (string kind)
      ;; else
      (and key (symbol-name key))))

(fn (terminal-tab-p boolean)
    (kind control)
  "Recognize a literal tab or the terminal Control-I equivalent."
  (or (and (eql kind #\i) control) (eql kind #\Tab)))

(fn (terminal-quit-p boolean)
    (kind control)
  "Recognize Control-C and Control-Q as terminal session exit requests."
  (and control (characterp kind) (not (null
                                       (find kind "cq" :test #'char-equal)))))

(fn (terminal-navigation-key (or null lui.key:key))
    (kind)
  "Translate uncursed key names, including function keys, to LUI constants."
  (case kind
    (:left-arrow lui.key:left) (:right-arrow lui.key:right)
    (:up-arrow lui.key:up) (:down-arrow lui.key:down)
    (otherwise
     (let ((key (when (keywordp kind)
                  (find-symbol (symbol-name kind) :lui.key))))
       (when (typep key 'lui.key:key) key)))))

(fn (terminal-editor-key (or null lui.key:key))
    ((name (or null string)) (editing boolean) (modifiers integer))
  "Resolve editor commands without consuming chords on custom controls."
  (when (and name editing)
    (readline-key name :control (logtest modifiers 2)
                      :alt (logtest modifiers 4) :shift (logtest modifiers 1))))

(fn (terminal-selection-key lui.key:key)
    ((key lui.key:key) (editing boolean) (shift boolean))
  "Extend text selections while leaving custom-control navigation keys intact."
  (if (and editing shift)
      (case key
        (lui.key:left lui.key:shift-left) (lui.key:right lui.key:shift-right)
        (lui.key:home lui.key:shift-home) (lui.key:end lui.key:shift-end)
        (otherwise key))
      ;; else
      key))

(fn (decode-event (values)) ((input input) event (context session))
  "Translate an uncursed event into LUI input or terminal lifecycle state."
  (let* ((kind (uncursed:event-kind event))
         (control (uncursed:event-controlp event))
         (alt (uncursed:event-altp event))
         (shift (uncursed:event-shiftp event))
         (*event-modifiers* (modifier-mask shift control alt nil))
         (shortcut (modified-character-key
                    (if (characterp kind) (string kind) "")
                    *event-modifiers*))
         (key (terminal-navigation-key kind))
         (name (terminal-key-name kind key))
         (editing (editing-input-p input context))
         (command (terminal-editor-key name editing *event-modifiers*)))
    (cond
      ((uncursed:mouse-event-p event) (mouse-event input kind context))
      ((terminal-quit-p kind control)
       (setf (input-quit-p input) t))
      ((terminal-tab-p kind control)
       (push (make-event :kind :tab :key (when shift lui.key:backward))
             (input-events input)))
      ((or (eql kind #\Newline) (eql kind #\Return))
       (push (make-event :kind :activate :key lui.key:enter) (input-events
                                                              input)))
      ((or command shortcut) (key-event input (or command shortcut)))
      ((or (eql kind #\Rubout) (eq key lui.key:backspace))
       (key-event input lui.key:backspace))
      ((eql kind #\Escape) (key-event input lui.key:escape))
      (key (key-event input (terminal-selection-key key editing shift)))
      ((and (characterp kind) (not control) (not alt))
       (terminal-character-input input context kind))))
  (values))

(fn (input-sequence-length (or null integer)) ((text string))
  "Find the length of a complete terminal escape sequence, or return NIL."
  ;; Frame complete character sequences; uncursed owns their interpretation.
  (cond ((zerop (length text)) nil)
        ((char/= (char text 0) #\Escape) 1)
        ((= (length text) 1) nil)
        ((find (char text 1) "[O")
         (let ((end (position-if (lambda (character)
                                   (<= 64 (char-code character) 126))
                                 text :start 2)))
           (and end (1+ end))))
        (t 2)))

(fn (read-input (values)) ((input input) (context session) (timeout real))
  "Read available terminal input with TIMEOUT and retain incomplete sequences."
  (let ((end (+ (get-internal-real-time)
                (* timeout internal-time-units-per-second))))

    ;; Accumulate available bytes without blocking on an incomplete sequence.
    (loop
     (let ((chunk (with-output-to-string (stream)
                    (loop :for character := (read-char-no-hang
                                             *terminal-io* nil :eof)
                          :while (characterp character)
                          :do (write-char character stream)
                          :finally (when (eq character :eof)
                                     (setf (input-quit-p input) t
                                           (input-eof-p input) t))))))
       (setf (input-pending input) (concatenate 'string
                                                (input-pending input) chunk))
       ;; Emergency quit stays available even after a truncated control sequence.
       (when (or (find (code-char 3) chunk) (find (code-char 17) chunk))
         (setf (input-quit-p input) t))

       ;; Decode complete sequences and retain the unfinished suffix for later.
       (loop :for size := (input-sequence-length (input-pending input))
             :while size
             :do (let ((*standard-input*
                        (make-string-input-stream
                         (subseq (input-pending input) 0 size))))
                   (decode-event input (uncursed-sys:read-event) context)
                   (setf (input-pending input)
                         (subseq (input-pending input) size)
                         (input-escape-time input) nil)))

       ;; A lone Escape becomes a key only after the short ambiguity timeout.
       (when (string= (input-pending input) (string #\Escape))
         (let ((now (get-internal-real-time)))
           (cond ((and (input-escape-time input)
                       (>= (- now (input-escape-time input))
                           (* 0.1f0 internal-time-units-per-second)))
                  (key-event input lui.key:escape)
                  (setf (input-pending input) ""
                        (input-escape-time input) nil))
                 ((null (input-escape-time input))
                  (setf (input-escape-time input) now)))))

       ;; Stop for routed input, EOF, quit, or the frame's idle deadline.
       (when (or (input-events input) (input-quit-p input)
                 (>= (get-internal-real-time) end))
         (return))
       (sleep 0.005f0))))
  (values))

(fn (slice-cells string) ((text string) (start integer) (width integer))
  "Extract TEXT's visible cell interval without splitting wide characters."
  (with-output-to-string (stream)
    (loop :with column := 0
          :for character :across text
          :for size := (character-width character)
          :while (<= (+ column size) (+ start width))
          :do (cond ((>= column start) (write-char character stream))
                    ((> (+ column size) start) (write-char #\Space stream)))
          (incf column size))))


(defclass terminal-screen (uncursed:tui)
  ((context :accessor screen-context) (cursor :initform nil :accessor
                                              screen-cursor))
  (:documentation "Uncursed screen retaining the LUI frame and visible editor cursor."))

(defmethod uncursed:redisplay ((screen terminal-screen))
  (paint-session uncursed::*put-buffer* (screen-context screen))
  (setf (screen-cursor screen) nil)
  (session-query (screen-context screen) :terminal-focus screen))

(fn (display-frame (values)) ((context session) screen)
  "Present a solved frame through uncursed and update the visible cursor."
  (let ((width (cell-edge (session-width context)))
        (height (cell-edge (session-height context))))
    (unless (and (slot-boundp screen 'uncursed::%canvas)
                 (= width (uncursed:cols screen)) (= height (uncursed:rows
                                                             screen)))
      (setf (uncursed::canvas screen) (make-buffer width height)
            (uncursed::screen screen) (make-buffer width height))
      (uncursed-sys:clear-screen))
    (setf (screen-context screen) context)
    (uncursed:set-cursor-shape :invisible)
    (let ((*standard-output* *terminal-io*)) (uncursed:redisplay screen))
    (when (screen-cursor screen)
      (apply #'uncursed-sys:set-cursor-position (screen-cursor screen))
      (show-cursor))
    (finish-output *terminal-io*))
  (values))

(fn (wait-frame (values)) ((input input) (context session) width height)
  "Wait for input, resize, or the context's next scheduled frame."
  (loop
   (let ((remaining (session-wait context)))
     (read-input input context (max 0.001f0 (min 0.1f0 remaining)))
     (when (or (zerop remaining) (input-events input) (input-quit-p input))
       (return)))
   (multiple-value-bind (columns rows) (terminal-size)
     (when (or (/= (or width columns) (session-width context))
               (/= (or height rows) (session-height context)))
       (return))))
  (values))

(fn (%run-terminal session)
    ((draw function) &key title width height (interactive t))
  "Run an interactive uncursed session with terminal restoration on every exit."

  ;; Redirected streams and dumb terminals use the line-input fallback.
  (if (or (not interactive)
          (not (interactive-stream-p *standard-input*))
          (not (interactive-stream-p *standard-output*))
          #+unix (let ((term (uiop:getenv "TERM")))
                   (or (null term) (zerop (length term))
                       (string-equal term "dumb"))))
      (run-line-terminal draw :title title :width width :height height
                         :interactive interactive)

      ;; else
      (let ((context (make-session :terminal))
            (*unit* 1)
            (input (make-input))
            (saved nil)
            (screen (make-instance 'terminal-screen)))
        (unwind-protect
             (progn
               #+unix (terminfo:set-terminal (uiop:getenv "TERM"))
               (setf saved (uncursed-sys:setup-terminal
                            #+unix uncursed-sys:+stdin+))
               (uncursed-sys:enable-alternate-screen)
               (uncursed:enable-mouse :hover t)
               (uncursed-sys:clear-screen)

               ;; Build, display, and pace frames using the current terminal dimensions.
               (loop
                (multiple-value-bind (columns rows) (terminal-size)
                  (let ((events (nreverse (input-events input))))
                    (update-session context (or width columns) (or height rows) draw :events events)
                    (when events
                      (session-query context :request-frame))))
                (setf (input-events input) nil)
                (display-frame context screen)
                (when (session-close-p context (shiftf (input-quit-p input) nil))
                  (return context))
                (wait-frame input context width height)
                (when (input-eof-p input) (return context))
                (limit-session-rate context)))

          ;; Restore colors, mouse modes, cursor, and screen even after Lisp errors.
          (when saved
            (unwind-protect
                 (progn
                   (uncursed-sys:set-style uncursed:*default-style*)
                   (uncursed:disable-mouse)
                   (show-cursor)
                   (uncursed-sys:disable-alternate-screen)
                   (finish-output *terminal-io*))
              (uncursed-sys:restore-terminal saved
                                             #+unix
                                             uncursed-sys:+stdin+)))))))

(register-backend :terminal #'%run-terminal)

(fn (buffer-string string) ((cells array))
  "Serialize terminal cells without escape sequences."
  (with-output-to-string (stream)
    (dotimes (row (array-dimension cells 0))
      (dotimes (column (array-dimension cells 1))
        (write-string (uncursed::cell-string (aref cells row column)) stream))
      (terpri stream))))
