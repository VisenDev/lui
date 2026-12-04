(in-package #:cl-user)
(lui:run (lambda () (%lui.tests.coalton-web:draw coalton:Unit))
         :backend :web-ecl :title "Coalton browser bindings" :width 640 :height 480)
