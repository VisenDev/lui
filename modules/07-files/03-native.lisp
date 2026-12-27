(in-package #:lui.files)

(fn (apple-string string) ((text string))
  "Quote literal AppleScript text without interpreting paths as code."
  (with-output-to-string (stream)
    (write-char #\" stream)
    (loop :for char :across text
          :do (when (find char '(#\\ #\")) (write-char #\\ stream))
          (write-char char stream))
    (write-char #\" stream)))

(fn (macos-script string) ((open-p boolean) (title string) (default pathname) (type string))
  "Build a native picker script, handling user cancellation separately."
  (let ((directory (uiop:pathname-directory-pathname default)))
    (format nil
            "try~%activate~%set chosen to choose ~A with prompt ~A~A~A~%~
             return POSIX path of chosen~%on error number -128~%~
             return \"\"~%end try"
            (if open-p "file" "file name") (apple-string title)
            (if open-p
                (format nil " of type {~A}" (apple-string type))
                ;; else
                (format nil " default name ~A" (apple-string (file-namestring default))))
            (if (probe-file directory)
                (format nil " default location (POSIX file ~A)"
                        (apple-string (namestring directory)))
                ;; else
                ""))))

(fn (macos-picker (or null pathname)) ((open-p boolean) (title string) (default pathname) (type string))
  "Run the system picker outside LUI's Cocoa application and event loop."
  (let* ((output (uiop:run-program
                  (list "/usr/bin/osascript" "-e" (macos-script open-p title default type))
                  :output :string :error-output :string :external-format :utf-8))
         ;; Remove only osascript's final newline, preserving filename spaces.
         (path (if (and (plusp (length output))
                        (char= #\Newline (char output (1- (length output)))))
                   (subseq output 0 (1- (length output)))
                   output)))
    (unless (zerop (length path)) (uiop:parse-native-namestring path))))

(fn (native-picker (or null pathname)) ((open-p boolean) (title string) (default pathname) (type string))
  "Choose a single file using the platform's native dialog provider."
  (if (member :darwin *features*)
      (macos-picker open-p title default type)
      ;; else
      (multiple-value-bind (path accepted-p)
          (funcall (if open-p #'org.shirakumo.file-select:existing
                       #'org.shirakumo.file-select:new)
                   :title title :default default :filter type)
        (when accepted-p (pathname path)))))

(defvar *picker* #'native-picker
  "File dialog provider, dynamically replaceable for headless example tests.")

(fn (choose-file (or null pathname)) ((open-p boolean) (title string) (default pathname) (type string))
  "Return a selected pathname or NIL on cancellation; report picker errors."
  (handler-case
      (let ((path (funcall *picker* open-p title default type)))
        (when path
          (if (or open-p (pathname-type path)) path
              (make-pathname :type type :defaults path))))
    (error (condition)
      (error 'file-service-error :operation :request-file :format-control "File dialog failed: ~A"
             :format-arguments (list condition)))))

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
  (funcall receive (choose-file open-p title (pathname default) type))
  (values))

(fn (poll-files boolean) ()
  "Return NIL: native dialogs complete synchronously and have no pending work."
  nil)

(fn (publish-file (values)) ((path (or pathname string)))
  "Publish a completed file. Native writes already reside at PATH; this is a no-op.
Browser providers offer a download. Download handoff does not confirm the user
kept the file, and browser virtual files do not survive page reloads."
  (declare (ignore path) (values))
  (values))

(fn (replace-file (values)) ((source (or pathname string)) (target (or pathname string)))
  "Replace TARGET with completed SOURCE on the same filesystem.
Native replacement uses the platform rename operation; browser replacement
uses its virtual filesystem. SOURCE disappears on success."
  (declare (values))
  (uiop:rename-file-overwriting-target source target)
  (values))
