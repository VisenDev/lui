(defpackage #:%lui.tests.coalton-web
  (:use #:cl)
  (:export #:draw #:clicks #:count-value))
(in-package #:%lui.tests.coalton-web)

(defstruct probe
  (text "" :type string))

(coalton:coalton-toplevel
  (coalton:repr :native probe)
  (coalton:define-type ProbeState)
  (coalton:declare native-state ProbeState)
  (coalton:define native-state
    (coalton:lisp ProbeState () (make-probe :text "Native interop ready")))
  (coalton:declare clicks (coalton-library/cell:Cell coalton:Integer))
  (coalton:define clicks (coalton-library/cell:new 0))
  (coalton:declare draw (coalton:Unit coalton:-> coalton:Unit))
  (coalton:define (draw coalton:_)
    (lui.coalton:column "coalton" lui.coalton:options
      (coalton:fn (coalton:_)
        (lui.coalton:label "title" "Coalton browser bindings"
                           lui.coalton:options)
        (lui.coalton:label "native"
          (coalton:lisp coalton:String () (probe-text native-state))
          lui.coalton:options)
        (coalton:when
            (lui.coalton:button "increment" "Increment" lui.coalton:options)
          (coalton-library/cell:write! clicks
            (coalton-library/classes:+ 1 (coalton-library/cell:read clicks)))
          coalton:Unit)
        (lui.coalton:label "count"
          (coalton:lisp coalton:String ()
            (format nil "Count: ~D" (count-value)))
          lui.coalton:options)))))

(defun count-value ()
  "Exercise typed expressions inside ordinary Lisp application helpers."
  (coalton:coalton (coalton-library/cell:read clicks)))
