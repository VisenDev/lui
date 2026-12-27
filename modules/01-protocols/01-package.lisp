(defpackage #:lui.protocols
  (:use #:cl)
  (:export #:backend-check-rates #:backend-begin-frame #:backend-run #:*backend-names* #:min-fps #:max-fps #:on-close
           #:backend-menu-host #:backend-install-menu #:native-menu-host #:native-menu-host-pending
           #:native-menu-item #:make-native-menu-item #:native-menu-item-id #:native-menu-item-text
           #:native-menu-item-disabled-p #:native-menu-item-kind #:native-menu-item-children
           #:%*default-backend-function* #:%rectangle-path #:%trapezoids
           #:%typed-vector #:*active-backend* #:*backend* #:*backend-kind*
           #:*backend-options* #:*event-modifiers* #:*unit*
           #:backend-names #:backend #:backend-accessibility #:backend-activation-p
           #:backend-callback #:backend-close-p #:backend-close-requested-p #:backend-create
           #:backend-cursor #:backend-draw #:backend-error #:backend-focus
           #:backend-height #:backend-input-events #:backend-install-input #:backend-limit-rate
           #:backend-max-fps #:backend-min-fps #:backend-next-frame #:backend-on-close
           #:backend-overlay #:backend-p #:backend-page-viewport
           #:backend-pending-input #:backend-posted-events #:backend-ready-p #:backend-renderer
           #:backend-request-close #:backend-request-frame #:backend-slider-input
           #:backend-take-page-scroll #:backend-text-input-p #:backend-time #:backend-update
           #:backend-wait #:backend-width #:box #:box-bottom
           #:box-height #:box-p #:box-right #:box-width
           #:box-x #:box-y #:clipboard-shortcut-key #:color-components
           #:configuration-error #:contour #:contours #:backend-copy
           #:box-copy #:event-copy #:font-copy #:renderer-copy
           #:error-backend #:error-font-request #:error-operation #:error-setting
           #:error-value #:event #:event-button #:event-buttons
           #:event-clicks #:event-dragging-p #:event-id #:event-key
           #:event-kind #:event-modifiers #:event-p #:event-scroll-mode
           #:event-shortcut-p #:event-value #:event-x #:event-y
           #:defenum #:fn #:font #:font-baseline #:font-close
           #:font-css #:font-error #:font-face #:font-family
           #:font-glyph-metrics #:font-glyph-polygons #:font-line-height #:font-open
           #:font-p #:font-size #:font-text-width #:font-units-per-em
           #:font-weight #:font-wrap-text #:frame-state-error #:horizontal-selection-key
           #:inset-box #:intersect-boxes
           #:lui-error #:backend-make #:box-make #:event-make
           #:font-make #:renderer-make #:modified-character-key #:modifier-mask
           #:object-id #:parse-typed-lambda-list #:parse-typed-parameter #:point
           #:readline-key  #:renderer #:renderer-backdrop-effect
           #:renderer-clip #:renderer-font #:renderer-outline #:renderer-p
           #:renderer-call-with-cache #:renderer-call-with-frame
           #:renderer-paint-text #:renderer-patterns #:renderer-polygons #:renderer-shape
           #:renderer-stipple #:renderer-surface #:renderer-text #:rounded-polygon
           #:backend-open #:symbolicate #:wrap-lines))
