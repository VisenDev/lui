(in-package #:lui.protocols)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun symbolicate (&rest things)
    "Concatenate the printed arguments, uppercase the result, and intern it in the current package."
    (intern (string-upcase
             (apply #'concatenate 'string
                    (mapcar (lambda (thing) (format nil "~a" thing)) things)))))

  (defun parse-typed-parameter (parameter mode)
    "Return one ordinary binding, FTYPE argument, and local type declaration."
    (let* ((optional (member mode '(&optional &key &aux)))
           (binding (if (and optional (consp parameter))
                        parameter
                        ;; else
                        (list parameter)))
           (head (first binding))
           (typed (consp head))
           (name (if typed (first head) head))
           (type (if typed (second head) t))
           argument-type)
      ;; A typed head contains exactly a name and its local type.
      (when typed #+lui-debug (assert (= 2 (length head))))

      ;; FTYPE describes supplied arguments, not the collected rest list.
      (setf argument-type
            (case mode
              (&key (list (intern (symbol-name name) :keyword) type))
              (&rest t)
              (otherwise type)))

      ;; Preserve default forms and supplied-p variables in the binding.
      (values (if optional (cons name (rest binding)) name)
              argument-type `(type ,type ,name))))

  (defun parse-typed-lambda-list (parameters)
    "Return the ordinary lambda list, FTYPE arguments, and local type declarations."
    (let ((mode :required)
          lambda-list
          argument-types
          declarations)
      (dolist (parameter parameters)
        (cond
          ;; Section markers change how following bindings are interpreted.
          ((member parameter '(&optional &key &rest &aux))
           (setf mode parameter)
           (push parameter lambda-list)
           (unless (eq mode '&aux) (push parameter argument-types)))

          ;; Aux variables have local declarations but are not arguments.
          (t
           (multiple-value-bind (binding argument-type declaration)
               (parse-typed-parameter parameter mode)
             (push binding lambda-list)
             (push declaration declarations)
             (unless (eq mode '&aux)
               (push argument-type argument-types))))))

      ;; Restore declaration order after accumulating each result separately.
      (values (nreverse lambda-list) (nreverse argument-types) (nreverse declarations)))))

(defmacro fn (name typed-lambda-list &body body)
  "Define a function with typed parameters and an optional (NAME RETURN-TYPE).
Optional/key parameters use ((NAME TYPE) DEFAULT SUPPLIED-P).
For &REST, TYPE describes the collected list, not each supplied argument."
  (multiple-value-bind (lambda-list argument-types types)
      (parse-typed-lambda-list typed-lambda-list)
    (let ((function-name (if (listp name) (first name) name))
          (return-type (if (listp name) (second name) t))
          (docstring (when (stringp (first body)) (pop body)))
          (declarations
           (loop :while (and (consp (first body)) (eq (caar body) 'declare))
                 :collect (pop body))))
      `(progn
         (declaim (ftype (function ,argument-types ,return-type) ,function-name))
         (defun ,function-name ,lambda-list
           ,@(when docstring (list docstring))
           (declare ,@types)
           ,@declarations
           (the ,return-type (progn ,@body)))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (fn (enum-failure (values)) ((value t))
    "Reject an invalid enumeration declaration before defining its constants."
    (error 'configuration-error :operation :defenum :setting :declaration :value value
           :format-control "Invalid enumeration declaration: ~S." :format-arguments (list value))
    (values))

  (fn (enum-list-p boolean) ((value t))
    "Recognize a finite proper list without traversing circular declarations forever."
    (and (listp value)
         (handler-case (not (null (list-length value)))
           (type-error () nil))))

  (fn (enum-member-name symbol) ((member t))
    "Validate a plain member name or a name with an explicit documentation string."
    (let ((symbol (if (consp member) (first member) member)))
      (unless (and (symbolp symbol) symbol (not (keywordp symbol))
                   (or (atom member)
                       (and (enum-list-p member) (= (length member) 2) (stringp (second member)))))
        (enum-failure member))
      symbol))

  (fn (enum-options list) ((name t) (options list))
    "Validate enum clauses and member names, returning the original clauses."
    (unless (and (symbolp name) name (not (keywordp name))) (enum-failure name))
    (let ((seen nil)
          (names (list (symbol-name name))))
      (dolist (option options)
        (unless (and (consp option) (enum-list-p option)
                     (member (car option) '(:package :members :documentation :member-documentation))
                     (not (member (car option) seen)))
          (enum-failure option))
        (push (car option) seen)
        (case (car option)
          ((:documentation :member-documentation)
           (unless (and (= (length option) 2) (stringp (second option)))
             (enum-failure option)))
          (:package
           (unless (and (cdr option) (typep (second option) '(or symbol string))
                        (not (member (string-upcase (string (second option)))
                                     '("CL" "COMMON-LISP" "KEYWORD") :test #'string=)))
             (enum-failure option)))
          (otherwise nil)))
      (unless (cdr (assoc :members options)) (enum-failure options))
      (dolist (member (cdr (assoc :members options)))
        (let ((symbol (enum-member-name member)))
          (when (member (symbol-name symbol) names :test #'string=)
            (enum-failure member))
          (push (symbol-name symbol) names))))
    options)

  (fn (enum-symbol symbol) ((name symbol) (package package))
    "Use NAME's spelling in PACKAGE, rejecting inherited or imported target symbols."
    (let ((symbol (intern (symbol-name name) package)))
      (unless (eq (symbol-package symbol) package) (enum-failure name))
      symbol))

  (fn (enum-definitions list) ((name symbol) (options list) (package package))
    "Expand a validated enum into ordinary constant and MEMBER type definitions."
    (let* ((type (enum-symbol name package))
           (members (cdr (assoc :members options)))
           (symbols (mapcar (lambda (member)
                              (enum-symbol (if (consp member) (first member) member) package))
                            members))
           (template (or (second (assoc :member-documentation options)) "The ~A enum member.")))
      `(progn
         ,@(loop :for member :in members :for symbol :in symbols
                 :collect `(defconstant ,symbol ',symbol
                             ,(if (consp member) (second member) (format nil template (symbol-name symbol)))))
         (deftype ,type ()
           ,(or (second (assoc :documentation options)) (format nil "A member of ~A." name))
           '(member ,@symbols))))))

(defmacro %defenum (name options package)
  "Expand constants only after the preceding DEFPACKAGE has been processed."
  (enum-definitions name options (find-package package)))

(defmacro defenum (name &body options)
  "Define self-valued symbol constants and a MEMBER type from one member list.
Use (:MEMBERS NAME ... (NAME \"Documentation\")) with at least one member.
Optional (:DOCUMENTATION TEXT) documents the type; (:MEMBER-DOCUMENTATION
FORMAT-STRING) formats default member documentation with the symbol name.
Type and member symbols are name designators: only SYMBOL-NAME is used, not
their original package or value. Without :PACKAGE, names are resolved in the
current package and exports are unchanged. Inherited or imported target symbols
are rejected; explicitly shadow those names first if local identities are wanted.
(:PACKAGE NAME DEFPACKAGE-OPTION ...) owns a package, shadows the enum names,
and exports the type and members in addition to explicitly requested exports.
Use uninterned names (e.g. #:T) when an enum name conflicts with Common Lisp.
Place package-owning declarations at top level in 01-package.lisp, before
IN-PACKAGE or qualified references to the new symbols. Identical reloads keep
symbol identities; removed members require a fresh image to remove old exports.
Invalid declarations or inherited/imported target collisions signal CONFIGURATION-ERROR."
  (enum-options name options)
  (let ((package (assoc :package options)))
    (if package
        (let ((names (cons name (mapcar (lambda (member) (if (consp member) (first member) member))
                                       (cdr (assoc :members options))))))
          `(progn
             (defpackage ,(second package)
               ,@(cddr package)
               (:shadow ,@(mapcar #'symbol-name names))
               (:export ,@(mapcar #'symbol-name names)))
             (%defenum ,name ,options ,(string (second package)))))

        ;; else
        (enum-definitions name options *package*))))
