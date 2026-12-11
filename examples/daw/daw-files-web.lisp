(defpackage #:%lui.example.daw-files
  (:use #:cl)
  (:export #:request-file #:poll-files #:publish-file))
(in-package #:%lui.example.daw-files)

(defvar *receive* nil "One pending browser picker callback, released on completion.")

(defun request-file (open-p title default type receive)
  "Open an upload picker or choose a virtual path for a browser download."
  (declare (ignore title))
  (when *receive* (error "A file picker is already open."))
  (setf *receive* receive)
  (when (minusp (%lui.example.daw-web:operation
                 4 (if open-p 1 0)
                 (namestring (make-pathname :type type :defaults default))))
    (setf *receive* nil)
    (error "~A" (%lui.example.daw-web:result-text)))
  (values))

(defun poll-files ()
  "Deliver completed file choices on the UI thread, retaining cancellation."
  (when *receive*
    (let ((status (round (%lui.example.daw-web:operation 5))))
      (unless (zerop status)
        (let ((receive (shiftf *receive* nil)))
          (case status
            (1 (funcall receive (pathname (%lui.example.daw-web:result-text))))
            (2 (funcall receive nil))
            (otherwise (funcall receive nil)
                       (error "~A" (%lui.example.daw-web:result-text))))))))
  (not (null *receive*)))

(defun publish-file (path)
  "Offer the completed virtual file as a download; retain the virtual copy."
  (when (minusp (%lui.example.daw-web:operation 6 0 (namestring path)))
    (error "~A" (%lui.example.daw-web:result-text)))
  (values))
