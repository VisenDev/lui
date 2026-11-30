(defpackage #:%lui.example.daw-web
  (:use #:cl)
  (:export #:operation #:result-text #:queue-samples))
(in-package #:%lui.example.daw-web)

#-lui-ecl-host
(ffi:clines "extern double daw_web_operation(int, double, const char *);"
            "extern cl_object daw_web_text(void);"
            "extern int daw_web_queue(int, cl_object);")

(defun operation (code &optional (value 0) (text ""))
  "Call this demo's browser adapter; no LUI implementation APIs are used."
  #+lui-ecl-host (declare (ignore code value text))
  #+lui-ecl-host (error "Browser operation on the build host.")
  #-lui-ecl-host
  (ffi:c-inline (code value text) (:int :double :cstring) :double
                "daw_web_operation(#0, #1, #2)" :one-liner t))

(defun result-text ()
  "Copy the browser file picker result or error message into Lisp."
  #+lui-ecl-host (error "Browser operation on the build host.")
  #-lui-ecl-host
  (ffi:c-inline () () :object "daw_web_text()" :one-liner t))

(defun queue-samples (device samples)
  "Transfer one mono float block to Web Audio through the demo's C adapter."
  #+lui-ecl-host (declare (ignore device samples))
  #+lui-ecl-host (error "Browser operation on the build host.")
  #-lui-ecl-host
  (ffi:c-inline (device samples) (:int :object) :int
                "daw_web_queue(#0, #1)" :one-liner t))
