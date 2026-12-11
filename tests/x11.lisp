(defpackage #:%lui.tests.x11
  (:use #:cl #:lui))
(in-package #:%lui.tests.x11)

(defun translated-key (display symbol state context)
  (cffi:with-foreign-object (lui.protocols:event '(:struct lui.backend:key-event))
    (loop :for index :below
          (cffi:foreign-type-size '(:struct lui.backend:key-event))
          :do (setf (cffi:mem-aref lui.protocols:event :uint8 index) 0))
    (setf (cffi:foreign-slot-value lui.protocols:event '(:struct lui.backend:key-event)
                                   'lui.backend:type) 2
                                   (cffi:foreign-slot-value lui.protocols:event '(:struct lui.backend:key-event)
                                                            'lui.backend:display) display
                                   (cffi:foreign-slot-value lui.protocols:event '(:struct lui.backend:key-event)
                                                            'lui.backend:state) state
                                   (cffi:foreign-slot-value lui.protocols:event '(:struct lui.backend:key-event)
                                                            'lui.backend:code)
                                   (cffi:foreign-funcall "XKeysymToKeycode" :pointer display
                                                         :ulong symbol :uint))
    (lui.backend:x11-key-input lui.protocols:event context)))

(assert (= 0 (lui.backend:x11-pointer-buttons 0)))
(assert (= 1 (lui.backend:x11-pointer-buttons #x100)))
(assert (= 2 (lui.backend:x11-pointer-buttons #x400)))
(assert (= 3 (lui.backend:x11-pointer-buttons #x500)))

(let* ((display (lui.backend:open-display (cffi:null-pointer)))
       (window (lui.backend:x11-make-x-window :display display))
       (context (make-context
                 :measure (lambda (widget width)
                            (declare (ignore widget width))
                            (values 160 30)))))
  (assert (not (cffi:null-pointer-p display)))
  (unwind-protect
       (progn
         (with-frame (context 400 200)
           (glass-button "Button" :id :button))
         (setf (context-focus context) (widget-id :button context))
         (assert (eq lui.key:kb-menu
                     (lui.protocols:event-key (translated-key display #xff67 0 context))))
         (assert (lui.protocols:event-shortcut-p
                  (translated-key display #xffc7 1 context)
                  lui.key:f10 :shift t))
         (assert (eq lui.key:backward
                     (lui.protocols:event-key (translated-key display #xff09 1 context))))
         (assert (eq :activate (lui.protocols:event-kind (translated-key display 32 0 context))))
         (assert (lui.protocols:event-shortcut-p (translated-key display #x7a 4 context)
                                                 lui.key:z :primary t))
         (assert (lui.protocols:event-shortcut-p (translated-key display #x7a 5 context)
                                                 lui.key:z :primary t :shift t))
         (assert (lui.protocols:event-shortcut-p (translated-key display #x76 4 context)
                                                 lui.key:v :primary t))
         (with-frame (context 400 200)
           (glass-text-field :id :button :value "value"))
         (assert (equal " " (lui.protocols:event-value (translated-key display 32 0 context))))
         (setf (context-focus context) (widget-id nil context))
         (with-frame (context 400 200)
           (glass-text-field :id :edit :value "value"))
         (let* ((lui.protocols:box (element-box
                                    (gethash (widget-id :edit context) (context-ids context))))
                (press (lui.protocols:event-make :kind :press :x (+ (lui.protocols:box-x lui.protocols:box) 1)
                                                 :y (+ (lui.protocols:box-y lui.protocols:box) 1)))
                (predicted (pending-input-context context (list press))))
           (assert (null (widget-key (context-focus context))))
           (assert (eq :edit (widget-key (context-focus predicted))))
           (assert (eq lui.key:select-all
                       (lui.protocols:event-key (translated-key display #x41 5 predicted))))
           ;; A queued Tab follows the same focus order without mutating it.
           (assert (eq :edit
                       (widget-key (context-focus
                                    (pending-input-context
                                     context (list (lui.protocols:event-make :kind :tab))))))))
         (dolist (kind '(:default :pointer :text :not-allowed :resize-horizontal :resize-vertical))
           (assert (plusp (lui.backend:x11-cursor-for window kind))))
         (format t "X11 reverse Tab, Space, and native cursor checks passed.~%"))
    (maphash (lambda (kind cursor)
               (declare (ignore kind)) (lui.backend:free-cursor display cursor))
             (lui.backend:x11-x-window-cursors window))
    (lui.backend:close-display display)))

#+sbcl
(let ((before (sb-int:get-floating-point-modes)))
  (assert (eq :native-result
              (lui.backend:x11-call-glx
               (lambda ()
                 (assert (null (getf (sb-int:get-floating-point-modes) :traps)))
                 (sb-int:set-floating-point-modes :rounding-mode :zero)
                 :native-result))))
  (assert (equal before (sb-int:get-floating-point-modes)))
  (handler-case
      (lui.backend:x11-call-glx
       (lambda ()
         (sb-int:set-floating-point-modes :rounding-mode :zero)
         (error "test native failure")))
    (error ()))
  (assert (equal before (sb-int:get-floating-point-modes))))
