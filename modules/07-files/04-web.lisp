(in-package #:lui.files)

#-lui-ecl-host
(ffi:clines "extern double files_web_operation(int, double, const char *);"
            "extern cl_object files_web_text(void);"
            "extern int files_web_rename(const char *, const char *);")

(fn (file-operation double-float) ((code integer) &optional ((value real) 0) ((text string) ""))
  "Invoke the optional browser file bridge."
  #+lui-ecl-host (declare (ignore code value text))
  #+lui-ecl-host
  (error 'file-service-error :operation :browser-file
         :format-control "Browser file operation on the build host.")
  #-lui-ecl-host
  (ffi:c-inline (code value text) (:int :double :cstring) :double
                "files_web_operation(#0, #1, #2)" :one-liner t))

(fn (file-result string) ()
  "Copy the browser's file result into an independent Lisp string."
  #+lui-ecl-host
  (error 'file-service-error :operation :browser-file
         :format-control "Browser file operation on the build host.")
  #-lui-ecl-host
  (ffi:c-inline () () :object "files_web_text()" :one-liner t))

(fn (replace-file (values)) ((source (or pathname string)) (target (or pathname string)))
  "Atomically replace a virtual file after its temporary output is complete."
  (declare (values))
  #+lui-ecl-host (declare (ignore source target))
  #+lui-ecl-host
  (error 'file-service-error :operation :browser-file
         :format-control "Browser file operation on the build host.")
  #-lui-ecl-host
  (when (minusp (ffi:c-inline ((namestring source) (namestring target)) (:cstring :cstring) :int
                              "files_web_rename(#0, #1)" :one-liner t))
    (error 'file-service-error :operation :browser-file
           :format-control "~A" :format-arguments (list (file-result))))
  (values))

(defstruct file-state
  "One pending browser file choice; callbacks are released before delivery."
  (receive nil :type (or null function)))

(defvar *file-state* (make-file-state) "Browser file-dialog lifetime state.")

(fn (request-file (values))
    ((open-p boolean) (title string) (default (or pathname string)) (type string) (receive function))
  "Select one file and call RECEIVE with its pathname, or NIL on cancellation.
OPEN-P selects an existing file; NIL selects a save destination. TITLE labels
the dialog, DEFAULT suggests a pathname, and TYPE is an extension without a dot.
Native callbacks run before return. Browser callbacks run from POLL-FILES;
request another frame while it returns true. One browser picker may be pending.
Browser uploads are limited to 8 MiB and use sanitized filenames in virtual storage.
Browser saves select a virtual path; write it and call PUBLISH-FILE to download.
User code owns overwrite/unsaved-change decisions and the actual file contents."
  (declare (ignore title))
  (when (file-state-receive *file-state*)
    (error 'file-service-error :operation :request-file
           :format-control "A file picker is already open."))
  (let ((path (namestring (make-pathname :type type :defaults default))))
    (setf (file-state-receive *file-state*) receive)
    (handler-case
        (when (minusp (file-operation 4 (if open-p 1 0) path))
          (error 'file-service-error :operation :request-file
                 :format-control "~A" :format-arguments (list (file-result))))
      (error (condition)
        (setf (file-state-receive *file-state*) nil)
        (error condition))))
  (values))

(fn (poll-files boolean) ()
  "Deliver browser file choices on the calling UI thread and return whether a choice is pending.
Native providers return NIL. A callback may request another file after completion."
  (when (file-state-receive *file-state*)
    (let ((status (round (file-operation 5))))
      (unless (zerop status)
        (let ((receive (shiftf (file-state-receive *file-state*) nil)))
          (case status
            (1 (funcall receive (pathname (file-result))))
            (2 (funcall receive nil))
            (otherwise
             (let ((message (file-result)))
               (funcall receive nil)
               (error 'file-service-error :operation :poll-files
                      :format-control "~A" :format-arguments (list message)))))))))
  (not (null (file-state-receive *file-state*))))

(fn (publish-file (values)) ((path (or pathname string)))
  "Publish a completed file. Native writes already reside at PATH; this is a no-op.
Browser providers offer a download. Download handoff does not confirm the user
kept the file, and browser virtual files do not survive page reloads."
  (when (minusp (file-operation 6 0 (namestring path)))
    (error 'file-service-error :operation :browser-file
           :format-control "~A" :format-arguments (list (file-result))))
  (values))
