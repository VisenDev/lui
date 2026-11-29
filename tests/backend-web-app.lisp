(defpackage #:%lui.tests.backend-web-app
  (:use #:cl))
(in-package #:%lui.tests.backend-web-app)

(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "LUI.DRAW"
                "LUI.RETAINED" "LUI.TOOLKIT"))
  (assert (null (find-package name))))

(lui.runtime:run-backend
 (lambda ()
   (let* ((session lui.session:*session*)
          (renderer (lui.session:session-renderer session)))
     (lui.renderer:shape renderer
                         (lui.geometry:make-box :width 80 :height 40)
                         0 "#ff0000" 1)
     (loop :for event :across (lui.session:session-events session)
           :do (setf (jscl/ffi:oget #j:window "rawLastEvent")
                     (jscl/ffi:jsstring
                      (symbol-name (lui.runtime:event-kind event)))
                    (jscl/ffi:oget #j:window "rawModifiers")
                    (lui.runtime:event-modifiers event)))
     (setf (jscl/ffi:oget #j:window "rawReady") #j:true)))
 :backend :web :width 160 :height 100)
