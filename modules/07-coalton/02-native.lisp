(in-package #:lui.coalton)

(cl:define-condition native-conversion-error (cl:type-error) ()
  (:documentation "A value cannot be converted at the Coalton boundary."))

;; Native preserves heterogeneous public Lisp values without inventing a
;; second widget/renderer model. Conversions out of Native are checked.
(coalton-toplevel
  (repr :native cl:t)
  (define-type Native "An opaque Lisp value at the complete native API boundary.")
  (declare native (:a -> Native))
  (define (native value)
    "Embed a Coalton value with its existing Lisp representation."
    (lisp Native (value) value))
  (declare native-nil Native)
  (define native-nil "The Lisp NIL value." (lisp Native () cl:nil))
  (declare native-keyword (String -> Native))
  (define (native-keyword name)
    "Find an existing keyword; define custom keyword literals in application code.
Unknown names signal NATIVE-CONVERSION-ERROR. Spelling is case-insensitive."
    (lisp Native (name)
      (cl:or (cl:find-symbol (cl:string-upcase name) :keyword)
             (cl:error 'native-conversion-error :datum name
                       :expected-type 'cl:keyword))))
  (declare native-list (List Native -> Native))
  (define (native-list values)
    "Embed a heterogeneous Lisp list (including plists and drawing commands)."
    (lisp Native (values) values))
  (declare native-vector (Native -> List Native -> Native))
  (define (native-vector element-type values)
    "Construct a vector with an explicit Lisp element type."
    (lisp Native (element-type values)
      (cl:make-array (cl:length values) :element-type element-type
                     :initial-contents values)))
  (declare native-callback ((List Native -> List Native) -> Native))
  (define (native-callback function)
    "Adapt any callback arity and preserve all Lisp return values."
    (lisp Native (function)
      (cl:lambda (cl:&rest arguments)
        (cl:values-list (call-coalton-function function arguments)))))
  (declare native-draw ((Unit -> Unit) -> Native))
  (define (native-draw draw)
    "Adapt a drawing callback to a Lisp function returning no values."
    (lisp Native (draw)
      (cl:lambda () (call-coalton-function draw Unit) (cl:values))))
  (declare native-string (Native -> Optional String))
  (define (native-string value)
    "Check and extract a Lisp string."
    (lisp (Optional String) (value)
      (cl:if (cl:stringp value) (call-coalton-function Some value) None)))
  (declare native-number (Native -> Optional Double-Float))
  (define (native-number value)
    "Check a real Lisp number and convert it to double precision."
    (lisp (Optional Double-Float) (value)
      (cl:if (cl:realp value)
             (call-coalton-function Some (cl:coerce value 'cl:double-float))
             ;; else
             None)))
  (declare native-boolean (Native -> Boolean))
  (define (native-boolean value)
    "Apply Common Lisp generalized boolean semantics."
    (lisp Boolean (value) (cl:not (cl:null value))))
  (declare native-elements (Native -> List Native))
  (define (native-elements value)
    "Copy a native sequence to a Coalton list; reject non-sequences."
    (lisp (List Native) (value) (cl:coerce value 'cl:list))))

(cl:defmacro define-native-function (name target cl:&optional setter)
  "Define a named native binding, preserving arguments and all return values."
  `(coalton-toplevel
     (declare ,name (List Native -> List Native))
     (define (,name arguments)
       ,(cl:format cl:nil "Call ~S with Lisp arguments; preserve all values." target)
       (lisp (List Native) (arguments)
         (cl:multiple-value-list (cl:apply (cl:function ,target) arguments))))
     ,@(cl:when setter
         `((declare ,setter (Native -> List Native -> Native))
           (define (,setter value arguments)
             ,(cl:format cl:nil "Set the public ~S place." target)
             (lisp Native (value arguments)
               (cl:apply (cl:function (cl:setf ,target)) value arguments)))))))

(cl:defmacro define-native-variable (name target setter scope)
  "Bind a public special variable with read, write and dynamic scope operations."
  `(coalton-toplevel
     (declare ,name (Unit -> Native))
     (define (,name _)
       ,(cl:format cl:nil "Read ~S at call time." target)
       (lisp Native () ,target))
     (declare ,setter (Native -> Unit))
     (define (,setter value)
       ,(cl:format cl:nil "Assign ~S." target)
       (lisp Unit (value) (cl:setf ,target value) Unit))
     (declare ,scope (Native -> (Unit -> :a) -> :a))
     (define (,scope value draw)
       ,(cl:format cl:nil "Dynamically bind ~S with unwind-safe restoration." target)
       (lisp :a (value draw)
         (cl:let ((,target value)) (call-coalton-function draw Unit))))))

(cl:defmacro define-native-constant (name target)
  "Expose a public Lisp constant without copying its identity."
  `(coalton-toplevel
     (declare ,name Native)
     (define ,name ,(cl:format cl:nil "The public ~S constant." target)
       (lisp Native () ,target))))

(cl:defmacro define-native-type (name target predicate)
  "Expose a public type designator and a checked type predicate."
  `(coalton-toplevel
     (declare ,name Native)
     (define ,name ,(cl:format cl:nil "The public ~S type designator." target)
       (lisp Native () (cl:quote ,target)))
     (declare ,predicate (Native -> Boolean))
     (define (,predicate value)
       ,(cl:format cl:nil "Test the public ~S type." target)
       (lisp Boolean (value) (cl:typep value (cl:quote ,target))))))
