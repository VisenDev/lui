(in-package #:lui)


(fn (paint-panel boolean) ((cells array) (borders array) style
                           (node element) (widget widget))
  "Paint a terminal panel's background and toolkit border characters."
  (let* ((box (element-box node))
         (left (lui.backend:terminal-cell-edge (box-x box)))
         (top (lui.backend:terminal-cell-edge (box-y box)))
         (right (1- (lui.backend:terminal-cell-edge (box-right box))))
         (bottom (1- (lui.backend:terminal-cell-edge (box-bottom box))))
         (border (or (widget-terminal-border widget)
                     (if (zerop (widget-radius widget)) "++++-|" "╭╮╰╯─│")))
         (horizontal (char border 4))
         (vertical (char border 5)))
    (flet ((put (x y character)
             (when (and (<= 0 x) (< x (array-dimension cells 1))
                        (<= 0 y) (< y (array-dimension cells 0))
                        (lui.backend:terminal-cell-visible-p (element-clip node) x y 1)
                        (not (aref borders y x)))
               (setf (uncursed::cell-string (aref cells y x)) (string
                                                               character)
                     (uncursed::cell-style (aref cells y x)) style
                     (aref borders y x) t))))
      (when (and (<= left right) (<= top bottom))
        (loop :for x :from (1+ left) :below right
              :do (put x top horizontal) (put x bottom horizontal))
        (loop :for y :from (1+ top) :below bottom
              :do (put left y vertical) (put right y vertical))
        (put left top (char border 0))
        (put right top (char border 1))
        (put left bottom (char border 2))
        (put right bottom (char border 3))))))

(defstruct terminal-paint-state
  "Resolved cell geometry and styles shared by a widget's background and text."
  (widget (make-widget) :type widget)
  (clip (box-make) :type box)
  (style nil :type (or null uncursed:style))
  (rail-style nil :type (or null uncursed:style))
  (thumb nil :type (or null box))
  (x 0 :type integer) (y 0 :type integer)
  (right 0 :type integer) (bottom 0 :type integer))

(fn (slider-line (values string integer integer)) ((widget widget) (width
                                                                    integer))
  "Return a slider's text and the track limits used for terminal pointer input."
  (let* ((fraction (min 1 (max 0 (/ (- (widget-value widget)
                                       (widget-minimum widget))
                                    (- (widget-maximum widget)
                                       (widget-minimum widget))))))
         (readout (format nil " ~D%" (round (* 100 fraction))))
         (label (widget-text widget))
         (prefix (if (and (plusp (length label))
                          (>= width (+ (lui.backend:terminal-text-width label)
                                       (length readout) 4)))
                     (concatenate 'string label " ")
                     ;; else
                     ""))
         (suffix (if (>= width (+ (lui.backend:terminal-text-width prefix) (length
                                                                readout) 3))
                     readout
                     ;; else
                     ""))
         (length (max 1 (- width (lui.backend:terminal-text-width prefix) (length
                                                               suffix))))
         (position (round (* fraction (1- length))))
         (track (make-string length :initial-element #\-)))
    (dotimes (index position) (setf (char track index) #\=))
    (setf (char track position) #\#)
    (values (concatenate 'string prefix track suffix)
            (lui.backend:terminal-text-width prefix) length)))

(fn (measure-widget (values integer integer)) ((widget widget) width)
  "Measure a widget with terminal cell widths and toolkit geometry."
  (let ((lines (lui.backend:terminal-text-lines (widget-terminal-text widget) width)))
    (values (max (if (eq (widget-kind widget) :slider) 12 0)
                 (loop :for line :across lines :maximize (lui.backend:terminal-text-width
                                                          line)))
            (length lines))))

(fn (make-terminal-context context) ()
  "Create a fresh frame context with uncursed terminal text measurement."
  (make-context :text-mode-p t :measure #'measure-widget))

(fn (paint-canvas (values)) ((cells array) (borders array)
                             (node element) (widget widget))
  "Translate custom canvas commands into terminal cells within the node's clip."
  (let ((box (element-box node))
        (clip (element-clip node)))

    ;; Translate each canvas circle into terminal coordinates and cell styles.
    (dolist (command (widget-value widget))
      (destructuring-bind (kind cx cy radius stroke fill) command
        (assert (eq kind :circle))
        (let ((center-x (+ (box-x box) cx))
              (center-y (+ (box-y box) cy))
              (extent (+ radius (if stroke 0.6f0 0)))
              (outline-style (lui.backend:terminal-cell-style (or stroke (widget-foreground
                                                     widget))
                                         (widget-background widget) nil))
              (fill-style (lui.backend:terminal-cell-style (or fill (widget-foreground widget))
                                      (or fill (widget-background widget))
                                      nil)))

          ;; Visit only clipped cells near the circle; preserved borders win.
          (loop :for row :from (max 0 (lui.backend:terminal-cell-edge (box-y clip))
                                    (ceiling (- center-y extent 0.5f0)))
                :below (min (array-dimension cells 0)
                            (lui.backend:terminal-cell-edge (box-bottom clip))
                            (1+ (floor (+ center-y extent -0.5f0))))
                :do (loop :for column
                          :from (max 0 (lui.backend:terminal-cell-edge (box-x clip))
                                     (ceiling (- center-x extent 0.5f0)))
                          :below (min (array-dimension cells 1)
                                      (lui.backend:terminal-cell-edge (box-right clip))
                                      (1+ (floor (+ center-x extent -0.5f0))))
                          :unless (aref borders row column)
                          :do (let* ((distance
                                      (sqrt (+ (expt (- (+ column 0.5f0)
                                                        center-x) 2)
                                               (expt (- (+ row 0.5f0)
                                                        center-y) 2))))
                                     (edge (and stroke
                                                (<= (abs (- distance
                                                            radius))
                                                    0.6f0))))

                                ;; Use an outline marker at the edge and a fill marker in the interior.
                                (when (or edge
                                          (and fill (< distance radius)))
                                  (setf (uncursed::cell-string
                                         (aref cells
                                               row column))
                                        (if edge "o" ".")
                                        (uncursed::cell-style (aref cells row
                                                                    column))
                                        (if edge outline-style
                                            ;; else
                                            fill-style))))))))))
  (values))

(fn (terminal-style uncursed:style) ((widget widget) (node element) (context
                                                                     context)
                                     &optional background)
  "Resolve a widget's terminal colors and interaction emphasis."
  (let* ((enabled (and (element-interactive-p node)
                       (not (widget-disabled-p widget))))
         (hover (and enabled
                     (member (widget-kind widget)
                             '(:button :tab :checkbox :radio :list-item
                               :cell))
                     (equal (element-id node) (context-hover context))))
         (selected (and enabled (member (widget-kind widget)
                                        '(:tab :list-item :cell))
                        (widget-value widget)))
         (pressed (and hover
                       (equal (element-id node) (context-active context))))
         (filled (or selected pressed))
         (cell-p (eq (widget-kind widget) :cell)))
    (lui.backend:terminal-cell-style (cond ((and (widget-disabled-p widget)
                            (not (eq (widget-kind widget) :cell))) "#777777")
                      ((and filled cell-p) (widget-foreground widget))
                      (filled "#ffffff")
                      (hover (widget-accent widget))
                      (t (widget-foreground widget)))
                (if filled (if cell-p "#e7effa" (widget-accent widget))
                    ;; else
                    (or background (widget-background widget)))
                (eq (widget-font-weight widget) :bold)
                (and hover (not filled)))))

(fn (terminal-background-color t) ((cells array) (widget widget) (clip box))
  "Read the underlying cell background for transparent labels and list items."
  (let ((left (max 0 (lui.backend:terminal-cell-edge (box-x clip))))
        (top (max 0 (lui.backend:terminal-cell-edge (box-y clip)))))
    (when (and (member (widget-kind widget) '(:label :list-item))
               (< left (array-dimension cells 1))
               (< top (array-dimension cells 0)))
      (uncursed:bg (uncursed::cell-style (aref cells top left))))))

(fn (terminal-paint-state terminal-paint-state)
    ((context context) (cells array) (node element))
  "Resolve a widget's terminal colors, padding, scrollbar, and splitter emphasis."
  (let* ((widget (element-content node))
         (box (element-box node))
         (clip (element-clip node))
         (padding (element-padding node))
         (rail-style
          (when (eq (widget-kind widget) :splitter)
            (if (and (context-focus-visible-p context)
                     (equal (element-id node) (context-focus context)))
                (lui.backend:terminal-cell-style (widget-background widget)
                            (widget-accent widget) t)

                ;; else
                (lui.backend:terminal-cell-style (widget-accent widget)
                            (widget-background widget) t)))))
    (make-terminal-paint-state
     :widget widget :clip clip :rail-style rail-style
     :style (terminal-style
             widget node context (terminal-background-color cells widget
                                                            clip))
     :thumb (when (eq (widget-kind widget) :scrollbar) (scrollbar-thumb node))
     :x (lui.backend:terminal-cell-edge (+ (box-x box) padding))
     :y (lui.backend:terminal-cell-edge (+ (box-y box) padding))
     :right (lui.backend:terminal-cell-edge (- (box-right box) padding))
     :bottom (lui.backend:terminal-cell-edge (- (box-bottom box) padding)))))

(fn (paint-terminal-cell (values))
    ((state terminal-paint-state) cell border (row integer) (column integer))
  "Paint one background cell, preserving borders and special rail/highlight shapes."
  (let* ((widget (terminal-paint-state-widget state))
         (kind (widget-kind widget))
         (thumb (terminal-paint-state-thumb
                                             state))
         (horizontal (eq (widget-orientation widget) :horizontal))
         (x (terminal-paint-state-x state))
         (y (terminal-paint-state-y state))
         (right (terminal-paint-state-right state))
         (bottom (terminal-paint-state-bottom state)))

    ;; Scrollbar thumbs and rails may repaint their own existing border cells.
    (cond
      ((and thumb (or (not border)
                      (member (uncursed::cell-string cell) '("│" "|")
                              :test #'string=)))
       (setf (uncursed::cell-string cell)
             (if (<= (lui.backend:terminal-cell-edge (box-y thumb)) row
                     (1- (lui.backend:terminal-cell-edge (box-bottom thumb))))
                 "█"
                 ;; else
                 "│")
             (uncursed::cell-style cell) (terminal-paint-state-style state)))
      ((and (eq kind :splitter)
            (if horizontal (= row (floor (+ y bottom) 2))
                ;; else
                (= column (floor (+ x right) 2))))
       (setf (uncursed::cell-string cell) (if horizontal "─" "│")
             (uncursed::cell-style cell) (terminal-paint-state-rail-style
                                          state)))

      ;; Rules and highlights have dedicated cell shapes or background treatment.
      ((member kind '(:hr :vr))
       (setf (uncursed::cell-string cell) (if (eq kind :hr) "─" "│")
             (uncursed::cell-style cell) (terminal-paint-state-style state)))
      ((eq kind :highlight)
       (when (or (plusp (widget-opacity widget)) (= row y) (= row (1- bottom))
                 (= column x) (= column (1- right)))
         (setf (uncursed::cell-style cell)
               (lui.backend:terminal-cell-style "#000000" (widget-accent widget) t))))

      ;; Ordinary backgrounds clear content while keeping inherited borders.
      ((not (or (member kind '(:label :splitter)) border))
       (setf (uncursed::cell-string cell) " "
             (uncursed::cell-style cell) (terminal-paint-state-style
                                          state)))))
  (values))

(fn (paint-terminal-text (values))
    ((state terminal-paint-state) (cells array) (borders array))
  "Paint wrapped text without splitting wide characters or overwriting borders."
  (let* ((widget (terminal-paint-state-widget state))
         (x (terminal-paint-state-x state))
         (y (terminal-paint-state-y state))
         (right (terminal-paint-state-right state))
         (bottom (terminal-paint-state-bottom state))
         (width (array-dimension cells 1))
         (height (array-dimension cells 0))
         (clip (terminal-paint-state-clip state))
         (w (max 0 (- right x)))
         (text (case (widget-kind widget)
                 ((:highlight :splitter :scrollbar) "")
                 (:slider (slider-line widget w))
                 (otherwise (widget-terminal-text widget)))))
    (loop :for line :across (lui.backend:terminal-text-lines text w)
          :for row :from y :below (min height bottom)
          :do (loop :with column := x
                    :for char :across line :for size := (uncursed:character-width char)
                    :while (<= (+ column size) (min width right))
                    :do (when (and (>= row 0) (>= column 0)
                                   (lui.backend:terminal-cell-visible-p
                                    clip (if (zerop size) (1- column) column)
                                    row (max 1 size))
                                   (loop :for index
                                         :from (if (zerop size)
                                                   (1- column)
                                                   ;; else
                                                   column)
                                         :below (+ column size)
                                         :never (aref borders row index)))
                          (lui.backend:terminal-paint-character cells (terminal-paint-state-style
                                                  state)
                                           row column x char size))
                    (incf column size))))
  (values))

(fn (paint-terminal-node (values))
    ((context context) (cells array) (borders array) (node element))
  "Paint a widget's clipped background, border or canvas, and terminal text."
  (let ((widget (element-content node)))
    (when (widget-p widget)
      (let ((state (terminal-paint-state context cells node))
            (clip (element-clip node))
            (opaque (and (not (eq (element-position node) :automatic))
                         (eq (widget-kind widget) :panel))))
        (loop :for row :from (max 0 (lui.backend:terminal-cell-edge (box-y clip)))
              :below (min (array-dimension cells 0)
                          (lui.backend:terminal-cell-edge (box-bottom clip)))
              :do (loop :for column :from (max 0 (lui.backend:terminal-cell-edge (box-x clip)))
                        :below (min (array-dimension cells 1)
                                    (lui.backend:terminal-cell-edge (box-right clip)))
                        :do (when opaque (setf (aref borders row column) nil))
                        (paint-terminal-cell state (aref cells row column)
                                             (aref borders row column)
                                             row column)))
        (case (widget-kind widget)
          (:panel
           (paint-panel cells borders (terminal-paint-state-style state)
                        node widget))
          (:canvas (paint-canvas cells borders node widget))
          (otherwise nil))
        (paint-terminal-text state cells borders))))
  (values))

(fn (paint-container-focus (values)) ((context context) (cells array))
  "Underline the focused container's visible cells without replacing their text."
  (let ((node (gethash (context-focus context) (context-ids context))))
    (when (and node (element-clickable-p node)
               (context-focus-visible-p context))
      (let ((clip (element-clip node)))
        (loop :for y :from (max 0 (lui.backend:terminal-cell-edge (box-y clip)))
              :below (min (array-dimension cells 0)
                          (lui.backend:terminal-cell-edge (box-bottom clip))) :do
          (loop :for x :from (max 0 (lui.backend:terminal-cell-edge (box-x clip)))
                :below (min (array-dimension cells 1)
                            (lui.backend:terminal-cell-edge (box-right clip))) :do
            (let ((cell (aref cells y x)))
              (setf (uncursed::cell-style cell)
                    (uncursed:copy-style (uncursed::cell-style cell)
                     :boldp :preserve :italicp :preserve
                     :reversep :preserve :underlinep t))))))))
  (values))

(fn (paint-terminal array) ((context context) (cells array))
  "Paint the solved context into CELLS using toolkit geometry and terminal styles."
  (let* ((root (or (context-root context)
                   (error 'frame-state-error
                          :operation :paint-terminal
                          :format-control "No completed frame.")))
         (height (array-dimension cells 0))
         (width (array-dimension cells 1))
         (lui.backend:*terminal-rect* (uncursed:make-rect :x 0 :y 0 :rows height :cols width))
         (borders (make-array (list height width) :initial-element nil)))
    (visible-elements root (lambda (node)
                             (paint-terminal-node context cells borders
                                                  node)))
    (paint-container-focus context cells)
    cells))

(fn (render-terminal string) ((context context) &key ansi)
  "Render a plain or ANSI-colored snapshot through uncursed's cells and styles."
  (let ((cells (lui.backend:terminal-make-buffer (lui.backend:terminal-cell-edge (context-width context))
                            (lui.backend:terminal-cell-edge (context-height context))))
        (previous uncursed:*default-style*))
    (paint-terminal context cells)
    (with-output-to-string (stream)
      (let ((*terminal-io* stream))
        (dotimes (row (array-dimension cells 0))
          (dotimes (column (array-dimension cells 1))
            (let ((cell (aref cells row column)))
              (when ansi
                (uncursed-sys:set-style-from-old previous
                                                 (uncursed::cell-style cell))
                (setf previous (uncursed::cell-style cell)))
              (write-string (uncursed::cell-string cell) stream)))
          (when ansi
            (uncursed-sys:set-style-from-old previous
                                             uncursed:*default-style*)
            (setf previous uncursed:*default-style*))
          (terpri stream))))))

(fn (focused-node (values (or null element) boolean)) ((context context))
  "Look up the focused element in CONTEXT's completed layout."
  (gethash (context-focus context) (context-ids context)))

(fn (pending-pointer-capture object-id) ((context context) (events list))
  "Replay queued pointer transitions to find capture before the next event."
  (let ((capture (context-active context)))
    (dolist (pending (reverse events))
      (case (event-kind pending)
        (:press
         (setf capture (or (event-id pending)
                           (hit context (event-x pending)
                                           (event-y pending)))))
        ((:release :cancel) (setf capture nil))
        (:move
         (when (and (event-buttons pending)
                    (not (logbitp 0 (event-buttons pending))))
           (setf capture nil)))
        (otherwise nil)))
    capture))

(fn (slider-pointer-value real) ((target element) (widget widget) (x real))
  "Map a terminal pointer column onto the slider's displayed track."
  (let* ((box (element-box target))
         (padding (element-padding target))
         (left (lui.backend:terminal-cell-edge (+ (box-x box) padding)))
         (right (lui.backend:terminal-cell-edge (- (+ (box-x box) (box-width box)) padding)))
         (minimum (widget-minimum widget))
         (range (- (widget-maximum widget) minimum)))
    (multiple-value-bind (line offset length)
        (slider-line widget (- right left))
      (declare (ignore line))
      (let ((fraction (min 1 (max 0 (/ (- (floor x) left offset)
                                      (max 1 (1- length)))))))
        (+ minimum (* range fraction))))))

(fn (slider-change (values)) ((lui.backend:terminal-input lui.backend:terminal-input) (context context) (event event))
  "Translate terminal slider pointer input into a value-change event."
  (let* ((capture (pending-pointer-capture
                   context (rest (lui.backend:terminal-input-events lui.backend:terminal-input))))
         (press (eq (event-kind event) :press))
         (id (if press
                 (hit context (event-x event) (event-y event))
                 ;; else
                 capture))
         (target (gethash id (context-ids context)))
         (widget (when target (element-content target))))
    ;; Preserve the topmost target even when a batch starts on a non-slider.
    (when press (setf (event-id event) id))

    ;; Only an enabled slider turns pointer input into a numeric change.
    (when (and (widget-p widget) (eq (widget-kind widget) :slider)
               (not (widget-disabled-p widget)))
      (push (event-make :kind :change :id id
                        :value (slider-pointer-value
                                target widget (event-x event)))
            (lui.backend:terminal-input-events lui.backend:terminal-input))))
  (values))

(fn (draw-focus (values)) ((context context) screen)
  "Position the terminal cursor at the focused editor's visible caret."
  (let* ((node (focused-node context))
         (widget (and node (element-content node))))

    ;; Only visible keyboard focus or an editor exposes terminal focus.
    (when (and (widget-p widget)
               (not (eq (widget-kind widget) :splitter))
               (or (context-focus-visible-p context)
                   (eq (widget-kind widget) :text-field)))

      ;; Compute clipped text columns and the horizontal caret scroll offset.
      (let* ((box (element-box node))
             (clip (element-clip node))
             (padding (element-padding node))
             (origin (lui.backend:terminal-cell-edge (+ (box-x box) padding)))
             (x (max 0 origin (lui.backend:terminal-cell-edge (box-x clip))))
             (y (lui.backend:terminal-cell-edge (+ (box-y box) padding)))
             (right (min (context-width context)
                         (lui.backend:terminal-cell-edge (box-right clip))
                         (lui.backend:terminal-cell-edge (+ (box-x box) (box-width box)
                                       (- padding)))))
             (width (max 0 (- right x)))
             (state (gethash (element-id node) (context-state context)))
             (field-p (eq (widget-kind widget) :text-field))
             (cursor (if (and field-p state)
                         (1+ (lui.backend:terminal-text-width
                              (subseq (widget-display-value widget) 0
                                      (min (length (widget-value widget))
                                           (edit-state-cursor state)))))

                         ;; else
                         0))
             (offset (max 0 (- cursor (max 1 (1- width)))))
             (text (if (eq (widget-kind widget) :slider)
                       (slider-line
                        widget (max 0 (- (lui.backend:terminal-cell-edge
                                          (+ (box-x box) (box-width box)
                                             (- padding)))
                                         origin)))

                       ;; else
                       (widget-terminal-text widget))))
        (when (and (plusp width) (<= 0 y) (< y (context-height context))
                   (<= (lui.backend:terminal-cell-edge (box-y clip)) y)
                   (< y (lui.backend:terminal-cell-edge (box-bottom clip))))
          ;; Focus is part of the canvas so incremental redraws can erase it.
          (let ((text (lui.backend:terminal-slice-cells text (+ offset (- x origin)) width)))
            ;; Focus uses the terminal's default colors, not the panel palette.
            (loop :for column :from x :below (+ x (lui.backend:terminal-text-width text))
                  :do (setf (uncursed::cell-style
                             (aref uncursed::*put-buffer* y column))
                            uncursed:*default-style*))
            (uncursed:puts text (1+ y) (1+ x) (uncursed:screen-rect)
                           (uncursed:make-style :reversep t)))

          ;; Place the hardware cursor only when the editor caret is inside the clip.
          (when field-p
            (let ((column (+ origin cursor (- offset))))
              (when (and (<= x column) (< column right))
                (setf (lui.backend:terminal-screen-cursor screen) (list y column)))))))))
  (values))

(defmethod backend-create ((kind (eql :immediate))
                                        (renderer (eql :terminal)) &rest options)
  (apply #'make-context :text-mode-p t :measure #'measure-widget options))
(defmethod backend-draw ((context context) (cells array) &rest arguments)
  (declare (ignore arguments))
  (paint-terminal context cells))
(defmethod backend-slider-input ((context context) lui.backend:terminal-input event)
  (slider-change lui.backend:terminal-input context event))
(defmethod backend-focus ((context context) screen)
  (draw-focus context screen))
