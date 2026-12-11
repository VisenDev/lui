(lui.protocols:defenum #:builtin-toolkit
  (:package #:lui.toolkit (:use #:cl))
  (:documentation
    "A built-in toolkit identity. Custom registered toolkits may use other symbols.")
  (:members
    (#:glass "The built-in Glass toolkit identity for LUI:WITH-TOOLKIT.")
    (#:motif "The built-in Motif toolkit identity for LUI:WITH-TOOLKIT.")
    (#:garnet "The built-in Garnet toolkit identity for LUI:WITH-TOOLKIT.")
    (#:macos "The built-in macOS toolkit identity for LUI:WITH-TOOLKIT.")
    (#:qt "The built-in Qt toolkit identity for LUI:WITH-TOOLKIT.")))
