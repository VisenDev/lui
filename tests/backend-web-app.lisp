(defpackage #:%lui.tests.backend-web-app
  (:use #:cl))
(in-package #:%lui.tests.backend-web-app)

(dolist (name '("LUI" "%LUI.FRAME" "%LUI.LAYOUT" "LUI.DRAW"
                "LUI.RETAINED" "LUI.TOOLKIT" "LUI.FONT" "ZPB-TTF"))
  (assert (null (find-package name))))

;; Wrapping must snapshot mutable strings just like measurement does.
(let ((font (lui.protocols:font-open))
      (text (copy-seq "one two")))
  (unwind-protect
       (let ((first (lui.protocols:font-wrap-text font text nil)))
         (replace text "six ten")
         (assert (equalp #("six ten")
                         (lui.protocols:font-wrap-text font text nil)))
         (assert (equalp #("one two") first))
         (assert (eq first (lui.protocols:font-wrap-text font "one two" nil)))
         (replace text "one two")
         (assert (eq first (lui.protocols:font-wrap-text font text nil))))
    (lui.protocols:font-close font)))

(lui.protocols:backend-open
 (lambda ()
   (let* ((session lui.protocols:*active-backend*)
          (renderer (lui.protocols:backend-renderer session)))
     (lui.protocols:renderer-shape renderer
                         (lui.protocols:box-make :width 80 :height 40)
                         0 "#ff0000" 1)
     (loop :for event :across (lui.protocols:backend-input-events session)
           :do (setf (lui.backend:ecl-oget #j:window "rawLastEvent")
                     (lui.backend:ecl-jsstring
                      (symbol-name (lui.protocols:event-kind event)))
                    (lui.backend:ecl-oget #j:window "rawModifiers")
                    (lui.protocols:event-modifiers event)))
     (setf (lui.backend:ecl-oget #j:window "rawReady") #j:true)))
 :backend :web-ecl :width 160 :height 100)
