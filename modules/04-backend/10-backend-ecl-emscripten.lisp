(in-package #:lui.backend)

;; JS objects have stable identities. Weak wrappers and deferred finalizers
;; release temporary DOM/measurement results without running JS inside GC.
(defstruct (ecl-reference (:constructor ecl-make-reference) (:copier ecl-copy-reference)) (id 0 :type integer))
(defvar *ecl-references* (make-hash-table :weakness :value))
(defvar *ecl-released* nil)
(defvar *ecl-roots* (make-hash-table))
(defvar *ecl-next-root* 0)
(defvar *ecl-owner* nil)

#-lui-ecl-host
(ffi:clines "extern cl_object lui_js_operation(int, cl_object);")

(fn (ecl-operation t) ((code integer) (arguments list))
  "Call the JavaScript bridge operation with Lisp arguments; reject host execution."
  #+lui-ecl-host (error 'backend-error
                        :backend :web-ecl
                        :operation :operation
                        :format-control "Browser operation ~D in host: ~S"
                        :format-arguments (list code arguments))
  #-lui-ecl-host
  (ffi:c-inline (code arguments) (:int :object) :object
                "lui_js_operation(#0, #1)" :one-liner t))

(fn (ecl-root-id integer) (value)
  "Find or allocate a callback root owned by the current browser application."
  (or (loop :for id :being :the :hash-keys :of *ecl-roots*
            :using (:hash-value entry)
            :when (and (eq value (car entry)) (eq *ecl-owner* (cdr entry)))
            :return id)
      (let ((id (incf *ecl-next-root*)))
        (setf (gethash id *ecl-roots*) (cons value *ecl-owner*)) id)))

(fn (ecl-transport-id integer) (value)
  "Encode a Lisp value as a JavaScript transport reference."
  (if (ecl-reference-p value) (ecl-reference-id value) (- (ecl-root-id value))))

(fn (ecl-reference-for ecl-reference) ((id integer))
  "Reuse or create a weak Lisp wrapper for a JavaScript object identifier."
  (let ((old (gethash id *ecl-references*)))
    (cond (old (push id *ecl-released*) old)
          (t (let ((object (ecl-make-reference :id id)))
               (setf (gethash id *ecl-references*) object)
               (ext:set-finalizer object
                                  (lambda (ignored)
                                    (declare (ignore ignored))
                                    (push id *ecl-released*)))
               object)))))

(fn (ecl-root-value t) ((id integer))
  "Root a Lisp callback and return the identifier passed across WebAssembly."
  (car (gethash id *ecl-roots*)))

(fn (ecl-transfer t) ((code integer) (arguments list))
  "Send a bridge operation and decode its primitive or object result."
  (when *ecl-released* (ecl-operation 5 (shiftf *ecl-released* nil)))
  (ecl-operation code arguments))

(fn (ecl-global t) ((path string))
  "Resolve a colon-separated JavaScript global property path."
  (ecl-transfer 0 (list path)))

(fn (ecl-oget t) (object &rest keys)
  "Read nested JavaScript properties from OBJECT using KEYS."
  (ecl-transfer 1 (cons object keys)))

(fn ((setf ecl-oget) t) (value object &rest keys)
  "Assign a JavaScript property through the bridge and return VALUE."
  (ecl-transfer 2 (list* object value keys))
  value)

(fn (ecl-invoke t) (function &rest arguments)
  "Invoke a JavaScript function with the supplied Lisp arguments."
  (ecl-transfer 3 (cons function arguments)))

(fn (ecl-new t) (constructor &rest arguments)
  "Construct a JavaScript object from its constructor and arguments."
  (ecl-transfer 4 (cons constructor arguments)))

(fn (ecl-call-global t) ((path string) &rest arguments)
  "Resolve and invoke a global function without transporting a temporary wrapper."
  (ecl-transfer 7 (cons path arguments)))

(fn (ecl-jsstring string) ((value string))
  "Return a Lisp string for direct Unicode transfer through the ECL bridge."
  value)
(fn (ecl-clstring string) ((value string))
  "Return the directly transferred JavaScript string as a Lisp string." value)
(fn (ecl-clbool boolean) (value)
  "Interpret JavaScript false, null, undefined, zero, and empty strings as false."
  (not (or (member value '(:false :null :undefined))
           (and (numberp value) (zerop value))
           (and (stringp value) (zerop (length value))))))

(fn (ecl-release-owner (values)) (owner)
  "Release every callback root registered by OWNER without affecting other apps."
  (loop :for id :being :the :hash-keys :of *ecl-roots*
        :using (:hash-value entry)
        :when (eq owner (cdr entry))
        :do (ecl-operation 6 (list id))
        (remhash id *ecl-roots*))
  (values))

(fn (ecl-release-root boolean) ((id integer))
  "Remove one callback root and report whether it was present."
  (remhash id *ecl-roots*))

(fn (ecl-dispatch boolean) ((id integer) (arguments list))
  "Invoke a rooted Lisp callback and report failures across the JavaScript boundary."
  (let* ((entry (gethash id *ecl-roots*))
         (*ecl-owner* (cdr entry)))
    (handler-case
        (progn (when entry
                 (apply (car entry) arguments)) t)
      (serious-condition (condition)
        (format *error-output* "~&LUI browser callback: ~A~%" condition)
        nil))))
