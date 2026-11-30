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

