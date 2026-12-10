(in-package #:lui)

(defvar *glass-defaults*
  '(:panel-options (:padding 2)
    :palette (:window-background "#202430" :background "#303040" :foreground
              "#ffffff" :accent "#258bff") :opacity 0.35f0
    :radius 12 :frost 12 :terminal-border "╭╮╰╯─│")
  "Glass uses rounded, translucent surfaces. Bind this plist to change their
tint, corner radius, opacity, or frost for a group of controls.")

(define-toolkit lui.toolkit:glass *glass-defaults* glass-panel
                glass-label glass-button glass-tab glass-checkbox glass-radio glass-slider glass-text-field glass-cell
                glass-list-item glass-gauge glass-canvas)
