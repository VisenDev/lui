(defpackage #:%lui.tests.coalton
  (:use #:cl)
  (:import-from #:coalton #:_)
  (:export #:run-tests))
(in-package #:%lui.tests.coalton)

(defvar *changes* nil)
(defvar *reverse* nil)
(defvar *disabled* nil)
(defvar *duplicate* nil)
(defvar *fail* nil)
(defvar *activated* nil)

(coalton:coalton-toplevel
  (coalton:declare controls (coalton:Unit coalton:-> coalton:Unit))
  (coalton:define (controls _)
    (coalton:let ((style (lui.coalton:disabled
                         (coalton:lisp coalton:Boolean () *disabled*)
                         lui.coalton:options)))
      (coalton:let ((a (lui.coalton:checkbox "check" "Enabled"
                                             coalton:False style))
                    (b (lui.coalton:text-field "text" "hello" style))
                    (c (lui.coalton:slider "slider" 0.5d0 0.0d0 1.0d0 style)))
        (coalton:lisp coalton:Unit (a b c)
          (setf *changes* (list a b c))
          coalton:Unit))))

  (coalton:declare draw (coalton:Unit coalton:-> coalton:Unit))
  (coalton:define (draw _)
    (lui.coalton:column "column" lui.coalton:options
      (coalton:fn (_)
        (coalton:if (coalton:lisp coalton:Boolean () *reverse*)
          (coalton:progn
            (lui.coalton:label "b" "B" lui.coalton:options)
            (lui.coalton:label "a" "A" lui.coalton:options))
          (coalton:progn
            (lui.coalton:label "a" "A" lui.coalton:options)
            (lui.coalton:label "b" "B" lui.coalton:options)))
        (coalton:when (coalton:lisp coalton:Boolean () *duplicate*)
          (lui.coalton:label "a" "duplicate" lui.coalton:options))
        (coalton:when (coalton:lisp coalton:Boolean () *fail*)
          (coalton:lisp coalton:Unit () (error "Abort drawing")))
        (coalton:let ((activated
                        (lui.coalton:button "action" "Action"
                                             lui.coalton:options)))
          (coalton:lisp coalton:Unit (activated)
            (setf *activated* activated)
            coalton:Unit))
        (controls coalton:Unit)))))

(coalton:coalton-toplevel
  (coalton:declare expanded-controls (coalton:Unit coalton:-> coalton:Unit))
  (coalton:define (expanded-controls coalton:_)
    (lui.coalton:table "table" lui.coalton:options
      (coalton:fn (coalton:_)
        (lui.coalton:table-row "row" lui.coalton:options
          (coalton:fn (coalton:_)
            (lui.coalton:table-cell "cell" lui.coalton:options
              (coalton:fn (coalton:_)
                (lui.coalton:label 42 "numeric identity"
                                   lui.coalton:options)))))))
    (coalton:let ((radio (lui.coalton:radio "radio" "choice" "Radio" "choice"
                                           lui.coalton:options))
                  (date (lui.coalton:date-picker "date"
                         (coalton:Some "2026-12-04") lui.coalton:options))
                  (combo (lui.coalton:searchable-combobox "combo"
                          (coalton:Cons "choice" coalton:Nil) "custom"
                          lui.coalton:options))
                  (owned (lui.coalton:owned-checkbox "owned" "Owned"
                          (lui.coalton:option "default-value" coalton:True
                                              lui.coalton:options))))
      (coalton:lisp coalton:Unit (radio date combo owned)
        (assert (string= "choice" (change-value radio)))
        (assert (string= "custom" (change-value combo)))
        (assert (change-value owned))
        (assert (equal "2026-12-04" (change-value date)))
        coalton:Unit))
    (lui.coalton:menu-bar "menus" lui.coalton:options
      (coalton:fn (coalton:_)
        (coalton:let ((state
                       (lui.coalton:menu "file" "File" lui.coalton:options
                         (coalton:fn (coalton:_)
                           (lui.coalton:label "item" "Item"
                                              lui.coalton:options)))))
          (coalton:lisp coalton:Unit (state)
            (assert (not (change-value state))) coalton:Unit))))
    (lui.coalton:canvas "canvas" coalton:Nil lui.coalton:options)))

(defun test-expanded-controls ()
  (let ((context (lui:make-context
                  :measure (lambda (widget width)
                             (declare (ignore widget width))
                             (values 20 10)))))
    (coalton:coalton
     (lui.coalton:frame (coalton:lisp lui.coalton:Context () context)
                       1000.0d0 1000.0d0 expanded-controls))))

(defun frame (context)
  (coalton:coalton
   (lui.coalton:frame (coalton:lisp lui.coalton:Context () context)
                     100.0d0 100.0d0 draw)))

(defun change-value (change)
  (coalton:call-coalton-function lui.coalton:change-value change))

(defun change-p (change)
  (coalton:call-coalton-function lui.coalton:change-p change))

(defun change-id (change)
  (coalton:call-coalton-function lui.coalton:change-id change))

(defun label-ids (context)
  (let ((ids nil))
    (lui:walk-elements
     (lui:context-root context)
     (lambda (element)
       (let ((widget (lui:element-content element)))
         (when (and (lui:widget-p widget)
                    (eq :label (lui:widget-kind widget)))
           (push (cons (lui:widget-text widget) (lui:element-id element)) ids)))))
    ids))

(defun run-tests ()
  (test-expanded-controls)
  (let ((context (coalton:coalton (lui.coalton:make-context
                    (coalton:fn (coalton:_ coalton:_)
                      (lui.coalton:Size 20.0d0 10.0d0))))))
    (assert (typep (frame context) 'lui:element))
    (assert (equal '(nil "hello" 0.5d0) (mapcar #'change-value *changes*)))
    (assert (notany #'change-p *changes*))
    (let ((ids (label-ids context))
          (control-ids (mapcar #'change-id *changes*))
          (*reverse* t))
      (frame context)
      (dolist (entry ids)
        (assert (equal (cdr entry)
                       (cdr (assoc (car entry) (label-ids context)
                                   :test #'equal)))))
      (assert (equal control-ids (mapcar #'change-id *changes*))))
    (assert (not *activated*))
    (let ((button-id nil))
      (lui:walk-elements
       (lui:context-root context)
       (lambda (element)
         (let ((widget (lui:element-content element)))
           (when (and (lui:widget-p widget)
                      (eq :button (lui:widget-kind widget)))
             (setf button-id (lui:element-id element))))))
      (assert button-id)
      (setf (lui:context-posted-events context)
            (list (lui:event-make :kind :activate :id button-id)))
      (frame context)
      (assert *activated*))
    ;; Deliver input through the normal previous-frame routing path.
    (setf (lui:context-posted-events context)
          (list (lui:event-make :kind :change :id (change-id (first *changes*))
                                :value t)))
    (frame context)
    (assert (change-value (first *changes*)))
    (assert (change-p (first *changes*)))
    (let ((*disabled* t))
      (setf (lui:context-posted-events context)
            (list (lui:event-make :kind :change
                                  :id (change-id (first *changes*)) :value t)))
      (frame context)
      (assert (not (change-value (first *changes*)))))
    (let ((*duplicate* t))
      (assert (handler-case (progn (frame context) nil)
                (lui:configuration-error () t))))
    (assert (not (lui:context-building-p context)))
    (frame context)
    (let ((*fail* t))
      (assert (handler-case (progn (frame context) nil) (error () t))))
    (assert (null (lui:context-root context)))
    (assert (not (lui:context-building-p context)))
    (frame context))
  (assert (string= "returned"
                   (coalton:coalton
                    (lui.coalton:with-key "scope"
                      (coalton:fn (coalton:_) "returned")))))
  ;; Typed builders preserve shared options and the outermost value wins.
  (let* ((base (coalton:coalton
                (lui.coalton:width (lui.coalton:fixed 12.0d0)
                                   lui.coalton:options)))
         (result (coalton:coalton
                  (lui.coalton:width
                   (lui.coalton:fixed 24.0d0)
                   (coalton:lisp lui.coalton:Options () base)))))
    (assert (= 12 (lui:sizing-value (getf base :width))))
    (assert (= 24 (lui:sizing-value (getf result :width)))))
  (format t "Coalton binding tests passed.~%"))
