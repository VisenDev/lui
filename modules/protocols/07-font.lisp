(defpackage #:lui.font
  (:use #:cl #:%lui.fn #:lui.geometry)
  (:export #:font-units-per-em #:font #:make-font #:font-size #:font-loader
           #:font-owner
           #:font-faces #:font-family #:font-weight #:font-css-value
           #:font-css-size #:font-metrics #:font-cache #:font-wrapped
           #:%*open-font* #:%*font-operations* #:%font-loader
           #:open-font #:close-font #:text-width #:line-height #:baseline
           #:wrap-text #:glyph-polygons #:font-face #:%glyph-metrics
           #:%font-css
           #:*font-path* #:*font-paths* #:*font-directories* #:*font-names*
           #:*font-discovery-p*))
(in-package #:lui.font)

(defvar *font-path* nil "Override the base TrueType file; otherwise use LUI_FONT or font search.")

(defvar *font-discovery-p* t
    "Use Linux font-discovery after configured filename search; ignored elsewhere.
Set NIL before opening a window to use only explicit paths and directories.")

(defvar *font-paths* nil
    "Optional ((family weight) . pathname) overrides for additional font faces.")

(defvar *font-directories*
    '("/usr/share/fonts/dejavu-sans-fonts/"
      "/usr/share/fonts/dejavu-sans-mono-fonts/"
      "/usr/share/fonts/truetype/dejavu/"
      "/usr/share/fonts/liberation-sans-fonts/"
      "/usr/share/fonts/liberation-mono-fonts/"
      "/usr/share/fonts/truetype/liberation2/"
      "/usr/share/fonts/truetype/liberation/"
      "C:/Windows/Fonts/" "/System/Library/Fonts/Supplemental/")
    "Ordered font search roots; subdirectories are searched after direct matches.")

(defvar *font-names*
    '(((:sans-serif :normal) "DejaVuSans.ttf" "arial.ttf" "Arial.ttf"
       "LiberationSans-Regular.ttf")
      ((:sans-serif :bold) "DejaVuSans-Bold.ttf" "arialbd.ttf" "Arial Bold.ttf"
       "LiberationSans-Bold.ttf")
      ((:monospace :normal) "LiberationMono-Regular.ttf" "DejaVuSansMono.ttf"
       "cour.ttf" "Courier New.ttf")
      ((:monospace :bold) "LiberationMono-Bold.ttf" "DejaVuSansMono-Bold.ttf"
       "courbd.ttf" "Courier New Bold.ttf"))
    "Candidate filenames in preference order for each (family weight).")

(defvar %*open-font* nil "Installed host font opener, or NIL without a backend.")
(defvar %*font-operations* (make-hash-table :test 'eq)
  "Default operations captured by host-created fonts.")

(defstruct font
  "Font metrics and opaque host data. OPERATIONS maps operation keywords to
functions receiving this font first. Custom renderers may provide their own
metrics without loading any native font library."
  (operations %*font-operations* :type hash-table)
  (loader nil :type t)
  (owner nil :type (or null font))
  (faces (make-array 4 :element-type '(or null font) :initial-element nil)
         :type (vector (or null font) 4))
  (size 16 :type real)
  (units-per-em 1 :type real)
  (family :sans-serif :type symbol)
  (weight :normal :type symbol)
  (css-value nil :type (or null string))
  (css-size nil :type (or null real))
  (metrics (make-hash-table :test 'equal) :type hash-table)
  (cache (make-hash-table) :type hash-table)
  (wrapped (make-hash-table :test 'equal) :type hash-table))

(fn (operation function) ((font font) (name symbol))
  "Resolve a font capability or signal a documented configuration error."
  (or (gethash name (font-operations font))
      (error '%lui.conditions:configuration-error
             :operation name :setting :font-operation :value name
             :format-control "Font operation ~S is unavailable."
             :format-arguments (list name))))

(fn (open-font font)
    (&optional ((path (or null string pathname)) nil) ((size real) 16))
  "Open a host font. Custom engines may construct fonts with MAKE-FONT instead."
  (unless %*open-font*
    (error '%lui.conditions:configuration-error
           :operation :open-font :setting :font-provider :value nil
           :format-control "No host font provider is loaded."))
  (funcall %*open-font* path size))

(fn (%font-loader t) ((font font))
  "Return opaque host font data, for backend implementations only."
  (font-loader font))

(fn (close-font (values)) ((font font))
  "Invoke the font provider's CLOSE-FONT operation."
  (funcall (operation font :close-font) font)
  (values))

(fn (text-width real) ((font font) (text string))
  "Invoke the font provider's TEXT-WIDTH operation."
  (funcall (operation font :text-width) font text))

(fn (line-height real) ((font font))
  "Invoke the font provider's LINE-HEIGHT operation."
  (funcall (operation font :line-height) font))

(fn (baseline real) ((font font))
  "Invoke the font provider's BASELINE operation."
  (funcall (operation font :baseline) font))

(fn (wrap-text (vector string)) ((font font) (text string) (width (or null real)))
  "Invoke the font provider's WRAP-TEXT operation."
  (funcall (operation font :wrap-text) font text width))

(fn (glyph-polygons contours) ((font font) (char character))
  "Invoke the font provider's GLYPH-POLYGONS operation."
  (funcall (operation font :glyph-polygons) font char))

(fn (font-face font) ((font font) (family symbol) (weight symbol))
  "Invoke the font provider's FONT-FACE operation."
  (funcall (operation font :font-face) font family weight))

(fn (%glyph-metrics (values real real)) ((font font) (char character) (previous (or null character)))
  "Invoke the font provider's %GLYPH-METRICS operation."
  (funcall (operation font :%glyph-metrics) font char previous))

(fn (%font-css string) ((font font))
  "Invoke the font provider's %FONT-CSS operation."
  (funcall (operation font :%font-css) font))
