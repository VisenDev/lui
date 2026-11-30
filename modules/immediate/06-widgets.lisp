(in-package #:lui)

(fn (muted-ink string) ((foreground string) (background string))
  "Soften a foreground color against its surface for secondary text."
  (if (every (lambda (color) (and (= (length color) 7) (char= (char color 0)
                                                              #\#)))
             (list foreground background))
      (with-output-to-string (stream)
        (write-char #\# stream)
        (loop :for i :in '(1 3 5)
              :for fg := (parse-integer foreground
                                        :start i :end (+ i 2) :radix 16)
              :for bg := (parse-integer background
                                        :start i :end (+ i 2) :radix 16)
              :do (format stream "~2,'0X" (round (+ (* 2 fg) bg) 3))))

      ;; else
      foreground))

(defparameter *base-palette*
  '(:foreground "#ffffff" :background "#303040" :accent "#258bff"
    :disabled "#777777" :selection "#e7effa" :border "#939ba5" :outline "#000000"
    :thumb "#ffffff" :on-accent "#ffffff" :light "#ffffff" :shadow "#000000"
    :track "#777777"
    :disabled-accent "#999999" :disabled-surface "#a0a0a0"
    :bevel-light "#ffffff" :bevel-dark "#505050"
    :disabled-bevel-light "#d0d0d0" :disabled-bevel-dark "#989898"
    :cell-background "#ffffff" :cell-foreground "#202430"))

(defstruct widget
  "Backend-neutral control content, values, appearance, and extension callbacks."
  (palette (copy-list *base-palette*) :type list)
  (kind :label :type symbol)
  (style :glass :type symbol)
  icon
  (center-text-p nil :type boolean)
  (orientation :vertical :type (member :vertical :horizontal))
  (accessible-name nil :type (or null string))
  (popup-kind nil :type (member nil :menu :dialog))
  (expanded-p nil :type boolean)
  value
  (password-p nil :type boolean)
  (minimum 0 :type real)
  (maximum 1 :type real)
  (step 0.01f0 :type real)
  (font-size 16 :type real)
  (font-family :sans-serif :type (member :sans-serif :monospace))
  (font-weight :normal :type (member :normal :bold))
  (opacity 0.85f0 :type real)
  (accent "#258bff" :type string)
  (disabled-p nil :type boolean)
  (terminal-label nil :type (or null function))
  ;; Top-left/right, bottom-left/right, horizontal and vertical glyphs.
  (terminal-border nil :type (or null (string 6)))
  (painter nil :type (or null function))
  (text "" :type string)
  (terminal-cache nil :type (or null string))
  (foreground "#ffffff" :type string)
  (background "#303040" :type string)
  (radius 12 :type real)
  (frost 12 :type real))

(fn (palette-color (or null string)) ((palette list) (role symbol)
                                      &optional ((default (or null string))
                                                 nil))
  "Resolve KEY in the widget palette, falling back to the supplied color."
  ;; Palette lookup stays small and allocation-free in the per-widget hot path.
  (cond ((null palette) default)
        ((eq (car palette) role) (cadr palette))
        (t (palette-color (cddr palette) role default))))

(fn (widget-color (or null string)) ((widget widget) (role symbol))
  "Resolve ROLE using WIDGET's color overrides and captured semantic palette."
  (case role
    (:foreground (widget-foreground widget))
    (:background (widget-background widget))
    (:accent (widget-accent widget))
    (otherwise (palette-color (widget-palette widget) role))))

(fn (widget-display-value t) ((widget widget))
  "Return the value for presentation, masking password fields."
  (let ((value (widget-value widget)))
    (if (and (widget-password-p widget)
             (eq (widget-kind widget) :text-field))
        (make-string (length value) :initial-element #\*)
        ;; else
        value)))

(fn (default-terminal-text string) ((widget widget))
  "Format the built-in terminal label for WIDGET's kind and displayed value."
  (let ((text (widget-text widget))
        (value (widget-display-value widget)))
    (case (widget-kind widget)
      ;; Plain text and controls that paint their own contents.
      ((:label :list-item :cell) text)
      ((:panel :canvas :hr :vr) "")
      (:spinner (string (char "|/-\\|/-\\" value)))

      ;; Numeric values have a compact textual indicator.
      (:gauge
       (let* ((fraction (min 1 (max 0 value)))
              (filled (round (* 10 fraction))))
         (format nil "[~A~A] ~D%"
                 (make-string filled :initial-element #\#)
                 (make-string (- 10 filled) :initial-element #\.)
                 (round (* 100 fraction)))))
      (:slider
       (let* ((minimum (widget-minimum widget))
              (range (- (widget-maximum widget) minimum))
              (percent (round (* 100 (/ (- value minimum) range)))))
         (format nil "~A [~D%]" text percent)))

      ;; Selection and editing state decorate the caption.
      (:checkbox (format nil "[~A] ~A" (if value "x" " ") text))
      (:radio (format nil "(~A) ~A" (if value "*" " ") text))
      (:text-field
       (format nil "[~A]" (if (zerop (length value)) text value)))
      (:tab (format nil (if value "[ ~A ]" "  ~A  ") text))
      (otherwise
       (format nil (if (zerop (widget-radius widget)) "[ ~A ]" "( ~A )")
               text)))))

(fn (widget-terminal-text string) ((widget widget))
  "Return WIDGET's portable text representation, computing it lazily as needed.
An optional terminal-label callback overrides the standard kind-based label."
  (or (widget-terminal-cache widget)
      (setf (widget-terminal-cache widget)
            (if (widget-terminal-label widget)
                (funcall (widget-terminal-label widget) widget)
                ;; else
                (default-terminal-text widget)))))

(fn (tab-arrow-p boolean) ((event event))
  "Recognize directional keyboard input used to navigate a tab group."
  (and (eq (event-kind event) :key)
       (not (null (member (event-key event) '(lui.key:left lui.key:right
                                              lui.key:home lui.key:end))))))

(fn (interactive-tab-p boolean) ((node element))
  "Recognize enabled tabs that participate in their parent's keyboard group."
  (let ((widget (element-content node)))
    (and (widget-p widget) (eq (widget-kind widget) :tab)
         (element-interactive-p node))))

(fn (activate-next-tab (values)) ((tabs (vector element)) (event event))
  "Move keyboard focus within TABS and activate only the destination tab."
  (let* ((index (or (position (context-focus *context*) tabs
                              :key #'element-id :test #'equal) 0))
         (count (length tabs))
         (next (ecase (event-key event)
                 (lui.key:home 0)
                 (lui.key:end (1- count))
                 (lui.key:left (mod (1- index) count))
                 (lui.key:right (mod (1+ index) count))))
         (target (element-id (aref tabs next))))
    ;; A batch of arrows leaves only its final destination activated.
    (loop :for node :across tabs
          :do (remhash (element-id node) (context-activated *context*)))
    (setf (context-focus-visible-p *context*) t
          (context-focus *context*) target)
    (record-activation *context* target))
  (values))

(fn (navigate-tab-group (values)) ((parent element))
  "Consume directional events for the interactive tabs directly under PARENT."
  (let ((tabs (remove-if-not #'interactive-tab-p (element-children parent))))
    (loop :for tab :across tabs
          :for id = (element-id tab)
          :for events = (gethash id (context-events *context*))
          :for arrows = (remove-if-not #'tab-arrow-p (reverse events))
          :do
             ;; Input queues are reversed; navigation follows arrival order.
             (dolist (event arrows) (activate-next-tab tabs event))

             ;; Other key events remain available to the control.
             (when arrows
               (setf (gethash id (context-events *context*))
                     (remove-if (lambda (event) (member event arrows))
                                events)))))
  (values))

(fn (navigate-tabs (values)) ()
  "Route tab-group arrow keys once per frame using the previous layout."
  (when (or (context-tabs-handled-p *context*)
            (null (context-previous-root *context*)))
    (return-from navigate-tabs (values)))

  ;; Avoid walking the previous tree when no group has directional input.
  (when (loop :for events :being :the :hash-values
              :of (context-events *context*)
              :thereis (some #'tab-arrow-p events))
    (setf (context-tabs-handled-p *context*) t)
    (walk-elements (context-previous-root *context*) #'navigate-tab-group))
  (values))

(fn (declare-widget boolean)
    ((kind symbol) (style symbol) (id object-id) (text string) &key
     ((width (or real units sizing)) (fit))
     ((height (or real units sizing)) (fit)) ((padding (or real units)) 0)
     ((position position-mode) :automatic)
     ((offset-x (or real units)) 0) ((offset-y (or real units)) 0)
     ((foreground string) "#ffffff") ((background string) "#303040")
     ((radius (or real units)) 12) ((frost (or real units)) 12)
     ((value t) nil) ((minimum real) 0)
     ((maximum real) 1) ((step real) 0.01f0) ((font-size (or real units)) 16)
     ((font-family symbol) :sans-serif) ((font-weight symbol) :normal)
     ((opacity real) 0.85f0) ((accent string) "#258bff")
     ((context-menu (or function (member nil :default))) :default)
     ((disabled-p boolean) nil) ((painter (or null function)) nil)
     ((terminal-label (or null function)) nil)
     ((terminal-border (or null (string 6))) nil)
     ((accessible-name (or null string)) nil) ((icon symbol) nil)
     ((popup-kind (member nil :menu :dialog)) nil)
     ((expanded-p boolean) nil)
     ((center-text-p boolean) nil) ((password-p boolean) nil)
     ((palette list) *base-palette*))
  "Declare a low-level widget in the current frame using STYLE and stable ID.
Layout, typography, colors, optical effects, and backend extension callbacks
are supplied as keywords. Return activation for enabled actionable kinds.
Most applications should use the public LUI controls."

  ;; Resolve tab navigation before reporting this frame's activation.
  (when (eq kind :tab) (navigate-tabs))

  ;; Capture the resolved presentation and the context's text measurer.
  (let ((measure (or (context-measure *context*)
                     (error 'configuration-error
                            :setting :text-measurer :value nil
                            :operation :declare-widget
                            :format-control "A backend text measurer is required.")))
        (widget
         (make-widget
          :kind kind :style style :palette (copy-list palette) :text text
          :foreground foreground
          :background background :radius (resolve-units radius)
          :frost (resolve-units frost) :value value
          :minimum minimum :maximum maximum :step step
          :font-size (resolve-units font-size)
          :font-family font-family :font-weight font-weight
          :opacity opacity :accent accent
          :disabled-p (not (null disabled-p)) :painter painter
          :icon icon :center-text-p center-text-p :terminal-label
          terminal-label
          :password-p (not (null password-p))
          :terminal-border terminal-border
          :popup-kind popup-kind :expanded-p expanded-p
          :accessible-name accessible-name)))

    ;; Attach measurement and input policies to the frame-local element.
    (emit (make-element
           :id id :content widget :context-menu context-menu
           :disabled-p (not (null disabled-p))
           :width (resolve-sizing width) :height (resolve-sizing height)
           :padding (resolve-units padding)
           :position position
           :offset-x (resolve-units offset-x)
           :offset-y (resolve-units offset-y)
           :interactive-p (and (not disabled-p)
                               (not (member kind
                                            '(:label :gauge :spinner :hr :vr))))
           :pointer-focus-p (eq kind :text-field)
           :measure (if (member kind '(:hr :vr :spinner))
                        (lambda (available)
                          (declare (ignore available)) (values 0 0))

                        ;; else
                        (lambda (available)
                          (funcall measure widget available)))))

    ;; Only actionable, enabled controls report activation to the caller.
    (and (not disabled-p)
         (or (eq kind :button) (eq kind :tab)
             (eq kind :list-item) (eq kind :cell))
         (activated-p id))))

(defstruct edit-state
  "Persistent text-editor caret, selection anchor, kill buffer, and command history."
  (cursor 0 :type integer)
  (anchor 0 :type integer)
  (kill "" :type string)
  (composition nil :type (or null text-composition))
  (input-token (gensym "EDITOR") :type symbol)
  (input-active-p nil :type boolean)
  (last-command nil :type symbol))

(fn (editor-set-input-active (values)) ((state edit-state) (active boolean))
  "Invalidate native snapshots whenever an editor gains or loses focus."
  (unless (eq active (edit-state-input-active-p state))
    (setf (edit-state-input-active-p state) active
          (edit-state-input-token state) (gensym "EDITOR")
          (edit-state-composition state) nil))
  (values))

(fn (editor-composition-valid-p boolean)
    ((text string) (state edit-state) (update text-composition))
  "Reject stale updates after model changes, editor replacement or invalid ranges."
  (let ((source (text-composition-source update)))
    (and (eq (edit-state-input-token state) (text-input-token source))
         (string= text (text-input-text source))
         (= (edit-state-cursor state) (text-input-cursor source))
         (= (edit-state-anchor state) (text-input-anchor source))
         (<= 0 (text-composition-start update) (text-composition-end update)
             (length text))
         (<= 0 (text-composition-cursor update)
             (length (text-composition-text update)))
         (<= 0 (text-composition-anchor update)
             (length (text-composition-text update))))))

(fn (editor-composition string)
    ((text string) (state edit-state) (update text-composition))
  "Apply a validated IME update while keeping preedit separate from model text."
  (when (editor-composition-valid-p text state update)
    (ecase (text-composition-phase update)
      (:preedit (setf (edit-state-composition state) update))
      (:cancel (setf (edit-state-composition state) nil))
      (:commit
       (setf (edit-state-composition state) nil
             text (replace-editor-selection text state
                    (text-composition-start update) (text-composition-end update)
                    (text-composition-text update))
             (edit-state-cursor state)
             (+ (text-composition-start update) (text-composition-cursor update))
             (edit-state-anchor state)
             (+ (text-composition-start update) (text-composition-anchor update))))))
  text)

(fn (editor-presentation (values string integer integer))
    ((text string) (state edit-state))
  "Return displayed text and selection, including pending composition only visually."
  (let ((update (edit-state-composition state)))
    (if (and update (editor-composition-valid-p text state update))
        (let ((start (text-composition-start update)))
          (values (concatenate 'string (subseq text 0 start)
                               (text-composition-text update)
                               (subseq text (text-composition-end update)))
                  (+ start (text-composition-cursor update))
                  (+ start (text-composition-anchor update))))
        ;; else
        (values text (edit-state-cursor state) (edit-state-anchor state)))))

(fn (focused-widget-data (or null widget)) ((context context))
  "Find the focused widget in the previous completed layout, or return NIL."
  (when (context-root context)
    (let ((node (gethash (context-focus context)
                         (context-ids context))))
      (when node (element-content node)))))

(fn (text-field-focused-p boolean) ((context context))
  "Whether CONTEXT focuses an enabled text field in its current completed tree."
  (let ((widget (focused-widget-data context)))
    (and (widget-p widget) (eq (widget-kind widget) :text-field)
         (not (widget-disabled-p widget)))))

(fn (activation-focused-p boolean) ((context context))
  "Whether CONTEXT focuses an enabled button, checkbox, tab, list item, or cell.
Backends use this to activate controls with Space without stealing editor text."
  (let ((widget (focused-widget-data context)))
    (and (widget-p widget) (not (widget-disabled-p widget))
         (not (null (member (widget-kind widget)
                            '(:button :checkbox :radio :tab :list-item
                              :cell)))))))

(fn (widget-cursor symbol) ((widget widget))
  "Choose the pointer cursor for a widget's kind, state, and orientation."
  (when (widget-disabled-p widget)
    (return-from widget-cursor
      (if (eq (widget-kind widget) :cell) :default :not-allowed)))

  (case (widget-kind widget)
    (:splitter
     (if (eq (widget-orientation widget) :horizontal)
         :resize-vertical
         ;; else
         :resize-horizontal))
    ((:label :text-field) :text)
    ((:button :checkbox :radio :tab :slider :list-item :cell) :pointer)
    (otherwise :default)))

(fn (cursor-at symbol) ((context context) (x real) (y real))
  "Return the cursor kind at X,Y, respecting clipping and topmost widgets.
Kinds include :DEFAULT, :POINTER, :TEXT, both resize directions, and :NOT-ALLOWED."
  (let ((cursor :default))
    (when (context-root context)
      (walk-elements (context-root context)
        (lambda (node)
          (let ((widget (element-content node)))
            (when (and (widget-p widget)
                       (contains-p (element-clip node) x y))
              ;; Later nodes are painted above earlier nodes.
              (setf cursor (widget-cursor widget)))))))
    cursor))

(fn (line-start integer) ((text string) (cursor integer))
  "Return the start index of the line containing POSITION in TEXT."
  (let ((newline (position #\Newline text :end cursor :from-end t)))
    (if newline (1+ newline) 0)))

(fn (line-end integer) ((text string) (cursor integer))
  "Return the end index of the line containing POSITION in TEXT."
  (or (position #\Newline text :start cursor) (length text)))

(fn (word-position integer)
    ((text string) (cursor integer) (direction integer) &optional
     ((whitespace boolean) nil))
  "Find the next word boundary for a directional editor motion."
  (let ((index (if (minusp direction) (1- cursor) cursor)))
    (flet ((word-p (character)
             (if whitespace
                 (not (member (char-code character) '(9 10 13 32)))
                 ;; else
                 (alphanumericp character))))
      (loop :while (and (<= 0 index) (< index (length text))
                        (not (word-p (char text index))))
            :do (incf index direction))
      (loop :while (and (<= 0 index) (< index (length text))
                        (word-p (char text index)))
            :do (incf index direction)))
    (if (minusp direction) (1+ index) index)))

(fn (editor-segmenter (or null text-segmenter)) ()
  "Use the current window's text policy, including direct EDIT-VALUE calls."
  (when (and (boundp '*context*) *context*)
    (context-text-segmenter *context*)))

(fn (editor-boundary integer)
    ((text string) (position integer)
     &optional ((bias (member :floor :ceiling :nearest)) :nearest))
  "Resolve a character offset under the current window's segmentation policy."
  (text-boundary (editor-segmenter) text position bias))

(fn (editor-step integer) ((text string) (position integer) (direction integer))
  "Move one editable unit while retaining character offsets in editor state."
  (editor-boundary text (+ position direction)
                   (if (minusp direction) :floor :ceiling)))

(fn (normalize-editor-selection (values))
    ((text string) (state edit-state) (segmenter (or null text-segmenter)))
  "Clamp selections outward to whole units; collapsed carets use the nearest edge."
  (let ((cursor (edit-state-cursor state))
        (anchor (edit-state-anchor state)))
    (setf (edit-state-cursor state)
          (text-boundary segmenter text cursor
                         (cond ((< cursor anchor) :floor)
                               ((> cursor anchor) :ceiling) (t :nearest)))
          (edit-state-anchor state)
          (text-boundary segmenter text anchor
                         (cond ((< anchor cursor) :floor)
                               ((> anchor cursor) :ceiling) (t :nearest)))))
  (values))

(fn (move-editor-cursor (values))
    ((text string) (state edit-state) (position integer) &optional
     ((extend boolean) nil)
     ((bias (member :floor :ceiling :nearest)) :nearest))
  "Clamp the caret to an editable boundary and collapse selection unless extended."
  (setf (edit-state-cursor state) (editor-boundary text position bias))
  (unless extend
    (setf (edit-state-anchor state) (edit-state-cursor state)))
  (values))

(fn (replace-editor-selection string)
    ((text string) (state edit-state) (start integer) (end integer)
     (replacement string))
  "Replace START..END and collapse STATE's selection after the inserted text."
  (setf (edit-state-cursor state) (+ start (length replacement))
        (edit-state-anchor state) (edit-state-cursor state))
  (concatenate 'string (subseq text 0 start) replacement (subseq text end)))

(fn (editor-replace string)
    ((text string) (state edit-state) (start integer) (end integer)
     (replacement string))
  "Replace complete editable units, then place the caret after any joined cluster."
  (let ((next (replace-editor-selection
               text state (editor-boundary text start :floor)
               (editor-boundary text end :ceiling) replacement)))
    (move-editor-cursor next state (edit-state-cursor state) nil :ceiling)
    next))

(fn (kill-editor-selection string)
    ((text string) (state edit-state) (start integer) (end integer)
     (backward boolean))
  "Remove START..END and append to a consecutive kill in the proper direction."
  (setf start (editor-boundary text start :floor)
        end (editor-boundary text end :ceiling))
  (when (< start end)
    (let ((killed (subseq text start end)))
      (setf (edit-state-kill state)
            (if (member (edit-state-last-command state)
                        '(lui.key:kill-end lui.key:kill-start
                          lui.key:kill-word
                          lui.key:kill-word-forward))
                (if backward
                    (concatenate 'string killed (edit-state-kill state))
                    ;; else
                    (concatenate 'string (edit-state-kill state) killed))

                ;; else
                killed)))
    (setf text (editor-replace text state start end "")))
  text)

(fn (move-editor-line (values))
    ((text string) (state edit-state) (direction integer))
  "Move to the adjacent line while preserving the column where possible."
  (let* ((cursor (edit-state-cursor state))
         (left (line-start text cursor))
         (column (- cursor left))
         (next (if (minusp direction) (1- left)
                   ;; else
                   (1+ (line-end text cursor)))))
    (when (<= 0 next (length text))
      (move-editor-cursor text state
                          (min (line-end text next)
                               (+ (line-start text next) column)))))
  (values))

(fn (editor-motion-p boolean)
    ((text string) (state edit-state) (key lui.key:key)
     (start integer) (end integer))
  "Apply a caret-motion KEY and report whether it was handled."
  (let ((cursor (edit-state-cursor state)))
    (flet ((move-to (position &optional extend)
             (move-editor-cursor text state position extend
                                 (if (< position cursor) :floor :ceiling))))
      (case key
        (lui.key:left (move-to (if (< start end) start (editor-step text cursor -1))))
        (lui.key:right (move-to (if (< start end) end (editor-step text cursor 1))))
        (lui.key:shift-left (move-to (editor-step text cursor -1) t))
        (lui.key:shift-right (move-to (editor-step text cursor 1) t))
        (lui.key:home (move-to (line-start text cursor)))
        (lui.key:end (move-to (line-end text cursor)))
        (lui.key:shift-home (move-to (line-start text cursor) t))
        (lui.key:shift-end (move-to (line-end text cursor) t))
        (lui.key:up (move-editor-line text state -1))
        (lui.key:down (move-editor-line text state 1))
        ((lui.key:word-left lui.key:shift-word-left)
         (move-to (word-position text cursor -1)
                  (eq key lui.key:shift-word-left)))
        ((lui.key:word-right lui.key:shift-word-right)
         (move-to (word-position text cursor 1)
                  (eq key lui.key:shift-word-right)))
        (lui.key:select-all
         (setf (edit-state-anchor state) 0
               (edit-state-cursor state) (length text)))
        (otherwise (return-from editor-motion-p nil)))))
  t)

(fn (transpose-editor-units string) ((text string) (state edit-state))
  "Transpose adjacent editable units without splitting combining or emoji clusters."
  (let* ((end (editor-step text (edit-state-cursor state) 1))
         (middle (editor-step text end -1))
         (start (editor-step text middle -1)))
    (when (and (plusp (edit-state-cursor state)) (< start middle end))
      (setf text (concatenate 'string (subseq text 0 start)
                              (subseq text middle end) (subseq text start middle)
                              (subseq text end)))
      (move-editor-cursor text state end nil :ceiling)))
  text)

(fn (edit-text-key string)
    ((text string) (state edit-state) (key lui.key:key)
     (start integer) (end integer))
  "Apply a text-editing KEY, preserving kill accumulation and caret movement."
  (when (editor-motion-p text state key start end)
    (return-from edit-text-key text))
  (let ((cursor (edit-state-cursor state)))
    (case key
      (lui.key:backspace
       (when (= start end) (setf start (editor-step text cursor -1)))
       (setf text (editor-replace text state start end "")))
      (lui.key:delete
       (when (= start end) (setf end (editor-step text cursor 1)))
       (setf text (editor-replace text state start end "")))
      (lui.key:kill-end
       (when (= start end)
         (setf end (line-end text cursor))
         (when (and (< end (length text)) (= cursor end)) (incf end)))
       (setf text (kill-editor-selection text state start end nil)))
      (lui.key:kill-start
       (when (= start end) (setf start (line-start text cursor)))
       (setf text (kill-editor-selection text state start end t)))
      (lui.key:kill-word
       (when (= start end) (setf start (word-position text cursor -1 t)))
       (setf text (kill-editor-selection text state start end t)))
      (lui.key:kill-word-forward
       (when (= start end) (setf end (word-position text cursor 1)))
       (setf text (kill-editor-selection text state start end nil)))
      (lui.key:yank
       (setf text (editor-replace
                   text state start end (edit-state-kill state))))
      (lui.key:transpose
       (setf text (transpose-editor-units text state)))
      (otherwise nil)))
  text)

(fn (edit-text string) ((text string) (state edit-state) (events sequence))
  "Apply ordered editor EVENTS to TEXT using mutable caret/selection STATE.
Return the new text; preserve the editor's kill/yank state between frames.
Events include semantic Readline keys, text insertion, and replacement changes."
  (loop :for event-index :below (length events)
        :for event := (elt events event-index) :do
        ;; Native composition ranges remain exact character offsets. Ordinary
        ;; editing expands externally supplied selections to complete clusters.
        (normalize-editor-selection
         text state (unless (eq (event-kind event) :composition) (editor-segmenter)))
        (unless (eq (event-kind event) :composition)
          (setf (edit-state-composition state) nil))
        (let ((start (min (edit-state-cursor state) (edit-state-anchor
                                                     state)))
              (end (max (edit-state-cursor state) (edit-state-anchor state))))
          (case (event-kind event)
            (:composition
             (when (typep (event-value event) 'text-composition)
               (setf text (editor-composition text state (event-value event)))))
            (:change
             (when (stringp (event-value event))
               (setf text (event-value event))
               (move-editor-cursor text state (length text))))
            (:text
             (setf text (editor-replace
                         text state start end (event-value event))))
            (:key
             (setf text (edit-text-key text state (event-key event) start
                                       end)))
            (otherwise nil)))
        (setf (edit-state-last-command state)
              (and (eq (event-kind event) :key) (event-key event))))
  text)

(fn (slider-value real)
    ((id object-id) (value real) (options list) (events (vector event)))
  "Clamp the supplied value; snap to STEP only following actual slider input."
  (let ((minimum (getf options :minimum 0))
        (maximum (getf options :maximum 1))
        (step (getf options :step 0.01f0))
        (box (previous-box id))
        (edited nil))
    (assert (and (< minimum maximum) (> step 0)))
    (loop :for event :across events :do
          (case (event-kind event)
            (:change
             (when (realp (event-value event))
               (setf value (event-value event) edited t)))
            ((:press :move)
             (when (and box (plusp (box-width box))
                        (eq (event-button event) :primary)
                        (or (eq (event-kind event) :press)
                            (event-dragging-p event)))
               (setf edited t value
                     (+ minimum
                        (* (- maximum minimum)
                           (/ (- (event-x event) (box-x box))
                              (box-width box)))))))
            (:key
             (case (event-key event)
               ((lui.key:right lui.key:up) (incf value step) (setf edited t))
               ((lui.key:left lui.key:down) (decf value step) (setf edited t))
               (lui.key:home (setf value minimum edited t))
               (lui.key:end (setf value maximum edited t))
               (otherwise nil)))
            (otherwise nil)))
    (max minimum
         (min maximum
              (if edited
                  (+ minimum (* step (round (/ (- value minimum) step))))
                  ;; else
                  value)))))

(fn (value-widget (values t boolean))
    ((kind symbol) (style symbol) (id object-id) (value t) (text string)
     (options list))
  "Declare a value control, apply its current input, and return the updated value.
KIND is :CHECKBOX, :RADIO, :SLIDER, or :TEXT-FIELD; OPTIONS is a widget keyword plist."
  (let ((original value)
        (events (if (getf options :disabled-p) #() (events-for id))))

    ;; Apply queued input to the supplied or retained value before drawing.
    (ecase kind
      (:checkbox
       (when (and (not (getf options :disabled-p)) (activated-p id))
         (setf value (not value)))
       (loop :for event :across events :do
             (when (eq (event-kind event) :change)
               (setf value (not (null (event-value event)))))))
      (:radio
       (when (and (not (getf options :disabled-p)) (activated-p id))
         (setf value (getf options :choice)))
       (loop :for event :across events :do
             (when (eq (event-kind event) :change)
               (setf value (event-value event)))))
      (:slider
       (setf value (slider-value id value options events)))
      (:text-field
       (let ((state
              (or (gethash id (context-state *context*))
                  (setf (gethash id (context-state *context*))
                        (make-edit-state :cursor (length value)
                                         :anchor (length value))))))
         ;; Commits routed before a later blur still belong to this editor.
         (when (equal id (context-focus *context*))
           (editor-set-input-active state t))
         (setf value (edit-text value state events))
         (unless (equal id (context-focus *context*))
           (editor-set-input-active state nil)))))

    ;; Present radio choices as selected state, without leaking :choice.
    (apply #'declare-widget kind style id text
           :value (if (eq kind :radio)
                      (equal value (getf options :choice))
                      ;; else
                      value)
           (if (eq kind :radio)
               (loop :for (key option) :on options :by #'cddr
                     :unless (eq key :choice) :append (list key option))

               ;; else
               options))

    ;; Report changes against the original model value, not display state.
    (values value (not (equal original value)))))

(defstruct scrollbar-state
  node
  grab)

(fn (scrollbar-thumb box) ((node element))
  "Return the scrollbar thumb's solved screen bounds from its true extent."
  (let* ((track (element-box node))
         (value (widget-value (element-content node)))
         (offset (first value))
         (viewport (second value))
         (extent (third value))
         (height (min (box-height track)
                      (max (* 2 (box-width track))
                           (* (box-height track) (/ viewport extent))))))
    (box-make :x (box-x track) :width (box-width track) :height height
              :y (+ (box-y track)
                    (* (- (box-height track) height)
                       (/ offset (max 1 (- extent viewport))))))))

(fn (scrollbar-key-offset (or null real))
    ((key lui.key:key) (offset real) (page real) (limit real))
  "Return the offset requested by a scrollbar key, or NIL if unhandled."
  (case key
    ((lui.key:up lui.key:left) (- offset (max 1 (/ page 10))))
    ((lui.key:down lui.key:right) (+ offset (max 1 (/ page 10))))
    (lui.key:page-up (- offset page))
    (lui.key:page-down (+ offset page))
    (lui.key:home 0)
    (lui.key:end limit)
    (otherwise nil)))

(fn (scrollbar-input t) ((id object-id) (owner object-id))
  "Translate scrollbar dragging, clicking, and keys into a scroll position."
  (let* ((events (events-for id))
         (state (when (plusp (length events)) (gethash id (context-state
                                                           *context*))))
         (old (when state (scrollbar-state-node state))))

    ;; Use the previous solved track and thumb for pointer calculations.
    (when old
      (let* ((value (widget-value (element-content old)))
             (offset (nth-value 1 (scroll-position owner)))
             (handled nil)
             (page (second value))
             (limit (- (third value) page))
             (track (element-box old))
             (thumb (scrollbar-thumb old))
             (travel (- (box-height track) (box-height thumb))))

        ;; Process grab, drag, release, and keyboard movement in arrival order.
        (loop :for event :across events :do
              (case (event-kind event)
                (:press
                 (when (eq (event-button event) :primary)
                   (setf handled t (scrollbar-state-grab state) nil)
                   (if (<= (box-y thumb) (event-y event)
                           (box-bottom thumb))
                       (setf (scrollbar-state-grab state)
                             (- (event-y event) (box-y thumb)))

                       ;; else
                       (incf offset (if (< (event-y event) (box-y thumb))
                                        (- page)
                                        ;; else
                                        page)))))
                (:move
                 (when (and (scrollbar-state-grab state) (plusp travel)
                            (event-dragging-p event))
                   (setf handled t offset
                         (* limit (/ (- (event-y event) (box-y track)
                                        (scrollbar-state-grab state))
                                     travel)))))
                ((:release :cancel) (setf (scrollbar-state-grab state) nil))
                (:key
                 (let ((next (scrollbar-key-offset
                              (event-key event) offset page limit)))
                   (when next
                     (setf handled t offset next))))
                (otherwise nil))
              (setf offset (max 0 (min limit offset))))

        ;; Commit the bounded offset once after the whole input batch.
        (when handled (scroll-to owner (scroll-position owner) offset))))))

(fn (decorate-scrollbar (or null element)) ((owner element) (id object-id))
  "Attach scrollbar interaction and visuals to an overflowing container."
  (when (plusp (element-scroll-limit-y owner))
    (let* ((bounds (element-box owner))
           (padding (element-padding owner))
           (width (scroll-gutter owner))
           (height (max 0 (- (box-height bounds) (* 2 padding))))
           (widget (element-content owner))
           (box (box-make :x (- (box-right bounds)
                                padding width)
                          :y (+ (box-y bounds) padding)
                          :width width :height height))
           (node (make-element
                  :id id :box box :clip (intersect-boxes box
                                                         (element-clip owner))
                  :position :absolute :interactive-p t :pointer-focus-p t
                  :content
                  (make-widget
                   :kind :scrollbar :style (widget-style widget)
                   :palette (widget-palette widget)
                   :text "Scroll" :opacity 1 :radius 0 :frost 0
                   :background (widget-background widget)
                   :foreground (widget-foreground widget)
                   :accent (widget-accent widget)
                   :value (list (element-scroll-y owner) height
                                (+ height (element-scroll-limit-y owner))))))
           (*parent* owner)
           (state (or (gethash id (context-state *context*))
                      (setf (gethash id (context-state *context*))
                            (make-scrollbar-state)))))
      (setf (scrollbar-state-node state) node)
      (emit node))))

(fn (declare-panel element) ((style symbol) (options list))
  "Declare a styled layout container without introducing retained widgets."
  (let ((options (resolve-layout-options options))
        (appearance nil)
        (layout nil))
    (do ((tail options (cddr tail))) ((null tail))
      (let ((key (car tail))
            (value (cadr tail)))
        (case key
          ((:palette :foreground :background :radius :frost :opacity :accent
                     :font-size :font-family :font-weight :painter
                     :terminal-label :terminal-border
                     :accessible-name)
           (push key appearance)
           (push value appearance))
          (otherwise
           (push key layout)
           (push value layout)))))
    (setf appearance (nreverse appearance) layout (nreverse layout))
    (let* ((node (apply #'make-element
                        :accessible-name (getf appearance :accessible-name)
                        :content (apply #'make-widget :kind :panel
                                        :style style appearance)
                        layout))
           (enabled (and (element-scroll-p node)
                         (getf options :scrollbar-p t)))
           (width (getf options :scrollbar-width
                        (if (context-text-mode-p *context*) 1 12))))
      (when (and enabled (plusp width))
        (setf (element-scrollbar-p node) t
              (element-scrollbar-width node) width)
        (let ((id (list :lui.scrollbar (element-id node))))
          (scrollbar-input id (element-id node))
          (push (lambda () (decorate-scrollbar node id))
                (context-after-layout *context*))))
      (emit node))))
