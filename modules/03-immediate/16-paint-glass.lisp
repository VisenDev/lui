(in-package #:lui)

(fn (paint-glass-scrollbar t) ((renderer renderer) (node element))
  "Paint a translucent glass scrollbar track and thumb."
  (let* ((widget (element-content node))
         (box (element-box node))
         (thumb (scrollbar-thumb node))
         (hover (or (hovered-p (element-id node))
                    (equal (element-id node) (context-active *context*))))
         (foreground (if (widget-disabled-p widget) (widget-color widget
                                                                  :disabled)

                         ;; else
                         (widget-foreground widget)))
         (inset (min 2 (/ (min (box-width thumb) (box-height thumb)) 4)))
         (face (inset-box thumb inset))
         (radius (/ (box-width face) 2)))
    (renderer-shape renderer box (/ (box-width box) 2) foreground 0.08f0)
    (renderer-shape renderer face radius foreground (if hover 0.5f0 0.32f0))
    (renderer-outline renderer face radius foreground 0.4f0
             (min 1 (/ (box-width face) 2)))))

(%register-standard-painter lui.toolkit:glass nil #'paint-glass-scrollbar nil
                           :translucent t)
