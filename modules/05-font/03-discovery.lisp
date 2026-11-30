(in-package #:lui.font)

(fn (native-font-search-directories list) ()
  "Combine explicit directories with runtime Linux system and user roots."
  (append
   (let ((extra (uiop:getenvp "LUI_FONT_DIR")))
     (when extra (list (uiop:ensure-directory-pathname extra))))
   *font-directories*
   #+linux
   (list (merge-pathnames
          "fonts/"
          (uiop:ensure-directory-pathname
           (or (uiop:getenvp "XDG_DATA_HOME")
               (merge-pathnames ".local/share/" (user-homedir-pathname)))))
         (merge-pathnames ".fonts/" (user-homedir-pathname))
         (pathname "/usr/local/share/fonts/")
         (pathname "/usr/share/fonts/")
         (pathname "/usr/share/Fonts/"))))

(fn (native-find-font-file (or null pathname)) ((names list) (directories list))
  "Find a candidate directly in these directories, preserving filename order."
  (loop :for name :in names
        :thereis (loop :for directory :in directories
                       :thereis
                       (handler-case
                           (probe-file
                            (merge-pathnames
                             name
                             (uiop:ensure-directory-pathname directory)))
                         (file-error () nil)))))

(fn (native-font-subdirectories list) ((directories list))
  "Collect readable descendant directories once, avoiding symlink cycles."
  (let ((pending (copy-list directories))
        (seen (make-hash-table :test 'equal))
        (result nil))
    (loop :while pending
          :for directory := (handler-case (truename (pop pending))
                               (file-error () nil))
          :when (and directory (not (gethash directory seen)))
            :do (setf (gethash directory seen) t)
                (push directory result)
                (setf pending
                      (nconc (handler-case (uiop:subdirectories directory)
                               (file-error () nil))
                             pending)))
    (nreverse result)))

#+(and linux (not darwin))
(fn (native-discover-system-face (or null pathname))
  ((family symbol) (weight symbol))
  "Find a readable standalone TrueType face through Linux Fontconfig."
  (when *font-discovery-p*
    (handler-case
        (loop :for face :in
              (org.shirakumo.font-discovery:list-fonts
               :family (if (eq family :monospace) "monospace" "sans-serif")
               :spacing (if (eq family :monospace) :monospace :proportional)
               :slant :roman :weight (if (eq weight :bold) :bold :regular))
              :for path := (org.shirakumo.font-discovery:file face)
              ;; Collections and CFF/OpenType files cannot be read by zpb-ttf.
              :when (and path (string-equal "ttf" (pathname-type path))
                         (handler-case
                             (zpb-ttf:with-font-loader (loader path)
                               (plusp (zpb-ttf:units/em loader)))
                           (file-error () nil)
                           (stream-error () nil)
                           (zpb-ttf:regrettable-value () nil)
                           (simple-error () nil)))
                :return (pathname path))
      (error () nil))))

#+(and linux (not darwin) sbcl)
(fn (native-restore-font-discovery (values)) ()
  "Replace upstream backend handles after restoring an SBCL saved image."
  ;; Upstream 1.0.0 retains foreign handles but has no image restore hook.
  ;; Recreate backend instances without freeing addresses from the old process.
  (let ((backends (find-symbol "*BACKENDS*" :org.shirakumo.font-discovery)))
    (set backends
         (mapcar (lambda (backend) (make-instance (class-of backend)))
                 (symbol-value backends))))
  (values))

#+(and linux (not darwin) sbcl)
(pushnew 'native-restore-font-discovery sb-ext:*init-hooks*)

(fn (native-resolve-face (or pathname string)) ((family symbol) (weight symbol))
  "Resolve overrides and filename searches before Linux system discovery."
  (let* ((key (list family weight))
         (names (cdr (assoc key *font-names* :test #'equal)))
         (directories (native-font-search-directories)))
    (or (cdr (assoc key *font-paths* :test #'equal))
        (native-find-font-file names directories)
        (and names
             (native-find-font-file names (native-font-subdirectories directories)))
        #+(and linux (not darwin))
        (native-discover-system-face family weight)
        (error 'font-error
               :backend :native :request key
               :operation :resolve-face
               :format-control
               "No TrueType font for ~S. Set lui.font:*FONT-PATHS* or LUI_FONT_DIR."
               :format-arguments (list key)))))

(fn (native-default-font (or pathname string)) ()
  "Resolve the configured base font, then the environment and default face."
  (or *font-path* (uiop:getenvp "LUI_FONT")
      (native-resolve-face :sans-serif :normal)))

