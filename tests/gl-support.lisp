(defpackage #:%lui.tests.gl
  (:use #:cl #:lui #:lui.protocols #:lui.backend))
(in-package #:%lui.tests.gl)

(defun frame-pixels ()
  (let* ((count (* 720 520 4))
         (pixels (make-array count :element-type '(unsigned-byte 8))))
    (cffi:with-pointer-to-vector-data (data pixels)
      (cffi:foreign-funcall "glReadPixels"
                            :int 0 :int 0 :int 720 :int 520
                            :uint #x1908 :uint #x1401 :pointer data :void))
    pixels))

(defun call-with-test-buffers (draw)
  ;; Four identical single-sample targets: three retained back buffers and an
  ;; independent full-redraw oracle. No compositor or driver age is assumed.
  (cffi:with-foreign-objects ((frames :uint 4) (colors :uint 4) (old :int))
    (cffi:foreign-funcall "glGetIntegerv" :uint #x8ca6 :pointer old :void)
    (cffi:foreign-funcall "glGenFramebuffers" :int 4 :pointer frames :void)
    (cffi:foreign-funcall "glGenRenderbuffers" :int 4 :pointer colors :void)
    (unwind-protect
         (progn
           (dotimes (i 4)
             (cffi:foreign-funcall "glBindFramebuffer" :uint #x8d40
                                   :uint (cffi:mem-aref frames :uint i) :void)
             (cffi:foreign-funcall "glBindRenderbuffer" :uint #x8d41
                                   :uint (cffi:mem-aref colors :uint i) :void)
             (cffi:foreign-funcall "glRenderbufferStorage" :uint #x8d41
                                   :uint #x8058 :int 720 :int 520 :void)
             (cffi:foreign-funcall "glFramebufferRenderbuffer" :uint #x8d40
                                   :uint #x8ce0 :uint #x8d41
                                   :uint (cffi:mem-aref colors :uint i) :void)
             (assert (= #x8cd5 (cffi:foreign-funcall
                                "glCheckFramebufferStatus" :uint #x8d40 :uint))))
           (funcall draw (lambda (i)
                           (cffi:foreign-funcall "glBindFramebuffer"
                                                 :uint #x8d40 :uint (cffi:mem-aref frames :uint i)
                                                 :void))))
      (cffi:foreign-funcall "glBindFramebuffer" :uint #x8d40
                            :uint (cffi:mem-ref old :int) :void)
      (cffi:foreign-funcall "glDeleteFramebuffers" :int 4 :pointer frames :void)
      (cffi:foreign-funcall "glDeleteRenderbuffers" :int 4 :pointer colors :void))))

