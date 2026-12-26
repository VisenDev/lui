(defpackage #:%lui.example.demo
  (:use #:cl)
  (:export #:main #:draw #:make-gallery #:make-demo))
(in-package #:%lui.example.demo)

(defstruct gallery
  (seven (%lui.example.seven:make-state))
  (page :controls)
  (toolkit lui.toolkit:qt)
  (palette :default)
  (name "Common Lisp")
  (volume 0.4)
  (enabled t)
  (greeting "Hello")
  (tone :casual)
  (count 0)
  (editor "The quick brown fox jumps over the lazy dog.")
  (date nil)
  (filter "")
  (selection 1)
  (split 0.35)
  (alignment :start)
  (manual-x 10) (manual-y 3) (manual-clicks 0)
  (opacity 0.6)
  (frost 12)
  (radius 12)
  (preview "Ocean")
  (preview-color "#335d91")
  (preview-count 0)
  (menu-action "Choose a menu action")
  (filtered-items nil)
  (last-filter nil))

(defparameter *toolkits* '(lui.toolkit:glass lui.toolkit:motif
                           lui.toolkit:garnet lui.toolkit:macos lui.toolkit:qt))
(defparameter *pages*
  '((:controls "Controls") (:editing "Editing") (:layout "Layout")
    (:scroll "Scroll") (:styles "Styles") (:menus "Menus")
    (:seven "7GUIs")))

(defparameter *items*
  (coerce (loop :for i :from 1 :to 60
                :collect (format nil "Item ~2,'0D — selectable row" i))
          'vector))

(defun filtered-items (g)
  (unless (equal (gallery-filter g) (gallery-last-filter g))
    (setf (gallery-last-filter g) (copy-seq (gallery-filter g))
          (gallery-filtered-items g)
          (loop :for title :across *items* :for i :from 1
                :when (search (gallery-filter g) title :test #'char-equal)
                :collect i)))
  (gallery-filtered-items g))

(defun controls-page (g)
  (lui:label "Buttons, values, disabled controls, and shared state")
  (setf (gallery-name g)
        (lui:text-field
         :id :name :value (gallery-name g) :width (lui:grow)))
  (setf (gallery-volume g)
        (lui:slider
         :id :volume :value (gallery-volume g) :width (lui:grow)))
  (lui:label (format nil "Volume: ~D%" (round (* 100 (gallery-volume g)))))
  (setf (gallery-enabled g)
        (lui:checkbox "Enabled" :id :enabled :value (gallery-enabled g)))
  (lui:row (:gap (lui:units 1))
    (when (lui:button "Say hello" :id :hello) (incf (gallery-count g)))
    (when (lui:button "Reset" :id :reset) (setf (gallery-count g)
                                                0))
    (lui:button "Disabled" :id :disabled :disabled-p t))
  (lui:table (:width (lui:grow) :column-gap (lui:units 1)
                     :gap (lui:units 0.5))
    (lui:table-row ()
      (lui:label "Greeting")
      (lui:table-cell ()
        (setf (gallery-greeting g)
              (lui:searchable-combobox
               '("Hello" "Bonjour" "Hola" "Hallo" "Ciao")
               :id :greeting :value (gallery-greeting g)
               :width (lui:grow)
               :accessible-name "Greeting"))))
    (lui:table-row ()
      (lui:label "Tone")
      (lui:row (:gap (lui:units 0.5))
        (setf (gallery-tone g)
              (lui:radio
               :casual "Casual"
               :id :casual :value (gallery-tone g))
              (gallery-tone g)
              (lui:radio
               :excited "Excited"
               :id :excited :value (gallery-tone g))))))
  (lui:label (format nil "~A ~A~A (~D)" (gallery-greeting g) (gallery-name g)
                     (if (eq (gallery-tone g) :excited) "!" "") (gallery-count g)))
  (lui:label "Hover, press, and use Tab to compare interaction states."))

(defun editing-page (g)
  (lui:label "Date")
  (setf (gallery-date g)
        (lui:date-picker :id :appointment :value (gallery-date g)))
  (lui:label "Readline-style editing")
  (setf (gallery-editor g)
        (lui:text-field
         :id :editor :value (gallery-editor g) :width (lui:grow)))
  (lui:label (format nil "~D characters" (length (gallery-editor g))))
  (when (lui:button "Restore sample" :id :restore-text)
    (setf (gallery-editor g) "The quick brown fox jumps over the lazy dog."))
  (dolist (line '("Ctrl-A / Ctrl-E: beginning / end of line"
                  "Ctrl-B / Ctrl-F: backward / forward character"
                  "Alt-B / Alt-F: backward / forward word"
                  "Ctrl-K / Ctrl-U: kill to end / beginning"
                  "Ctrl-W / Alt-D: kill previous / next word"
                  "Ctrl-Y: yank killed text; Ctrl-T: transpose"
                  "Ctrl-D / Ctrl-H: delete / backspace"
                  "Shift + arrows: select; Ctrl-Shift-A: select all"))
    (lui:label line :id line)))

(defun positioning-scene (g)
  (let* ((previous (lui:previous-box :position-stage))
         (x (+ (if previous (lui:box-x previous) 0)
               (lui:resolve-units (lui:units (gallery-manual-x g)))))
         (y (+ (if previous (lui:box-y previous) 0)
               (lui:resolve-units (lui:units (gallery-manual-y g))))))
    (unless previous (lui:request-frame))
    (lui:panel
        (:id :position-stage :width (lui:grow)
             :height (lui:fixed (lui:units 28)) :clip-p t
             :padding (lui:units 1) :gap (lui:units 1))
      (dotimes (i 4)
        (lui:button (format nil "Automatic ~D" (1+ i))
                    :id (list :automatic i)
                    :width (lui:fixed (lui:units 18))
                    :height (lui:fit)))
      (when (lui:button "Manual button"
                        :id :manual-button :position :fixed :offset-x x
                        :offset-y y
                        :width (lui:fixed (lui:units 18))
                        :height (lui:fit)
                        :background "#308cc6" :foreground "#ffffff")
        (incf (gallery-manual-clicks g)))
      (lui:text-field
       :id :manual-editor :default-value "Manual editor"
       :position :fixed :offset-x (+ x (lui:resolve-units (lui:units 20)))
       :offset-y (+ y (lui:resolve-units (lui:units 4)))
       :width (lui:fixed (lui:units 18))
       :height (lui:fit)))))

(defun positioning-controls (g)
  (lui:label "Move the manual widgets; automatic siblings keep their positions.")
  (lui:label (format nil "Manual X ~D / Y ~D; clicks ~D"
                     (round (gallery-manual-x g))
                     (round (gallery-manual-y g)) (gallery-manual-clicks g)))
  (setf (gallery-manual-x g)
        (lui:slider :id :manual-x :value (gallery-manual-x g)
                    :minimum 0 :maximum 36 :step 1 :width (lui:grow))
        (gallery-manual-y g)
        (lui:slider :id :manual-y :value (gallery-manual-y g)
                    :minimum 0 :maximum 12 :step 1
                    :width (lui:grow)))
  (lui:label "Manual widgets can overlap. Use a layout container to reserve space.")
  (positioning-scene g))

(defun context-actions (g)
  "Declare a dynamic menu shared by a passive label and its container."
  (when (lui:menu-item "Reset message")
    (setf (gallery-menu-action g) "Reset from context menu"))
  (lui:menu "More" ()
    (when (lui:menu-item "Say hello")
      (setf (gallery-menu-action g) "Hello from context menu")))
  (values))

(defun floating-controls (g)
  "Demonstrate nested action menus and arbitrary floating content."
  (lui:menu-bar (:id :demo-menu-bar)
    (lui:menu "File" (:id :demo-file-menu)
      (when (lui:menu-item "New document")
        (setf (gallery-menu-action g) "New document selected"))
      (lui:menu "Export" (:id :demo-export-menu)
        (when (lui:menu-item "Export PDF")
          (setf (gallery-menu-action g) "Export PDF selected"))
        (when (lui:menu-item "Export image")
          (setf (gallery-menu-action g) "Export image selected")))
      (lui:hr)
      (lui:menu-item "Unavailable" :disabled-p t))
    (lui:menu "Edit" (:id :demo-edit-menu)
      (when (lui:menu-item "Reset message")
        (setf (gallery-menu-action g) "Choose a menu action")))
    (when (lui:menu-item "Customers" :id :demo-customers)
      (setf (gallery-menu-action g) "Customers selected")))
  (lui:label (gallery-menu-action g) :context-menu (lambda () (context-actions g)))
  (lui:button "Right-click for actions" :id :demo-context-target :context-menu (lambda () (context-actions g)))
  (setf (gallery-name g)
        (lui:text-field :value (gallery-name g)
                        :context-menu
                        (lambda ()
                          (lui:default-context-menu)
                          (when (lui:menu-item "Reset name")
                            (setf (gallery-name g) "Common Lisp")))))
  (lui:floating-expander "Settings" (:id :demo-settings)
                         (lui:label "Floating content can contain ordinary controls.")
                         (setf (gallery-enabled g)
                               (lui:checkbox "Enabled" :value (gallery-enabled g)))
                         (lui:floating-expander "More" () (lui:label "A nested floating pane")))
  (lui:row () (lui:spinner :id :demo-spinner) (lui:label "Loading")))

(defun layout-page (g)
  (positioning-controls g)
  (lui:label "Resize the window: percentages and grow share the space.")
  (lui:hr)
  (lui:row (:width (lui:grow))
    (lui:label "Left")
    (lui:spacer :width (lui:grow))
    (lui:vr)
    (lui:spacer :width (lui:fixed (lui:units 1)))
    (lui:label "Right"))
  (setf (gallery-split g)
        (lui:slider
         :id :split :value (gallery-split g)
         :minimum 0.15
         :maximum 0.7
         :step 0.05
         :width (lui:grow)))
  (lui:row (:id :split-panels :width (lui:grow) :gap (lui:units 1)
                :height (lui:fit (lui:units 8)))
    (lui:panel (:id :split-panel :width (lui:percent (gallery-split g))
                    :height (lui:grow)
                    :padding (lui:units 1))
      (lui:label (format nil "~D% width" (round (* 100 (gallery-split g)))))
      (lui:label "Text wraps as this panel becomes narrower."))
    (lui:panel (:width (lui:grow) :height (lui:grow) :padding
                       (lui:units 1))
      (lui:label "Grow")
      (lui:label "I take the remaining width, after gaps.")))
  (when
      (lui:button (format nil "Alignment: ~A" (gallery-alignment g)) :id :align)
    (setf (gallery-alignment g) (case (gallery-alignment g)
                                  (:start :center) (:center :end)
                                  (otherwise :start))))
  (lui:panel (:width (lui:grow) :height (lui:fixed (lui:units 6))
                     :direction :row :align (gallery-alignment g) :cross-align :center :padding (lui:units 1)
                     :gap (lui:units 1))
    (lui:button "Fit" :id :fit-a)
    (lui:button "Content-sized" :id :fit-b)
    (lui:button "Items" :id :fit-c)))

(defun scroll-page (g)
  (lui:label "Filter, scroll, and select an item. Values survive page changes.")
  (setf (gallery-filter g)
        (lui:text-field
         :id :filter :value (gallery-filter g) :width (lui:grow)))
  (lui:label (format nil "Selected item: ~D" (gallery-selection g)))
  (lui:panel (:id :results :width (lui:grow) :height (lui:grow)
                  :scroll-p t
                  :padding (lui:units 1) :gap (lui:units 1))
    (loop :for i :in (filtered-items g)
          :for title := (aref *items* (1- i))
          :for alpha := (if (= i (gallery-selection g)) 0.85 0.3)
          :do (when
                  (lui:button
                   title
                   :id (list :item i) :width (lui:grow) :opacity alpha)
                (setf (gallery-selection g) i)))))

(defun styles-content (g)
  (lui:label "Customize the active toolkit.")
  (when (and (eq (gallery-toolkit g) lui.toolkit:glass)
             (not (lui:text-mode-p)))
    (lui:label (format nil "Opacity: ~D%"
                       (round (* 100 (gallery-opacity g)))))
    (setf (gallery-opacity g)
          (lui:slider
           :id :opacity :value (gallery-opacity g) :width (lui:grow)))
    (lui:label (format nil "Frost: ~D; corner radius: ~D"
                       (round (gallery-frost g)) (round (gallery-radius g))))
    (setf (gallery-frost g)
          (lui:slider
           :id :frost :value (gallery-frost g)
           :maximum 24
           :step 1
           :width (lui:grow))
          (gallery-radius g)
          (lui:slider
           :id :radius :value (gallery-radius g)
           :maximum 24
           :step 1
           :width (lui:grow))))
  (let* ((terminal (lui:text-mode-p))
         (opacity (if terminal 1 (gallery-opacity g)))
         (frost (if terminal 0 (gallery-frost g)))
         (radius (if terminal 0 (gallery-radius g))))
    (flet ((sample (id title color)
             (lui:button
              title
              :id id
              :width (lui:grow)
              :background color
              :foreground "#ffffff"
              :opacity opacity
              :radius radius
              :frost frost)))
      (lui:row (:width (lui:grow) :gap (lui:units 1))
        (loop :for color :in '("#335d91" "#81456d" "#286e63")
              :for title :in '("Ocean" "Orchid" "Forest")
              :for id := (list :sample title)
              :when
              (if (eq (gallery-toolkit g) lui.toolkit:glass)
                  (sample id title color)
                  (let ((activated nil))
                    (lui:panel (:id (list :sample-panel title)
                                    :width (lui:grow) :padding (lui:units 2)
                                    :gap (lui:units 1) :background color)
                      (lui:label title :foreground "#ffffff")
                      (setf activated (sample id "Preview" color)))
                    activated))
              :do (setf (gallery-preview g) title
                        (gallery-preview-color g) color)))
      (flet ((preview ()
               (let ((color (gallery-preview-color g)))
                 (lui:panel (:id :style-preview :width (lui:grow)
                                 :padding (lui:units 1) :gap (lui:units 1)
                                 :background color :opacity opacity
                                 :frost frost :radius radius)
                   (lui:label (format nil "Preview: ~A" (gallery-preview g)) :foreground "#ffffff")
                   (when (sample :preview-action "Try this style" color)
                     (incf (gallery-preview-count g)))
                   (lui:label (format nil "Activated ~D times" (gallery-preview-count g))
                              :foreground "#ffffff")))))
        (if (or terminal (not (eq (gallery-toolkit g) lui.toolkit:glass)))
            (preview)
            (progn
              (lui:label "Frost softens stripes; lower opacity reveals more backdrop.")
              (lui:column (:width (lui:grow) :height (lui:fixed (lui:units 14)) :clip-p t)
                (lui:row (:width (lui:grow) :height (lui:grow))
                  (dotimes (i 48)
                    (let ((color (if (evenp i) "#17304d" "#dbe7ed")))
                      (lui:panel (:id i :width (lui:grow) :height (lui:grow)
                                      :opacity 1 :radius 0 :frost 0
                                      :background color)))))
                (lui:column (:position :absolute :offset-x (lui:units 1) :offset-y
                                       (lui:units 1)
                                       :width (lui:percent 0.95))
                  (preview)))))))))

(defun styles-page (g)
  (when (lui:text-mode-p)
    (lui:label "Terminal preview uses solid colors; no blur or transparency."))
  (styles-content g))

(defun modal-p (g)
  (%lui.example.seven:modal-p (gallery-seven g)))

(defun draw-gallery (g)
  (lui:panel (:id :window :scroll-p nil :width (lui:grow) :height (lui:grow)
                  :background (let ((colors (lui:toolkit-palette)))
                                (getf colors :window-background (getf colors :background)))
                  :opacity 1 :radius 0 :frost 0
                  :padding (lui:units 1) :gap (lui:units 1))
    (lui:row (:width (lui:grow) :gap (lui:units 1) :cross-align :center)
      (lui:label "LUI feature gallery" :width (lui:grow))
      (lui:label (ecase (gallery-toolkit g)
                   (lui.toolkit:glass "Toolkit: Glass")
                   (lui.toolkit:motif "Toolkit: Motif")
                   (lui.toolkit:garnet "Toolkit: Garnet")
                   (lui.toolkit:macos "Toolkit: macOS")
                   (lui.toolkit:qt "Toolkit: Qt")))
      (lui:button
       "Cycle toolkit"
       :id :toolkit :disabled-p (modal-p g))
      (when
          (lui:button
           "Show debugger"
           :id :debugger-toggle :disabled-p (modal-p g))
        (lui:set-debugger-enabled t)))
    (lui:row (:width (lui:grow) :gap (lui:units 1) :cross-align :center)
      (lui:label (format nil "Palette: ~A" (string-capitalize (symbol-name (gallery-palette g)))))
      (lui:button
       "Cycle palette"
       :id :palette :disabled-p (modal-p g)))
    (lui:row (:width (lui:grow) :gap (lui:units 1) :cross-align :center)
      (lui:label (lui:frame-rate-label) :width (lui:grow))
      (when (lui:button (if (lui:frame-rate-limit) "Uncap FPS" "Cap FPS (240)")
                        :id :fps-limit :disabled-p (modal-p g))
        (lui:set-frame-rate-limit (if (lui:frame-rate-limit) nil 240))))
    (lui:row (:width (lui:grow) :gap (lui:units 1))
      (dolist (page *pages*)
        (when
            (lui:tab
             (second page)
             :id (list :page (first page))
             :selected-p (eq (gallery-page g) (first page))
             :disabled-p (modal-p g))
          (setf (gallery-page g) (first page)))))
    (lui:panel (:id (list :body (gallery-page g)) :width (lui:grow)
                    :height (lui:grow)
                    :scroll-p (not (member (gallery-page g) '(:scroll :seven)))
                    :padding (lui:units 1) :gap (lui:units 1))
      (case (gallery-page g)
        (:controls (controls-page g))
        (:editing (editing-page g))
        (:layout (layout-page g))
        (:scroll (scroll-page g))
        (:styles (styles-page g))
        (:menus (floating-controls g))
        (:seven
         (%lui.example.seven:draw-content (gallery-seven g)))))))

(defun draw (g)
  (when (and (not (modal-p g)) (lui:activated-p :toolkit))
    (setf (gallery-toolkit g) (or (second (member (gallery-toolkit g) *toolkits*))
                                  (first *toolkits*))))
  (when (and (not (modal-p g)) (lui:activated-p :palette))
    (let ((names (lui:available-palettes)))
      (setf (gallery-palette g)
            (aref names (mod (1+ (position (gallery-palette g) names)) (length names))))))
  (lui:with-toolkit ((gallery-toolkit g))
    (lui:with-palette ((gallery-palette g))
      (draw-gallery g)))
  (unless (lui:frame-rate-limit) (lui:request-frame)))

(defun make-demo (&optional (gallery (make-gallery)))
  (lambda () (draw gallery)))

(defun main (&key (interactive t))
  (lui:run (make-demo) :title "LUI feature gallery" :interactive interactive))
