(in-package #:lui)

(defvar *garnet-defaults*
  '(:panel-options (:padding 2)
    :palette (:background "#ffffff" :foreground "#000000" :accent "#000000")
    :terminal-border "++++-|" :opacity 1
    :radius 0 :frost 0
    :font-family :monospace :font-weight :bold)
  "Garnet uses black outlines, offset shadows, and bold monospace labels.
Bind this plist to change its colors or typography for a group of controls.")

(define-toolkit lui.toolkit:garnet *garnet-defaults* garnet-panel
                garnet-label garnet-button garnet-tab garnet-checkbox garnet-radio garnet-slider garnet-text-field garnet-cell
                garnet-list-item garnet-gauge garnet-canvas)
