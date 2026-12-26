(defpackage #:%lui.example.segment-designer
  (:use #:cl)
  (:export #:main #:make-designer))
(in-package #:%lui.example.segment-designer)

(defstruct (designer (:constructor make-designer-state))
  "Four normalized continuous paths and ten independent four-bit digit masks."
  (paths (make-array 4 :element-type 'lui.protocols:contour
                      :initial-contents
                      (loop :for x :in '(0.2 0.4 0.6 0.8)
                            :collect (make-array 2 :element-type 'cons
                                                   :initial-contents (list (cons x 0.2) (cons x 0.8)))))
   :type (vector lui.protocols:contour))
  (patterns (make-array 10 :element-type '(unsigned-byte 4)
                          :initial-contents '(15 2 3 7 6 5 13 11 14 9))
   :type (vector (unsigned-byte 4)))
  (selected 0 :type (integer 0 3))
  (mode :points :type keyword)
  (thickness 8 :type real)
  (drag nil :type (or null integer keyword))
  (anchor (cons 0 0) :type cons)
  (original (make-array 0 :element-type 'cons) :type lui.protocols:contour)
  (size nil :type list))

(defun selected-path (state)
  "Return the current segment's normalized vertices."
  (aref (designer-paths state) (designer-selected state)))

(defun append-point (state point)
  "Append a vertex while keeping one continuous path per segment."
  (declare (values))
  (setf (aref (designer-paths state) (designer-selected state))
        (concatenate 'lui.protocols:contour (selected-path state) (list point)))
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

(defun paint-display (state renderer box mask &optional editing)
  "Render shared geometry in either the editing surface or a digit preview."
  (declare (values))
  (lui.protocols:renderer-surface renderer box 6 "#101923" 1)
  (dotimes (segment 4)
    (let ((color (if editing
                     (aref #("#57c8ef" "#ffb454" "#ce91ff" "#6fdb9c") segment)
                     ;; else
                     (if (logbitp segment mask) "#6fdb9c" "#24333d")))
          (width (if editing (designer-thickness state) (* (/ (canvas-scale box) 236) (designer-thickness state)))))
      (paint-path renderer (aref (designer-paths state) segment) box width color)))
  (when editing
    (loop :for point :across (selected-path state)
          :do (disk renderer (point-at point box) 6 "#ffffff")
              (disk renderer (point-at point box) 3 "#101923")))
  (values))

(defun nearest-point (state event box)
  "Return a handle index within ten pixels of the pointer, or NIL."
  (position-if (lambda (point)
                 (let ((at (point-at point box)))
                   (<= (+ (expt (- (car at) (lui:event-x event)) 2)
                          (expt (- (cdr at) (lui:event-y event)) 2)) 100)))
               (selected-path state)))

(defun begin-drag (state event box)
  "Start a point edit, replacement freehand stroke, or whole-path translation."
  (declare (values))
  (let ((point (event-point event box))
        (hit (nearest-point state event box)))
    (setf (designer-original state) (copy-seq (selected-path state))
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
          (designer-drag state) nil))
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
            :do (case (lui:event-kind event)
                  (:cancel (cancel-drag state))
                  (:press (when (eq (lui:event-button event) :primary)
                            (begin-drag state event box)))
                  (:move (when (and (designer-drag state) (lui:event-dragging-p event))
                           (update-drag state (event-point event box))))
                  (:release (when (and (designer-drag state) (eq (lui:event-button event) :primary))
                              (update-drag state (event-point event box))
                              (setf (designer-drag state) nil)))))))
  (values))

(defun controls (state)
  "Choose a segment and editing mode, and adjust the shared stroke thickness."
  (declare (values))
  (lui:row (:gap 6)
    (dotimes (index 4)
      (when (lui:button (format nil "~:[~;> ~]Segment ~A" (= index (designer-selected state))
                               (char "ABCD" index)) :id index)
        (cancel-drag state)
        (setf (designer-selected state) index))))
  (lui:row (:gap 6)
    (loop :for mode :in '(:points :draw :move)
          :for label :in '("Add / drag points" "Draw new line" "Move whole line")
          :do (when (lui:button label :id mode :disabled-p (eq mode (designer-mode state)))
                (cancel-drag state)
                (setf (designer-mode state) mode))))
  (lui:row (:gap 6)
    (when (lui:button "Remove last point" :disabled-p (zerop (length (selected-path state))))
      (setf (aref (designer-paths state) (designer-selected state))
            (subseq (selected-path state) 0 (1- (length (selected-path state))))))
    (when (lui:button "Clear segment")
      (setf (aref (designer-paths state) (designer-selected state)) (make-array 0 :element-type 'cons)))
    (lui:label "Thickness")
    (setf (designer-thickness state)
          (lui:slider :value (designer-thickness state) :minimum 2 :maximum 24 :step 1 :width 140)))
  (values))

(defun pattern-grid (state)
  "Edit all ten ABCD masks and preview each with the current segment geometry."
  (declare (values))
  (lui:label "Digit patterns - check A / B / C / D to light a segment")
  (dotimes (group 2)
    (lui:row (:id group :gap 8)
      (dotimes (offset 5)
        (let ((digit (+ (* group 5) offset)))
          (lui:column (:id digit :width (lui:grow) :gap 4)
            (lui:label (format nil "Digit ~D" digit))
            (lui:row (:gap 2)
              (dotimes (segment 4)
                (let* ((mask (aref (designer-patterns state) digit))
                       (on (lui:checkbox (string (char "ABCD" segment)) :id segment
                                         :value (logbitp segment mask))))
                  (setf (aref (designer-patterns state) digit)
                        (if on (logior mask (ash 1 segment)) (logandc2 mask (ash 1 segment)))))))
            (lui:canvas nil :width (lui:grow) :height 125
                        :accessible-name (format nil "Digit ~D preview" digit)
                        :painter (lambda (renderer node)
                                   (paint-display state renderer (lui:element-box node)
                                                  (aref (designer-patterns state) digit)))))))))
  (values))

(defun make-designer ()
  "Return an independent four-segment designer with editable example masks."
  (let ((state (make-designer-state)))
    (lambda ()
      (let ((size (list (lui:frame-width) (lui:frame-height))))
        (unless (equal size (designer-size state)) (cancel-drag state))
        (setf (designer-size state) size))
      (lui:with-toolkit (lui.toolkit:qt)
        (lui:panel (:padding 12 :gap 8 :width (lui:grow) :height (lui:grow))
          (lui:label "Four-segment display designer" :font-size 24)
          (lui:label "Select A-D. Click to extend a path; drag white handles to reshape it.")
          (lui:label "Draw new line replaces the segment. Move whole line drags it. Patterns are editable seeds.")
          (controls state)
          (editor state)
          (pattern-grid state))))))

(defun main (&key (interactive t))
  "Open the graphical designer. Run with make segment-designer PLATFORM=x11 (or wayland/cocoa/win32)."
  (lui:run (make-designer) :title "Four-segment display designer"
                         :width 1100 :height 640 :interactive interactive))
