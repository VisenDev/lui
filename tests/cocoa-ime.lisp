(in-package #:%lui.tests.cocoa)

(defun test-cocoa-ime ()
  "Exercise the NSTextInputClient range ABI and model/preedit translation."
  (let* ((source (text-input-make :id :editor :token (gensym) :text "a😀b"
                                  :cursor 1 :anchor 2))
         (lui.backend:*cocoa-app* (lui.backend:cocoa-make-cocoa-app)))
    (setf (lui.backend::cocoa-app-ime-source lui.backend:*cocoa-app*) source)
    (lui.backend::cocoa-ime-update :preedit "日😀本" #x7fffffffffffffff 0 1 2)
    (assert (string= "a😀b" (text-input-text source)))
    (assert (string= "a日😀本b" (lui.backend::cocoa-ime-display)))
    ;; NSRange is returned in two registers, unlike the 32-byte NSRect ABI.
    (let ((range (sb-alien:alien-funcall
                  (sb-alien:alien-callable-function
                   'lui.backend::cocoa-ime-mark-range)
                  (sb-sys:int-sap 0) (sb-sys:int-sap 0))))
      (assert (= 1 (sb-alien:slot range 'lui.backend::location)))
      (assert (= 4 (sb-alien:slot range 'length))))
    (let ((range (sb-alien:alien-funcall
                  (sb-alien:alien-callable-function
                   'lui.backend::cocoa-ime-selection)
                  (sb-sys:int-sap 0) (sb-sys:int-sap 0))))
      (assert (= 2 (sb-alien:slot range 'lui.backend::location)))
      (assert (= 2 (sb-alien:slot range 'length))))
    ;; Replacing part of marked text preserves its remaining prefix/suffix.
    (lui.backend::cocoa-ime-update :preedit "語" 2 2 1 0)
    (assert (string= "a日語本b" (lui.backend::cocoa-ime-display)))
    (let ((update (lui.backend::cocoa-app-ime-marked lui.backend:*cocoa-app*)))
      (assert (= 1 (text-composition-start update)))
      (assert (= 2 (text-composition-end update)))
      (assert (= 2 (text-composition-cursor update))))
    (lui.backend::cocoa-ime-update :commit "日本" #x7fffffffffffffff 0 2 0)
    (assert (null (lui.backend::cocoa-app-ime-marked lui.backend:*cocoa-app*)))
    (assert (string= "a日本b" (text-input-text
                              (lui.backend::cocoa-app-ime-source
                               lui.backend:*cocoa-app*))))
    (lui.backend::cocoa-ime-update :preedit "" #x7fffffffffffffff 0 0 0)
    (assert (eq :cancel (text-composition-phase
                        (event-value (first (lui.backend::cocoa-app-ime-events
                                             lui.backend:*cocoa-app*))))))
    (let ((modes (sb-int:get-floating-point-modes)))
      (assert (eq :fallback (catch 'escape
                              (lui.backend::cocoa-ime-call
                               (lambda () (throw 'escape :escaped)) :fallback))))
      (assert (equal modes (sb-int:get-floating-point-modes))))
    (assert (eq :fallback (lui.backend::cocoa-ime-call
                          (lambda () (error "IME callback test")) :fallback)))
    (assert (typep (lui.backend:cocoa-app-error lui.backend:*cocoa-app*) 'error))))

(let ((lui.backend:*cocoa-app* (lui.backend:cocoa-make-cocoa-app)))
  (sb-alien:with-alien ((range lui.backend::cocoa-range))
    (setf (sb-alien:slot range 'lui.backend::location) 0
          (sb-alien:slot range 'length) 0)
    (let ((rect (sb-alien:alien-funcall
                 (sb-alien:alien-callable-function 'lui.backend::cocoa-ime-first-rect)
                 (sb-sys:int-sap 0) (sb-sys:int-sap 0) range
                 (sb-alien:sap-alien (sb-sys:int-sap 0)
                                     (* lui.backend::cocoa-range)))))
      (assert (equal '(0.0d0 0.0d0 0.0d0 0.0d0) (rect-values rect))))))

(defun test-cocoa-ime-batched-partial-commit ()
  "Partial commits preserve the predicted selection for later queued edits."
  (dolist (case '(("abcd" "X" 1 1 1 0 "aXcd" 2 2 "aXYcd")
                  ("a😀cd" "語😀" 1 2 1 2 "a語😀cd" 2 3 "a語Ycd")))
    (destructuring-bind
        (marked inserted location count cursor selection-length
         committed at anchor expected)
        case
      (let* ((source (text-input-make :id :editor :token (gensym)))
             (state (make-edit-state))
             (lui.backend:*cocoa-app* (lui.backend:cocoa-make-cocoa-app)))
        (setf (lui::edit-state-input-token state) (text-input-token source)
              (lui.backend::cocoa-app-ime-source lui.backend:*cocoa-app*) source)
        (lui.backend::cocoa-ime-update
         :preedit marked #x7fffffffffffffff 0 0 0)
        (lui.backend::cocoa-ime-update
         :commit inserted location count cursor selection-length)
        (let ((predicted (lui.backend::cocoa-app-ime-source
                          lui.backend:*cocoa-app*)))
          (assert (string= committed (text-input-text predicted)))
          (assert (= at (text-input-cursor predicted)))
          (assert (= anchor (text-input-anchor predicted))))
        ;; Queue another commit before the editor consumes any of the events.
        (lui.backend::cocoa-ime-update :commit "Y" #x7fffffffffffffff 0 1 0)
        (let* ((events (coerce (reverse (lui.backend::cocoa-app-ime-events
                                        lui.backend:*cocoa-app*)) 'vector))
               (result (edit-text "" state events))
               (predicted (lui.backend::cocoa-app-ime-source
                           lui.backend:*cocoa-app*)))
          (assert (string= expected result))
          (assert (string= result (text-input-text predicted)))
          (assert (= (1+ at) (edit-state-cursor state)
                     (text-input-cursor predicted)))
          (assert (= (edit-state-anchor state)
                     (text-input-anchor predicted))))))))

(test-cocoa-ime)
(test-cocoa-ime-batched-partial-commit)
(format t "Cocoa IME UTF-16 ranges, marked replacements and callback safety passed.~%")
