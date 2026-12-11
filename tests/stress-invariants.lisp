;; Linux/SBCL stress checks for recently audited mutable and foreign boundaries.
(asdf:load-system "lui/retained/tests")
(load "tests/os-invariants.lisp")
(load "tests/fuzz.lisp")
(defpackage #:%lui.tests.stress-invariants (:use #:cl))
(in-package #:%lui.tests.stress-invariants)

(defun pick (generator limit)
  (%lui.tests.fuzz::pick generator limit))

(defun win32-sequence (generator)
  "Compare Unicode assembly and focus cancellation against an independent stream model."
  (let ((window (lui.backend::win32-make-win-window))
        (pending nil))
    (dotimes (step 64)
      (let* ((operation (pick generator 8))
             (code (case operation
                     (0 (+ #xd800 (pick generator 1024)))
                     (1 (+ #xdc00 (pick generator 1024)))
                     (2 (+ #x10000 (pick generator #x100000)))
                     (3 (pick generator 32))
                     (otherwise (+ 32 (pick generator 1000)))))
             (expected nil))
        (cond
          ((= operation 6)
           (setf pending nil)
           (lui.backend::win32-cancel-window-capture window #x8)
           (assert (eq :cancel (lui.protocols:event-kind
                               (pop (lui.backend::win32-win-window-events window))))))
          ((= operation 7)
           (let ((before (lui.backend::win32-win-window-surrogate window)))
             (assert (%lui.tests.os-invariants::backend-failure-p
                      :win32 :character-input
                      (lambda () (lui.backend::win32-character-input window
                                  (if (zerop (pick generator 2)) -1 #x110000)))))
             (assert (eql before (lui.backend::win32-win-window-surrogate window)))))
          (t
           (cond
             ((<= #xd800 code #xdbff) (setf pending code))
             ((<= #xdc00 code #xdfff)
              (when pending
                (setf expected (+ #x10000 (ash (logand pending #x3ff) 10) (logand code #x3ff))
                      pending nil)))
             (t (setf pending nil)
                (when (>= code 32) (setf expected code))))
           (lui.backend::win32-character-input window code)))
        (let ((events (shiftf (lui.backend::win32-win-window-events window) nil)))
          (assert (= (if expected 1 0) (length events)))
          (when expected
            (assert (eq :text (lui.protocols:event-kind (first events))))
            (assert (string= (string (code-char expected))
                             (lui.protocols:event-value (first events))))))
        (assert (eql pending (lui.backend::win32-win-window-surrogate window)))))))

(defun wayland-size (generator)
  "Exercise native integer limits using an exact rational size oracle."
  (let* ((window (lui.backend::wayland-make-wl-window))
         (width (- (pick generator (+ #x80000000 4)) 2))
         (height (- (pick generator (+ #x80000000 4)) 2))
         (scale120 (- (pick generator 600) 2))
         (scale (/ scale120 120))
         (pixels (list (ceiling (* width scale)) (ceiling (* height scale))))
         (valid (and (plusp scale) (<= 1 width #x7fffffff) (<= 1 height #x7fffffff)
                     (every (lambda (size) (<= 1 size #x7fffffff)) pixels))))
    (setf (lui.backend::wayland-wl-window-width window) width
          (lui.backend::wayland-wl-window-height window) height
          (lui.backend::wayland-wl-window-fractional-object window) (cffi:make-pointer 1)
          (lui.backend::wayland-wl-window-scale120 window) scale120)
    (if valid
        (assert (equal pixels (multiple-value-list (lui.backend::wayland-framebuffer-size window))))
        (assert (%lui.tests.os-invariants::backend-failure-p
                 :wayland :framebuffer-size (lambda () (lui.backend::wayland-framebuffer-size window)))))))

(defun controlled-editor-sequence (generator)
  "Alternate externally replaced text with stale selections and idle/eventful edits."
  (let ((state (lui:make-edit-state)))
    (dotimes (step 64)
      (let* ((text (make-string (pick generator 100) :initial-element #\λ))
             (cursor (- (pick generator 300) 100))
             (anchor (- (pick generator 300) 100))
             (expected-cursor (max 0 (min (length text) cursor)))
             (expected-anchor (max 0 (min (length text) anchor))))
        (setf (lui:edit-state-cursor state) cursor (lui:edit-state-anchor state) anchor)
        (assert (string= text (lui:edit-text text state #())))
        (assert (= expected-cursor (lui:edit-state-cursor state)))
        (assert (= expected-anchor (lui:edit-state-anchor state)))
        (let* ((insert "😀")
               (start (min expected-cursor expected-anchor))
               (end (max expected-cursor expected-anchor))
               (expected (concatenate 'string (subseq text 0 start) insert (subseq text end)))
               (result (lui:edit-text text state (vector (lui.protocols:event-make :kind :text :value insert)))))
          (assert (string= result expected))
          (assert (= (1+ start) (lui:edit-state-cursor state) (lui:edit-state-anchor state))))))))

(defun cocoa-rectangle (generator)
  "Check native rectangle conversion against a representable-value oracle."
  (let* ((edges (vector 0 -1 1 most-positive-double-float (expt 10 400)))
         (values (loop :repeat 4 :collect
                   (if (zerop (pick generator 3))
                       (aref edges (pick generator (length edges)))
                       (/ (- (pick generator 20000) 1000) 10))))
         (valid (and (every (lambda (value)
                             (<= (- most-positive-double-float) value most-positive-double-float)) values)
                     (every (lambda (value) (>= value 0)) (cddr values))))
         (called nil))
    (flet ((convert ()
             (apply #'lui.backend::cocoa-call-with-rect
                    (append values
                            (list (lambda (rect)
                                    (setf called t)
                                    (let ((origin (sb-alien:slot rect 'lui.backend:origin))
                                          (size (sb-alien:slot rect 'lui.backend:cocoa-size)))
                                      (assert
                                       (equal (mapcar (lambda (value) (float value 1d0)) values)
                                              (list (sb-alien:slot origin 'lui.backend:x)
                                                    (sb-alien:slot origin 'lui.backend:y)
                                                    (sb-alien:slot size 'lui.backend:width)
                                                    (sb-alien:slot size 'lui.backend:height)))))))))))
      (if valid (convert)
          (assert (%lui.tests.os-invariants::backend-failure-p :cocoa :rectangle #'convert))))
    (assert (eq (not (null valid)) called))))

(defun retained-sequence (generator)
  "Mutate, reorder, hide, and temporarily duplicate retained children, checking recovery."
  (let* ((context (%lui.tests.support:make-test-context))
         (nodes (make-array 8 :element-type 'lui.retained:node
                            :initial-element (lui.retained:make-label "")))
         (panel (lui.retained:make-column :children nodes)))
    (dotimes (index 8)
      (setf (aref nodes index) (lui.retained:make-label (format nil "node-~D" index) :id index)))
    (dotimes (step 16)
      (let ((expected nil)
            (actual nil))
        (dotimes (index 8)
          (rotatef (aref nodes index) (aref nodes (pick generator 8))))
        (loop :for node :across nodes :do
          (setf (lui.retained:label-text node) (format nil "value-~D" (pick generator 100000))
                (lui.retained:visible-p node) (not (zerop (pick generator 3))))
          (when (lui.retained:visible-p node) (push (lui.retained:label-text node) expected)))
        (lui:call-with-frame context 100 100 (lambda () (lui.retained:draw panel)))
        (lui:walk-elements
         (lui:context-root context)
         (lambda (element)
           (let ((widget (lui:element-content element)))
             (when (and (lui:widget-p widget) (eq :label (lui:widget-kind widget)))
               (push (lui:widget-text widget) actual)))))
        (assert (equal (sort expected #'string<) (sort actual #'string<)))
        ;; Malformed identity declarations must abort cleanly, then permit recovery.
        (when (zerop (pick generator 4))
          (let ((child (aref nodes 0)))
            (assert
             (handler-case
                 (progn
                   (lui:call-with-frame context 100 100
                     (lambda () (lui.retained:draw (vector child child))))
                   nil)
               (lui.protocols:configuration-error () t)))
            (assert (null (lui:context-root context)))
            (assert (not (lui:context-building-p context)))
            (lui:call-with-frame context 100 100 (lambda () (lui.retained:draw panel)))))))))

(defun check-oracle ()
  "Verify that silently dropping native character input is detected by the stream oracle."
  (let ((original (symbol-function 'lui.backend::win32-character-input)))
    (unwind-protect
         (progn
           (setf (symbol-function 'lui.backend::win32-character-input)
                 (lambda (window code) (declare (ignore window code)) (values)))
           (assert (handler-case
                       (progn (win32-sequence (%lui.tests.fuzz::make-generator :state 123456789)) nil)
                     (error () t))))
      (setf (symbol-function 'lui.backend::win32-character-input) original))))

(defun run-tests (seed cases)
  (assert (and (typep seed '(unsigned-byte 32)) (typep cases '(integer 1 *))))
  (check-oracle)
  (dotimes (index cases)
    (let* ((case-seed (mod (+ seed index) (expt 2 32)))
           (generator (%lui.tests.fuzz::make-generator :state case-seed)))
      (handler-case
          (progn (win32-sequence generator) (wayland-size generator)
                 (controlled-editor-sequence generator) (cocoa-rectangle generator)
                 (retained-sequence generator))
        (error (condition)
          (error "Boundary stress failed: ~A~%Replay: make test-stress-invariants FUZZ_SEED=~D FUZZ_CASES=1"
                 condition case-seed)))))
  (format t "Boundary stress PASS: seed=~D cases=~D; 64 Win32/editor steps, 16 retained mutations per case.~%"
          seed cases))

(run-tests (parse-integer (uiop:getenv "FUZZ_SEED")) (parse-integer (uiop:getenv "FUZZ_CASES")))
