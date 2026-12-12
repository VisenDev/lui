(in-package #:%lui.tests.ui-fuzz)

(defun state-probe-frame (context tree &rest events)
  "Run the ordinary layout/state oracles after each input transition."
  (call-with-frame context 200 160 (lambda () (lui.retained:draw tree)) :events events)
  (check-layout (context-root context) 200 160)
  (let ((*nodes* nil)) (check-state context)))

(defun state-probe-id (context key)
  "Resolve a declared key without depending on generated identity representation."
  (let ((node (find key (targets context nil) :key (lambda (node) (widget-key (element-id node))))))
    (assert node () "Missing probe key ~S" key)
    (element-id node)))

(defun check-focus-capture-sequence (&optional (strict t))
  "Check traversal order, focus rings and capture lifetime, including an outside release."
  (let* ((context (%lui.tests.support:make-test-context))
         (clicks 0)
         (first (lui.retained:make-button "A" :id :a :width (fixed 80) :height (fixed 30)
                                          :on-activate (lambda () (incf clicks))))
         (second (lui.retained:make-button "B" :id :b :width (fixed 80) :height (fixed 30)))
         (tree (lui.retained:make-column :children (vector first second))))
    (labels ((frame (&rest events) (apply #'state-probe-frame context tree events))
             (focus (key)
               (when strict (check-value-equal (state-probe-id context key) (context-focus context))))
             (capture (key)
               (when strict
                 (check-value-equal (when key (state-probe-id context key)) (context-active context)))))
      (frame)
      (frame (event-make :kind :tab))
      (focus :a)
      (when strict (check-value-equal t (context-focus-visible-p context)))
      (frame (event-make :kind :tab))
      (focus :b)
      (frame (event-make :kind :tab :key lui.key:backward))
      (focus :a)
      (frame (event-make :kind :press :x 10 :y 10 :button :primary :buttons 1))
      (capture :a)
      (when strict (check-value-equal nil (context-focus-visible-p context)))
      (frame (event-make :kind :move :x 150 :y 100 :buttons 1))
      (capture :a)
      (frame (event-make :kind :release :x 150 :y 100 :button :primary :buttons 0))
      (capture nil)
      (when strict (check-value-equal 0 clicks))
      (frame (event-make :kind :press :x 10 :y 10 :button :primary :buttons 1))
      (capture :a)
      (frame (event-make :kind :cancel))
      (capture nil)
      (frame (event-make :kind :release :x 10 :y 10 :button :primary :buttons 0))
      (when strict (check-value-equal 0 clicks))
      (setf (lui.retained::node-visible-p first) nil)
      (frame)
      (when strict (check-value-equal nil (context-focus context))))))

(defun check-disabled-sequence (&optional (strict t))
  "Disabled value controls reject targeted input and do not join keyboard traversal."
  (let* ((context (%lui.tests.support:make-test-context))
         (changes 0)
         (checkbox (lui.retained:make-checkbox "Disabled" :id :check :disabled-p t
                                               :on-change (lambda (value) (declare (ignore value)) (incf changes))))
         (field (lui.retained:make-text-field :id :field :disabled-p t :default-value "locked"
                                             :on-change (lambda (value) (declare (ignore value)) (incf changes))))
         (button (lui.retained:make-button "Enabled" :id :button))
         (tree (lui.retained:make-column :children (vector checkbox field button))))
    (state-probe-frame context tree)
    (state-probe-frame context tree (event-make :kind :tab))
    (when strict (check-value-equal (state-probe-id context :button) (context-focus context)))
    (state-probe-frame context tree
                       (event-make :kind :activate :id (state-probe-id context :check))
                       (event-make :kind :text :id (state-probe-id context :field) :value "BAD"))
    (when strict
      (check-value-equal nil (lui.retained:checkbox-value checkbox))
      (check-value-equal "locked" (lui.retained:text-field-value field))
      (check-value-equal 0 changes))))

(defun check-scroll-sequence (&optional (strict t))
  "An inner scroll region consumes its limit; the remainder bubbles to its parent."
  (let* ((context (%lui.tests.support:make-test-context))
         (inner (lui.retained:make-column
                 :id :inner :width (fixed 100) :height (fixed 40) :padding 0 :gap 0
                 :scroll-p t :scrollbar-p nil :clip-p t
                 :children (lui.retained:make-label "Tall" :width (fixed 60) :height (fixed 120))))
         (tree (lui.retained:make-column
                :id :outer :width (fixed 120) :height (fixed 80) :padding 0 :gap 0
                :scroll-p t :scrollbar-p nil :clip-p t
                :children (vector inner (lui.retained:make-spacer :height (fixed 160))))))
    (labels ((offset (key)
               (element-scroll-y (gethash (state-probe-id context key) (context-ids context)))))
      (state-probe-frame context tree)
      (state-probe-frame context tree (event-make :kind :scroll :x 10 :y 10 :value 100 :scroll-mode :immediate))
      (when strict
        (check-value-equal 80 (offset :inner))
        (check-value-equal 20 (offset :outer)))
      ;; A no-input frame must preserve the solved scroll state.
      (state-probe-frame context tree)
      (when strict (check-value-equal 20 (offset :outer)))
      (state-probe-frame context tree (event-make :kind :scroll :x 10 :y 10 :value -100 :scroll-mode :immediate))
      (when strict
        (check-value-equal 0 (offset :inner))
        (check-value-equal 0 (offset :outer))))))

(defun check-ownership-sequence (&optional (strict t))
  "Check owned persistence, explicit NIL assignment, ownership release and removal reset."
  (let* ((context (%lui.tests.support:make-test-context))
         (box (lui.retained:make-checkbox "Value" :id :box :default-value nil))
         (tree (lui.retained:make-column :children box)))
    (labels ((frame (&rest events) (apply #'state-probe-frame context tree events))
             (value (expected) (when strict (check-value-equal expected (lui.retained:checkbox-value box))))
             (activate () (frame (event-make :kind :activate :id (state-probe-id context :box)))))
      (frame)
      (value nil)
      (activate)
      (value t)
      (frame)
      (value t)
      (setf (lui.retained:checkbox-value box) nil)
      (frame)
      (value nil)
      (lui.retained:use-owned-value box)
      (activate)
      (value t)
      (frame)
      (value t)
      (setf (lui.retained::node-visible-p box) nil)
      (frame)
      (setf (lui.retained::node-visible-p box) t)
      (frame)
      (value nil))))

(defun check-state-sequences ()
  (check-focus-capture-sequence)
  (check-disabled-sequence)
  (check-scroll-sequence)
  (check-ownership-sequence))
