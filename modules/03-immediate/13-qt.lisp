(in-package #:lui)

(defvar *qt-defaults*
  '(:panel-options (:padding 2)
    :palette (:background "#efefef" :foreground "#202020" :accent "#308cc6")
    :terminal-border "++++-|" :opacity 1 :radius 2 :frost 0)
  "Qt Fusion-inspired neutral controls with fine raised edges and blue focus.
Bind this plist to customize the surface, ink, and selection colors.")

(define-toolkit lui.toolkit:qt *qt-defaults* qt-panel
                qt-label qt-button qt-tab qt-checkbox qt-radio qt-slider qt-text-field qt-cell
                qt-list-item qt-gauge qt-canvas)
