(defpackage #:lui.backend
  (:use #:cl #:lui.protocols)
  (:export #:web-canvas-renderer
           #:*cocoa-app* #:*cocoa-selectors* #:*cocoa-stacktrace-method*
           #:*cocoa-stacktrace-placeholder* #:*cocoa-stacktrace-reported-p*
           #:*ecl-owner* #:*ecl-roots* #:*pdf-output* #:*terminal-rect*
           #:*wayland-window* #:*win32-window-hook* #:*win32-windows* #:atom
           #:clear-graphics #:clipboard-cancelled #:clipboard-send #:close-clipboard
           #:close-display #:cocoa-app-buttons #:cocoa-app-error
           #:cocoa-app-shape-paths #:cocoa-app-text-paths #:cocoa-cached-shape
           #:cocoa-call-with-stacktrace-guard #:cocoa-clear-paths #:cocoa-color
           #:cocoa-cursor-selector #:cocoa-focus-event #:cocoa-input-for-window-p
           #:cocoa-key-input #:cocoa-make-cocoa-app #:cocoa-message #:cocoa-ns-string
           #:cocoa-objc-bool #:cocoa-objc-class #:cocoa-object
           #:cocoa-pointer-buttons #:cocoa-rect #:cocoa-same-object-p
           #:cocoa-selector #:cocoa-size #:cocoa-text #:cocoa-utf8-string
           #:cocoa-with-cocoa-float-mode #:cocoa-with-rect #:code #:convert-selection
           #:cursor-image #:decoration-configure #:display #:draw-view #:ecl-clbool
           #:ecl-clstring #:ecl-global #:ecl-invoke #:ecl-jsstring #:ecl-new
           #:ecl-call-global
           #:ecl-oget #:ecl-release-owner #:flipped #:flush-graphics
           #:fractional-preferred-scale #:free-cursor #:gl-allocate-backdrop
           #:gl-backdrop-area #:gl-backdrop-texture #:gl-begin-gpu-frame
           #:gl-clear-backdrops #:gl-clear-geometry #:gl-close-gpu #:gl-gpu
           #:gl-gpu-backdrop-bytes #:gl-gpu-backdrop-revision #:gl-gpu-backdrops
           #:gl-gpu-geometry #:gl-gpu-geometry-builds #:gl-gpu-height
           #:gl-gpu-logical-height #:gl-gpu-logical-width #:gl-gpu-renderer
           #:gl-gpu-width #:gl-open-gpu #:gl-present-gpu #:gl-with-driver-float-mode
           #:global-lock #:global-unlock #:height #:host-preferred-backend
           #:intern-atom #:key-event #:keyboard-key #:keyboard-leave
           #:keyboard-modifiers #:keyboard-repeat-info #:load-cursor #:open-clipboard #:open-display #:origin
           #:pointer-button #:pointer-enter #:pointer-leave #:pointer-motion
           #:preferred-buffer-scale #:property #:property-notify #:release-capture
           #:render-pdf #:reset-clip #:seat-capabilities #:selection-notify
           #:state #:terminal-cell-edge #:terminal-cell-style
           #:terminal-cell-visible-p #:terminal-display-frame #:terminal-input
           #:terminal-input-events #:terminal-make-buffer #:terminal-make-input
           #:terminal-mouse-event #:terminal-paint-character #:terminal-screen
           #:terminal-screen-cursor #:terminal-slice-cells #:terminal-text-lines
           #:terminal-text-width #:type #:wayland-accept-surface-configure
           #:wayland-close-paste #:wayland-create-decoration
           #:wayland-cursor-image-for #:wayland-cursor-shape
           #:wayland-framebuffer-size #:wayland-make-clipboard-offer
           #:wayland-make-wl-window #:wayland-paste-clipboard #:wayland-poll-paste
           #:wayland-release-clipboard-source #:wayland-release-keymap
           #:wayland-repeat-input #:wayland-set-themed-cursor #:wayland-surface-scale
           #:wayland-wl-window-applied-buffer-scale
           #:wayland-wl-window-clipboard-device
           #:wayland-wl-window-clipboard-incoming
           #:wayland-wl-window-clipboard-listener
           #:wayland-wl-window-clipboard-manager #:wayland-wl-window-clipboard-serial
           #:wayland-wl-window-clipboard-source #:wayland-wl-window-clipboard-text
           #:wayland-wl-window-cursor-device #:wayland-wl-window-cursor-manager
           #:wayland-wl-window-cursor-serial #:wayland-wl-window-cursor-surface
           #:wayland-wl-window-cursor-theme #:wayland-wl-window-decoration
           #:wayland-wl-window-decoration-manager #:wayland-wl-window-decoration-mode
           #:wayland-wl-window-display #:wayland-wl-window-events
           #:wayland-wl-window-fractional-object #:wayland-wl-window-gpu
           #:wayland-wl-window-height #:wayland-wl-window-key-state
           #:wayland-wl-window-keymap #:wayland-wl-window-paste-deadline
           #:wayland-wl-window-pending-decoration-mode #:wayland-wl-window-pointer
           #:wayland-wl-window-repeat-at #:wayland-wl-window-repeat-code
           #:wayland-wl-window-shm #:wayland-wl-window-viewport
           #:wayland-wl-window-viewport-width #:wayland-wl-window-width
           #:wayland-wl-window-x #:wayland-wl-window-xkb-context
           #:wayland-wl-window-y #:web-app #:web-app-canvas #:web-app-context
           #:web-app-overlay #:web-app-renderer #:web-app-stage
           #:web-css-pixels #:web-draw-frame #:web-mount #:web-queue-event
           #:web-queue-page-scroll #:web-refresh #:web-unmount #:width
           #:win32-blur-backdrop #:win32-checked #:win32-clip-window
           #:win32-cursor-id #:win32-draw-polygons #:win32-key-input #:win32-key-name
           #:win32-make-win-window #:win32-pump-messages #:win32-win-window-capture-p
           #:win32-win-window-context #:win32-win-window-dc #:win32-win-window-events
           #:win32-win-window-graphics #:win32-win-window-handle
           #:win32-win-window-width #:win32-window-message #:window-should-close
           #:wl-request #:wl-roundtrip #:x #:x11-call-glx #:x11-clipboard-chunk
           #:x11-cursor-for #:x11-key-input #:x11-make-x-window #:x11-paste-clipboard
           #:x11-pointer-buttons #:x11-read-clipboard-property
           #:x11-receive-clipboard #:x11-x-window-cursors
           #:x11-x-window-paste-incremental-p #:y))
