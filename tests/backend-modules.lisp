;; Run in a fresh process: built-in backends may only load shared protocols.
(load "scripts/setup.lisp")
(asdf:load-system "lui/backend")
(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "%LUI.WIDGETS"
                "LUI.TOOLKIT" "LUI.DRAW" "LUI.RETAINED"))
  (assert (null (find-package name))))

(let ((updates 0)
      (output (make-string-output-stream)))
  (let ((*standard-output* output))
    (lui.runtime:run-backend
     (lambda ()
       (incf updates)
       (assert (= 4 (lui.session:session-width lui.session:*session*)))
       (assert (= 2 (lui.session:session-height lui.session:*session*)))
       (let ((cells (lui.session:session-renderer lui.session:*session*)))
         (setf (uncursed::cell-string (aref cells 0 0)) "R")))
     :backend :terminal :width 4 :height 2 :interactive nil))
  (assert (= updates 1))
  (assert (equal (get-output-stream-string output) (format nil "R   ~%    ~%"))))
(assert (null (find-package "LUI")))
(format t "Built-in backend isolation and raw terminal drawing passed.~%")
