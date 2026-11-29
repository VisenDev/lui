;; Fresh-process checks: no UI or rendering package may leak into protocols.
(load "scripts/setup.lisp")
(asdf:load-system "lui/protocols")
(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "LUI.RETAINED"
                "LUI.DRAW" "%LUI.FONT-NATIVE"))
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

;; A minimal client may omit capability queries and still close normally.
(let* ((lui.session:*client* (lui.session:make-client))
       (session (lui.session:make-session nil)))
  (assert (lui.session:session-close-p session t)))
(let* ((lui.session:*client* nil)
       (allow-close nil)
       (session (lui.session:make-session
                 nil :on-close (lambda () allow-close))))
  (assert (not (lui.session:session-ready-p session)))
  (lui.session:update-session session 100 80
                             #'lui.session:request-session-close)
  (assert (lui.session:session-ready-p session))
  (lui.session:paint-session nil session)
  (assert (not (lui.session:session-close-p session)))
  (setf allow-close t)
  (assert (not (lui.session:session-close-p session)))
  (lui.session:paint-session nil session)
  (assert (lui.session:session-close-p session))
  (assert (not (lui.session:session-close-p session))))
(assert (handler-case
            (progn (lui.session:make-session nil :min-fps 0) nil)
          (%lui.conditions:configuration-error () t)))

(asdf:load-system "lui/immediate")
(assert (eq 'lui:event 'lui.runtime:event))
(assert (eq 'lui:register-backend 'lui.runtime:register-backend))
(assert (find :test-engine (lui:available-backends)))
(asdf:load-system "lui/retained")
(dolist (name '("%LUI.FONT-NATIVE" "LUI.TERMINAL" "%LUI.X11"
                "%LUI.WAYLAND" "%LUI.COCOA" "%LUI.WIN32"))
  (assert (null (find-package name))))
(format t "~&Protocol isolation and backend-owned loop checks passed.~%")

;; The engine supplies fonts, drawing and the update loop, without native code.
(load "examples/engine.lisp")
(let ((commands (%lui.example.engine:run-example)))
  (assert (find :fill commands :key #'first))
  (assert (= 2 (count "Launch" commands :key #'second :test #'equal))))
(assert (null (find-package "%LUI.FONT-NATIVE")))
(format t "Custom engine rendered toolkit controls without a backend module.~%")
