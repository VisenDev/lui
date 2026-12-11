(defpackage #:%lui.example.daw-midi
  (:use #:cl)
  (:export #:input #:list-inputs #:open-input #:close-input #:poll-input
           #:midi-error))
(in-package #:%lui.example.daw-midi)

(define-condition midi-error (simple-error)
  ()
  (:documentation "MIDI recording is available in the native DAW only."))

(defstruct input)

(defun list-inputs ()
  "The browser edition does not request access to MIDI hardware."
  (make-array 0 :element-type 'string))

(defun open-input (port)
  "Reject unsupported MIDI recording instead of pretending to record."
  (declare (ignore port))
  (error 'midi-error :format-control "MIDI recording requires the native app."))

(defun close-input (input)
  (declare (ignore input))
  (values))

(defun poll-input (input seconds receive)
  (declare (ignore input seconds receive))
  (values))
