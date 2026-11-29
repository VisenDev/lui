(defpackage #:%lui.tests.render-support
  (:use #:cl)
  (:export #:make-test-renderer #:make-forward-renderer))
(in-package #:%lui.tests.render-support)

;; Recording callbacks are test fixtures, never part of the production protocol.
(defstruct (test-renderer (:include lui.protocols:renderer))
  polygons clip text surface backdrop-effect stipple)
(defmethod lui.protocols:renderer-polygons
    ((renderer test-renderer) paths color alpha)
  (when (test-renderer-polygons renderer)
    (funcall (test-renderer-polygons renderer) paths color alpha)))
(defmethod lui.protocols:renderer-clip ((renderer test-renderer) box)
  (when (test-renderer-clip renderer)
    (funcall (test-renderer-clip renderer) box)))
(defmethod lui.protocols:renderer-text
    ((renderer test-renderer) font text x y color)
  (if (test-renderer-text renderer)
      (funcall (test-renderer-text renderer) font text x y color)
      (call-next-method)))
(defmethod lui.protocols:renderer-surface
    ((renderer test-renderer) box radius color alpha &optional (thickness nil supplied-p))
  (if (test-renderer-surface renderer)
      (if supplied-p
          (funcall (test-renderer-surface renderer) box radius color alpha thickness)
          (funcall (test-renderer-surface renderer) box radius color alpha))
      (call-next-method)))
(defmethod lui.protocols:renderer-backdrop-effect
    ((renderer test-renderer) box radius frost)
  (when (test-renderer-backdrop-effect renderer)
    (funcall (test-renderer-backdrop-effect renderer) box radius frost)))
(defmethod lui.protocols:renderer-stipple
    ((renderer test-renderer) box border color)
  (when (test-renderer-stipple renderer)
    (funcall (test-renderer-stipple renderer) box border color) t))

(defstruct (forward-renderer (:include lui.protocols:renderer))
  target surface-p text-p clip-p backdrop-p)
(defmethod lui.protocols:renderer-polygons
    ((renderer forward-renderer) paths color alpha)
  (lui.protocols:renderer-polygons (forward-renderer-target renderer)
                                  paths color alpha))
(defmethod lui.protocols:renderer-clip ((renderer forward-renderer) box)
  (when (forward-renderer-clip-p renderer)
    (lui.protocols:renderer-clip (forward-renderer-target renderer) box)))
(defmethod lui.protocols:renderer-text
    ((renderer forward-renderer) font text x y color)
  (if (forward-renderer-text-p renderer)
      (lui.protocols:renderer-text (forward-renderer-target renderer)
                                  font text x y color)
      (call-next-method)))
(defmethod lui.protocols:renderer-surface
    ((renderer forward-renderer) box radius color alpha &optional thickness)
  (if (forward-renderer-surface-p renderer)
      (lui.protocols:renderer-surface (forward-renderer-target renderer)
                                     box radius color alpha thickness)
      (call-next-method)))
(defmethod lui.protocols:renderer-backdrop-effect
    ((renderer forward-renderer) box radius frost)
  (when (forward-renderer-backdrop-p renderer)
    (lui.protocols:renderer-backdrop-effect (forward-renderer-target renderer)
                                          box radius frost)))
