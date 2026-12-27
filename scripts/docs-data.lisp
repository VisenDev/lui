(defpackage #:%lui.docs.data
  (:use #:cl)
  (:export #:collect-entries #:write-data #:main))
(in-package #:%lui.docs.data)

;; DEFPACKAGE exports also connect implementation modules. The reference is
;; deliberately an application/extension API, not an inventory of those links.
;; Keep public reexports here even when their definitions live in hidden modules.
(defparameter *public-api*
  '(
    ("lui.protocols"
     "DEFENUM" "EVENT-MAKE" "COLOR-COMPONENTS" "BOX-RIGHT" "BOX-BOTTOM"
     "BACKEND-TIME" "BACKEND-PENDING-INPUT" "BACKEND-TEXT-INPUT-P"
     "MODIFIER-MASK" "CLIPBOARD-SHORTCUT-KEY" "READLINE-KEY"
     "HORIZONTAL-SELECTION-KEY"
     "BACKEND-OPEN" "RENDERER-MAKE" "RENDERER" "RENDERER-FONT"
     "RENDERER-POLYGONS" "RENDERER-CLIP" "RENDERER-TEXT" "RENDERER-BACKDROP-EFFECT"
     "RENDERER-SHAPE" "RENDERER-OUTLINE" "RENDERER-PAINT-TEXT" "FONT-MAKE" "FONT" "FONT-OPEN"
     "FONT-CLOSE" "FONT-SIZE" "FONT-FACE" "FONT-TEXT-WIDTH"
     "FONT-LINE-HEIGHT" "FONT-BASELINE" "FONT-WRAP-TEXT" "FONT-GLYPH-POLYGONS"
     "BACKEND" "BACKEND-CREATE" "BACKEND-UPDATE"
     "NATIVE-MENU-HOST" "NATIVE-MENU-HOST-PENDING" "BACKEND-MENU-HOST" "BACKEND-INSTALL-MENU"
     "NATIVE-MENU-ITEM" "MAKE-NATIVE-MENU-ITEM" "NATIVE-MENU-ITEM-ID" "NATIVE-MENU-ITEM-TEXT"
     "NATIVE-MENU-ITEM-DISABLED-P" "NATIVE-MENU-ITEM-KIND" "NATIVE-MENU-ITEM-CHILDREN"
     "BACKEND-DRAW" "BACKEND-RUN" "BACKEND-NAMES" "BACKEND-WAIT"
     "BACKEND-CLOSE-P" "BACKEND-REQUEST-FRAME" "BACKEND-REQUEST-CLOSE" "BACKEND-WIDTH"
     "BACKEND-HEIGHT" "BACKEND-RENDERER" "BACKEND-INPUT-EVENTS" "BACKEND-MAX-FPS"
     "*ACTIVE-BACKEND*" "*BACKEND-KIND*" "FONT-GLYPH-METRICS" "RENDERER-SURFACE"
     "RENDERER-STIPPLE" "RENDERER-CALL-WITH-FRAME" "RENDERER-CALL-WITH-CACHE")
    ("lui.key"
     "QUOTE" "COMMA" "MINUS" "PERIOD" "SLASH"
     "ZERO" "ONE" "TWO" "THREE" "FOUR"
     "FIVE" "SIX" "SEVEN" "EIGHT" "NINE"
     "SEMICOLON" "EQUAL" "A" "B" "C"
     "D" "E" "F" "G" "H"
     "I" "J" "K" "L" "M"
     "N" "O" "P" "Q" "R"
     "S" "T" "U" "V" "W"
     "X" "Y" "Z" "LEFT-BRACKET" "BACKSLASH"
     "RIGHT-BRACKET" "BACKTICK" "SPACE" "ESCAPE" "ENTER"
     "TAB" "BACKSPACE" "INSERT" "DELETE" "RIGHT"
     "LEFT" "DOWN" "UP" "PAGE-UP" "PAGE-DOWN"
     "HOME" "END" "CAPS-LOCK" "SCROLL-LOCK" "NUM-LOCK"
     "PRINT-SCREEN" "PAUSE" "F1" "F2" "F3"
     "F4" "F5" "F6" "F7" "F8"
     "F9" "F10" "F11" "F12" "LEFT-SHIFT"
     "RIGHT-SHIFT" "LEFT-CONTROL" "RIGHT-CONTROL" "LEFT-ALT" "RIGHT-ALT"
     "LEFT-SUPER" "RIGHT-SUPER" "LEFT-META" "RIGHT-META" "LEFT-HYPER"
     "RIGHT-HYPER" "KB-MENU" "KEYPAD-0" "KEYPAD-1" "KEYPAD-2"
     "KEYPAD-3" "KEYPAD-4" "KEYPAD-5" "KEYPAD-6" "KEYPAD-7"
     "KEYPAD-8" "KEYPAD-9" "KEYPAD-DECIMAL" "KEYPAD-DIVIDE" "KEYPAD-MULTIPLY"
     "KEYPAD-SUBTRACT" "KEYPAD-ADD" "KEYPAD-ENTER" "KEYPAD-EQUAL" "SHIFT-LEFT"
     "SHIFT-RIGHT" "SHIFT-HOME" "SHIFT-END" "WORD-LEFT" "WORD-RIGHT"
     "SHIFT-WORD-LEFT" "SHIFT-WORD-RIGHT" "SELECT-ALL" "COPY" "KILL-END"
     "KILL-START" "KILL-WORD" "KILL-WORD-FORWARD" "YANK" "TRANSPOSE"
     "BACKWARD" "PASTE" "KEY" "CHAR->KEY" "KEY->CHAR")
    ("lui.toolkit" "BUILTIN-TOOLKIT" "GLASS" "MOTIF" "GARNET" "MACOS" "QT")
    ("lui.files" "REQUEST-FILE" "POLL-FILES" "PUBLISH-FILE" "REPLACE-FILE" "FILE-SERVICE-ERROR")
    ("lui.font"
     "*FONT-PATH*" "*FONT-PATHS*" "*FONT-DIRECTORIES*" "*FONT-NAMES*" "*FONT-DISCOVERY-P*")
    ("lui" "DEFAULTS" "MAKE-DEFAULTS" "WITH-DEFAULTS"
     "LUI-ERROR" "CONFIGURATION-ERROR" "BACKEND-ERROR" "FONT-ERROR"
     "FRAME-STATE-ERROR" "ERROR-OPERATION" "ERROR-SETTING" "ERROR-VALUE"
     "ERROR-BACKEND" "ERROR-FONT-REQUEST" "FRAME-RATE-LIMIT" "SET-FRAME-RATE-LIMIT"
     "FRAME-RATE-LABEL" "FRAME-WIDTH" "FRAME-HEIGHT" "TEXT-MODE-P"
     "FOCUSED-WIDGET" "FOCUS-VISIBLE-P" "EVENTS-FOR" "PAGE-SCROLL-P"
     "PAGE-SCROLL-POSITION" "VIEWPORT-HEIGHT" "SCROLL-PAGE-TO" "PREVIOUS-FRAME-BOX"
     "MEASURE-LABEL" "RUN" "BACKEND-NAMES" "REQUEST-CLOSE"
     "UNITS" "UNITS-P" "UNITS-COUNT" "RESOLVE-UNITS"
     "*BACKEND*" "*UNIT*" "WITH-TOOLKIT" "CURRENT-TOOLKIT"
     "PALETTE" "MAKE-PALETTE" "PALETTE-P" "AVAILABLE-PALETTES"
     "+PALETTE-DEFAULT+" "+PALETTE-LIGHT+" "+PALETTE-DARK+" "+PALETTE-OCEAN+"
     "+PALETTE-FOREST+" "WITH-PALETTE" "WIDGET-COLOR" "CALL-WITH-FRAME"
     "CALL-WITH-KEY" "CALL-WITH-TOOLKIT" "CALL-WITH-PALETTE" "POSITION-MODE"
     "PARENT-SCROLL-POSITION" "OBJECT-ID" "WITH-KEY" "WIDGET-KEY"
     "WIDGET-ID" "FOCUS-WIDGET" "CONTROL" "PANEL"
     "LABEL" "BUTTON" "TAB" "SPACER"
     "HR" "VR" "SPINNER" "POPUP"
     "CONFIRM" "DEFAULT-CONTEXT-MENU" "TOOLBAR" "MENU-BAR" "MENU"
     "MENU-ITEM" "FLOATING-EXPANDER" "CHECKBOX" "RADIO" "DATE-PICKER"
     "SLIDER" "TEXT-FIELD" "CELL" "LIST-ITEM"
     "GAUGE" "CANVAS" "POINT" "CONTOUR"
     "CONTOURS" "SIZING" "FIT" "GROW"
     "FIXED" "PERCENT" "BOX" "BOX-MAKE"
     "BOX-X" "BOX-Y" "BOX-WIDTH" "BOX-HEIGHT"
     "ELEMENT-BOX" "ROW" "COLUMN" "FRAME-TIME"
     "REQUEST-FRAME" "PREVIOUS-BOX" "SCROLL-POSITION" "SCROLL-TO"
     "ACTIVATED-P" "ACTIVATED-IDS" "HOVERED-P" "EVENT"
     "EVENT-KIND" "EVENT-X" "EVENT-Y" "EVENT-ID"
     "EVENT-VALUE" "EVENT-KEY" "EVENT-BUTTON" "EVENT-BUTTONS"
     "EVENT-CLICKS" "EVENT-MODIFIERS" "EVENT-SHORTCUT-P" "EVENT-DRAGGING-P"
     "ELEMENT-CONTENT" "WITH-FRAME" "DECLARE-WIDGET" "WIDGET-TEXT"
     "KEY-PRESSED-P" "TEXT-INPUT-EVENT" "VISIBLE-SPAN" "LIST-INDEX"
     "REVEAL-RECT" "TAKE-EVENTS" "EVENT-TARGETS" "RESET-EDITOR"
     "EDIT-VALUE" "TABLE" "TABLE-ROW" "TABLE-CELL"
     "SEARCHABLE-COMBOBOX" "PALETTE-THUMB" "PALETTE-CONTROL-BACKGROUND" "PALETTE-BACKGROUND"
     "PALETTE-FOREGROUND" "PALETTE-ACCENT" "PALETTE-WINDOW-BACKGROUND" "PALETTE-SELECTION"
     "PALETTE-BORDER" "PALETTE-DISABLED" "PALETTE-DISABLED-ACCENT" "PALETTE-DISABLED-SURFACE"
     "PALETTE-DISABLED-BEVEL-LIGHT" "PALETTE-DISABLED-BEVEL-DARK" "PALETTE-OUTLINE" "PALETTE-LIGHT"
     "PALETTE-SHADOW" "PALETTE-BEVEL-LIGHT" "PALETTE-BEVEL-DARK" "PALETTE-TRACK"
     "PALETTE-CELL-BACKGROUND" "PALETTE-CELL-FOREGROUND" "PALETTE-ON-ACCENT" "TOOLKIT-REVISION"
     "REGISTER-TOOLKIT" "REGISTER-TOOLKIT-RENDERING" "TOOLKIT-PAINT" "TOOLKIT-GEOMETRY"
     "TOOLKIT-NATIVE-LABELS-P" "TOOLKIT-PALETTE" "TOOLKIT-DEFAULTS" "DEFINE-TOOLKIT"
     "*GLASS-DEFAULTS*" "*MOTIF-DEFAULTS*" "*MACOS-DEFAULTS*" "*QT-DEFAULTS*"
     "*GARNET-DEFAULTS*"

     "GEOMETRY" "MAKE-GEOMETRY" "GEOMETRY-LEFT" "GEOMETRY-TOP"
     "GEOMETRY-RIGHT" "GEOMETRY-BOTTOM" "GEOMETRY-MIN-WIDTH" "GEOMETRY-MIN-HEIGHT"
     "GEOMETRY-CENTER-X" "GEOMETRY-CENTER-Y" "GEOMETRY-OFFSET-X" "GEOMETRY-OFFSET-Y"
     "GEOMETRY-TEXT-P" "GEOMETRY-VALUE-P" "WIDGET-GEOMETRY" "TEXT-BOX"

     "FOCUSED-P" "WIDGET-FONT" "SET-DEBUGGER-ENABLED"
     "DEBUGGER-ENABLED-P" "DEBUGGER-STATE" "MAKE-DEBUGGER-STATE" "DEBUGGER-STATE-OPEN-P"
     "DEBUGGER-STATE-SELECTED" "DEBUGGER-STATE-WIDTH" "MAKE-TERMINAL-CONTEXT" "RENDER-TERMINAL")
    ("lui.retained" "BUILD" "DEFAULTS" "USE-OWNED-VALUE"
     "NODE-CONTEXT-MENU" "DRAW" "VISIBLE-P" "CHILDREN"
     "NODE" "NODE-P" "NODE-ID" "NODE-WIDTH"
     "NODE-HEIGHT" "NODE-PADDING" "NODE-POSITION" "NODE-OFFSET-X"
     "NODE-OFFSET-Y" "LABEL" "MAKE-LABEL" "LABEL-P"
     "LABEL-ID" "LABEL-WIDTH" "LABEL-HEIGHT" "LABEL-PADDING"
     "LABEL-POSITION" "LABEL-OFFSET-X" "LABEL-OFFSET-Y" "LABEL-FOREGROUND"
     "LABEL-BACKGROUND" "LABEL-PALETTE" "LABEL-RADIUS" "LABEL-FROST"
     "LABEL-FONT-SIZE" "LABEL-FONT-FAMILY" "LABEL-FONT-WEIGHT" "LABEL-OPACITY"
     "LABEL-ACCENT" "LABEL-PAINTER" "LABEL-TERMINAL-LABEL" "LABEL-TERMINAL-BORDER"
     "LABEL-ACCESSIBLE-NAME" "LABEL-TEXT" "LABEL-DISABLED-P" "BUTTON"
     "MAKE-BUTTON" "BUTTON-P" "BUTTON-ID" "BUTTON-WIDTH"
     "BUTTON-HEIGHT" "BUTTON-PADDING" "BUTTON-POSITION" "BUTTON-OFFSET-X"
     "BUTTON-OFFSET-Y" "BUTTON-FOREGROUND" "BUTTON-BACKGROUND" "BUTTON-PALETTE"
     "BUTTON-RADIUS" "BUTTON-FROST" "BUTTON-FONT-SIZE" "BUTTON-FONT-FAMILY"
     "BUTTON-FONT-WEIGHT" "BUTTON-OPACITY" "BUTTON-ACCENT" "BUTTON-PAINTER"
     "BUTTON-TERMINAL-LABEL" "BUTTON-TERMINAL-BORDER" "BUTTON-ACCESSIBLE-NAME" "BUTTON-TEXT"
     "BUTTON-ON-ACTIVATE" "BUTTON-DISABLED-P" "CHECKBOX" "MAKE-CHECKBOX"
     "CHECKBOX-P" "CHECKBOX-ID" "CHECKBOX-WIDTH" "CHECKBOX-HEIGHT"
     "CHECKBOX-PADDING" "CHECKBOX-POSITION" "CHECKBOX-OFFSET-X" "CHECKBOX-OFFSET-Y"
     "CHECKBOX-FOREGROUND" "CHECKBOX-BACKGROUND" "CHECKBOX-PALETTE" "CHECKBOX-RADIUS"
     "CHECKBOX-FROST" "CHECKBOX-FONT-SIZE" "CHECKBOX-FONT-FAMILY" "CHECKBOX-FONT-WEIGHT"
     "CHECKBOX-OPACITY" "CHECKBOX-ACCENT" "CHECKBOX-PAINTER" "CHECKBOX-TERMINAL-LABEL"
     "CHECKBOX-TERMINAL-BORDER" "CHECKBOX-ACCESSIBLE-NAME" "CHECKBOX-TEXT" "CHECKBOX-ON-CHANGE"
     "CHECKBOX-VALUE" "CHECKBOX-DEFAULT-VALUE" "CHECKBOX-DISABLED-P" "RADIO"
     "MAKE-RADIO" "RADIO-P" "RADIO-ID" "RADIO-WIDTH"
     "RADIO-HEIGHT" "RADIO-PADDING" "RADIO-POSITION" "RADIO-OFFSET-X"
     "RADIO-OFFSET-Y" "RADIO-FOREGROUND" "RADIO-BACKGROUND" "RADIO-PALETTE"
     "RADIO-RADIUS" "RADIO-FROST" "RADIO-FONT-SIZE" "RADIO-FONT-FAMILY"
     "RADIO-FONT-WEIGHT" "RADIO-OPACITY" "RADIO-ACCENT" "RADIO-PAINTER"
     "RADIO-TERMINAL-LABEL" "RADIO-TERMINAL-BORDER" "RADIO-ACCESSIBLE-NAME" "RADIO-CHOICE"
     "RADIO-TEXT" "RADIO-ON-CHANGE" "RADIO-VALUE" "RADIO-DEFAULT-VALUE"
     "RADIO-DISABLED-P" "SLIDER" "MAKE-SLIDER" "SLIDER-P"
     "SLIDER-ID" "SLIDER-WIDTH" "SLIDER-HEIGHT" "SLIDER-PADDING"
     "SLIDER-POSITION" "SLIDER-OFFSET-X" "SLIDER-OFFSET-Y" "SLIDER-FOREGROUND"
     "SLIDER-BACKGROUND" "SLIDER-PALETTE" "SLIDER-RADIUS" "SLIDER-FROST"
     "SLIDER-FONT-SIZE" "SLIDER-FONT-FAMILY" "SLIDER-FONT-WEIGHT" "SLIDER-OPACITY"
     "SLIDER-ACCENT" "SLIDER-PAINTER" "SLIDER-TERMINAL-LABEL" "SLIDER-TERMINAL-BORDER"
     "SLIDER-ACCESSIBLE-NAME" "SLIDER-ON-CHANGE" "SLIDER-VALUE" "SLIDER-DEFAULT-VALUE"
     "SLIDER-DISABLED-P" "SLIDER-MINIMUM" "SLIDER-MAXIMUM" "SLIDER-STEP"
     "SLIDER-TEXT" "TEXT-FIELD" "MAKE-TEXT-FIELD" "TEXT-FIELD-P"
     "TEXT-FIELD-ID" "TEXT-FIELD-WIDTH" "TEXT-FIELD-HEIGHT" "TEXT-FIELD-PADDING"
     "TEXT-FIELD-POSITION" "TEXT-FIELD-OFFSET-X" "TEXT-FIELD-OFFSET-Y" "TEXT-FIELD-FOREGROUND"
     "TEXT-FIELD-BACKGROUND" "TEXT-FIELD-PALETTE" "TEXT-FIELD-RADIUS" "TEXT-FIELD-FROST"
     "TEXT-FIELD-FONT-SIZE" "TEXT-FIELD-FONT-FAMILY" "TEXT-FIELD-FONT-WEIGHT" "TEXT-FIELD-OPACITY"
     "TEXT-FIELD-ACCENT" "TEXT-FIELD-PAINTER" "TEXT-FIELD-TERMINAL-LABEL" "TEXT-FIELD-TERMINAL-BORDER"
     "TEXT-FIELD-ACCESSIBLE-NAME" "TEXT-FIELD-ON-CHANGE" "TEXT-FIELD-VALUE" "TEXT-FIELD-DEFAULT-VALUE"
     "TEXT-FIELD-DISABLED-P" "TEXT-FIELD-PLACEHOLDER" "TEXT-FIELD-PASSWORD-P" "DATE-PICKER"
     "MAKE-DATE-PICKER" "DATE-PICKER-P" "DATE-PICKER-ID" "DATE-PICKER-WIDTH"
     "DATE-PICKER-HEIGHT" "DATE-PICKER-PADDING" "DATE-PICKER-POSITION" "DATE-PICKER-OFFSET-X"
     "DATE-PICKER-OFFSET-Y" "DATE-PICKER-FOREGROUND" "DATE-PICKER-BACKGROUND" "DATE-PICKER-PALETTE"
     "DATE-PICKER-RADIUS" "DATE-PICKER-FROST" "DATE-PICKER-FONT-SIZE" "DATE-PICKER-FONT-FAMILY"
     "DATE-PICKER-FONT-WEIGHT" "DATE-PICKER-OPACITY" "DATE-PICKER-ACCENT" "DATE-PICKER-PAINTER"
     "DATE-PICKER-TERMINAL-LABEL" "DATE-PICKER-TERMINAL-BORDER" "DATE-PICKER-ACCESSIBLE-NAME" "DATE-PICKER-ON-CHANGE"
     "DATE-PICKER-VALUE" "DATE-PICKER-DISABLED-P" "DATE-PICKER-DEFAULT-VALUE" "SEARCHABLE-COMBOBOX" "MAKE-SEARCHABLE-COMBOBOX"
     "SEARCHABLE-COMBOBOX-P" "SEARCHABLE-COMBOBOX-ID" "SEARCHABLE-COMBOBOX-WIDTH" "SEARCHABLE-COMBOBOX-HEIGHT"
     "SEARCHABLE-COMBOBOX-PADDING" "SEARCHABLE-COMBOBOX-POSITION" "SEARCHABLE-COMBOBOX-OFFSET-X" "SEARCHABLE-COMBOBOX-OFFSET-Y"
     "SEARCHABLE-COMBOBOX-FOREGROUND" "SEARCHABLE-COMBOBOX-BACKGROUND" "SEARCHABLE-COMBOBOX-PALETTE" "SEARCHABLE-COMBOBOX-RADIUS"
     "SEARCHABLE-COMBOBOX-FROST" "SEARCHABLE-COMBOBOX-FONT-SIZE" "SEARCHABLE-COMBOBOX-FONT-FAMILY" "SEARCHABLE-COMBOBOX-FONT-WEIGHT"
     "SEARCHABLE-COMBOBOX-OPACITY" "SEARCHABLE-COMBOBOX-ACCENT" "SEARCHABLE-COMBOBOX-PAINTER" "SEARCHABLE-COMBOBOX-TERMINAL-LABEL"
     "SEARCHABLE-COMBOBOX-TERMINAL-BORDER" "SEARCHABLE-COMBOBOX-ACCESSIBLE-NAME" "SEARCHABLE-COMBOBOX-CHOICES" "SEARCHABLE-COMBOBOX-ON-CHANGE"
     "SEARCHABLE-COMBOBOX-VALUE" "SEARCHABLE-COMBOBOX-DEFAULT-VALUE" "SEARCHABLE-COMBOBOX-DISABLED-P" "SEARCHABLE-COMBOBOX-PLACEHOLDER"
     "SEARCHABLE-COMBOBOX-MAX-RESULTS" "SEARCHABLE-COMBOBOX-PASSWORD-P" "GAUGE" "MAKE-GAUGE"
     "GAUGE-P" "GAUGE-ID" "GAUGE-WIDTH" "GAUGE-HEIGHT"
     "GAUGE-PADDING" "GAUGE-POSITION" "GAUGE-OFFSET-X" "GAUGE-OFFSET-Y"
     "GAUGE-FOREGROUND" "GAUGE-BACKGROUND" "GAUGE-PALETTE" "GAUGE-RADIUS"
     "GAUGE-FROST" "GAUGE-FONT-SIZE" "GAUGE-FONT-FAMILY" "GAUGE-FONT-WEIGHT"
     "GAUGE-OPACITY" "GAUGE-ACCENT" "GAUGE-PAINTER" "GAUGE-TERMINAL-LABEL"
     "GAUGE-TERMINAL-BORDER" "GAUGE-ACCESSIBLE-NAME" "GAUGE-FRACTION" "GAUGE-DISABLED-P"
     "SPINNER" "MAKE-SPINNER" "SPINNER-P" "SPINNER-ID"
     "SPINNER-WIDTH" "SPINNER-HEIGHT" "SPINNER-PADDING" "SPINNER-POSITION"
     "SPINNER-OFFSET-X" "SPINNER-OFFSET-Y" "SPINNER-FOREGROUND" "SPINNER-BACKGROUND"
     "SPINNER-PALETTE" "SPINNER-RADIUS" "SPINNER-FROST" "SPINNER-FONT-SIZE"
     "SPINNER-FONT-FAMILY" "SPINNER-FONT-WEIGHT" "SPINNER-OPACITY" "SPINNER-ACCENT"
     "SPINNER-PAINTER" "SPINNER-TERMINAL-LABEL" "SPINNER-TERMINAL-BORDER" "SPINNER-ACCESSIBLE-NAME"
     "SPINNER-DISABLED-P" "SPACER" "MAKE-SPACER" "SPACER-P"
     "SPACER-ID" "SPACER-WIDTH" "SPACER-HEIGHT" "SPACER-PADDING"
     "SPACER-POSITION" "SPACER-OFFSET-X" "SPACER-OFFSET-Y" "HR"
     "MAKE-HR" "HR-P" "HR-ID" "HR-WIDTH"
     "HR-HEIGHT" "HR-PADDING" "HR-POSITION" "HR-OFFSET-X"
     "HR-OFFSET-Y" "HR-FOREGROUND" "HR-BACKGROUND" "HR-PALETTE"
     "HR-RADIUS" "HR-FROST" "HR-FONT-SIZE" "HR-FONT-FAMILY"
     "HR-FONT-WEIGHT" "HR-OPACITY" "HR-ACCENT" "HR-PAINTER"
     "HR-TERMINAL-LABEL" "HR-TERMINAL-BORDER" "HR-ACCESSIBLE-NAME" "HR-DISABLED-P"
     "VR" "MAKE-VR" "VR-P" "VR-ID"
     "VR-WIDTH" "VR-HEIGHT" "VR-PADDING" "VR-POSITION"
     "VR-OFFSET-X" "VR-OFFSET-Y" "VR-FOREGROUND" "VR-BACKGROUND"
     "VR-PALETTE" "VR-RADIUS" "VR-FROST" "VR-FONT-SIZE"
     "VR-FONT-FAMILY" "VR-FONT-WEIGHT" "VR-OPACITY" "VR-ACCENT"
     "VR-PAINTER" "VR-TERMINAL-LABEL" "VR-TERMINAL-BORDER" "VR-ACCESSIBLE-NAME"
     "VR-DISABLED-P" "CELL" "MAKE-CELL" "CELL-P"
     "CELL-ID" "CELL-WIDTH" "CELL-HEIGHT" "CELL-PADDING"
     "CELL-POSITION" "CELL-OFFSET-X" "CELL-OFFSET-Y" "CELL-FOREGROUND"
     "CELL-BACKGROUND" "CELL-PALETTE" "CELL-RADIUS" "CELL-FROST"
     "CELL-FONT-SIZE" "CELL-FONT-FAMILY" "CELL-FONT-WEIGHT" "CELL-OPACITY"
     "CELL-ACCENT" "CELL-PAINTER" "CELL-TERMINAL-LABEL" "CELL-TERMINAL-BORDER"
     "CELL-ACCESSIBLE-NAME" "CELL-TEXT" "CELL-ON-ACTIVATE" "CELL-DISABLED-P"
     "CELL-SELECTED-P" "LIST-ITEM" "MAKE-LIST-ITEM" "LIST-ITEM-P"
     "LIST-ITEM-ID" "LIST-ITEM-WIDTH" "LIST-ITEM-HEIGHT" "LIST-ITEM-PADDING"
     "LIST-ITEM-POSITION" "LIST-ITEM-OFFSET-X" "LIST-ITEM-OFFSET-Y" "LIST-ITEM-FOREGROUND"
     "LIST-ITEM-BACKGROUND" "LIST-ITEM-PALETTE" "LIST-ITEM-RADIUS" "LIST-ITEM-FROST"
     "LIST-ITEM-FONT-SIZE" "LIST-ITEM-FONT-FAMILY" "LIST-ITEM-FONT-WEIGHT" "LIST-ITEM-OPACITY"
     "LIST-ITEM-ACCENT" "LIST-ITEM-PAINTER" "LIST-ITEM-TERMINAL-LABEL" "LIST-ITEM-TERMINAL-BORDER"
     "LIST-ITEM-ACCESSIBLE-NAME" "LIST-ITEM-TEXT" "LIST-ITEM-ON-ACTIVATE" "LIST-ITEM-DISABLED-P"
     "LIST-ITEM-SELECTED-P" "TAB" "MAKE-TAB" "TAB-P"
     "TAB-ID" "TAB-WIDTH" "TAB-HEIGHT" "TAB-PADDING"
     "TAB-POSITION" "TAB-OFFSET-X" "TAB-OFFSET-Y" "TAB-FOREGROUND"
     "TAB-BACKGROUND" "TAB-PALETTE" "TAB-RADIUS" "TAB-FROST"
     "TAB-FONT-SIZE" "TAB-FONT-FAMILY" "TAB-FONT-WEIGHT" "TAB-OPACITY"
     "TAB-ACCENT" "TAB-PAINTER" "TAB-TERMINAL-LABEL" "TAB-TERMINAL-BORDER"
     "TAB-ACCESSIBLE-NAME" "TAB-TEXT" "TAB-ON-ACTIVATE" "TAB-DISABLED-P"
     "TAB-SELECTED-P" "CANVAS" "MAKE-CANVAS" "CANVAS-P"
     "CANVAS-ID" "CANVAS-WIDTH" "CANVAS-HEIGHT" "CANVAS-PADDING"
     "CANVAS-POSITION" "CANVAS-OFFSET-X" "CANVAS-OFFSET-Y" "CANVAS-FOREGROUND"
     "CANVAS-BACKGROUND" "CANVAS-PALETTE" "CANVAS-RADIUS" "CANVAS-FROST"
     "CANVAS-FONT-SIZE" "CANVAS-FONT-FAMILY" "CANVAS-FONT-WEIGHT" "CANVAS-OPACITY"
     "CANVAS-ACCENT" "CANVAS-PAINTER" "CANVAS-TERMINAL-LABEL" "CANVAS-TERMINAL-BORDER"
     "CANVAS-ACCESSIBLE-NAME" "CANVAS-COMMANDS" "CANVAS-DISABLED-P" "ROW"
     "MAKE-ROW" "ROW-P" "ROW-ID" "ROW-WIDTH"
     "ROW-HEIGHT" "ROW-PADDING" "ROW-POSITION" "ROW-OFFSET-X"
     "ROW-OFFSET-Y" "ROW-ALIGN" "ROW-CROSS-ALIGN" "ROW-CLIP-P"
     "ROW-SCROLL-P" "ROW-SCROLLBAR-P" "ROW-SCROLLBAR-WIDTH" "ROW-INTERACTIVE-P"
     "ROW-KEYBOARD-FOCUS-P" "ROW-POINTER-FOCUS-P" "ROW-ACCESSIBLE-NAME" "ROW-CLICKABLE-P"
     "ROW-DISABLED-P" "ROW-ON-ACTIVATE" "ROW-CHILDREN" "ROW-GAP"
     "COLUMN" "MAKE-COLUMN" "COLUMN-P" "COLUMN-ID"
     "COLUMN-WIDTH" "COLUMN-HEIGHT" "COLUMN-PADDING" "COLUMN-POSITION"
     "COLUMN-OFFSET-X" "COLUMN-OFFSET-Y" "COLUMN-ALIGN" "COLUMN-CROSS-ALIGN"
     "COLUMN-CLIP-P" "COLUMN-SCROLL-P" "COLUMN-SCROLLBAR-P" "COLUMN-SCROLLBAR-WIDTH"
     "COLUMN-INTERACTIVE-P" "COLUMN-KEYBOARD-FOCUS-P" "COLUMN-POINTER-FOCUS-P" "COLUMN-ACCESSIBLE-NAME"
     "COLUMN-CLICKABLE-P" "COLUMN-DISABLED-P" "COLUMN-ON-ACTIVATE" "COLUMN-CHILDREN"
     "COLUMN-GAP" "PANEL" "MAKE-PANEL" "PANEL-P"
     "PANEL-ID" "PANEL-WIDTH" "PANEL-HEIGHT" "PANEL-PADDING"
     "PANEL-POSITION" "PANEL-OFFSET-X" "PANEL-OFFSET-Y" "PANEL-ALIGN"
     "PANEL-CROSS-ALIGN" "PANEL-CLIP-P" "PANEL-SCROLL-P" "PANEL-SCROLLBAR-P"
     "PANEL-SCROLLBAR-WIDTH" "PANEL-INTERACTIVE-P" "PANEL-KEYBOARD-FOCUS-P" "PANEL-POINTER-FOCUS-P"
     "PANEL-CLICKABLE-P" "PANEL-DISABLED-P" "PANEL-ON-ACTIVATE" "PANEL-CHILDREN"
     "PANEL-FOREGROUND" "PANEL-BACKGROUND" "PANEL-PALETTE" "PANEL-RADIUS"
     "PANEL-FROST" "PANEL-FONT-SIZE" "PANEL-FONT-FAMILY" "PANEL-FONT-WEIGHT"
     "PANEL-OPACITY" "PANEL-ACCENT" "PANEL-PAINTER" "PANEL-TERMINAL-LABEL"
     "PANEL-TERMINAL-BORDER" "PANEL-ACCESSIBLE-NAME" "PANEL-GAP" "PANEL-DIRECTION"
     "TABLE" "MAKE-TABLE" "TABLE-P" "TABLE-ID"
     "TABLE-WIDTH" "TABLE-HEIGHT" "TABLE-PADDING" "TABLE-POSITION"
     "TABLE-OFFSET-X" "TABLE-OFFSET-Y" "TABLE-ALIGN" "TABLE-CROSS-ALIGN"
     "TABLE-CLIP-P" "TABLE-SCROLL-P" "TABLE-SCROLLBAR-P" "TABLE-SCROLLBAR-WIDTH"
     "TABLE-INTERACTIVE-P" "TABLE-KEYBOARD-FOCUS-P" "TABLE-POINTER-FOCUS-P" "TABLE-ACCESSIBLE-NAME"
     "TABLE-CLICKABLE-P" "TABLE-DISABLED-P" "TABLE-ON-ACTIVATE" "TABLE-CHILDREN"
     "TABLE-GAP" "TABLE-COLUMN-GAP" "TABLE-ROW" "MAKE-TABLE-ROW"
     "TABLE-ROW-P" "TABLE-ROW-ID" "TABLE-ROW-WIDTH" "TABLE-ROW-HEIGHT"
     "TABLE-ROW-PADDING" "TABLE-ROW-POSITION" "TABLE-ROW-OFFSET-X" "TABLE-ROW-OFFSET-Y"
     "TABLE-ROW-ALIGN" "TABLE-ROW-CROSS-ALIGN" "TABLE-ROW-CLIP-P" "TABLE-ROW-SCROLL-P"
     "TABLE-ROW-SCROLLBAR-P" "TABLE-ROW-SCROLLBAR-WIDTH" "TABLE-ROW-INTERACTIVE-P" "TABLE-ROW-KEYBOARD-FOCUS-P"
     "TABLE-ROW-POINTER-FOCUS-P" "TABLE-ROW-ACCESSIBLE-NAME" "TABLE-ROW-CLICKABLE-P" "TABLE-ROW-DISABLED-P"
     "TABLE-ROW-ON-ACTIVATE" "TABLE-ROW-CHILDREN" "TABLE-CELL" "MAKE-TABLE-CELL"
     "TABLE-CELL-P" "TABLE-CELL-ID" "TABLE-CELL-WIDTH" "TABLE-CELL-HEIGHT"
     "TABLE-CELL-PADDING" "TABLE-CELL-POSITION" "TABLE-CELL-OFFSET-X" "TABLE-CELL-OFFSET-Y"
     "TABLE-CELL-ALIGN" "TABLE-CELL-CROSS-ALIGN" "TABLE-CELL-CLIP-P" "TABLE-CELL-SCROLL-P"
     "TABLE-CELL-SCROLLBAR-P" "TABLE-CELL-SCROLLBAR-WIDTH" "TABLE-CELL-INTERACTIVE-P" "TABLE-CELL-KEYBOARD-FOCUS-P"
     "TABLE-CELL-POINTER-FOCUS-P" "TABLE-CELL-ACCESSIBLE-NAME" "TABLE-CELL-CLICKABLE-P" "TABLE-CELL-DISABLED-P"
     "TABLE-CELL-ON-ACTIVATE" "TABLE-CELL-CHILDREN" "TABLE-CELL-GAP" "TABLE-CELL-COLUMN-SPAN"
     "NODE-VISIBLE-P" "LABEL-VISIBLE-P" "BUTTON-VISIBLE-P" "CHECKBOX-VISIBLE-P"
     "RADIO-VISIBLE-P" "SLIDER-VISIBLE-P" "TEXT-FIELD-VISIBLE-P" "DATE-PICKER-VISIBLE-P"
     "SEARCHABLE-COMBOBOX-VISIBLE-P" "GAUGE-VISIBLE-P" "SPINNER-VISIBLE-P" "SPACER-VISIBLE-P"
     "HR-VISIBLE-P" "VR-VISIBLE-P" "CELL-VISIBLE-P" "LIST-ITEM-VISIBLE-P"
     "TAB-VISIBLE-P" "CANVAS-VISIBLE-P" "ROW-VISIBLE-P" "COLUMN-VISIBLE-P"
     "PANEL-VISIBLE-P" "TABLE-VISIBLE-P" "TABLE-ROW-VISIBLE-P" "TABLE-CELL-VISIBLE-P")
    ("lui.backend"
     "WEB-MOUNT" "WEB-UNMOUNT" "WEB-REFRESH" "TERMINAL-TEXT-WIDTH"
     "TERMINAL-TEXT-LINES" "TERMINAL-CELL-EDGE" "RENDER-PDF" "*PDF-OUTPUT*")))

;; Read syntax, never evaluate application forms or load foreign libraries.
(defun token-end-p (character)
  (or (null character)
      (find character '(#\Space #\Tab #\Newline #\Return #\Page #\( #\) #\' #\` #\, #\" #\;))))

(defun neutral-source (text)
  "Escape package markers without changing strings, comments or characters."
  (with-input-from-string (input text)
    (with-output-to-string (output)
      (labels ((copy-quoted (delimiter)
                 (write-char delimiter output)
                 (loop :for c := (read-char input nil) :while c
                       :do (write-char c output)
                       (cond ((char= c #\\)
                              (let ((next (read-char input nil)))
                                (when next (write-char next output))))
                             ((char= c delimiter) (return)))))
               (copy-block ()
                 (write-string "#|" output)
                 (loop :with depth := 1
                       :for c := (read-char input nil) :while c
                       :for next := (peek-char nil input nil)
                       :do (write-char c output)
                       (cond ((and (char= c #\#) (eql next #\|))
                              (write-char (read-char input) output)
                              (incf depth))
                             ((and (char= c #\|) (eql next #\#))
                              (write-char (read-char input) output)
                              (when (zerop (decf depth)) (return))))))
               (copy-token (first)
                 (let ((token
                        (with-output-to-string (part)
                          (write-char first part)
                          (loop :for c := (peek-char nil input nil)
                                :until (token-end-p c)
                                :do (write-char (read-char input) part)))))
                   (loop :for c :across token :for i :from 0
                         :do (when (and (char= c #\:) (> i 0)
                                        (not (char= (char token 0) #\:))
                                        (not (and (= i 1) (char= first #\#))))
                               (write-char #\\ output))
                         (write-char c output)))))
        (loop :for c := (read-char input nil) :while c
              :do (cond
                    ((or (char= c #\") (char= c #\|)) (copy-quoted c))
                    ((char= c #\;)
                     (write-char c output)
                     (loop :for next := (read-char input nil) :while next
                           :do (write-char next output)
                           :when (char= next #\Newline) :do (return)))
                    ((and (char= c #\#)
                          (eql (peek-char nil input nil) #\|))
                     (read-char input) (copy-block))
                    ((and (char= c #\#)
                          (eql (peek-char nil input nil) #\\))
                     (write-string "#\\" output) (read-char input)
                     (let ((next (read-char input nil)))
                       (when next (write-char next output)))
                     (loop :for next := (peek-char nil input nil)
                           :until (token-end-p next)
                           :do (write-char (read-char input) output)))
                    ((token-end-p c) (write-char c output))
                    (t (copy-token c))))))))

(defun source-readtable ()
  (let ((table (copy-readtable nil)))
    (flet ((conditional (stream character argument)
             (declare (ignore character argument))
             (read stream t nil t)
             (read stream t nil t))
           (javascript (stream character argument)
             (declare (ignore character argument))
             (if (eql (peek-char nil stream nil) #\")
                 (read stream t nil t)
                 (loop :until (token-end-p (peek-char nil stream nil))
                       :do (read-char stream)))
             :javascript))
      ;; Retain every conditional branch: this is a cross-platform reference.
      (set-dispatch-macro-character #\# #\+ #'conditional table)
      (set-dispatch-macro-character #\# #\- #'conditional table)
      (set-dispatch-macro-character #\# #\j #'javascript table))
    table))

(defun local-name (symbol)
  (let* ((name (string symbol))
         (colon (position #\: name :from-end t)))
    (if colon (subseq name (1+ colon)) name)))

(defun reference-symbol-p (package name policy)
  (let ((symbols (cdr (assoc package policy :test #'string=))))
    (or (eq symbols :all)
        (member (local-name name) symbols :test #'string=))))

(defun named-p (symbol name)
  (and (symbolp symbol) (string= (local-name symbol) name)))

(defun plain-form (form)
  (cond ((keywordp form) form)
        ((symbolp form) (intern (local-name form) :cl-user))
        ((consp form) (cons (plain-form (car form)) (plain-form (cdr form))))
        (t form)))

(defun signature (name args)
  (let ((*package* (find-package :cl-user))
        (*print-case* :downcase)
        (*print-pretty* nil)
        (*print-circle* nil))
    ;; Auxiliary constructor bindings are implementation details, not arguments.
    (write-to-string
     (cons (plain-form name)
           (plain-form (subseq args 0 (position '&aux args)))))))

(defun typed-arguments (arguments)
  (let ((state :required))
    (mapcar (lambda (argument)
              (cond
                ((member argument '(&optional &rest &key &aux))
                 (setf state argument) argument)
                ((atom argument) argument)
                ((eq state :required) (first argument))
                ((consp (first argument))
                 (cons (caar argument) (cdr argument)))
                (t argument)))
            arguments)))

(defun source-files ()
  (remove-if (lambda (path)
               (let ((name (pathname-name path)))
                 (char= #\. (char name 0))))
             (directory "modules/*/*.lisp")))

(defun enum-source-forms (form current)
  "Describe DEFENUM as ordinary declarations without evaluating source or creating packages."
  (let* ((name (second form))
         (options (cddr form))
         (package (assoc :package options))
         (members (cdr (assoc :members options)))
         (names (mapcar (lambda (member) (if (consp member) (first member) member)) members))
         (template (or (second (assoc :member-documentation options)) "The ~A enum member.")))
    (append
     (when package
       `((defpackage ,(second package) ,@(cddr package) (:export ,name ,@names))
         (in-package ,(second package))))
     (loop :for member :in members :for symbol :in names
           :collect `(defconstant ,symbol nil
                       ,(if (consp member) (second member) (format nil template (local-name symbol)))))
     `((deftype ,name () ,(or (second (assoc :documentation options)) (format nil "A member of ~A." name))))
     (when package `((in-package ,current))))))

(defun collect-entries (&optional (paths (source-files)) (policy *public-api*))
  "Extract curated application/extension exports, resolving internal reexports.
POLICY maps package names to symbol-name lists or :ALL. All source declarations
are read for resolution; only explicitly selected exports enter the reference."
  (let ((packages (make-hash-table :test 'equal))
        (definitions (make-hash-table :test 'equal))
        (setters (make-hash-table :test 'equal))
        (structure-slots (make-hash-table :test 'equal))
        (widget-option-groups nil)
        (current "cl-user")
        (source ""))
    (labels
        ((key (package name) (list package (local-name name)))
         (definition-package (package name &optional seen)
           ;; An implementation can define a public symbol imported from an
           ;; interface package. Record it under the symbol's declared owner.
           (let ((import
                  (find-if
                   (lambda (option)
                     (and (eq (car option) :import-from)
                          (find (local-name name) (cddr option)
                                :key #'local-name :test #'string=)))
                   (gethash package packages))))
             (if (and import (not (member package seen :test #'equal)))
                 (definition-package
                     (string-downcase (string (second import))) name
                   (cons package seen))
                 package)))
         (definition-key (name) (key (definition-package current name) name))
         (record (name kind args documentation)
           (when (consp name)
             (setf (gethash (definition-key (second name)) setters)
                   (signature name args))
             (return-from record nil))
           (let ((base name))
             (setf (gethash (definition-key base) definitions)
                   (list :package (definition-package current base)
                         :name (local-name base) :kind kind
                         :signature (if (member kind '(:variable :constant :structure :type :condition))
                                        (string-downcase (local-name base))
                                        (signature name args))
                         :documentation (or documentation "")
                         :source source))))
         (structure (form)
           (let* ((spec (second form))
                  (name (if (consp spec) (car spec) spec))
                  (options (when (consp spec) (cdr spec)))
                  (slots (cddr form))
                  (doc (when (stringp (car slots)) (pop slots)))
                  (prefix (concatenate 'string (local-name name) "-")))
             (let* ((include (assoc :include options))
                    (parent (second include)))
               (when parent
                 (setf slots
                       (append
                        (loop :for slot :in (gethash (definition-key parent) structure-slots)
                              :for name := (if (consp slot) (car slot) slot)
                              :for override := (assoc name (cddr include))
                              :collect (if override
                                           (list name (second override)) slot))
                        slots))))
             (setf (gethash (definition-key name) structure-slots) slots)
             (record name :structure nil doc)
             (let ((constructors
                    (remove-if-not (lambda (x) (eq (car x) :constructor))
                                   options)))
               (dolist (constructor
                         (or constructors
                             (list (list :constructor
                                         (intern (concatenate 'string "MAKE-" (string name)))))))
                 (when (second constructor)
                   (record
                    (second constructor) :function
                    (if (cddr constructor)
                        (loop :for arg :in (third constructor)
                              :collect (if (and (consp arg) (consp (first arg))
                                                (eq (second arg) :inherit))
                                           (intern (string (caar arg)))
                                           arg))
                        (cons '&key
                              (mapcar (lambda (slot)
                                        (if (consp slot)
                                            (list (first slot) (second slot))
                                            slot)) slots)))
                    (if (and (eq (second constructor) name) doc)
                        doc (format nil "Construct a ~A." name))))))
             (dolist (pair `((:predicate ,(concatenate 'string (string name) "-P") (object))
                             (:copier ,(concatenate 'string "COPY-" (string name))
                                      (instance))))
               (let* ((option (assoc (first pair) options))
                      (symbol (if option (second option)
                                  (intern (second pair)))))
                 (when symbol
                   (record symbol :function (third pair)
                           (format nil "~A for ~A." (first pair) name)))))
             (let ((option (assoc :conc-name options)))
               (when option (setf prefix (or (second option) ""))))
             (dolist (slot slots)
               (let ((slot-name (if (consp slot) (car slot) slot)))
                 ;; Retained LOCAL-* slots expose boolean predicates without the inheritance marker.
                 (when (and (consp slot) (eq (second slot) :inherit)
                            (eql 0 (search "LOCAL-" (string slot-name))))
                   (record (intern (concatenate 'string prefix (subseq (string slot-name) 6)))
                           :function '(instance)
                           "Read the local boolean or its fallback. SETF overrides inherited defaults."))
                 (record (intern (concatenate 'string (string prefix) (string slot-name)))
                         :function '(instance)
                         (format nil "Read~A the ~A slot of ~A."
                                 (if (and (consp slot)
                                          (getf (cddr slot) :read-only))
                                     "" " or set")
                                 slot-name name))))))
         (widget-arguments (arguments groups keys)
           (let* ((shared (loop :for group :in groups
                                :append (cdr (assoc group widget-option-groups))))
                  (keywords (append shared keys '(options))))
             (if (member '&body arguments)
                 (append (remove '&body arguments)
                         (list (cons '&key keywords) '&body 'body))
                 (append arguments (cons '&key keywords)))))
         (walk (form)
           (when (consp form)
             (let ((head (local-name (car form))))
               (cond
                 ((string= head "DEFENUM")
                  (mapc #'walk (enum-source-forms form current)))
                 ((string= head "DEFPACKAGE")
                  (let ((package (string-downcase (string (second form)))))
                    (setf (gethash package packages) (cddr form))))
                 ((string= head "IN-PACKAGE")
                  (setf current (string-downcase (string (second form)))))
                 ((member head '("PROGN" "EVAL-WHEN") :test #'string=)
                  (mapc #'walk (if (string= head "PROGN") (cdr form) (cddr form))))
                 ((and (string= head "DEFPARAMETER")
                       (named-p (second form) "*WIDGET-OPTION-GROUPS*"))
                  (setf widget-option-groups (second (third form))))
                 ((string= head "DEFINE-WIDGET-OPTIONS")
                  (destructuring-bind (operator name args groups keys doc &rest body)
                      form
                    (declare (ignore operator body))
                    (record name :macro (widget-arguments args groups keys) doc)))
                 ((member head '("DEFINE-CONTROL" "DEFINE-WIDGET") :test #'string=)
                  (destructuring-bind (operator name args keys doc &rest body) form
                    (declare (ignore operator body))
                    (let* ((value-p (find "VALUE" args :key #'local-name :test #'string=))
                           (positional (remove-if
                                        (lambda (arg)
                                          (member (local-name arg) '("ID" "VALUE") :test #'string=))
                                        args))
                           (groups (list* 'placement 'appearance
                                          (when value-p '(value)))))
                      (when (string= head "DEFINE-CONTROL")
                        (push 'disabled-p keys))
                      (record name :macro (widget-arguments positional groups keys) doc))))
                 ((string= head "DEFGENERIC")
                  (record (second form) :function (third form)
                          (second (assoc :documentation (cdddr form)))))
                 ((member head '("DEFUN" "DEFMACRO" "FN") :test #'string=)
                  (let* ((name (second form))
                         (args (third form))
                         (kind (if (string= head "DEFMACRO") :macro :function)))
                    (when (string= head "FN")
                      (when (consp name) (setf name (car name)))
                      (setf args (typed-arguments args)))
                    (record name kind args
                            (when (stringp (fourth form)) (fourth form)))))
                 ((string= head "DEFCFUN")
                  (let* ((spec (second form))
                         (name (if (consp spec) (second spec) spec))
                         (body (cdddr form)))
                    (record name :function
                            (mapcar #'first (remove-if #'stringp body))
                            (find-if #'stringp body))))
                 ((string= head "DEFINE-CONDITION")
                  (record (second form) :condition nil
                          (second (assoc :documentation (cddddr form))))
                  (dolist (slot (fourth form))
                    (let ((reader (getf (cdr slot) :reader)))
                      (when reader
                        (record reader :function '(condition) (getf (cdr slot) :documentation))))))
                 ((member head '("DEFSTRUCT" "DEFSTRUCT*") :test #'string=)
                  (structure form))
                 ((member head '("DEFVAR" "DEFPARAMETER" "DEFCONSTANT") :test #'string=)
                  (record (second form)
                          (if (string= head "DEFCONSTANT") :constant :variable)
                          nil (when (stringp (fourth form)) (fourth form))))
                 ((string= head "DEFTYPE")
                  (record (second form) :type nil
                          (when (stringp (fourth form)) (fourth form))))
                 ((string= head "SETF")
                  (loop :for (place value) :on (cdr form) :by #'cddr
                        :when (and (consp place)
                                   (named-p (car place) "DOCUMENTATION")
                                   (consp (second place))
                                   (named-p (car (second place)) "QUOTE")
                                   (stringp value))
                        :do (let ((entry (gethash
                                          (definition-key (second (second place)))
                                          definitions)))
                              (when entry
                                (setf (getf entry :documentation)
                                      value)))))
                 ((string= head "DEFINE-TOOLKIT")
                  ;; These package-qualified controls forward to the LUI API.
                  (dolist (binding (cdddr form))
                    (record (second binding) :shared-widget nil nil)))))))
         (resolve (package name &optional seen)
           (unless (member package seen :test #'equal)
             (or (gethash (key package name) definitions)
                 (loop :for option :in (gethash package packages)
                       :thereis
                       (and (eq (car option) :import-from)
                            (find (local-name name) (cddr option)
                                  :key #'local-name :test #'string=)
                            (resolve (string-downcase (string (second option)))
                                     name (cons package seen))))
                 (loop :for option :in (gethash package packages)
                       :thereis
                       (and (eq (car option) :use)
                            (loop :for parent :in (cdr option)
                                  :thereis
                                  (resolve (string-downcase (string parent))
                                           name (cons package seen)))))))))
      (let ((*package* (find-package :%lui.docs.data))
            (*readtable* (source-readtable))
            (*read-eval* nil))
        (dolist (path (sort (copy-list paths) #'string< :key #'namestring))
          (setf current "cl-user"
                source (enough-namestring path *default-pathname-defaults*))
          (with-open-file (input path)
            (let ((text (make-string (file-length input))))
              (read-sequence text input)
              (with-input-from-string (stream (neutral-source text))
                (loop :for form := (read stream nil stream)
                      :until (eq form stream) :do (walk form)))))))
      (let ((entries nil))
        (maphash
         (lambda (package options)
           (dolist (option options)
             (when (eq (car option) :export)
               (dolist (name (remove-if-not
                              (lambda (name)
                                (and (reference-symbol-p package name policy)
                                     (not (eq :shared-widget (getf (resolve package name) :kind)))))
                              (cdr option)))
                 (let* ((definition (resolve package name))
                        (entry (copy-list definition)))
                   (unless entry
                     (error "No source definition for ~A:~A." package name))
                   (let ((setter (gethash (key (getf entry :package) name) setters)))
                     (when setter
                       (setf (getf entry :signature)
                             (format nil "~A~%~A" (getf entry :signature) setter))))
                   (setf (getf entry :package) package)
                   (push entry entries))))))
         packages)
        (sort entries #'string<
              :key (lambda (entry)
                     (format nil "~A:~A" (getf entry :package) (getf entry :name))))))))

(defun write-data (entries &optional (path "build/docs-data.lisp"))
  "Write deterministic Lisp data, loaded after EXAMPLES/DOCS.LISP."
  (ensure-directories-exist path)
  (with-open-file (output path :direction :output :if-exists :supersede)
    (write-line ";; Generated by scripts/docs-data.lisp; do not edit." output)
    (write-line "(in-package #:%lui.docs)" output)
    (write-line "(defparameter *entries*" output)
    (write-char #\' output)
    (let ((*print-case* :downcase)
          (*print-pretty* t)
          (*print-right-margin* 76))
      (write entries :stream output :escape t))
    (write-line ")" output)))

(defun main ()
  (let ((entries (collect-entries)))
    (write-data entries)
    (format t "Generated ~D public API entries in build/docs-data.lisp.~%" (length entries))))

(unless (uiop:getenv "LUI_DOCS_LIBRARY_ONLY") (main))
