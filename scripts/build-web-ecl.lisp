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
(defparameter *segment-p* (equal (uiop:getenv "ECL_WEB_KIND") "segment"))
(defparameter *daw-p* (equal (uiop:getenv "ECL_WEB_KIND") "daw"))
(when *daw-p* (pushnew :lui-web *features*))
(defparameter *raw-p* (equal (uiop:getenv "ECL_WEB_KIND") "backend"))
(defparameter *output*
  (cond (*segment-p* #p"build/segment-ecl/")
        (*daw-p* #p"build/daw-ecl/")
        (*docs-p* #p"build/docs-ecl/")
        (*raw-p* #p"build/backend-web-ecl/")
        (t #p"build/web-ecl/")))
(defparameter *entry*
  (cond (*segment-p* "scripts/start-segment-web.lisp")
        (*daw-p* "scripts/start-daw-web.lisp")
        (*docs-p* "scripts/start-docs-web.lisp")
        (*raw-p* "tests/backend-web-app.lisp")
        (t (or (uiop:getenv "ECL_WEB_APP") "scripts/start-demo.lisp"))))
(defparameter *sources*
  '("modules/01-protocols/01-package.lisp"
    "modules/01-protocols/02-fn.lisp"
    "modules/01-protocols/03-conditions.lisp"
    "modules/02-key/01-package.lisp"
    "modules/02-key/02-key.lisp"
    "modules/01-protocols/04-text.lisp"
    "modules/01-protocols/05-runtime.lisp"
    "modules/01-protocols/06-geometry.lisp"
    "modules/01-protocols/07-session.lisp"
    "modules/01-protocols/08-font.lisp"
    "modules/01-protocols/09-renderer.lisp"
    "modules/04-backend/01-package.lisp"
    "modules/04-backend/10-backend-ecl-emscripten.lisp"
    "modules/02-toolkit/01-package.lisp"
    "modules/03-immediate/01-package.lisp"
    "modules/03-immediate/02-layout.lisp"
    "modules/03-immediate/03-frame.lisp"
    "modules/03-immediate/04-widgets.lisp"
    "modules/03-immediate/05-palette.lisp"
    "modules/03-immediate/06-toolkit.lisp"
    "modules/03-immediate/07-session.lisp"
    "modules/03-immediate/08-lui.lisp"
    "modules/03-immediate/09-interaction.lisp"
    "modules/03-immediate/10-glass.lisp"
    "modules/03-immediate/11-motif.lisp"
    "modules/03-immediate/12-macos.lisp"
    "modules/03-immediate/13-qt.lisp"
    "modules/03-immediate/14-garnet.lisp"
    "modules/03-immediate/15-draw.lisp"
    "modules/03-immediate/21-debug.lisp"
    "modules/04-backend/11-backend-web-font.lisp"
    "modules/03-immediate/16-paint-glass.lisp"
    "modules/03-immediate/17-paint-motif.lisp"
    "modules/03-immediate/18-paint-macos.lisp"
    "modules/03-immediate/19-paint-qt.lisp"
    "modules/03-immediate/20-paint-garnet.lisp"
    "modules/04-backend/12-backend-common-web.lisp"
    "modules/03-immediate/23-web-input.lisp"
    "modules/03-immediate/24-web-ui.lisp"))
(setf *sources*
      (append *sources*
              (when (or *daw-p* *segment-p*)
                '("modules/07-files/01-package.lisp" "modules/07-files/02-files.lisp"
                  "modules/07-files/04-web.lisp"))
              (cond
                (*daw-p*
                  '("examples/daw/daw-model.lisp" "examples/daw/daw-web.lisp"
                    "examples/daw/daw-audio.lisp" "examples/daw/daw-audio-web.lisp"
                    "examples/daw/daw-midi-web.lisp"
                    "examples/daw/daw-state.lisp" "examples/daw/daw-drums.lisp"
                    "examples/daw/daw-roll.lisp" "examples/daw/daw-demo.lisp"))
                (*segment-p* '("examples/segment-project.lisp" "examples/segment-designer.lisp"))
                ((not *docs-p*)
                  '("examples/seven-model.lisp" "examples/seven-circles.lisp"
                    "examples/seven-cells.lisp" "examples/seven.lisp"
                    "examples/demo.lisp")))
              (when *docs-p*
                '("examples/docs.lisp" "build/docs-data.lisp"))))

(when *raw-p*
  (setf *sources*
        (remove-if-not
         (lambda (source)
           (or (search "modules/02-key/" source)
               (search "modules/01-protocols/" source)
               (search "modules/04-backend/" source)))
         *sources*)))

(ensure-directories-exist *output*)
(pushnew :lui-ecl-web *features*)
(defparameter *target-info* (c::read-target-info *target*))
(pushnew :lui-ecl-web (cdr (assoc '*features* *target-info*)))
(when *daw-p* (pushnew :lui-web (cdr (assoc '*features* *target-info*))))
;; Override the target's conservative default for application code. The final
;; link still runs spill-pointers so ECL's collector can find live references.
(setf (cdr (assoc 'c:*cc-optimize* *target-info*)) "-O3"
      (cdr (assoc 'c::*cc-flags* *target-info*))
      (concatenate 'string (cdr (assoc 'c::*cc-flags* *target-info*))
                   " -O3 -g0"))
(proclaim '(optimize (speed 3) (debug 0) (space 0) (safety 2)))
(defun source-target-info (source)
  "Keep allocating Lisp locals visible to the wasm conservative GC."
  (if (member source '("modules/04-backend/11-backend-web-font.lisp"
                       "examples/daw/daw-model.lisp"
                       "examples/daw/daw-audio.lisp"
                       "examples/segment-designer.lisp") :test #'equal)
      (let ((target (copy-tree *target-info*)))
        ;; At -O3, font cache keys, full-song rendering and segment stroke arithmetic
        ;; can lose live Lisp objects during GC even with spill-pointers. The browser
        ;; regression forces collection at cons allocation, not just between frames.
        (setf (cdr (assoc 'c:*cc-optimize* target)) "-O0"
              (cdr (assoc 'c::*cc-flags* target))
              (concatenate 'string (cdr (assoc 'c::*cc-flags* target)) " -O0"))
        target)
      *target-info*))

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

(load "modules/01-protocols/01-package.lisp")
(load "modules/01-protocols/02-fn.lisp")
(load "modules/01-protocols/03-conditions.lisp")
(load "modules/02-key/01-package.lisp")
(load "modules/02-key/02-key.lisp")
(load "modules/01-protocols/04-text.lisp")
(load "modules/01-protocols/05-runtime.lisp")
(load "modules/01-protocols/06-geometry.lisp")
(load "modules/01-protocols/07-session.lisp")
(load "modules/01-protocols/08-font.lisp")
(load "modules/01-protocols/09-renderer.lisp")
(let ((*features* (cons :lui-ecl-host *features*)))
  (load "modules/04-backend/01-package.lisp")
  (load "modules/04-backend/10-backend-ecl-emscripten.lisp"))
(load "scripts/ecl-web-reader.lisp")
(inline-structure-readers)

(defun prepare-source (source)
  (if (member source '("modules/04-backend/11-backend-web-font.lisp"
                       "modules/04-backend/12-backend-common-web.lisp"
                       "modules/03-immediate/23-web-input.lisp"
                       "modules/03-immediate/24-web-ui.lisp"
                       "tests/backend-web-app.lisp") :test #'equal)
      (let ((output (merge-pathnames (file-namestring source) *output*)))
        (with-open-file (in source)
          (with-open-file (out output :direction :output :if-exists :supersede)
            (let ((*package* (find-package :cl-user))
                  (*print-case* :upcase)
                  (*print-pretty* nil)
                  (*print-readably* t))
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
                        :target (source-target-info source))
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
