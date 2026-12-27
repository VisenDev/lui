;; Exercise browser callback lifetime without a browser or native file-select.
(load "scripts/setup.lisp")
(asdf:load-system "lui/protocols")
(pushnew :lui-ecl-host *features*)
(load "modules/07-files/01-package.lisp")
(load "modules/07-files/02-files.lisp")
(load "modules/07-files/04-web.lisp")

(assert (null (find-package :org.shirakumo.file-select)))
(assert (null (find-package :lui)))

(let ((operation (symbol-function 'lui.files::file-operation))
      (result (symbol-function 'lui.files::file-result))
      (status 0)
      (message "")
      (fail nil)
      (received :not-called))
  (unwind-protect
       (progn
         (setf (symbol-function 'lui.files::file-operation)
               (lambda (code &optional value text)
                 (declare (ignore value))
                 (when fail (error "Bridge failure"))
                 (case code
                   (4 (setf status 0 message text) 0.0d0)
                   (5 (float status 1.0d0))
                   (otherwise 0.0d0)))
               (symbol-function 'lui.files::file-result) (lambda () message))
         (lui.files:request-file t "Open" "first.lisp" "lisp"
                                (lambda (path) (setf received path)))
         (assert (lui.files:poll-files))
         (assert (eq received :not-called))
         (handler-case
             (progn
               (lui.files:request-file t "Busy" "other.lisp" "lisp" #'identity)
               (error "Expected busy error"))
           (lui.files:file-service-error () nil))
         (setf status 1 message "/projects/first.lisp")
         (assert (not (lui.files:poll-files)))
         (assert (equal received #P"/projects/first.lisp"))
         ;; Failed bridge entry must release the callback and allow retry.
         (setf fail t)
         (handler-case
             (lui.files:request-file t "Open" "retry.lisp" "lisp" #'identity)
           (error () nil))
         (setf fail nil)
         (assert (not (lui.files:poll-files)))
         ;; Error callbacks can begin another choice without losing the old error text.
         (lui.files:request-file
          t "Open" "broken.lisp" "lisp"
          (lambda (path)
            (assert (null path))
            (lui.files:request-file t "Retry" "retry.lisp" "lisp"
                                   (lambda (next) (setf received next)))))
         (setf status 3 message "Upload failed")
         (handler-case
             (progn (lui.files:poll-files) (error "Expected upload failure"))
           (lui.files:file-service-error (condition)
             (assert (search "Upload failed" (princ-to-string condition)))))
         (assert (lui.files:poll-files))
         (setf status 2)
         (assert (not (lui.files:poll-files)))
         (assert (null received)))
    (setf (symbol-function 'lui.files::file-operation) operation
          (symbol-function 'lui.files::file-result) result)))

(format t "Browser file callback lifetime and isolation passed.~%")
