(in-package #:lui.backend)

(fn (host-wayland-session-p (or null string pathname)) ()
  "Recognize a current Wayland socket without opening a display connection."
  (or (uiop:getenvp "WAYLAND_SOCKET")
      (let ((name (uiop:getenvp "WAYLAND_DISPLAY"))
            (directory (uiop:getenvp "XDG_RUNTIME_DIR")))
        (when (and name (or directory (uiop:absolute-pathname-p name)))
          (handler-case
              (probe-file
               (if (uiop:absolute-pathname-p name) name
                   ;; else
                   (merge-pathnames
                    name (uiop:ensure-directory-pathname directory))))
            (file-error () nil))))))

(fn (host-preferred-backend (or null symbol)) ()
  "Choose a registered host backend from the environment at run time."
  (let ((backends (backend-names)))
    (flet ((available (name) (when (find name backends) name)))
      (or #+linux (and (host-wayland-session-p) (available :wayland))
          #+(or linux (and bsd (not darwin)))
          (and (uiop:getenvp "DISPLAY") (available :x11))
          #+windows (available :win32)
          #+(and darwin sbcl) (available :cocoa)
          (available :terminal)))))

;; This module is loaded only by the aggregate system. Keep core/custom backend
;; registration independent of host libraries and inspect the restored session.
(setf %*default-backend-function* #'host-preferred-backend)
