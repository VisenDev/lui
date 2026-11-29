(defpackage #:lui.protocols
  (:use #:cl)
  (:export #:backend-check-rates #:backend-begin-frame #:backend-run #:*backend-names* #:min-fps #:max-fps #:on-close
    #:%*default-backend-function* #:%rectangle-path #:%trapezoids
   #:%typed-vector #:*active-backend* #:*backend* #:*backend-kind*
   #:*backend-options* #:*event-modifiers* #:*font-directories* #:*font-discovery-p*
   #:*font-names* #:*font-path* #:*font-paths* #:*unit*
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
   #:fn #:font #:font-baseline #:font-close
   #:font-css #:font-error #:font-face #:font-family
   #:font-glyph-metrics #:font-glyph-polygons #:font-line-height #:font-open
   #:font-p #:font-size #:font-text-width #:font-units-per-em
   #:font-weight #:font-wrap-text #:frame-state-error #:horizontal-selection-key
   #:inset-box #:intersect-boxes #:key-to-char #:key-a
   #:key-b #:key-backslash #:key-backspace #:key-backtick
   #:key-backward #:key-c #:key-caps-lock #:key-from-char
   #:key-comma #:key-copy #:key-d #:key-delete
   #:key-down #:key-e #:key-eight #:key-end
   #:key-enter #:key-equal #:key-escape #:key-f
   #:key-f1 #:key-f10 #:key-f11 #:key-f12
   #:key-f2 #:key-f3 #:key-f4 #:key-f5
   #:key-f6 #:key-f7 #:key-f8 #:key-f9
   #:key-five #:key-four #:key-g #:key-h
   #:key-home #:key-i #:key-insert #:key-j
   #:key-k #:key-kb-menu #:key-code #:key-keypad-0
   #:key-keypad-1 #:key-keypad-2 #:key-keypad-3 #:key-keypad-4
   #:key-keypad-5 #:key-keypad-6 #:key-keypad-7 #:key-keypad-8
   #:key-keypad-9 #:key-keypad-add #:key-keypad-decimal #:key-keypad-divide
   #:key-keypad-enter #:key-keypad-equal #:key-keypad-multiply #:key-keypad-subtract
   #:key-kill-end #:key-kill-start #:key-kill-word #:key-kill-word-forward
   #:key-l #:key-left #:key-left-alt #:key-left-bracket
   #:key-left-control #:key-left-hyper #:key-left-meta #:key-left-shift
   #:key-left-super #:key-m #:key-minus #:key-n
   #:key-nine #:key-num-lock #:key-o #:key-one
   #:key-p #:key-page-down #:key-page-up #:key-paste
   #:key-pause #:key-period #:key-print-screen #:key-q
   #:key-quote #:key-r #:key-right #:key-right-alt
   #:key-right-bracket #:key-right-control #:key-right-hyper #:key-right-meta
   #:key-right-shift #:key-right-super #:key-s #:key-scroll-lock
   #:key-select-all #:key-semicolon #:key-seven #:key-shift-end
   #:key-shift-home #:key-shift-left #:key-shift-right #:key-shift-word-left
   #:key-shift-word-right #:key-six #:key-slash #:key-space
   #:key-t #:key-tab #:key-three #:key-transpose
   #:key-two #:key-u #:key-up #:key-v
   #:key-w #:key-word-left #:key-word-right #:key-x
   #:key-y #:key-yank #:key-z #:key-zero
   #:lui-error #:backend-make #:box-make #:event-make
   #:font-make #:renderer-make #:modified-character-key #:modifier-mask
   #:object-id #:parse-typed-lambda-list #:parse-typed-parameter #:point
   #:readline-key  #:renderer #:renderer-backdrop-effect
   #:renderer-clip #:renderer-font #:renderer-outline #:renderer-p
   #:renderer-paint-text #:renderer-patterns #:renderer-polygons #:renderer-shape
   #:renderer-stipple #:renderer-surface #:renderer-text #:rounded-polygon
   #:backend-open #:symbolicate #:wrap-lines))
