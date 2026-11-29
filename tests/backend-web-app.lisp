(defpackage #:%lui.tests.backend-web-app
  (:use #:cl))
(in-package #:%lui.tests.backend-web-app)

(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "LUI.DRAW"
                "LUI.RETAINED" "LUI.TOOLKIT"))
  (assert (null (find-package name))))

(lui.protocols:backend-open
 (lambda ()
   (let* ((session lui.protocols:*active-backend*)
          (renderer (lui.protocols:backend-renderer session)))
     (lui.protocols:renderer-shape renderer
                         (lui.protocols:box-make :width 80 :height 40)
                         0 "#ff0000" 1)
     (loop :for event :across (lui.protocols:backend-input-events session)
           :do (setf (jscl/ffi:oget #j:window "rawLastEvent")
                     (jscl/ffi:jsstring
                      (symbol-name (lui.protocols:event-kind event)))
                    (jscl/ffi:oget #j:window "rawModifiers")
                    (lui.protocols:event-modifiers event)))
     (setf (jscl/ffi:oget #j:window "rawReady") #j:true)))
 :backend :web :width 160 :height 100)
