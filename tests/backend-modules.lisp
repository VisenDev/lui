;; Run in a fresh process: built-in backends may only load shared protocols.
(load "scripts/setup.lisp")
(asdf:load-system "lui/backend")
(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "%LUI.WIDGETS"
                "LUI.TOOLKIT" "LUI.DRAW" "LUI.RETAINED"))
  (assert (null (find-package name))))

(let ((updates 0)
      (output (make-string-output-stream)))
  (let ((*standard-output* output))
    (lui.protocols:backend-open
     (lambda ()
       (incf updates)
       (assert (= 4 (lui.protocols:backend-width lui.protocols:*active-backend*)))
       (assert (= 2 (lui.protocols:backend-height lui.protocols:*active-backend*)))
       (let ((cells (lui.protocols:backend-renderer lui.protocols:*active-backend*)))
         (setf (uncursed::cell-string (aref cells 0 0)) "R")))
     :backend :terminal :width 4 :height 2 :interactive nil))
  (assert (= updates 1))
  (assert (equal (get-output-stream-string output) (format nil "R   ~%    ~%"))))
(assert (null (find-package "LUI")))
(format t "Built-in backend isolation and raw terminal drawing passed.~%")
