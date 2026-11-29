(defpackage #:%lui.tests.host (:use #:cl))
(in-package #:%lui.tests.host)

(defmethod lui.protocols:backend-run
    ((name (eql :terminal)) draw &key title width height interactive)
  (declare (ignore width height interactive))
  (assert (equal title "Auto backend"))
  (funcall draw))
(let ((lui.protocols:*backend-names* '(:terminal))
      (lui.protocols:*backend* nil)
      (lui.protocols:%*default-backend-function*
        #'lui.backend:host-preferred-backend))
  (assert (equalp #(:terminal) (lui.protocols:backend-names)))
  (assert (eq :terminal (lui.backend:host-preferred-backend)))
  (assert (eq :drawn (lui:run (lambda () :drawn) :title "Auto backend"))))
(format t "Automatic host backend dispatch passed.~%")
