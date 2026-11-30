(in-package #:lui.protocols)

(defstruct text-segmenter
  "Provider of editable text boundaries, expressed as Lisp character offsets.
A base provider allows every character boundary; specialized providers may
keep grapheme clusters intact. Boundary vectors are read-only to callers.")

(defgeneric text-segmenter-boundaries (segmenter text)
  (:documentation "Return strictly increasing character offsets including 0 and LENGTH.
The returned integer vector is read-only. Providers own their Unicode policy."))

(defmethod text-segmenter-boundaries ((segmenter text-segmenter) text)
  (let ((result (make-array (1+ (length text)) :element-type 'integer)))
    (dotimes (i (length result) result) (setf (aref result i) i))))

(fn (text-boundary integer)
    ((segmenter (or null text-segmenter)) (text string) (position integer)
     &optional ((bias (member :floor :ceiling :nearest)) :nearest))
  "Clamp POSITION to an editable boundary. NIL preserves character-based editing.
BIAS chooses the lower, upper, or nearest boundary; nearest ties use the lower."
  (let ((at (max 0 (min (length text) position))))
    (unless segmenter (return-from text-boundary at))
    (let* ((boundaries (text-segmenter-boundaries segmenter text))
           (low 0)
           (high (1- (length boundaries))))
      (loop :while (< low high) :do
        (let ((middle (floor (+ low high) 2)))
          (if (< (aref boundaries middle) at)
              (setf low (1+ middle))
              ;; else
              (setf high middle))))
      (let ((right (aref boundaries low))
            (left (aref boundaries (max 0 (1- low)))))
        (if (= at right) at
            ;; else
            (ecase bias
              (:floor left)
              (:ceiling right)
              (:nearest (if (<= (- at left) (- right at)) left right))))))))

(fn (text-character-units integer) ((char character) (encoding symbol))
  "Return the UTF-8 byte or UTF-16 code-unit length of CHAR."
  (let ((code (char-code char)))
    (ecase encoding
      (:utf-8 (cond ((< code #x80) 1) ((< code #x800) 2)
                    ((< code #x10000) 3) (t 4)))
      (:utf-16 (if (< code #x10000) 1 2)))))

(fn (text-encoding-offset integer)
    ((text string) (index integer) (encoding symbol))
  "Convert a Lisp character boundary to UTF-8 bytes or UTF-16 code units."
  (assert (<= 0 index (length text)))
  (loop :for i :below index
        :sum (text-character-units (char text i) encoding)))

(fn (text-encoding-index (or null integer))
    ((text string) (offset integer) (encoding symbol))
  "Convert an encoded offset to a character boundary; reject split characters."
  (loop :with units = 0
        :for index :from 0 :to (length text)
        :when (= units offset) :return index
        :when (or (> units offset) (= index (length text))) :return nil
        :do (incf units (text-character-units (char text index) encoding))))

(fn (wrap-lines (vector string)) ((text string) (width (or null real))
                                  (measure function))
  "Wrap at spaces and newlines. MEASURE takes TEXT and a start/end range.
Preserve empty lines and allow words wider than WIDTH to overflow."
  (let ((start 0)
        (length (length text))
        (lines (make-array 0 :element-type 'string :adjustable t
                           :fill-pointer 0)))
    (loop :for end = (or (position #\Newline text :start start) length) :do
      ;; Wrap within this explicit line only when a width was supplied.
      (when width
        (loop :with previous = nil
              :with cursor = (min end (1+ start))
              :for space = (position #\Space text :start cursor :end end)
              :do
                 (cond
                   ;; The text fits: remember this break and try the next word.
                   ((<= (funcall measure text start (or space end)) width)
                    (unless space (return))
                    (setf previous space cursor (1+ space)))

                   ;; Wrap at the last fitting space, or after an oversized word.
                   ((or previous space)
                    (let ((split (or previous space)))
                      (vector-push-extend (subseq text start split) lines)
                      (setf start (1+ split)
                            previous nil
                            cursor (min end (1+ start)))))

                   ;; No break remains; keep the unbreakable text intact.
                   (t (return)))))

      ;; Preserve the final fragment, including explicit empty lines.
      (vector-push-extend (subseq text start end) lines)
      (when (= end length) (return))
      (setf start (1+ end)))
    lines))
