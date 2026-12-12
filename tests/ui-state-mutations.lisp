(in-package #:%lui.tests.ui-fuzz)

(defun mutate-after-event (kind change)
  "Run normal dispatch, then inject one state-transition fault for the selected event."
  (lambda (original)
    (lambda (context event target resized)
      (let ((captured (context-active context)))
        (funcall original context event target resized)
        (when (eq kind (event-kind event))
          (incf *mutation-hits*)
          (funcall change context captured)))
      (values))))

(defun enable-disabled-value (selected)
  "Model a missing disabled guard in one value-control adapter."
  (lambda (original)
    (lambda (kind style id value text options)
      (let ((options (copy-list options)))
        (when (and (eq kind selected) (getf options :disabled-p)
                   (plusp (length (lui::events-for id))))
          (incf *mutation-hits*)
          (setf (getf options :disabled-p) nil))
        (funcall original kind style id value text options)))))

(defun audit-state-mutations ()
  "Add faults for focus, capture, disabled controls, scrolling and value ownership."
  (flet ((focus () (check-focus-capture-sequence *strict-probes*))
         (disabled () (check-disabled-sequence *strict-probes*))
         (scroll () (check-scroll-sequence *strict-probes*))
         (ownership () (check-ownership-sequence *strict-probes*)))
    (audit-one "focus/reverse-traversal" 'lui::focus-next
               (lambda (original)
                 (lambda (context &optional backward skip)
                   (incf *mutation-hits*)
                   (funcall original context (not backward) skip))) #'focus)
    (audit-one "focus/omit-keyboard-ring" 'lui::dispatch-frame-event
               (mutate-after-event :tab
                                   (lambda (context captured)
                                     (declare (ignore captured))
                                     (setf (context-focus-visible-p context) nil))) #'focus)
    (audit-one "capture/lose-press" 'lui::dispatch-frame-event
               (mutate-after-event :press
                                   (lambda (context captured)
                                     (declare (ignore captured))
                                     (setf (context-active context) nil))) #'focus)
    (audit-one "capture/retain-after-release" 'lui::dispatch-frame-event
               (mutate-after-event :release
                                   (lambda (context captured) (setf (context-active context) captured))) #'focus)
    (audit-one "capture/ignore-cancel" 'lui::route-frame-event (drop-event :cancel) #'focus)
    (audit-one "disabled/activate-checkbox" 'lui::value-widget (enable-disabled-value :checkbox) #'disabled)
    (audit-one "disabled/edit-text" 'lui::value-widget (enable-disabled-value :text-field) #'disabled)
    (audit-one "scroll/drop-wheel" 'lui::wheel-scroll #'drop-call #'scroll)
    (audit-one "scroll/reverse-wheel" 'lui::wheel-scroll
               (lambda (original)
                 (lambda (context event)
                   (incf *mutation-hits*)
                   (let ((copy (event-copy event)))
                     (setf (event-value copy) (- (event-value event)))
                     (funcall original context copy)))) #'scroll)
    (audit-one "scroll/lose-parent-remainder" 'lui::scroll-along
               (lambda (original)
                 (lambda (context path amount)
                   (when (> (length path) 1) (incf *mutation-hits*))
                   (funcall original context (subseq path 0 (min 1 (length path))) amount))) #'scroll)
    (audit-one "ownership/reset-owned-value" 'lui::owned-widget-value
               (lambda (original)
                 (lambda (id options default)
                   (if (lui::widget-option-p :value options) (funcall original id options default)
                       (progn (incf *mutation-hits*) (getf options :default-value default))))) #'ownership)
    (audit-one "ownership/ignore-controlled-value" 'lui.retained::value-options
               (lambda (original)
                 (lambda (node options)
                   (when (lui.retained::value-node-controlled-p node) (incf *mutation-hits*))
                   (if (lui.retained::value-node-controlled-p node) options
                       (funcall original node options)))) #'ownership)
    (audit-one "ownership/control-on-writeback" 'lui.retained::sync-value
               (lambda (original)
                 (lambda (node value)
                   (funcall original node value)
                   (unless (lui.retained::value-node-controlled-p node)
                     (incf *mutation-hits*)
                     (setf (lui.retained::value-node-controlled-p node) t))
                   (values))) #'ownership)))

(defun audit-unrelated-layout-mutations ()
  "Verify that resize cannot silently reset owned values or editor state."
  (dolist (slot '(:values :editor))
    (audit-one
     (format nil "layout/reset-~A-on-resize" slot) 'lui::begin-frame
     (lambda (original)
       (lambda (context width height events)
         (when (and (context-root context)
                    (or (/= width (context-width context)) (/= height (context-height context))))
           (incf *mutation-hits*)
           (clrhash (ecase slot (:values (context-values context)) (:editor (context-state context)))))
         (funcall original context width height events)))
     (lambda () (check-unrelated-state *strict-probes*)))))
