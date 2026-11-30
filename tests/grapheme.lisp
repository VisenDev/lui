(defpackage #:%lui.tests.grapheme
  (:use #:cl)
  (:export #:run-tests))
(in-package #:%lui.tests.grapheme)

(defun key-event (key)
  (lui.protocols:event-make :kind :key :key key))

(defun check-edit (text cursor key expected next &optional anchor)
  "Exercise the real editor under an explicitly selected segmentation provider."
  (let* ((lui:*context* (lui:make-context
                         :text-segmenter (lui.grapheme:make-segmenter)))
         (state (lui:make-edit-state :cursor cursor :anchor (or anchor cursor)))
         (result (lui:edit-text text state (vector (key-event key)))))
    (assert (string= expected result))
    (assert (= next (lui:edit-state-cursor state)))
    (values result state)))

(defun test-boundaries ()
  (let* ((provider (lui.grapheme:make-segmenter))
         (accent (concatenate 'string "e" (string (code-char #x301)))))
    (dolist (cluster (list accent "👩‍👩‍👧‍👦" "🇺🇸" "👍🏽"
                           (format nil "~C~C" #\Return #\Newline)))
      (let ((text (concatenate 'string "a" cluster "z")))
        (assert (equalp (vector 0 1 (1+ (length cluster)) (length text))
                        (lui.protocols:text-segmenter-boundaries provider text)))
        (loop :for position :from 2 :below (1+ (length cluster)) :do
          (assert (= 1 (lui.protocols:text-boundary provider text position :floor)))
          (assert (= (1+ (length cluster))
                     (lui.protocols:text-boundary provider text position :ceiling))))))
    (assert (equalp #(0) (lui.protocols:text-segmenter-boundaries provider "")))
    ;; Mutation of the same string must invalidate the provider's bounded cache.
    (let ((text (copy-seq accent)))
      (assert (equalp #(0 2) (lui.protocols:text-segmenter-boundaries provider text)))
      (setf (char text 1) #\x)
      (assert (equalp #(0 1 2) (lui.protocols:text-segmenter-boundaries provider text))))))

(defun test-runtime-unicode-boundaries ()
  "Indic boundaries and editing follow the running SBCL's Unicode coverage."
  (let* ((provider (lui.grapheme:make-segmenter))
         (text "aक्षz")
         (clusters (sb-unicode:graphemes text))
         (boundaries (lui.protocols:text-segmenter-boundaries provider text))
         (offset 0))
    (assert (= (1+ (length clusters)) (length boundaries)))
    (assert (zerop (aref boundaries 0)))
    (loop :for cluster :in clusters
          :for index :from 1
          :for end = (+ offset (length cluster)) :do
      (assert (= end (aref boundaries index)))
      (check-edit text offset lui.key:right text end)
      (check-edit text end lui.key:left text offset)
      (check-edit text end lui.key:backspace
                  (concatenate 'string (subseq text 0 offset)
                               (subseq text end))
                  offset)
      (setf offset end))
    (assert (= offset (length text)))))

(defun test-editing ()
  (let* ((accent (concatenate 'string "e" (string (code-char #x301))))
         (text (concatenate 'string "a" accent "👩‍👩‍👧‍👦" "z"))
         (emoji-end (1- (length text))))
    (check-edit text 1 lui.key:right text 3)
    (check-edit text 3 lui.key:left text 1)
    (check-edit text 3 lui.key:right text emoji-end)
    (check-edit text emoji-end lui.key:backspace
                (concatenate 'string "a" accent "z") 3)
    (check-edit text 1 lui.key:delete (concatenate 'string "a👩‍👩‍👧‍👦z") 1)
    (multiple-value-bind (result state)
        (check-edit text 1 lui.key:shift-right text 3)
      (declare (ignore result))
      (assert (= 1 (lui:edit-state-anchor state))))
    ;; A selection supplied in the middle of a cluster expands before deletion.
    (check-edit text 2 lui.key:delete (concatenate 'string "a👩‍👩‍👧‍👦z") 1 3)
    (check-edit (concatenate 'string accent "x") 2 lui.key:transpose
                (concatenate 'string "x" accent) 3)
    (check-edit (concatenate 'string accent "x") 3 lui.key:transpose
                (concatenate 'string "x" accent) 3)
    (check-edit (concatenate 'string accent "x") 0 lui.key:word-right
                (concatenate 'string accent "x") 2)
    (check-edit (format nil "a~C~Cb" #\Return #\Newline) 1 lui.key:delete "ab" 1)
    (let* ((lui:*context* (lui:make-context :text-segmenter (lui.grapheme:make-segmenter)))
           (state (lui:make-edit-state :cursor 0 :anchor 0))
           (result (lui:edit-text (string (code-char #x301)) state
                     (vector (lui.protocols:event-make :kind :text :value "e")))))
      (assert (string= accent result))
      (assert (= 2 (lui:edit-state-cursor state))))
    ;; Loading the module must not opt another window in implicitly.
    (let* ((lui:*context* (lui:make-context))
           (state (lui:make-edit-state :cursor 0 :anchor 0)))
      (assert (null (lui:context-text-segmenter lui:*context*)))
      (lui:edit-text accent state (vector (key-event lui.key:right)))
      (assert (= 1 (lui:edit-state-cursor state))))))

(defun test-frame-composition ()
  "The provider must not rewrite the native composition protocol's exact ranges."
  (let* ((provider (lui.grapheme:make-segmenter))
         (context (lui:make-context :text-segmenter provider
                   :measure (lambda (widget width)
                              (declare (ignore widget width))
                              (values 60 20))))
         (value (concatenate 'string "e" (string (code-char #x301))))
         (id nil)
         (draw (lambda ()
                 (multiple-value-bind (next changed resolved)
                     (lui:text-field :id :field :value value)
                   (declare (ignore changed)) (setf value next id resolved)))))
    (lui:call-with-frame context 80 25 draw)
    (setf (lui:context-focus context) id)
    (let* ((source (lui.protocols:backend-text-input context))
           (event (lui.protocols:event-make
                   :kind :composition :id id
                   :value (lui.protocols:text-composition-make
                           :source source :phase :commit :text "a" :start 0 :end 1
                           :cursor 1 :anchor 1))))
      (lui:call-with-frame context 80 25 draw :events (vector event))
      (assert (string= (concatenate 'string "a" (string (code-char #x301))) value))
      (assert (= 1 (lui:edit-state-cursor (gethash id (lui:context-state context))))))
    (lui:call-with-frame context 80 25 draw :events (vector (key-event lui.key:right)))
    (assert (= 2 (lui:edit-state-cursor (gethash id (lui:context-state context)))))))

(defstruct (test-font (:include lui.protocols:font (size 1))))
(defmethod lui.protocols:font-text-width ((font test-font) text)
  (length text))
(defmethod lui.protocols:font-glyph-metrics ((font test-font) char previous)
  (declare (ignore char previous))
  (values 1 0))

(defun test-pointer-boundaries ()
  "Hit testing uses cluster edges even when display text is password masking."
  (let* ((provider (lui.grapheme:make-segmenter))
         (font (make-test-font))
         (text "éx"))
    (dolist (display (list text "***"))
      (loop :for (x expected) :in '((0 0) (0.6 0) (1.2 2) (1.8 2) (3 3)) :do
        (assert (= expected
                   (lui::selection-grapheme-index
                    provider font text display 0 x :character)))))
    ;; Selecting a word cannot expose a partial combining sequence.
    (assert (= 0 (lui::selection-grapheme-index
                  provider font text text 0 1.2 :word)))))

(defmethod lui.protocols:font-face ((font test-font) family weight)
  (declare (ignore family weight))
  font)
(defmethod lui.protocols:font-line-height ((font test-font)) 1)
(defmethod lui.protocols:font-baseline ((font test-font)) 1)

(defun test-cross-label-drag ()
  "The anchor remains in its original string when dragging to a shorter label."
  (let* ((renderer (lui.protocols:renderer-make :font (make-test-font)))
         (context (lui.protocols:backend-create
                   :immediate renderer
                   :text-segmenter (lui.grapheme:make-segmenter))))
    (lui:with-frame (context 100 40)
      (lui:label "abcdefé" :height 10 :width 50 :font-size 1)
      (lui:label "x́" :height 10 :width 50 :font-size 1))
    (let* ((nodes (lui::%selectable-nodes context))
           (first (aref nodes 0))
           (last (aref nodes 1))
           (area (lui::%selection-area renderer first))
           (last-area (lui::%selection-area renderer last))
           (selection (lui::start-text-selection
                       renderer context nodes
                       (+ (lui:box-x area) 6) (lui:box-y area) 1)))
      (lui::extend-text-selection renderer context selection nodes last
                                 (+ (lui:box-x last-area) 2)
                                 (lui:box-y last-area))
      (assert (= 6 (cdr (lui::selection-endpoint-position
                         (lui::text-selection-anchor selection)))))
      (assert (= 2 (cdr (lui::selection-endpoint-position
                         (lui::text-selection-focus selection))))))))

(defun run-tests ()
  (test-boundaries)
  (test-runtime-unicode-boundaries)
  (test-editing)
  (test-frame-composition)
  (test-pointer-boundaries)
  (test-cross-label-drag)
  (format t "Optional SBCL grapheme boundaries, editing, isolation and IME ranges passed.~%"))
