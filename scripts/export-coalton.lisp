;;; Ahead-of-time Coalton compilation for ECL and ECL/Emscripten.
;;; Run in a fresh SBCL process. Runtime code is compiler output, not a second UI.
(require :asdf)
;; Export removes compiler annotations; never reuse its FASLs for native tests.
(asdf:initialize-output-translations
 `(:output-translations
   (t (,(namestring (merge-pathnames "build/coalton-cache/" (uiop:getcwd)))
       :implementation)) :ignore-inherited-configuration))
(load "scripts/setup.lisp")
(asdf:load-system "coalton")
(setf coalton-impl/settings:*emit-type-annotations* nil)
(asdf:load-system "lui/graphics")
(asdf:load-system "lui/retained")
(asdf:load-system "lui/debug")
(asdf:load-system "lui/backend-base")
(defvar *coalton-units* nil)
(defvar *coalton-root-packages* '("LUI.COALTON"))
(defvar *coalton-app-forms* nil)
(defvar *coalton-capturing-app* nil)
(defparameter *coalton-output* "build/coalton/")
(defparameter *coalton-compiler*
  (symbol-function 'coalton-impl/codegen:compile-translation-unit))

(defun portable-coalton-form (form)
  "Remove host declarations and retain standard Lisp runtime representations."
  (cond
    ((atom form) form)
    ((eq (first form) 'quote) form)
    ((eq (first form) 'coalton:coalton)
     (portable-coalton-form (macroexpand form)))
    ((eq (first form)
         (find-symbol "NATIVE-UI-DEFINE-TOOLKIT" :lui.coalton))
     (portable-coalton-form (macroexpand-1 form)))
    ((eq (first form) 'sb-int:quasiquote)
     (portable-coalton-form (macroexpand-1 form)))
    ((eq (first form) 'coalton-impl/global-lexical:define-global-lexical)
     `(defvar ,(second form)))
    ((member (first form) '(declaim declare)) nil)
    ((eq (first form) 'the) (portable-coalton-form (third form)))
    ((eq (first form) 'coalton-impl/util:required)
     '(error "Uninitialized Coalton runtime slot"))
    (t (mapcar #'portable-coalton-form form))))

(defun read-runtime-support (relative)
  "Read the installed Coalton runtime with host-specific features disabled."
  (let ((*features* (remove :sbcl *features*))
        (*package* *package*)
        (path (asdf:system-relative-pathname "coalton" relative))
        (forms nil))
    (with-open-file (input path)
      (loop :for form := (read input nil :end) :until (eq form :end) :do
        (cond
          ((eq (first form) 'in-package)
           (setf *package* (find-package (second form)))
           (push form forms))
          ((eq (first form) 'defpackage))
          ((and (eq (first form) 'defmacro)
                (equal (symbol-name (second form)) "DEFINE-FUNCTION-MACROS")))
          ((equal (symbol-name (first form)) "DEFINE-FUNCTION-MACROS")
           (push (macroexpand-1 form) forms))
          (t (push form forms)))))
    (nreverse forms)))

(unwind-protect
     (progn
       (setf (symbol-function 'coalton-impl/codegen:compile-translation-unit)
             (lambda (&rest arguments)
               (multiple-value-bind (program environment)
                   (apply *coalton-compiler* arguments)
                 (if *coalton-capturing-app*
                     (push (cons (package-name *package*) program)
                           *coalton-app-forms*)
                     (push (cons (package-name *package*) program)
                           *coalton-units*))
                 (values program environment))))
       (sb-ext:without-package-locks
         (let ((coalton-impl/settings:*emit-type-annotations* nil))
           (asdf:load-system "coalton/library" :force t)
           (dolist (system '("lui/coalton/base" "lui/coalton/protocols"
                             "lui/coalton" "lui/coalton/graphics"
                             "lui/coalton/retained" "lui/coalton/debug"
                             "lui/coalton/web"))
             (asdf:load-system system :force t))
           (let ((app (uiop:getenv "LUI_COALTON_APP"))
                 (*coalton-capturing-app* t))
             (when app
               ;; Preserve ordinary Lisp helpers as well as typed declarations.
               (with-open-file (input app)
                 (let ((*package* *package*))
                   (loop :for form := (read input nil :end)
                         :until (eq form :end) :do
                     (eval form)
                     (pushnew (package-name *package*) *coalton-root-packages*
                              :test #'equal)
                     (unless (member (first form)
                                     '(defpackage in-package
                                       coalton:coalton-toplevel))
                       (push (cons (package-name *package*) form)
                             *coalton-app-forms*))))))))))
  (setf (symbol-function 'coalton-impl/codegen:compile-translation-unit)
        *coalton-compiler*))

(defun native-library-definitions ()
  "Retain reachable Lisp helpers underlying standard-library native types."
  (let ((result nil))
    (labels ((read-component (component)
               (cond
                 ((typep component 'asdf:module)
                  (mapc #'read-component (asdf:component-children component)))
                 ((typep component 'asdf:cl-source-file)
                  (let ((*package* (find-package :cl-user))
                        (*readtable* (copy-readtable nil)))
                    (with-open-file (input (asdf:component-pathname component))
                      (loop :for form := (read input nil :end)
                            :until (eq form :end) :do
                        (when (consp form)
                          (case (first form)
                            (in-package
                             (setf *package* (find-package (second form))))
                            ((defstruct defclass defun defvar defparameter
                              defconstant deftype)
                             (push (cons (package-name *package*) form)
                                   result)))))))))))
      (read-component (asdf:find-system "coalton/library")))
    (nreverse result)))

(load "scripts/coalton-prune.lisp")
(setf *coalton-units*
      (prune-runtime (append (native-library-definitions)
                             (nreverse *coalton-units*))))
(defparameter *coalton-support*
  (append '((define-condition lui.coalton:native-conversion-error
               (type-error) ()
               (:documentation "Invalid native Coalton conversion."))
            (defmacro lui.coalton:native-ui-define-toolkit (&rest arguments)
              "Define toolkit-local macros in a compiler-free runtime."
              (cons 'lui:define-toolkit arguments)))
          (read-runtime-support "src/constants.lisp")
          (read-runtime-support "src/runtime/optional.lisp")
          (read-runtime-support "src/runtime/function-entry.lisp")))

(defun coalton-output-package-p (package)
  "Select runtime/compiler symbol namespaces used by generated declarations."
  (let ((name (package-name package)))
    (or (uiop:string-prefix-p "COALTON" name)
        (member name *coalton-root-packages* :test #'equal))))

(ensure-directories-exist (concatenate 'string *coalton-output* "runtime.lisp"))
(with-open-file (out (concatenate 'string *coalton-output* "packages.lisp")
                     :direction :output :if-exists :supersede)
  (let ((*package* (find-package :cl)))
    ;; Two passes preserve symbols reexported by the runtime packages.
    (dolist (package (list-all-packages))
      (when (coalton-output-package-p package)
        (print `(defpackage ,(package-name package) (:use)
                  (:export ,@(loop :for symbol :being :the :external-symbols
                                     :of package
                                   :when (eq package (symbol-package symbol))
                                   :collect (symbol-name symbol)))) out)))
    (dolist (package (list-all-packages))
      (when (coalton-output-package-p package)
        (do-external-symbols (symbol package)
          (unless (eq package (symbol-package symbol))
            (print `(import ',symbol ,(package-name package)) out)
            (print `(export ',symbol ,(package-name package)) out)))))))

(defun write-coalton-runtime (path support units application)
  "Write bounded initialization units; a single huge wasm initializer can fail."
  (with-open-file (out path :direction :output :if-exists :supersede)
    (let ((*package* (or (find-package "LUI-COALTON-OUTPUT")
                        (make-package "LUI-COALTON-OUTPUT" :use nil)))
          (*print-circle* t)
          (*print-readably* nil)
          (*print-length* nil)
          (*print-level* nil)
          (*print-pretty* nil))
      (dolist (form support)
        (print (portable-coalton-form form) out))
      (dolist (unit units)
        (print `(in-package ,(car unit)) out)
        (print (portable-coalton-form (cdr unit)) out))
      (dolist (entry application)
        (print `(in-package ,(car entry)) out)
        (print (portable-coalton-form (cdr entry)) out)))))

;; Keep a convenient single-file host loader; wasm uses bounded fragments.
(write-coalton-runtime
 (concatenate 'string *coalton-output* "runtime.lisp")
 *coalton-support* *coalton-units* (reverse *coalton-app-forms*))
(let ((sources (list (concatenate 'string *coalton-output* "packages.lisp")))
      (support (concatenate 'string *coalton-output* "runtime-support.lisp")))
  (write-coalton-runtime support *coalton-support* nil nil)
  (push support sources)
  (loop :for remaining :on *coalton-units* :by (lambda (items) (nthcdr 200 items))
        :for index :from 0
        :for path := (format nil "~Aruntime-~3,'0D.lisp" *coalton-output* index)
        :do (write-coalton-runtime path nil
              (subseq remaining 0 (min 200 (length remaining))) nil)
            (push path sources))
  (let ((path (concatenate 'string *coalton-output* "application.lisp")))
    (write-coalton-runtime path nil nil (reverse *coalton-app-forms*))
    (push path sources))
  (with-open-file (out (concatenate 'string *coalton-output* "sources.lisp")
                       :direction :output :if-exists :supersede)
    (print (nreverse sources) out)))
(format t "~&Exported ~D portable Coalton runtime forms.~%"
        (length *coalton-units*))
