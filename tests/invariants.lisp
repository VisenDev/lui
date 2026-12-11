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

(defun run-tests ()
  "Exercise contracts independently of the random generators."
  (test-empty-editor-batch)
  (test-controlled-text-shrink)
  (test-input-reentry)
  (test-editor-guards)
  (test-measurement-guards)
  (test-distinct-contexts)
  (test-completion-guard)
  (format t "Editor and frame lifecycle invariants passed.~%"))
