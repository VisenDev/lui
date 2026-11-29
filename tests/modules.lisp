;; Fresh-process checks: no UI or rendering package may leak into protocols.
(load "scripts/setup.lisp")
(asdf:load-system "lui/protocols")
(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "LUI.RETAINED"
                "LUI.DRAW" "LUI.FONT"))
  (assert (null (find-package name))))

(let ((updates 0)
      (closed nil))
  (lui.runtime:register-backend
   :test-engine
   (lambda (draw &key title width height interactive)
     (assert (equal title "Engine"))
     (assert (= width 320))
     (assert (= height 200))
     (assert interactive)
     (unwind-protect
          (progn (funcall draw) (funcall draw) :done)
       (setf closed t))))
  (assert (eq :done
              (lui.runtime:run-backend
               (lambda () (incf updates)) :backend :test-engine
               :title "Engine" :width 320 :height 200)))
  (assert (= updates 2))
  (assert closed)
  ;; The backend remains responsible for unwinding when application code fails.
  (setf closed nil)
  (handler-case
      (lui.runtime:run-backend
       (lambda () (error "Application failed")) :backend :test-engine
       :title "Engine" :width 320 :height 200)
    (simple-error () nil))
  (assert closed))

(asdf:load-system "lui/immediate")
(assert (eq 'lui:event 'lui.runtime:event))
(assert (eq 'lui:register-backend 'lui.runtime:register-backend))
(assert (find :test-engine (lui:available-backends)))
(asdf:load-system "lui/retained")
(dolist (name '("LUI.DRAW" "LUI.FONT" "LUI.TERMINAL" "%LUI.X11"
                "%LUI.WAYLAND" "%LUI.COCOA" "%LUI.WIN32"))
  (assert (null (find-package name))))
(format t "~&Protocol isolation and backend-owned loop checks passed.~%")
