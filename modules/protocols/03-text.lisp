(in-package #:lui.protocols)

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
