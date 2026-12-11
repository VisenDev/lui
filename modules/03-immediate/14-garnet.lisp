(in-package #:lui)

(defvar *garnet-defaults*
  '(:panel-options (:padding 2)
    :palette (:background "#ffffff" :foreground "#000000" :accent "#000000")
    :terminal-border "++++-|" :opacity 1
    :radius 0 :frost 0
    :font-family :monospace :font-weight :bold)
  "Garnet uses black outlines, offset shadows, and bold monospace labels.
Bind this plist to change its colors or typography for a group of controls.")

(define-toolkit lui.toolkit:garnet *garnet-defaults*
  (panel garnet-panel)
  (label garnet-label)
  (button garnet-button)
  (tab garnet-tab)
  (checkbox garnet-checkbox)
  (radio garnet-radio)
  (slider garnet-slider)
  (text-field garnet-text-field)
  (cell garnet-cell)
  (list-item garnet-list-item)
  (gauge garnet-gauge)
  (canvas garnet-canvas))
