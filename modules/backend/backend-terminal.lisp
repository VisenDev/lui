(in-package #:lui.backend)

(fn (terminal-text-width integer) ((text string))
  "Return the terminal cell width of TEXT, including wide characters."
  (uncursed:display-width text))

(fn (terminal-text-lines (vector string)) ((text string) width)
  "Wrap TEXT to WIDTH terminal cells; NIL preserves its explicit line breaks."
  (wrap-lines text (and width (max 1 (floor width)))
                       (lambda (string start end)
                         (loop :for index :from start :below end
                               :sum (uncursed:character-width (char string index))))))

(defvar *terminal-rect*)

(fn (terminal-make-buffer array) ((width integer) (height integer))
  "Create a terminal cell array with WIDTH columns and HEIGHT rows."
  ;; Uncursed exposes drawing and redisplay, but buffer construction is internal.
  (let ((buffer (make-array (list height width))))
    (uncursed::clear-buffer buffer)
    buffer))

(fn (terminal-cell-style uncursed:style) (foreground background &optional bold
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


(fn (terminal-cell-edge integer) ((position real))
  "Snap every box and clip edge to the same nearest terminal-cell boundary."
  (floor (+ position 0.5f0)))

(fn (terminal-cell-visible-p boolean) ((clip box) (x integer) (y integer)
                              (width integer))
  "Test whether a cell span is contained in the solved clip rectangle."
  (and (>= x (terminal-cell-edge (box-x clip)))
       (<= (+ x width) (terminal-cell-edge (box-right clip)))
       (>= y (terminal-cell-edge (box-y clip)))
       (<= (1+ y) (terminal-cell-edge (box-bottom clip)))))

(fn (terminal-paint-character (or null integer)) ((cells array) style (row integer)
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
      (uncursed:put character (1+ row) (1+ column) *terminal-rect* style cells))))


(fn (terminal-line (or null string (eql :quit))) ((context backend) buffer)
  "Read a fallback terminal command, update focus, and return text or a quit request."
  (loop :for char := (read-char-no-hang *standard-input* nil :eof)
        :do (cond ((or (eql char #\Newline) (eq char :eof))
                   (when (and (eq char :eof) (zerop (length buffer)))
                     (return :quit))
                   (return (prog1 (copy-seq buffer)
                             (setf (fill-pointer buffer) 0))))
                  (char (vector-push-extend char buffer))
                  (t (let ((delay (backend-wait context)))
                       (when (zerop delay) (return nil))
                       (sleep (min delay 0.02f0)))))))

(fn (run-line-terminal backend) ((draw function) &key title width height
                                                   (interactive t))
  "Plain snapshots and line-oriented input for redirected or limited terminals."
  (declare (ignore title))
  (let ((context (backend-create *backend-kind* :terminal))
        (*unit* 1)
        (events nil)
        (buffer (make-array 32 :element-type 'character
                            :adjustable t :fill-pointer 0))
        (width (or width 80))
        (height (or height 24)))
    (loop
     (backend-update context width height draw :events events)
     (when interactive (format t "~C[H~C[2J" #\Escape #\Escape))
     (let ((cells (terminal-make-buffer width height)))
       (backend-draw context cells)
       (write-string (terminal-buffer-string cells)))
     (finish-output)
     (unless interactive (return context))
     (when (backend-close-p context) (return context))
     ;; Portable line-input fallback. Native terminal raw input is added separately.
     (let ((line (terminal-line context buffer)))
       (when (eq line :quit) (return context))
       (when (equal line ":quit")
         (when (backend-close-p context t) (return context))
         (setf line nil))
       (backend-limit-rate context)
       (setf events
             (cond ((null line) nil)
                   ((string= line ":next") (list (event-make :kind :tab)))
                   ((string= line "")
                    (list (event-make :kind :activate :key key-enter)))
                   (t (list (event-make :kind :text :value line)))))))))

;; Terminal state, terminal capabilities and input decoding belong to uncursed.
(defstruct (terminal-input (:constructor terminal-make-input) (:copier terminal-copy-input))
  (pending "" :type string)
  (escape-time nil)
  (events nil :type list)
  (quit-p nil :type boolean)
  (eof-p nil :type boolean))

(fn (terminal-show-cursor (values)) ()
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


(fn (terminal-editing-input-p boolean) ((terminal-input terminal-input) (context backend))
  "Test whether the current input target is a text editor."
  (backend-text-input-p (backend-pending-input context (terminal-input-events terminal-input))))

(fn (terminal-key-event (values)) ((terminal-input terminal-input) (key key-code))
  "Queue a semantic keyboard event in the terminal input state."
  (push (event-make :kind :key :key key) (terminal-input-events terminal-input))
  (values))


(fn (terminal-mouse-event (values))
    ((terminal-input terminal-input) (data uncursed:mouse-data) &optional context)
  "Translate terminal mouse coordinates, button state, and wheel actions into input."
  (let* ((button (uncursed:mouse-data-button data))
         (state (uncursed:mouse-data-state data))
         (wheel (member button '(:wheel-up :wheel-down)))
         (release (eq state :release))
         (move (or (eq state :drag) (eq button :hover))))
    (push (event-make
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
          (terminal-input-events terminal-input))
    (when (and context (eq button :left) (not release))
      (backend-slider-input context terminal-input (first (terminal-input-events terminal-input)))))
  (values))

(fn (terminal-character-input (values))
    ((terminal-input terminal-input) (context backend) (kind character))
  "Queue text or activate a focused client action on Space."
  (push (if (and (eql kind #\Space)
                 (backend-activation-p
                  (backend-pending-input context (terminal-input-events terminal-input))))
            (event-make :kind :activate)
            ;; else
            (event-make :kind :text :value (string kind)))
        (terminal-input-events terminal-input))
  (values))

(fn (terminal-key-name (or null string))
    (kind key)
  "Return the textual key name used by shared editor shortcut translation."
  (if (characterp kind) (string kind)
      ;; else
      (and key (subseq (symbol-name key) 4))))

(fn (terminal-tab-p boolean)
    (kind control)
  "Recognize a literal tab or the terminal Control-I equivalent."
  (or (and (eql kind #\i) control) (eql kind #\Tab)))

(fn (terminal-quit-p boolean)
    (kind control)
  "Recognize Control-C and Control-Q as terminal backend exit requests."
  (and control (characterp kind) (not (null
                                       (find kind "cq" :test #'char-equal)))))

(fn (terminal-navigation-key (or null key-code))
    (kind)
  "Translate uncursed key names, including function keys, to LUI constants."
  (case kind
    (:left-arrow key-left) (:right-arrow key-right)
    (:up-arrow key-up) (:down-arrow key-down)
    (otherwise
     (let ((key (when (keywordp kind)
                  (find-symbol (concatenate 'string "KEY-" (symbol-name kind))
                               :lui.protocols))))
       (when (typep key 'key-code) key)))))

(fn (terminal-editor-key (or null key-code))
    ((name (or null string)) (editing boolean) (modifiers integer))
  "Resolve editor commands without consuming chords on custom controls."
  (when (and name editing)
    (readline-key name :control (logtest modifiers 2)
                      :alt (logtest modifiers 4) :shift (logtest modifiers 1))))

(fn (terminal-selection-key key-code)
    ((key key-code) (editing boolean) (shift boolean))
  "Extend text selections while leaving custom-control navigation keys intact."
  (if (and editing shift)
      (case key
        (key-left key-shift-left) (key-right key-shift-right)
        (key-home key-shift-home) (key-end key-shift-end)
        (otherwise key))
      ;; else
      key))

(fn (terminal-decode-event (values)) ((terminal-input terminal-input) event (context backend))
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
         (editing (terminal-editing-input-p terminal-input context))
         (command (terminal-editor-key name editing *event-modifiers*)))
    (cond
      ((uncursed:mouse-event-p event) (terminal-mouse-event terminal-input kind context))
      ((terminal-quit-p kind control)
       (setf (terminal-input-quit-p terminal-input) t))
      ((terminal-tab-p kind control)
       (push (event-make :kind :tab :key (when shift key-backward))
             (terminal-input-events terminal-input)))
      ((or (eql kind #\Newline) (eql kind #\Return))
       (push (event-make :kind :activate :key key-enter) (terminal-input-events
                                                              terminal-input)))
      ((or command shortcut) (terminal-key-event terminal-input (or command shortcut)))
      ((or (eql kind #\Rubout) (eq key key-backspace))
       (terminal-key-event terminal-input key-backspace))
      ((eql kind #\Escape) (terminal-key-event terminal-input key-escape))
      (key (terminal-key-event terminal-input (terminal-selection-key key editing shift)))
      ((and (characterp kind) (not control) (not alt))
       (terminal-character-input terminal-input context kind))))
  (values))

(fn (terminal-input-sequence-length (or null integer)) ((text string))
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

(fn (terminal-read-input (values)) ((terminal-input terminal-input) (context backend) (timeout real))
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
                                     (setf (terminal-input-quit-p terminal-input) t
                                           (terminal-input-eof-p terminal-input) t))))))
       (setf (terminal-input-pending terminal-input) (concatenate 'string
                                                (terminal-input-pending terminal-input) chunk))
       ;; Emergency quit stays available even after a truncated control sequence.
       (when (or (find (code-char 3) chunk) (find (code-char 17) chunk))
         (setf (terminal-input-quit-p terminal-input) t))

       ;; Decode complete sequences and retain the unfinished suffix for later.
       (loop :for size := (terminal-input-sequence-length (terminal-input-pending terminal-input))
             :while size
             :do (let ((*standard-input*
                        (make-string-input-stream
                         (subseq (terminal-input-pending terminal-input) 0 size))))
                   (terminal-decode-event terminal-input (uncursed-sys:read-event) context)
                   (setf (terminal-input-pending terminal-input)
                         (subseq (terminal-input-pending terminal-input) size)
                         (terminal-input-escape-time terminal-input) nil)))

       ;; A lone Escape becomes a key only after the short ambiguity timeout.
       (when (string= (terminal-input-pending terminal-input) (string #\Escape))
         (let ((now (get-internal-real-time)))
           (cond ((and (terminal-input-escape-time terminal-input)
                       (>= (- now (terminal-input-escape-time terminal-input))
                           (* 0.1f0 internal-time-units-per-second)))
                  (terminal-key-event terminal-input key-escape)
                  (setf (terminal-input-pending terminal-input) ""
                        (terminal-input-escape-time terminal-input) nil))
                 ((null (terminal-input-escape-time terminal-input))
                  (setf (terminal-input-escape-time terminal-input) now)))))

       ;; Stop for routed input, EOF, quit, or the frame's idle deadline.
       (when (or (terminal-input-events terminal-input) (terminal-input-quit-p terminal-input)
                 (>= (get-internal-real-time) end))
         (return))
       (sleep 0.005f0))))
  (values))

(fn (terminal-slice-cells string) ((text string) (start integer) (width integer))
  "Extract TEXT's visible cell interval without splitting wide characters."
  (with-output-to-string (stream)
    (loop :with column := 0
          :for character :across text
          :for size := (uncursed:character-width character)
          :while (<= (+ column size) (+ start width))
          :do (cond ((>= column start) (write-char character stream))
                    ((> (+ column size) start) (write-char #\Space stream)))
          (incf column size))))


(defclass terminal-screen (uncursed:tui)
  ((context :accessor screen-context) (cursor :initform nil :accessor
                                              terminal-screen-cursor))
  (:documentation "Uncursed screen retaining the LUI frame and visible editor cursor."))

(defmethod uncursed:redisplay ((screen terminal-screen))
  (backend-draw (screen-context screen) uncursed::*put-buffer*)
  (setf (terminal-screen-cursor screen) nil)
  (backend-focus (screen-context screen) screen))

(fn (terminal-display-frame (values)) ((context backend) screen)
  "Present a solved frame through uncursed and update the visible cursor."
  (let ((width (terminal-cell-edge (backend-width context)))
        (height (terminal-cell-edge (backend-height context))))
    (unless (and (slot-boundp screen 'uncursed::%canvas)
                 (= width (uncursed:cols screen)) (= height (uncursed:rows
                                                             screen)))
      (setf (uncursed::canvas screen) (terminal-make-buffer width height)
            (uncursed::screen screen) (terminal-make-buffer width height))
      (uncursed-sys:clear-screen))
    (setf (screen-context screen) context)
    (uncursed:set-cursor-shape :invisible)
    (let ((*standard-output* *terminal-io*)) (uncursed:redisplay screen))
    (when (terminal-screen-cursor screen)
      (apply #'uncursed-sys:set-cursor-position (terminal-screen-cursor screen))
      (terminal-show-cursor))
    (finish-output *terminal-io*))
  (values))

(fn (terminal-wait-frame (values)) ((terminal-input terminal-input) (context backend) width height)
  "Wait for input, resize, or the context's next scheduled frame."
  (loop
   (let ((remaining (backend-wait context)))
     (terminal-read-input terminal-input context (max 0.001f0 (min 0.1f0 remaining)))
     (when (or (zerop remaining) (terminal-input-events terminal-input) (terminal-input-quit-p terminal-input))
       (return)))
   (multiple-value-bind (columns rows) (terminal-size)
     (when (or (/= (or width columns) (backend-width context))
               (/= (or height rows) (backend-height context)))
       (return))))
  (values))

(fn (%run-terminal backend)
    ((draw function) &key title width height (interactive t))
  "Run an interactive uncursed backend with terminal restoration on every exit."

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
      (let ((context (backend-create *backend-kind* :terminal))
            (*unit* 1)
            (terminal-input (terminal-make-input))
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
                  (let ((events (nreverse (terminal-input-events terminal-input))))
                    (backend-update context (or width columns) (or height rows) draw :events events)
                    (when events
                      (backend-request-frame context))))
                (setf (terminal-input-events terminal-input) nil)
                (terminal-display-frame context screen)
                (when (backend-close-p context (shiftf (terminal-input-quit-p terminal-input) nil))
                  (return context))
                (terminal-wait-frame terminal-input context width height)
                (when (terminal-input-eof-p terminal-input) (return context))
                (backend-limit-rate context)))

          ;; Restore colors, mouse modes, cursor, and screen even after Lisp errors.
          (when saved
            (unwind-protect
                 (progn
                   (uncursed-sys:set-style uncursed:*default-style*)
                   (uncursed:disable-mouse)
                   (terminal-show-cursor)
                   (uncursed-sys:disable-alternate-screen)
                   (finish-output *terminal-io*))
              (uncursed-sys:restore-terminal saved
                                             #+unix
                                             uncursed-sys:+stdin+)))))))

(defmethod backend-run ((name (eql :terminal)) draw &key title width height (interactive t))
  (%run-terminal draw :title title :width width :height height :interactive interactive))
(pushnew :terminal *backend-names*)

(fn (terminal-buffer-string string) ((cells array))
  "Serialize terminal cells without escape sequences."
  (with-output-to-string (stream)
    (dotimes (row (array-dimension cells 0))
      (dotimes (column (array-dimension cells 1))
        (write-string (uncursed::cell-string (aref cells row column)) stream))
      (terpri stream))))
