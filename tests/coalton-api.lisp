(defpackage #:%lui.tests.coalton-api
  (:use #:cl)
  (:export #:run-tests))
(in-package #:%lui.tests.coalton-api)

(defun binding (name)
  (or (find-symbol (string-upcase name) :lui.coalton)
      (error "Missing Coalton binding ~A" name)))

(defun invoke (name &rest arguments)
  "Call a compiled native binding with its complete Lisp argument list."
  (funcall (symbol-function (binding name)) arguments))

(defun audit-api ()
  "Require a compiled binding for every entry in the generated public manifest."
  (with-open-file (input "tests/coalton-api.tsv")
    (loop :for line := (read-line input nil) :while line :do
      (destructuring-bind (package name kind group target)
          (uiop:split-string line :separator '(#\Tab))
        (let ((symbol (find-symbol name (find-package (string-upcase package)))))
          (assert symbol)
          (cond
            ((member kind '("function" "variable" "macro") :test #'equal)
             (assert (or (fboundp (binding target))
                         (macro-function (binding target)))))
            (t (eval (binding target))))
          ;; Browser providers are supplied by ECL/WebAssembly, not the host.
          (when (and (equal kind "function") (not (equal group "web")))
            (assert (fboundp symbol)))
          (when (and (equal kind "function") (fboundp (list 'setf symbol)))
            (assert (fboundp (binding (concatenate 'string "set-" target)))))))))
  (with-open-file (input "tests/coalton-setters.txt")
    (loop :for line := (read-line input nil) :while line :do
      (destructuring-bind (package name)
          (uiop:split-string line :separator '(#\:))
        (assert (fboundp
                 (list 'setf
                       (find-symbol name (string-upcase package))))))))
  (format t "Coalton native API coverage passed.~%"))

(defstruct (recording-renderer (:include lui.protocols:renderer))
  (calls nil :type list))
(defmethod lui.protocols:renderer-polygons
    ((renderer recording-renderer) paths color alpha)
  (push (list paths color alpha) (recording-renderer-calls renderer))
  (values))

(defun test-protocols ()
  (let* ((renderer (make-recording-renderer))
         (box (first (invoke "native-ui-box-make" :x 1 :y 2 :width 30 :height 40)))
         (draw (coalton:coalton
                (lui.coalton:native-callback
                 (coalton:fn (arguments)
                   (coalton:lisp (coalton:List lui.coalton:Native) (arguments)
                     (assert (null arguments))
                     (invoke "native-protocol-renderer-surface"
                             renderer box 0 "#123456" 1)))))))
    (assert (null (invoke "native-protocol-renderer-call-with-frame" renderer draw)))
    (assert (= 1 (length (recording-renderer-calls renderer))))
    (assert (equal '("#123456" 1) (rest (first (recording-renderer-calls renderer)))))
    (assert (equal '(1) (invoke "native-ui-box-x" box))))
  (let ((event (first (invoke "native-protocol-event-make"
                              :kind :key :key lui.key:enter :modifiers 1))))
    (assert (equal '(lui.key:enter) (invoke "native-ui-event-key" event)))
    (assert (equal '(1) (invoke "native-ui-event-modifiers" event)))))

(defvar *callback-count* 0)
(defun test-retained ()
  (let* ((*callback-count* 0)
         (callback (coalton:coalton
                    (lui.coalton:native-draw
                     (coalton:fn (coalton:_)
                       (coalton:lisp coalton:Unit ()
                         (incf *callback-count*) coalton:Unit)))))
         (label (first (invoke "native-retained-make-label" "before")))
         (button (first (invoke "native-retained-make-button" "Act"
                                :id :action :on-activate callback)))
         (children (make-array 2 :element-type 'lui.retained:node
                                 :initial-contents (list label button)))
         (tree (first (invoke "native-retained-make-column" :children children)))
         (context (lui:make-terminal-context)))
    (funcall (symbol-function (binding "set-native-retained-label-text"))
             "after" (list label))
    (assert (equal '("after") (invoke "native-retained-label-text" label)))
    (flet ((frame (&optional events)
             (lui:call-with-frame context 80 24
               (lambda () (invoke "native-retained-draw" tree)) :events events)))
      (frame)
      (assert (search "after" (first (invoke "native-ui-render-terminal" context))))
      (let ((id nil))
        (lui:walk-elements (lui:context-root context)
          (lambda (element)
            (let ((widget (lui:element-content element)))
              (when (and (lui:widget-p widget)
                         (eq :button (lui:widget-kind widget)))
                (setf id (lui:element-id element))))))
        (assert id)
        (frame (vector (lui:event-make :kind :activate :id id)))
        (assert (= 1 *callback-count*))))
    (funcall (symbol-function (binding "set-native-retained-visible-p"))
             nil (list label))
    (assert (equal '(nil) (invoke "native-retained-visible-p" label)))))

(defun test-scope-and-values ()
  (let ((original lui.font:*font-path*)
        (observed nil))
    (handler-case
        (coalton:coalton
         (lui.coalton:with-native-font-font-path
          (lui.coalton:native "temporary.ttf")
          (coalton:fn (coalton:_)
            (coalton:lisp coalton:Unit ()
              (setf observed (equal lui.font:*font-path* "temporary.ttf"))
              (error "Unwind scope")))))
      (error () nil))
    (assert observed)
    (assert (equal original lui.font:*font-path*)))
  (let ((callback (coalton:coalton
                   (lui.coalton:native-callback
                    (coalton:fn (arguments) arguments)))))
    (assert (equal '(nil 7 "text")
                   (multiple-value-list (funcall callback nil 7 "text")))))
  (let ((context (lui:make-terminal-context)))
    (invoke "native-ui-set-debugger-enabled" t :context context)
    (assert (equal '(t) (invoke "native-ui-debugger-enabled-p" context)))))

(defun test-pdf ()
  (let ((path (merge-pathnames "build/coalton-bindings.pdf" (uiop:getcwd))))
    (invoke "native-backend-render-pdf"
            (lambda () (lui:label "Coalton PDF binding")) path :kind :immediate)
    (assert (probe-file path))
    (assert (search "Coalton PDF binding"
                    (uiop:run-program (list "pdftotext" (namestring path) "-")
                                      :output :string)))))

(defun run-tests ()
  (audit-api)
  (test-protocols)
  (test-retained)
  (test-scope-and-values)
  (test-pdf)
  (format t "Coalton protocol, retained, terminal, debug, font and PDF tests passed.~%"))
