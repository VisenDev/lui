(in-package #:%lui.tests.ui-fuzz)

(defun random-table-rows (children)
  "Partition generated controls without spending extra control budget."
  (loop :with start = 0
        :while (< start (length children))
        :for remaining = (- (length children) start)
        :for count = (1+ (pick (if (and (zerop start) (> remaining 1)) (1- remaining) remaining)))
        :collect
        (luir:make-table-row
         :padding (spacing)
         :children (loop :repeat count
                         :collect (luir:make-table-cell :padding (spacing) :column-span (1+ (pick 4))
                                                       :children (prog1 (aref children start) (incf start)))))))

(defun table-probe-row (tracks gap padding singles)
  "Anchor natural widths with singleton cells. Other rows group tracks into spans."
  (luir:make-table-row
   :padding padding
   :children
   (loop :with count = (length tracks)
         :for start = 0 :then end
         :while (< start count)
         :for span = (cond (singles 1)
                           ((zerop start) (+ 2 (pick (1- count))))
                           (t (1+ (pick (- count start)))))
         :for end = (+ start span)
         :for inset = (/ (pick 9) 2)
         :for width = (+ (reduce #'+ tracks :start start :end end) (* gap (1- span)))
         :collect (luir:make-table-cell
                   :column-span span :padding inset
                   :children (luir:make-spacer :width (fixed (- width (* 2 inset))) :height 1)))))

(defun check-table-geometry (table tracks gap padding row-paddings factor)
  "Predict every cell edge from input widths, independent of solved tracks and overflow checks."
  (let* ((columns (length tracks))
         (inner (+ (* factor (reduce #'+ tracks)) (* gap (1- columns))))
         (width (+ inner (* 2 (+ padding (reduce #'max row-paddings)))))
         (left (+ (box-x (element-box table)) padding)))
    (assert (near width (box-width (element-box table))))
    (loop :for row :across (element-children table)
          :for inset :in row-paddings
          :do (assert (near left (box-x (element-box row))))
              (assert (near (- width (* 2 padding)) (box-width (element-box row))))
              (loop :with column = 0
                    :with x = (+ left inset)
                    :for cell :across (element-children row)
                    :for box = (element-box cell)
                    :for span = (lui::element-column-span cell)
                    :do (assert (near x (box-x box)))
                        (dotimes (i span)
                          (incf x (* factor (aref tracks column)))
                          (incf column)
                          (unless (= i (1- span)) (incf x gap)))
                        (assert (near x (box-right box)))
                        (incf x gap)
                    :finally (assert (= column columns))
                             (assert (near (- x gap) (+ left inset inner)))))))

(defun probe-table-widths (seed &optional (strict t))
  "Exercise fit, compression and expansion on the same replayable table."
  (let* ((*generator* (%lui.tests.fuzz::make-generator :state seed))
         (tracks (coerce (loop :repeat (+ 2 (pick 5)) :collect (+ 20 (pick 40))) 'vector))
         (gap (/ (pick 17) 2))
         (padding (/ (pick 17) 2))
         (insets (loop :repeat (+ 2 (pick 4)) :collect (/ (1+ (pick 24)) 2)))
         (rows (loop :for inset :in insets :for first = t :then nil
                     :collect (table-probe-row tracks gap inset first)))
         (table (luir:make-table :padding padding :gap (spacing) :column-gap gap :children rows))
         (context (%lui.tests.support:make-test-context))
         (overhead (+ (* 2 (+ padding (reduce #'max insets))) (* gap (1- (length tracks))))))
    (dolist (mode '(:fit :narrow :wide))
      (let* ((factor (if (eq mode :narrow) 1/2 1))
             (extra (if (eq mode :wide) (1+ (pick 12)) 0))
             (expected (map 'vector (lambda (width) (+ width extra)) tracks)))
        (setf (luir:table-width table)
              (if (eq mode :fit) (fit) (fixed (+ overhead (* factor (reduce #'+ expected))))))
        (with-frame (context 1024 1024) (luir:draw table))
        (let ((root (context-root context)))
          (check-layout root 1024 1024)
          (when strict
            (check-table-geometry (aref (element-children root) 0) expected gap padding insets factor)))))))
