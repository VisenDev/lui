(defpackage #:%lui.start.segment.web
  (:use #:cl))
(in-package #:%lui.start.segment.web)

(lui:run (%lui.example.segment-designer:make-designer)
         :backend :web-ecl :title "Segment Studio")
