(defpackage #:%lui.example.segment-designer
  (:use #:cl)
  (:export #:main #:make-designer))
(in-package #:%lui.example.segment-designer)

(defstruct (designer (:constructor make-designer-state))
  "Four normalized continuous paths and ten independent four-bit digit masks."
  (paths (make-array 4 :element-type 'lui.protocols:contour
                      :initial-contents
                      (loop :for x :in '(0.2 0.4 0.6 0.8)
                            :collect (make-array 2 :element-type 'cons
                                                   :initial-contents (list (cons x 0.2) (cons x 0.8)))))
   :type (vector lui.protocols:contour))
  (patterns (make-array 10 :element-type '(unsigned-byte 4)
                          :initial-contents '(15 2 3 7 6 5 13 11 14 9))
   :type (vector (unsigned-byte 4)))
  (selected 0 :type (integer 0 3))
  (mode :points :type keyword)
  (thickness 8 :type real)
  (drag nil :type (or null integer keyword))
  (anchor (cons 0 0) :type cons)
  (original (make-array 0 :element-type 'cons) :type lui.protocols:contour)
  (size nil :type list)
  (assignment-press nil :type (or null cons))
  (editor-pointer nil :type (or null lui.protocols:event))
  (samples "2026 1234 8059" :type string)
  (filename "" :type string)
  (file-pending-p nil :type boolean)
  (status "Open a saved design or use Save to choose a project file." :type string)
  (undo nil :type list)
  (redo nil :type list)
  (gesture-before nil :type list)
  (thickness-before nil :type list)
  (saved nil :type list))

(define-condition project-error (simple-error) ()
  (:documentation "A segment project contains unsupported or invalid data."))

(defun project-data (state)
  "Copy persistent design data into a versioned, readable list without shared vertices."
  (list :version 1
        :paths (loop :for path :across (designer-paths state)
                     :collect (loop :for point :across path :collect (list (car point) (cdr point))))
        :patterns (coerce (designer-patterns state) 'list)
        :thickness (designer-thickness state)
        :samples (copy-seq (designer-samples state))))

(defun restore-project (state data)
  "Install already validated project data, allocating independent editable paths."
  (declare (values))
  (setf (designer-paths state)
        (map '(vector lui.protocols:contour)
             (lambda (path) (map 'lui.protocols:contour (lambda (point) (cons (first point) (second point))) path))
             (getf data :paths))
        (designer-patterns state) (make-array 10 :element-type '(unsigned-byte 4)
                                               :initial-contents (getf data :patterns))
        (designer-thickness state) (getf data :thickness)
        (designer-samples state) (copy-seq (getf data :samples)))
  (values))

(defun remember-edit (state before)
  "Keep up to 100 real edits; any new edit discards the redo branch."
  (declare (values))
  (unless (equalp before (project-data state))
    (push before (designer-undo state))
    (when (> (length (designer-undo state)) 100)
      (setf (cdr (nthcdr 99 (designer-undo state))) nil))
    (setf (designer-redo state) nil))
  (values))

(defun edit-project (state action)
  "Record one immediate project edit around ACTION."
  (declare (values))
  (let ((before (project-data state)))
    (funcall action)
    (remember-edit state before))
  (values))

(defun undo-project (state &optional redo)
  "Undo or redo one complete edit, including a loaded project."
  (declare (values))
  (cancel-drag state)
  (let ((history (if redo (designer-redo state) (designer-undo state))))
    (when history
      (let ((current (project-data state)))
        (restore-project state (car history))
        (if redo
            (setf (designer-redo state) (cdr history)
                  (designer-undo state) (cons current (designer-undo state)))
            ;; else
            (setf (designer-undo state) (cdr history)
                  (designer-redo state) (cons current (designer-redo state))))
        (setf (designer-status state) (if redo "Edit restored." "Edit undone.")))))
  (values))

(defun toggle-assignment (state digit segment)
  "Toggle a digit segment without adding history or discarding pending redo edits.
Rebase existing history on this assignment so later shape undo cannot revert it."
  (declare (values))
  (let ((mask (logxor (aref (designer-patterns state) digit) (ash 1 segment))))
    (setf (aref (designer-patterns state) digit) mask)
    (dolist (snapshot (append (designer-undo state) (designer-redo state)
                             (list (designer-gesture-before state) (designer-thickness-before state))))
      (when snapshot (setf (nth digit (getf snapshot :patterns)) mask))))
  (values))

(defun valid-samples-p (text)
  "Accept short numeric samples with spaces, decimal points, colons and minus signs."
  (and (stringp text) (<= (length text) 32)
       (every (lambda (char) (find char "0123456789 .:-")) text)))

(defun valid-project-p (data)
  "Validate the exact versioned schema and bounded geometry before changing the session."
  (and (listp data) (= (length data) 10)
       (equal (loop :for key :in data :by #'cddr :collect key)
              '(:version :paths :patterns :thickness :samples))
       (eql (getf data :version) 1)
       (listp (getf data :paths)) (= (length (getf data :paths)) 4)
       (every (lambda (path)
                (and (listp path) (<= (length path) 4096)
                     (every (lambda (point)
                              (and (listp point) (= (length point) 2)
                                   (every (lambda (n) (and (realp n) (<= 0 n 1))) point))) path)))
              (getf data :paths))
       (listp (getf data :patterns)) (= (length (getf data :patterns)) 10)
       (every (lambda (mask) (typep mask '(unsigned-byte 4))) (getf data :patterns))
       (realp (getf data :thickness)) (<= 2 (getf data :thickness) 24)
       (valid-samples-p (getf data :samples))))

(defun reject-reader-dispatch (stream char)
  "Disallow executable, circular, and other dispatch-reader syntax in project files."
  (declare (ignore stream char))
  (error 'project-error :format-control "Reader dispatch syntax is not allowed in a project."))

(defun read-project (path)
  "Read one bounded plain-data project with a fresh readtable and evaluation disabled."
  (with-open-file (stream path :direction :input :external-format :utf-8)
    (when (> (file-length stream) 1048576)
      (error 'project-error :format-control "Project files must be smaller than 1 MiB."))
    (let ((*read-eval* nil)
          (*read-base* 10)
          (*readtable* (copy-readtable nil))
          (*package* (find-package :keyword)))
      (set-macro-character #\# #'reject-reader-dispatch)
      (let ((data (read stream nil :eof)))
        (unless (and (valid-project-p data) (eq (read stream nil :eof) :eof))
          (error 'project-error :format-control "Not a valid version 1 segment project."))
        data))))

(defun write-atomically (path writer)
  "Write a sibling temporary file, then replace the destination only after successful output."
  (declare (values))
  (let* ((target (merge-pathnames path))
         (temporary (make-pathname :name (format nil ".segment-~A" (symbol-name (gensym "SAVE-")))
                                   :type "tmp" :defaults target))
         (created nil))
    (unwind-protect
         (progn
           (with-open-file (stream temporary :direction :output :if-exists :error
                                             :if-does-not-exist :create :external-format :utf-8)
             (setf created t)
             (funcall writer stream)
             (finish-output stream))
           (lui.files:replace-file temporary target))
      (when (and created (probe-file temporary)) (delete-file temporary))))
  (values))

(defun save-project (state &optional (path (designer-filename state)))
  "Save the complete design and update saved-state tracking only after success."
  (declare (values))
  (handler-case
      (let ((data (project-data state)))
        (unless (valid-project-p data)
          (error 'project-error :format-control "Use at most 32 digits, spaces or . : - in the sample."))
        (write-atomically
         path
         (lambda (stream)
           (let ((*print-readably* t)
                 (*print-pretty* nil)
                 (*print-base* 10)
                 (*print-radix* nil))
             (write data :stream stream)
             (terpri stream))))
        (lui.files:publish-file path)
        (setf (designer-filename state) (namestring (pathname path))
              (designer-saved state) data
              (designer-status state) (format nil "Saved ~A" (designer-filename state))))
    (error (condition) (setf (designer-status state) (format nil "Save failed: ~A" condition))))
  (values))

(defun load-project (state &optional (path (designer-filename state)))
  "Validate before replacing the design; loading is one undoable operation."
  (declare (values))
  (handler-case
      (let ((data (read-project path)))
        (cancel-drag state)
        (edit-project state (lambda () (restore-project state data)))
        (setf (designer-filename state) (namestring (pathname path))
              (designer-saved state) (project-data state)
              (designer-status state) "Project loaded. Undo returns to your previous design."))
    (error (condition) (setf (designer-status state) (format nil "Load failed: ~A" condition))))
  (values))

(defun svg-number (number)
  "Format finite drawing coordinates as locale-independent SVG decimals."
  (format nil "~,3F" (float number 1.0d0)))

(defun write-svg-point (stream point x y size)
  "Write one normalized point as an SVG coordinate pair."
  (declare (values))
  (format stream "~A,~A " (svg-number (+ x (* size (car point))))
          (svg-number (+ y (* size (cdr point)))))
  (values))

(defun write-svg-digit (stream state digit x y size)
  "Write illuminated segments with round joins onto a printable white sheet."
  (declare (values))
  (dotimes (segment 4)
    (when (logbitp segment (aref (designer-patterns state) digit))
      (let ((path (aref (designer-paths state) segment)))
        (when (plusp (length path))
          (format stream "<polyline fill='none' stroke='#14252b' stroke-width='~A' ~
                          stroke-linecap='round' stroke-linejoin='round' points='"
                  (svg-number (* size (/ (designer-thickness state) 236))))
          (loop :for point :across path :do (write-svg-point stream point x y size))
          ;; Duplicate isolated vertices so they print as round dots.
          (when (= (length path) 1) (write-svg-point stream (aref path 0) x y size))
          (format stream "'/>~%")))))
  (values))

(defun write-test-sheet (stream state)
  "Export three labeled numeric samples as a self-contained printable SVG."
  (declare (values))
  (format stream "<svg xmlns='http://www.w3.org/2000/svg' width='1100' height='700' viewBox='0 0 1100 700'>~%~
                  <rect width='1100' height='700' fill='white'/>~%~
                  <g fill='#14252b' font-family='sans-serif'>~%~
                  <text x='48' y='64' font-size='30'>Four-segment readability sheet</text>~%~
                  <text x='48' y='94' font-size='15'>Compare each display with its reference number.</text>~%")
  (loop :for text :in (list "0123456789" "12:34 98.6 -20" (designer-samples state))
        :for row :from 0
        :for y := (+ 150 (* row 175))
        :for cell := (min 90 (/ 990 (max 1 (length text))))
        :do (format stream "<text x='48' y='~D' font-size='18'>~A</text>~%" y text)
            (loop :for char :across text
                  :for index :from 0
                  :for x := (+ 48 (* index cell))
                  :for digit := (digit-char-p char)
                  :do (if digit
                          (write-svg-digit stream state digit (+ x 5) (+ y 20) (* cell 0.8))
                          ;; else
                          (format stream "<text x='~A' y='~A' font-size='~A'>~A</text>~%"
                                  (svg-number x) (svg-number (+ y 20 (* cell 0.7)))
                                  (svg-number (* cell 0.7)) char))))
  (format stream "</g></svg>~%")
  (values))

(defun export-test-sheet (state &optional destination)
  "Write a printable SVG, reporting errors without changing the project destination or saved state."
  (declare (values))
  (handler-case
      (let* ((project (pathname (designer-filename state)))
             (path (or destination (make-pathname :name (concatenate 'string (or (pathname-name project) "segment")
                                                     "-test-sheet")
                                  :type "svg" :defaults project))))
        (unless (valid-samples-p (designer-samples state))
          (error 'project-error :format-control "The sample supports 32 digits, spaces and . : - only."))
        (write-atomically path (lambda (stream) (write-test-sheet stream state)))
        (lui.files:publish-file path)
        (setf (designer-status state) (format nil "Print sheet exported: ~A (open in a browser to print)." path)))
    (error (condition) (setf (designer-status state) (format nil "Export failed: ~A" condition))))
  (values))

(defun request-project-file (state action)
  "Use native pickers or browser uploads/downloads; canceled choices leave the project intact."
  (declare (values))
  (unless (designer-file-pending-p state)
    (cancel-drag state)
    (if (and (eq action :save) (plusp (length (designer-filename state))))
        (save-project state)

        ;; else
        (let* ((export-p (eq action :export))
               (type (if export-p "svg" "lisp"))
               (project (pathname (if (plusp (length (designer-filename state)))
                                     (designer-filename state) "segment-design.lisp")))
               (default (if export-p
                            (make-pathname :name (concatenate 'string (pathname-name project) "-test-sheet")
                                           :type type :defaults project)
                            project)))
          (setf (designer-file-pending-p state) t)
          (handler-case
              (lui.files:request-file
               (eq action :open)
               (case action (:open "Open segment design") (:export "Export print sheet")
                     (otherwise "Save segment design"))
               default type
               (lambda (path)
                 (setf (designer-file-pending-p state) nil)
                 (when path
                   (case action
                     (:open (load-project state path))
                     (:export (export-test-sheet state path))
                     (otherwise (save-project state path))))
                 (lui:request-frame)))
            (error (condition)
              (setf (designer-file-pending-p state) nil
                    (designer-status state) (format nil "File dialog failed: ~A" condition)))))))
  (values))

(defun poll-project-files (state)
  "Keep asynchronous uploads responsive and report provider errors in the toolbar."
  (declare (values))
  (handler-case
      (when (lui.files:poll-files) (lui:request-frame 0.1))
    (error (condition)
      (setf (designer-file-pending-p state) nil
            (designer-status state) (format nil "File dialog failed: ~A" condition))))
  (values))
