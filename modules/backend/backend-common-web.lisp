(defpackage #:lui.web
  (:use #:cl #:%lui.fn #:lui.runtime #:lui.geometry #:lui.session
        #:lui.renderer)
  (:export #:mount #:unmount #:refresh
           #:web-app #:dom-widget #:make-dom-widget
           #:queue-event #:queue-page-scroll #:css-pixels
           #:dom-widget-key #:dom-widget-element #:dom-widget-text
           #:dom-widget-style #:dom-widget-state #:dom-widget-geometry
           #:dom-widget-hidden-p #:web-app-host #:web-app-stage
           #:web-app-overlay #:web-app-canvas #:web-app-graphics
           #:web-app-renderer #:web-app-context #:web-app-callback
           #:web-app-cleanup #:web-app-observer #:web-app-resize
           #:web-app-before-unload #:web-app-scrollport #:web-app-scroll-listener
           #:web-app-viewport-offset #:web-app-scroll-delta #:web-app-velocity
           #:web-app-scroll-time #:web-app-overlay-order #:web-app-overlay-geometry
           #:web-app-overlay-cache #:web-app-animation-frame #:web-app-deadline-timer
           #:web-app-events #:web-app-pending-p #:web-app-alive-p)
  (:import-from #:jscl/ffi #:clbool #:jsstring #:new #:oget))
(in-package #:lui.web)

(defstruct dom-widget key element text style state geometry hidden-p)

(defstruct web-app
  #+lui-ecl-web (ffi-owner nil :type list)
  host stage overlay canvas graphics renderer context callback cleanup
  observer resize before-unload
  scrollport (scroll-listener nil :type (or null function)) (viewport-offset
                                                             0)
  (scroll-delta 0) (velocity 0) (scroll-time 0)
  (overlay-order (make-array 0 :element-type 'dom-widget)
                 :type (vector dom-widget))
  overlay-geometry overlay-cache
  animation-frame deadline-timer events pending-p (alive-p t))

(fn (page-scrollport t) (host)
  "Find the nearest vertically scrolling ancestor of HOST, or the browser window."
  (do ((element host (oget element "parentElement")))
      ((eq element #j:null) #j:window)
    (let ((overflow (oget
                     (#j:window:getComputedStyle element) "overflowY")))
      (when (or (equal overflow #j"auto") (equal overflow #j"scroll"))
        (return element)))))

(fn (page-viewport-height real) (port)
  "Return the visible height of a scroll container in CSS pixels."
  (if (eq port #j:window)
      #j:window:innerHeight
      ;; else
      (oget port "clientHeight")))

(fn (page-offset real) (stage port)
  "Return STAGE's vertical offset relative to its scroll container's viewport."
  (let ((top (oget
              ((oget stage "getBoundingClientRect")) "top")))
    (if (eq port #j:window)
        (- top)
        ;; else
        (- (+ (oget
               ((oget port "getBoundingClientRect")) "top")
              (oget port "clientTop"))
           top))))

(fn (page-scroll-by t) (port delta)
  "Move PORT immediately by DELTA CSS pixels without browser smooth scrolling."
  (let ((options (new #j:Object)))
    (setf (oget options "top") delta
          (oget options "behavior") #j"instant")
    ((oget port "scrollBy") options)))

(fn (rounded-path t) (g (box box) radius &optional (inset 0))
  "Begin a rounded rectangular Canvas path, optionally inset from BOX."
  ((oget g "beginPath"))
  ((oget g "roundRect")
   (+ inset (box-x box)) (+ inset (box-y box))
   (max 0 (- (box-width box) (* 2 inset)))
   (max 0 (- (box-height box) (* 2 inset))) (max 0 (- radius inset))))

(fn (canvas-surface t) (g box radius color alpha &optional stroke)
  "Paint a filled or stroked rounded Canvas surface."
  (setf (oget g "globalAlpha") alpha)
  (if stroke
      (setf (oget g "lineWidth") stroke
            (oget g "strokeStyle") (jsstring color))

      ;; else
      (setf (oget g "fillStyle") (jsstring color)))
  (cond ((zerop radius)
         (if stroke
             ((oget g "strokeRect")
              (+ (box-x box) (/ stroke 2))
              (+ (box-y box) (/ stroke 2))
              (max 0 (- (box-width box) stroke))
              (max 0 (- (box-height box) stroke)))

             ;; else
             ((oget g "fillRect") (box-x box) (box-y box)
              (box-width box) (box-height box))))
        (t
         (rounded-path g box radius (if stroke (/ stroke 2) 0))
         (if stroke
             ((oget g "stroke"))
             ;; else
             ((oget g "fill"))))))

(fn (canvas-polygons t) (g paths color alpha)
  "Fill closed Canvas contours with a shared color and alpha."
  (setf (oget g "fillStyle") (jsstring color)
        (oget g "globalAlpha") alpha)
  ((oget g "beginPath"))
  (dotimes (index (length paths))
    (let ((path (aref paths index)))
      (when (plusp (length path))
        ((oget g "moveTo") (car (aref path 0)) (cdr (aref path 0)))
        (dotimes (i (1- (length path)))
          (let ((p (aref path (1+ i))))
            ((oget g "lineTo") (car p) (cdr p))))
        ((oget g "closePath")))))
  ((oget g "fill")))

(fn (canvas-text t) (g font text x y color)
  "Paint text with the resolved browser font and baseline."
  (setf (oget g "globalAlpha") 1
        (oget g "font")
        (jsstring (lui.font:%font-css font))
        (oget g "fillStyle") (jsstring color))
  ((oget g "fillText") (jsstring text) x y))

(fn (canvas-stipple t) (g tile ink patterns box border color)
  "Reuse a colored checkerboard pattern to fill a rectangle or border."
  (let ((pattern (gethash color patterns)))
    (unless pattern
      ((oget ink "clearRect") 0 0 2 2)
      (setf (oget ink "fillStyle") (jsstring color))
      ((oget ink "fillRect") 0 0 1 1)
      ((oget ink "fillRect") 1 1 1 1)
      (setf pattern ((oget g "createPattern") tile #j"repeat")
            (gethash color patterns) pattern))
    (setf (oget g "globalAlpha") 1
          (oget g "fillStyle") pattern))
  (rounded-path g box 0)
  (when (and border (> (box-width box) (* 2 border))
             (> (box-height box) (* 2 border)))
    ((oget g "rect") (+ (box-x box) border)
     (+ (box-y box) border) (- (box-width box) (* 2 border))
     (- (box-height box) (* 2 border))))
  ((oget g "fill") #j"evenodd"))

(fn (canvas-backdrop-effect t) (canvas g sample blur box radius frost)
  "Sample the visible backdrop into a reduced scratch canvas and paint it through a rounded clip."
  (when (plusp frost)
    (let* ((scale #j:window:devicePixelRatio)
           (offset (oget canvas "luiViewportOffset"))
           (x (max 0 (box-x box)))
           (y (max offset (box-y box)))
           (w (max 0 (- (min (box-right box)
                             (/ (oget canvas "width") scale)) x)))
           (h (max 0 (- (min (box-bottom box)
                             (+ offset (/ (oget canvas "height")
                                          scale)))
                        y)))
           (step (max 1 (/ frost 2)))
           (sw (max 1 (ceiling (/ w step))))
           (sh (max 1 (ceiling (/ h step)))))
      ;; Restrict the scratch bitmap to the visible artwork. The original
      ;; rounded surface still supplies the destination clip.
      (when (and (plusp w) (plusp h))
        (when (> sw (oget sample "width"))
          (setf (oget sample "width") sw))
        (when (> sh (oget sample "height"))
          (setf (oget sample "height") sh))
        ((oget blur "clearRect") 0 0 sw sh)
        ((oget blur "drawImage") canvas
         (* scale x) (* scale (- y offset)) (* scale w) (* scale h) 0 0 sw sh)
        ((oget g "save"))
        (rounded-path g box radius)
        ((oget g "clip"))
        (setf (oget g "globalAlpha") 1)
        ((oget g "drawImage") sample 0 0 sw sh x y w h)
        ((oget g "restore"))))))

(fn (canvas-renderer renderer) (canvas g)
  "Create Canvas drawing callbacks with reusable stipple and backdrop scratch surfaces."
  (let* ((tile (#j:document:createElement #j"canvas"))
         (ink ((oget tile "getContext") #j"2d"))
         (sample (#j:document:createElement #j"canvas"))
         (blur ((oget sample "getContext") #j"2d")))
    (setf (oget tile "width") 2 (oget tile "height") 2)
    (let ((patterns (make-hash-table :test 'equal)))
      (make-renderer
       :font (lui.font:open-font)
       :surface
       (lambda (box radius color alpha &optional stroke)
         (canvas-surface g box radius color alpha stroke))
       :polygons
       (lambda (paths color alpha)
         (canvas-polygons g paths color alpha))
       :text
       (lambda (font text x y color)
         (canvas-text g font text x y color))
       :clip
       (lambda (box)
         ((oget g "restore"))
         ((oget g "save"))
         (rounded-path g box 0)
         ((oget g "clip")))
       :stipple
       (lambda (box border color)
         (canvas-stipple g tile ink patterns box border color))
       :backdrop-effect
       (lambda (box radius frost)
         (canvas-backdrop-effect canvas g sample blur box radius frost))))))

(fn (queue-event t) ((app web-app) (event event))
  "Queue an application input event and request a redraw."
  (when (web-app-alive-p app)
    (if (and (eq (event-kind event) :move)
             (web-app-events app)
             (eq (event-kind (first (web-app-events app))) :move))
        (setf (first (web-app-events app)) event)
        ;; else
        (push event (web-app-events app)))
    (refresh app)))

(fn (cancel-deadline (values)) ((app web-app))
  "Cancel APP's pending frame deadline and clear its timer handle."
  (when (web-app-deadline-timer app)
    (#j:clearTimeout (web-app-deadline-timer app))
    (setf (web-app-deadline-timer app) nil))
  (values))

(fn (schedule-deadline t) ((app web-app))
  "Schedule a redraw for the context's next animation or idle deadline."
  (unless (web-app-pending-p app)
    (cancel-deadline app)
    (let ((delay (session-wait (web-app-context app))))
      (if (zerop delay)
          (refresh app)
          ;; else
          (setf (web-app-deadline-timer app)
                (#j:setTimeout (lambda () (refresh app))
                               (ceiling (* delay 1000))))))))

(fn (queue-page-scroll t) ((app web-app) (delta real) &optional ((velocity
                                                                  real) 0))
  "Accumulate page scrolling and bounded momentum, then request a redraw."
  (incf (web-app-scroll-delta app) delta)
  (setf (web-app-velocity app) (max -4 (min 4 velocity))
        (web-app-scroll-time app) (#j:performance:now))
  (refresh app))

(fn (frame-scroll-delta real) ((app web-app))
  "Consume queued scrolling and advance exponentially decaying page momentum."
  (let ((delta (shiftf (web-app-scroll-delta app) 0))
        (speed (web-app-velocity app)))
    (unless (zerop speed)
      (let* ((now (#j:performance:now))
             (elapsed (min 50 (- now (web-app-scroll-time app))))
             (decay (exp (/ (- elapsed) 190))))
        (incf delta (* speed 190 (- 1 decay)))
        (setf (web-app-scroll-time app) now
              (web-app-velocity app)
              (if (< (* (abs speed) decay) 0.02f0) 0 (* speed decay)))))
    delta))

(fn (resize-canvas-bitmap (values))
    (canvas (width real) (height real) (scale real))
  "Resize the physical canvas bitmap only when its scaled dimensions change."
  (let ((w (round (* width scale)))
        (h (round (* height scale))))
    (unless (= w (oget canvas "width"))
      (setf (oget canvas "width") w))
    (unless (= h (oget canvas "height"))
      (setf (oget canvas "height") h)))
  (values))

(fn (update-page-viewport real)
    ((app web-app) (height real) (origin real) (delta real))
  "Size the page and record the canvas offset, returning the requested scroll."
  (let* ((context (web-app-context app))
         (canvas (web-app-canvas app))
         (stage (web-app-stage app))
         (page-height (or (session-query context :page-height) (session-height context)))
         (requested (session-query context :take-page-scroll)))
    (when requested (setf delta (- requested origin)))
    (let ((offset (max 0 (min (- page-height height) (+ origin delta)))))
      (setf (web-app-viewport-offset app) offset
            (oget canvas "luiViewportOffset") offset
            (oget stage "style" "height") (css-pixels page-height)
            (oget canvas "style" "height") (css-pixels height))))
  delta)

(fn (draw-frame t) ((app web-app))
  "Solve and paint APP's next frame, updating viewport geometry and native overlays."
  (let* ((canvas (web-app-canvas app))
         (g (web-app-graphics app))
         (context (web-app-context app))
         (*unit* 8)
         (width (oget canvas "clientWidth"))
         (port (web-app-scrollport app))
         (stage (web-app-stage app))
         (origin (if port (page-offset stage port) 0))
         (delta (if port (frame-scroll-delta app) 0))
         (height (if port (page-viewport-height port)
                     ;; else
                     (oget canvas "clientHeight")))
         (scale #j:window:devicePixelRatio)
         (events (nreverse (shiftf (web-app-events app) nil))))
    ;; Solve the frame against the current viewport and pending scroll input.
    (resize-canvas-bitmap canvas width height scale)
    (session-query context :page-viewport (not (null port))
                   (max 0 (min (- (or (session-query context :page-height)
                                      (session-height context)) height)
                               (+ origin delta))))
    (update-session context width height (web-app-callback app) :events events)
    (when (session-close-p context)
      (return-from draw-frame (unmount app)))
    (when port
      (setf delta (update-page-viewport app height origin delta)))

    ;; Paint the new canvas and synchronize selectable native text together.
    ((oget g "setTransform") scale 0 0 scale 0 0)
    (setf (oget g "fillStyle") #j"#202432")
    ((oget g "fillRect") 0 0 width height)
    ((oget g "translate") 0 (- (web-app-viewport-offset app)))
    ((oget g "save"))
    (unwind-protect
         (paint-session (web-app-renderer app) context
                        (session-query context :web-overlay app)
                      (when port
                        (make-box :x 0 :y (web-app-viewport-offset app)
                                  :width width :height height)))
      ((oget g "restore")))

    ;; Commit the matching scroll position only after the pixels and DOM are ready.
    (when (and port (not (zerop delta)))
      (page-scroll-by port delta)
      (when (< (abs (- (page-offset stage port) origin)) 0.01f0)
        (setf (web-app-velocity app) 0)))
    (unless (zerop (web-app-velocity app)) (refresh app))
    (when (some (lambda (e) (not (eq :move (event-kind e)))) events)
      (refresh app))
    (session-query context :web-accessibility canvas)
    (schedule-deadline app)))

(fn (refresh t) ((app web-app))
  "Request one redraw of a mounted application, coalescing pending requests."
  #+lui-ecl-web
  (let ((%lui.ecl-emscripten:*owner* (web-app-ffi-owner app)))
    (schedule-refresh app))
  #-lui-ecl-web (schedule-refresh app))

(fn (schedule-refresh t) ((app web-app))
  "Arrange an animation callback while honoring the application's frame pacing."
  (when (and (web-app-alive-p app) (not (web-app-pending-p app)))
    (cancel-deadline app)
    (setf (web-app-pending-p app) t)
    (flet ((enqueue ()
             (setf (web-app-deadline-timer app) nil
                   (web-app-animation-frame app)
                   (#j:requestAnimationFrame
                    (lambda (time)
                      (declare (ignore time))
                      (setf (web-app-pending-p app) nil
                            (web-app-animation-frame app) nil)
                      (when (web-app-alive-p app)
                        (draw-frame app)))))))
      (let* ((context (web-app-context app))
             (wait (if (plusp (session-width context))
                       (session-wait context t)
                       ;; else
                       0)))
        (if (zerop wait)
            (enqueue)
            ;; else
            (setf (web-app-deadline-timer app)
                  (#j:setTimeout #'enqueue (ceiling (* wait 1000)))))))))

(fn (default-scroll-mode symbol) ()
  "Choose page scrolling for touch-first devices and a bounded viewport otherwise."
  (if (clbool
       (oget (#j:window:matchMedia #j"(pointer: coarse)") "matches"))
      :page
      ;; else
      :viewport))

(fn (mount-app-elements (values))
    ((app web-app) page-scroll-p)
  "Style and attach the application's stage, canvas, and native-label layer."
  (let ((host (web-app-host app))
        (stage (web-app-stage app))
        (canvas (web-app-canvas app))
        (labels (web-app-overlay app))
        (port (web-app-scrollport app)))
    (setf (oget canvas "style" "cssText")
          #j"display:block;width:100%;height:100%;touch-action:none"
          (oget canvas "luiApp") app
          (oget canvas "luiViewportOffset") 0)
    (setf (oget stage "style" "cssText")
          #j"position:relative;width:100%;height:100%;overflow:hidden;-webkit-tap-highlight-color:transparent"
          (oget labels "style" "cssText")
          #j"position:absolute;inset:0;pointer-events:none")
    (when page-scroll-p
      (setf (oget stage "style" "touchAction") #j"pinch-zoom"
            (oget stage "style" "overflow") #j"clip"
            (oget canvas "style" "position") #j"sticky"
            (oget canvas "style" "top") #j"0"
            (oget canvas "style" "height") (css-pixels
                                            (page-viewport-height
                                             port))
            (oget stage "style" "height") (css-pixels
                                           (page-viewport-height
                                            port))))
    ((oget stage "appendChild") canvas)
    ((oget stage "appendChild") labels)
    ((oget host "appendChild") stage))
  (values))

(fn (install-close-guard (values)) ((app web-app))
  "Use the browser's native unload confirmation for a vetoed tab close."
  (let ((context (web-app-context app)))
    (when (session-query context :on-close)
      (setf (web-app-before-unload app)
            (lambda (event)
              (when (web-app-events app) (draw-frame app))
              (when (and (web-app-alive-p app)
                         (not (session-close-p context t)))
                ((oget event "preventDefault"))
                (setf (oget event "returnValue") #j"Unsaved changes")
                (refresh app))))
      (#j:window:addEventListener #j"beforeunload"
       (web-app-before-unload app))))
  (values))

(fn (mount web-app) (host (callback function) &key (min-fps (getf lui.session:*options* :min-fps 1))
                                                (max-fps (getf lui.session:*options* :max-fps 240))
                                                ((on-close (or null function))
                                                 (getf lui.session:*options* :on-close))
                                                ((scroll-mode
                                                  (member :page
                                                          :viewport))
                                                 (default-scroll-mode)))
  "Mount a Canvas 2D app in HOST. SCROLL-MODE is :PAGE for content expansion or
:VIEWPORT for a fixed embedded view; the default is :PAGE on coarse pointers."
  (assert (< 0 min-fps)) (assert (or (null max-fps) (<= min-fps max-fps)))
  (let* (#+lui-ecl-web (%lui.ecl-emscripten:*owner* (list :web-app))
                       (page-scroll-p (eq scroll-mode :page))
                       (port (and page-scroll-p (page-scrollport host)))
                       (stage (#j:document:createElement #j"div"))
                       (labels (#j:document:createElement #j"div"))
                       (canvas (#j:document:createElement #j"canvas"))
                       (g ((oget canvas "getContext") #j"2d"))
                       (renderer (canvas-renderer canvas g))
                       (context
                        (make-session renderer
                                             :min-fps min-fps :max-fps
                                             max-fps :on-close on-close))
                       (app (make-web-app
                             #+lui-ecl-web :ffi-owner
                             #+lui-ecl-web %lui.ecl-emscripten:*owner*
                             :host host :stage stage :overlay labels
                             :canvas canvas :graphics g :renderer renderer
                             :context context :callback callback :scrollport
                             port))
                       (resize (lambda (&rest ignored)
                                 (declare (ignore ignored)) (refresh app))))

    ;; Attach canvas and overlay layers before installing shared input.
    (mount-app-elements app page-scroll-p)
    (setf (web-app-cleanup app)
          (or (session-query context :web-input app page-scroll-p)
              (install-raw-input app))
          (web-app-resize app) resize
          (web-app-observer app) (new #j:ResizeObserver resize))

    ;; Observe host and scrollport changes that affect logical viewport size.
    ((oget (web-app-observer app) "observe") host)
    (when (and port (not (eq port #j:window)) (not (eq port host)))
      ((oget (web-app-observer app) "observe") port))
    (#j:window:addEventListener #j"resize" resize)
    (install-close-guard app)

    ;; Native scrolling redraws only when it differs from the prepainted offset.
    (when port
      (setf (web-app-scroll-listener app)
            (lambda (&rest ignored)
              (declare (ignore ignored))
              ;; A committed, prepainted scroll needs no second frame. Native
              ;; scrolling and clamping to a different offset still repaint.
              (unless (< (abs (- (page-offset stage port)
                                 (web-app-viewport-offset app))) 0.01f0)
                (refresh app))))
      ((oget port "addEventListener") #j"scroll"
       (web-app-scroll-listener app)))
    (refresh app)
    app))

(fn (unmount t) ((app web-app))
  "Cancel scheduled work and release the mounted canvas and input listeners."
  #+lui-ecl-web
  (let ((%lui.ecl-emscripten:*owner* (web-app-ffi-owner app)))
    (dispose-app app))
  #-lui-ecl-web (dispose-app app))

(fn (dispose-app t) ((app web-app))
  "Release APP's listeners, timers, rendering resources, and mounted DOM elements."
  (when (web-app-alive-p app)
    (setf (web-app-alive-p app) nil)
    (cancel-deadline app)
    (when (web-app-animation-frame app)
      (#j:cancelAnimationFrame (web-app-animation-frame app)))
    ((oget (web-app-observer app) "disconnect"))
    (#j:window:removeEventListener #j"resize" (web-app-resize app))
    (when (web-app-before-unload app)
      (#j:window:removeEventListener #j"beforeunload"
       (web-app-before-unload app)))
    (when (web-app-scrollport app)
      ((oget (web-app-scrollport app) "removeEventListener")
       #j"scroll" (web-app-scroll-listener app)))
    (funcall (web-app-cleanup app))
    (lui.font:close-font (renderer-font (web-app-renderer app)))
    (setf (web-app-overlay-order app)
          (make-array 0 :element-type 'dom-widget)
          (web-app-overlay-cache app) nil
          (web-app-overlay-geometry app) nil)
    ((oget (web-app-stage app) "remove"))
    #+lui-ecl-web
    (progn
      (setf (oget (web-app-canvas app) "luiApp") #j:null)
      (%lui.ecl-emscripten:release-owner (web-app-ffi-owner app)))))

(fn (css-size t) (value fallback)
  "Convert a numeric CSS size to pixels, preserving strings and using FALLBACK for NIL."
  (if value ((oget (#j:String value) "concat") #j"px") fallback))

(fn (run-web web-app) ((draw function) &key title width height (interactive
                                                                t))
  "Create a browser host and mount DRAW with the requested title and dimensions."
  (declare (ignore interactive))
  (setf (oget #j:document "title") (jsstring title))
  (let ((scroll-mode (if height :viewport (default-scroll-mode)))
        (host (#j:document:createElement #j"main")))
    ((oget host "setAttribute") #j"aria-label"
     (jsstring title))
    (setf (oget host "style" "width")
          (css-size width #j"100%")
          (oget host "style" "height")
          (css-size height (if (eq scroll-mode :page) #j"auto" #j"100vh")))
    (#j:document:body:appendChild host)
    (mount host draw :scroll-mode scroll-mode)))

(register-backend #+lui-ecl-web :web-ecl #-lui-ecl-web :web #'run-web)

(fn (css-pixels t) ((n real))
  "Convert a numeric dimension to a JavaScript CSS pixel string."
  ((oget (#j:String n) "concat") #j"px"))

(fn (install-raw-input function) ((app web-app))
  "Deliver browser input to a raw client without loading widget/editor code."
  (let ((canvas (web-app-canvas app))
        (listeners nil))
    (labels ((listen-to (name handler)
               ((oget canvas "addEventListener") (jsstring name) handler)
               (push (cons name handler) listeners))
             (pointer (event kind)
               (let ((bounds ((oget canvas "getBoundingClientRect"))))
                 (queue-event
                  app (make-event
                       :kind kind
                       :x (- (oget event "clientX") (oget bounds "left"))
                       :y (+ (- (oget event "clientY") (oget bounds "top"))
                             (web-app-viewport-offset app))
                       :button (if (= 2 (oget event "button"))
                                   :secondary :primary)
                       :buttons (oget event "buttons")
                       :modifiers
                       (modifier-mask (clbool (oget event "shiftKey"))
                                      (clbool (oget event "ctrlKey"))
                                      (clbool (oget event "altKey"))
                                      (clbool (oget event "metaKey"))))))))
      (setf (oget canvas "tabIndex") 0)
      (listen-to "pointerdown"
                 (lambda (event)
                   ((oget canvas "focus"))
                   ((oget canvas "setPointerCapture") (oget event "pointerId"))
                   (pointer event :press)))
      (listen-to "pointermove" (lambda (event) (pointer event :move)))
      (listen-to "pointerup" (lambda (event) (pointer event :release)))
      (listen-to "pointercancel" (lambda (event) (pointer event :cancel)))
      (listen-to "keydown" (lambda (event) (raw-key-event app event)))
      (lambda ()
        (dolist (listener listeners)
          ((oget canvas "removeEventListener")
           (jsstring (car listener)) (cdr listener)))))))

(fn (raw-key-event t) ((app web-app) (event t))
  "Translate a raw browser key without requiring editor state."
  (let* ((name (jscl/ffi:clstring (oget event "key")))
         (modifiers (modifier-mask (clbool (oget event "shiftKey"))
                                   (clbool (oget event "ctrlKey"))
                                   (clbool (oget event "altKey"))
                                   (clbool (oget event "metaKey"))))
         (key (or (and (= 1 (length name))
                       (lui.key:char->key (char-downcase (char name 0))))
                  (cdr (assoc name
                              '(("ArrowLeft" . lui.key:left)
                                ("ArrowRight" . lui.key:right)
                                ("ArrowUp" . lui.key:up)
                                ("ArrowDown" . lui.key:down)
                                ("Enter" . lui.key:enter)
                                ("Escape" . lui.key:escape)
                                ("Backspace" . lui.key:backspace)
                                ("Delete" . lui.key:delete)
                                ("Home" . lui.key:home)
                                ("End" . lui.key:end)
                                ("Tab" . lui.key:tab))
                              :test #'string=)))))
    (when key
      (queue-event app (make-event :kind :key :key key
                                   :modifiers modifiers)))))
