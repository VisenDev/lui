(defpackage #:%lui.tests.interaction
  (:use #:cl #:lui #:%lui.tests.support)
  (:export #:run-tests))
(in-package #:%lui.tests.interaction)

(defun test-shared-helpers ()
  ;; Key constants are package-owned symbols, including names shared with CL.
  (dolist (key (list lui.key:enter lui.key:equal lui.key:quote lui.key:t
                     lui.key:keypad-enter lui.key:shift-word-right))
    (assert (eq (symbol-package key) (find-package :lui.key)))
    (assert (eq key (symbol-value key)))
    (assert (typep key 'lui.key:key)))
  (assert (not (typep :enter 'lui.key:key)))
  (assert (char= #\a (lui.key:key->char lui.key:a)))
  (assert (null (lui.key:key->char lui.key:f1)))
  (assert (equal (list lui.key:a lui.key:left-shift)
                 (multiple-value-list (lui.key:char->key #\A))))
  (assert (eq lui.key:enter (lui.key:char->key #\Newline)))
  (assert (null (lui.key:char->key (code-char 955))))
  ;; Activation remains observable before and after a control consumes input.
  (let ((context (make-test-context)))
    (with-frame (context 20 5 :events
                         (vector (lui.protocols:event-make :kind :activate :key
                                             lui.key:enter
                                             :id :editor)))
      (assert (lui:key-pressed-p lui.key:enter))
      (assert (activated-p :editor))
      (take-events :editor)
      (assert (lui:key-pressed-p lui.key:enter)))
    (with-frame (context 20 5 :events
                         (vector (lui.protocols:event-make :kind :activate :key
                                             lui.key:enter)))
      (assert (lui:key-pressed-p lui.key:enter)))
    (with-frame (context 20 5)
      (assert (not (lui:key-pressed-p lui.key:enter)))))

  (assert (= 1 (list-index lui.key:down 0 3)))
  (assert (= 2 (list-index lui.key:down 2 3)))
  (assert (= 0 (list-index lui.key:home 2 3)))
  (assert (null (list-index lui.key:down 0 0)))
  (let* ((control (lui.protocols:event-make :kind :text :value (string (code-char 1))))
         (normalized (text-input-event control t)))
    (assert (eq :key (lui.protocols:event-kind normalized)))
    (assert (eq lui.key:home (lui.protocols:event-key normalized)))
    (assert (null (text-input-event control nil))))
  (multiple-value-bind (first end)
      (visible-span 999 20 10 4 26)
    (assert (<= 0 first end 26)))
  (let ((context (make-test-context)))
    (with-frame (context 20 5 :events
                         (vector (lui.protocols:event-make :kind :text :id :editor
                                             :value "!")))
      (assert (typep (event-targets) '(vector t)))
      (assert (find :editor (event-targets)))
      (let ((events (events-for :editor)))
        (assert (typep events '(vector lui.protocols:event)))
        (assert (equal "!" (lui.protocols:event-value (aref events 0)))))
      (reset-editor :editor "abc")
      (let ((text (edit-value :editor "abc")))
        (assert (equal "abc!" text))
        (let ((events (take-events :editor)))
          (assert (typep events '(vector lui.protocols:event)))
          (assert (zerop (length events))))
        (%lui.tests.support::draw-text-field (list :id :editor :value
                                              text))))
    (let ((widget (element-content
                    (gethash (widget-id :editor context)
                      (context-ids context)))))
      (assert (equal "abc!" (widget-value widget)))))
  (let ((context (make-test-context)))
    (flet ((draw ()
             (column (:id :view :width (fixed 10) :height (fixed 8)
                          :scroll-p t)
               (emit (make-element :width (fixed 100) :height (fixed 100))))))
      (with-frame (context 20 20) (draw))
      (with-frame (context 20 20 :events
                           (list (lui.protocols:event-make :kind :key :key lui.key:escape
                                             :id :key)))
        (assert (lui:key-pressed-p lui.key:escape))
        (assert (reveal-rect :view 30 40 4 4
                                            :leading-x 2 :leading-y 1))
        (draw))
      (let ((*context* context))
        (multiple-value-bind (x y) (scroll-position :view)
          (assert (= x 24)) (assert (= y 36))))
      (with-frame (context 20 20)
        (assert (not (reveal-rect :view 30 40 4 4
                                                :leading-x 2 :leading-y 1)))
        (draw))
      (assert (null (context-next-frame context))))))

(defun scroll-frame (context &rest events)
  (with-frame (context 100 100 :events events)
    (column (:id :view :width (fixed 20) :height (fixed 20) :scroll-p
      t)
      (emit (make-element :width (fixed 20) :height (fixed 5000))))))

(defun scroll-offset (context &optional (id :view))
  (element-scroll-y (gethash (widget-id id context)
                      (context-ids context))))

(defun wheel (amount &optional (mode :auto))
  (lui.protocols:event-make :kind :scroll :x 1 :y 1 :value amount :scroll-mode mode))

(defun test-wheel-momentum ()
  (let ((one (make-context)) (many (make-context)))
    (dolist (context (list one many))
      (scroll-frame context)
      (scroll-frame context (wheel 32))
      (assert (< 0 (scroll-offset context) 32))
      (assert (> (context-next-frame context)
                 (context-time context))))
    ;; Different redraw rates cover the same distance at the same elapsed time.
    (advance-scroll
     one (+ (context-time one) 0.05d0))
    (dotimes (step 5)
      (advance-scroll
       many (+ (context-time many) (* (1+ step) 0.01d0))))
    (assert (< (abs (- (scroll-offset one) (scroll-offset many))) 1d-7))
    (advance-scroll one (+ (context-time one) 1))
    (assert (< (abs (- (scroll-offset one) 32)) 1d-7))
    (assert (null (context-scroll-motion one))))
  (let ((burst (make-context)) (isolated (make-context)))
    (dolist (context (list burst isolated)) (scroll-frame context))
    (dotimes (tick 5)
      (setf (context-time burst) (* tick 0.02d0)
            (context-time isolated) tick)
      (wheel-scroll burst (wheel 32))
      (wheel-scroll isolated (wheel 32))
      (advance-scroll isolated (+ tick 1)))
    (advance-scroll burst 1)
    ;; A quick wheel burst travels faster, but its gain remains bounded.
    (assert (= (scroll-offset isolated) 160d0))
    (assert (< 160 (scroll-offset burst) (* 160 2.05d0)))
    (assert (null (context-scroll-motion burst))))
  (let ((context (make-context)))
    (scroll-frame context)
    (scroll-frame context (wheel 32 :immediate))
    (assert (= 32 (scroll-offset context)))
    (assert (null (context-next-frame context)))
    ;; OS-provided inertia neither gains distance nor starts a second tail.
    (scroll-frame context (wheel 32 :immediate) (wheel 16 :immediate))
    (assert (= 80 (scroll-offset context)))
    (assert (null (context-scroll-motion context)))
    (scroll-frame context (wheel 32))
    (let ((position (scroll-offset context)))
      (scroll-frame context (lui.protocols:event-make :kind :key :key lui.key:down))
      (assert (= position (scroll-offset context)))
      (assert (null (context-next-frame context))))
    (scroll-frame context (wheel 32))
    (with-frame (context 100 100)
      (scroll-to :view 0 10)
      (column (:id :view :width (fixed 20) :height (fixed 20)
                   :scroll-p t)
        (emit (make-element :height (fixed 5000)))))
    (assert (= 10 (scroll-offset context)))
    (assert (null (context-next-frame context)))
    (scroll-frame context (wheel 32))
    (scroll-frame context (wheel -32))
    (advance-scroll context
                              (+ (context-time context) 1))
    (assert (= 0 (scroll-offset context)))
    (assert (null (context-scroll-motion context)))
    (scroll-frame context (wheel 32))
    (with-frame (context 101 100)
      (column (:id :view :height (fixed 20) :scroll-p t)
        (emit (make-element :height (fixed 5000)))))
    (assert (null (context-next-frame context)))
    (assert (null (context-scroll-motion context))))
  ;; Case-distinct string IDs must start separate momentum tails.
  (let ((context (make-context)))
    (with-frame (context 100 100)
      (row ()
        (dolist (id '("A" "a"))
          (column (:id id :width (fixed 20) :height (fixed 20)
                       :scroll-p t)
            (emit (make-element :height (fixed 5000)))))))
    (setf (context-time context) 0)
    (wheel-scroll context (wheel 32))
    (setf (context-time context) 0.02d0)
    (let ((lui.protocols:event (wheel 32)))
      (setf (lui.protocols:event-x lui.protocols:event) 21)
      (wheel-scroll context lui.protocols:event))
    (advance-scroll context 1)
    (assert (= 0 (scroll-offset context "A")))
    (assert (= 32 (scroll-offset context "a"))))
  (let ((context (make-test-context)))
    (scroll-frame context)
    (scroll-frame context (wheel 3))
    (assert (= 3 (scroll-offset context)))
    ;; The real terminal adapter can explicitly opt its wheel into physics.
    (scroll-frame context (wheel 3 :smooth))
    (assert (< 3 (scroll-offset context) 6))
    (assert (context-next-frame context)))
  (let ((context (make-context)))
    (flet ((draw ()
             (column (:id :outer :width (fixed 20) :height (fixed 20)
                          :scroll-p t)
               (column (:id :inner :width (grow) :height (fixed 10)
                            :scroll-p t)
                 (emit (make-element :height (fixed 100))))
               (emit (make-element :height (fixed 100))))))
      (with-frame (context 100 100) (draw))
      (with-frame (context 100 100 :events (list (wheel 120))) (draw))
      (advance-scroll context
                                (+ (context-time context) 1))
      (assert (= 90 (scroll-offset context :inner)))
      (assert (= 30 (scroll-offset context :outer)))
      ;; Exhausting both scroll ranges stops, rather than requesting idle frames.
      (with-frame (context 100 100 :events (list (wheel 1000))) (draw))
      (advance-scroll context
                                (+ (context-time context) 1))
      (assert (= 90 (scroll-offset context :outer)))
      (assert (null (context-scroll-motion context)))
      (with-frame (context 100 100 :events (list (wheel -32))) (draw))
      (with-frame (context 100 100) nil)
      (assert (null (context-scroll-motion context)))
      (assert (null (context-next-frame context))))))

(defparameter *macro-defaults*
  '(:background "#123456" :foreground "#ffffff"))

(define-toolkit :test-modern *macro-defaults*
  (panel modern-panel)
  (label modern-label)
  (button modern-button))

(defun test-toolkit-definitions ()
  (let ((context (make-test-context))
        (*macro-defaults* '(:background "#abcdef" :foreground "#010203")))
    (with-frame (context 40 20)
      (modern-panel (:id :modern-panel :padding 1)
        (modern-label "Modern")
        (modern-button "Action" :id :modern :width (fixed 11))))
    (let* ((node (gethash (widget-id :modern context)
                   (context-ids context)))
           (widget (element-content node)))
      (assert (eq :test-modern (widget-style widget)))
      (assert (string= "#abcdef" (widget-background widget)))
      (assert (= 11 (lui.protocols:box-width (element-box node)))))
    (loop :for (key value) :on *macro-defaults* :by #'cddr
          :do (assert (equal value
                             (getf (toolkit-defaults :test-modern)
                                   key))))))

(defun test-palettes ()
  (assert (equalp (available-palettes) #(:default :light :dark :ocean
          :forest)))
  (assert (palette-p +palette-default+))
  (assert (equal (palette-foreground +palette-dark+)
                 "#eeeeee"))
  (assert (handler-case (funcall (symbol-function 'call-with-palette)
                     (list :accent "#123456") (constantly nil))
            (error () t)))
  ;; Resolve a provider once per control, while observing changes within a frame.
  (let ((reads 0) (color "#112233") (context (make-test-context)))
    (register-toolkit :palette-provider :parent lui.toolkit:glass
      :defaults (lambda () (incf reads) (list :palette (list :cell-background
              color))))
    (with-frame (context 80 30)
      (with-toolkit (:palette-provider)
        (%lui.tests.support::draw-cell "First" (list :id :first))
        (setf color "#445566")
        (%lui.tests.support::draw-cell "Second" (list :id :second))))
    (assert (= reads 2))
    (dolist (entry '((:first . "#112233") (:second . "#445566")))
      (assert (equal (cdr entry)
                     (widget-color
                  (element-content (gethash (widget-id (car entry)
                  context) (context-ids context)))
                      :background)))))
  (register-toolkit :palette-parent :parent lui.toolkit:glass
                       :defaults '(:palette (:accent "#123456" :outline "#654321")))
  (register-toolkit :palette-child :parent :palette-parent
                       :defaults '(:palette (:background "#abcdef")))
  (assert (equal "#123456" (getf (toolkit-palette :palette-child)
          :accent)))
  (assert (equal "#abcdef" (getf (toolkit-palette :palette-child)
          :background)))
  (let ((context (make-test-context)))
    (with-frame (context 80 30)
      (with-palette ((make-palette :accent "#112233" :outline "#445566"))
        (with-toolkit (lui.toolkit:glass) (%lui.tests.support::draw-button
          "Glass"
                                     (list :id :glass)))
        (with-toolkit (lui.toolkit:motif)
          (with-palette ((make-palette :background "#778899"))
            (%lui.tests.support::draw-button "Motif" (list :id
              :motif
                                                      :accent "#aabbcc"))
            (panel (:id :palette-panel) (label "Panel"))))
        (with-toolkit (lui.toolkit:garnet) (%lui.tests.support::draw-button
          "Garnet"
                                      (list :id :garnet))))
      (with-toolkit (lui.toolkit:glass) (%lui.tests.support::draw-button
        "Default"
                                   (list :id :unscoped))))
    ;; Check after the scopes have unwound: widgets retain resolved colors.
    (flet ((color (id role)
             (widget-color (element-content (gethash (widget-id id
                  context) (context-ids context))) role)))
      (assert (equal "#112233" (color :glass :accent)))
      (assert (equal "#445566" (color :garnet :outline)))
      (assert (equal "#aabbcc" (color :motif :accent)))
      (assert (equal "#778899" (color :motif :background)))
      (assert (equal "#778899" (color :palette-panel :background)))
      (assert (equal "#303040" (color :glass :background)))
      (assert (equal "#ffffff" (color :garnet :background)))
      (assert (equal "#258bff" (color :unscoped :accent))))))

(defun test-named-palette-scope ()
  (let ((before (toolkit-palette)))
    (loop :for name :across (available-palettes)
          :for palette :in (list +palette-default+ +palette-light+
                                 +palette-dark+ +palette-ocean+
                                 +palette-forest+)
          :do (assert
               (equal (with-palette (name) (toolkit-palette))
                      (with-palette (palette)
                        (toolkit-palette)))))
    (with-palette (:dark)
      (with-palette ((make-palette :accent "#123456"))
        (assert (equal "#123456"
                       (getf (toolkit-palette) :accent)))
        (assert (equal "#eeeeee"
                       (getf (toolkit-palette) :foreground)))))
    (assert (equal before (toolkit-palette)))))

(defun test-disabled-date-picker ()
  "Disabling an open picker closes its overlay and rejects queued edits."
  (let ((context (make-test-context))
        (value "2026-11-06")
        (disabled nil))
    (labels ((frame (&rest events)
               (with-frame (context 60 32 :events events)
                 (setf value (date-picker :id :date :value value
                                         :disabled-p disabled))))
             (node (part)
               (gethash (widget-id (list :date part) context)
                        (context-ids context))))
      (frame)
      (frame (lui.protocols:event-make :kind :activate
               :id (widget-id '(:date :calendar) context)))
      (assert (node :popup))
      (setf disabled t)
      (frame (lui.protocols:event-make :kind :change
               :id (widget-id '(:date :input) context) :value "12/25/2026"))
      (assert (equal value "2026-11-06"))
      (assert (not (node :popup)))
      (assert (lui::element-disabled-p (node :field)))
      (dolist (part '(:input :calendar))
        (assert (widget-disabled-p (element-content (node part)))))
      (frame (lui.protocols:event-make :kind :activate
               :id (widget-id '(:date :calendar) context)))
      (assert (not (node :popup)))
      (frame (lui.protocols:event-make :kind :activate
               :id (widget-id '(:date :field) context)))
      (assert (not (node :popup)))
      (setf disabled nil)
      (frame)
      (frame (lui.protocols:event-make :kind :activate
               :id (widget-id '(:date :calendar) context)))
      (assert (node :popup)))))

(defun test-date-picker ()
  (assert (equalp #(2024 2 29) (parse-picker-date "02/29/2024")))
  (assert (equalp #(2024 2 29) (parse-picker-date "2024-02-29")))
  (dolist (text '("02/29/2023" "04/31/2024" "00/01/2024" "01/01/0000"
                  "2024-02-29T12:00" "12:00" "02/29/2024 12:00"))
    (assert (null (parse-picker-date text))))
  (let ((context (%lui.tests.support:make-test-context)))
    (with-frame (context 56 22)
      (%lui.tests.support::draw-date-picker (list :id :appointment :value "2026-11-06")))
    (assert (equal '(:appointment :input) (widget-key (hit
              context 1 1))))
    (dolist (text '("11/06/2026" "▦"))
      (assert (has-text-p context text))))
  (let ((context (make-test-context)))
    (dolist (style '(lui.toolkit:glass lui.toolkit:motif lui.toolkit:garnet))
      (with-toolkit (style)
        (with-frame (context 80 40)
          (%lui.tests.support::draw-date-picker
            (list :id style :value "2026-11-06")))
        (with-frame (context 80 40)
          (record-activation context
            (widget-id (list style :calendar) context))
          (%lui.tests.support::draw-date-picker (list :id style :value "2026-11-06")))
        (let* ((palette (toolkit-defaults))
               (day (element-content
                      (gethash (widget-id (list style :day 6) context)
                        (context-ids context)))))
          (assert (widget-value day))
          (assert (equal (widget-foreground day) (getf palette
                  :foreground)))
          (assert (equal (widget-background day) (getf palette
                  :background)))
          (assert (equal (widget-accent day) (getf palette
                  :accent)))))))
  (let ((context (make-test-context)) (value "2026-11-06"))
    (flet ((frame (&rest events)
             (with-frame (context 60 32 :events events)
               (setf value (%lui.tests.support::draw-date-picker (list :id
                  :date :value value))))))
      (dolist (xy '((3 1) (0 0)))
        (frame)
        (destructuring-bind (x y) xy
          (frame (lui.protocols:event-make :kind :press :x x :y y))
          (frame (lui.protocols:event-make :kind :release :x x :y y)))
        (assert (equal (widget-key (context-focus context)) '(:date
                :input)))
        (assert (gethash (widget-id '(:date :popup) context)
                  (context-ids context)))
        (frame (lui.protocols:event-make :kind :key :key lui.key:escape))
        (assert (null (gethash (widget-id '(:date :popup) context)
                        (context-ids context)))))
      (frame (lui.protocols:event-make :kind :change :id '(:date :input) :value
            "11/07/2026"))
      (assert (equal value "2026-11-07"))))
  (assert (= 4 (calendar-start 2026 1)))
  ;; Adjacent days at the lower bound use year zero before being disabled.
  (assert (equal '(0 12) (multiple-value-list (shift-month 1 1 -1))))
  (assert (= 31 (month-days 0 12)))
  (let ((context (%lui.tests.support:make-test-context))
        (value "2024-02-28"))
    (flet ((draw ()
             (column (:gap 1)
               (setf value (%lui.tests.support::draw-date-picker (list :id
                  :date :value value)))
               (%lui.tests.support::draw-button "Following control" (list
                :id :following)))))
      (with-frame (context 80 40) (draw))
      (let* ((picker (gethash (widget-id :date context)
                       (context-ids context)))
             (following (gethash (widget-id :following context)
                          (context-ids context)))
             (following-y (lui.protocols:box-y (element-box
                  following))))
        ;; Opening the calendar paints over the space below the field; layout
        ;; keeps the following control at its original position.
        (with-frame (context 80 40 :events
                     (list (lui.protocols:event-make :kind :activate :id '(:date
                    :calendar))))
          (draw))
        (assert (= following-y
                   (lui.protocols:box-y
                    (element-box
                      (gethash (widget-id :following context)
                        (context-ids context))))))
        (assert picker)
        (assert (visible-text-p context "February 2024"))
        (let ((days 0))
          (walk-elements (context-root context)
            (lambda (node)
              (let ((id (widget-key (element-id node))))
                (when (and (consp id) (member (second id) '(:day :adjacent)))
                  (incf days)))))
          (assert (= days 42))))
      (with-frame (context 80 40
                   :events (list (lui.protocols:event-make :kind :activate
                                             :id '(:date :day 29))))
        (draw))
      (assert (equal value "2024-02-29"))
      ;; Editable drafts update the model only when the full date is valid.
      (with-frame (context 80 40
                   :events (list (lui.protocols:event-make :kind :change
                                             :id '(:date :input)
                                             :value "03/01/2024")))
        (draw))
      (assert (equal value "2024-03-01"))
      (with-frame (context 80 40
                   :events (list (lui.protocols:event-make :kind :change
                                             :id '(:date :input)
                                             :value "02/30/2024")))
        (draw))
      (assert (equal value "2024-03-01"))
      (with-frame (context 80 40 :events
                   (list (lui.protocols:event-make :kind :activate :id '(:date :calendar))))
        (draw))
      (with-frame (context 80 40
                   :events (list (lui.protocols:event-make :kind :activate
                                             :id '(:date :clear))))
        (draw))
      (assert (null value))
      (with-frame (context 80 40 :events
                   (list (lui.protocols:event-make :kind :activate :id '(:date :calendar))))
        (draw))
      (with-frame (context 80 40
                   :events (list (lui.protocols:event-make :kind :activate
                                             :id '(:date :today))))
        (draw))
      (assert (equalp (parse-picker-date value)
                     (local-today)))
      (setf value "2024-12-31")
      (with-frame (context 80 40) (draw))
      (with-frame (context 80 40 :events
                   (list (lui.protocols:event-make :kind :activate :id '(:date :calendar))))
        (draw))
      (with-frame (context 80 40 :events (list (lui.protocols:event-make :kind :key :key
                                                           lui.key:right)))
        (draw))
      (assert (equal (widget-key (context-focus context)) '(:date :day
              1)))
      (with-frame (context 80 40 :events (list (lui.protocols:event-make :kind :activate)))
        (draw))
      (assert (equal value "2025-01-01")))))

(defun test-frame-limits ()
  (let ((context (make-context :min-fps 1 :max-fps 8)))
    (setf (context-time context) 10)
    (assert (= 1 (lui.protocols:backend-wait context nil 10)))
    (assert (= 0.125 (lui.protocols:backend-wait context t 10)))
    (setf (context-next-frame context) 10.5)
    (assert (= 0.5 (lui.protocols:backend-wait context nil 10)))
    (setf (context-next-frame context) 10)
    (assert (= 0.125 (lui.protocols:backend-wait context nil 10)))
    (assert (zerop (lui.protocols:backend-wait context nil 11)))
    (let ((*context* context))
      (set-frame-rate-limit nil)
      (assert (null (frame-rate-limit)))
      (assert (zerop (lui.protocols:backend-wait context t 10)))
      (assert (zerop (lui.protocols:backend-wait context nil 10)))
      (setf (context-next-frame context) nil)
      (assert (= 1 (lui.protocols:backend-wait context nil 10)))
      (set-frame-rate-limit 8)
      (assert (= 8 (frame-rate-limit)))
      (assert (= 0.125 (lui.protocols:backend-wait context t 10)))
      (assert (handler-case (progn (set-frame-rate-limit 0) nil)
                (lui.protocols:configuration-error () t))))))

(defun test-owned-widget-state ()
  (let ((context (make-test-context)) (other (make-test-context))
        (default "first") (visible t) value changed id)
    (flet ((draw (context &optional events)
             (with-frame (context 80 20 :events events)
               (when visible
                 (multiple-value-bind (new-value changed-p resolved-id)
                     (text-field :default-value default)
                   (setf value new-value
                         changed changed-p
                         id resolved-id))))))
      (draw context)
      (assert (equal value "first"))
      (assert (not changed))
      (let ((first-id id))
        (setf default "ignored")
        (draw context (vector (lui.protocols:event-make :kind :change :id id :value
                                "saved")))
        (assert (equal value "saved"))
        (assert changed)
        (assert (equal first-id id))
        (draw context)
        (assert (equal value "saved"))
        (assert (not changed))
        (draw other)
        (assert (equal value "ignored"))
        (draw context)
        (assert (equal value "saved")))
      (let ((*context* context)) (reset-editor id "reset"))
      (draw context)
      (assert (equal value "reset"))
      (setf visible nil)
      (draw context)
      (assert (zerop (hash-table-count (context-values context))))
      (setf visible t)
      (draw context)
      (assert (equal value "ignored")))))

(defun test-keyed-widget-state ()
  (let ((context (make-test-context)) (order '(0 1)) ids values)
    (flet ((draw (&optional events)
             (setf ids nil values nil)
             (with-frame (context 80 20 :events events)
               (dolist (key order)
                 (with-key key
                   (multiple-value-bind (value changed id)
                     (text-field :id 0 :default-value "")
                     (declare (ignore changed))
                     (push (cons key value) values)
                     (push (cons key id) ids))
                   (multiple-value-bind (checked changed id)
                     (checkbox "Enabled" :id 0)
                     (declare (ignore checked changed))
                     (assert (not (equal id (cdar ids))))))))))
      (draw)
      (let ((first-id (cdr (assoc 0 ids))))
        (setf order '(1 0))
        (draw (vector (lui.protocols:event-make :kind :change :id first-id :value "zero")))
        (assert (equal "zero" (cdr (assoc 0 values))))
        (assert (equal "" (cdr (assoc 1 values))))
        (assert (equal first-id (cdr (assoc 0 ids))))
        (let ((*context* context))
          (assert (handler-case (progn (with-key 0 (widget-id 0)) nil)
                    (lui.protocols:configuration-error () t))))))))

(defun test-controlled-widget-state ()
  (let ((context (make-test-context)) (model "model") value id)
    (flet ((draw (&optional events)
             (with-frame (context 80 20 :events events)
               (multiple-value-bind (text changed identity)
                 (text-field :value model :default-value
                    "unused")
                 (declare (ignore changed))
                 (setf value text id identity)))))
      (draw)
      (assert (equal "model" value))
      (draw (vector (lui.protocols:event-make :kind :change :id id :value "edit")))
      (assert (equal "edit" value))
      (draw)
      (assert (equal "model" value))
      (with-frame (context 80 20)
        (let ((order nil))
          (assert
           (null (checkbox "False"
                   :value (progn (push :value order) nil)
                   :options (progn (push :options order) (list :value t))
                   :default-value (progn (push :default order) t))))
          (assert (equal order '(:default :options :value))))))))

(defun test-automatic-widget-identity ()
  (let ((context (make-test-context)) ids (evaluations 0))
    (flet ((draw ()
             (with-frame (context 80 20)
               (setf ids
                 (list (nth-value 2 (text-field))
                   (nth-value 2 (text-field))))
            (button
              (progn (incf evaluations) "Once")
              :options (progn (incf evaluations) (list :id 0))))))
      (draw)
      (assert (= evaluations 2))
      (assert (not (equal (first ids) (second ids))))
      (let ((previous ids))
        (draw)
        (assert (equal previous ids)))
      (assert
        (handler-case
          (progn
            (with-frame (context 80 20)
              (dotimes (i 2)
                (declare (ignorable i))
                (text-field :id 0)))
            nil)
          (error () t))))))

(defun test-missing-widget-keys ()
  (let ((context (make-test-context)))
    (dolist (options (list nil (list :id 0) (list :id nil)))
      (let ((failure
              (handler-case
                  (with-frame (context 80 20)
                    (dotimes (i 2)
                      (text-field :options options)))
                (lui.protocols:configuration-error (condition) condition))))
        (assert (typep failure 'lui.protocols:configuration-error))
        (assert (eq :declare-widget (lui.protocols:error-operation failure)))
        (assert (eq :id (lui.protocols:error-setting failure)))
        (assert (search (if options "Repeated control key" "call site")
                        (princ-to-string failure)))))))

(defun test-styling-package-boundaries ()
  (dolist (name '("PALETTE-BACKGROUND" "REGISTER-TOOLKIT" "TOOLKIT-GEOMETRY"
                  "WITH-PALETTE" "MAKE-PALETTE" "WITH-TOOLKIT"))
    (assert (eq :external (nth-value 1 (find-symbol name :lui)))))
  (dolist (name '("*GLASS-DEFAULTS*" "*MOTIF-DEFAULTS*" "*MACOS-DEFAULTS*"
                  "*QT-DEFAULTS*" "*GARNET-DEFAULTS*"))
    (assert (boundp (find-symbol name :lui)))))

(defmacro container-drawers ()
  `(vector
    ,@(loop :for kind :in '(row column panel table
                            table-row table-cell)
            :collect
            `(lambda (clickable disabled)
               (,kind (:id :target :width 30 :height 8 :padding 1
                       :clickable-p clickable :disabled-p disabled)
                 (table-row (:width 20 :height 5)
                   (column ()
                     (label "Nested label")
                     (button "Edit" :id :child :width 10 :height 2)))
                 :ignored-body-value)))))

(defun test-clickable-containers ()
  (loop :for draw :across (container-drawers) :do
    (let ((context (make-test-context))
          (result nil)
          (outer nil)
          (clickable t)
          (disabled nil))
      (flet ((frame (&rest events)
               (with-frame (context 50 20 :events (coerce events 'vector))
                 (setf outer
                       (panel (:id :outer :clickable-p t :padding 0
                                   :width 40 :height 12)
                         (setf result (multiple-value-list
                                       (funcall draw clickable disabled))))))))
        (frame)
        (assert (= 2 (length result)))
        (assert (not (first result)))
        (assert (equal (second result) (widget-id :target context)))
        ;; Noninteractive descendants and padding resolve to the container.
        (dolist (lui.protocols:point '((2 1) (0 0) (29 7)))
          (destructuring-bind (x y) lui.protocols:point
            (frame (lui.protocols:event-make :kind :press :x x :y y))
            (assert (not (first result)))
            (frame (lui.protocols:event-make :kind :release :x x :y y))
            (assert (first result))
            (assert (not outer))))
        ;; A nested button owns its capture; neither ancestor activates.
        (frame (lui.protocols:event-make :kind :press :x 2 :y 2)
               (lui.protocols:event-make :kind :release :x 2 :y 2))
        (assert (gethash (widget-id :child context)
                         (context-activated context)))
        (assert (not (first result)))
        (assert (not outer))
        ;; Outside release, secondary buttons and cancellation never activate.
        (dolist (end (list (lui.protocols:event-make :kind :release :x 45 :y 15)
                          (lui.protocols:event-make :kind :cancel)))
          (frame (lui.protocols:event-make :kind :press :x 0 :y 0) end)
          (assert (not (first result))))
        (frame (lui.protocols:event-make :kind :press :button :secondary :x 0 :y 0)
               (lui.protocols:event-make :kind :release :button :secondary :x 0 :y 0))
        (assert (not (first result)))
        ;; Keyboard traversal reaches outer, target, then child.
        (frame (lui.protocols:event-make :kind :tab) (lui.protocols:event-make :kind :tab)
               (lui.protocols:event-make :kind :activate :key lui.key:enter))
        (assert (first result))
        (frame (lui.protocols:event-make :kind :activate :key lui.key:space))
        (assert (first result))
        ;; Disabling clears focus/capture and blocks the enclosing container.
        (frame (lui.protocols:event-make :kind :press :x 0 :y 0))
        (setf disabled t)
        (frame)
        (assert (null (context-active context)))
        (assert (null (context-focus context)))
        (frame (lui.protocols:event-make :kind :press :x 0 :y 0)
               (lui.protocols:event-make :kind :release :x 0 :y 0))
        (assert (not (first result)))
        (assert (not outer))
        (frame (lui.protocols:event-make :kind :press :x 2 :y 2)
               (lui.protocols:event-make :kind :release :x 2 :y 2))
        (assert (gethash (widget-id :child context)
                         (context-activated context)))
        ;; Disabled passive containers also block hits, without disabling children.
        (setf clickable nil)
        (frame)
        (frame (lui.protocols:event-make :kind :press :x 0 :y 0)
               (lui.protocols:event-make :kind :release :x 0 :y 0))
        (assert (not outer))
        (frame (lui.protocols:event-make :kind :press :x 2 :y 2)
               (lui.protocols:event-make :kind :release :x 2 :y 2))
        (assert (gethash (widget-id :child context)
                         (context-activated context)))
        ;; An ordinary container returns NIL even when its body returns true.
        (setf clickable nil disabled nil)
        (frame)
        (assert (not (first result)))
        (frame (lui.protocols:event-make :kind :press :x 0 :y 0)
               (lui.protocols:event-make :kind :release :x 0 :y 0))
        (assert outer)
        (assert (not (first result)))))))

(defun test-disabled-child-hit-blocking ()
  (let ((context (make-test-context))
        (disabled t)
        (outer nil))
    (flet ((frame (&rest events)
             (with-frame (context 50 20 :events (coerce events 'vector))
               (setf outer
                     (column (:clickable-p t :width 40 :height 10)
                       (button "Child" :id :child :width 10 :height 2
                                   :disabled-p disabled))))))
      (frame)
      (frame (lui.protocols:event-make :kind :press :x 1 :y 1)
             (lui.protocols:event-make :kind :release :x 1 :y 1))
      (assert (not outer))
      (assert (null (context-active context)))
      ;; Space outside the disabled child still belongs to its parent.
      (frame (lui.protocols:event-make :kind :press :x 20 :y 5)
             (lui.protocols:event-make :kind :release :x 20 :y 5))
      (assert outer)
      (setf disabled nil)
      (frame)
      (frame (lui.protocols:event-make :kind :press :x 1 :y 1)
             (lui.protocols:event-make :kind :release :x 1 :y 1))
      (assert (not outer))
      (assert (gethash (widget-id :child context)
                       (context-activated context))))))

(defun test-clickable-table-row ()
  (let ((context (make-test-context))
        (activated nil))
    (flet ((draw ()
             (table (:width 40 :column-gap 4)
               (setf activated
                     (table-row (:clickable-p t :height 5)
                       (table-cell () (label "Name"))
                       (table-cell () (label "Email")))))))
      (with-frame (context 40 10) (draw))
      ;; Both columns and their intervening gap belong to the same row.
      (dolist (x '(1 19 38))
        (with-frame (context 40 10 :events
                             (vector (lui.protocols:event-make :kind :press :x x :y 1)
                                     (lui.protocols:event-make :kind :release :x x :y 1)))
          (draw))
        (assert activated)))))

(defun test-container-clipping ()
  (let ((context (make-test-context))
        (activated nil)
        (visible t))
    (flet ((draw ()
             (column (:width 15 :height 5 :clip-p t :scroll-p t)
               (when visible
                 (setf activated
                       (column (:id :clipped :width 25 :height 12
                                    :clickable-p t)
                         (label "Content")))))))
      (with-frame (context 40 20) (draw))
      (assert (null (hit context 20 2)))
      (assert (null (hit context 2 8)))
      (assert (equal (hit context 2 2) (widget-id :clipped context)))
      (with-frame (context 40 20 :events
                           (vector (lui.protocols:event-make :kind :press :x 2 :y 2)))
        (draw))
      ;; Resize invalidates captured pointer geometry before a release.
      (with-frame (context 41 20 :events
                           (vector (lui.protocols:event-make :kind :release :x 2 :y 2)))
        (draw))
      (assert (not activated))
      (with-frame (context 41 20 :events
                           (vector (lui.protocols:event-make :kind :tab)
                                   (lui.protocols:event-make :kind :press :x 2 :y 2)))
        (draw))
      (setf visible nil)
      (with-frame (context 41 20) (draw))
      (assert (null (context-focus context)))
      (assert (null (context-active context))))))

(defun test-shortcuts-and-close ()
  "Match exact chords and keep close vetoes independent for each window."
  (dolist (mask '(2 8))
    (let ((lui.protocols:event (lui.protocols:event-make :kind :key :key lui.key:z :modifiers mask)))
      (assert (lui.protocols:event-shortcut-p lui.protocols:event lui.key:z :primary t))
      (assert (not (lui.protocols:event-shortcut-p lui.protocols:event lui.key:z)))
      (assert (not (lui.protocols:event-shortcut-p lui.protocols:event lui.key:z :primary t :shift t)))))
  (assert (lui.protocols:event-shortcut-p
           (lui.protocols:event-make :kind :key :key lui.key:z :modifiers 9)
           lui.key:z :primary t :shift t))
  (assert (not (lui.protocols:event-shortcut-p
                (lui.protocols:event-make :kind :key :key lui.key:z :modifiers 6)
                lui.key:z :primary t)))
  (assert (lui.protocols:event-shortcut-p
           (lui.protocols:event-make :kind :key :key lui.key:paste :modifiers 2)
           lui.key:v :primary t))
  (assert (not (lui.protocols:event-shortcut-p
                (lui.protocols:event-make :kind :press :key lui.key:z :modifiers 2)
                lui.key:z :primary t)))
  (let* ((calls 0)
         (allow nil)
         (context (make-test-context))
         (other (make-test-context)))
    (setf (context-on-close context)
          (lambda () (incf calls) (assert (eq *context* context)) allow))
    (assert (not (lui.protocols:backend-close-p context)))
    (assert (zerop calls))
    (assert (not (lui.protocols:backend-close-p context t)))
    (assert (= calls 1))
    (with-frame (context 30 10) (request-close) (request-close))
    (assert (not (lui.protocols:backend-close-p context)))
    (assert (= calls 2))
    (assert (not (lui.protocols:backend-close-p other)))
    (assert (lui.protocols:backend-close-p other t))
    (setf allow t)
    (with-frame (context 30 10) (request-close))
    (assert (lui.protocols:backend-close-p context))
    (assert (not (lui.protocols:backend-close-p context))))
  ;; The third modal action uses the same routing and focus trap as Save/Cancel.
  (let ((context (make-test-context))
        (answer nil))
    (labels ((draw ()
               (setf answer (confirm "Unsaved" :confirm-label "Save"
                                         :alternate-label "Discard"))))
      (with-frame (context 80 24) (draw))
      (let ((id (%lui.tests.widgets::dialog-action-id context "Discard")))
        (assert id)
        (with-frame (context 80 24 :events
                             (list (lui.protocols:event-make :kind :activate :id id)))
          (draw))
        (assert (eq answer :alternate))))))

(defun test-slider-preserves-off-grid-value ()
  "Idle, disabled and unrelated events preserve a supplied off-grid value."
  (let ((context (make-test-context))
        (value 3/2)
        (changed nil)
        (disabled nil))
    (labels ((frame (&optional events)
               (with-frame (context 80 24 :events events)
                 (multiple-value-setq (value changed)
                   (slider :id :off-grid :value value :minimum 1
                               :maximum 16 :step 1 :disabled-p disabled)))))
      (frame)
      (assert (= value 3/2)) (assert (not changed))
      (frame (list (lui.protocols:event-make :kind :key :key lui.key:z :id :off-grid)))
      (assert (= value 3/2)) (assert (not changed))
      (setf disabled t)
      (frame (list (lui.protocols:event-make :kind :change :value 4 :id :off-grid)))
      (assert (= value 3/2)) (assert (not changed))
      (setf disabled nil)
      (frame (list (lui.protocols:event-make :kind :change :value 3/2 :id :off-grid)))
      (assert (= value 1)) (assert changed)
      (frame (list (lui.protocols:event-make :kind :key :key lui.key:right :id :off-grid)))
      (assert (= value 2)) (assert changed))))

(define-toolkit 'alias-test *macro-defaults*
  (button named-action) (panel named-panel) (label named-label))

(defun test-explicit-toolkit-aliases ()
  (let ((context (make-test-context)))
    (with-frame (context 40 20)
      (named-panel (:id :aliases)
        (named-label "Alias" :id :alias-label)
        (named-action "Action" :id :alias-action)))
    (let ((widget (element-content
                   (gethash (widget-id :alias-action context)
                            (context-ids context)))))
      (assert (eq 'alias-test (widget-style widget)))))
  (dolist (form '((define-toolkit :bad nil old-panel old-label)
                  (define-toolkit :bad nil (unknown alias))
                  (define-toolkit :bad nil (label alias extra))
                  (define-toolkit :bad nil (label alias . extra))
                  (define-toolkit :bad nil (label nil))
                  (define-toolkit :bad nil (label :alias))
                  (define-toolkit :bad nil (label alias) (button alias))))
    (assert (handler-case (progn (macroexpand-1 form) nil)
              (configuration-error () t)))))

(defun test-unified-palettes ()
  (let ((context (make-test-context)))
    (dolist (palette (list :dark +palette-dark+
                           (lui:make-palette :foreground "#eeeeee"
                                             :selection "#34465e")))
      (with-frame (context 50 30)
        (label "Direct" :id :direct :palette palette
                        :background "#123456")
        (with-palette (palette) (label "Scoped" :id :scoped))
        (panel (:palette palette)
          (label "Child" :id :child)))
      (dolist (id '(:direct :scoped :child))
        (let ((widget (element-content (gethash (widget-id id context)
                                               (context-ids context)))))
          (assert (equal "#eeeeee" (widget-foreground widget)))
          (assert (equal "#34465e" (widget-color widget :selection)))))
      (assert (equal "#123456"
                     (widget-background
                      (element-content (gethash (widget-id :direct context)
                                                (context-ids context)))))))
    ;; Dynamic toolkit defaults accept the same palette values each frame.
    (let ((palette :dark))
      (register-toolkit :palette-designator :parent lui.toolkit:qt
        :defaults (lambda () (list :palette palette)))
      (dolist (value (list :dark +palette-light+))
        (setf palette value)
        (with-frame (context 40 20)
          (with-toolkit (:palette-designator)
            (label "Dynamic" :id :dynamic)))
        (assert (equal (if (eq value :dark) "#eeeeee" "#202124")
                       (widget-foreground
                        (element-content
                         (gethash (widget-id :dynamic context)
                                  (context-ids context)))))))))
  (dolist (palette '(:missing (not-a-keyword "white") (:foreground 5)
                     (:foreground) (:foreground . "white")))
    (assert (handler-case
                (progn
                  (register-toolkit :invalid-palette :defaults
                    (list :palette palette))
                  (toolkit-palette :invalid-palette)
                  nil)
              (configuration-error () t)))))

(defun test-date-picker-options ()
  (let ((context (make-test-context)))
    (with-frame (context 100 60)
      (date-picker :id :birthday :value "2026-12-10"
        :width (fixed 40) :height (fixed 8)
        :position :fixed :offset-x 17 :offset-y 13
        :font-size 30 :font-family :monospace :font-weight :bold
        :foreground "#123456" :accessible-name "Birthday")
      (label "Following" :id :following))
    (let* ((outer (gethash (widget-id :birthday context) (context-ids context)))
           (box (element-box outer))
           (input (element-content
                   (gethash (widget-id '(:birthday :input) context)
                            (context-ids context)))))
      (assert (= 17 (lui.protocols:box-x box)))
      (assert (= 13 (lui.protocols:box-y box)))
      (assert (= 40 (lui.protocols:box-width box)))
      (assert (= 8 (lui.protocols:box-height box)))
      (assert (= 30 (widget-font-size input)))
      (assert (eq :monospace (widget-font-family input)))
      (assert (eq :bold (widget-font-weight input)))
      (assert (equal "#123456" (widget-foreground input)))
      (assert (equal "Birthday" (widget-accessible-name input))))
    (assert (zerop (lui.protocols:box-y
                    (element-box
                     (gethash (widget-id :following context)
                              (context-ids context))))))))

(defun test-layout-scrollbars ()
  (dolist (kind '(:row :column :table :table-row :table-cell :panel))
    (let ((context (make-test-context))
          (visible t))
      (labels ((contents () (label "Tall" :height (fixed 30)))
               (draw ()
                 (let ((options (list :id :viewport :width (fixed 20)
                                      :height (fixed 5) :scroll-p t
                                      :scrollbar-p visible :scrollbar-width 2)))
                   (ecase kind
                     (:row (row (:options options) (contents)))
                     (:column (column (:options options) (contents)))
                     (:table (table (:options options)
                               (table-row ()
                                 (table-cell (:height (fixed 30)) (contents)))))
                     (:table-row (table-row (:options options)
                                   (table-cell (:height (fixed 30)) (contents))))
                     (:table-cell (table-cell (:options options) (contents)))
                     (:panel (panel (:options options) (contents))))))
               (frame (&rest events)
                 (with-frame (context 60 40 :events events) (draw)))
               (bar-id () (list :lui.scrollbar (widget-id :viewport context))))
        (frame)
        (assert (gethash (bar-id) (context-ids context)) ()
                "Missing scrollbar for ~S." kind)
        (frame (lui.protocols:event-make :kind :key :id (bar-id)
                                        :key lui.key:end))
        (let ((*context* context))
          (assert (plusp (nth-value 1 (scroll-position :viewport)))))
        (frame (lui.protocols:event-make :kind :key :id (bar-id)
                                        :key lui.key:home))
        (let ((*context* context))
          (assert (zerop (nth-value 1 (scroll-position :viewport)))))
        (setf visible nil)
        (frame)
        (assert (not (gethash (bar-id) (context-ids context))))))))

(defun test-panel-scrollbar-defaults ()
  (dolist (default '(nil t))
    (register-toolkit :panel-scrollbars :parent lui.toolkit:qt
      :defaults (list :panel-options
                      (list :scrollbar-p default :scrollbar-width 7)))
    (let ((context (make-test-context)))
      (setf (context-text-mode-p context) nil)
      (dolist (options '(nil (:scrollbar-p t :scrollbar-width 3)
                            (:scrollbar-p nil :scrollbar-width 3)))
        (with-frame (context 100 100)
          (with-toolkit (:panel-scrollbars)
            (panel (:id :viewport :width (fixed 40) :height (fixed 20)
                    :scroll-p t :options options)
              (label "Tall" :height (fixed 60)))))
        (let* ((id (widget-id :viewport context))
               (node (gethash id (context-ids context)))
               (visible (getf options :scrollbar-p default)))
          (assert (eq visible (lui::element-scrollbar-p node)))
          (assert (= (if options 3 7) (lui::element-scrollbar-width node)))
          (assert (eq visible
                      (not (null (gethash (list :lui.scrollbar id)
                                         (context-ids context)))))))))))

(defun run-tests ()
  (test-panel-scrollbar-defaults)
  (test-explicit-toolkit-aliases)
  (test-unified-palettes)
  (test-date-picker-options)
  (test-layout-scrollbars)
  (test-slider-preserves-off-grid-value)
  (test-shortcuts-and-close)
  (test-clickable-table-row)
  (test-container-clipping)
  (test-clickable-containers)
  (test-disabled-child-hit-blocking)
  (assert (find-package :lui.protocols))
  (assert (find-package :lui))
  (test-styling-package-boundaries)
  (test-missing-widget-keys)
  (test-owned-widget-state)
  (test-keyed-widget-state)
  (test-controlled-widget-state)
  (test-automatic-widget-identity)
  (test-named-palette-scope)
  (test-palettes)
  (test-frame-limits)
  (test-date-picker)
  (test-disabled-date-picker)
  (test-toolkit-definitions)
  (test-shared-helpers)
  (test-wheel-momentum)
  (let ((outer (current-toolkit)))
    (dolist (style '(lui.toolkit:glass lui.toolkit:motif lui.toolkit:garnet))
      (let ((context (make-test-context)) (evaluations 0)
            (checked nil) (number 3) (text "raw"))
        (labels ((node (id)
                   (gethash (widget-id id context)
                     (context-ids context)))
                 (appearance (id) (element-content (node id)))
                 (draw ()
                   (with-toolkit ((progn (incf evaluations) style))
                     (assert (eq style (current-toolkit)))
                     (label "Plain label")
                     (%lui.tests.support::draw-button "Plain button" (list
                    :id :plain))
                     (%lui.tests.support::draw-button "Sized" (list :id
                    :sized :width (progn (incf evaluations)
                                                       (fixed 9))
                                                               :height
                                                               (fixed 2)))
                     (%lui.tests.support::draw-tab "Tab" (list :id :tab
                                                          :selected-p t))
                     (setf checked (%lui.tests.support::draw-checkbox "Check"
                                     (list :id :check :value checked))
                       number (%lui.tests.support::draw-slider (list
                      :id :slider :value number :minimum 0 :maximum 10
                                                       :step 1))
                       text (%lui.tests.support::draw-text-field (list
                      :id :field :value text)))
                     (%lui.tests.support::draw-cell "Cell" (list :id :cell
                                                            :selected-p t))
                     (%lui.tests.support::draw-list-item "Item" (list :id
                    :item :selected-p t))
                     (%lui.tests.support::draw-gauge 0.5 (list :id :gauge))
                     (%lui.tests.support::draw-canvas nil (list :id
                                                           :canvas))
                     (panel (:id :panel :width (fixed 15)
                                 :padding 1)
                       (%lui.tests.support::draw-button "Inside"
                         (list :id :inside))
                       (with-toolkit (lui.toolkit:garnet)
                         (%lui.tests.support::draw-button "Nested"
                           (list :id :nested))))
                     (%lui.tests.support::draw-button "After" (list :id
                                                               :after))))
                 (frame (&rest events)
                   (with-frame (context 50 50 :events events) (draw))))
          (frame)
          (assert (= 2 evaluations))
          (assert (eq outer (current-toolkit)))
          (dolist (id '(:plain :sized :tab :check :slider :field :cell :item
                        :gauge :canvas :panel :inside :after))
            (assert (eq style (widget-style (appearance id)))))
          (assert (eq lui.toolkit:garnet
                      (widget-style (appearance :nested))))
          (assert (equal (getf (toolkit-defaults style)
                               :background)
                         (widget-background (appearance :plain))))
          (assert (= 9 (lui.protocols:box-width (element-box (node :sized)))))
          (assert (= 2 (lui.protocols:box-height (element-box (node :sized)))))
          (assert (= 15 (lui.protocols:box-width (element-box (node :panel)))))
          (assert (= 1 (element-padding (node :panel))))
          (assert (not (element-interactive-p (node :gauge))))
          (dolist (id '(:tab :cell :item))
            (assert (widget-value (appearance id))))
          (frame (lui.protocols:event-make :kind :activate :id :check)
                 (lui.protocols:event-make :kind :change :id :slider :value 7)
                 (lui.protocols:event-make :kind :change :id :field :value "edited"))
          (assert checked)
          (assert (= 7 number))
          (assert (equal "edited" text)))))
    ;; An explicit NIL option overrides a true toolkit default.
    (let ((*glass-defaults*
            (append '(:disabled-p t) *glass-defaults*))
          (context (make-test-context)))
      (with-frame (context 20 5)
        (with-toolkit (lui.toolkit:glass)
          (%lui.tests.support::draw-button "Inherited" (list :id
                                                        :inherited))
          (%lui.tests.support::draw-button "Enabled" (list :id :enabled
                                                      :disabled-p nil))))
      (assert (not (element-interactive-p
                     (gethash (widget-id :inherited context)
                       (context-ids context)))))
      (assert (element-interactive-p
                (gethash (widget-id :enabled context)
                  (context-ids context)))))
    (assert (handler-case (progn (with-toolkit (:unknown) t) nil)
              (error () t)))
    (assert (eq outer (current-toolkit))))
  (let ((received nil)
        (options (list :width (fixed 12)))
        (context (make-test-context)))
    (register-toolkit
     :test :parent lui.toolkit:motif :defaults '(:accent "#123456")
     :controls
     (list (cons :button
                 (lambda (id text opts)
                   (setf received (list id text opts))
                   (apply #'declare-widget :button
                          (current-toolkit) id text
                          (append opts (toolkit-defaults)))))))
    (register-toolkit :test-child :parent :test)
    (with-frame (context 30 10)
      (with-toolkit (:test)
        (assert (eq :test (current-toolkit)))
        (%lui.tests.support::draw-button "Custom" (list* :id :custom options))
        (label "Inherited")
        (panel (:id :custom-panel)
          (label "Child"))))
    (assert (equal (list (widget-key (first received)) (second received))
              '(:custom "Custom")))
    (assert (equal (third received) options))
    (assert (equal "#123456"
                   (getf (toolkit-defaults :test) :accent)))
    (assert (equal "#b8b8b8"
                   (getf (toolkit-defaults :test-child)
                         :background)))
    (let ((widget (element-content
                    (gethash (widget-id :custom context)
                      (context-ids context)))))
      (assert (eq :test (widget-style widget)))
      (assert (equal "#123456" (widget-accent widget)))))
  (format t "Public toolkit scopes, controls, options and panels passed.~%")
  t)
