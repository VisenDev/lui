(in-package #:lui)

(defvar *motif-defaults*
  '(:panel-options (:padding 2)
    :palette (:background "#b8b8b8" :foreground "#101010" :accent "#4050a0")
    :menu-bar-options (:border-p t :padding 2)
    :terminal-border "++++-|" :opacity 1
    :radius 0 :frost 0 )
  "Motif uses opaque gray surfaces with raised buttons and recessed fields.
Bind this plist to adjust the surface, text, or selection accent colors.")

(define-toolkit lui.toolkit:motif *motif-defaults* motif-panel
                motif-label motif-button motif-tab motif-checkbox motif-radio motif-slider motif-text-field motif-cell
                motif-list-item motif-gauge motif-canvas)
