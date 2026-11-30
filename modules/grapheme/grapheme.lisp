(in-package #:lui.grapheme)

(defstruct (segmenter (:include text-segmenter))
  "Opt-in SBCL Unicode grapheme segmentation with a bounded last-string cache.
Pass a fresh instance as LUI:RUN's :TEXT-SEGMENTER or MAKE-CONTEXT's option.
Unicode coverage follows the running SBCL version. Loading this module does
not change existing or future windows. Do not share an instance across threads."
  (text nil :type (or null string))
  (boundaries (make-array 1 :element-type 'integer :initial-element 0)
              :type (vector integer)))

(defmethod text-segmenter-boundaries ((segmenter segmenter) text)
  "Return read-only character offsets using SBCL's maintained grapheme algorithm."
  (unless (and (segmenter-text segmenter)
               (string= text (segmenter-text segmenter)))
    ;; SBCL 2.6.10's grapheme iterator assumes a nonempty input string.
    (let* ((clusters (when (plusp (length text)) (sb-unicode:graphemes text)))
           (boundaries (make-array (1+ (length clusters))
                                   :element-type 'integer :initial-element 0))
           (offset 0))
      (loop :for cluster :in clusters :for index :from 1 :do
        (incf offset (length cluster))
        (setf (aref boundaries index) offset))
      (setf (segmenter-text segmenter) (copy-seq text)
            (segmenter-boundaries segmenter) boundaries)))
  (segmenter-boundaries segmenter))
