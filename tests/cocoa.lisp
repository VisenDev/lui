(defpackage #:%lui.tests.cocoa
  (:use #:cl #:lui.protocols #:lui)
  (:export #:run-tests))

(in-package #:%lui.tests.cocoa)

(fn (rect-values list) (rect)
  (let ((origin (sb-alien:slot rect 'lui.backend:origin))
        (size (sb-alien:slot rect 'lui.backend:cocoa-size)))
    (list (sb-alien:slot origin 'lui.backend:x)
          (sb-alien:slot origin 'lui.backend:y)
          (sb-alien:slot size 'lui.backend:width)
          (sb-alien:slot size 'lui.backend:height))))

(fn test-layout-and-encoding ()
  (assert (= 1 (sb-alien:alien-size lui.backend:cocoa-objc-bool :bytes)))
  (assert (= 16 (sb-alien:alien-size point :bytes)))
  (assert (= 16 (sb-alien:alien-size lui.backend:cocoa-size :bytes)))
  (assert (= 32 (sb-alien:alien-size lui.backend:cocoa-rect :bytes)))
  (lui.backend:cocoa-with-rect (rect -1.25 2.5 300 400)
    (assert (equal (rect-values rect) '(-1.25d0 2.5d0 300d0 400d0)))
    (let ((address (sb-alien:alien-sap rect)))
      (loop :for offset :from 0 :by 8
            :for value :in '(-1.25d0 2.5d0 300d0 400d0)
            :do (assert (= value (sb-sys:sap-ref-double address offset))))))
  ;; NSString's UTF8String contract must not depend on the host locale.
  (assert (= 8 (sb-alien:alien-funcall
                (sb-alien:extern-alien "strlen"
                  (function sb-alien:unsigned-long lui.backend:cocoa-utf8-string))
                "λ日本"))))

(fn test-message-abi-selection ()
  (dolist (architecture '(:x86-64 :arm64))
    (let* ((*features* (cons architecture
                             (set-difference *features* '(:x86-64 :arm64))))
           (rect (macroexpand-1
                  '(lui.backend:cocoa-message lui.backend:cocoa-rect receiver "bounds")))
           (point (macroexpand-1
                   '(lui.backend:cocoa-message point receiver
                     "convertPoint:fromView:"
                     point location lui.backend:cocoa-object parent))))
      (assert (string= (second (second rect))
                       (if (eq architecture :x86-64)
                           "objc_msgSend_stret" "objc_msgSend")))
      (assert (string= "objc_msgSend" (second (second point))))
      (assert (equal (third (second point))
                     '(function point lui.backend:cocoa-object
                       lui.backend:cocoa-object point
                       lui.backend:cocoa-object)))))
  (assert (handler-case
              (progn
                (macroexpand-1 '(lui.backend:cocoa-message lui.backend:cocoa-object
                                 receiver "bad:" lui.backend:cocoa-object))
                nil)
            (error () t))))

(fn test-struct-call-abi ()
  ;; Exercise real native argument AND return conventions without AppKit or
  ;; a helper library: SBCL invokes its own C-callable entry points by value.
  (let ((calls 0))
    (sb-alien:with-alien-callable
        ((echo-rect lui.backend:cocoa-rect
                    ((receiver lui.backend:cocoa-object)
                     (selector lui.backend:cocoa-object)
                     (rect lui.backend:cocoa-rect))
                    (assert (= 17 (sb-sys:sap-int receiver)))
                    (assert (= 23 (sb-sys:sap-int selector)))
                    (incf calls)
                    rect)
         (echo-point point ((point point))
                     (incf calls)
                     point))
      (lui.backend:cocoa-with-rect (rect 1.25 -2.5 640 480)
        (let ((returned
               (sb-alien:alien-funcall echo-rect
                                       (sb-sys:int-sap 17)
                                       (sb-sys:int-sap 23) rect)))
          (assert (equal (rect-values returned)
                         '(1.25d0 -2.5d0 640d0 480d0)))))
      (sb-alien:with-alien ((point point))
        (setf (sb-alien:slot point 'lui.backend:x) 3.75d0
              (sb-alien:slot point 'lui.backend:y) -4.5d0)
        (let ((returned (sb-alien:alien-funcall echo-point point)))
          (assert (= 3.75d0 (sb-alien:slot returned 'lui.backend:x)))
          (assert (= -4.5d0 (sb-alien:slot returned 'lui.backend:y))))))
    (assert (= calls 2))))

(fn test-callback-boundary ()
  (let* ((view (sb-sys:int-sap 31))
         (context (make-context))
         (lui.backend:*cocoa-app*
          (lui.backend:cocoa-make-cocoa-app :view view :context context)))
    ;; The native delegate only queues the request; user code runs later.
    (setf (context-on-close context)
          (lambda () (error "Guard ran inside foreign callback")))
    (assert (zerop
             (sb-alien:alien-funcall
              (sb-alien:alien-callable-function 'lui.backend:window-should-close)
              view (sb-sys:int-sap 0) view)))
    (assert (context-close-requested-p context))
    (setf (context-close-requested-p context) nil
          (context-on-close context) nil)
    (lui.backend:cocoa-with-rect (dirty 0 0 10 10)
      ;; Display before the first frame and after disposal must be harmless.
      (sb-alien:alien-funcall
       (sb-alien:alien-callable-function
        'lui.backend:draw-view)
       view (sb-sys:int-sap 0) dirty)
      (assert (null (lui.backend:cocoa-app-error lui.backend:*cocoa-app*)))
      (let ((lui.backend:*cocoa-app* nil))
        (sb-alien:alien-funcall
         (sb-alien:alien-callable-function
          'lui.backend:draw-view)
         view (sb-sys:int-sap 0) dirty))
      (call-with-frame context 10 10 (lambda () (values)))
      (let ((lookup (symbol-function 'lui.backend:cocoa-objc-class)))
        (unwind-protect
             (progn
               (setf (symbol-function 'lui.backend:cocoa-objc-class)
                     (lambda (name)
                       (declare (ignore name))
                       (error "Synthetic draw callback failure.")))
               (sb-alien:alien-funcall
                (sb-alien:alien-callable-function
                 'lui.backend:draw-view)
                view (sb-sys:int-sap 0) dirty)
               (assert (typep (lui.backend:cocoa-app-error lui.backend:*cocoa-app*)
                              'error))
               (setf (lui.backend:cocoa-app-error lui.backend:*cocoa-app*) nil
                     (symbol-function 'lui.backend:cocoa-objc-class)
                     (lambda (name)
                       (declare (ignore name))
                       (throw 'escaped :unsafe)))
               (assert
                (eq :contained
                    (catch 'escaped
                      (sb-alien:alien-funcall
                       (sb-alien:alien-callable-function
                        'lui.backend:draw-view)
                       view (sb-sys:int-sap 0) dirty)
                      :contained)))
               (assert (typep (lui.backend:cocoa-app-error lui.backend:*cocoa-app*)
                              'error)))
          (setf (symbol-function 'lui.backend:cocoa-objc-class) lookup))))
    (assert (= 1 (sb-alien:alien-funcall
                  (sb-alien:alien-callable-function 'lui.backend:flipped)
                  view (sb-sys:int-sap 0))))))

(fn test-float-boundaries ()
  (let ((original (sb-int:get-floating-point-modes))
        (lookup (symbol-function 'lui.backend:cocoa-objc-class))
        (traps '(:invalid :divide-by-zero :overflow :underflow :inexact)))
    (unwind-protect
         (progn
           (sb-int:set-floating-point-modes
            :traps traps :current-exceptions nil :accrued-exceptions nil)
           (let ((before (sb-int:get-floating-point-modes)))
             (sb-alien:with-alien-callable
                 ((divide sb-alien:double
                          ((numerator sb-alien:double)
                           (denominator sb-alien:double))
                          (/ numerator denominator)))
               (lui.backend:cocoa-with-cocoa-float-mode
                 (assert (null (intersection
                                traps (getf (sb-int:get-floating-point-modes)
                                            :traps))))
                 ;; This actually crosses a native C calling boundary.
                 (assert (sb-ext:float-infinity-p
                          (sb-alien:alien-funcall divide 1d0 0d0)))
                 (sb-int:set-floating-point-modes :rounding-mode :zero)))
             (assert (equal before (sb-int:get-floating-point-modes)))
             (assert (eq :escaped
                         (catch 'exit-float-test
                           (lui.backend:cocoa-with-cocoa-float-mode
                             (sb-int:set-floating-point-modes
                              :rounding-mode :zero)
                             (throw 'exit-float-test :escaped)))))
             (assert (equal before (sb-int:get-floating-point-modes)))
             (let* ((observed nil)
                    (view (sb-sys:int-sap 51))
                    (context (make-context))
                    (lui.backend:*cocoa-app*
                     (lui.backend:cocoa-make-cocoa-app :view view :context context)))
               (call-with-frame context 1 1 (lambda () (values)))
               (setf (symbol-function 'lui.backend:cocoa-objc-class)
                     (lambda (name)
                       (declare (ignore name))
                       (setf observed (sb-int:get-floating-point-modes))
                       (sb-int:set-floating-point-modes :rounding-mode :zero)
                       (error "Synthetic native callback failure.")))
               (lui.backend:cocoa-with-rect (dirty 0 0 1 1)
                 (sb-alien:alien-funcall
                  (sb-alien:alien-callable-function 'lui.backend:draw-view)
                  view (sb-sys:int-sap 0) dirty))
               (assert observed)
               (assert (null (intersection traps (getf observed :traps))))
               (assert (equal before (sb-int:get-floating-point-modes))))))
      (setf (symbol-function 'lui.backend:cocoa-objc-class) lookup)
      (apply #'sb-int:set-floating-point-modes original))))

(fn test-window-routing ()
  (let ((target (sb-sys:int-sap 41))
        (other (sb-sys:int-sap 42))
        (null (sb-sys:int-sap 0)))
    (assert (lui.backend:cocoa-input-for-window-p 10 (sb-sys:int-sap 41) target))
    (assert (lui.backend:cocoa-input-for-window-p 22 target target))
    (assert (lui.backend:cocoa-input-for-window-p 9 target target))
    (assert (null (lui.backend:cocoa-input-for-window-p 1 other target)))
    (assert (null (lui.backend:cocoa-input-for-window-p 15 target target)))
    (assert (null (lui.backend:cocoa-input-for-window-p 10 null null)))))

(fn test-pointer-state ()
  (assert (= 1 (lui.backend:cocoa-pointer-buttons 6 0)))
  (assert (= 0 (lui.backend:cocoa-pointer-buttons 5 1)))
  (assert (= 0 (lui.backend:cocoa-pointer-buttons 2 1)))
  (assert (= 1 (lui.backend:cocoa-pointer-buttons 9 1)))
  (let ((lui.backend:*cocoa-app* (lui.backend:cocoa-make-cocoa-app :focused-p t :buttons
            1)))
    (let ((event (lui.backend:cocoa-focus-event nil)))
      (assert (eq :cancel (event-kind event)))
      (assert (zerop (event-buttons event)))
      (assert (zerop (lui.backend:cocoa-app-buttons lui.backend:*cocoa-app*))))
    (assert (null (lui.backend:cocoa-focus-event nil)))
    (assert (null (lui.backend:cocoa-focus-event t)))
    (assert (lui.backend:cocoa-focus-event nil))))

(fn test-key-input ()
  (assert (eq lui.protocols:key-kb-menu
              (event-key (lui.backend:cocoa-key-input 110 0 ""))))
  (assert (event-shortcut-p
           (lui.backend:cocoa-key-input 109 #x20000 "")
           lui.protocols:key-f10 :shift t))
  (assert (eq lui.protocols:key-backward
              (event-key (lui.backend:cocoa-key-input 48 #x20000 ""))))
  (assert (eq :activate
              (event-kind (lui.backend:cocoa-key-input
                           49 0 " " nil " " t))))
  (assert (equal " "
                 (event-value (lui.backend:cocoa-key-input 49 0 " " t))))
  (assert (equal "resizeLeftRightCursor"
                 (lui.backend:cocoa-cursor-selector :resize-horizontal)))
  (assert (equal "resizeUpDownCursor"
                 (lui.backend:cocoa-cursor-selector :resize-vertical)))
  (assert (equal "operationNotAllowedCursor"
                 (lui.backend:cocoa-cursor-selector :not-allowed)))
  (assert (eq lui.protocols:key-home
              (event-key (lui.backend:cocoa-key-input 0 #x40000 "a" t))))
  (assert (eq lui.protocols:key-kill-end
              (event-key (lui.backend:cocoa-key-input 40 #x40000 "k" t))))
  (assert (eq lui.protocols:key-word-left
              (event-key (lui.backend:cocoa-key-input 11 #x80000 "b" t))))
  (assert (null (lui.backend:cocoa-key-input
                 0 #x40000 (string (code-char 1)))))
  (assert (event-shortcut-p
           (lui.backend:cocoa-key-input 0 #x100000 "a")
           lui.protocols:key-a :primary t))

  (assert (eq lui.protocols:key-shift-left
              (event-key (lui.backend:cocoa-key-input 123 #x20000 "" t))))
  (assert (eq lui.protocols:key-shift-right
              (event-key (lui.backend:cocoa-key-input 124 #x20000 "" t))))
  (assert (eq lui.protocols:key-select-all
              (event-key (lui.backend:cocoa-key-input 0 #x100000 "a" t))))
  (assert (event-shortcut-p
           (lui.backend:cocoa-key-input 6 #x120000 "Z" nil "z")
           lui.protocols:key-z :primary t :shift t))
  (assert (eq :activate (event-kind (lui.backend:cocoa-key-input 76 0 ""))))
  (assert (string= "λ日本"
                   (event-value (lui.backend:cocoa-key-input 0 0 "λ日本"))))
  (assert (eq lui.protocols:key-escape
              (event-key (lui.backend:cocoa-key-input 53 0 ""))))
  (assert (eq lui.protocols:key-copy
              (event-key (lui.backend:cocoa-key-input 8 #x100000 "c")))))

#+darwin
(fn test-macos-runtime ()
  ;; This branch is a real AppKit smoke test, run only on macOS's main thread.
  (unless (sb-thread:main-thread-p)
    (error "Run the Cocoa runtime tests on the main thread."))
  (lui.backend:cocoa-with-cocoa-float-mode
    (sb-alien:load-shared-object
     "/System/Library/Frameworks/AppKit.framework/AppKit")
    (let ((pool (lui.backend:cocoa-message
                 lui.backend:cocoa-object
                 (lui.backend:cocoa-message
                  lui.backend:cocoa-object
                  (lui.backend:cocoa-objc-class "NSAutoreleasePool") "alloc")
                 "init")))
      (unwind-protect
           (progn
             (let ((string (lui.backend:cocoa-ns-string "λ日本")))
               (assert (string= "λ日本"
                                (lui.backend:cocoa-message lui.backend:cocoa-utf8-string
                                                    string "UTF8String"))))
             (lui.backend:cocoa-with-rect (rect 1.25 2.5 30 40)
               (let* ((path
                       (lui.backend:cocoa-message
                        lui.backend:cocoa-object
                        (lui.backend:cocoa-objc-class "NSBezierPath")
                        "bezierPathWithRect:" lui.backend:cocoa-rect rect))
                      (bounds (lui.backend:cocoa-message lui.backend:cocoa-rect
                                                  path "bounds")))
                 (assert (equal (rect-values bounds)
                                '(1.25d0 2.5d0 30d0 40d0))))))
        (lui.backend:cocoa-message sb-alien:void pool "drain"))))
  (asdf:load-system "lui/demo")
(asdf:load-system "lui/graphics")
  (let ((frames 0) (draw (uiop:symbol-call :%lui.example.demo :make-demo)))
    (let ((context
           (run (lambda ()
                  (incf frames)
                  (funcall draw))
                :backend :cocoa :interactive nil)))
      (assert (= frames 1))
      (assert (plusp (box-width (element-box (context-root context)))))
      (assert (plusp (box-height (element-box (context-root context))))))))

#+linux
(fn test-stacktrace-guard ()
  ;; Isolate fake Objective-C symbols from the parent and real AppKit smoke.
  (let* ((root (asdf:system-source-directory "lui"))
         (library (merge-pathnames "build/cocoa-stacktrace-test.so" root)))
    (ensure-directories-exist library)
    (uiop:run-program
     (list (or (uiop:getenv "CC") "cc") "-shared" "-fPIC" "-std=c99"
           "-Wall" "-Wextra" "-Werror"
           (namestring (merge-pathnames "tests/fixtures/cocoa-stacktrace.c"
                                        root)) "-o" (namestring library)))
    (uiop:run-program
     (list (namestring sb-ext:*runtime-pathname*) "--noinform"
           "--disable-debugger" "--script" "tests/cocoa-stacktrace.lisp"
           (namestring library))
     :directory root :output t :error-output t)))

(fn run-tests ()
  (test-layout-and-encoding)
  (test-message-abi-selection)
  (test-struct-call-abi)
  (test-callback-boundary)
  (test-key-input)
  (test-pointer-state)
  (test-window-routing)
  (test-float-boundaries)
  #+linux (test-stacktrace-guard)
  #+darwin (test-macos-runtime)
  (format t "Cocoa ABI/callback/input tests passed.~%")
  #-darwin (format t "AppKit runtime smoke skipped: macOS unavailable.~%")
  #+darwin (format t "Cocoa native shared demo smoke test passed.~%"))

(run-tests)
