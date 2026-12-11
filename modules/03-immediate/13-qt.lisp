(in-package #:lui)

(defvar *qt-defaults*
  '(:panel-options (:padding 2)
    :palette (:background "#efefef" :foreground "#202020" :accent "#308cc6")
    :terminal-border "++++-|" :opacity 1 :radius 2 :frost 0)
  "Qt Fusion-inspired neutral controls with fine raised edges and blue focus.
Bind this plist to customize the surface, ink, and selection colors.")

(define-toolkit lui.toolkit:qt *qt-defaults*
  (panel qt-panel)
  (label qt-label)
  (button qt-button)
  (tab qt-tab)
  (checkbox qt-checkbox)
  (radio qt-radio)
  (slider qt-slider)
  (text-field qt-text-field)
  (cell qt-cell)
  (list-item qt-list-item)
  (gauge qt-gauge)
  (canvas qt-canvas))
