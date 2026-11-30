(in-package #:lui.backend)

(sb-alien:define-alien-type cocoa-object sb-alien:system-area-pointer)
;; Objective-C BOOL is signed char on x86-64 and bool on arm64. Both occupy
;; one byte; use numeric 0/1 rather than SBCL's word-sized BOOLEAN alien type.
(sb-alien:define-alien-type cocoa-utf8-string
    (sb-alien:c-string :external-format :utf-8))
(sb-alien:define-alien-type cocoa-objc-bool
    #+arm64 sb-alien:unsigned-char
    #-arm64 sb-alien:char)
(sb-alien:define-alien-type point
    (sb-alien:struct point
                     (x sb-alien:double)
                     (y sb-alien:double)))
(sb-alien:define-alien-type cocoa-size
    (sb-alien:struct cocoa-size
                     (width sb-alien:double)
                     (height sb-alien:double)))
(sb-alien:define-alien-type cocoa-rect
    (sb-alien:struct cocoa-rect
                     (origin point)
                     (cocoa-size cocoa-size)))
(sb-alien:define-alien-type cocoa-range
    (sb-alien:struct cocoa-range
                     (location sb-alien:unsigned-long)
                     (length sb-alien:unsigned-long)))

(defvar *cocoa-selectors* nil)

(fn (cocoa-selector sb-sys:system-area-pointer) ((name string))
  "Resolve and cache an Objective-C selector by name."
  (or (and *cocoa-selectors* (gethash name *cocoa-selectors*))
      (let ((value
             (sb-alien:alien-funcall
              (sb-alien:extern-alien "sel_registerName"
                                     (function cocoa-object sb-alien:c-string))
              name)))
        (when *cocoa-selectors* (setf (gethash name *cocoa-selectors*) value))
        value)))

(fn (cocoa-objc-class sb-sys:system-area-pointer) ((name string))
  "Resolve an Objective-C class by name."
  (sb-alien:alien-funcall
   (sb-alien:extern-alien "objc_getClass"
                          (function cocoa-object sb-alien:c-string))
   name))

(fn (cocoa-call-with-cocoa-float-mode (values &rest t)) ((draw function))
  "Call DRAW with floating-point traps masked, restoring all caller modes."
  (let ((modes (sb-int:get-floating-point-modes)))
    (unwind-protect
         (sb-int:with-float-traps-masked
             (:invalid :divide-by-zero :overflow :underflow :inexact)
           (funcall draw))
      ;; Native code may change rounding or flags, even on nonlocal exits.
      (apply #'sb-int:set-floating-point-modes modes))))

(defmacro cocoa-with-cocoa-float-mode (&body body)
  "Run Cocoa operations with floating-point traps masked and restore all caller modes."
  `(cocoa-call-with-cocoa-float-mode (lambda () ,@body)))

(defmacro cocoa-message (result receiver cocoa-selector &rest arguments)
  "Send an Objective-C message using the declared return and argument ABI types."
  (assert (evenp (length arguments)) ()
          "MESSAGE requires alternating foreign types and values.")
  (let ((function
         (if (and (eq result 'cocoa-rect) (member :x86-64 *features*))
             "objc_msgSend_stret"
             ;; else
             "objc_msgSend"))
        (types (loop :for type :in arguments :by #'cddr :collect type))
        (values (loop :for value :in (cdr arguments) :by #'cddr
                      :collect value)))
    ;; SBCL supplies the hidden result pointer for a 32-byte return value.
    ;; Only x86-64's Objective-C dispatch needs the separate stret entry point.
    `(sb-alien:alien-funcall
      (sb-alien:extern-alien ,function
                             (function ,result cocoa-object cocoa-object ,@types))
      ,receiver (cocoa-selector ,cocoa-selector) ,@values)))

(fn (cocoa-call-with-rect (values &rest t))
    ((x real) (y real) (width real) (height real) (draw function))
  "Call DRAW with a temporary native rectangle valid only during the call."
  (sb-alien:with-alien ((rectangle cocoa-rect))
    (setf (sb-alien:slot (sb-alien:slot rectangle 'origin) 'x)
          (float x 1.0d0)
          (sb-alien:slot (sb-alien:slot rectangle 'origin) 'y)
          (float y 1.0d0)
          (sb-alien:slot (sb-alien:slot rectangle 'cocoa-size) 'width)
          (float width 1.0d0)
          (sb-alien:slot (sb-alien:slot rectangle 'cocoa-size) 'height)
          (float height 1.0d0))
    (funcall draw rectangle)))

(defmacro cocoa-with-rect ((name x y width height) &body body)
  "Allocate a temporary native rectangle for the dynamic extent of BODY."
  `(cocoa-call-with-rect ,x ,y ,width ,height (lambda (,name) ,@body)))

(defstruct (cocoa-app (:constructor cocoa-make-cocoa-app) (:copier cocoa-copy-cocoa-app))
  window view renderer context error
  (text-paths (make-hash-table :test 'equal) :type hash-table)
  (shape-paths (make-hash-table :test 'equalp) :type hash-table)
  (pointer-x -1 :type real) (pointer-y -1 :type real)
  (focused-p nil :type boolean)
  (ime-source nil :type (or null text-input))
  (ime-marked nil :type (or null text-composition))
  (ime-events nil :type list)
  (ime-key nil :type (or null event))
  (buttons 0 :type integer))
(defvar *cocoa-app* nil)

(fn (cocoa-null-object-p boolean) (cocoa-object)
  "Test whether an Objective-C object pointer is null."
  (zerop (sb-sys:sap-int cocoa-object)))

(fn (cocoa-same-object-p boolean) (left right)
  "Compare Objective-C object pointer identities."
  (= (sb-sys:sap-int left) (sb-sys:sap-int right)))

(fn (cocoa-require-object sb-sys:system-area-pointer) (cocoa-object (description string))
  "Return a non-null object or signal BACKEND-ERROR describing the failed operation."
  (when (cocoa-null-object-p cocoa-object)
    (error 'backend-error
           :backend :cocoa
           :operation :require-object
           :format-control "Cannot create Cocoa ~A."
           :format-arguments (list description)))
  cocoa-object)

(fn (cocoa-ns-string sb-sys:system-area-pointer) ((text string))
  "Create an autoreleased NSString containing the UTF-8 encoding of TEXT."
  (cocoa-message cocoa-object (cocoa-objc-class "NSString") "stringWithUTF8String:"
           cocoa-utf8-string text))

(fn (cocoa-make-path sb-sys:system-area-pointer) ((contours contours))
  "Build an NSBezierPath from filled polygon contours."
  (let ((path (cocoa-message cocoa-object (cocoa-objc-class "NSBezierPath") "bezierPath")))
    (loop :for contour :across contours :do
          (loop :for (x . y) :across contour :for first := t :then nil
                :do
                (sb-alien:with-alien ((p point))
                  (setf (sb-alien:slot p 'x) (float x 1.0d0)
                        (sb-alien:slot p 'y) (float y 1.0d0))
                  (cocoa-message sb-alien:void path
                           (if first "moveToPoint:" "lineToPoint:")
                           point p)))
          (cocoa-message sb-alien:void path "closePath"))
    path))

(fn (cocoa-color (values)) ((color string) (alpha real))
  "Set the current AppKit drawing color and alpha."
  (let ((rgba (color-components color alpha)))
    (let ((native-color
           (cocoa-message cocoa-object (cocoa-objc-class "NSColor")
                    "colorWithCalibratedRed:green:blue:alpha:"
                    sb-alien:double (float (aref rgba 0) 1.0d0)
                    sb-alien:double (float (aref rgba 1) 1.0d0)
                    sb-alien:double (float (aref rgba 2) 1.0d0)
                    sb-alien:double (float (aref rgba 3) 1.0d0))))
      (cocoa-message sb-alien:void native-color "setFill")))
  (values))

(fn (cocoa-cached-shape sb-sys:system-area-pointer) ((contours contours))
  "Reuse or create a retained native path for CONTOURS."
  (let* ((cache (cocoa-app-shape-paths *cocoa-app*))
         (cached (gethash contours cache)))
    (or cached
        (let ((path (cocoa-make-path contours)))
          ;; Keep stable geometry when animation introduces additional shapes.
          (when (< (hash-table-count cache) 2048)
            (setf (gethash contours cache)
                  (cocoa-message cocoa-object path "retain")))
          path))))

(fn (cocoa-clear-paths hash-table) ((cache hash-table))
  "Release every retained path in CACHE and clear the table."
  (loop :for path :being :the :hash-values :of cache
        :do (cocoa-message sb-alien:void path "release"))
  (clrhash cache))

(fn (cocoa-polygons (values))
    ((contours contours) (color string) (alpha real))
  "Fill cached polygon contours with the specified color and alpha."
  (cocoa-color color alpha)
  (cocoa-message sb-alien:void (cocoa-cached-shape contours) "fill")
  (values))

(defstruct (cocoa-path-renderer (:include renderer) (:constructor cocoa-make-path-renderer) (:copier cocoa-copy-path-renderer))
  (paths (make-array 0 :element-type 'contour :adjustable t :fill-pointer 0)
         :type (vector contour)))
(defmethod renderer-polygons ((renderer cocoa-path-renderer) paths color alpha)
  (declare (ignore color alpha))
  (loop :for path :across paths :do
    (vector-push-extend path (cocoa-path-renderer-paths renderer))))
(defstruct (cocoa-renderer (:include renderer) (:constructor cocoa-make-cocoa-renderer) (:copier cocoa-copy-cocoa-renderer)))
(defmethod renderer-polygons ((renderer cocoa-renderer) paths color alpha)
  (cocoa-polygons paths color alpha))
(defmethod renderer-text ((renderer cocoa-renderer) font text x y color)
  (cocoa-text font text x y color))
(defmethod renderer-clip ((renderer cocoa-renderer) box) (cocoa-clip box))

(fn (cocoa-text (values))
    ((font font) (text string) (x real) (y real) (color string))
  "Paint glyph outlines at a font-baseline using AppKit paths."
  (let* ((cache (cocoa-app-text-paths *cocoa-app*))
         (key (list font (font-size font) text))
         (path (gethash key cache))
         (graphics (cocoa-objc-class "NSGraphicsContext")))
    (unless path
      (when (>= (hash-table-count cache) 256) (cocoa-clear-paths cache))
      (let ((contours (make-array 0 :element-type 'contour :adjustable t
                                  :fill-pointer 0)))
        ;; Reuse the font parser, kerning and geometry of the common renderer.
        (renderer-paint-text
         (cocoa-make-path-renderer :font font :paths contours)
         text 0 0 color)
        (setf path (cocoa-message cocoa-object (cocoa-make-path contours) "retain")
              (gethash (list font (font-size font) (copy-seq text)) cache)
              path)))
    (cocoa-message sb-alien:void graphics "saveGraphicsState")
    (unwind-protect
         (let ((transform
                (cocoa-message cocoa-object (cocoa-objc-class "NSAffineTransform")
                         "transform")))
           (cocoa-message sb-alien:void transform "translateXBy:yBy:"
                    sb-alien:double (float x 1d0)
                    sb-alien:double (float y 1d0))
           (cocoa-message sb-alien:void transform "concat")
           (cocoa-color color 1)
           (cocoa-message sb-alien:void path "fill"))
      (cocoa-message sb-alien:void graphics "restoreGraphicsState")))
  (values))

(fn (cocoa-clip (values)) ((box box))
  "Replace the current AppKit clip with BOX."
  (let ((graphics (cocoa-objc-class "NSGraphicsContext")))
    (cocoa-message sb-alien:void graphics "restoreGraphicsState")
    (cocoa-message sb-alien:void graphics "saveGraphicsState")
    (cocoa-message sb-alien:void
             (cocoa-cached-shape (make-array 1 :element-type 'contour
                                       :initial-element (rounded-polygon box
                                                                         0)))
             "addClip"))
  (values))

(fn (cocoa-callback-true (eql 1)) (view cocoa-selector)
  "Return Objective-C true for view capability callbacks."
  (declare (ignore view cocoa-selector))
  1)

(sb-alien:define-alien-callable flipped cocoa-objc-bool
  ((view cocoa-object) (cocoa-selector cocoa-object))
  (cocoa-with-cocoa-float-mode
      (cocoa-callback-true view cocoa-selector)))

(fn (cocoa-draw-cocoa-view t) (view cocoa-selector dirty)
  "Paint the active LUI frame from the native view's draw callback."
  (declare (ignore cocoa-selector dirty))
  ;; AppKit may draw before a Lisp frame exists or after the app is disposed.
  ;; Both errors and nonlocal exits must stop inside the native callback.
  (let ((completed nil))
    (unwind-protect
         (prog1
             (handler-case
                 (when (and *cocoa-app* (cocoa-app-view *cocoa-app*)
                            (cocoa-same-object-p view (cocoa-app-view *cocoa-app*))
                            (backend-ready-p (cocoa-app-context *cocoa-app*)))
                   (let ((graphics (cocoa-objc-class "NSGraphicsContext")))
                     (cocoa-message sb-alien:void graphics "saveGraphicsState")
                     (unwind-protect
                          (backend-draw (cocoa-app-context *cocoa-app*) (cocoa-app-renderer *cocoa-app*))
                       (cocoa-message sb-alien:void graphics
                                "restoreGraphicsState"))))
               (error (condition)
                 (when *cocoa-app* (setf (cocoa-app-error *cocoa-app*) condition))))
           (setf completed t))
      (unless completed
        (when *cocoa-app*
          (setf (cocoa-app-error *cocoa-app*)
                (make-condition 'simple-error
                                :format-control
                                "Nonlocal exit from a Cocoa draw callback.")))
        (return-from cocoa-draw-cocoa-view nil)))))

(sb-alien:define-alien-callable draw-view sb-alien:void
  ((view cocoa-object) (cocoa-selector cocoa-object) (dirty cocoa-rect))
  (cocoa-with-cocoa-float-mode
      (cocoa-draw-cocoa-view view cocoa-selector dirty)))

(sb-alien:define-alien-callable window-should-close cocoa-objc-bool
  ((delegate cocoa-object) (cocoa-selector cocoa-object) (window cocoa-object))
  (declare (ignore delegate cocoa-selector window))
  ;; Defer application code until we are outside the Objective-C callback.
  (cocoa-with-cocoa-float-mode
    (when (and *cocoa-app* (cocoa-app-context *cocoa-app*))
      (setf (backend-close-requested-p (cocoa-app-context *cocoa-app*)) t))
    0))

(fn (cocoa-install-method (values))
    (class (name string) (function symbol) (signature string))
  "Add a Lisp callback implementation to an Objective-C class with its ABI signature."
  (when (zerop
         (sb-alien:alien-funcall
          (sb-alien:extern-alien "class_addMethod"
                                 (function cocoa-objc-bool cocoa-object cocoa-object cocoa-object
                                           sb-alien:c-string))
          class (cocoa-selector name)
          (sb-alien:alien-sap (sb-alien:alien-callable-function function))
          signature))
    (error 'backend-error
           :backend :cocoa
           :operation :install-method
           :format-control "Cannot install Cocoa method ~A."
           :format-arguments (list name)))
  (values))

(fn (cocoa-ime-call (values &rest t)) ((function function) (fallback t))
  "Contain errors/nonlocal exits and restore FP state at an IME callback boundary."
  (let ((completed nil))
    (unwind-protect
         (handler-case
             (multiple-value-prog1
                 (cocoa-with-cocoa-float-mode (funcall function))
               (setf completed t))
           (error (condition)
             (when *cocoa-app* (setf (cocoa-app-error *cocoa-app*) condition))
             fallback))
      (unless completed (return-from cocoa-ime-call fallback)))))

(fn (cocoa-ime-display string) ()
  "Return the native client's document including its uncommitted marked text."
  (let ((source (cocoa-app-ime-source *cocoa-app*))
        (marked (cocoa-app-ime-marked *cocoa-app*)))
    (cond
      ((null source) "")
      (marked
       (concatenate 'string
         (subseq (text-input-text source) 0 (text-composition-start marked))
         (text-composition-text marked)
         (subseq (text-input-text source) (text-composition-end marked))))
      (t (text-input-text source)))))

(fn (cocoa-ime-range-values (values integer integer)) ((marked-p boolean))
  "Return the client's selected or marked range in UTF-16 units."
  (let ((source (cocoa-app-ime-source *cocoa-app*))
        (marked (cocoa-app-ime-marked *cocoa-app*)))
    (if (and source (or marked (not marked-p)))
        (let* ((text (cocoa-ime-display))
               (start (if marked
                          (+ (text-composition-start marked)
                             (if marked-p 0
                                 (min (text-composition-cursor marked)
                                      (text-composition-anchor marked))))
                          (min (text-input-cursor source)
                               (text-input-anchor source))))
               (end (if marked
                        (+ (text-composition-start marked)
                           (if marked-p (length (text-composition-text marked))
                               (max (text-composition-cursor marked)
                                    (text-composition-anchor marked))))
                        (max (text-input-cursor source)
                             (text-input-anchor source))))
               (offset (text-encoding-offset text start :utf-16)))
          (values offset (- (text-encoding-offset text end :utf-16) offset)))
        ;; else
        (values #x7fffffffffffffff 0))))

(fn (cocoa-ime-replacement (values integer integer string integer))
    ((text string) (location integer) (count integer))
  "Translate a presented UTF-16 replacement, preserving unreplaced marked text.
Return model bounds, the complete replacement, and its inserted-text offset."
  (let* ((source (cocoa-app-ime-source *cocoa-app*))
         (marked (cocoa-app-ime-marked *cocoa-app*))
         (display (cocoa-ime-display))
         (start (if (= location #x7fffffffffffffff)
                    (if marked (text-composition-start marked)
                        (min (text-input-cursor source)
                             (text-input-anchor source)))
                    (text-encoding-index display location :utf-16)))
         (end (if (= location #x7fffffffffffffff)
                  (if marked (+ start (length (text-composition-text marked)))
                      (max (text-input-cursor source) (text-input-anchor source)))
                  (text-encoding-index display (+ location count) :utf-16))))
    (unless (and start end)
      (error 'backend-error :backend :cocoa :operation :composition-range
             :format-control "IME replacement splits a UTF-16 character."))
    (if marked
        (let* ((mark-start (text-composition-start marked))
               (mark-end (+ mark-start (length (text-composition-text marked))))
               (left (min start mark-start))
               (right (max end mark-end)))
          (values left
                  (+ (text-composition-end marked) (- right mark-end))
                  (concatenate 'string (subseq display left start) text
                               (subseq display end right))
                  (- start left)))
        ;; else
        (values start end text 0))))

(fn (cocoa-ime-update (values))
    ((phase symbol) (text string) (location integer) (count integer)
     (cursor integer) (selection-length integer))
  "Queue one NSTextInputClient edit without changing the application model."
  (when (and (eq phase :preedit) (zerop (length text)))
    (setf phase :cancel))
  (let ((source (cocoa-app-ime-source *cocoa-app*)))
    (when source
      (multiple-value-bind (start end replacement prefix)
          (cocoa-ime-replacement text location count)
        (let ((at (text-encoding-index text cursor :utf-16))
              (to (text-encoding-index text (+ cursor selection-length) :utf-16)))
          (when (and at to)
            (let ((update (text-composition-make
                           :source source :phase phase :text replacement
                           :start start :end end :cursor (+ prefix at)
                           :anchor (+ prefix to))))
              (push (event-make :kind :composition :id (text-input-id source)
                               :value update)
                    (cocoa-app-ime-events *cocoa-app*))
              (setf (cocoa-app-ime-marked *cocoa-app*)
                    (when (eq phase :preedit) update))
              (when (eq phase :commit)
                (let ((next (text-input-replace source start end replacement)))
                  ;; Preserved marked suffixes follow the committed selection.
                  (setf (text-input-cursor next) (+ start prefix at)
                        (text-input-anchor next) (+ start prefix to)
                        (cocoa-app-ime-source *cocoa-app*) next)))))))))
  (values))

(fn (cocoa-ime-string string) ((object sb-sys:system-area-pointer))
  "Read NSString or NSAttributedString supplied by the native input method."
  (when (plusp (cocoa-message cocoa-objc-bool object "isKindOfClass:"
                            cocoa-object (cocoa-objc-class "NSAttributedString")))
    (setf object (cocoa-message cocoa-object object "string")))
  (or (cocoa-message cocoa-utf8-string object "UTF8String") ""))

(sb-alien:define-alien-callable cocoa-ime-has-mark cocoa-objc-bool
  ((view cocoa-object) (selector cocoa-object))
  (declare (ignore view selector))
  (if (and *cocoa-app* (cocoa-app-ime-marked *cocoa-app*)) 1 0))

(sb-alien:define-alien-callable cocoa-ime-mark-range cocoa-range
  ((view cocoa-object) (selector cocoa-object))
  (declare (ignore view selector))
  (sb-alien:with-alien ((range cocoa-range))
    (setf (sb-alien:slot range 'location) #x7fffffffffffffff
          (sb-alien:slot range 'length) 0)
    (cocoa-ime-call
     (lambda ()
       (multiple-value-bind (start count) (cocoa-ime-range-values t)
         (setf (sb-alien:slot range 'location) start
               (sb-alien:slot range 'length) count))) nil)
    range))

(sb-alien:define-alien-callable cocoa-ime-selection cocoa-range
  ((view cocoa-object) (selector cocoa-object))
  (declare (ignore view selector))
  (sb-alien:with-alien ((range cocoa-range))
    (setf (sb-alien:slot range 'location) #x7fffffffffffffff
          (sb-alien:slot range 'length) 0)
    (cocoa-ime-call
     (lambda ()
       (multiple-value-bind (start count) (cocoa-ime-range-values nil)
         (setf (sb-alien:slot range 'location) start
               (sb-alien:slot range 'length) count))) nil)
    range))

(sb-alien:define-alien-callable cocoa-ime-set-mark sb-alien:void
  ((view cocoa-object) (selector cocoa-object) (text cocoa-object)
   (selection cocoa-range) (replacement cocoa-range))
  (declare (ignore view selector))
  (cocoa-ime-call
   (lambda ()
     (cocoa-ime-update :preedit (cocoa-ime-string text)
       (sb-alien:slot replacement 'location) (sb-alien:slot replacement 'length)
       (sb-alien:slot selection 'location) (sb-alien:slot selection 'length))) nil))

(sb-alien:define-alien-callable cocoa-ime-insert sb-alien:void
  ((view cocoa-object) (selector cocoa-object) (text cocoa-object)
   (replacement cocoa-range))
  (declare (ignore view selector))
  (cocoa-ime-call
   (lambda ()
     (let ((value (cocoa-ime-string text)))
       (cocoa-ime-update :commit value
         (sb-alien:slot replacement 'location) (sb-alien:slot replacement 'length)
         (text-encoding-offset value (length value) :utf-16) 0))) nil))

(sb-alien:define-alien-callable cocoa-ime-unmark sb-alien:void
  ((view cocoa-object) (selector cocoa-object))
  (declare (ignore view selector))
  (cocoa-ime-call
   (lambda ()
     (let ((marked (cocoa-app-ime-marked *cocoa-app*)))
       (when marked
         (let ((text (text-composition-text marked)))
           (cocoa-ime-update :commit text #x7fffffffffffffff 0
             (text-encoding-offset text (length text) :utf-16) 0))))) nil))

(sb-alien:define-alien-callable cocoa-ime-attributes cocoa-object
  ((view cocoa-object) (selector cocoa-object))
  (declare (ignore view selector))
  (cocoa-ime-call
   (lambda () (cocoa-message cocoa-object (cocoa-objc-class "NSArray") "array"))
   (sb-sys:int-sap 0)))

(sb-alien:define-alien-callable cocoa-ime-command sb-alien:void
  ((view cocoa-object) (selector cocoa-object) (command cocoa-object))
  (declare (ignore view selector command))
  (cocoa-ime-call
   (lambda ()
     (when (cocoa-app-ime-key *cocoa-app*)
       (push (cocoa-app-ime-key *cocoa-app*) (cocoa-app-ime-events *cocoa-app*))
       (setf (cocoa-app-ime-key *cocoa-app*) nil))) nil))

(sb-alien:define-alien-callable cocoa-ime-character sb-alien:unsigned-long
  ((view cocoa-object) (selector cocoa-object) (point point))
  (declare (ignore view selector point))
  ;; The input method may fall back to the reported selection/caret.
  #x7fffffffffffffff)

(sb-alien:define-alien-callable cocoa-ime-substring cocoa-object
  ((view cocoa-object) (selector cocoa-object) (range cocoa-range)
   (actual (* cocoa-range)))
  (declare (ignore view selector))
  (cocoa-ime-call
   (lambda ()
     (block substring
      (let ((source (cocoa-app-ime-source *cocoa-app*)))
       (when (and source (not (text-input-password-p source)))
         (let* ((text (cocoa-ime-display))
                (start (text-encoding-index text
                         (sb-alien:slot range 'location) :utf-16))
                (end (text-encoding-index text
                       (+ (sb-alien:slot range 'location)
                          (sb-alien:slot range 'length)) :utf-16)))
           (when (and start end)
             (unless (sb-alien:null-alien actual)
               (setf (sb-alien:deref actual) range))
             (return-from substring
               (cocoa-message cocoa-object
                 (cocoa-message cocoa-object
                   (cocoa-message cocoa-object
                     (cocoa-objc-class "NSAttributedString") "alloc")
                   "initWithString:" cocoa-object
                   (cocoa-ns-string (subseq text start end))) "autorelease"))))))
     (sb-sys:int-sap 0))) (sb-sys:int-sap 0)))

(sb-alien:define-alien-callable cocoa-ime-first-rect cocoa-rect
  ((view cocoa-object) (selector cocoa-object) (range cocoa-range)
   (actual (* cocoa-range)))
  (declare (ignore selector range))
  ;; Keep the returned record in this callback's native stack frame.
  (sb-alien:with-alien ((result cocoa-rect))
    (setf (sb-alien:slot (sb-alien:slot result 'origin) 'x) 0.0d0
          (sb-alien:slot (sb-alien:slot result 'origin) 'y) 0.0d0
          (sb-alien:slot (sb-alien:slot result 'cocoa-size) 'width) 0.0d0
          (sb-alien:slot (sb-alien:slot result 'cocoa-size) 'height) 0.0d0)
    (cocoa-ime-call
     (lambda ()
       (let ((source (cocoa-app-ime-source *cocoa-app*)))
         (when source
           (unless (sb-alien:null-alien actual)
             (multiple-value-bind (start count) (cocoa-ime-range-values nil)
               (setf (sb-alien:slot (sb-alien:deref actual) 'location) start
                     (sb-alien:slot (sb-alien:deref actual) 'length) count)))
           (let ((caret (text-input-caret source)))
             (cocoa-with-rect (local (box-x caret) (box-y caret)
                                    (box-width caret) (box-height caret))
               (setf result
                     (cocoa-message cocoa-rect (cocoa-app-window *cocoa-app*)
                       "convertRectToScreen:" cocoa-rect
                       (cocoa-message cocoa-rect view "convertRect:toView:"
                         cocoa-rect local cocoa-object (sb-sys:int-sap 0))))))))) nil)
    result))

(fn (cocoa-install-ime (values))
    ((class sb-sys:system-area-pointer) (bool-signature string))
  "Install the NSTextInputClient contract on both Cocoa view classes."
  (cocoa-install-method class "hasMarkedText" 'cocoa-ime-has-mark bool-signature)
  (cocoa-install-method class "markedRange" 'cocoa-ime-mark-range "{_NSRange=QQ}@:")
  (cocoa-install-method class "selectedRange" 'cocoa-ime-selection "{_NSRange=QQ}@:")
  (cocoa-install-method class "setMarkedText:selectedRange:replacementRange:"
                        'cocoa-ime-set-mark "v@:@{_NSRange=QQ}{_NSRange=QQ}")
  (cocoa-install-method class "insertText:replacementRange:"
                        'cocoa-ime-insert "v@:@{_NSRange=QQ}")
  (cocoa-install-method class "unmarkText" 'cocoa-ime-unmark "v@:")
  (cocoa-install-method class "validAttributesForMarkedText"
                        'cocoa-ime-attributes "@@:")
  (cocoa-install-method class "doCommandBySelector:" 'cocoa-ime-command "v@::")
  (cocoa-install-method class "characterIndexForPoint:"
                        'cocoa-ime-character "Q@:{CGPoint=dd}")
  (cocoa-install-method class "attributedSubstringForProposedRange:actualRange:"
                        'cocoa-ime-substring "@@:{_NSRange=QQ}^{_NSRange=QQ}")
  (cocoa-install-method class "firstRectForCharacterRange:actualRange:"
                        'cocoa-ime-first-rect
                        "{CGRect={CGPoint=dd}{CGSize=dd}}@:{_NSRange=QQ}^{_NSRange=QQ}")
  (sb-alien:alien-funcall
   (sb-alien:extern-alien "class_addProtocol"
     (function cocoa-objc-bool cocoa-object cocoa-object))
   class (sb-alien:alien-funcall
          (sb-alien:extern-alien "objc_getProtocol"
            (function cocoa-object sb-alien:c-string)) "NSTextInputClient"))
  (values))

(fn (cocoa-sync-ime (values)) ()
  "Publish the completed editor state and discard marked text on external edits."
  (let ((source (when (cocoa-app-focused-p *cocoa-app*)
                  (backend-text-input (cocoa-app-context *cocoa-app*))))
        (previous (cocoa-app-ime-source *cocoa-app*)))
    (when (and previous
               (or (null source)
                   (not (eq (text-input-token source) (text-input-token previous)))
                   (not (string= (text-input-text source)
                                 (text-input-text previous)))
                   (/= (text-input-cursor source) (text-input-cursor previous))
                   (/= (text-input-anchor source) (text-input-anchor previous))))
      (setf (cocoa-app-ime-marked *cocoa-app*) nil)
      (cocoa-message sb-alien:void
        (cocoa-message cocoa-object (cocoa-app-view *cocoa-app*) "inputContext")
        "discardMarkedText"))
    (setf (cocoa-app-ime-source *cocoa-app*) source))
  (values))

(fn (cocoa-view-class sb-sys:system-area-pointer) (&optional accelerated)
  "Find or create the LUI view class for AppKit or accelerated OpenGL drawing."
  (let* ((name (if accelerated "LuiOpenGLView" "LuiDrawingView"))
         (class (cocoa-objc-class name)))
    (when (cocoa-null-object-p class)
      (setf class
            (cocoa-require-object
             (sb-alien:alien-funcall
              (sb-alien:extern-alien "objc_allocateClassPair"
                                     (function cocoa-object cocoa-object sb-alien:c-string
                                               sb-alien:unsigned-long))
              (cocoa-objc-class (if accelerated "NSOpenGLView" "NSView"))
              name 0)
             "view class"))
      (let ((registered nil)
            (bool-signature (if (member :arm64 *features*) "B@:" "c@:")))
        (unwind-protect
             (progn
               (cocoa-install-ime class bool-signature)
               (cocoa-install-method class "isFlipped" 'flipped bool-signature)
               (cocoa-install-method class "acceptsFirstResponder" 'flipped
                               bool-signature)
               (cocoa-install-method class "windowShouldClose:" 'window-should-close
                               (concatenate 'string bool-signature "@"))
               (unless accelerated
                 (cocoa-install-method class "drawRect:" 'draw-view
                                 "v@:{CGRect={CGPoint=dd}{CGSize=dd}}"))
               (sb-alien:alien-funcall
                (sb-alien:extern-alien "objc_registerClassPair"
                                       (function sb-alien:void cocoa-object))
                class)
               (setf registered t))
          (unless registered
            (sb-alien:alien-funcall
             (sb-alien:extern-alien "objc_disposeClassPair"
                                    (function sb-alien:void cocoa-object))
             class)))))
    class))

(fn (cocoa-copy-text integer) ((text string))
  "Publish TEXT to the general macOS pasteboard."
  (let ((pasteboard (cocoa-message cocoa-object (cocoa-objc-class "NSPasteboard")
                             "generalPasteboard")))
    (cocoa-message sb-alien:long pasteboard "clearContents")
    (cocoa-message cocoa-objc-bool pasteboard "setString:forType:"
             cocoa-object (cocoa-ns-string text)
             cocoa-object (cocoa-ns-string "public.utf8-plain-text"))))

(fn (cocoa-paste-text (values)) ((receive function))
  "Read a string from the general macOS pasteboard."
  (let* ((pasteboard (cocoa-message cocoa-object (cocoa-objc-class "NSPasteboard")
                             "generalPasteboard"))
         (text (cocoa-message cocoa-object pasteboard "stringForType:"
                        cocoa-object (cocoa-ns-string "public.utf8-plain-text"))))
    (unless (zerop (sb-sys:sap-int text))
      (funcall receive (or (cocoa-message cocoa-utf8-string text "UTF8String") ""))))
  (values))

(fn (cocoa-editor-key (or null lui.key:key))
    ((code integer) (flags integer) (name string) (text-p boolean))
  "Resolve Readline commands only inside a focused text editor."
  (when (and text-p (not (logtest flags #x100000)))
    (readline-key
     (case code
       (123 "ArrowLeft") (124 "ArrowRight")
       (51 "Backspace") (otherwise name))
     :control (logtest flags #x40000) :alt (logtest flags #x80000)
     :shift (logtest flags #x20000))))

(fn (cocoa-key-input (or null event)) ((code integer) (flags integer)
                                       (characters string)
                                       &optional text-p (key-name characters)
                                         activation-p)
  "Translate a macOS key code and modifiers to LUI keyboard or text input."
  (let* ((command (logtest flags #x100000))
         (shift (logtest flags #x20000))
         (*event-modifiers*
          (modifier-mask shift (logtest flags #x40000)
                         (logtest flags #x80000) command))
         (shortcut (modified-character-key key-name
                                            (logand *event-modifiers* 10)))
         (command-key (cocoa-editor-key code flags key-name text-p))
         (key (cdr (assoc code
                          '((123 . lui.key:left) (124 . lui.key:right)
                            (125 . lui.key:down) (126 . lui.key:up)
                            (115 . lui.key:home) (119 . lui.key:end)
                            (51 . lui.key:backspace) (117 . lui.key:delete)
                            (53 . lui.key:escape) (110 . lui.key:kb-menu)
                            (109 . lui.key:f10))))))
    (cond ((and command (= code 9))
           (event-make :kind :key :key lui.key:paste))
          ((and command (= code 8))
           (event-make :kind :key :key lui.key:copy))
          ((and text-p command (= code 0))
           (event-make :kind :key :key lui.key:select-all))
          ((or command-key shortcut)
           (event-make :kind :key :key (or command-key shortcut)))
          (command nil)
          ((= code 48)
           (event-make :kind :tab :key (when shift lui.key:backward)))
          ((and (= code 49) activation-p
                (not (logtest flags #xc0000)))
           (event-make :kind :activate))
          ((member code '(36 76))
           (event-make :kind :activate :key lui.key:enter))
          (key (event-make :kind :key
                           :key (horizontal-selection-key
                                 key (and text-p shift))))
          ((and (plusp (length characters))
                (every (lambda (char) (>= (char-code char) 32)) characters))
           (event-make :kind :text :value characters)))))

(fn (cocoa-cursor-selector string) ((kind symbol))
  "Map a LUI cursor kind to an NSCursor class selector."
  (case kind (:not-allowed "operationNotAllowedCursor")
        (:pointer "pointingHandCursor") (:text "IBeamCursor")
        (:resize-horizontal "resizeLeftRightCursor")
        (:resize-vertical "resizeUpDownCursor")
        (otherwise "arrowCursor")))

(fn (cocoa-update-cursor (values)) ((x real) (y real))
  "Apply the cursor for the widget under X/Y in the active context."
  (when *cocoa-app*
    (setf (cocoa-app-pointer-x *cocoa-app*) x (cocoa-app-pointer-y *cocoa-app*) y))
  (when (and *cocoa-app* (cocoa-app-context *cocoa-app*)
             (<= 0 x) (< x (backend-width (cocoa-app-context *cocoa-app*)))
             (<= 0 y) (< y (backend-height (cocoa-app-context *cocoa-app*))))
    (let ((cursor
           (cocoa-message cocoa-object (cocoa-objc-class "NSCursor")
                    (cocoa-cursor-selector
                     (backend-cursor
                      (cocoa-app-context *cocoa-app*) x y)))))
      (cocoa-message sb-alien:void cursor "set")))
  (values))

(fn (cocoa-input-for-window-p boolean) ((type integer) window target)
  "Test whether a native event is applicable to the LUI window."
  (and (member type '(1 2 3 4 5 6 7 8 9 10 22))
       (not (cocoa-null-object-p target))
       (cocoa-same-object-p window target)))

(fn (cocoa-pointer-buttons integer) ((type integer) (previous integer))
  "Update the primary button mask from a native mouse event type."
  ;; Dragged/down events retain their historical state even if the current
  ;; physical button was released before AppKit's queue was drained.
  (case type
    ((1 6) (logior previous 1)) (2 (logand previous (lognot 1)))
    ((3 7) (logior previous 2)) (4 (logand previous (lognot 2)))
    (5 0) (otherwise previous)))

(fn (cocoa-focus-event (or null event)) ((focused boolean))
  "Return cancellation input when focus is lost and reset pointer state."
  (let ((lost (and (cocoa-app-focused-p *cocoa-app*) (not focused))))
    (setf (cocoa-app-focused-p *cocoa-app*) focused)
    (when lost
      (setf (cocoa-app-buttons *cocoa-app*) 0)
      (event-make :kind :cancel :buttons 0))))

(fn (cocoa-key-event (or null event))
    (event)
  "Read native key strings and translate them using the active input context."
  (let ((characters (cocoa-message cocoa-object event "characters")))
    (return-from cocoa-key-event
      (cocoa-key-input
       (cocoa-message sb-alien:unsigned-short event "keyCode")
       (cocoa-message sb-alien:unsigned-long event "modifierFlags")
       (if (cocoa-null-object-p characters) ""
           ;; else
           (or (cocoa-message cocoa-utf8-string characters "UTF8String") ""))
       (and *cocoa-app* (backend-text-input-p
                   (cocoa-app-context *cocoa-app*)))
       (let ((name (cocoa-message cocoa-object event "charactersIgnoringModifiers")))
         (if (cocoa-null-object-p name) ""
             ;; else
             (or (cocoa-message cocoa-utf8-string name "UTF8String") "")))
       (and *cocoa-app* (backend-activation-p
                   (cocoa-app-context *cocoa-app*)))))))

(fn (cocoa-event (or null event)) (event view)
  "Translate a native event into LUI coordinates and input semantics."
  (let ((type (cocoa-message sb-alien:unsigned-long event "type"))
        (window (cocoa-message cocoa-object view "window")))
    ;; NSApplication's queue also contains menu, application, and other-window
    ;; events. Query location/characters only for events belonging to this view.
    (unless (cocoa-input-for-window-p type (cocoa-message cocoa-object event "window") window)
      (return-from cocoa-event nil))

    ;; Handle leaving the view and keyboard events before reading coordinates.
    (when (= type 9)
      (setf (cocoa-app-pointer-x *cocoa-app*) -1 (cocoa-app-pointer-y *cocoa-app*) -1)
      (return-from cocoa-event
        (when (zerop (cocoa-app-buttons *cocoa-app*))
          (event-make :kind :move :x -1 :y -1 :buttons 0))))
    (when (= type 10)
      (return-from cocoa-event (cocoa-key-event event)))

    ;; Convert window coordinates before translating wheel or pointer input.
    (let* ((location (cocoa-message point event "locationInWindow"))
           (local (cocoa-message point view "convertPoint:fromView:"
                           point location cocoa-object (sb-sys:int-sap 0)))
           (x (sb-alien:slot local 'x))
           (y (sb-alien:slot local 'y)))
      (cocoa-update-cursor x y)
      (if (= type 22)
          (let ((lines-p (zerop (cocoa-message cocoa-objc-bool event
                                         "hasPreciseScrollingDeltas")))
                (delta (cocoa-message sb-alien:double event "scrollingDeltaY")))
            (event-make :kind :scroll :x x :y y
                        :scroll-mode (if lines-p :smooth :immediate)
                        :value (* (- delta)
                                  (if lines-p
                                      (* 2 *unit*)
                                      ;; else
                                      1))))

          ;; else
          (event-make :kind (case type ((1 3) :press) ((2 4) :release)
                                  (otherwise :move))
                      :button (if (member type '(3 4 7))
                                  :secondary
                                  ;; else
                                  :primary)
                      :buttons
                      (setf (cocoa-app-buttons *cocoa-app*)
                            (cocoa-pointer-buttons
                             type (cocoa-app-buttons *cocoa-app*)))
                      :x x :y y)))))

(fn (cocoa-next-event sb-sys:system-area-pointer)
    ((application sb-sys:system-area-pointer) (remove-p boolean))
  "Peek or remove the next immediately available AppKit event."
  (cocoa-message cocoa-object application
    "nextEventMatchingMask:untilDate:inMode:dequeue:"
    sb-alien:unsigned-long #xffffffffffffffff
    cocoa-object (cocoa-message cocoa-object (cocoa-objc-class "NSDate")
                               "distantPast")
    cocoa-object (sb-alien:extern-alien "NSDefaultRunLoopMode" cocoa-object)
    cocoa-objc-bool (if remove-p 1 0)))

(fn (cocoa-interpret-input boolean)
    ((native sb-sys:system-area-pointer) (view sb-sys:system-area-pointer)
     (input (or null event)))
  "Let AppKit compose editor text; retain application command shortcuts."
  (when (and (cocoa-app-ime-source *cocoa-app*)
             (= 10 (cocoa-message sb-alien:unsigned-long native "type"))
             (cocoa-same-object-p
              (cocoa-message cocoa-object native "window")
              (cocoa-message cocoa-object view "window"))
             (not (logtest (logior (ash 1 18) (ash 1 20))
                           (cocoa-message sb-alien:unsigned-long
                                          native "modifierFlags"))))
    (setf (cocoa-app-ime-key *cocoa-app*) input)
    (unwind-protect
         (cocoa-message sb-alien:void view "interpretKeyEvents:"
           cocoa-object (cocoa-message cocoa-object (cocoa-objc-class "NSArray")
                          "arrayWithObject:" cocoa-object native))
      (setf (cocoa-app-ime-key *cocoa-app*) nil))
    t))

(fn (cocoa-poll-cocoa-events (vector event)) (application view)
  "Collect native input, finishing preceding edits before interpreting an IME key."
  (let ((events nil)
        (deferred-p nil))
    (loop :for event := (cocoa-next-event application nil)
          :until (cocoa-null-object-p event)
          :do
          ;; Snapshot the model/caret after earlier clicks and keys have run.
          (when (and events (= 10 (cocoa-message sb-alien:unsigned-long
                                                event "type")))
            (setf deferred-p t)
            (return))
          (setf event (cocoa-next-event application t))
          (let* ((input (cocoa-event event view))
                 (interpreted (cocoa-interpret-input event view input)))
            (cond
              (interpreted
               (setf events (nconc (cocoa-app-ime-events *cocoa-app*) events)
                     (cocoa-app-ime-events *cocoa-app*) nil))
              (input (push input events)))
            ;; Preserve unhandled application shortcuts and native chrome.
            (unless (or interpreted
                        (and input (= 10 (cocoa-message sb-alien:unsigned-long
                                                        event "type"))))
              (cocoa-message sb-alien:void application "sendEvent:"
                             cocoa-object event))
            (when (and interpreted events)
              (setf deferred-p t)
              (return))))
    ;; Sample physical state only after draining historical drag events.
    (when (and (not deferred-p)
               (logbitp 0 (cocoa-app-buttons *cocoa-app*))
               (not (logbitp 0 (cocoa-message sb-alien:unsigned-long
                                 (cocoa-objc-class "NSEvent")
                                 "pressedMouseButtons"))))
      (setf (cocoa-app-buttons *cocoa-app*) 0)
      (push (event-make :kind :cancel :buttons 0) events))
    (let ((cancel
           (cocoa-focus-event
            (and (not (zerop (cocoa-message cocoa-objc-bool application "isActive")))
                 (not (zerop (cocoa-message cocoa-objc-bool
                               (cocoa-app-window *cocoa-app*) "isKeyWindow")))))))
      (when cancel
        (when (cocoa-app-ime-source *cocoa-app*)
          (cocoa-ime-update :cancel "" #x7fffffffffffffff 0 0 0)
          (setf events (nconc (cocoa-app-ime-events *cocoa-app*) events)
                (cocoa-app-ime-events *cocoa-app*) nil))
        (setf (cocoa-app-ime-marked *cocoa-app*) nil
              (cocoa-app-ime-source *cocoa-app*) nil)
        (push cancel events)))
    (coerce (nreverse events) '(vector event))))

(fn (cocoa-install-pointer-tracking (values)) (view frame)
  "Install native tracking so the view receives pointer movement and exit events."
  (let ((tracking
         (cocoa-require-object
          (cocoa-message cocoa-object
                   (cocoa-message cocoa-object (cocoa-objc-class "NSTrackingArea") "alloc")
                   "initWithRect:options:owner:userInfo:"
                   cocoa-rect frame sb-alien:unsigned-long #x221
                   cocoa-object view cocoa-object (sb-sys:int-sap 0))
          "pointer tracking area")))
    ;; Enter/exit + active-in-key-window + visible-rect tracks resizes natively.
    (unwind-protect
         (cocoa-message sb-alien:void view "addTrackingArea:" cocoa-object tracking)
      (cocoa-message sb-alien:void tracking "release")))
  (values))

(defvar *cocoa-stacktrace-method* nil)
(defvar *cocoa-stacktrace-placeholder* nil)
(defvar *cocoa-stacktrace-reported-p* nil)

(sb-alien:define-alien-callable nonempty-stacktrace cocoa-object
  ((receiver cocoa-object) (command cocoa-object))
  (cocoa-with-cocoa-float-mode
      (let ((trace
             (sb-alien:alien-funcall
              (sb-alien:sap-alien *cocoa-stacktrace-method*
                                  (function cocoa-object cocoa-object cocoa-object))
              receiver command)))
        (cond ((and (not (cocoa-null-object-p trace))
                    (plusp (cocoa-message sb-alien:unsigned-long trace "count")))
               trace)
              (t
               (unless *cocoa-stacktrace-reported-p*
                 (setf *cocoa-stacktrace-reported-p* t)
                 (handler-case
                     (format *error-output*
                             "~&Cocoa: supplied an empty-stack diagnostic placeholder.~%")
                   (stream-error () nil)))
               *cocoa-stacktrace-placeholder*)))))

(fn (cocoa-replace-stacktrace-method sb-sys:system-area-pointer) (method
                                                            implementation)
  "Replace an Objective-C method implementation and return the old pointer."
  (sb-alien:alien-funcall
   (sb-alien:extern-alien "method_setImplementation"
                          (function cocoa-object cocoa-object cocoa-object))
   method implementation))

(fn (cocoa-call-with-stacktrace-guard t) ((function function))
  "Temporarily guard empty native stack traces during FUNCTION, restoring the method on exit."
  ;; Prevent the AppKit startup crash with menu-bar autohide and empty traces.
  ;; Ported from cc/tools/macos/cocoa-stacktrace.lisp. Keep real traces intact.
  (assert (null *cocoa-stacktrace-method*))
  (let ((method
         (sb-alien:alien-funcall
          (sb-alien:extern-alien "class_getClassMethod"
                                 (function cocoa-object cocoa-object cocoa-object))
          (cocoa-objc-class "NSThread") (cocoa-selector "callStackSymbols")))
        (pool (cocoa-message cocoa-object
                       (cocoa-message cocoa-object (cocoa-objc-class "NSAutoreleasePool")
                                "alloc") "init")))
    (unwind-protect
         (let ((placeholder
                (cocoa-message cocoa-object (cocoa-objc-class "NSArray") "arrayWithObject:"
                         cocoa-object
                         (cocoa-ns-string "Native trace unavailable across Lisp")))
               (original
                (sb-alien:alien-funcall
                 (sb-alien:extern-alien "method_getImplementation"
                                        (function cocoa-object cocoa-object))
                 (cocoa-require-object method "stacktrace method"))))
           (setf *cocoa-stacktrace-placeholder*
                 (cocoa-message cocoa-object placeholder "retain")
                 *cocoa-stacktrace-method* original
                 *cocoa-stacktrace-reported-p* nil)
           (unwind-protect
                (progn
                  (cocoa-replace-stacktrace-method
                   method
                   (sb-alien:alien-sap
                    (sb-alien:alien-callable-function 'nonempty-stacktrace)))
                  (funcall function))
             (cocoa-replace-stacktrace-method method original)
             (setf *cocoa-stacktrace-method* nil *cocoa-stacktrace-placeholder* nil)
             (cocoa-message sb-alien:void placeholder "release")))
      (cocoa-message sb-alien:void pool "drain"))))

(fn (cocoa-pixel-format sb-sys:system-area-pointer) ()
  "Request multisampled OpenGL, falling back to an unsampled pixel format."
  ;; Accelerated, double-buffered RGBA with a legacy compatibility profile.
  (cffi:with-foreign-object (attrs :uint 12)
    (loop :for samples :in '(4 2 0)
          :do (loop :for value :in
                    (list 73 5 8 24 11 8 55 1 56 samples 59 0)
                    :for i :from 0
                    :do (setf (cffi:mem-aref attrs :uint i) value))
              ;; SampleBuffers=55, Samples=56, Multisample=59.
              ;; Terminate before these attributes for the unsampled fallback.
              (when (zerop samples)
                (setf (cffi:mem-aref attrs :uint 6) 0))
              (let ((format
                      (cocoa-message cocoa-object
                               (cocoa-message cocoa-object
                                        (cocoa-objc-class "NSOpenGLPixelFormat")
                                        "alloc")
                               "initWithAttributes:" cocoa-object attrs)))
                (unless (cocoa-null-object-p format)
                  (return format)))
          :finally (return (sb-sys:int-sap 0)))))

(fn (cocoa-paint-gl-view (values)) (view gl gpu context)
  "Paint and present the active frame through the view's OpenGL context."
  (let* ((bounds (cocoa-message cocoa-rect view "bounds"))
         (points (sb-alien:slot bounds 'cocoa-size))
         (backing (cocoa-message cocoa-rect view "convertRectToBacking:" cocoa-rect bounds))
         (pixels (sb-alien:slot backing 'cocoa-size)))
    (setf (gl-gpu-logical-width gpu) (sb-alien:slot points 'width)
          (gl-gpu-logical-height gpu) (sb-alien:slot points 'height)
          (gl-gpu-width gpu) (round (sb-alien:slot pixels 'width))
          (gl-gpu-height gpu) (round (sb-alien:slot pixels 'height)))
    (when (and (plusp (gl-gpu-width gpu))
               (plusp (gl-gpu-height gpu)))
      (cocoa-message sb-alien:void gl "makeCurrentContext")
      (gl-begin-gpu-frame gpu)
      (backend-draw context (gl-gpu-renderer gpu))
      (cocoa-message sb-alien:void gl "flushBuffer")))
  (values))

(fn (wait-cocoa (values)) (application (context backend) events)
  "Wait for native input or the context's next frame deadline."
  (let ((delay (backend-wait context (plusp (length events)))))
    (when (plusp delay)
      ;; Peek so the ordinary event loop still translates and dispatches input.
      (cocoa-message cocoa-object application
               "nextEventMatchingMask:untilDate:inMode:dequeue:"
               sb-alien:unsigned-long #xffffffffffffffff
               cocoa-object (cocoa-message cocoa-object (cocoa-objc-class "NSDate")
                               "dateWithTimeIntervalSinceNow:"
                               sb-alien:double (float delay 1d0))
               cocoa-object (sb-alien:extern-alien "NSDefaultRunLoopMode" cocoa-object)
               cocoa-objc-bool 0)))
  (backend-limit-rate context)
  (values))

(fn (cocoa-create-cocoa-window-view (values))
    (format width height)
  "Create the owned native window and drawing view, attaching pointer tracking."
  (cocoa-with-rect (frame 0 0 (or width 720) (or height 520))
    (setf (cocoa-app-window *cocoa-app*)
          (cocoa-require-object
           (cocoa-message cocoa-object
                    (cocoa-message cocoa-object (cocoa-objc-class "NSWindow")
                             "alloc")
                    "initWithContentRect:styleMask:backing:defer:"
                    cocoa-rect frame sb-alien:unsigned-long 15
                    sb-alien:unsigned-long 2 cocoa-objc-bool 0)
           "window"))
    ;; CLOSE must never release our owning reference, including when
    ;; later view initialization fails and cleanup closes the window.
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*)
             "setReleasedWhenClosed:" cocoa-objc-bool 0)
    (when (cocoa-null-object-p format)
      (warn "No accelerated Cocoa pixel format; using AppKit."))

    ;; Choose the accelerated view only when a pixel format is available.
    (let* ((fast (not (cocoa-null-object-p format)))
           (view (cocoa-message cocoa-object (cocoa-view-class fast) "alloc")))
      (setf (cocoa-app-view *cocoa-app*)
            (cocoa-require-object
             (if fast
                 (cocoa-message cocoa-object view
                          "initWithFrame:pixelFormat:"
                          cocoa-rect frame cocoa-object format)

                 ;; else
                 (cocoa-message cocoa-object view "initWithFrame:" cocoa-rect
                          frame))
             "drawing view"))
      (when fast
        (cocoa-message sb-alien:void (cocoa-app-view *cocoa-app*)
                 "setWantsBestResolutionOpenGLSurface:"
                 cocoa-objc-bool 1)))

    ;; Attach tracking and transfer the finished view into the window.
    (cocoa-install-pointer-tracking (cocoa-app-view *cocoa-app*) frame)
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*)
             "setContentView:" cocoa-object (cocoa-app-view *cocoa-app*))
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*)
             "setDelegate:" cocoa-object (cocoa-app-view *cocoa-app*)))
  (values))

(fn (cocoa-run-cocoa-frames backend)
    ((draw function) application (context backend) gl gpu interactive)
  "Run the Cocoa frame loop with a per-frame autorelease pool and callback error checks."
  (loop :while (not (zerop
                     (cocoa-message cocoa-objc-bool (cocoa-app-window *cocoa-app*)
                              "isVisible")))
        :do
        (let ((view (cocoa-app-view *cocoa-app*))
              (frame-pool
               (cocoa-message cocoa-object
                        (cocoa-message cocoa-object
                                 (cocoa-objc-class "NSAutoreleasePool")
                                 "alloc")
                        "init")))

          ;; Drain this frame's autoreleased native objects even on callback failure.
          (unwind-protect
               (let ((events (cocoa-poll-cocoa-events application
                                                view)))
                 (when (zerop (cocoa-message cocoa-objc-bool
                                       (cocoa-app-window *cocoa-app*)
                                       "isVisible"))
                   (return context))

                 ;; Rebuild against the current view dimensions after processing input.
                 (let* ((bounds (cocoa-message cocoa-rect view "bounds"))
                        (cocoa-size (sb-alien:slot bounds 'cocoa-size)))
                   (backend-update context (sb-alien:slot cocoa-size 'width) (sb-alien:slot cocoa-size 'height) draw :events events))
                 (cocoa-sync-ime)
                 (cocoa-update-cursor (cocoa-app-pointer-x *cocoa-app*)
                                (cocoa-app-pointer-y *cocoa-app*))
                 (cocoa-message sb-alien:void application
                          "updateWindows")

                 ;; Present through OpenGL or ask AppKit to draw its fallback view.
                 (cond (gpu
                        (cocoa-paint-gl-view view gl gpu context))
                       (t
                        (cocoa-message sb-alien:void view
                                 "setNeedsDisplay:" cocoa-objc-bool 1)
                        (cocoa-message sb-alien:void view
                                 "displayIfNeeded")))

                 ;; Surface callback failures before sleeping for the next frame.
                 (when (cocoa-app-error *cocoa-app*)
                   (error (cocoa-app-error *cocoa-app*)))
                 (when (and interactive (backend-close-p context))
                   (return context))
                 (when interactive
                   (wait-cocoa application context events)))
            (cocoa-message sb-alien:void frame-pool "drain")))
        :unless interactive :do (return context)))

(fn (cocoa-show-cocoa-window (values))
    ((title string))
  "Set the window title and focus, then show it at the screen center."
  (let ((window (cocoa-app-window *cocoa-app*)))
    (cocoa-message sb-alien:void window "setTitle:"
             cocoa-object (cocoa-ns-string title))
    (cocoa-message sb-alien:void window "setAcceptsMouseMovedEvents:"
             cocoa-objc-bool 1)
    (cocoa-message sb-alien:void window "center")
    (cocoa-message sb-alien:void window "makeKeyAndOrderFront:"
             cocoa-object (sb-sys:int-sap 0))
    (cocoa-message cocoa-objc-bool window "makeFirstResponder:"
             cocoa-object (cocoa-app-view *cocoa-app*)))
  (values))

(fn (cocoa-close-cocoa-window (values)) (pool format gl gpu font)
  "Release owned Cocoa and GL resources and drain the outer autorelease pool."
  (when gpu
    (cocoa-message sb-alien:void gl "makeCurrentContext")
    (gl-close-gpu gpu)
    (cocoa-message sb-alien:void (cocoa-objc-class "NSOpenGLContext")
             "clearCurrentContext"))
  (when format (cocoa-message sb-alien:void format "release"))
  (when (cocoa-app-window *cocoa-app*)
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*)
             "setDelegate:" cocoa-object (sb-sys:int-sap 0))
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*) "close")
    (cocoa-message sb-alien:void (cocoa-app-window *cocoa-app*) "release"))
  (when (cocoa-app-view *cocoa-app*)
    (cocoa-message sb-alien:void (cocoa-app-view *cocoa-app*) "release"))
  (cocoa-clear-paths (cocoa-app-text-paths *cocoa-app*))
  (cocoa-clear-paths (cocoa-app-shape-paths *cocoa-app*))
  (when font (font-close font))
  (cocoa-message sb-alien:void pool "drain")
  (values))

(fn (cocoa-disable-cocoa-vsync (values))
    (gl)
  "Request immediate OpenGL presentation for the Cocoa context."
  (cffi:with-foreign-object (interval :int)
    (setf (cffi:mem-ref interval :int) 0)
    (cocoa-message sb-alien:void gl "setValues:forParameter:"
             cocoa-object interval sb-alien:int 222))
  (values))

(fn (cocoa-run-cocoa-window backend) ((draw function) &key title width height
                                                  (interactive t))
  "Run a Cocoa application window and restore native resources on normal or error exit."
  (cocoa-with-cocoa-float-mode
      (let ((pool (cocoa-message cocoa-object
                           (cocoa-message cocoa-object (cocoa-objc-class "NSAutoreleasePool")
                                    "alloc")
                           "init"))
            (application nil)
            (format nil)
            (gl nil)
            (gpu nil)
            (font nil)
            (renderer nil)
            (context nil)
            (*cocoa-app* (cocoa-make-cocoa-app))
            (*unit* 8))
        (unwind-protect
             (progn

               ;; Initialize shared application services and the portable drawing context.
               (setf application (cocoa-message cocoa-object (cocoa-objc-class "NSApplication")
                                          "sharedApplication")
                     font (font-open)
                     renderer (cocoa-make-cocoa-renderer :font font)
                     context (backend-create *backend-kind* renderer :copy #'cocoa-copy-text :paste #'cocoa-paste-text)
                     (cocoa-app-renderer *cocoa-app*) renderer
                     (cocoa-app-context *cocoa-app*) context)
               (cocoa-message cocoa-objc-bool application "setActivationPolicy:"
                        sb-alien:long 0)

               ;; Create and show the native window before attaching its renderer.
               (setf format (cocoa-pixel-format))
               (cocoa-create-cocoa-window-view format width height)
               (cocoa-show-cocoa-window title)
               (cocoa-message sb-alien:void application "finishLaunching")
               (cocoa-message sb-alien:void application "activateIgnoringOtherApps:"
                        cocoa-objc-bool 1)

               ;; Activate GPU rendering when the view has an accelerated pixel format.
               (unless (cocoa-null-object-p format)
                 (setf gl (cocoa-require-object
                           (cocoa-message cocoa-object (cocoa-app-view *cocoa-app*)
                                    "openGLContext")
                           "OpenGL context"))
                 (cocoa-message sb-alien:void gl "makeCurrentContext")
                 (cocoa-disable-cocoa-vsync gl)
                 (setf gpu (gl-attach-gpu font 1 1)
                       renderer (gl-gpu-renderer gpu)))
               (cocoa-run-cocoa-frames draw application context gl gpu interactive))

          ;; Release every owned native resource on both normal and error exits.
          (cocoa-close-cocoa-window pool format gl gpu font)))))

(defmethod backend-run ((name (eql :cocoa)) draw
                        &key title width height (interactive t))
  "Run DRAW in an AppKit window on the SBCL main thread. OPTIONS are the lui:RUN window keywords."
  (unless (member :darwin *features*)
    (error 'backend-error
           :backend :cocoa
           :operation :run-cocoa
           :format-control "The Cocoa backend requires macOS and SBCL."))
  (unless (sb-thread:main-thread-p)
    (error 'backend-error
           :backend :cocoa
           :operation :run-cocoa
           :format-control "Run Cocoa on the main thread."))
  (cocoa-with-cocoa-float-mode
      (sb-alien:load-shared-object
       "/System/Library/Frameworks/AppKit.framework/AppKit")
    (let ((*cocoa-selectors* (make-hash-table :test 'equal)))
      (cocoa-call-with-stacktrace-guard
       (lambda () (cocoa-run-cocoa-window draw :title title :width width
                                      :height height :interactive interactive))))))

#+darwin
(pushnew :cocoa *backend-names*)
