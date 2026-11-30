(in-package #:lui.backend)

(defstruct (web-app (:constructor web-make-web-app) (:copier web-copy-web-app))
  (ffi-owner nil :type list)
  host stage overlay canvas graphics renderer context callback cleanup
  observer resize before-unload
  scrollport (scroll-listener nil :type (or null function)) (viewport-offset
                                                             0)
  (scroll-delta 0) (velocity 0) (scroll-time 0)
  animation-frame deadline-timer events pending-p (alive-p t))

(fn (web-page-scrollport t) (host)
  "Find the nearest vertically scrolling ancestor of HOST, or the browser window."
  (do ((element host (ecl-oget element "parentElement")))
      ((eq element #j:null) #j:window)
    (let ((overflow (ecl-oget
                     (#j:window:getComputedStyle element) "overflowY")))
      (when (or (equal overflow #j"auto") (equal overflow #j"scroll"))
        (return element)))))

(fn (web-page-viewport-height real) (port)
  "Return the visible height of a scroll container in CSS pixels."
  (if (eq port #j:window)
      #j:window:innerHeight
      ;; else
      (ecl-oget port "clientHeight")))

(fn (web-page-offset real) (stage port)
  "Return STAGE's vertical offset relative to its scroll container's viewport."
  (let ((top (ecl-oget
              ((ecl-oget stage "getBoundingClientRect")) "top")))
    (if (eq port #j:window)
        (- top)
        ;; else
        (- (+ (ecl-oget
               ((ecl-oget port "getBoundingClientRect")) "top")
              (ecl-oget port "clientTop"))
           top))))

(fn (web-page-scroll-by t) (port delta)
  "Move PORT immediately by DELTA CSS pixels without browser smooth scrolling."
  (let ((options (ecl-new #j:Object)))
    (setf (ecl-oget options "top") delta
          (ecl-oget options "behavior") #j"instant")
    ((ecl-oget port "scrollBy") options)))

(fn (web-rounded-path t) (g (box box) radius &optional (inset 0))
  "Begin a rounded rectangular Canvas path, optionally inset from BOX."
  ((ecl-oget g "beginPath"))
  ((ecl-oget g "roundRect")
   (+ inset (box-x box)) (+ inset (box-y box))
   (max 0 (- (box-width box) (* 2 inset)))
   (max 0 (- (box-height box) (* 2 inset))) (max 0 (- radius inset))))

(fn (web-canvas-surface t) (g box radius color alpha &optional stroke)
  "Paint one complete Canvas surface in a single browser transfer."
  (ecl-call-global "LuiECL:canvasSurface" g
                   (box-x box) (box-y box) (box-width box) (box-height box)
                   radius color alpha stroke))

(fn (web-canvas-polygons t) (g paths color alpha)
  "Fill closed Canvas contours with a shared color and alpha."
  (setf (ecl-oget g "fillStyle") (ecl-jsstring color)
        (ecl-oget g "globalAlpha") alpha)
  ((ecl-oget g "beginPath"))
  (dotimes (index (length paths))
    (let ((path (aref paths index)))
      (when (plusp (length path))
        ((ecl-oget g "moveTo") (car (aref path 0)) (cdr (aref path 0)))
        (dotimes (i (1- (length path)))
          (let ((p (aref path (1+ i))))
            ((ecl-oget g "lineTo") (car p) (cdr p))))
        ((ecl-oget g "closePath")))))
  ((ecl-oget g "fill")))

(fn (web-canvas-text t) (g font text x y color)
  "Paint text with the resolved browser font and baseline in one transfer."
  (ecl-call-global "LuiECL:canvasText" g (font-css font) text x y color))

(fn (web-canvas-stipple t) (g tile ink patterns box border color)
  "Reuse a colored checkerboard pattern to fill a rectangle or border."
  (let ((pattern (gethash color patterns)))
    (unless pattern
      ((ecl-oget ink "clearRect") 0 0 2 2)
      (setf (ecl-oget ink "fillStyle") (ecl-jsstring color))
      ((ecl-oget ink "fillRect") 0 0 1 1)
      ((ecl-oget ink "fillRect") 1 1 1 1)
      (setf pattern ((ecl-oget g "createPattern") tile #j"repeat")
            (gethash color patterns) pattern))
    (setf (ecl-oget g "globalAlpha") 1
          (ecl-oget g "fillStyle") pattern))
  (web-rounded-path g box 0)
  (when (and border (> (box-width box) (* 2 border))
             (> (box-height box) (* 2 border)))
    ((ecl-oget g "rect") (+ (box-x box) border)
     (+ (box-y box) border) (- (box-width box) (* 2 border))
     (- (box-height box) (* 2 border))))
  ((ecl-oget g "fill") #j"evenodd"))

(fn (web-canvas-backdrop-effect t) (canvas g sample blur box radius frost)
  "Sample the visible backdrop into a reduced scratch canvas and paint it through a rounded clip."
  (when (plusp frost)
    (let* ((scale #j:window:devicePixelRatio)
           (offset (ecl-oget canvas "luiViewportOffset"))
           (x (max 0 (box-x box)))
           (y (max offset (box-y box)))
           (w (max 0 (- (min (box-right box)
                             (/ (ecl-oget canvas "width") scale)) x)))
           (h (max 0 (- (min (box-bottom box)
                             (+ offset (/ (ecl-oget canvas "height")
                                          scale)))
                        y)))
           (step (max 1 (/ frost 2)))
           (sw (max 1 (ceiling (/ w step))))
           (sh (max 1 (ceiling (/ h step)))))
      ;; Restrict the scratch bitmap to the visible artwork. The original
      ;; rounded surface still supplies the destination clip.
      (when (and (plusp w) (plusp h))
        (when (> sw (ecl-oget sample "width"))
          (setf (ecl-oget sample "width") sw))
        (when (> sh (ecl-oget sample "height"))
          (setf (ecl-oget sample "height") sh))
        ((ecl-oget blur "clearRect") 0 0 sw sh)
        ((ecl-oget blur "drawImage") canvas
         (* scale x) (* scale (- y offset)) (* scale w) (* scale h) 0 0 sw sh)
        ((ecl-oget g "save"))
        (web-rounded-path g box radius)
        ((ecl-oget g "clip"))
        (setf (ecl-oget g "globalAlpha") 1)
        ((ecl-oget g "drawImage") sample 0 0 sw sh x y w h)
        ((ecl-oget g "restore"))))))

(defstruct web-paint-group
  "One deterministic painter's commands and incoming/outgoing clip state."
  (key nil :type list)
  (input-clip nil :type (or null box))
  (clip nil :type (or null box))
  commands)

(defvar *web-paint-groups* nil)
(defvar *web-previous-groups* #())

(defstruct (web-canvas-renderer (:include renderer)
             (:constructor web-make-canvas-renderer)
             (:copier web-copy-canvas-renderer))
  canvas graphics tile ink sample blur
  (clip nil :type (or null box))
  (groups #() :type (vector web-paint-group)))

(defmethod renderer-call-with-frame ((renderer web-canvas-renderer) draw)
  (let ((*web-paint-groups*
          (make-array 0 :element-type 'web-paint-group
                        :adjustable t :fill-pointer 0))
        (*web-previous-groups* (web-canvas-renderer-groups renderer)))
    (setf (web-canvas-renderer-groups renderer) #()
          (web-canvas-renderer-clip renderer) nil)
    (funcall draw)
    (setf (web-canvas-renderer-groups renderer) *web-paint-groups*))
  (values))

(defmethod renderer-call-with-cache ((renderer web-canvas-renderer) key draw)
  (unless *web-paint-groups*
    (funcall draw)
    (return-from renderer-call-with-cache (values)))
  (let* ((key (funcall key))
         (index (length *web-paint-groups*))
         (old (when (< index (length *web-previous-groups*))
                (aref *web-previous-groups* index)))
         (clip (web-canvas-renderer-clip renderer))
         (g (web-canvas-renderer-graphics renderer)))
    (cond
      ((and old (not (eq (web-paint-group-commands old) #j:null))
            (equal key (web-paint-group-key old))
            (equalp clip (web-paint-group-input-clip old)))
       (ecl-call-global "LuiECL:canvasReplay" g (web-paint-group-commands old))
       (setf (web-canvas-renderer-clip renderer) (web-paint-group-clip old))
       (vector-push-extend old *web-paint-groups*))

      (t
       (let ((commands nil))
         (ecl-call-global "LuiECL:canvasBegin" g)
         (unwind-protect
              (let ((*web-paint-groups* nil)) (funcall draw))
           (setf commands (ecl-call-global "LuiECL:canvasEnd" g)))
         (vector-push-extend
          (make-web-paint-group
           :key (mapcar (lambda (item)
                          (if (stringp item) (copy-seq item) item)) key)
           :input-clip clip :clip (web-canvas-renderer-clip renderer)
           :commands commands)
          *web-paint-groups*)))))
  (values))

(defmethod renderer-surface ((renderer web-canvas-renderer) box radius color alpha &optional stroke)
  (web-canvas-surface (web-canvas-renderer-graphics renderer) box radius color alpha stroke))
(defmethod renderer-polygons ((renderer web-canvas-renderer) paths color alpha)
  (web-canvas-polygons (web-canvas-renderer-graphics renderer) paths color alpha))
(defmethod renderer-text ((renderer web-canvas-renderer) font text x y color)
  (web-canvas-text (web-canvas-renderer-graphics renderer) font text x y color))
(defmethod renderer-clip ((renderer web-canvas-renderer) box)
  (unless (equalp box (web-canvas-renderer-clip renderer))
    (ecl-call-global "LuiECL:canvasClip" (web-canvas-renderer-graphics renderer)
                     (box-x box) (box-y box) (box-width box) (box-height box))
    (setf (web-canvas-renderer-clip renderer) (box-copy box)))
  (values))
(defmethod renderer-stipple ((renderer web-canvas-renderer) box border color)
  (web-canvas-stipple (web-canvas-renderer-graphics renderer) (web-canvas-renderer-tile renderer)
    (web-canvas-renderer-ink renderer) (renderer-patterns renderer) box border color)
  t)
(defmethod renderer-backdrop-effect ((renderer web-canvas-renderer) box radius frost)
  (web-canvas-backdrop-effect (web-canvas-renderer-canvas renderer)
    (web-canvas-renderer-graphics renderer) (web-canvas-renderer-sample renderer)
    (web-canvas-renderer-blur renderer) box radius frost))

(fn (web-canvas-renderer renderer) (canvas g)
  "Create a renderer with reusable stipple and backdrop scratch surfaces."
  (let ((tile (#j:document:createElement #j"canvas"))
        (sample (#j:document:createElement #j"canvas")))
    (setf (ecl-oget tile "width") 2 (ecl-oget tile "height") 2)
    (web-make-canvas-renderer :font (font-open) :canvas canvas
      :graphics (ecl-call-global "LuiECL:canvasRecorder" g)
      :tile tile :ink ((ecl-oget tile "getContext") #j"2d")
      :sample sample :blur ((ecl-oget sample "getContext") #j"2d"))))

(fn (web-queue-event t) ((app web-app) (event event))
  "Queue an application input event and request a redraw."
  (when (web-app-alive-p app)
    (if (and (eq (event-kind event) :move)
             (web-app-events app)
             (eq (event-kind (first (web-app-events app))) :move))
        (setf (first (web-app-events app)) event)
        ;; else
        (push event (web-app-events app)))
    (web-refresh app)))

(fn (web-cancel-deadline (values)) ((app web-app))
  "Cancel APP's pending frame deadline and clear its timer handle."
  (when (web-app-deadline-timer app)
    (#j:clearTimeout (web-app-deadline-timer app))
    (setf (web-app-deadline-timer app) nil))
  (values))

(fn (web-schedule-deadline t) ((app web-app))
  "Schedule a redraw for the context's next animation or idle deadline."
  (unless (web-app-pending-p app)
    (web-cancel-deadline app)
    (let ((delay (backend-wait (web-app-context app))))
      (if (zerop delay)
          (web-refresh app)
          ;; else
          (setf (web-app-deadline-timer app)
                (#j:setTimeout (lambda () (web-refresh app))
                               (ceiling (* delay 1000))))))))

(fn (web-queue-page-scroll t) ((app web-app) (delta real) &optional ((velocity
                                                                  real) 0))
  "Accumulate page scrolling and bounded momentum, then request a redraw."
  (incf (web-app-scroll-delta app) delta)
  (setf (web-app-velocity app) (max -4 (min 4 velocity))
        (web-app-scroll-time app) (#j:performance:now))
  (web-refresh app))

(fn (web-frame-scroll-delta real) ((app web-app))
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

(fn (web-resize-canvas-bitmap (values))
    (canvas (width real) (height real) (scale real))
  "Resize the physical canvas bitmap only when its scaled dimensions change."
  (let ((w (round (* width scale)))
        (h (round (* height scale))))
    (unless (= w (ecl-oget canvas "width"))
      (setf (ecl-oget canvas "width") w))
    (unless (= h (ecl-oget canvas "height"))
      (setf (ecl-oget canvas "height") h)))
  (values))

(fn (web-update-page-viewport real)
    ((app web-app) (height real) (origin real) (delta real))
  "Size the page and record the canvas offset, returning the requested scroll."
  (let* ((context (web-app-context app))
         (canvas (web-app-canvas app))
         (stage (web-app-stage app))
         (page-height (backend-height context))
         (requested (backend-take-page-scroll context)))
    (when requested (setf delta (- requested origin)))
    (let ((offset (max 0 (min (- page-height height) (+ origin delta)))))
      (setf (web-app-viewport-offset app) offset
            (ecl-oget canvas "luiViewportOffset") offset
            (ecl-oget stage "style" "height") (web-css-pixels page-height)
            (ecl-oget canvas "style" "height") (web-css-pixels height))))
  delta)

(fn (web-draw-frame t) ((app web-app))
  "Solve and paint APP's next frame, updating viewport geometry and native overlays."
  (let* ((canvas (web-app-canvas app))
         (g (web-app-graphics app))
         (context (web-app-context app))
         (*unit* 8)
         (width (ecl-oget canvas "clientWidth"))
         (port (web-app-scrollport app))
         (stage (web-app-stage app))
         (origin (if port (web-page-offset stage port) 0))
         (delta (if port (web-frame-scroll-delta app) 0))
         (height (if port (web-page-viewport-height port)
                     ;; else
                     (ecl-oget canvas "clientHeight")))
         (scale #j:window:devicePixelRatio)
         (events (nreverse (shiftf (web-app-events app) nil))))
    ;; Solve the frame against the current viewport and pending scroll input.
    (web-resize-canvas-bitmap canvas width height scale)
    (backend-page-viewport context (not (null port)) (max 0 (min (- (backend-height context) height)
                               (+ origin delta))))
    (backend-update context width height (web-app-callback app) :events events)
    (when (backend-close-p context)
      (return-from web-draw-frame (web-unmount app)))
    (when port
      (setf delta (web-update-page-viewport app height origin delta)))

    ;; Paint the new canvas and synchronize selectable native text together.
    ((ecl-oget g "setTransform") scale 0 0 scale 0 0)
    (setf (ecl-oget g "fillStyle") #j"#202432")
    ((ecl-oget g "fillRect") 0 0 width height)
    ((ecl-oget g "translate") 0 (- (web-app-viewport-offset app)))
    ((ecl-oget g "save"))
    (unwind-protect
         (backend-draw context (web-app-renderer app) (backend-overlay context app) (when port
                        (box-make :x 0 :y (web-app-viewport-offset app)
                                  :width width :height height)))
      ((ecl-oget g "restore")))

    ;; Commit the matching scroll position only after the pixels and DOM are ready.
    (when (and port (not (zerop delta)))
      (web-page-scroll-by port delta)
      (when (< (abs (- (web-page-offset stage port) origin)) 0.01f0)
        (setf (web-app-velocity app) 0)))
    (unless (zerop (web-app-velocity app)) (web-refresh app))
    (when (some (lambda (e) (not (eq :move (event-kind e)))) events)
      (web-refresh app))
    (backend-accessibility context canvas)
    (web-schedule-deadline app)))

(fn (web-refresh t) ((app web-app))
  "Request one redraw of a mounted application, coalescing pending requests."
  (let ((*ecl-owner* (web-app-ffi-owner app)))
    (web-schedule-refresh app)))

(fn (web-schedule-refresh t) ((app web-app))
  "Arrange an animation callback while honoring the application's frame pacing."
  (when (and (web-app-alive-p app) (not (web-app-pending-p app)))
    (web-cancel-deadline app)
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
                        (web-draw-frame app)))))))
      (let* ((context (web-app-context app))
             (wait (if (plusp (backend-width context))
                       (backend-wait context t)
                       ;; else
                       0)))
        (if (zerop wait)
            (enqueue)
            ;; else
            (setf (web-app-deadline-timer app)
                  (#j:setTimeout #'enqueue (ceiling (* wait 1000)))))))))

(fn (web-default-scroll-mode symbol) ()
  "Choose page scrolling for touch-first devices and a bounded viewport otherwise."
  (if (ecl-clbool
       (ecl-oget (#j:window:matchMedia #j"(pointer: coarse)") "matches"))
      :page
      ;; else
      :viewport))

(fn (web-mount-app-elements (values))
    ((app web-app) page-scroll-p)
  "Style and attach the application's stage, canvas, and native-label layer."
  (let ((host (web-app-host app))
        (stage (web-app-stage app))
        (canvas (web-app-canvas app))
        (labels (web-app-overlay app))
        (port (web-app-scrollport app)))
    (setf (ecl-oget canvas "style" "cssText")
          #j"display:block;width:100%;height:100%;touch-action:none"
          (ecl-oget canvas "luiApp") app
          (ecl-oget canvas "luiViewportOffset") 0)
    (setf (ecl-oget stage "style" "cssText")
          #j"position:relative;width:100%;height:100%;overflow:hidden;-webkit-tap-highlight-color:transparent"
          (ecl-oget labels "style" "cssText")
          #j"position:absolute;inset:0;pointer-events:none")
    (when page-scroll-p
      (setf (ecl-oget stage "style" "touchAction") #j"pinch-zoom"
            (ecl-oget stage "style" "overflow") #j"clip"
            (ecl-oget canvas "style" "position") #j"sticky"
            (ecl-oget canvas "style" "top") #j"0"
            (ecl-oget canvas "style" "height") (web-css-pixels
                                            (web-page-viewport-height
                                             port))
            (ecl-oget stage "style" "height") (web-css-pixels
                                           (web-page-viewport-height
                                            port))))
    ((ecl-oget stage "appendChild") canvas)
    ((ecl-oget stage "appendChild") labels)
    ((ecl-oget host "appendChild") stage))
  (values))

(fn (web-install-close-guard (values)) ((app web-app))
  "Use the browser's native unload confirmation for a vetoed tab close."
  (let ((context (web-app-context app)))
    (when (backend-on-close context)
      (setf (web-app-before-unload app)
            (lambda (event)
              (when (web-app-events app) (web-draw-frame app))
              (when (and (web-app-alive-p app)
                         (not (backend-close-p context t)))
                ((ecl-oget event "preventDefault"))
                (setf (ecl-oget event "returnValue") #j"Unsaved changes")
                (web-refresh app))))
      (#j:window:addEventListener #j"beforeunload"
       (web-app-before-unload app))))
  (values))

(fn (web-mount web-app) (host (callback function) &key ((kind symbol) *backend-kind*)
                                                (min-fps (getf *backend-options* :min-fps 1))
                                                (max-fps (getf *backend-options* :max-fps 240))
                                                ((on-close (or null function))
                                                 (getf *backend-options* :on-close))
                                                ((scroll-mode
                                                  (member :page
                                                          :viewport))
                                                 (web-default-scroll-mode)))
  "Mount a Canvas 2D app in HOST. SCROLL-MODE is :PAGE for content expansion or
:VIEWPORT for a fixed embedded view; the default is :PAGE on coarse pointers."
  (assert (< 0 min-fps)) (assert (or (null max-fps) (<= min-fps max-fps)))
  (let* ((*ecl-owner* (list :web-app))
                       (page-scroll-p (eq scroll-mode :page))
                       (port (and page-scroll-p (web-page-scrollport host)))
                       (stage (#j:document:createElement #j"div"))
                       (labels (#j:document:createElement #j"div"))
                       (canvas (#j:document:createElement #j"canvas"))
                       (g ((ecl-oget canvas "getContext") #j"2d"))
                       (renderer (web-canvas-renderer canvas g))
                       (context
                        (backend-create kind renderer :min-fps min-fps :max-fps max-fps :on-close on-close))
                       (app (web-make-web-app
                             :ffi-owner
                             *ecl-owner*
                             :host host :stage stage :overlay labels
                             :canvas canvas :graphics (ecl-call-global "LuiECL:canvasRecorder" g) :renderer renderer
                             :context context :callback callback :scrollport
                             port))
                       (resize (lambda (&rest ignored)
                                 (declare (ignore ignored)) (web-refresh app))))

    ;; Attach canvas and overlay layers before installing shared input.
    (web-mount-app-elements app page-scroll-p)
    (setf (web-app-cleanup app)
          (or (backend-install-input context app page-scroll-p)
              (web-install-raw-input app))
          (web-app-resize app) resize
          (web-app-observer app) (ecl-new #j:ResizeObserver resize))

    ;; Observe host and scrollport changes that affect logical viewport size.
    ((ecl-oget (web-app-observer app) "observe") host)
    (when (and port (not (eq port #j:window)) (not (eq port host)))
      ((ecl-oget (web-app-observer app) "observe") port))
    (#j:window:addEventListener #j"resize" resize)
    (web-install-close-guard app)

    ;; Native scrolling redraws only when it differs from the prepainted offset.
    (when port
      (setf (web-app-scroll-listener app)
            (lambda (&rest ignored)
              (declare (ignore ignored))
              ;; A committed, prepainted scroll needs no second frame. Native
              ;; scrolling and clamping to a different offset still repaint.
              (unless (< (abs (- (web-page-offset stage port)
                                 (web-app-viewport-offset app))) 0.01f0)
                (web-refresh app))))
      ((ecl-oget port "addEventListener") #j"scroll"
       (web-app-scroll-listener app)))
    (web-refresh app)
    app))

(fn (web-unmount t) ((app web-app))
  "Cancel scheduled work and release the mounted canvas and input listeners."
  (let ((*ecl-owner* (web-app-ffi-owner app)))
    (web-dispose-app app)))

(fn (web-dispose-app t) ((app web-app))
  "Release APP's listeners, timers, rendering resources, and mounted DOM elements."
  (when (web-app-alive-p app)
    (setf (web-app-alive-p app) nil)
    (web-cancel-deadline app)
    (when (web-app-animation-frame app)
      (#j:cancelAnimationFrame (web-app-animation-frame app)))
    ((ecl-oget (web-app-observer app) "disconnect"))
    (#j:window:removeEventListener #j"resize" (web-app-resize app))
    (when (web-app-before-unload app)
      (#j:window:removeEventListener #j"beforeunload"
       (web-app-before-unload app)))
    (when (web-app-scrollport app)
      ((ecl-oget (web-app-scrollport app) "removeEventListener")
       #j"scroll" (web-app-scroll-listener app)))
    (funcall (web-app-cleanup app))
    (font-close (renderer-font (web-app-renderer app)))

    ((ecl-oget (web-app-stage app) "remove"))
    (setf (ecl-oget (web-app-canvas app) "luiApp") #j:null)
    (ecl-release-owner (web-app-ffi-owner app))))

(fn (web-css-size t) (value fallback)
  "Convert a numeric CSS size to pixels, preserving strings and using FALLBACK for NIL."
  (if value ((ecl-oget (#j:String value) "concat") #j"px") fallback))

(defmethod backend-run ((name (eql :web-ecl)) draw
                        &key title width height (interactive t))
  "Create a browser host and mount DRAW with the requested title and dimensions."
  (declare (ignore interactive))
  (setf (ecl-oget #j:document "title") (ecl-jsstring title))
  (let ((scroll-mode (if height :viewport (web-default-scroll-mode)))
        (host (#j:document:createElement #j"main")))
    ((ecl-oget host "setAttribute") #j"aria-label"
     (ecl-jsstring title))
    (setf (ecl-oget host "style" "width")
          (web-css-size width #j"100%")
          (ecl-oget host "style" "height")
          (web-css-size height (if (eq scroll-mode :page) #j"auto" #j"100vh")))
    (#j:document:body:appendChild host)
    (web-mount host draw :scroll-mode scroll-mode)))

(pushnew :web-ecl *backend-names*)

(fn (web-css-pixels t) ((n real))
  "Convert a numeric dimension to a JavaScript CSS pixel string."
  ((ecl-oget (#j:String n) "concat") #j"px"))

(fn (web-install-raw-input function) ((app web-app))
  "Deliver browser input to a raw client without loading widget/editor code."
  (let ((canvas (web-app-canvas app))
        (listeners nil))
    (labels ((listen-to (name handler)
               ((ecl-oget canvas "addEventListener") (ecl-jsstring name) handler)
               (push (cons name handler) listeners))
             (pointer (event kind)
               (let ((bounds ((ecl-oget canvas "getBoundingClientRect"))))
                 (web-queue-event
                  app (event-make
                       :kind kind
                       :x (- (ecl-oget event "clientX") (ecl-oget bounds "left"))
                       :y (+ (- (ecl-oget event "clientY") (ecl-oget bounds "top"))
                             (web-app-viewport-offset app))
                       :button (if (= 2 (ecl-oget event "button"))
                                   :secondary :primary)
                       :buttons (ecl-oget event "buttons")
                       :modifiers
                       (modifier-mask (ecl-clbool (ecl-oget event "shiftKey"))
                                      (ecl-clbool (ecl-oget event "ctrlKey"))
                                      (ecl-clbool (ecl-oget event "altKey"))
                                      (ecl-clbool (ecl-oget event "metaKey"))))))))
      (setf (ecl-oget canvas "tabIndex") 0)
      (listen-to "pointerdown"
                 (lambda (event)
                   ((ecl-oget canvas "focus"))
                   ((ecl-oget canvas "setPointerCapture") (ecl-oget event "pointerId"))
                   (pointer event :press)))
      (listen-to "pointermove" (lambda (event) (pointer event :move)))
      (listen-to "pointerup" (lambda (event) (pointer event :release)))
      (listen-to "pointercancel" (lambda (event) (pointer event :cancel)))
      (listen-to "keydown" (lambda (event) (web-raw-key-event app event)))
      (lambda ()
        (dolist (listener listeners)
          ((ecl-oget canvas "removeEventListener")
           (ecl-jsstring (car listener)) (cdr listener)))))))

(fn (web-raw-key-event t) ((app web-app) (event t))
  "Translate a raw browser key without requiring editor state."
  (let* ((name (ecl-clstring (ecl-oget event "key")))
         (modifiers (modifier-mask (ecl-clbool (ecl-oget event "shiftKey"))
                                   (ecl-clbool (ecl-oget event "ctrlKey"))
                                   (ecl-clbool (ecl-oget event "altKey"))
                                   (ecl-clbool (ecl-oget event "metaKey"))))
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
      (web-queue-event app (event-make :kind :key :key key
                                   :modifiers modifiers)))))
