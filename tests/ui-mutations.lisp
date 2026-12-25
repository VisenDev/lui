;;; In-process fault injection only: never edit or persist mutated library sources.
(load "tests/ui-fuzz.lisp")
(in-package #:%lui.tests.ui-fuzz)

(define-condition oracle-failure (error)
  ((cause :initarg :cause :reader oracle-cause)))
(defvar *mutation-hits* 0)
(defvar *strict-probes* nil)
(defvar *audited-mutations* 0)

(defmacro expect (&body forms)
  "Only explicit oracle assertions count as mutation kills; other errors are invalid runs."
  `(handler-case (progn ,@forms)
     (simple-error (condition) (error 'oracle-failure :cause condition))))

(defun call-with-replacement (symbol replacement run)
  "Restore the exact function binding even if a probe fails or exits nonlocally."
  (let ((original (symbol-function symbol)))
    (unwind-protect
         (progn (setf (symbol-function symbol) (funcall replacement original)) (funcall run))
      (setf (symbol-function symbol) original))
    (assert (eq original (symbol-function symbol)))))

(defun call-with-oracles (names run)
  "Classify failures only at named test-oracle boundaries, never at library boundaries."
  (if (null names) (funcall run)
      (call-with-replacement
       (first names)
       (lambda (original) (lambda (&rest args) (expect (apply original args))))
       (lambda () (call-with-oracles (rest names) run)))))

(defun mutation-layout-probe ()
  "Exercise visible fixed siblings, padding, alignment and clipped overflow."
  (let* ((context (%lui.tests.support:make-test-context))
         (tree (lui.retained:make-row
                :width (fixed 100) :height (fixed 60) :padding 5 :gap 7 :align :end :clip-p t
                :children (vector (lui.retained:make-label "A" :width (fixed 20) :height (fixed 20))
                                  (lui.retained:make-label "B" :width (fixed 20) :height (fixed 20))))))
    (call-with-frame context 120 80 (lambda () (lui.retained:draw tree)))
    (check-layout (context-root context) 120 80)
    (setf (lui.retained::node-width (aref (lui.retained:children tree) 0)) (fixed 140))
    (call-with-frame context 120 80 (lambda () (lui.retained:draw tree)))
    (check-layout (context-root context) 120 80)))

(defun omit-row-insets (original)
  "Suppress row padding only during the selected phase of table layout."
  (lambda (table)
    (call-with-replacement
     'lui::table-row-insets
     (lambda (insets)
       (lambda (node)
         (when (plusp (funcall insets node)) (incf *mutation-hits*))
         0))
     (lambda () (funcall original table)))))

(defun mutation-table-probe ()
  "Compare generic bounds checks with the seeded table geometry oracle."
  (probe-table-widths 0 *strict-probes*))

(defun mutation-input-probe ()
  (check-input-sequence *strict-probes*))

(defun mutation-render-probe ()
  "Exercise both renderer parity and shared-path solid-color oracles."
  (let ((font (font-open)))
    (unwind-protect
         (call-with-pixel-checks
          font
          (lambda ()
            (check-solid-pixels)
            (check-text-pixels *strict-probes*))
          :checks nil)
      (font-close font))))

(defun drop-call (original)
  (declare (ignore original))
  (lambda (&rest args) (declare (ignore args)) (incf *mutation-hits*) (values)))

(defun drop-event (kind &optional key)
  (lambda (original)
    (lambda (context event resized)
      (if (and (eq kind (event-kind event)) (or (null key) (eq key (event-key event))))
          (progn (incf *mutation-hits*) (values))
          (funcall original context event resized)))))

(defun corrupt-position (slot)
  (lambda (original)
    (lambda (node)
      (let* ((accessor (ecase slot (:gap #'element-gap) (:padding #'element-padding)))
             (setter (ecase slot (:gap #'(setf element-gap)) (:padding #'(setf element-padding))))
             (old (funcall accessor node)))
        (when (plusp old) (incf *mutation-hits*))
        (unwind-protect
             (progn (funcall setter 0 node) (funcall original node))
          (funcall setter old node))))))

(defun probe-mutation (symbol replacement probe)
  "Return an oracle failure and hit count; unexpected errors propagate and fail the audit."
  (let ((*mutation-hits* 0)
        (original (symbol-function symbol))
        (killed nil))
    (handler-case
        (call-with-replacement symbol replacement probe)
      (oracle-failure (condition) (setf killed (princ-to-string (oracle-cause condition)))))
    (assert (eq original (symbol-function symbol)))
    (values killed *mutation-hits*)))

(defun check-mutation-runner ()
  "Reject false kills: a reached no-op survives, and unrelated runtime errors propagate."
  (multiple-value-bind (killed hits)
      (probe-mutation 'lui::position-elements
                      (lambda (original)
                        (lambda (node) (incf *mutation-hits*) (funcall original node)))
                      #'mutation-layout-probe)
    (assert (and (null killed) (plusp hits))))
  (let ((original (symbol-function 'lui::route-frame-event)))
    (assert
     (eq :invalid
         (handler-case
             (progn
               (probe-mutation 'lui::route-frame-event
                               (lambda (function)
                                 (declare (ignore function))
                                 (lambda (&rest args)
                                   (declare (ignore args))
                                   (error "Injected unrelated runtime failure")))
                               #'mutation-input-probe)
               :returned)
           (simple-error () :invalid))))
    (assert (eq original (symbol-function 'lui::route-frame-event)))))

(defun audit-one (name symbol replacement probe)
  "Require activation, an expected-oracle kill, and successful clean controls."
  (let ((*strict-probes* t)) (funcall probe))
  (let ((baseline nil)
        (final nil)
        (*pixel-failure-directory*
          (pathname (format nil "build/ui-mutations/~A/" (substitute #\- #\/ name)))))
    (dolist (strict '(nil t))
      (let ((*strict-probes* strict))
        (multiple-value-bind (killed hits) (probe-mutation symbol replacement probe)
          (assert (plusp hits) () "Unreached mutation ~A" name)
          (if strict (setf final killed) (setf baseline killed)))))
    (format t "MUTATION ~A: baseline=~A strengthened=~A~%"
            name (if baseline "KILLED" "SURVIVED") (if final "KILLED" "SURVIVED"))
    (when final (format t "  Oracle: ~A~%" final))
    (let ((*strict-probes* t)) (funcall probe))
    (assert final () "Surviving mutation ~A" name)
    (incf *audited-mutations*)))

(load "tests/ui-state-mutations.lisp")

(call-with-oracles
 '(check-layout check-table-geometry check-state check-value-equal assert-pixels assert-solid-pixel assert-text-ink)
 (lambda ()
   (check-mutation-runner)
   (audit-one "table/omit-measured-row-padding" 'lui::measure-table-columns
              #'omit-row-insets #'mutation-table-probe)
   (audit-one "table/omit-resolved-row-padding" 'lui::resolve-table-widths
              #'omit-row-insets #'mutation-table-probe)
   (audit-state-mutations)
   (audit-unrelated-layout-mutations)
   (audit-one "layout/omit-gap" 'lui::position-elements (corrupt-position :gap) #'mutation-layout-probe)
   (audit-one "layout/omit-padding" 'lui::position-elements (corrupt-position :padding) #'mutation-layout-probe)
   (audit-one "layout/wrong-alignment" 'lui::alignment-offset
              (lambda (original)
                (lambda (align space) (incf *mutation-hits*) (+ 8 (funcall original align space))))
              #'mutation-layout-probe)
   (audit-one "input/drop-activation" 'lui::route-frame-event (drop-event :activate) #'mutation-input-probe)
   (audit-one "input/drop-text" 'lui::route-frame-event (drop-event :text) #'mutation-input-probe)
   (audit-one "input/drop-backspace" 'lui::route-frame-event (drop-event :key lui.key:backspace) #'mutation-input-probe)
   (audit-one "input/drop-release" 'lui::route-frame-event (drop-event :release) #'mutation-input-probe)
   (audit-one "render/drop-canvas" 'lui::draw-paint-canvas #'drop-call #'mutation-render-probe)
   (audit-one "render/drop-text" 'lui::%paint-widget-text #'drop-call #'mutation-render-probe)
   (audit-one "render/stale-text" 'lui::%paint-widget-text
              (lambda (original)
                (let ((cached nil))
                  (lambda (renderer node color)
                    (let* ((widget (element-content node))
                           (text (widget-text widget)))
                      (when (plusp (length text)) (unless cached (setf cached text)))
                      (unwind-protect
                           (progn
                             (when (and cached (not (equal text cached)))
                               (incf *mutation-hits*)
                               (setf (widget-text widget) cached))
                             (funcall original renderer node color))
                        (setf (widget-text widget) text))))))
              #'mutation-render-probe)
   (audit-one "render/drop-cached-commands" 'lui.backend::gl-render-commands #'drop-call #'mutation-render-probe)
   (audit-one "render/ignore-clips" 'lui.backend::gl-clip
              (lambda (original)
                (lambda (gpu box)
                  (declare (ignore box))
                  (incf *mutation-hits*)
                  (funcall original gpu (box-make :width (lui.backend:gl-gpu-logical-width gpu)
                                                  :height (lui.backend:gl-gpu-logical-height gpu)))))
              #'mutation-render-probe)))
(format t "Mutation audit PASS: ~D reached mutants killed; clean controls pass before and after each.~%"
        *audited-mutations*)
