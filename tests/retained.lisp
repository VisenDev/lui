(defpackage #:%lui.tests.retained
  (:use #:cl)
  (:export #:run-tests))
(in-package #:%lui.tests.retained)

(defun frame (context tree &optional events)
  (lui:with-frame (context 100 60 :events events)
    (lui.retained:draw tree)))

(defun element-with-value (context value)
  (let ((found nil))
    (lui:walk-elements
     (lui:context-root context)
     (lambda (element)
       (let ((widget (lui:element-content element)))
         (when (and (lui:widget-p widget)
                    (or (equal value (lui:widget-value widget))
                        (equal value (lui:widget-text widget))))
           (setf found element)))))
    (assert found)
    found))

(defun retained-id (key context)
  (lui:with-key :retained
    (lui:widget-id key context)))

(defun activate (context key)
  (lui.protocols:event-make :kind :activate :id (retained-id key context)))

(defun test-node-slots ()
  (let* ((label (lui.retained:make-label "Before"))
         (children (cl:vector label))
         (panel (lui.retained:make-panel :children children))
         (context (%lui.tests.support:make-test-context)))
    (assert (lui.retained:node-p label))
    (assert (lui.retained:label-p label))
    (assert (not (lui.retained:button-p label)))
    (assert (typep children '(vector lui.retained:node)))
    (assert (eq label (aref (lui.retained:panel-children panel) 0)))
    (frame context panel)
    (let ((id (lui:element-id (element-with-value context "Before"))))
      (setf (lui.retained:label-text label) "After")
      (frame context panel)
      (assert (equal id (lui:element-id
                        (element-with-value context "After")))))
    (assert (eq label (aref children 0)))
    (assert (null (lui.retained:label-background label)))
    (setf (lui.retained:label-background label) "#fedcba")
    (frame context panel)
    (let ((widget (lui:element-content
                   (element-with-value context "After"))))
      (assert (equal "#fedcba"
                     (lui:widget-color widget :background))))
    (setf (lui.retained:label-background label) nil)
    (frame context panel)
    (let ((widget (lui:element-content
                   (element-with-value context "After"))))
      (assert (not (equal "#fedcba"
                          (lui:widget-color widget :background)))))))

(defun test-widget-constructors ()
  ;; Every concrete type uses its standard DEFSTRUCT constructor and adapter.
  (let ((widgets
          (cl:vector
           (lui.retained:make-label "Label")
           (lui.retained:make-button "Button")
           (lui.retained:make-checkbox "Check")
           (lui.retained:make-radio :one "Radio")
           (lui.retained:make-radio nil "No choice")
           (lui.retained:make-slider :minimum 0 :maximum 10 :step 1)
           (lui.retained:make-text-field :placeholder "Text")
           (lui.retained:make-date-picker)
           (lui.retained:make-searchable-combobox
            (make-array 1 :element-type 'string :initial-element "Choice"))
           (lui.retained:make-gauge 0.5)
           (lui.retained:make-spinner)
           (lui.retained:make-spacer)
           (lui.retained:make-hr)
           (lui.retained:make-vr)
           (lui.retained:make-cell "Cell")
           (lui.retained:make-list-item "Item")
           (lui.retained:make-tab "Tab")
           (lui.retained:make-canvas nil)
           (lui.retained:make-row)
           (lui.retained:make-column)
           (lui.retained:make-panel)
           (lui.retained:make-table
            :children (cl:vector
                       (lui.retained:make-table-row
                        :children (cl:vector
                                   (lui.retained:make-table-cell))))))))
    (loop :for widget :across widgets
          :do (assert (luir:visible-p widget))
              (frame (%lui.tests.support:make-test-context) widget)
              (setf (luir:visible-p widget) nil)
              (let ((context (%lui.tests.support:make-test-context)))
                (frame context widget)
                (assert (zerop
                         (length (lui:element-children
                                  (lui:context-root context))))))))
  ;; Missing required arguments and unrelated keywords fail at construction.
  (dolist (case '((lui.retained:make-label)
                  (lui.retained:make-button)
                  (lui.retained:make-checkbox)
                  (lui.retained:make-radio :one)
                  (lui.retained:make-searchable-combobox)
                  (lui.retained:make-gauge)
                  (lui.retained:make-cell)
                  (lui.retained:make-list-item)
                  (lui.retained:make-tab)
                  (lui.retained:make-canvas)
                  (lui.retained:make-label :text "Old keyword form")
                  (lui.retained:make-button "Button" :children #())
                  (lui.retained:make-label "Label" :minimum 0)
                  (lui.retained:make-slider :password-p t)
                  (luir:make-text-field :observed-value "private")
                  (luir:make-slider :controlled-p t)
                  (lui.retained:make-text-field :on-activate identity)
                  (lui.retained:make-column :text "Invalid")))
    (assert (handler-case
                (progn (apply (symbol-function (first case)) (rest case)) nil)
              (error () t))))
  (assert (not (fboundp 'lui.retained:node)))
  (assert (not (fboundp 'lui.retained:button))))

(defun test-common-children ()
  "All container types accept the same child accessor; leaves reject it."
  (let* ((leaf (luir:make-label "Child"))
         (child (luir:make-table-row
                 :children (luir:make-table-cell :children leaf)))
         (children
           (cl:vector
            (luir:make-table-row
             :children (luir:make-table-cell
                        :children (luir:make-label "First")))
            (luir:make-table-row
             :children (luir:make-table-cell
                        :children (luir:make-label "Second"))))))
    (dolist (constructor '(luir:make-row luir:make-column luir:make-panel
                          luir:make-table luir:make-table-row
                          luir:make-table-cell))
      (let ((parent (funcall constructor :children (list child)))
            (context (%lui.tests.support:make-test-context)))
        (frame context parent)
        (assert (%lui.tests.support:has-text-p context "Child"))
        (assert (eq child (setf (luir:children parent) child)))
        (frame context parent)
        (assert (%lui.tests.support:has-text-p context "Child"))
        (dolist (collection (list children (coerce children 'list)))
          (assert (eq collection (setf (luir:children parent) collection)))
          (assert (eq collection (luir:children parent)))
          (frame context parent)
          (assert (%lui.tests.support:has-text-p context "First"))
          (assert (%lui.tests.support:has-text-p context "Second")))
        (setf (luir:children parent) (cl:vector))
        (frame context parent)
        (assert (not (%lui.tests.support:has-text-p context "Second")))))
    (assert (handler-case
                (progn (funcall (symbol-function 'luir:children) leaf) nil)
              (type-error () t)))
    (assert (handler-case
                (progn (funcall (fdefinition '(setf luir:children))
                                children leaf) nil)
              (type-error () t)))))

(defun test-visible-spinner ()
  "Hidden spinners consume no layout space and schedule no animation."
  (let* ((context (%lui.tests.support:make-test-context))
         (spinner (luir:make-spinner :visible-p nil))
         (label (luir:make-label "Following"))
         (root (luir:make-column :children (cl:vector spinner label))))
    (frame context root)
    (assert (null (lui:context-next-frame context)))
    (let ((initial-y (lui.protocols:box-y
                      (lui:element-box
                       (element-with-value context "Following")))))
      (setf (luir:visible-p spinner) t)
      (frame context root)
      (assert (lui:context-next-frame context))
      (assert (> (lui.protocols:box-y
                  (lui:element-box
                   (element-with-value context "Following")))
                 initial-y))
      (setf (luir:visible-p spinner) nil)
      (frame context root)
      (assert (null (lui:context-next-frame context)))
      (assert (= initial-y
                 (lui.protocols:box-y
                  (lui:element-box
                   (element-with-value context "Following"))))))))

(defun test-hidden-input ()
  "Hiding an ancestor suppresses input and releases scoped frame state."
  (let* ((context (%lui.tests.support:make-test-context))
         (calls 0)
         (field (luir:make-text-field :id :edit))
         (button (luir:make-button "Hidden action" :id :action
                                  :on-activate (lambda () (incf calls))))
         (root (luir:make-column :children (cl:vector field button))))
    (frame context root)
    (let ((field-id (lui:element-id
                     (element-with-value context "")))
          (button-id (lui:element-id
                      (element-with-value context "Hidden action"))))
      (frame context root
             (list (lui.protocols:event-make :kind :text
                    :id field-id :value "stored")))
      (setf (lui:context-focus context) field-id
            (lui:context-active context) button-id
            (luir:visible-p root) nil)
      (frame context root
             (list (lui.protocols:event-make :kind :text
                    :id field-id :value "ignored")
                   (lui.protocols:event-make :kind :activate :id button-id)))
      (assert (zerop calls))
      (assert (equal "stored" (luir:text-field-value field)))
      (assert (luir:visible-p field))
      (assert (null (lui:context-focus context)))
      (assert (null (lui:context-active context)))
      (assert (null (gethash field-id (lui:context-values context))))
      (assert (not (%lui.tests.support:has-text-p context "Hidden action")))
      (setf (luir:visible-p root) t)
      (frame context root)
      (assert (equal "" (luir:text-field-value field)))
      (assert (%lui.tests.support:has-text-p context "Hidden action")))))

(defun test-object-identity ()
  (let* ((context (%lui.tests.support:make-test-context))
         (changes nil)
         (field (lui.retained:make-text-field :default-value "start"
                 :on-change (lambda (value) (push value changes))))
         (other (lui.retained:make-label "other"))
         (tree (cl:vector field other)))
    (frame context tree)
    (let ((id (lui:element-id (element-with-value context "start"))))
      (frame context tree
             (list (lui.protocols:event-make :kind :text :id id :value "!")))
      (assert (equal changes '("start!")))
      (setf (lui:context-focus context) id
            tree (reverse tree))
      (frame context tree)
      (assert (equal id (lui:context-focus context)))
      (assert (equal id (lui:element-id
                        (element-with-value context "start!")))))
    ;; A new unkeyed object is a new widget, even in the same position.
    (setf tree (cl:vector
                other (lui.retained:make-text-field :default-value "fresh")))
    (frame context tree)
    (assert (%lui.tests.support:has-text-p context "fresh"))
    (assert (not (%lui.tests.support:has-text-p context "start!")))
    (frame context (cl:vector))
    (frame context field)
    (assert (%lui.tests.support:has-text-p context "start"))
    (assert (not (%lui.tests.support:has-text-p context "start!")))))

(defun test-single-children ()
  (assert (eq (find-package :luir) (find-package :lui.retained)))
  (dolist (key '(nil :same))
    (let* ((context (%lui.tests.support:make-test-context))
           (field (luir:make-text-field :id key :default-value "single"))
           (inner (luir:make-row :id :same :children field))
           (root (luir:make-column :children inner)))
      (frame context root)
      (let ((id (lui:element-id
                 (element-with-value context "single"))))
        (frame context root
               (list (lui.protocols:event-make :kind :text :id id :value "!")))
        ;; Changing collection shape preserves identity, focus, and owned text.
        (setf (lui:context-focus context) id)
        (dolist (children (list (cl:vector field) (list field) field))
          (setf (luir:row-children inner) children)
          (frame context root)
          (assert (equal id (lui:context-focus context)))
          (assert (equal id (lui:element-id
                            (element-with-value context "single!"))))))
      ;; An empty list removes children and releases their owned state.
      (setf (luir:row-children inner) nil)
      (frame context root)
      (setf (luir:row-children inner) field)
      (frame context root)
      (assert (%lui.tests.support:has-text-p context "single")))))

(defun test-explicit-identity ()
  (let* ((context (%lui.tests.support:make-test-context))
         (field (lui.retained:make-text-field :id 0 :default-value "keyed")))
    (frame context field)
    (let ((id (retained-id 0 context)))
      (frame context field
             (list (lui.protocols:event-make :kind :text :id id :value "!")))
      (setf field (lui.retained:make-text-field :id 0 :default-value "new"))
      (frame context field)
      (assert (equal id (retained-id 0 context)))
      (assert (%lui.tests.support:has-text-p context "keyed!")))))

(defun keyed-columns (left right)
  "Rebuild equal compound parent keys around independently keyed fields."
  (lui.retained:make-row
   :id :root
   :children
   (cl:vector
    (lui.retained:make-column :id (list :column (copy-seq "left"))
                             :children (cl:vector left))
    (lui.retained:make-column :id (list :column (copy-seq "right"))
                             :children (cl:vector right))
    (lui.retained:make-column :id :spare))))

(defun value-id (context value)
  "Return a field's resolved ID without depending on its internal shape."
  (lui:element-id (element-with-value context value)))

(defun test-keyed-parent-scopes ()
  (let* ((context (%lui.tests.support:make-test-context))
         (left (lui.retained:make-text-field
                :id (list :edit 0) :default-value "Left"))
         (right (lui.retained:make-text-field
                 :id (list :edit 0) :default-value "Right"))
         (tree (keyed-columns left right)))
    (frame context tree)
    (let ((left-id (value-id context "Left"))
          (right-id (value-id context "Right")))
      (assert (not (equal left-id right-id)))
      (setf (lui:context-focus context) left-id)
      (frame context tree
             (list (lui.protocols:event-make :kind :text :id left-id :value "!")
                   (lui.protocols:event-make :kind :text :id right-id :value "!")))
      ;; New nodes and new EQUAL keys must preserve each parent's state.
      (setf left (lui.retained:make-text-field
                  :id (list :edit 0) :default-value "Reset left")
            right (lui.retained:make-text-field
                   :id (list :edit 0) :default-value "Reset right")
            tree (keyed-columns left right))
      (frame context tree)
      (assert (equal left-id (value-id context "Left!")))
      (assert (equal right-id (value-id context "Right!")))
      (assert (equal left-id (lui:context-focus context)))
      (let* ((children (lui.retained:row-children tree))
             (left-parent (aref children 0))
             (spare-parent (aref children 2)))
        (setf (lui.retained:row-children tree) (reverse children))
        (frame context tree)
        (assert (equal left-id (value-id context "Left!")))
        (assert (equal right-id (value-id context "Right!")))
        ;; Moving the field to a different parent starts new owned state.
        (setf (lui.retained:column-children left-parent) (cl:vector)
              (lui.retained:column-children spare-parent)
              (cl:vector left))
        (frame context tree)
        (assert (not (equal left-id (value-id context "Reset left"))))
        (assert (null (lui:context-focus context)))
        (assert (equal right-id (value-id context "Right!")))))))

(defun test-key-namespaces ()
  (let* ((context (%lui.tests.support:make-test-context))
         (object (lui.retained:make-text-field :default-value "Object"))
         (keyed (lui.retained:make-text-field
                 :id object :default-value "Keyed"))
         (tree (cl:vector object keyed)))
    (frame context tree)
    (let ((object-id (value-id context "Object"))
          (keyed-id (value-id context "Keyed")))
      (assert (not (equal object-id keyed-id)))
      (frame context tree
             (list (lui.protocols:event-make :kind :text :id object-id :value "!")
                   (lui.protocols:event-make :kind :text :id keyed-id :value "!")))
      (frame context (reverse tree))
      (assert (equal object-id (value-id context "Object!")))
      (assert (equal keyed-id (value-id context "Keyed!"))))
    ;; Both orders exercise a shared hash key in the two identity namespaces.
    (assert (invalid-p (cl:vector object keyed object)))
    (assert (invalid-p (cl:vector keyed object keyed)))
    (setf (lui.retained:node-id keyed) (list :changed 0))
    (frame context tree)
    (assert (%lui.tests.support:has-text-p context "Object!"))
    (assert (%lui.tests.support:has-text-p context "Keyed"))))

(defun test-shared-subtree-scopes ()
  (let* ((context (%lui.tests.support:make-test-context))
         (shared (lui.retained:make-column
                  :id :branch
                  :children (cl:vector
                             (lui.retained:make-text-field
                              :id :edit :default-value "Shared"))))
         (first (lui.retained:make-panel
                 :id :first :children (cl:vector shared)))
         (second (lui.retained:make-panel
                  :id :second :children (cl:vector shared)))
         (tree (cl:vector first second))
         (ids nil))
    (frame context tree)
    (lui:walk-elements
     (lui:context-root context)
     (lambda (element)
       (let ((widget (lui:element-content element)))
         (when (and (lui:widget-p widget)
                    (eq :text-field (lui:widget-kind widget)))
           (push (lui:element-id element) ids)))))
    (assert (= 2 (length ids)))
    (assert (not (equal (first ids) (second ids))))
    (frame context tree
           (list (lui.protocols:event-make
                  :kind :text :id (first ids) :value "!")))
    (frame context (reverse tree))
    (assert (equal (first ids) (value-id context "Shared!")))
    (assert (equal (second ids) (value-id context "Shared")))
    ;; Traversing children must not clear the enclosing siblings' table.
    (assert (invalid-p (cl:vector first second first)))))

(defun test-value-ownership ()
  (let* ((context (%lui.tests.support:make-test-context))
         (field (lui.retained:make-text-field :id :edit :default-value "owned"))
         (check (lui.retained:make-checkbox "Check" :id :check
                                  :default-value t :value nil))
         (tree (cl:vector field check)))
    (frame context tree)
    (let ((widget (lui:element-content (element-with-value context "Check"))))
      ;; Explicit NIL wins over DEFAULT-VALUE.
      (assert (null (lui:widget-value widget))))
    (setf (lui.retained:text-field-value field) "controlled")
    (frame context tree)
    (assert (%lui.tests.support:has-text-p context "controlled"))
    (luir:use-owned-value field)
    (frame context tree
           (list (lui.protocols:event-make :kind :key :key lui.key:end
                                       :id (retained-id :edit context))
                 (lui.protocols:event-make :kind :text
                                       :id (retained-id :edit context) :value "!")))
    (frame context tree)
    (assert (%lui.tests.support:has-text-p context "controlled!"))))

(defun test-value-defaults ()
  "Value slots have usable defaults before drawing, without claiming ownership."
  (dolist (spec
           '((luir:make-checkbox ("Check") luir:checkbox-value nil)
             (luir:make-radio (:choice "Radio") luir:radio-value nil)
             (luir:make-slider () luir:slider-value 0)
             (luir:make-text-field () luir:text-field-value "")
             (luir:make-searchable-combobox (#("choice"))
              luir:searchable-combobox-value "")
             (luir:make-date-picker () luir:date-picker-value nil)))
    (destructuring-bind (constructor args reader expected) spec
      (let ((node (apply constructor args))
            (context (%lui.tests.support:make-test-context)))
        (assert (equal expected (funcall reader node)))
        (frame context node)
        (assert (equal expected (funcall reader node))))))
  ;; Implicit defaults leave DEFAULT-VALUE in charge; explicit defaults win.
  (dolist (explicit '(nil t))
    (let* ((context (%lui.tests.support:make-test-context))
           (slider (apply #'luir:make-slider :default-value 5 :maximum 10
                          (when explicit (list :value 0))))
           (combo (apply #'luir:make-searchable-combobox #("choice")
                         :default-value "choice"
                         (when explicit (list :value ""))))
           (tree (cl:vector slider combo)))
      (frame context tree)
      (assert (= (if explicit 0 5) (luir:slider-value slider)))
      (assert (equal (if explicit "" "choice")
                     (luir:searchable-combobox-value combo))))))

(defun test-value-write-back ()
  "Publish all six control values, with or without ON-CHANGE callbacks."
  (dolist (controlled '(nil t))
    (dolist (callback-p '(nil t))
      (dolist (spec
               '((luir:make-checkbox luir:checkbox-value
                  ("Check" :default-value t) t :activate nil nil)
                 (luir:make-radio luir:radio-value
                  (:second "Radio" :default-value :first)
                  :first :activate nil :second)
                 (luir:make-radio luir:radio-value
                  (nil "None" :default-value :first)
                  :first :activate nil nil)
                 (luir:make-slider luir:slider-value
                  (:default-value 2 :minimum 0 :maximum 10 :step 1)
                  2 :change 7 7)
                 (luir:make-text-field luir:text-field-value
                  (:default-value "") "" :text "edited" "edited")
                 (luir:make-searchable-combobox luir:searchable-combobox-value
                  (#("choice") :default-value "") "" :text "edited" "edited")
                 (luir:make-date-picker luir:date-picker-value
                  () nil :change "11/25/2026" "2026-11-25")))
        (destructuring-bind (constructor reader args initial kind input expected)
            spec
          (let* ((context (%lui.tests.support:make-test-context))
                 (node nil)
                 (calls 0))
            (setf node
                  (apply constructor
                         (append args
                                 (when controlled (list :value initial))
                                 (list :id :value
                                       :on-change
                                       (when callback-p
                                         (lambda (value)
                                           (incf calls)
                                           (assert (equal value
                                                          (funcall reader
                                                                   node)))))))))
            (frame context node)
            (let ((id (if (eq constructor 'luir:make-date-picker)
                          (lui:element-id
                           (element-with-value context ""))
                          (retained-id :value context))))
              (frame context node
                     (list (lui.protocols:event-make
                            :kind kind :id id :value input))))
            (assert (equal expected (funcall reader node)))
            (assert (= calls (if callback-p 1 0)))
            ;; In particular, an unchecked checkbox must remain NIL.
            (frame context node)
            (assert (equal expected (funcall reader node)))
            (assert (= calls (if callback-p 1 0)))))))))

(defun test-cleared-date-value ()
  "Clearing an explicitly valued date picker must publish and retain NIL."
  (let* ((context (%lui.tests.support:make-test-context))
         (node (luir:make-date-picker :value "2026-11-24")))
    (frame context node)
    (let ((id (lui:element-id
               (element-with-value context "11/24/2026"))))
      (frame context node
             (list (lui.protocols:event-make :kind :change :id id :value ""))))
    (assert (null (luir:date-picker-value node)))
    (frame context node)
    (assert (null (luir:date-picker-value node)))))

(defun test-login-values ()
  "Button callbacks read current strings even when declared before the fields."
  (let* ((context (%lui.tests.support:make-test-context))
         (username (luir:make-text-field :id :username))
         (password (luir:make-text-field :id :password :password-p t))
         (submitted nil)
         (submit (luir:make-button
                  "Login" :id :submit
                  :on-activate
                  (lambda ()
                    (setf submitted (list (luir:text-field-value username)
                                          (luir:text-field-value password))))))
         (tree (cl:vector submit username password)))
    (assert (equal "" (luir:text-field-value username)))
    (assert (equal "" (luir:text-field-value password)))
    (frame context tree)
    (frame context tree (list (activate context :submit)))
    (assert (equal '("" "") submitted))
    (frame context tree
           (list (activate context :submit)
                 (lui.protocols:event-make :kind :text
                  :id (retained-id :username context) :value "alice")
                 (lui.protocols:event-make :kind :text
                  :id (retained-id :password context) :value "secret")))
    (assert (equal '("alice" "secret") submitted))
    (setf (luir:text-field-value username) "replacement")
    (frame context tree)
    (assert (%lui.tests.support:has-text-p context "replacement"))))

(defun test-styling-and-units ()
  (let ((label (lui.retained:make-label "Styled" :padding (lui:units 2)
                                 :font-size 18 :font-weight :bold
                                 :foreground "#123456" :background "#fedcba"
                                 :radius 4)))
    (dolist (unit '(1 12))
      (let ((context (%lui.tests.support:make-test-context))
            (lui.protocols:*unit* unit))
        (frame context label)
        (let* ((element (element-with-value context "Styled"))
               (widget (lui:element-content element)))
          (assert (= (* 2 unit) (lui:element-padding element)))
          (assert (= 18 (lui:widget-font-size widget)))
          (assert (eq :bold (lui:widget-font-weight widget)))
          (assert (= 4 (lui:widget-radius widget)))
          (assert (equal "#123456" (lui:widget-color widget :foreground)))
          (assert (equal "#fedcba" (lui:widget-color widget :background))))))
    (assert (= 2 (lui:units-count (lui.retained:node-padding label))))))

(defun check-deferred-dimensions (context scale)
  "Check resolved dimensions in either immediate or retained declarations."
  (let* ((element (element-with-value context "Deferred"))
         (widget (lui:element-content element))
         (box (lui:element-box element)))
    (assert (= (* 12 scale) (lui.protocols:box-width box)))
    (assert (= (* 5 scale) (lui.protocols:box-height box)))
    (assert (= scale (lui:element-padding element)))
    (assert (= (* 0.5 scale) (lui:element-offset-x element)))
    (assert (= (* 2 scale) (lui:widget-font-size widget)))
    (assert (= scale (lui:widget-radius widget)))
    (assert (= (* 3 scale) (lui:widget-frost widget)))))

(defun test-deferred-dimensions ()
  "Reuse values created outside a frame across backend scales and API layers."
  (let* ((lui.protocols:*unit* 99)
         (width (lui:units 12))
         (height (lui:fixed (lui:units 5)))
         (padding (lui:units 1))
         (options (list :width width :height height :padding padding
                        :offset-x (lui:units 0.5) :font-size (lui:units 2)
                        :radius padding :frost (lui:units 3)))
         (label (apply #'luir:make-label "Deferred" options))
         (root (luir:make-panel :width 200 :height 180 :gap padding
                               :padding padding :children label)))
    (dolist (scale '(1 8 1))
      (let ((lui.protocols:*unit* scale)
            (context (%lui.tests.support:make-test-context)))
        (frame context root)
        (check-deferred-dimensions context scale)
        (lui:with-frame (context 300 200)
          (lui:panel (:width 200 :height 180 :gap padding :padding padding)
            (lui:label "Deferred" :options options)))
        (check-deferred-dimensions context scale)
        (assert (= (* 12 scale) (lui:resolve-units width)))
        (assert (= 7 (lui:resolve-units 7)))))
    (assert (eq width (luir:label-width label)))
    (assert (eq height (luir:label-height label)))
    (assert (= 5 (lui:units-count (lui:sizing-value height))))
    (assert (= 12 (lui:units-count width)))))

(defun test-unit-sizing-bounds ()
  "Resolve stored FIT/GROW bounds and reject contradictory mixed-scale bounds."
  (let ((fit (lui:fit (lui:units 3) 40))
        (grow (lui:grow (lui:units 2) (lui:units 5)))
        (mixed (lui:fit (lui:units 3) 20)))
    (dolist (scale '(1 8))
      (let ((lui.protocols:*unit* scale)
            (context (%lui.tests.support:make-test-context)))
        (lui:with-frame (context 300 200)
          (lui:column (:width 100)
            (lui:label "X" :width fit)
            (lui:label "Y" :width grow)))
        (assert (= (* 3 scale)
                   (lui.protocols:box-width
                    (lui:element-box
                     (element-with-value context "X")))))
        (assert (= (* 5 scale)
                   (lui.protocols:box-width
                    (lui:element-box
                     (element-with-value context "Y")))))))
    (assert (lui:units-p (lui:sizing-minimum fit)))
    (let ((lui.protocols:*unit* 8))
      (assert (handler-case
                  (progn (lui:resolve-sizing mixed) nil)
                (error () t))))))

(defun invalid-p (tree)
  (handler-case
      (progn (frame (%lui.tests.support:make-test-context) tree) nil)
    (lui.protocols:configuration-error () t)))

(defun test-invalid-trees ()
  (let ((child (lui.retained:make-label "same"))
        (parent (lui.retained:make-column)))
    (frame (%lui.tests.support:make-test-context)
           (cl:vector child
                               (copy-structure child)))
    (assert (invalid-p (cl:vector child child)))
    (assert (invalid-p (cl:vector
                        (lui.retained:make-button "A" :id :same)
                        (lui.retained:make-label "B" :id :same))))
    (setf (lui.retained:column-children parent) (cl:vector parent))
    (assert (invalid-p parent))
    (setf (luir:column-children parent) (list child child))
    (assert (invalid-p parent))
    (setf (luir:column-children parent) (list parent))
    (assert (invalid-p parent))
    (setf (luir:column-children parent) parent)
    (assert (invalid-p parent)))
  (assert (invalid-p (lui.retained:make-button nil)))
  (assert (handler-case
              (progn (funcall (symbol-function 'lui:units) "bad") nil)
            (type-error () t)))
  ;; The obsolete list representation is rejected, not silently converted.
  (assert (handler-case
              (progn (funcall (symbol-function 'frame)
                             (%lui.tests.support:make-test-context)
                             '((:label "old"))) nil)
            (type-error () t))))

(defun test-deferred-callbacks ()
  (let* ((context (%lui.tests.support:make-test-context))
         (order nil)
         (parent (lui.retained:make-column :id :parent))
         (first (lui.retained:make-button "First" :id :first
                                  :on-activate
                                  (lambda ()
                                    (push :first order)
                                    (setf (lui.retained:column-children parent)
                                          (cl:vector)))))
         (second (lui.retained:make-button "Second" :id :second
                                   :on-activate (lambda () (push :second order)))))
    (setf (lui.retained:column-children parent)
          (cl:vector first second))
    (frame context parent)
    (frame context parent
           (loop :for text :in '("First" "Second")
                 :collect (lui.protocols:event-make
                           :kind :activate :id
                           (lui:element-id
                            (element-with-value context text)))))
    (assert (equal (reverse order) '(:first :second)))
    (assert (%lui.tests.support:has-text-p context "Second"))
    (assert (lui:context-next-frame context))
    (frame context parent)
    (assert (not (%lui.tests.support:has-text-p context "Second")))))

(defun test-symbol-callbacks ()
  (let* ((context (%lui.tests.support:make-test-context))
         (callback (gensym "CALLBACK"))
         (change (gensym "CHANGE"))
         (result nil)
         (tree (cl:vector
                (lui.retained:make-button "Redefine" :id :first
                 :on-activate (lambda ()
                                (setf (symbol-function callback)
                                      (lambda () (push :new result)))))
                (lui.retained:make-button "Call" :id :second
                                  :on-activate callback)
                (lui.retained:make-text-field :id :edit :on-change change))))
    (unwind-protect
         (progn
           (setf (symbol-function callback) (lambda () (push :old result))
                 (symbol-function change) (lambda (text) (push text result)))
           (frame context tree)
           (frame context tree
                  (list (activate context :first) (activate context :second)
                        (lui.protocols:event-make :kind :text
                                              :id (retained-id :edit context)
                                              :value "changed")))
           (assert (equal (reverse result) '(:new "changed"))))
      (fmakunbound callback)
      (fmakunbound change))))

(defun test-discarded-callbacks ()
  (let* ((context (%lui.tests.support:make-test-context))
         (calls 0)
         (button (lui.retained:make-button "Go" :id :go
                                   :on-activate (lambda () (incf calls))))
         (tree (cl:vector button)))
    (frame context tree)
    (let ((event (activate context :go)))
      (setf tree (cl:vector button (lui.retained:make-button nil)))
      (assert (handler-case (progn (frame context tree (list event)) nil)
                (lui.protocols:configuration-error () t))))
    (assert (zerop calls))
    (frame context button)
    (assert (zerop calls))))

(defun check-container-activation
    (make set-disabled set-callback set-clickable)
  "Check container activation through its constructor and SETF places."
  (let* ((context (%lui.tests.support:make-test-context))
         (count 0)
         (child (lui.retained:make-label "Before"))
         (node (funcall make :id :container :width 30 :height 8
                        :accessible-name "Retained action"
                        :padding 1 :children
                        (lui.retained:make-table-row :children child)
                        :on-activate
                        (lambda ()
                          (incf count)
                          (setf (lui.retained:label-text child) "After")))))
    (frame context node)
    (assert (equal "Retained action"
                   (lui:element-accessible-name
                    (gethash (retained-id :container context)
                             (lui:context-ids context)))))
    (frame context node
           (vector (lui.protocols:event-make :kind :press :x 0 :y 0)
                   (lui.protocols:event-make :kind :release :x 0 :y 0)))
    (assert (= 1 count))
    ;; Callbacks run after declaration, so this frame still contains Before.
    (element-with-value context "Before")
    (frame context node)
    (element-with-value context "After")
    (funcall set-disabled t node)
    (frame context node (vector (activate context :container)))
    (assert (= 1 count))
    (funcall set-disabled nil node)
    (funcall set-callback nil node)
    (frame context node)
    (let ((element (gethash (retained-id :container context)
                           (lui:context-ids context))))
      (assert (not (lui:element-interactive-p element))))
    (funcall set-clickable t node)
    (frame context node)
    (let ((element (gethash (retained-id :container context)
                           (lui:context-ids context))))
      (assert (lui:element-interactive-p element)))
    (assert (= 1 count))))

(defun test-container-activation ()
  "Exercise every container's inherited mutable activation slots portably."
  ;; DEFSTRUCT accessors are SETF places, not necessarily SETF functions.
  ;; Expand literal places so ECL can use its structure SETF expanders.
  (macrolet ((check (kind)
               (let ((package (find-package :lui.retained)))
                 `(check-container-activation
                   #',(find-symbol (format nil "MAKE-~A" kind) package)
                   ,@(loop :for slot :in '(disabled-p on-activate clickable-p)
                           :for accessor :=
                             (find-symbol (format nil "~A-~A" kind slot)
                                          package)
                           :collect `(lambda (value node)
                                       (setf (,accessor node) value)))))))
    (check row)
    (check column)
    (check panel)
    (check table)
    (check table-row)
    (check table-cell)))

(defun test-retained-context-menu ()
  "Retained constructors expose menus, refresh callbacks, and preserve suppression."
  (let* ((context (%lui.tests.support:make-test-context))
         (count 0)
         (button (lui.retained:make-button
                  "Context target" :id :target
                  :context-menu
                  (lambda ()
                    (when (lui:menu-item "Count action") (incf count)))))
         (tree (lui.retained:make-panel :children (vector button))))
    (labels ((open-menu ()
               (let ((box (lui:element-box
                           (element-with-value context "Context target"))))
                 (frame context tree
                        (list (lui.protocols:event-make
                               :kind :press :button :secondary
                               :x (+ 1 (lui.protocols:box-x box))
                               :y (+ 0.5 (lui.protocols:box-y box))))))))
      (frame context tree)
      (open-menu)
      (assert (lui:context-popup-draw context))
      (frame context tree (list (lui.protocols:event-make
                                :kind :activate :key lui.key:enter)))
      (assert (= 1 count))
      (setf (lui.retained:node-context-menu button)
            (lambda () (lui:menu-item "Replacement")))
      (frame context tree)
      (open-menu)
      (assert (%lui.tests.support:visible-text-p context "Replacement"))
      (setf (lui.retained:node-context-menu button) nil)
      (frame context tree)
      (assert (null (lui:context-popup-draw context)))
      (open-menu)
      (assert (null (lui:context-popup-draw context))))))

(defun test-explicit-nil-values ()
  "False and empty application values survive construction and SETF."
  (dolist (spec '((luir:make-checkbox ("Check") luir:checkbox-value t)
                 (luir:make-radio (:choice "Radio") luir:radio-value :choice)
                 (luir:make-date-picker () luir:date-picker-value "2026-11-06")))
    (destructuring-bind (constructor args reader initial) spec
      (let* ((context (%lui.tests.support:make-test-context))
             (node (apply constructor (append args (list :value initial))))
             (setter (fdefinition (list 'setf reader))))
        (frame context node)
        (funcall setter nil node)
        (frame context node)
        (frame context node)
        (assert (null (funcall reader node))))
      ;; Explicit NIL, and a SETF equal to the initial mirror, both override
      ;; DEFAULT-VALUE. The latter cannot be detected by comparing values.
      (dolist (assignment '(nil t))
        (let* ((context (%lui.tests.support:make-test-context))
               (node (apply constructor
                            (append args (list :default-value initial)
                                    (unless assignment (list :value nil))))))
          (when assignment (funcall (fdefinition (list 'setf reader)) nil node))
          (frame context node)
          (assert (null (funcall reader node))))))))

(defun test-false-options ()
  "Retained flags are boolean and override toolkit defaults."
  (let* ((context (%lui.tests.support:make-test-context))
         (panel (luir:make-panel :id :panel :scroll-p t :scrollbar-p nil
                  :width (lui:fixed 10) :height (lui:fixed 4)
                  :children (luir:make-label "Tall" :height (lui:fixed 20)))))
    (flet ((scrollbar-p ()
             (lui::element-scrollbar-p
              (gethash (retained-id :panel context) (lui:context-ids context)))))
      (frame context panel)
      (assert (not (scrollbar-p)))
      (setf (luir:panel-scrollbar-p panel) t)
      (frame context panel)
      (assert (scrollbar-p))
      (setf (luir:panel-scrollbar-p panel) nil)
      (frame context panel)
      (assert (not (scrollbar-p)))))
  (lui:register-toolkit :retained-disabled-default :parent lui.toolkit:qt
    :defaults '(:disabled-p t))
  (let* ((context (%lui.tests.support:make-test-context))
         (button (luir:make-button "Action" :disabled-p nil)))
    (lui:with-toolkit (:retained-disabled-default)
      (frame context button)
      (assert (not (lui:widget-disabled-p
                    (lui:element-content (element-with-value context "Action")))))
      (setf (luir:button-disabled-p button) t)
      (frame context button)
      (assert (lui:widget-disabled-p
               (lui:element-content (element-with-value context "Action")))))))

(defun test-root-lists ()
  "Lists and vectors share root identity and removal rules."
  (let* ((context (%lui.tests.support:make-test-context))
         (first (luir:make-label "First"))
         (second (luir:make-label "Second"))
         (roots (list first second)))
    (frame context roots)
    (let ((id (lui:element-id (element-with-value context "First"))))
      (frame context (cl:vector second first))
      (assert (equal id (lui:element-id (element-with-value context "First")))))
    (assert (invalid-p (list first first)))
    (frame context nil)
    (assert (zerop (length (lui:element-children (lui:context-root context)))))))

(defun test-disabled-date-picker ()
  "Retained date-picker forwards disabled state to both interactive children."
  (let* ((context (%lui.tests.support:make-test-context))
         (node (luir:make-date-picker :value "2026-11-06" :disabled-p t)))
    (frame context node)
    (dolist (text '("11/06/2026" "▦"))
      (assert (lui:widget-disabled-p
               (lui:element-content (element-with-value context text)))))))

(defun test-boolean-predicates ()
  "Predicate accessors expose actual flags, never a truthy inheritance marker."
  (let ((button (luir:make-button "Action"))
        (panel (luir:make-panel))
        (cell (luir:make-table-cell))
        (field (luir:make-text-field)))
    (assert (null (luir:button-disabled-p button)))
    (assert (null (luir:panel-scroll-p panel)))
    (assert (eq t (luir:panel-scrollbar-p panel)))
    (assert (eq t (luir:panel-keyboard-focus-p panel)))
    (assert (eq t (luir:table-cell-clip-p cell)))
    (assert (null (luir:text-field-password-p field)))
    (setf (luir:button-disabled-p button) t)
    (assert (eq t (luir:button-disabled-p button))))
  (assert (handler-case
              (progn (funcall (symbol-function 'luir:make-button)
                              "Action" :disabled-p :default) nil)
            (type-error () t))))

(defun test-retained-palette-inputs ()
  "Constructors and drawing support the same palette designators as scopes."
  (let ((context (%lui.tests.support:make-test-context)))
    (dolist (palette (list :dark lui:+palette-dark+
                          (lui:make-palette :foreground "#eeeeee"
                                             :selection "#34465e")))
      (let ((tree (luir:make-panel :palette palette
                    :children (luir:make-label "Child"))))
        (frame context tree)
        (let ((widget (lui:element-content (element-with-value context "Child"))))
          (assert (equal "#eeeeee" (lui:widget-foreground widget)))
          (assert (equal "#34465e" (lui:widget-color widget :selection)))))
      (frame context (luir:make-label "Direct" :palette palette
                       :foreground "#123456"))
      (let ((widget (lui:element-content (element-with-value context "Direct"))))
        (assert (equal "#123456" (lui:widget-foreground widget)))
        (assert (equal "#34465e" (lui:widget-color widget :selection)))))))

(defun run-tests ()
  (test-boolean-predicates)
  (test-retained-palette-inputs)
  (test-explicit-nil-values)
  (test-false-options)
  (test-root-lists)
  (test-disabled-date-picker)
  (test-container-activation)
  (test-retained-context-menu)
  (test-node-slots)
  (test-widget-constructors)
  (test-common-children)
  (test-visible-spinner)
  (test-hidden-input)
  (test-object-identity)
  (test-single-children)
  (test-explicit-identity)
  (test-keyed-parent-scopes)
  (test-key-namespaces)
  (test-shared-subtree-scopes)
  (test-value-ownership)
  (test-value-defaults)
  (test-value-write-back)
  (test-cleared-date-value)
  (test-login-values)
  (test-styling-and-units)
  (test-deferred-dimensions)
  (test-unit-sizing-bounds)
  (test-invalid-trees)
  (test-deferred-callbacks)
  (test-symbol-callbacks)
  (test-discarded-callbacks)
  (format t "Retained structs, mutation, identity, callbacks and styling passed.~%"))
