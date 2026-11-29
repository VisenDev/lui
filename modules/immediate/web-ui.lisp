(in-package #:lui)
(defparameter *overlay-cache-limit* 32)

(defstruct overlay-region x y right bottom candidate visible)

(defstruct overlay-scan
  "Occlusion index and reusable geometry accumulated during one overlay walk."
  (previous nil :type list) (seen nil :type list)
  (bands nil :type (or null hash-table))
  (entries (make-array 0 :element-type 'list :adjustable t :fill-pointer 0)
           :type (vector list)))

(fn (index-overlay-region t) ((scan overlay-scan) region)
  "Index a painted region by vertical bands for occlusion queries."
  (do ((band (floor (overlay-region-y region) 64) (1+ band))
       (end (ceiling (overlay-region-bottom region) 64)))
      ((>= band end))
    (push region (gethash band (overlay-scan-bands scan)))))

(fn (overlay-uncovered-p t) ((scan overlay-scan) x y right bottom)
  "Test whether a rectangle is unobstructed by earlier painted regions."
  (do ((band (floor y 64) (1+ band)) (end (ceiling bottom 64)))
      ((>= band end) t)
    (dolist (other (gethash band (overlay-scan-bands scan)))
      (when (and (< x (overlay-region-right other)) (< (overlay-region-x
                                                        other) right)
                 (< y (overlay-region-bottom other)) (< (overlay-region-y
                                                         other) bottom))
        (return-from overlay-uncovered-p nil)))))

(fn (overlay-region-visible-p t) ((scan overlay-scan) clip candidate)
  "Reuse unchanged visibility or update the scan's occlusion index."
  (let* ((x (box-x clip))
         (y (box-y clip))
         (right (+ x (box-width clip)))
         (bottom (+ y (box-height clip)))
         (old (pop (overlay-scan-previous scan))))
    (cond ((and old (= x (overlay-region-x old))
                (= y (overlay-region-y old))
                (= right (overlay-region-right old))
                (= bottom (overlay-region-bottom old))
                (eq candidate (overlay-region-candidate old)))
           (push old (overlay-scan-seen scan))
           (overlay-region-visible old))
          (t
           (unless (overlay-scan-bands scan)
             (setf (overlay-scan-previous scan) nil (overlay-scan-bands scan)
                   (make-hash-table))
             (dolist (region (overlay-scan-seen scan)) (index-overlay-region
                                                        scan region)))
           (let* ((visible
                   (and candidate
                        (overlay-uncovered-p scan x y right bottom)))
                  (region
                   (make-overlay-region
                    :x x :y y :right right :bottom bottom
                    :candidate candidate :visible visible)))
             (push region (overlay-scan-seen scan))
             (index-overlay-region scan region)
             visible)))))

(fn (container-overlay-visible-p boolean)
    ((scan overlay-scan) (node element))
  "Expose container actions unless clipped or covered by a later sibling.
Check before visiting children so descendants never hide their own action."
  (let ((clip (element-clip node)))
    (and (element-clickable-p node)
         (plusp (box-width clip)) (plusp (box-height clip))
         (notany (lambda (region)
                   (and (< (box-x clip) (overlay-region-right region))
                        (< (overlay-region-x region) (box-right clip))
                        (< (box-y clip) (overlay-region-bottom region))
                        (< (overlay-region-y region) (box-bottom clip))))
                 (overlay-scan-seen scan)))))

(fn (visit-overlay-node t) ((scan overlay-scan) node path interactive)
  "Walk children front to back and collect unoccluded native-label candidates."
  (let ((key (if (element-id node)
                 (list :id (element-id node))
                 ;; else
                 path))
        (children (element-children node))
        (clip (element-clip node))
        (widget (element-content node))
        (container (container-overlay-visible-p scan node)))
    (let ((count (length children)))
      (dotimes (offset count)
        (let ((i (- count offset 1)))
          (visit-overlay-node scan (aref children i) (cons i key)
                              (or interactive
                                  (element-interactive-p node))))))
    (when (and (plusp (box-width clip)) (plusp (box-height clip))
               (or (widget-p widget)
                   (element-interactive-p node)))
      (let ((kind (and (widget-p widget)
                       (widget-kind widget))))
        (when (overlay-region-visible-p scan
                                        clip
                                        (and (member kind '(:cell :label
                                                            :button :tab
                                                            :list-item :spinner
                                                            :checkbox :radio))
                                             (or (not (eq kind :label))
                                                 (toolkit-native-labels-p
                                                  (widget-style
                                                   widget)))
                                             (not (widget-painter
                                                   widget))))
          (vector-push-extend
           (list node (cons kind key) interactive) (overlay-scan-entries
                                                    scan)))))
    (when container
      (vector-push-extend (list node (cons :container key) interactive)
                          (overlay-scan-entries scan)))))

(fn (overlay-candidates (vector list)) ((app lui.backend:web-app) (root element))
  "Collect unoccluded native-label candidates, reusing unchanged occlusion results."
  ;; Earlier regions paint in front; an unchanged prefix retains its occlusion.
  (let ((scan (make-overlay-scan :previous (lui.backend:web-app-overlay-geometry app))))
    (visit-overlay-node scan root nil nil)
    (setf (lui.backend:web-app-overlay-geometry app) (nreverse (overlay-scan-seen scan)))
    (reverse (overlay-scan-entries scan))))


(fn (position-dom-widget (values)) ((record lui.backend:web-dom-widget) (box box) (clip box))
  "Update an overlay's position and clipping only when its geometry changes."
  (let* ((x (box-x box))
         (y (box-y box))
         (w (box-width box))
         (h (box-height
                                                                 box))
         (left (- (box-x clip) x))
         (top (- (box-y clip) y))
         (right (- w left (box-width clip)))
         (bottom (- h top (box-height
                                                               clip)))
         (old (lui.backend:web-dom-widget-geometry record)))
    (destructuring-bind (&optional ox oy ow oh otop oright obottom oleft) old
      (unless (and (eql x ox) (eql y oy) (eql w ow) (eql h oh)
                   (eql top otop) (eql right oright) (eql bottom obottom)
                   (eql left oleft))
        (let ((style (lui.backend:ecl-oget (lui.backend:web-dom-widget-element record) "style")))
          (unless (eql x ox) (setf (lui.backend:ecl-oget style "left") (lui.backend:web-css-pixels
                                                        x)))
          (unless (eql y oy) (setf (lui.backend:ecl-oget style "top") (lui.backend:web-css-pixels
                                                       y)))
          (unless (eql w ow) (setf (lui.backend:ecl-oget style "width") (lui.backend:web-css-pixels
                                                         w)))
          (unless (eql h oh) (setf (lui.backend:ecl-oget style "height") (lui.backend:web-css-pixels
                                                          h)))
          (unless (and (eql top otop) (eql right oright) (eql bottom obottom)
                       (eql left oleft))
            (setf (lui.backend:ecl-oget style "clipPath")
                  (if (= 0 top right bottom left) #j"none"
                      ;; else
                      ((lui.backend:ecl-oget #j"inset(" "concat")
                       top #j"px " right #j"px " bottom #j"px " left
                       #j"px)"))))
          (setf (lui.backend:web-dom-widget-geometry record) (list x y w h top right bottom
                                                   left))))))
  (values))

(fn (make-semantic-control t) ((app lui.backend:web-app) (node element) (kind symbol))
  "Create an accessible native control that queues LUI activation for NODE."
  ;; Loading indicators expose status without creating a focusable action.
  (when (eq kind :spinner)
    (let ((status (#j:document:createElement #j"span")))
      ((lui.backend:ecl-oget status "setAttribute") #j"role" #j"status")
      (return-from make-semantic-control status)))
  ;; The canvas keeps pointer capture and toolkit keyboard navigation. Native
  ;; button activation also lets assistive technology invoke the same action.
  (let ((button (#j:document:createElement #j"button"))
        (id (element-id
                                                             node)))
    (setf (lui.backend:ecl-oget button "type") #j"button"
          (lui.backend:ecl-oget button "tabIndex") -1
          (lui.backend:ecl-oget button "onclick")
          (lambda (event)
            (declare (ignore event))
            (lui.backend:web-queue-event app (event-make :kind :activate :id id))))
    (when (member kind '(:checkbox :radio))
      ((lui.backend:ecl-oget button "setAttribute") #j"role"
       (lui.backend:ecl-jsstring (string-downcase (symbol-name kind)))))
    button))

(fn (same-overlay-order-p boolean) ((records (vector lui.backend:web-dom-widget)) (entries
                                                                   (vector
                                                                    list)))
  "Test whether overlay records already match the candidate keys in order."
  (and (= (length records) (length entries))
       (loop :for record :across records :for entry :across entries
             :always (equal (lui.backend:web-dom-widget-key record) (second entry)))))

(fn (order-overlay-elements (values))
    (layer (order (vector lui.backend:web-dom-widget)))
  "Move visible native elements into layout order while leaving cached hidden nodes in place."
  (let ((cursor (lui.backend:ecl-oget layer "firstChild")))
    (loop :for record :across order :do
          (let ((element (lui.backend:web-dom-widget-element record)))
            (loop :while (and (not (eq cursor #j:null))
                              (equal (lui.backend:ecl-oget cursor "style" "visibility") #j"hidden"))
                  :do (setf cursor (lui.backend:ecl-oget cursor "nextSibling")))
            (unless (eq element cursor) ((lui.backend:ecl-oget layer "insertBefore")
                                         element cursor))
            (setf cursor (lui.backend:ecl-oget element "nextSibling")))))
  (values))

(fn (reconcile-overlay (vector lui.backend:web-dom-widget)) ((app lui.backend:web-app) (entries (vector
                                                                     list)))
  "Reuse keyed DOM records, reconcile their order, and bound the hidden-node cache."
  ;; Look up keyed nodes and inspect DOM order only when membership or order changes.
  (let ((order (lui.backend:web-app-overlay-order app)))
    (when (same-overlay-order-p order entries)
      (return-from reconcile-overlay order))
    (let ((old (make-hash-table :test 'equal))
          (layer (lui.backend:web-app-overlay app))
          (next (make-array 0 :element-type 'lui.backend:web-dom-widget :adjustable t
                            :fill-pointer 0))
          (cache (lui.backend:web-app-overlay-cache app))
          hidden)

      ;; Index visible and cached records by stable key for reuse.
      (loop :for record :across order
            :do (setf (gethash (lui.backend:web-dom-widget-key record) old) record))
      (dolist (record cache) (setf (gethash (lui.backend:web-dom-widget-key record) old)
                                   record))

      ;; Reuse existing DOM elements and create only newly appearing keys.
      (loop :for entry :across entries :do
            (destructuring-bind (node key interactive) entry
              (declare (ignore interactive))
              (let* ((kind (car key))
                     (record
                      (or (gethash key old)
                          (lui.backend:web-make-dom-widget :key key :element
                                           (if (eq kind :label)
                                               (#j:document:createElement #j"span")
                                               ;; else
                                               (make-semantic-control
                                                app node kind))))))
                (remhash key old)
                (when (lui.backend:web-dom-widget-hidden-p record)
                  (setf (lui.backend:web-dom-widget-hidden-p record) nil
                        (lui.backend:ecl-oget (lui.backend:web-dom-widget-element record) "style"
                              "visibility") #j"visible"))
                (vector-push-extend record next))))
      ;; Prefer newly hidden nodes over older cached entries when evicting.
      (loop :for record :across order :do
            (when (gethash (lui.backend:web-dom-widget-key record) old)
              (setf (lui.backend:web-dom-widget-hidden-p record) t
                    (lui.backend:ecl-oget (lui.backend:web-dom-widget-element record) "style" "visibility")
                    #j"hidden")
              (push record hidden)))
      (setf hidden
            (nconc hidden
                   (loop :for record :in cache
                         :when (gethash (lui.backend:web-dom-widget-key record) old)
                         :collect record)))

      ;; Bound the hidden cache, then reconcile the surviving DOM order.
      (loop :for record :in (nthcdr *overlay-cache-limit* hidden)
            :do ((lui.backend:ecl-oget (lui.backend:web-dom-widget-element record) "remove")))
      (when (nthcdr *overlay-cache-limit* hidden)
        (setf (cdr (nthcdr (1- *overlay-cache-limit*) hidden)) nil))
      (setf (lui.backend:web-app-overlay-cache app) hidden)
      (setf order next)
      (order-overlay-elements layer order)
      (setf (lui.backend:web-app-overlay-order app) order))))

(fn (sync-semantic-state (values))
    ((record lui.backend:web-dom-widget) (node element) element (kind symbol))
  "Update native disabled and checked/pressed attributes only when widget state changes."
  (let* ((widget (element-content node))
         (state (if (eq kind :container)
                    (list nil (element-disabled-p node) nil nil)
                    ;; else
                    (list
                     (and (not (eq kind :spinner))
                          (not (null (widget-value widget))))
                     (widget-disabled-p widget)
                     (widget-popup-kind widget)
                     (widget-expanded-p widget)))))
    (unless (equal state (lui.backend:web-dom-widget-state record))
      (setf (lui.backend:web-dom-widget-state record) state
            (lui.backend:ecl-oget element "disabled") (if (second state) #j:true
                                          ;; else
                                          #j:false))
      (when (member kind '(:checkbox :radio :tab))
        ((lui.backend:ecl-oget element "setAttribute")
         (if (eq kind :tab) #j"aria-pressed" #j"aria-checked")
         (if (first state) #j"true" #j"false")))

      ;; Trigger semantics follow the final open state, including body actions.
      (cond
        ((third state)
            ((lui.backend:ecl-oget element "setAttribute") #j"aria-haspopup"
             (lui.backend:ecl-jsstring (string-downcase (symbol-name (third state)))))
            ((lui.backend:ecl-oget element "setAttribute") #j"aria-expanded"
             (if (fourth state) #j"true" #j"false")))

        (t
            ((lui.backend:ecl-oget element "removeAttribute") #j"aria-haspopup")
            ((lui.backend:ecl-oget element "removeAttribute") #j"aria-expanded")))))
  (values))

(fn (sync-label-style (values))
    ((app lui.backend:web-app) (record lui.backend:web-dom-widget) widget element appearance interactive
     label)
  "Update label font, color, alignment, and pointer policy only when appearance changes."
  (unless (equal appearance (lui.backend:web-dom-widget-style record))
    (let ((font (widget-font (lui.backend:web-app-renderer app)
                                       widget))
          (style (lui.backend:ecl-oget element "style")))
      (setf (lui.backend:ecl-oget style "pointerEvents") (if interactive
                                             #j"none"
                                             ;; else
                                             #j"auto")
            (lui.backend:ecl-oget style "font") (lui.backend:ecl-jsstring
                                 (font-css font))
            (lui.backend:ecl-oget style "lineHeight") (lui.backend:web-css-pixels
                                       (font-line-height font))
            (lui.backend:ecl-oget style "color") (lui.backend:ecl-jsstring
                                  (widget-foreground
                                   widget))
            (lui.backend:ecl-oget style "textAlign")
            (if (and label (geometry-center-x (widget-geometry
                                               widget))) #j"center"
                ;; else
                #j"left")
            (lui.backend:web-dom-widget-style record) appearance)))
  (values))

(fn (overlay-name string) ((node element) (kind symbol))
  "Return native overlay text or the accessible name of a container action."
  (let ((widget (element-content node)))
    (cond
      ((eq kind :container)
       (or (element-accessible-name node)
           (princ-to-string (widget-key (element-id node)))))
      ((eq kind :label) (widget-text widget))
      (t (or (widget-accessible-name widget)
             (widget-text widget))))))

(fn (sync-overlay hash-table) ((app lui.backend:web-app))
  "Update native labels and accessible controls; return the nodes painted by the DOM."
  (let* ((entries (overlay-candidates app (context-root (lui.backend:web-app-context app))))
         (records (reconcile-overlay app entries))
         (external (make-hash-table :test 'eq)))

    ;; Pair each solved node with its retained DOM record.
    (loop :for (node key interactive) :across entries
          :for record :across records :do
          (let* ((kind (car key))
                 (label (eq kind :label))
                 (widget
                                                            (element-content
                                                             node))
                 (element (lui.backend:web-dom-widget-element record))
                 (text (overlay-name node kind))
                 (appearance (and label (list interactive
                                              (widget-font-size
                                               widget)
                                              (widget-font-family
                                               widget)
                                              (widget-font-weight
                                               widget)
                                              (widget-foreground
                                               widget)
                                              (geometry-center-x
                                               (widget-geometry widget))))))

            ;; Initialize styling once, then update geometry and appearance separately.
            (unless (lui.backend:web-dom-widget-geometry record)
              (setf (lui.backend:ecl-oget element "style" "cssText")
                    (if label
                        #j"position:absolute;display:block;margin:0;padding:0;border:0;white-space:pre-wrap;overflow:hidden;user-select:text;-webkit-user-select:text;cursor:text"
                        ;; else
                        #j"position:absolute;display:block;margin:0;padding:0;border:0;opacity:0;pointer-events:none;user-select:none")))
            (position-dom-widget record
                                 (if label (%selection-area
                                            (lui.backend:web-app-renderer app) node)

                                     ;; else
                                     (element-box node)) (element-clip node))
            (when label
              (sync-label-style app record widget element appearance
                                interactive label))
            (if label (setf (gethash node external) t)
                ;; else
                (sync-semantic-state record node element kind))

            ;; Only changed text touches the DOM, preserving native selections.
            (unless (equal text (lui.backend:web-dom-widget-text record))
              (if label (setf (lui.backend:ecl-oget element "textContent")
                              (lui.backend:ecl-jsstring text))

                  ;; else
                  ((lui.backend:ecl-oget element "setAttribute") #j"aria-label"
                   (lui.backend:ecl-jsstring text)))
              (setf (lui.backend:web-dom-widget-text record) text))))
    external))


(fn (web-input function) ((context context) (app lui.backend:web-app) (page-scroll-p boolean))
  "Install the UI editor, native selection and accessibility event adapter."
  (install-input
   (lui.backend:web-app-stage app) (lui.backend:web-app-canvas app) context
   (lambda (event) (lui.backend:web-queue-event app event)) :page-scroll-p page-scroll-p
   :scroll-page (lambda (delta &optional (speed 0))
                  (lui.backend:web-queue-page-scroll app delta speed))))

(defmethod backend-install-input ((context context) app page-p)
  (web-input context app page-p))
(defmethod backend-overlay ((context context) app)
  (declare (ignore context)) (sync-overlay app))
(defmethod backend-accessibility ((context context) canvas)
  (update-accessibility canvas context))
