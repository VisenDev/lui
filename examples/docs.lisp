(defpackage #:%lui.docs
  (:use #:cl)
  (:export #:main #:make-docs #:*entries*))
(in-package #:%lui.docs)

(defvar *entries* nil
  "Generated public API entries, loaded before constructing the browser.")

(defstruct browser
  (demo (%lui.example.demo:make-demo) :type function)
  (demo-p nil :type boolean)
  (clicks 0 :type integer) (panel-clicks 0 :type integer)
  (date nil :type (or null string))
  (confirm-p nil :type boolean)
  (checked-p t :type boolean) (cell-p nil :type boolean)
  (text "Edit this example" :type string) (value 0.4 :type real)
  (tab :one :type symbol) (item :one :type symbol)
  (circles '((4 4)) :type list)
  (toolkit lui.toolkit:qt :type symbol)
  (palette :default :type symbol)
  (entries #() :type vector)
  (packages nil :type list)
  (symbols-p nil :type boolean)
  (package nil :type (or null string))
  (query "" :type string)
  (row-key nil :type list) (rows #() :type vector)
  (matches nil :type list)
  (selected nil :type (or null integer)))

(defun entry-title (entry)
  (format nil "~A:~A" (getf entry :package) (getf entry :name)))

(defun matches-query-p (entry query)
  (or (zerop (length query))
      (some (lambda (key)
              (search query (or (getf entry key) "") :test #'char-equal))
            '(:name :package :signature :documentation))))

(defun update-matches (state)
  (setf (browser-row-key state) nil)
  (setf (browser-matches state)
        (loop :for entry :across (browser-entries state) :for index :from 0
              :when (and (or (null (browser-package state))
                             (string= (browser-package state) (getf entry :package)))
                         (matches-query-p entry (browser-query state)))
              :collect index))
  (unless (member (browser-selected state) (browser-matches state))
    (setf (browser-selected state) (first (browser-matches state))))
  (lui:scroll-to :docs-entries 0 0)
  (lui:scroll-to :docs-detail 0 0))

(defun navigation-width ()
  (let ((count (if (< (lui:frame-width) (lui:resolve-units (lui:units 105)))
                   18
                   ;; else
                   28)))
    (min (lui:resolve-units (lui:units count)) (* 0.3 (lui:frame-width)))))

(defun reference-width ()
  (if (>= (lui:frame-width) (lui:resolve-units (lui:units 80)))
      (min (lui:resolve-units (lui:units 40))
           (* 0.44 (- (lui:frame-width) (navigation-width) (lui:resolve-units (lui:units 4)))))
      (- (lui:frame-width) (navigation-width) (lui:resolve-units (lui:units 3)))))

(defun wrap-symbol (text columns)
  (format nil "~{~A~^~%~}"
          (loop :with start := 0
                :for end := (min (length text) (+ start columns))
                :for delimiter :=
                (when (< end (length text))
                  (position-if (lambda (char) (find char "-:")) text
                               :start start :end end :from-end t))
                :for stop := (if delimiter (1+ delimiter) end)
                :while (< start (length text))
                :collect (subseq text start stop)
                :do (setf start stop))))

(defun symbol-rows (state)
  (let* ((width (reference-width))
         (key (list width (lui:current-toolkit)
                    (lui:toolkit-revision) lui:*unit*
                    (lui:text-mode-p))))
    (unless (equal key (browser-row-key state))
      (let* ((text-p (lui:text-mode-p))
             (inset (if text-p 0 24))
             (gutter (if text-p 1 12))
             (available (max 1 (- width (lui:resolve-units (lui:units 1)) gutter inset)))
             (top 0))
        (flet ((probe (text) (lui:measure-label text :font-family :monospace)))
          (multiple-value-bind (advance font-line-height) (probe "M")
            (let ((columns (max 1 (floor available (max 1 advance)))))
              (setf (browser-rows state)
                    (coerce
                     (loop :for index :in (browser-matches state)
                           :for entry := (aref (browser-entries state) index)
                           :for title := (if (browser-package state)
                                             (getf entry :name)
                                             (entry-title entry))
                           :for caption := (wrap-symbol title columns)
                           :for height :=
                           (+ (if text-p 1 12)
                              (* font-line-height (1+ (count #\Newline caption))))
                           :collect (prog1 (list index caption top height)
                                      (incf top height)))
                     'vector)))))
        (setf (browser-row-key state) key)))
    (browser-rows state)))

(defun navigation (state)
  (lui:panel (:id :docs-navigation :width (lui:fixed (navigation-width))
                  :height (lui:grow) :scroll-p (not (lui:page-scroll-p))
                  :padding (lui:units 1)
                  :gap (lui:units 0.5) :opacity 1 :frost 0)
    (lui:label "API reference")
    (dolist (package (cons nil (browser-packages state)))
      (when
          (lui:list-item
           (or package "All packages")
           :id (list :docs-package package)
           :width (lui:grow)
           :selected-p
           (equal package (browser-package state)))
        (setf (browser-package state) package
              (browser-symbols-p state) t)
        (update-matches state)))))

(defun select-reference (state)
  ;; Apply input before virtualization can omit a row from the new viewport.
  (loop :for resolved :across (lui:activated-ids)
        :for id = (lui:widget-key resolved) :do
        (when (and (consp id) (eq (first id) :docs-entry)
                   (integerp (second id)) (null (cddr id))
                   (member (second id) (browser-matches state)))
          (setf (browser-selected state) (second id)
                (browser-symbols-p state) nil)
          (lui:scroll-to :docs-detail 0 0)
          (when (lui:page-scroll-p)
            (lui:scroll-page-to 0))
          (lui:request-frame))))

(defun entry-list (state height)
  (lui:panel (:id :docs-entries :width (lui:grow) :height height
                  :scroll-p (not (lui:page-scroll-p))
                  :padding (lui:units 0.5) :opacity 1 :frost 0)
    (let* ((rows (symbol-rows state))
           (count (length rows))
           (viewport (lui:previous-box :docs-entries))
           (page-p (lui:page-scroll-p))
           (offset (if page-p
                       (if viewport
                           (- (lui:page-scroll-position)
                              (lui:box-y viewport) (lui:resolve-units (lui:units 0.5)))
                           0)
                       (nth-value 1 (lui:scroll-position :docs-entries))))
           (bottom (+ offset (if page-p
                                 (lui:viewport-height)
                                 (if viewport (lui:box-height viewport)
                                     (lui:resolve-units (lui:units 18))))))
           (start (max 0 (1- (or (position-if
                                  (lambda (row)
                                    (> (+ (third row) (fourth row)) offset))
                                  rows) count))))
           (end (min count (1+ (or (position-if
                                    (lambda (row) (>= (third row) bottom))
                                    rows :start start) count))))
           (total (if (plusp count)
                      (+ (third (aref rows (1- count)))
                         (fourth (aref rows (1- count)))) 0)))
      (lui:spacer :height (lui:fixed (if (< start count)
                                         (third (aref rows start)) total)))
      (loop :for i :from start :below end
            :for (index caption top height) := (aref rows i)
            :do
            (lui:list-item
             caption
             :id (list :docs-entry index)
             :width (lui:grow)
             :height (lui:fixed height)
             :font-family :monospace :selected-p
             (eql index (browser-selected state))))
      (lui:spacer :height (lui:fixed (- total (if (plusp end)
                                                  (+ (third (aref rows (1- end)))
                                                     (fourth (aref rows (1- end))))
                                                  0))))
      (when (zerop count) (lui:label "No matching entries.")))))

(defparameter *preview-kinds*
  '(("DATE-PICKER" . :date-picker)
    ("LABEL" . :label) ("BUTTON" . :button) ("TAB" . :tab)
    ("CHECKBOX" . :checkbox) ("SLIDER" . :slider)
    ("TEXT-FIELD" . :text-field) ("CELL" . :cell)
    ("LIST-ITEM" . :list-item) ("GAUGE" . :gauge) ("CANVAS" . :canvas)
    ("PANEL" . :panel) ("ROW" . :row) ("COLUMN" . :column)
    ("SPACER" . :spacer) ("HR" . :hr) ("VR" . :vr)
    ("SPINNER" . :spinner) ("MENU" . :menu) ("MENU-BAR" . :menu)
    ("POPUP" . :popup) ("CONFIRM" . :confirm)
    ("MENU-ITEM" . :menu) ("FLOATING-EXPANDER" . :floating-expander)))

(defun canvas-preview (state)
  (let ((box (lui:previous-box :docs-preview-canvas)))
    (when box
      (loop for event across (lui:events-for :docs-preview-canvas) do
            (when (and (eq (lui:event-kind event) :press)
                       (eq (lui:event-button event) :primary))
              (push (list (/ (- (lui:event-x event) (lui:box-x box)) lui:*unit*)
                          (/ (- (lui:event-y event) (lui:box-y box)) lui:*unit*))
                    (browser-circles state)))))
    (lui:canvas
     (loop :for (x y) :in (browser-circles state)
           :collect (list :circle (lui:resolve-units (lui:units x))
                          (lui:resolve-units (lui:units y))
                          (lui:resolve-units (lui:units 1))
                          "#258bff" "#a7caff"))
     :id :docs-preview-canvas :width (lui:grow)
     :height (lui:fixed (lui:units 8))
     :background "#ffffff"))
  (lui:label "Click the canvas to add a circle." :width (lui:grow)))

(defun preview (state kind)
  (lui:label (format nil "Live preview: ~A" (string-downcase (symbol-name kind)))
             :id kind :width (lui:grow) :font-weight :bold)
  (case kind
    (:date-picker
     (setf (browser-date state)
           (lui:date-picker :id :docs-date :value (browser-date state))))
    (:label (lui:label "A label wraps naturally as the window narrows." :width (lui:grow)))
    (:button
     (when
         (lui:button "Try this button" :id :docs-preview-button)
       (incf (browser-clicks state)))
     (lui:label (format nil "Button clicks: ~D" (browser-clicks state))))
    (:checkbox
     (setf (browser-checked-p state)
           (lui:checkbox
            "Enable the example"
            :id :docs-preview-checkbox :value (browser-checked-p state))))
    (:slider
     (setf (browser-value state)
           (lui:slider
            :id :docs-preview-slider :value (browser-value state)
            :width (lui:grow)))
     (lui:label (format nil "Value: ~D%" (round (* 100 (browser-value state))))))
    (:text-field
     (setf (browser-text state)
           (lui:text-field
            :id :docs-preview-text :value (browser-text state)
            :width (lui:grow)))
     (lui:label (format nil "~D characters" (length (browser-text state)))))
    (:tab
     (lui:row (:width (lui:grow) :gap (lui:units 0.5))
       (dolist (item '(:one :two))
         (when
             (lui:tab
              (if (eq item :one) "First tab" "Second tab")
              :id (list :docs-preview-tab item)
              :selected-p (eq item (browser-tab state)))
           (setf (browser-tab state) item)
           (lui:request-frame))))
     (lui:label (if (eq (browser-tab state) :one)
                    "First page is selected." "Second page is selected.")))
    (:list-item
     (dolist (item '(:one :two))
       (when
           (lui:list-item
            (if (eq item :one) "First item" "Second item")
            :id (list :docs-preview-item item)
            :width (lui:grow)
            :selected-p (eq item (browser-item state)))
         (setf (browser-item state) item)
         (lui:request-frame))))
    (:cell
     (when
         (lui:cell
          "Cell A1"
          :id :docs-preview-cell :width (lui:fixed (lui:units 16))
          :selected-p (browser-cell-p state))
       (setf (browser-cell-p state) (not (browser-cell-p state)))
       (lui:request-frame)))
    (:gauge
     (lui:gauge
      (browser-value state)
      :id :docs-preview-gauge :width (lui:grow))
     (when
         (lui:button "Advance progress" :id :docs-preview-progress)
       (setf (browser-value state)
             (if (>= (browser-value state) 1) 0
                 (min 1 (+ (browser-value state) 0.2))))
       (lui:request-frame)))
    (:spinner
     (lui:row () (lui:spinner) (lui:label "Loading")))
    (:menu
     (lui:menu-bar ()
       (lui:menu "File" ()
         (when (lui:menu-item "New") (incf (browser-value state)))
         (lui:menu "Export" ()
           (when (lui:menu-item "PDF") (incf (browser-value state)))))
       (lui:menu "Edit" () (lui:menu-item "Unavailable" :disabled-p t))
       (when (lui:menu-item "Customers") (incf (browser-value state))))
     (lui:label (format nil "Actions: ~D" (round (browser-value state)))))
    (:popup
     (when (lui:button "Show error")
       (lui:popup "Could not save the file." :title "Save failed")))
    (:confirm
     (when (lui:button "Delete example")
       (setf (browser-confirm-p state) t))
     (when (browser-confirm-p state)
       (case (lui:confirm "Delete this order?" :confirm-label "Delete")
         (:confirm
          (setf (browser-confirm-p state) nil)
          (incf (browser-clicks state)))
         (:cancel (setf (browser-confirm-p state) nil))))
     (lui:label (format nil "Confirmed: ~D" (browser-clicks state))))
    (:floating-expander
     (lui:floating-expander "Options" ()
                            (lui:label "Ordinary controls in a floating pane")
                            (setf (browser-value state)
                                  (lui:slider :value (browser-value state) :width (lui:fixed (lui:units 20))))
                            (lui:floating-expander "More options" () (lui:label "Nested floating content"))))
    (:canvas (canvas-preview state))
    (:spacer
     (lui:row (:width (lui:grow))
       (lui:label "Left")
       (lui:spacer :width (lui:grow))
       (lui:label "Right")))
    (:hr (lui:hr))
    (:vr
     (lui:row (:width (lui:grow) :gap (lui:units 1))
       (lui:label "Before")
       (lui:vr)
       (lui:label "After")))
    (:panel
        (lui:panel (:width (lui:grow) :padding (lui:units 1) :gap
                           (lui:units 0.5))
          (lui:label "A panel groups and styles its children." :width (lui:grow))
          (when (lui:button "Panel action" :id :docs-preview-panel)
            (incf (browser-panel-clicks state)))
          (lui:label (format nil "Panel actions: ~D" (browser-panel-clicks state)))))
    (:row
        (lui:row (:width (lui:grow) :gap (lui:units 1) :cross-align :center)
          (lui:label "Left" :width (lui:grow))
          (lui:label "Center" :width (lui:grow))
          (lui:label "Right" :width (lui:grow))))
    (:column
        (lui:column (:width (lui:grow) :gap (lui:units 0.5))
          (lui:label "First child")
          (lui:label "Second child")
          (lui:label "Third child")))))

(defun entry-preview-kind (entry)
  (when (string= (getf entry :package) "lui")
    (cdr (assoc (getf entry :name) *preview-kinds* :test #'string-equal))))

(defun detail (state)
  (lui:panel (:id :docs-detail :width (lui:grow) :height (lui:grow)
                  :scroll-p (not (lui:page-scroll-p)) :padding (lui:units 1) :gap (lui:units 1)
                  :opacity 1 :frost 0)
    (let ((index (browser-selected state)))
      (if index
          (let ((entry (aref (browser-entries state) index)))
            (lui:label (entry-title entry)
                       :width (lui:grow) :font-weight :bold)
            (lui:label (string-downcase (symbol-name (getf entry :kind :function))))
            (lui:label (or (getf entry :signature) "")
                       :width (lui:grow) :font-family :monospace)
            (lui:label (or (getf entry :documentation)
                           "No docstring is available for this entry.")
                       :width (lui:grow))
            (let ((kind (entry-preview-kind entry)))
              (when kind (preview state kind))))

          ;; else
          (lui:label "Choose an API entry from the list.")))))

(defun search-reference (state)
  (lui:label "Search API")
  (let ((query (lui:text-field :id :docs-search :value (browser-query state) :width (lui:grow))))
    (unless (equal query (browser-query state))
      (setf (browser-query state) query
            (browser-symbols-p state) t)
      (update-matches state)))
  (lui:label (format nil "~D API entries" (length (browser-matches state)))))

(defun references (state)
  (lui:column (:width (lui:fixed (reference-width)) :height (lui:grow)
                      :gap (lui:units 0.5))
    (search-reference state)
    (entry-list state (lui:grow))))

(defun draw-reference (state)
  (select-reference state)
  (lui:with-toolkit ((browser-toolkit state))
    (lui:with-palette ((browser-palette state))
      (lui:panel (:width (lui:grow) :height (lui:grow) :scroll-p nil
                         :background
                         (let ((colors (lui:toolkit-palette)))
                           (getf colors :window-background (getf colors :background)))
                         :opacity 1 :frost 0 :radius 0
                         :padding (lui:units 1) :gap (lui:units 1))
        (lui:row (:width (lui:grow) :gap (lui:units 1) :cross-align :center)
          (lui:label "LUI API reference"
                     :font-weight :bold :width (lui:grow))
          (when (lui:button "View Full Demo" :id :docs-demo)
            (setf (browser-demo-p state) t))
          (when (lui:button "Show Debugger" :id :docs-debug)
            (lui:set-debugger-enabled t)))
        (lui:row (:width (lui:grow) :gap (lui:units 3)
                         :cross-align :center)
          (lui:row (:gap (lui:units 1) :cross-align :center)
            (lui:label (ecase (browser-toolkit state)
                         (lui.toolkit:glass "Toolkit: Glass")
                         (lui.toolkit:motif "Toolkit: Motif")
                         (lui.toolkit:garnet "Toolkit: Garnet")
                         (lui.toolkit:macos "Toolkit: macOS")
                         (lui.toolkit:qt "Toolkit: Qt")))
            (when (lui:button "Cycle Toolkit" :id :docs-toolkit)
              (setf (browser-toolkit state)
                    (case (browser-toolkit state)
                      (lui.toolkit:glass lui.toolkit:motif)
                      (lui.toolkit:motif lui.toolkit:garnet)
                      (lui.toolkit:garnet lui.toolkit:macos)
                      (lui.toolkit:macos lui.toolkit:qt)
                      (otherwise lui.toolkit:glass)))
              (lui:request-frame)))
          (lui:row (:gap (lui:units 1) :cross-align :center)
            (lui:label (format nil "Palette: ~A"
                               (string-capitalize (symbol-name (browser-palette state)))))
            (when (lui:button "Cycle Palette" :id :docs-palette)
              (let ((names (lui:available-palettes)))
                (setf (browser-palette state)
                      (aref names
                            (mod (1+ (position (browser-palette state) names))
                                 (length names)))))
              (lui:request-frame))))
        (lui:label (lui:frame-rate-label))
        (lui:row (:width (lui:grow) :height (lui:grow) :gap (lui:units 1))
          (navigation state)
          (if (>= (lui:frame-width) (lui:resolve-units (lui:units 80)))
              (progn (references state) (detail state))
              (lui:column (:width (lui:grow) :height (lui:grow) :gap
                                  (lui:units 0.5))
                (search-reference state)
                (when
                    (lui:button
                     (if (browser-symbols-p state)
                         "Read selected" "Browse symbols")
                     :id :docs-symbols :width (lui:grow))
                  (setf (browser-symbols-p state)
                        (not (browser-symbols-p state))))
                (if (browser-symbols-p state)
                    (entry-list state (lui:grow))
                    (detail state)))))))))

(defun draw-docs (state)
  "Draw the reference or the shared gallery, preserving both models."
  (if (browser-demo-p state)
      (lui:column (:width (lui:grow) :height (lui:grow))
        (when (lui:button "Back to documentation" :id :docs-back)
          (setf (browser-demo-p state) nil))
        (funcall (browser-demo state)))

      ;; else
      (draw-reference state)))

(defun make-docs (&key (toolkit lui.toolkit:qt) (entries *entries*))
  "Return a fresh documentation browser drawing function for ENTRIES."
  (let* ((entries (append (remove-if-not
                           (lambda (entry)
                             (string= (getf entry :package) "lui")) entries)
                          (remove-if
                           (lambda (entry)
                             (string= (getf entry :package) "lui")) entries)))
         (state (make-browser
                 :toolkit toolkit :entries (coerce entries 'vector)
                 :packages (sort (remove-duplicates
                                  (mapcar (lambda (entry) (getf entry :package)) entries)
                                  :test #'string=)
                                 #'string<))))
    (setf (browser-matches state)
          (loop :for index :below (length entries) :collect index)
          (browser-selected state) (when entries 0))
    (lambda () (draw-docs state))))

(defun main (&key backend width height (interactive t))
  "Open a fresh documentation browser on a loaded backend."
  (lui:run (make-docs) :backend backend :title "LUI documentation"
           :width width :height height :interactive interactive))
