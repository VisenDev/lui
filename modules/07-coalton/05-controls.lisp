(in-package #:lui.coalton)

(coalton-toplevel
  (declare option (String -> :a -> Options -> Options))
  (define (option name value previous)
    "Set any public LUI option; NAME is its case-insensitive keyword spelling.
Use native-draw/native-callback for function-valued options. Values retain their
Lisp representation, including units, sizing, palettes and application IDs."
    (let ((key (native-keyword name)))
      (lisp Options (key value previous)
        (cl:list* key value previous))))

  (declare native-options (List Native -> Options))
  (define (native-options values)
    "Use a native plist as options, preserving supplied versus omitted values."
    (lisp Options (values)
      (cl:check-type values cl:list)
      (cl:assert (cl:evenp (cl:length values)))
      values))

  (declare optional-native (Optional :a -> Native))
  (define (optional-native value)
    "Translate None to NIL and Some to its original Lisp representation."
    (match value
      ((None) native-nil)
      ((Some item) (native item))))

  (declare units (Double-Float -> Native))
  (define (units value)
    "Construct deferred LUI units, resolved by the active backend at layout."
    (lisp Native (value) (lui:units value)))

  (declare with-toolkit (Native -> (Unit -> :a) -> :a))
  (define (with-toolkit toolkit draw)
    "Select any registered toolkit for DRAW, restoring scope on every exit."
    (lisp :a (toolkit draw)
      (lui:call-with-toolkit toolkit
        (cl:lambda () (call-coalton-function draw Unit)))))

  (declare with-palette (Native -> (Unit -> :a) -> :a))
  (define (with-palette palette draw)
    "Select a palette or dynamic palette provider for DRAW."
    (lisp :a (palette draw)
      (lui:call-with-palette palette
        (cl:lambda () (call-coalton-function draw Unit)))))

  (declare run-options (Options -> (Unit -> Unit) -> Unit))
  (define (run-options options draw)
    "Run with every LUI:RUN keyword, including backend, pacing and close hooks."
    (lisp Unit (options draw)
      (cl:apply #'lui:run
        (cl:lambda () (call-coalton-function draw Unit)) options)
      Unit))

  (declare frame-events
    (Context -> Double-Float -> Double-Float -> Native
     -> (Unit -> Unit) -> Element))
  (define (frame-events context width height events draw)
    "Route a native event sequence, execute DRAW once and solve its layout."
    (lisp Element (context width height events draw)
      (lui:call-with-frame context width height
        (cl:lambda () (call-coalton-function draw Unit)) :events events)))

  (declare tab (:key -> String -> Options -> Boolean))
  (define (tab key text style)
    "Declare TAB with its complete public options."
    (lisp Boolean (key text style)
      (cl:not (cl:null (lui:tab text :id key :options style)))))

  (declare cell (:key -> String -> Options -> Boolean))
  (define (cell key text style)
    "Declare CELL with its complete public options."
    (lisp Boolean (key text style)
      (cl:not (cl:null (lui:cell text :id key :options style)))))

  (declare list-item (:key -> String -> Options -> Boolean))
  (define (list-item key text style)
    "Declare LIST-ITEM with its complete public options."
    (lisp Boolean (key text style)
      (cl:not (cl:null (lui:list-item text :id key :options style)))))

  (declare menu-item (:key -> String -> Options -> Boolean))
  (define (menu-item key text style)
    "Declare MENU-ITEM with its complete public options."
    (lisp Boolean (key text style)
      (cl:not (cl:null (lui:menu-item text :id key :options style)))))

  (declare table (:key -> Options -> (Unit -> Unit) -> Unit))
  (define (table key style draw)
    "Declare TABLE and execute DRAW in its child identity scope."
    (lisp Unit (key style draw)
      (lui:table (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare table-row (:key -> Options -> (Unit -> Unit) -> Unit))
  (define (table-row key style draw)
    "Declare TABLE-ROW and execute DRAW in its child identity scope."
    (lisp Unit (key style draw)
      (lui:table-row (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare table-cell (:key -> Options -> (Unit -> Unit) -> Unit))
  (define (table-cell key style draw)
    "Declare TABLE-CELL and execute DRAW in its child identity scope."
    (lisp Unit (key style draw)
      (lui:table-cell (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare menu-bar (:key -> Options -> (Unit -> Unit) -> Unit))
  (define (menu-bar key style draw)
    "Declare MENU-BAR and execute DRAW in its child identity scope."
    (lisp Unit (key style draw)
      (lui:menu-bar (:id key :options style)
        (call-coalton-function draw Unit))
      Unit))

  (declare menu
    (:key -> String -> Options -> (Unit -> Unit) -> Change Boolean))
  (define (menu key text style draw)
    "Declare MENU; return open state, change flag and identity."
    (lisp (Change Boolean) (key text style draw)
      (cl:multiple-value-bind (value changed id)
          (lui:menu text (:id key :options style)
            (call-coalton-function draw Unit))
        (call-coalton-function Change (cl:not (cl:null value))
                               (cl:not (cl:null changed)) id))))

  (declare floating-expander
    (:key -> String -> Options -> (Unit -> Unit) -> Change Boolean))
  (define (floating-expander key text style draw)
    "Declare FLOATING-EXPANDER; return open state, change flag and identity."
    (lisp (Change Boolean) (key text style draw)
      (cl:multiple-value-bind (value changed id)
          (lui:floating-expander text (:id key :options style)
            (call-coalton-function draw Unit))
        (call-coalton-function Change (cl:not (cl:null value))
                               (cl:not (cl:null changed)) id))))

  (declare radio (:key -> :a -> String -> :a -> Options -> Change :a))
  (define (radio key choice text value style)
    "Declare a radio with an application-owned value of the choice's type."
    (lisp (Change :a) (key choice text value style)
      (cl:multiple-value-bind (result changed id)
          (lui:radio choice text :id key :value value :options style)
        (call-coalton-function Change result (cl:not (cl:null changed)) id))))

  (declare date-picker
    (:key -> Optional String -> Options -> Change (Optional String)))
  (define (date-picker key value style)
    "Edit an optional YYYY-MM-DD date; None represents no date."
    (let ((date (optional-native value)))
      (lisp (Change (Optional String)) (key date style)
        (cl:multiple-value-bind (result changed id)
            (lui:date-picker :id key :value date :options style)
          (call-coalton-function Change
            (cl:if result (call-coalton-function Some result) None)
            (cl:not (cl:null changed)) id)))))

  (declare searchable-combobox
    (:key -> List String -> String -> Options -> Change String))
  (define (searchable-combobox key choices value style)
    "Edit text against typed string choices; preserve arbitrary entered text."
    (lisp (Change String) (key choices value style)
      (cl:multiple-value-bind (result changed id)
          (lui:searchable-combobox
           (cl:make-array (cl:length choices) :element-type 'cl:string
                          :initial-contents choices)
           :id key :value value :options style)
        (call-coalton-function Change result (cl:not (cl:null changed)) id))))

  (declare canvas (:key -> List Native -> Options -> Unit))
  (define (canvas key commands style)
    "Declare a canvas with native drawing command forms."
    (lisp Unit (key commands style)
      (lui:canvas commands :id key :options style) Unit))

  (declare popup (String -> String -> Unit))
  (define (popup title text)
    "Queue a message using LUI's standard popup lifecycle."
    (lisp Unit (title text) (lui:popup text :title title) Unit))

  (declare confirm (:key -> String -> Options -> Native))
  (define (confirm key text style)
    "Return native :CONFIRM, :CANCEL, :ALTERNATE or NIL while waiting."
    (lisp Native (key text style)
      (lui:confirm text :id key :title (cl:getf style :title "Confirm")
       :confirm-label (cl:getf style :confirm-label "OK")
       :cancel-label (cl:getf style :cancel-label "Cancel")
       :alternate-label (cl:getf style :alternate-label))))

  (declare default-context-menu (Unit -> Unit))
  (define (default-context-menu _)
    "Include the standard context-menu actions in a custom menu callback."
    (lisp Unit () (lui:default-context-menu) Unit))

  (declare owned-checkbox (:key -> String -> Options -> Change Boolean))
  (define (owned-checkbox key text style)
    "Use LUI-owned checkbox state; :default-value initializes it once."
    (lisp (Change Boolean) (key text style)
      (cl:multiple-value-bind (result changed id)
          (lui:checkbox text :id key :options style)
        (call-coalton-function Change (cl:not (cl:null result))
                               (cl:not (cl:null changed)) id))))

  (declare owned-text-field (:key -> Options -> Change String))
  (define (owned-text-field key  style)
    "Use LUI-owned text-field state; :default-value initializes it once."
    (lisp (Change String) (key  style)
      (cl:multiple-value-bind (result changed id)
          (lui:text-field  :id key :options style)
        (call-coalton-function Change result
                               (cl:not (cl:null changed)) id))))

  (declare owned-slider (:key -> Options -> Change Double-Float))
  (define (owned-slider key  style)
    "Use LUI-owned slider state; :default-value initializes it once."
    (lisp (Change Double-Float) (key  style)
      (cl:multiple-value-bind (result changed id)
          (lui:slider  :id key :options style)
        (call-coalton-function Change (cl:coerce result 'cl:double-float)
                               (cl:not (cl:null changed)) id)))))
