;;; Run in a fresh process: sbcl --script tests/font-search.lisp
(load "scripts/setup.lisp")
(asdf:load-system "lui/native")
#+(and linux (not darwin))
(assert (find-package :org.shirakumo.font-discovery))
#-(and linux (not darwin))
(assert (not (find-package :org.shirakumo.font-discovery)))

(in-package #:lui.backend)
(setf lui.protocols:*font-discovery-p* nil)
(let* ((path (truename (native-resolve-face :sans-serif :normal)))
       (lui.protocols:*font-path* path)
       (lui.protocols:*font-paths* (list (cons '(:monospace :bold) path)))
       (lui.protocols:*font-directories* (list (uiop:pathname-directory-pathname path)))
       (lui.protocols:*font-names* (list (list '(:sans-serif :normal)
                                "missing-lui-test-font.ttf"
                                (file-namestring path))))
       (lui.protocols:font (lui.protocols:font-open)))
  (unwind-protect
       (progn
         (assert (equal path (native-resolve-face :sans-serif :normal)))
         (assert (equal path (native-resolve-face :monospace :bold)))
         (assert (plusp (lui.protocols:font-text-width lui.protocols:font "Base font")))
         (assert (plusp (lui.protocols:font-text-width (lui.protocols:font-face lui.protocols:font :monospace :bold) "Bold")))
         (assert (handler-case (progn (native-resolve-face :sans-serif :bold) nil)
                   (lui.protocols:font-error () t))))
    (lui.protocols:font-close lui.protocols:font)))
(format t "Native font search and explicit overrides passed.~%")

;; Isolate discovery from the host's font filenames with a real copied face.
(let* ((source (truename (native-resolve-face :sans-serif :normal)))
       (root (merge-pathnames
              (format nil "lui-font-search-~A/" (gensym))
              (uiop:temporary-directory)))
       (nested (merge-pathnames "Fonts/TTF/LuiTest-Regular.ttf" root))
       (direct (merge-pathnames "LuiTest-Regular.ttf" root))
       (missing (merge-pathnames "missing/" root))
       (lui.protocols:*font-path* nil)
       (lui.protocols:*font-paths* nil)
       (lui.protocols:*font-directories* (list missing root))
       (lui.protocols:*font-names*
         '(((:sans-serif :normal) "LuiTest-Regular.ttf")
           ((:sans-serif :bold) "LuiTest-Regular.ttf")
           ((:monospace :normal) "LuiTest-Regular.ttf")
           ((:monospace :bold) "LuiTest-Regular.ttf"))))
  (unwind-protect
       (progn
         (ensure-directories-exist nested)
         (uiop:copy-file source nested)
         ;; A directory alias must not cause an infinite traversal.
         #+linux
         (uiop:run-program
          (list "ln" "-s" (namestring root)
                (namestring (merge-pathnames "Fonts/TTF/loop" root))))
         (dolist (family '(:sans-serif :monospace))
           (dolist (weight '(:normal :bold))
             (assert (equal (truename nested) (native-resolve-face family weight)))))
         (let ((lui.protocols:font (lui.protocols:font-open (native-resolve-face :sans-serif :normal))))
           (unwind-protect
                (assert (plusp (lui.protocols:font-text-width lui.protocols:font "Discovered font")))
             (lui.protocols:font-close lui.protocols:font)))
         ;; A fresh process discovers user fonts without configured roots.
         #+linux
         (let ((user-font (merge-pathnames
                           "fonts/TTF/LuiTest-Regular.ttf" root)))
           (ensure-directories-exist user-font)
           (uiop:copy-file source user-font)
           (unwind-protect
                (uiop:run-program
                 (list "env" (format nil "XDG_DATA_HOME=~A" root)
                       "sbcl" "--noinform" "--non-interactive"
                       "--load" "scripts/setup.lisp"
                       "--eval" "(asdf:load-system \"lui/native\")"
                       "--eval"
                       (format nil
                               "(let ((lui.protocols:*font-discovery-p* nil)
                                      (lui.protocols:*font-directories* nil)
                                      (lui.protocols:*font-names*
                                        '(((:sans-serif :normal)
                                           ~S))))
                                  (let ((font (lui.protocols:font-open ~S)))
                                    (lui.protocols:font-close font))
                                  (assert (equal ~S
                                    (funcall (find-symbol \"NATIVE-RESOLVE-FACE\"
                                                          :lui.backend)
                                             :sans-serif :normal))))"
                               "LuiTest-Regular.ttf" user-font
                               (truename user-font)))
                 :output t :error-output t)
             (delete-file user-font)))
         ;; Direct matches and explicit overrides retain precedence.
         (uiop:copy-file source direct)
         (assert (equal (truename direct) (native-resolve-face :sans-serif :normal)))
         (let ((lui.protocols:*font-paths* (list (cons '(:sans-serif :normal) source))))
           (assert (equal source (native-resolve-face :sans-serif :normal))))
         ;; No stale process-wide cache: removed fonts stop resolving.
         (delete-file direct)
         (delete-file nested)
         (assert (handler-case (progn (native-resolve-face :sans-serif :normal) nil)
                   (lui.protocols:font-error () t))))
    #+linux
    (ignore-errors (delete-file (merge-pathnames "Fonts/TTF/loop" root)))
    (uiop:delete-directory-tree root :validate t :if-does-not-exist :ignore)))
(format t "Recursive font discovery and precedence passed.~%")

#+(and linux (not darwin))
(let ((lui.protocols:*font-discovery-p* t)
      (lui.protocols:*font-directories* nil)
      (lui.protocols:*font-names* nil))
  (dolist (family '(:sans-serif :monospace))
    (dolist (weight '(:normal :bold))
      (let ((lui.protocols:font (lui.protocols:font-open (native-resolve-face family weight))))
        (unwind-protect
             (assert (plusp (lui.protocols:font-text-width lui.protocols:font "Discovered with Fontconfig")))
          (lui.protocols:font-close lui.protocols:font)))))
  (format t "Linux Fontconfig discovery without filename candidates passed.~%"))

#+(and linux (not darwin))
(let* ((path (truename (native-resolve-face :sans-serif :normal)))
       (symbol 'org.shirakumo.font-discovery:list-fonts)
       (original (symbol-function symbol))
       (lui.protocols:*font-discovery-p* t)
       (lui.protocols:*font-paths* nil)
       (lui.protocols:*font-directories* nil)
       (lui.protocols:*font-names* nil))
  (unwind-protect
       (progn
         (setf (symbol-function symbol)
               (lambda (&rest options)
                 (declare (ignore options))
                 (mapcar
                  (lambda (file)
                    (make-instance 'org.shirakumo.font-discovery:font
                                   :file file :family "Test"))
                  (list #p"/missing/font.otf" #p"/missing/font.ttc"
                        #p"/missing/font.ttf" path))))
         (assert (equal path (native-resolve-face :sans-serif :normal)))
         (setf (symbol-function symbol)
               (lambda (&rest options)
                 (declare (ignore options))
                 (error "Simulated unavailable Fontconfig")))
         (let ((lui.protocols:*font-paths* (list (cons '(:sans-serif :normal) path))))
           (assert (equal path (native-resolve-face :sans-serif :normal))))
         (assert (handler-case (progn (native-resolve-face :sans-serif :normal) nil)
                   (lui.protocols:font-error () t))))
    (setf (symbol-function symbol) original)))
(format t "Discovery filtering, failure, and override precedence passed.~%")
