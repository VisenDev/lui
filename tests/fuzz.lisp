(defpackage #:%lui.tests.fuzz
  (:use #:cl #:lui.protocols #:lui)
  (:export #:run-tests))
(in-package #:%lui.tests.fuzz)

(defstruct generator
  "Portable 32-bit generator; independent of implementation RANDOM states."
  (state 0 :type (unsigned-byte 32)))

(fn (pick integer) ((generator generator) (limit (integer 1 *)))
  "Advance a fixed LCG and select using its high bits."
  (setf (generator-state generator)
        (mod (+ (* 1664525 (generator-state generator)) 1013904223) (expt 2 32)))
  (floor (* limit (generator-state generator)) (expt 2 32)))

(fn (random-sizing sizing) ((generator generator))
  "Generate fixed, bounded grow, fit, and percentage sizes, including zero."
  (case (pick generator 4)
    (0 (fixed (pick generator 80)))
    (1 (grow (pick generator 10) (+ 10 (pick generator 80))))
    (2 (fit (pick generator 10)))
    (t (percent (/ (pick generator 11) 10)))))

(fn (generate-tree element) ((generator generator) (depth integer))
  "Generate a bounded nested layout with clipping, gaps, and manual children."
  (let ((children (make-array (if (zerop depth) 0 (pick generator 5))
                              :element-type 'element :initial-element (make-element))))
    (dotimes (index (length children))
      (setf (aref children index) (generate-tree generator (1- depth))))
    (make-element :children children :width (random-sizing generator) :height (random-sizing generator)
                  :direction (if (zerop (pick generator 2)) :row :column)
                  :padding (pick generator 8) :gap (pick generator 8)
                  :clip-p (zerop (pick generator 2))
                  :position (aref #(:automatic :automatic :absolute :fixed) (pick generator 4))
                  :offset-x (- (pick generator 21) 10) :offset-y (- (pick generator 21) 10))))

(fn (snapshot-geometry list) ((root element))
  "Snapshot solved geometry while checking nonnegative sizes."
  (let ((result nil))
    (walk-elements
     root
     (lambda (node)
       (let ((box (element-box node))
             (clip (element-clip node)))
         (assert (and (>= (box-width box) 0) (>= (box-height box) 0)
                      (>= (box-width clip) 0) (>= (box-height clip) 0)))
         (push (list (box-x box) (box-y box) (box-width box) (box-height box)
                     (box-x clip) (box-y clip) (box-width clip) (box-height clip)) result))))
    result))

(fn (layout-case (values)) ((generator generator))
  "Check repeated solving and resize restoration on arbitrary bounded trees."
  (let* ((root (generate-tree generator 3))
         (width (pick generator 201))
         (height (pick generator 201))
         (expected (snapshot-geometry (solve root width height))))
    (assert (equalp expected (snapshot-geometry (solve root width height))))
    (snapshot-geometry (solve root (pick generator 201) (pick generator 201)))
    (assert (equalp expected (snapshot-geometry (solve root width height)))))
  (values))

(fn (flow-case (values)) ((generator generator))
  "Compare fixed row/column layout against a simple cumulative-position oracle."
  (let* ((row (zerop (pick generator 2)))
         (gap (pick generator 10))
         (padding (pick generator 10))
         (children (make-array (1+ (pick generator 12)) :element-type 'element :initial-element (make-element)))
         (position padding)
         (sizes (loop :repeat (length children)
                      :collect (list (pick generator 100) (pick generator 100)))))
    (dotimes (index (length children))
      (setf (aref children index)
            (make-element :width (fixed (first (nth index sizes)))
                          :height (fixed (second (nth index sizes))))))
    (solve (make-element :children children :direction (if row :row :column)
                         :padding padding :gap gap)
           (pick generator 300) (pick generator 300))
    (loop :for child :across children
          :for (width height) :in sizes
          :for box := (element-box child)
          :do (assert (= width (box-width box)))
              (assert (= height (box-height box)))
              (assert (= (if row (box-x box) (box-y box)) position))
              (assert (= (if row (box-y box) (box-x box)) padding))
              (incf position (+ gap (if row width height)))))
  (values))

(fn (editor-case (values)) ((generator generator))
  "Compare editing events against two character stacks on either side of the caret."
  (let ((state (make-edit-state))
        (text "")
        (left nil)
        (right nil))
    (dotimes (step 100)
      (let* ((operation (pick generator 7))
             (character (char "ab Z09λ界" (pick generator (length "ab Z09λ界"))))
             (key (aref (vector lui.key:left lui.key:right lui.key:home lui.key:end
                                lui.key:backspace lui.key:delete) (max 0 (1- operation))))
             (event (if (zerop operation)
                        (event-make :kind :text :value (string character))
                        ;; else
                        (event-make :kind :key :key key))))
        (case operation
          (0 (push character left))
          (1 (when left (push (pop left) right)))
          (2 (when right (push (pop right) left)))
          (3 (loop :while left :do (push (pop left) right)))
          (4 (loop :while right :do (push (pop right) left)))
          (5 (when left (pop left)))
          (6 (when right (pop right))))
        (setf text (edit-text text state (vector event)))
        (assert (string= text (concatenate 'string (reverse left) right)) ()
                "Editor mismatch at step ~D, operation ~D: ~S" step operation text)
        (assert (= (edit-state-cursor state) (length left)))
        (assert (= (edit-state-anchor state) (length left))))))
  (values))

(fn (run-tests (values)) (&key ((seed (unsigned-byte 32)) 20261211) ((cases (integer 1 *)) 100))
  "Run bounded property fuzzing. Each case seed independently reproduces all its operations."
  (format t "~&[fuzz] seed=~D cases=~D~%" seed cases)
  (dotimes (index cases)
    (let* ((case-seed (mod (+ seed index) (expt 2 32)))
           (generator (make-generator :state case-seed))
           (suite :layout))
      (handler-case
          (progn
            (layout-case generator)
            (setf suite :flow)
            (flow-case generator)
            (setf suite :editor)
            (editor-case generator))
        (error (condition)
          (error "Fuzz ~A case ~D failed: ~A~%Replay: make test-fuzz FUZZ_SEED=~D FUZZ_CASES=1"
                 suite index condition case-seed)))))
  (format t "[fuzz] PASS (~D layout, flow, and 100-event editor cases)~%" cases)
  (values))
