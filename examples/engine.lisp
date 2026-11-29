(defpackage #:%lui.example.engine
  (:use #:cl)
  (:export #:run-example))
(in-package #:%lui.example.engine)

(defun engine-font ()
  "Supply engine-owned metrics without native font discovery or libraries."
  (let ((operations (make-hash-table :test 'eq)))
    (setf (gethash :text-width operations)
          (lambda (font text) (declare (ignore font)) (* 8 (length text)))
          (gethash :line-height operations)
          (lambda (font) (declare (ignore font)) 16)
          (gethash :baseline operations)
          (lambda (font) (declare (ignore font)) 12)
          (gethash :font-face operations)
          (lambda (font family weight) (declare (ignore family weight)) font)
          (gethash :wrap-text operations)
          (lambda (font text width)
            (declare (ignore font width))
            (make-array 1 :element-type 'string :initial-element text)))
    (lui.font:make-font :operations operations)))

(defun engine-runner (draw &key title width height interactive)
  "Illustrate an engine-owned loop recording drawing commands for two frames."
  (declare (ignore title interactive))
  (let* ((commands (make-array 0 :element-type 'list :adjustable t
                                :fill-pointer 0))
         (renderer
          (lui.renderer:make-renderer
           :font (engine-font)
           :clip (lambda (box) (vector-push-extend (list :clip box) commands))
           :polygons (lambda (paths color alpha)
                       (vector-push-extend (list :fill paths color alpha)
                                           commands))
           :text (lambda (font text x y color)
                   (declare (ignore font))
                   (vector-push-extend (list :text text x y color) commands))))
         (session (lui.session:make-session renderer)))
    ;; A real engine supplies polled events, owns the frame clock, clears its
    ;; surface before PAINT-SESSION, and presents afterward.
    (dotimes (frame 2)
      (declare (ignore frame))
      (lui.session:update-session session (or width 320) (or height 200) draw)
      (lui.session:paint-session renderer session))
    commands))

(defun run-example ()
  "Run LUI's normal toolkit in a custom engine, returning recorded commands."
  (lui:register-backend :example-engine #'engine-runner)
  (lui:run (lambda ()
             (lui:column ()
               (lui:label "Engine-owned loop")
               (lui:button "Launch")))
           :backend :example-engine :width 320 :height 200))
