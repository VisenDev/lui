(in-package #:lui.protocols)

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

(defstruct (font (:constructor font-make) (:copier font-copy))
  "Font identity and size shared by engine and built-in font providers."
  (size 16 :type real)
  (units-per-em 1 :type real)
  (family :sans-serif :type symbol)
  (weight :normal :type symbol))

(defgeneric font-open (&optional path size)
  (:documentation "Open the built-in host font provider at SIZE."))
(defgeneric font-close (font)
  (:documentation "Release provider-owned font resources."))
(defmethod font-close ((font font)) (values))
(defgeneric font-text-width (font text)
  (:documentation "Measure TEXT in the font's current size."))
(defgeneric font-line-height (font)
  (:documentation "Return the font's line advance."))
(defgeneric font-baseline (font)
  (:documentation "Return the font-baseline offset within one line."))
(defgeneric font-wrap-text (font text width)
  (:documentation "Wrap TEXT into a string vector at WIDTH; NIL preserves newlines."))
(defmethod font-wrap-text ((font font) text width)
  (wrap-lines text width
    (lambda (text start end) (font-text-width font (subseq text start end)))))
(defgeneric font-glyph-polygons (font char)
  (:documentation "Return the provider's glyph outlines in font units."))
(defgeneric font-face (font family weight)
  (:documentation "Select FAMILY and WEIGHT within the provider."))
(defgeneric font-glyph-metrics (font char previous)
  (:documentation "Return glyph advance and kerning in font units."))
(defgeneric font-css (font)
  (:documentation "Return the CSS shorthand for a browser font."))
