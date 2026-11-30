(require :cmp)
(require :asdf)

(defpackage #:%lui.build.web.ecl
  (:use #:cl))
(in-package #:%lui.build.web.ecl)

(unless (fboundp 'c::read-target-info)
  (error "ECL needs cross-compilation support; build a matching host ECL."))
#+threads
(error "Build the host ECL with --disable-threads to match WebAssembly.")

(defparameter *target*
  (or (uiop:getenv "ECL_TARGET_INFO")
      (error "Set ECL_TARGET_INFO to the wasm ECL target-info.lsp file.")))
(defparameter *docs-p* (equal (uiop:getenv "ECL_WEB_KIND") "docs"))
(defparameter *raw-p* (equal (uiop:getenv "ECL_WEB_KIND") "backend"))
(defparameter *output*
  (cond (*docs-p* #p"build/docs-ecl/")
        (*raw-p* #p"build/backend-web-ecl/")
        (t #p"build/web-ecl/")))
(defparameter *entry*
  (cond (*docs-p* "scripts/start-docs-web.lisp")
        (*raw-p* "tests/backend-web-app.lisp")
        (t (or (uiop:getenv "ECL_WEB_APP") "scripts/start-demo.lisp"))))
(defparameter *sources*
  '("modules/protocols/package.lisp"
    "modules/protocols/01-fn.lisp"
    "modules/protocols/02-conditions.lisp"
    "modules/key/package.lisp"
    "modules/key/02-key.lisp"
    "modules/protocols/03-text.lisp"
    "modules/protocols/04-runtime.lisp"
    "modules/protocols/05-geometry.lisp"
    "modules/protocols/06-session.lisp"
    "modules/protocols/07-font.lisp"
    "modules/protocols/08-renderer.lisp"
    "modules/backend/package.lisp"
    "modules/backend/backend-ecl-emscripten.lisp"
    "modules/immediate/package.lisp"
    "modules/immediate/04-layout.lisp"
    "modules/immediate/05-frame.lisp"
    "modules/immediate/06-widgets.lisp"
    "modules/immediate/07-palette.lisp"
    "modules/immediate/08-toolkit.lisp"
    "modules/immediate/session.lisp"
    "modules/immediate/09-lui.lisp"
    "modules/immediate/10-interaction.lisp"
    "modules/immediate/11-glass.lisp"
    "modules/immediate/12-motif.lisp"
    "modules/immediate/13-macos.lisp"
    "modules/immediate/14-qt.lisp"
    "modules/immediate/15-garnet.lisp"
    "modules/immediate/draw.lisp"
    "modules/immediate/16-debug.lisp"
    "modules/backend/backend-web-font.lisp"
    "modules/immediate/paint-glass.lisp"
    "modules/immediate/paint-motif.lisp"
    "modules/immediate/paint-macos.lisp"
    "modules/immediate/paint-qt.lisp"
    "modules/immediate/paint-garnet.lisp"
    "modules/backend/backend-common-web.lisp"
    "modules/immediate/web-input.lisp"
    "modules/immediate/web-ui.lisp"))
(setf *sources*
      (append *sources*
              '("examples/seven-model.lisp" "examples/seven-circles.lisp"
                "examples/seven-cells.lisp" "examples/seven.lisp"
                "examples/demo.lisp")
              (when *docs-p*
                '("examples/docs.lisp" "build/docs-data.lisp"))))

(when *raw-p*
  (setf *sources*
        (remove-if-not
         (lambda (source)
           (or (search "modules/key/" source)
               (search "modules/protocols/" source)
               (search "modules/backend/" source)))
         *sources*)))

(ensure-directories-exist *output*)
(pushnew :lui-ecl-web *features*)
(defparameter *target-info* (c::read-target-info *target*))
(pushnew :lui-ecl-web (cdr (assoc '*features* *target-info*)))
;; Override the target's conservative default for application code. The final
;; link still runs spill-pointers so ECL's collector can find live references.
(setf (cdr (assoc 'c:*cc-optimize* *target-info*)) "-O3"
      (cdr (assoc 'c::*cc-flags* *target-info*))
      (concatenate 'string (cdr (assoc 'c::*cc-flags* *target-info*))
                   " -O3 -g0"))
(proclaim '(optimize (speed 3) (debug 0) (space 0) (safety 2)))
(defun inline-structure-readers ()
  "Use ECL's checked slot expansion for standard LUI structure readers."
  ;; This ECL revision records STRUCTURE-ACCESS but does not install reader
  ;; compiler macros. Keep standard DEFSTRUCT and its runtime checks intact.
  (do-all-symbols (name)
    (let* ((package (symbol-package name))
           (access (si:get-sysprop name 'si::structure-access)))
      (when (and package
                 (or (equal "LUI" (package-name package))
                     (search "LUI." (package-name package)))
                 (consp access) (symbolp (car access))
                 (not (member (car access) '(list vector)))
                 (integerp (cdr access)))
        (setf (compiler-macro-function name)
              (lambda (form environment)
                (declare (ignore environment))
                (if (= (length form) 2)
                    `(locally (declare (optimize ext:inline-slot-access))
                       (si:structure-ref (the ,(car access) ,(second form))
                                         ',(car access) ,(cdr access)))
                    form)))))))

(load "modules/protocols/package.lisp")
(load "modules/protocols/01-fn.lisp")
(load "modules/protocols/02-conditions.lisp")
(load "modules/key/package.lisp")
(load "modules/key/02-key.lisp")
(load "modules/protocols/03-text.lisp")
(load "modules/protocols/04-runtime.lisp")
(load "modules/protocols/05-geometry.lisp")
(load "modules/protocols/06-session.lisp")
(load "modules/protocols/07-font.lisp")
(load "modules/protocols/08-renderer.lisp")
(let ((*features* (cons :lui-ecl-host *features*)))
  (load "modules/backend/package.lisp")
(load "modules/backend/backend-ecl-emscripten.lisp"))
(load "scripts/ecl-web-reader.lisp")
(inline-structure-readers)

(defun prepare-source (source)
  (if (member source '("modules/backend/backend-web-font.lisp"
                      "modules/backend/backend-common-web.lisp"
                      "modules/immediate/web-input.lisp"
    "modules/immediate/web-ui.lisp"
                      "tests/backend-web-app.lisp") :test #'equal)
      (let ((output (merge-pathnames (file-namestring source) *output*)))
        (with-open-file (in source)
          (with-open-file (out output :direction :output
                               :if-exists :supersede)
            (let ((*package* (find-package :cl-user)) (*print-case* :upcase)
                  (*print-pretty* nil) (*print-readably* t))
              (loop :for form := (%lui.ecl.web.reader:read-web-form in in)
                    :until (eq form in)
                    :do (write form :stream out) (terpri out)
                        (when (and (consp form)
                                   (member (car form)
                                           '(defpackage in-package)))
                          (eval form))))))
        output)
      source))

;; Load definitions for compile-time macros on the host. Browser calls remain
;; dormant until the linked module starts; no JSCL compiler/runtime is involved.
(let ((objects nil))
  (dolist (source (append *sources* (list *entry*)))
    (let* ((prepared (prepare-source source))
           (object (merge-pathnames
                    (make-pathname :name (substitute #\- #\/
                                           (subseq source 0 (- (length source) 5)))
                                   :type "o")
                    *output*)))
      (unless (equal source *entry*)
        (let ((*features* (cons :lui-ecl-host *features*)))
          (load prepared)
          (inline-structure-readers)))
      (multiple-value-bind (output warnings failure)
          (compile-file prepared :output-file object :system-p t
                                 :target *target-info*)
        (declare (ignore warnings))
        (when (or failure (null output))
          (error "ECL compilation failed: ~A" source))
        (push output objects))))
  ;; Replacing archive members leaves an old generated initializer behind.
  (let ((archive (merge-pathnames "liblui-web.a" *output*)))
    (when (probe-file archive)
      (delete-file archive)))
  (with-compilation-unit (:target *target-info*)
    (c:build-static-library
     (merge-pathnames "liblui-web.a" *output*)
     :lisp-files (nreverse objects) :init-name "init_lui_web")))
(ext:quit)
