(defpackage #:%lui.tests.invariants
  (:use #:cl #:lui #:lui.protocols)
  (:export #:run-tests))
(in-package #:%lui.tests.invariants)

(defun test-empty-editor-batch ()
  "Application text replacement must clamp stale selections even without input."
  (loop :for length :from 0 :to 12 :do
    (loop :for cursor :from -2 :to 15 :do
      (loop :for anchor :from -2 :to 15 :do
        (let ((state (make-edit-state :cursor cursor :anchor anchor))
              (text (make-string length :initial-element #\a)))
          (assert (string= text (edit-text text state #())))
          (assert (= (edit-state-cursor state) (max 0 (min length cursor))))
          (assert (= (edit-state-anchor state) (max 0 (min length anchor)))))))))

(defun test-controlled-text-shrink ()
  "A controlled field shrinking between idle frames must retain a valid selection."
  (dolist (disabled '(nil t))
    (let ((context (%lui.tests.support:make-test-context))
          (text "abcdef"))
      (flet ((draw () (text-field :id :edit :value text :disabled-p disabled)))
        (call-with-frame context 40 10 #'draw)
        (let ((state (gethash (widget-id :edit context) (context-state context))))
          (setf (edit-state-anchor state) 2
                text "a")
          (call-with-frame context 40 10 #'draw)
          (assert (= (edit-state-cursor state) 1))
          (assert (= (edit-state-anchor state) 1)))))))

(defun test-input-reentry ()
  "Same-context reentry must fail before nested input can alter the outer frame."
  (dolist (recover '(nil t))
    (let ((context (make-context))
          (nested 0)
          (rejected 0))
      (call-with-frame context 20 20 (lambda () (values)))
      (setf (lui::context-input-handler context)
            (lambda (target event)
              (handler-case
                  (call-with-frame target 1 1 (lambda () (incf nested)))
                (frame-state-error (condition)
                  (incf rejected)
                  (unless recover (error condition))))
              event))
      (handler-case
          (call-with-frame context 20 20 (lambda () (values))
                           :events (vector (event-make :kind :move)))
        (frame-state-error () (assert (not recover))))
      (assert (zerop nested))
      (assert (= rejected 1))
      (assert (not (context-building-p context)))
      (if recover
          (assert (context-root context))
          ;; else
          (assert (null (context-root context))))
      ;; The transaction guard must release on either success or unwind.
      (setf (lui::context-input-handler context) nil)
      (call-with-frame context 20 20 (lambda () (values)))
      (assert (context-root context)))))

(defun expect-frame-error (thunk)
  "Require a state invariant to reject the supplied operation."
  (assert (handler-case (progn (funcall thunk) nil)
            (frame-state-error () t))))

(defun test-editor-guards ()
  "Each caret, selection, direction, and replacement assertion can reject a fault."
  (dolist (pair '((-1 0) (4 0) (0 -1) (0 4)))
    (expect-frame-error
     (lambda () (lui::check-editor-state
                 "abc" (make-edit-state :cursor (first pair) :anchor (second pair))))))
  (dolist (direction '(0 2 -2))
    (expect-frame-error (lambda () (lui::word-position "abc" 1 direction))))
  (expect-frame-error (lambda () (lui::word-position "abc" 4 1)))
  (dolist (pair '((-1 0) (2 1) (0 4)))
    (expect-frame-error
     (lambda () (lui::replace-editor-selection
                 "abc" (make-edit-state) (first pair) (second pair) "x")))))

(defun test-measurement-guards ()
  "Invalid callback dimensions must name the failed dimension and unwind the frame."
  (dolist (case '((:width -1 1) (:width nil 1) (:height 1 -1) (:height 1 "bad")))
    (let ((context (make-context))
          (condition nil))
      (handler-case
          (call-with-frame
           context 20 20
           (lambda ()
             (emit (make-element :measure (lambda (content width)
                                           (declare (ignore content width))
                                           (values (second case) (third case)))))))
        (configuration-error (error) (setf condition error)))
      (assert condition)
      (assert (eq (error-operation condition) :measure))
      (assert (eq (error-setting condition) (first case)))
      (assert (null (context-root context)))
      (assert (not (context-building-p context)))
      (call-with-frame context 20 20
                       (lambda () (emit (make-element :measure (lambda (content width)
                                                                (declare (ignore content width))
                                                                (values 0 0)))))))))

(defun test-completion-guard ()
  "Inject a broken completion result to prove the publication postcondition fires."
  (let ((original (symbol-function 'end-frame))
        (context (make-context)))
    (unwind-protect
         (progn
           (setf (symbol-function 'end-frame)
                 (lambda (target)
                   (prog1 (funcall original target)
                     (setf (backend-ready-p target) nil))))
           (expect-frame-error
            (lambda () (call-with-frame context 20 20 (lambda () (values)))))
           (assert (null (context-root context)))
           (assert (not (context-building-p context))))
      (setf (symbol-function 'end-frame) original))
    (call-with-frame context 20 20 (lambda () (values)))
    (assert (context-root context))))

(defun test-distinct-contexts ()
  "The transaction guard is per context; independent nested frames remain legal."
  (let ((outer (make-context))
        (inner (make-context)))
    (call-with-frame outer 20 20
                     (lambda () (call-with-frame inner 10 10 (lambda () (values)))))
    (assert (context-root outer))
    (assert (context-root inner))))

(defun expect-configuration-error (thunk operation setting)
  "Verify contract diagnostics identify the boundary and rejected setting."
  (let ((condition (handler-case (progn (funcall thunk) nil)
                     (configuration-error (error) error))))
    (assert condition)
    (assert (eq operation (error-operation condition)))
    (assert (eq setting (error-setting condition)))))

(defun test-color-contract ()
  "Hex colors must not accept signs or whitespace as channel digits."
  (dolist (color '("" "red" "#00000" "@000000" "#-10000" "#+10000" "# 10000" "#1 0000" "#gg0000"))
    (expect-configuration-error (lambda () (color-components color)) :color-components :color))
  (assert (equalp (color-components "#00fF80" 2) (vector 0.0f0 1.0f0 (/ 128.0f0 255) 1.0f0)))
  (assert (zerop (aref (color-components "#000000" -1) 3))))

(defun test-backend-contracts ()
  "Reject invalid updates atomically and detect mutated pacing settings before division."
  (let* ((backend (backend-create :raw nil))
         (original (lambda () (values))))
    (backend-update backend 10 20 original :events (vector (event-make)))
    (dolist (entry '((-1 20 :width) (10 -1 :height) (nil 20 :width) (10 "bad" :height)))
      (expect-configuration-error
       (lambda () (backend-update backend (first entry) (second entry) (lambda () (values))))
       :backend-update (third entry))
      (assert (eq original (backend-callback backend)))
      (assert (= 10 (backend-width backend)))
      (assert (= 20 (backend-height backend))))
    (let ((events (backend-input-events backend)))
      (expect-configuration-error
       (lambda () (backend-update backend 1 1 (lambda () (values)) :events (vector (event-make) 42)))
       :backend-update :events)
      (assert (eq events (backend-input-events backend)))
      (assert (eq original (backend-callback backend))))
    (dolist (rates '((0 10) (-1 10) (10 5)))
      (setf (backend-min-fps backend) (first rates) (backend-max-fps backend) (second rates))
      (expect-configuration-error (lambda () (backend-wait backend)) :backend-check-rates :frame-rate))
    (setf (backend-min-fps backend) 1 (backend-max-fps backend) nil (backend-time backend) 100)
    (assert (= 0 (backend-wait backend t 100)))
    (assert (= 1 (backend-wait backend nil 100)))
    (backend-request-frame backend 0.5d0)
    (expect-configuration-error (lambda () (backend-request-frame backend -1)) :backend-request-frame :delay)
    (assert (= 100.5d0 (backend-next-frame backend)))
    (backend-request-frame backend 1)
    (assert (= 100.5d0 (backend-next-frame backend)))))

(defun test-sizing-contracts ()
  "Mutable policies must still satisfy bounds and policy invariants at use time."
  (dolist (case '((:fit -1 4 0 :bounds) (:fit 5 4 0 :bounds)
                  (:fixed 1 2 1 :policy) (:fixed 1 nil 1 :policy)
                  (:percent 0 nil -0.1 :policy) (:percent 0 nil 1.1 :policy)))
    (let ((rule (fit)))
      (setf (sizing-kind rule) (first case)
            (sizing-minimum rule) (second case)
            (lui::sizing-maximum rule) (third case)
            (sizing-value rule) (fourth case))
      (expect-configuration-error (lambda () (resolve-sizing rule)) :resolve-sizing (fifth case))))
  (let ((rule (grow 1 20)))
    (assert (eq rule (resolve-sizing rule))))
  (let* ((*unit* 2)
         (rule (fit (units 2) 10))
         (resolved (resolve-sizing rule)))
    (assert (= 4 (sizing-minimum resolved)))
    (assert (units-p (sizing-minimum rule)))))

(defun test-outline-font-contracts ()
  "Invalid outline metrics must fail before division or glyph rendering."
  (dolist (units '(0 -1))
    (expect-configuration-error
     (lambda () (renderer-text (renderer-make) (font-make :units-per-em units) "" 0 0 "#000000"))
     :renderer-text :units-per-em))
  (expect-configuration-error
   (lambda () (renderer-text (renderer-make) (font-make :size -1) "" 0 0 "#000000"))
   :renderer-text :font-size)
  (renderer-text (renderer-make) (font-make :size 0) "" 0 0 "#000000"))

(defun run-tests ()
  "Exercise contracts independently of the random generators."
  (test-empty-editor-batch)
  (test-controlled-text-shrink)
  (test-input-reentry)
  (test-editor-guards)
  (test-measurement-guards)
  (test-distinct-contexts)
  (test-completion-guard)
  (test-color-contract)
  (test-backend-contracts)
  (test-sizing-contracts)
  (test-outline-font-contracts)
  (format t "Editor and frame lifecycle invariants passed.~%"))
