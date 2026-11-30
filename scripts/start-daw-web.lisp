(defpackage #:%lui.start.daw.web
  (:use #:cl))
(in-package #:%lui.start.daw.web)

(let ((session (%lui.example.daw-demo:make-session)))
  ;; The browser runner returns after mounting; keep resources until close.
  (lui:run (lambda () (%lui.example.daw-demo:draw session))
           :backend :web-ecl :title "Pocket Studio" :max-fps 30
           :on-close (lambda ()
                       (when (%lui.example.daw-demo:request-session-close session)
                         (%lui.example.daw-demo:close-session session)
                         t))))
