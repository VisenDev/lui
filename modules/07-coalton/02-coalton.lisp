(in-package #:lui.coalton)

;; This optional boundary uses only public LUI macros and Coalton interop.
;; Every wrapper has one Lisp call site: callers must supply stable keys.
(coalton-toplevel
  (repr :native lui:context)
  (define-type Context "An immediate-mode LUI context.")
  (repr :native lui:element)
  (define-type Element "A solved, frame-local layout root.")
  (repr :native lui:widget)
  (define-type Widget "A widget passed to an application text measurer.")
  (repr :native lui:object-id)
  (define-type Id "An opaque resolved widget identity.")
  (repr :native cl:list)
  (define-type Options "Immutable widget options; use the typed builders.")
  (repr :native lui:sizing)
  (define-type Sizing "A deferred LUI layout sizing policy.")

  (define-type (Change :a)
    "A control's value, change flag, and resolved identity."
    (Change :a Boolean Id))
  (declare change-value (Change :a -> :a))
  (define (change-value (Change value _ _))
    "Read the returned control value."
    value)
  (declare change-p (Change :a -> Boolean))
  (define (change-p (Change _ changed _))
    "Test whether user input changed this control."
    changed)
  (declare change-id (Change :a -> Id))
  (define (change-id (Change _ _ id))
    "Read the resolved identity of this control."
    id)

  (declare options Options)
  (define options
    "Empty options. Builders return new options; the outermost wins."
    (lisp Options () cl:nil))

  (declare width (Sizing -> Options -> Options))
  (define (width value previous)
    "Return options with :WIDTH set to VALUE."
    (lisp Options (value previous)
      (cl:list* :width value previous)))

  (declare height (Sizing -> Options -> Options))
  (define (height value previous)
    "Return options with :HEIGHT set to VALUE."
    (lisp Options (value previous)
      (cl:list* :height value previous)))

  (declare padding (Double-Float -> Options -> Options))
  (define (padding value previous)
    "Return options with :PADDING set to VALUE."
    (lisp Options (value previous)
      (cl:list* :padding value previous)))

  (declare gap (Double-Float -> Options -> Options))
  (define (gap value previous)
    "Return options with :GAP set to VALUE."
    (lisp Options (value previous)
      (cl:list* :gap value previous)))

  (declare disabled (Boolean -> Options -> Options))
  (define (disabled value previous)
    "Return options with :DISABLED-P set to VALUE."
    (lisp Options (value previous)
      (cl:list* :disabled-p value previous)))

  (declare foreground (String -> Options -> Options))
  (define (foreground value previous)
    "Return options with :FOREGROUND set to VALUE."
    (lisp Options (value previous)
      (cl:list* :foreground value previous)))

  (declare background (String -> Options -> Options))
  (define (background value previous)
    "Return options with :BACKGROUND set to VALUE."
    (lisp Options (value previous)
      (cl:list* :background value previous)))

  (declare fixed (Double-Float -> Sizing))
  (define (fixed value)
    "Construct LUI's FIXED sizing policy."
    (lisp Sizing (value)
      (lui:fixed value)))

  (declare percent (Double-Float -> Sizing))
  (define (percent value)
    "Construct LUI's PERCENT sizing policy."
    (lisp Sizing (value)
      (lui:percent value)))

  (declare fit (Unit -> Sizing))
  (define (fit _)
    "Construct LUI's FIT sizing policy."
    (lisp Sizing ()
      (lui:fit)))

  (declare grow (Unit -> Sizing))
  (define (grow _)
    "Construct LUI's GROW sizing policy."
    (lisp Sizing ()
      (lui:grow)))

  (define-type Size
    "Measured content width and height in backend coordinates."
    (Size Double-Float Double-Float))
  (declare size-width (Size -> Double-Float))
  (define (size-width (Size width _))
    "Read measured width."
    width)
  (declare size-height (Size -> Double-Float))
  (define (size-height (Size _ height))
    "Read measured height."
    height)
  (declare widget-text (Widget -> String))
  (define (widget-text widget)
    "Read a widget's text for custom measurement."
    (lisp String (widget) (lui:widget-text widget)))

  (declare make-context
    ((Widget -> Optional Double-Float -> Size) -> Context))
  (define (make-context measure)
    "Create a context with an application measurer. None requests intrinsic size.
Use the actual backend's metrics; run installs its own backend measurer."
    (lisp Context (measure)
      (lui:make-context
       :measure
       (cl:lambda (widget width)
         (cl:let* ((available
                     (cl:if width
                            (call-coalton-function Some
                              (cl:coerce width 'cl:double-float))
                            ;; else
                            None))
                   (size (call-coalton-function measure widget available)))
           (cl:values (call-coalton-function size-width size)
                      (call-coalton-function size-height size)))))))

  (declare frame
    (Context -> Double-Float -> Double-Float -> (Unit -> Unit) -> Element))
  (define (frame context width height draw)
    "Draw once and solve a frame.
Input may be queued using LUI:CONTEXT-POSTED-EVENTS."
    (lisp Element (context width height draw)
      (lui:call-with-frame context width height
        (cl:lambda () (call-coalton-function draw Unit)))))

  (declare with-key (String -> (Unit -> :a) -> :a))
  (define (with-key key draw)
    "Scope repeated declarations, preserving the callback's return value."
    (lisp :a (key draw)
      (lui:call-with-key key
        (cl:lambda () (call-coalton-function draw Unit)))))

  (declare run (String -> (Unit -> Unit) -> Unit))
  (define (run title draw)
    "Run on the default backend. Load LUI or a backend/UI adapter first."
    (lisp Unit (title draw)
      (lui:run (cl:lambda () (call-coalton-function draw Unit)) :title title)
      Unit))

  (declare request-frame (Unit -> Unit))
  (define (request-frame _)
    "Request another frame in the active LUI context."
    (lisp Unit () (lui:request-frame) Unit))

  (declare request-close (Unit -> Unit))
  (define (request-close _)
    "Request window closure in the active LUI context."
    (lisp Unit () (lui:request-close) Unit))

  (declare label (String -> String -> Options -> Unit))
  (define (label key text style)
    "Declare a label using a stable sibling key and typed options."
    (lisp Unit (key text style)
      (lui:label text :id key :options style) Unit))

  (declare button (String -> String -> Options -> Boolean))
  (define (button key text style)
    "Declare a button using a stable sibling key and typed options."
    (lisp Boolean (key text style)
      (cl:not (cl:null (lui:button text :id key :options style)))))

  (declare gauge (String -> Double-Float -> Options -> Unit))
  (define (gauge key fraction style)
    "Declare a gauge using a stable sibling key and typed options."
    (lisp Unit (key fraction style)
      (lui:gauge fraction :id key :options style) Unit))

  (declare spinner (String -> Options -> Unit))
  (define (spinner key style)
    "Declare a spinner using a stable sibling key and typed options."
    (lisp Unit (key style)
      (lui:spinner :id key :options style) Unit))

  (declare hr (String -> Options -> Unit))
  (define (hr key style)
    "Declare a hr using a stable sibling key and typed options."
    (lisp Unit (key style)
      (lui:hr :id key :options style) Unit))

  (declare vr (String -> Options -> Unit))
  (define (vr key style)
    "Declare a vr using a stable sibling key and typed options."
    (lisp Unit (key style)
      (lui:vr :id key :options style) Unit))

  (declare spacer (String -> Options -> Unit))
  (define (spacer key style)
    "Declare a spacer using a stable sibling key and typed options."
    (lisp Unit (key style)
      (lui:spacer :id key :options style) Unit))

  (declare checkbox (String -> String -> Boolean -> Options -> Change Boolean))
  (define (checkbox key text value style)
    "Declare a controlled checkbox; return value, change flag and identity."
    (lisp (Change Boolean) (key text value style)
      (cl:multiple-value-bind (result changed id)
          (lui:checkbox text :value value :id key :options style)
        (call-coalton-function Change (cl:not (cl:null result))
                               (cl:not (cl:null changed)) id))))

  (declare text-field (String -> String -> Options -> Change String))
  (define (text-field key value style)
    "Declare a controlled text-field; return value, change flag and identity."
    (lisp (Change String) (key value style)
      (cl:multiple-value-bind (result changed id)
          (lui:text-field :value value :id key :options style)
        (call-coalton-function Change result
                               (cl:not (cl:null changed)) id))))

  (declare slider
    (String -> Double-Float -> Double-Float -> Double-Float
     -> Options -> Change Double-Float))
  (define (slider key value minimum maximum style)
    "Declare a controlled slider; return value, change flag and identity."
    (lisp (Change Double-Float) (key value minimum maximum style)
      (cl:multiple-value-bind (result changed id)
          (lui:slider :value value :minimum minimum :maximum maximum
                      :id key :options style)
        (call-coalton-function Change (cl:coerce result 'cl:double-float)
                               (cl:not (cl:null changed)) id))))

  (declare row (String -> Options -> (Unit -> Unit) -> Unit))
  (define (row key style draw)
    "Declare a keyed row and invoke DRAW inside its child scope."
    (lisp Unit (key style draw)
      (lui:row (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare column (String -> Options -> (Unit -> Unit) -> Unit))
  (define (column key style draw)
    "Declare a keyed column and invoke DRAW inside its child scope."
    (lisp Unit (key style draw)
      (lui:column (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare panel (String -> Options -> (Unit -> Unit) -> Unit))
  (define (panel key style draw)
    "Declare a keyed panel and invoke DRAW inside its child scope."
    (lisp Unit (key style draw)
      (lui:panel (:id key :options style)
        (call-coalton-function draw Unit))
      Unit)))
