;; Fresh-process protocol isolation and generic extension tests.
(load "scripts/setup.lisp")
(asdf:load-system "lui/protocols")
(dolist (name '("LUI" "LUI.TOOLKIT" "LUI.BACKEND" "LUI.RETAINED" "LUI.FONT" "ZPB-TTF"))
  (assert (null (find-package name))))

;; Key symbols remain isolated from CL and are not protocol reexports.
(assert (member (find-package :cl) (package-use-list :lui.key)))
(dolist (key '(lui.key:quote lui.key:equal lui.key:t lui.key:space lui.key:delete))
  (assert (eq key (symbol-value key)))
  (assert (not (eq key (find-symbol (symbol-name key) :cl)))))
(assert (eq #\t (lui.key:key->char lui.key:t)))
(assert (eq lui.key:space (lui.key:char->key #\Space)))
(assert (null (find-symbol "KEY-ENTER" :lui.protocols)))
(assert (null (find-symbol "*FONT-PATH*" :lui.protocols)))

(defvar *updates* 0)
(defvar *closed* nil)
(defmethod lui.protocols:backend-run
    ((name (eql :test-engine)) draw &key title width height interactive)
  (assert (equal title "Engine"))
  (assert (= width 320))
  (assert (= height 200))
  (assert interactive)
  (unwind-protect (progn (funcall draw) (funcall draw) :done)
    (setf *closed* t)))
(assert (eq :done (lui.protocols:backend-open
                   (lambda () (incf *updates*)) :backend :test-engine :title "Engine" :width 320 :height 200)))
(assert (= *updates* 2))
(assert *closed*)
(setf *closed* nil)
(handler-case
    (lui.protocols:backend-open (lambda () (error "Application failed"))
                                :backend :test-engine :title "Engine" :width 320 :height 200)
  (simple-error () nil))
(assert *closed*)

(let* ((allow-close nil)
       (backend (lui.protocols:backend-create :raw nil :on-close (lambda () allow-close))))
  (lui.protocols:backend-update backend 100 80
                                (lambda () (lui.protocols:backend-request-close backend)))
  (lui.protocols:backend-draw backend nil)
  (assert (not (lui.protocols:backend-close-p backend)))
  (setf allow-close t)
  (assert (not (lui.protocols:backend-close-p backend)))
  (lui.protocols:backend-draw backend nil)
  (assert (lui.protocols:backend-close-p backend))
  (assert (not (lui.protocols:backend-close-p backend))))
(assert (handler-case
            (progn (lui.protocols:backend-create :raw nil :min-fps 0) nil)
          (lui.protocols:configuration-error () t)))

(asdf:load-system "lui/immediate")
(asdf:load-system "lui/retained")
;; Custom loops may never create shared backend state; RUN still validates rates.
(assert (handler-case
            (progn (lui:run (lambda () (error "Must not run"))
                            :backend :test-engine :min-fps 0) nil)
          (lui.protocols:configuration-error () t)))
(assert (null (find-package "LUI.BACKEND")))
;; Contexts share the same state and deadline implementation as raw backends.
(let* ((context (lui:make-context :min-fps 2 :max-fps 100))
       (lui:*context* context))
  (setf (lui.protocols:backend-time context) 10)
  (lui:request-frame 0.05)
  (assert (< (abs (- (lui.protocols:backend-wait context nil 10) 0.05)) 0.00001))
  (lui:set-frame-rate-limit 50)
  (assert (= 50 (lui.protocols:backend-max-fps context)))
  (lui:request-close)
  (assert (lui.protocols:backend-close-p context)))
;; Readiness means a completed frame, including direct WITH-FRAME users.
(let ((context (lui:make-context)))
  (assert (not (lui.protocols:backend-ready-p context)))
  (lui:call-with-frame context 20 10
                       (lambda () (assert (not (lui.protocols:backend-ready-p context)))))
  (assert (lui.protocols:backend-ready-p context))
  (handler-case
      (lui:call-with-frame context 20 10 (lambda () (error "Aborted frame")))
    (simple-error () nil))
  (assert (not (lui.protocols:backend-ready-p context))))
(assert (not (fboundp 'lui:%paint-frame)))
(asdf:load-system "lui/graphics")
(load "examples/engine.lisp")
(let ((commands (%lui.example.engine:run-example)))
  (assert (find :fill commands :key #'first))
  (assert (= 2 (count "Launch" commands :key #'second :test #'equal))))
(assert (null (find-package "LUI.BACKEND")))
(format t "Protocol isolation, shared lifecycle and generic engine rendering passed.~%")
