(defpackage #:%lui.tests.composition (:use #:cl))
(in-package #:%lui.tests.composition)

(defun composition-event (source phase text start end &optional (cursor (length text)))
  "Construct an IME update bound to its originating editor snapshot."
  (lui.protocols:event-make
   :kind :composition :id (lui.protocols:text-input-id source)
   :value (lui.protocols:text-composition-make
           :source source :phase phase :text text :start start :end end
           :cursor cursor :anchor cursor)))

(defun test-composition ()
  "Check preedit isolation, commits, cancellation and stale editor protection."
  (let* ((context (lui:make-context
                   :measure (lambda (widget width)
                              (declare (ignore widget width)) (values 200 30))))
         (value "ab")
         (changed nil)
         (field nil)
         (other nil)
         (draw (lambda ()
                 (multiple-value-setq (value changed field)
                   (lui:text-field :id :field :value value))
                 (lui:button "Other" :id :other)
                 (setf other (lui:widget-id :other)))))
    (flet ((frame (&optional (events #()))
             (lui:call-with-frame context 300 100 draw :events events)))
      (frame)
      (setf (lui:context-focus context) field)
      (let* ((source (lui.protocols:backend-text-input context))
             (state (gethash field (lui:context-state context))))
        (assert (string= "ab" (lui.protocols:text-input-text source)))
        (frame (vector (composition-event source :preedit "日本" 0 1)))
        (assert (string= "ab" value))
        (assert (not changed))
        (multiple-value-bind (display cursor anchor)
            (funcall (find-symbol "EDITOR-PRESENTATION" :lui) value state)
          (assert (string= "日本b" display))
          (assert (= 2 cursor anchor)))
        ;; Hover is not an editing action and must preserve native preedit.
        (frame (vector (lui.protocols:event-make :kind :move :x 5 :y 5)))
        (assert (string= "日本b"
                        (funcall (find-symbol "EDITOR-PRESENTATION" :lui)
                                 value state)))
        (assert (not changed))
        (frame (vector (composition-event source :cancel "" 0 1)))
        (assert (string= "ab" value))
        (assert (string= value
                        (funcall (find-symbol "EDITOR-PRESENTATION" :lui)
                                 value state)))
        (frame (vector (composition-event source :commit "日本" 0 1)))
        (assert (string= "日本b" value))
        (assert changed)
        ;; A repeated commit from the old document must not insert twice.
        (frame (vector (composition-event source :commit "日本" 0 1)))
        (assert (string= "日本b" value)))
      (let ((source (lui.protocols:backend-text-input context)))
        (setf (lui:context-focus context) other)
        (frame (vector (composition-event source :commit "WRONG" 0 1)))
        (assert (string= "日本b" value))
        (assert (null (lui.protocols:backend-text-input context)))
        (setf (lui:context-focus context) field)
        (frame (vector (composition-event source :commit "STALE" 0 1)))
        (assert (string= "日本b" value)))
      ;; Returning to the same field does not revive its former IME lifetime.
      (let ((source (lui.protocols:backend-text-input context)))
        (frame (vector (composition-event source :preedit "仮" 0 1)))
        (frame (vector (lui.protocols:event-make :kind :tab)
                       (lui.protocols:event-make :kind :tab)
                       (composition-event source :commit "STALE" 0 1)))
        (assert (equal field (lui:context-focus context)))
        (assert (string= "日本b" value))
        (assert (not changed))
        (assert (not (eq (lui.protocols:text-input-token source)
                         (lui.protocols:text-input-token
                          (lui.protocols:backend-text-input context)))))
        (assert (string= value
                        (funcall (find-symbol "EDITOR-PRESENTATION" :lui)
                                 value (gethash field
                                                (lui:context-state context))))))
      ;; A commit received before Tab must survive the later focus change.
      (let ((source (lui.protocols:backend-text-input context)))
        (frame (vector (composition-event source :commit "語" 0 1)
                       (lui.protocols:event-make :kind :tab)))
        (assert (string= "語本b" value))
        (assert (equal other (lui:context-focus context)))))))

(test-composition)
(let ((text "aλ😀z"))
  (loop :for index :from 0 :to (length text) :do
    (dolist (encoding '(:utf-8 :utf-16))
      (assert (= index (lui.protocols:text-encoding-index text
                         (lui.protocols:text-encoding-offset text index encoding)
                         encoding)))))
  (assert (null (lui.protocols:text-encoding-index text 2 :utf-8)))
  (assert (null (lui.protocols:text-encoding-index text 3 :utf-16)))
  (assert (null (lui.protocols:text-encoding-index text -1 :utf-8)))
  (assert (null (lui.protocols:text-encoding-index text 100 :utf-8))))
(format t "IME preedit/model isolation, commits and stale-target rejection passed.~%")
