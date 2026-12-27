(in-package #:%lui.example.segment-designer)

(defun selected-path (state)
  "Return the current segment's normalized vertices."
  (aref (designer-paths state) (designer-selected state)))

(defun append-point (state point)
  "Append a vertex while keeping one continuous path per segment."
  (declare (values))
  (when (< (length (selected-path state)) 4096)
    (setf (aref (designer-paths state) (designer-selected state))
          (concatenate 'lui.protocols:contour (selected-path state) (list point))))
  (values))

(defun canvas-scale (box)
  "Use a centered square so every preview preserves the editor's proportions."
  (max 1 (- (min (lui:box-width box) (lui:box-height box)) 24)))

(defun point-at (point box)
  "Map a normalized vertex into the centered square drawing area."
  (let ((scale (canvas-scale box)))
    (cons (+ (lui:box-x box) (/ (- (lui:box-width box) scale) 2) (* (car point) scale))
          (+ (lui:box-y box) (/ (- (lui:box-height box) scale) 2) (* (cdr point) scale)))))

(defun event-point (event box)
  "Map a pointer event back to bounded normalized coordinates."
  (let ((origin (point-at (cons 0 0) box))
        (scale (canvas-scale box)))
    (cons (max 0 (min 1 (/ (- (lui:event-x event) (car origin)) scale)))
          (max 0 (min 1 (/ (- (lui:event-y event) (cdr origin)) scale))))))

(defun disk (renderer point radius color)
  "Paint a round joint or editing handle."
  (declare (values))
  (lui.protocols:renderer-surface
   renderer (lui:box-make :x (- (car point) radius) :y (- (cdr point) radius)
                          :width (* 2 radius) :height (* 2 radius)) radius color 1)
  (values))

(defun stroke-edge (renderer a b width color)
  "Fill one thick line edge; round joints are painted separately."
  (declare (values))
  (let* ((dx (- (car b) (car a)))
         (dy (- (cdr b) (cdr a)))
         (length (sqrt (+ (* dx dx) (* dy dy)))))
    (when (plusp length)
      (let* ((nx (* (/ width 2 length) (- dy)))
             (ny (* (/ width 2 length) dx))
             (quad (make-array 4 :element-type 'cons :initial-contents
                              (list (cons (+ (car a) nx) (+ (cdr a) ny))
                                    (cons (+ (car b) nx) (+ (cdr b) ny))
                                    (cons (- (car b) nx) (- (cdr b) ny))
                                    (cons (- (car a) nx) (- (cdr a) ny))))))
        (lui.protocols:renderer-polygons
         renderer (make-array 1 :element-type 'lui.protocols:contour :initial-element quad) color 1))))
  (values))

(defun paint-path (renderer path box width color)
  "Paint an open polyline with round endpoints and continuous round joins."
  (declare (values))
  (let ((previous nil))
    (loop :for vertex :across path
          :for point := (point-at vertex box)
          :do (when previous (stroke-edge renderer previous point width color))
              (disk renderer point (/ width 2) color)
              (setf previous point)))
  (values))

(defun paint-segments (state renderer box mask &optional editing assigning)
  "Render shared segment geometry independently of its surface or preview margins."
  (declare (values))
  (dotimes (segment 4)
    (let ((color (if editing
                     (if (= segment (designer-selected state))
                         (aref #("#57c8ef" "#ffb454" "#ce91ff" "#6fdb9c") segment)
                         ;; else
                         (aref #("#30586c" "#6a5137" "#514366" "#345d50") segment))
                     ;; else
                     (if (logbitp segment mask) "#6fdb9c" (if assigning "#53657a" "#24333d"))))
          (width (if editing (designer-thickness state) (* (/ (canvas-scale box) 236) (designer-thickness state)))))
      (paint-path renderer (aref (designer-paths state) segment) box width color)))
  (values))

(defun paint-display (state renderer box mask &optional editing assigning)
  "Render shared geometry in either the editing surface or a digit preview."
  (declare (values))
  (lui.protocols:renderer-surface renderer box 6 "#101923" 1)
  (when editing
    (loop :for step :from 0 :to 10
          :for position := (/ step 10)
          :do (stroke-edge renderer (point-at (cons position 0) box)
                           (point-at (cons position 1) box) 1 "#233244")
              (stroke-edge renderer (point-at (cons 0 position) box)
                           (point-at (cons 1 position) box) 1 "#233244")))
  (paint-segments state renderer box mask editing assigning)
  (when editing (paint-point-handles state renderer box))
  (values))

(defun nearest-point (state event box)
  "Return a handle index within ten pixels of the pointer, or NIL."
  (position-if (lambda (point)
                 (let ((at (point-at point box)))
                   (<= (+ (expt (- (car at) (lui:event-x event)) 2)
                          (expt (- (cdr at) (lui:event-y event)) 2)) 100)))
               (selected-path state)))

(defun highlighted-point (state box)
  "Identify exactly the point a press would drag, or keep the captured point highlighted."
  (cond
    ((integerp (designer-drag state)) (designer-drag state))
    ((and (not (eq (designer-mode state) :move)) (designer-editor-pointer state))
     (nearest-point state (designer-editor-pointer state) box))))

(defun paint-point-handles (state renderer box)
  "Paint ordinary handles, then a gold halo over the prospective or active drag target."
  (declare (values))
  (loop :for point :across (selected-path state)
        :do (disk renderer (point-at point box) 6 "#ffffff")
            (disk renderer (point-at point box) 3 "#101923"))
  (let ((hit (highlighted-point state box)))
    (when (and hit (< hit (length (selected-path state))))
      (let ((at (point-at (aref (selected-path state) hit) box)))
        (disk renderer at 10 "#ffcc66")
        (disk renderer at 7 "#101923")
        (disk renderer at 4 "#ffcc66"))))
  (values))

(defun begin-drag (state event box)
  "Start a point edit, replacement freehand stroke, or whole-path translation."
  (declare (values))
  (let ((point (event-point event box))
        (hit (nearest-point state event box)))
    (setf (designer-gesture-before state) (project-data state)
          (designer-original state) (copy-seq (selected-path state))
          (designer-anchor state) point)
    (cond
      ((eq (designer-mode state) :move) (setf (designer-drag state) :move))
      (hit (setf (designer-drag state) hit))
      ((eq (designer-mode state) :draw)
       (setf (aref (designer-paths state) (designer-selected state))
             (make-array 0 :element-type 'cons)
             (designer-drag state) :draw)
       (append-point state point))
      (t (append-point state point)
         (setf (designer-drag state) (1- (length (selected-path state)))))))
  (values))

(defun update-drag (state point)
  "Update an active gesture, constraining whole-path movement at the edges."
  (declare (values))
  (let ((drag (designer-drag state))
        (path (selected-path state)))
    (cond
      ((integerp drag) (setf (aref path drag) point))
      ((eq drag :draw)
       (let ((last (aref path (1- (length path)))))
         (when (> (+ (expt (- (car point) (car last)) 2)
                     (expt (- (cdr point) (cdr last)) 2)) 0.0001)
           (append-point state point))))
      ((and (eq drag :move) (plusp (length path)))
       (let* ((original (designer-original state))
              (dx (max (- (reduce #'min original :key #'car))
                       (min (- 1 (reduce #'max original :key #'car))
                            (- (car point) (car (designer-anchor state))))))
              (dy (max (- (reduce #'min original :key #'cdr))
                       (min (- 1 (reduce #'max original :key #'cdr))
                            (- (cdr point) (cdr (designer-anchor state)))))))
         (setf (aref (designer-paths state) (designer-selected state))
               (map 'lui.protocols:contour
                    (lambda (p) (cons (+ (car p) dx) (+ (cdr p) dy))) original))))))
  (values))

(defun cancel-drag (state)
  "Restore the path when capture is canceled or the viewport changes."
  (declare (values))
  (when (designer-drag state)
    (setf (aref (designer-paths state) (designer-selected state)) (designer-original state)
          (designer-drag state) nil
          (designer-gesture-before state) nil))
  (values))

(defun editor (state)
  "Declare the editing canvas and process captured pointer events."
  (declare (values))
  (lui:canvas nil :id :editor :width (lui:grow) :height 260
              :accessible-name "Segment path editor"
              :painter (lambda (renderer node)
                         (paint-display state renderer (lui:element-box node) 15 t)))
  (let ((box (lui:previous-box :editor)))
    (when box
      (loop :for event :across (lui:events-for :editor)
            :do (when (member (lui:event-kind event) '(:move :press :release))
                  (setf (designer-editor-pointer state) event))
                (case (lui:event-kind event)
                  (:cancel (cancel-drag state) (setf (designer-editor-pointer state) nil))
                  (:press (when (eq (lui:event-button event) :primary)
                            (lui:focus-widget :editor)
                            (begin-drag state event box)))
                  (:move (when (and (designer-drag state) (lui:event-dragging-p event))
                           (update-drag state (event-point event box))))
                  (:release (when (and (designer-drag state) (eq (lui:event-button event) :primary))
                              (update-drag state (event-point event box))
                              (remember-edit state (designer-gesture-before state))
                              (setf (designer-drag state) nil
                                    (designer-gesture-before state) nil)))))))
  (unless (lui:hovered-p :editor) (setf (designer-editor-pointer state) nil))
  (values))

(defun thickness-control (state)
  "Group a slider gesture into one undoable thickness change."
  (declare (values))
  (let ((before (project-data state)))
    (multiple-value-bind (value changed id)
        (lui:slider :id :thickness :value (designer-thickness state)
                    :minimum 2 :maximum 24 :step 1 :width (lui:grow))
      (let ((events (lui:events-for id)))
        (when (find :press events :key #'lui:event-kind)
          (setf (designer-thickness-before state) before))
        (setf (designer-thickness state) value)
        (cond
          ((find :cancel events :key #'lui:event-kind)
           (when (designer-thickness-before state)
             (setf (designer-thickness state) (getf (designer-thickness-before state) :thickness)
                   (designer-thickness-before state) nil)))
          ((find :release events :key #'lui:event-kind)
           (remember-edit state (or (designer-thickness-before state) before))
           (setf (designer-thickness-before state) nil))
          ((and changed (null (designer-thickness-before state)))
           (remember-edit state before))))))
  (values))

(defun controls (state)
  "Present colored segment selectors, compact tools, and undoable shape controls."
  (declare (values))
  (lui:row (:gap 6 :width (lui:grow))
    (dotimes (index 4)
      (when (lui:button (format nil "~A~:[~;  / selected~]" (char "ABCD" index)
                               (= index (designer-selected state)))
                        :id index :width (lui:grow)
                        :foreground (aref #("#57c8ef" "#ffb454" "#ce91ff" "#6fdb9c") index))
        (cancel-drag state)
        (setf (designer-selected state) index))))
  (lui:row (:gap 6 :width (lui:grow))
    (loop :for mode :in '(:points :draw :move)
          :for label :in '("Points" "Freehand" "Move line")
          :do (when (lui:button label :id mode :width (lui:grow)
                                :disabled-p (eq mode (designer-mode state)))
                (cancel-drag state)
                (setf (designer-mode state) mode))))
  (lui:row (:gap 6 :width (lui:grow))
    (when (lui:button "Remove last" :disabled-p (zerop (length (selected-path state))))
      (edit-project state
                    (lambda ()
                      (setf (aref (designer-paths state) (designer-selected state))
                            (subseq (selected-path state) 0 (1- (length (selected-path state))))))))
    (when (lui:button "Clear" :disabled-p (zerop (length (selected-path state))))
      (edit-project state
                    (lambda ()
                      (setf (aref (designer-paths state) (designer-selected state))
                            (make-array 0 :element-type 'cons)))))
    (lui:label (format nil "~D points" (length (selected-path state))) :foreground "#9baec2"))
  (lui:row (:gap 6 :width (lui:grow))
    (lui:label (format nil "Stroke ~D" (round (designer-thickness state))))
    (thickness-control state))
  (values))

(defun paint-card (renderer node)
  "Draw a quiet rounded surface without the toolkit's raised panel border."
  (declare (values))
  (lui.protocols:renderer-surface renderer (lui:element-box node) 10 "#182432" 1)
  (values))

(defun edge-distance-squared (point a b)
  "Measure pointer distance to a finite edge, including zero-length edges."
  (let* ((dx (- (car b) (car a)))
         (dy (- (cdr b) (cdr a)))
         (length-squared (+ (* dx dx) (* dy dy)))
         (fraction (if (zerop length-squared) 0
                       ;; else
                       (max 0 (min 1 (/ (+ (* (- (car point) (car a)) dx)
                                            (* (- (cdr point) (cdr a)) dy)) length-squared))))))
    (+ (expt (- (car point) (+ (car a) (* fraction dx))) 2)
       (expt (- (cdr point) (+ (cdr a) (* fraction dy))) 2))))

(defun assignment-hit (state event box)
  "Find the nearest visible segment within a six-pixel minimum click tolerance."
  (when (and box
             (<= (lui:box-x box) (lui:event-x event) (+ (lui:box-x box) (lui:box-width box)))
             (<= (lui:box-y box) (lui:event-y event) (+ (lui:box-y box) (lui:box-height box))))
    (let ((point (cons (lui:event-x event) (lui:event-y event)))
          (best (expt (max 6 (+ 3 (* 0.5 (/ (canvas-scale box) 236) (designer-thickness state)))) 2))
          (hit nil))
      (dotimes (segment 4)
        (let ((previous nil))
          (loop :for vertex :across (aref (designer-paths state) segment)
                :for at := (point-at vertex box)
                :for distance := (edge-distance-squared point (or previous at) at)
                :do (when (and (<= distance best) (or (null hit) (< distance best)))
                      (setf best distance hit segment))
                    (setf previous at))))
      hit)))

(defun assignment-input (state digit id box)
  "Toggle on primary release over the pressed segment; A-D also toggle focused previews."
  (declare (values))
  (loop :for event :across (lui:events-for id)
        :do (case (lui:event-kind event)
              (:cancel (setf (designer-assignment-press state) nil))
              (:press
               (when (eq (lui:event-button event) :primary)
                 (lui:focus-widget id)
                 (let ((hit (assignment-hit state event box)))
                   (setf (designer-assignment-press state) (when hit (cons digit hit))))))
              (:release
               (when (eq (lui:event-button event) :primary)
                 (let ((pressed (designer-assignment-press state)))
                   (when (and pressed (= digit (car pressed))
                              (eql (cdr pressed) (assignment-hit state event box)))
                     (toggle-assignment state digit (cdr pressed))))
                 (setf (designer-assignment-press state) nil)))
              (:key
               (loop :for key :across #(lui.key:a lui.key:b lui.key:c lui.key:d)
                     :for segment :from 0
                     :when (lui:event-shortcut-p event key)
                     :do (toggle-assignment state digit segment)))))
  (values))

(defun digit-card (state digit)
  "Assign segments directly on the digit preview, with keyboard access for overlapping paths."
  (declare (values))
  (lui:panel (:id digit :width (lui:grow) :gap 6 :padding 10
                  :scroll-p nil :radius 8 :background "#182432" :painter #'paint-card)
    (lui:label (format nil "~D" digit) :font-size 20 :font-weight :bold)
    (let ((key (list :digit-preview digit)))
      (lui:canvas nil :id key :width (lui:grow) :height 120
                  :accessible-name (format nil "Digit ~D: click segments or press A, B, C, D to toggle" digit)
                  :painter (lambda (renderer node)
                             (paint-display state renderer (lui:element-box node)
                                            (aref (designer-patterns state) digit) nil t)))
      (assignment-input state digit (lui:widget-id key) (lui:previous-box key)))
    (lui:label (format nil "On: ~A"
                       (coerce (loop :for segment :below 4
                                     :when (logbitp segment (aref (designer-patterns state) digit))
                                     :collect (char "ABCD" segment)) 'string))
               :foreground "#9baec2"))
  (values))

(defun pattern-grid (state)
  "Show responsive digit cards with a live display and four independent segment switches."
  (declare (values))
  (lui:label "02 / DIGIT PATTERNS" :font-size 18 :font-weight :bold)
  (lui:label "Click a segment to toggle it. Gray paths are off. With a preview focused, A-D toggle any segment."
             :width (lui:grow) :foreground "#9baec2")
  (let ((columns (max 1 (min 5 (floor (- (lui:frame-width) 48) 185)))))
    (dotimes (group (ceiling 10 columns))
      (lui:row (:id group :gap 10 :width (lui:grow))
        (dotimes (offset columns)
          (let ((digit (+ (* group columns) offset)))
            (when (< digit 10) (digit-card state digit)))))))
  (values))

(defun paint-sample (state renderer box text)
  "Render multi-digit samples using the actual masks, preserving spaces and punctuation."
  (declare (values))
  (lui.protocols:renderer-surface renderer box 8 "#0c1520" 1)
  (let* ((count (max 1 (length text)))
         (cell (min (lui:box-height box) (/ (lui:box-width box) count)))
         (left (+ (lui:box-x box) (/ (- (lui:box-width box) (* cell count)) 2))))
    (loop :for char :across text
          :for index :from 0
          :for x := (+ left (* index cell))
          :for digit := (digit-char-p char)
          :for size := (* cell 0.86)
          :for tile := (lui:box-make :x (+ x (/ (- cell size) 2) -12)
                                    :y (+ (lui:box-y box) (/ (- (lui:box-height box) size) 2) -12)
                                    :width (+ size 24) :height (+ size 24))
          :do (cond
                (digit (paint-segments state renderer tile (aref (designer-patterns state) digit)))
                ((find char ".:")
                 (disk renderer (point-at (cons 0.5 0.8) tile) 2 "#6fdb9c")
                 (when (char= char #\:)
                   (disk renderer (point-at (cons 0.5 0.3) tile) 2 "#6fdb9c")))
                ((char= char #\-)
                 (stroke-edge renderer (point-at (cons 0.3 0.5) tile)
                              (point-at (cons 0.7 0.5) tile) 2 "#6fdb9c")))))
  (values))

(defun sample-preview (state caption text height)
  "Declare one labeled readability strip with its ordinary-text reference."
  (declare (values))
  (lui:column (:id caption :gap 4 :width (lui:grow))
    (lui:label (format nil "~A  /  ~A" caption text) :foreground "#9baec2" :width (lui:grow))
    (lui:canvas nil :width (lui:grow) :height height :accessible-name (format nil "Sample ~A" text)
                :painter (lambda (renderer node)
                           (paint-sample state renderer (lui:element-box node) text))))
  (values))

(defun samples-panel (state)
  "Offer editable numeric test text and two reference strings at smaller display sizes."
  (declare (values))
  (lui:label "READABILITY LAB" :font-size 18 :font-weight :bold)
  (lui:label "Compare the lit shapes with the reference text. Try repeated or easily confused digits."
             :foreground "#9baec2" :width (lui:grow))
  (let ((before (project-data state)))
    (multiple-value-bind (text changed)
        (lui:text-field :id :sample-text :value (designer-samples state) :width (lui:grow)
                        :accessible-name "Sample numbers")
      (when changed
        (if (valid-samples-p text)
            (progn (setf (designer-samples state) text) (remember-edit state before))
            ;; else
            (setf (designer-status state) "Sample: up to 32 digits, spaces, decimal points, colons or minus signs.")))))
  (sample-preview state "YOUR SAMPLE" (designer-samples state) 105)
  (sample-preview state "ALL DIGITS" "0123456789" 80)
  (sample-preview state "EVERYDAY NUMBERS" "12:34 98.6 -20" 65)
  (values))

(defun project-toolbar (state)
  "Expose project files, history, printable output, and clear save/error feedback."
  (declare (values))
  (lui:panel (:direction (if (< (lui:frame-width) 520) :column :row)
                      :gap 8 :padding 0 :scroll-p nil :width (lui:grow) :background "#101a27"
                      :painter (lambda (renderer node) (declare (ignore renderer node)) (values)))
    (lui:label "SEGMENT STUDIO" :font-size 26 :font-weight :bold :width (lui:grow))
    (lui:row (:gap 8)
      (when (lui:button "Undo" :id :undo :disabled-p (null (designer-undo state))) (undo-project state))
      (when (lui:button "Redo" :id :redo :disabled-p (null (designer-redo state))) (undo-project state t))))
  (lui:label "Four continuous paths. Ten digits. One visual language."
             :foreground "#9baec2" :width (lui:grow))
  (lui:label (if (plusp (length (designer-filename state)))
                 (file-namestring (designer-filename state)) "Untitled design")
             :width (lui:grow) :foreground "#9baec2")
  (lui:row (:gap 6 :width (lui:grow))
    (when (lui:button "Open…" :id :load :disabled-p (designer-file-pending-p state))
      (request-project-file state :open))
    (when (lui:button "Save" :id :save :disabled-p (designer-file-pending-p state))
      (request-project-file state :save))
    (when (lui:button "Save As…" :id :save-as :disabled-p (designer-file-pending-p state))
      (request-project-file state :save-as)))
  (lui:panel (:direction (if (< (lui:frame-width) 520) :column :row)
                        :gap 8 :padding 0 :scroll-p nil :width (lui:grow)
                        :painter (lambda (renderer node) (declare (ignore renderer node)) (values)))
    (when (lui:button "Export print sheet…" :id :print-sheet :disabled-p (designer-file-pending-p state))
      (request-project-file state :export))
    (lui:label (if (equalp (designer-saved state) (project-data state)) "Saved" "Unsaved changes")
               :foreground "#6fdb9c"))
  (lui:label (designer-status state) :width (lui:grow) :foreground "#9baec2")
  (values))

(defun project-shortcut ()
  "Read project shortcuts without taking native text undo away from text fields."
  (let* ((focus (lui:focused-widget))
         (text-p (eq (lui:widget-key focus) :sample-text)))
    (loop :for event :across (lui:events-for focus)
          :do (cond
                ((lui:event-shortcut-p event lui.key:s :primary t) (return :save))
                ((and (not text-p) (lui:event-shortcut-p event lui.key:z :primary t :shift t))
                 (return :redo))
                ((and (not text-p) (lui:event-shortcut-p event lui.key:y :primary t)) (return :redo))
                ((and (not text-p) (lui:event-shortcut-p event lui.key:z :primary t)) (return :undo))))))

(defun draw-designer (state)
  "Build a dark studio workspace that stacks its editing and sample panels on narrow windows."
  (declare (values))
  (poll-project-files state)
  (let ((size (list (lui:frame-width) (lui:frame-height))))
    (unless (equal size (designer-size state))
      (cancel-drag state)
      (setf (designer-assignment-press state) nil))
    (setf (designer-size state) size))
  (let ((shortcut (project-shortcut)))
    (lui:with-toolkit (lui.toolkit:qt)
      (lui:with-palette (lui:+palette-dark+)
        (lui:panel (:padding 16 :gap 12 :width (lui:grow) :height (lui:grow)
                            :background "#101a27" :radius 0)
          (project-toolbar state)
          (let ((wide (>= (lui:frame-width) 1000)))
            (lui:panel (:id :workspace :direction (if wide :row :column)
                            :gap 20 :padding 12 :width (lui:grow) :scroll-p nil
                            :background "#182432" :radius 8 :painter #'paint-card)
              (lui:column (:id :shape :width (if wide (lui:fixed 420) (lui:grow)) :gap 8)
                (lui:label "01 / SHAPE EDITOR" :font-size 18 :font-weight :bold)
                (controls state)
                (editor state)
                (lui:label "Gold handle: drag an existing point. Elsewhere, click to extend. Freehand replaces the line."
                           :width (lui:grow) :foreground "#9baec2"))
              (lui:column (:id :samples :width (lui:grow) :gap 8)
                (samples-panel state))))
          #+lui-ecl-web
          (lui:label "Open uploads a project. Save and Export download files; keep them before leaving this page."
                     :width (lui:grow) :foreground "#9baec2")
          (pattern-grid state)
          (lui:label "Ctrl/Cmd+S saves. Outside text fields: Ctrl/Cmd+Z undoes; Shift+Z redoes."
                     :width (lui:grow) :foreground "#9baec2"))))
    (case shortcut
      (:save (request-project-file state :save))
      (:undo (undo-project state))
      (:redo (undo-project state t)))
    (when shortcut (lui:request-frame)))
  (values))

(defun make-designer ()
  "Return an independent designer; Save and Load preserve its versioned project files."
  (let ((state (make-designer-state)))
    (lambda () (draw-designer state))))

(defun main (&key (interactive t))
  "Open the graphical studio with make segment-designer PLATFORM=x11 (or wayland/cocoa/win32)."
  (lui:run (make-designer) :title "Segment Studio"
                         :width 1180 :height 700 :interactive interactive))
