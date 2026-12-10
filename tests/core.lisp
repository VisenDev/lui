(defpackage #:%lui.tests.core
  (:use #:cl #:lui.protocols #:lui #:%lui.tests.support)
  (:export #:run-tests))

(in-package #:%lui.tests.core)

(defmethod backend-run ((name (eql :test-terminal)) draw
                                       &key title width height interactive)
  (declare (ignore draw title width height interactive)) name)
(defmethod backend-run ((name (eql :test-x11)) draw
                                       &key title width height interactive)
  (declare (ignore draw title width height interactive)) name)

(fn (typed-example integer) ((value integer))
  "Exercise docstrings and caller declarations."
  (declare (ignorable value))
  (1+ value))

(fn (supplied-option list) (&optional (value nil value-p))
  (list value value-p))

(fn (supplied-key list) (&key ((paint (or null function)) nil paint-p))
  (list paint paint-p))

(fn (typed-bindings list) ((value integer)
                          &optional ((increment integer) 2 supplied-p)
                          &rest (extra list))
  (list (+ value increment) supplied-p extra))

(fn (typed-aux integer) ((value integer) &aux ((total integer) (1+ value)))
  total)

(defun test-input-unwind ()
  "An input failure must cancel capture before a later release is routed."
  (dolist (exit '(:error :throw))
    (let* ((context (make-test-context))
           (clicked nil)
           (draw (lambda () (setf clicked (button "Click")))))
      (call-with-frame context 100 100 draw)
      (setf (lui::context-input-handler context)
            (lambda (context event)
              (declare (ignore context))
              (when (eq (event-kind event) :move)
                (if (eq exit :error) (error "Input failed")
                    (throw 'input-abort nil)))
              event))
      (catch 'input-abort
        (handler-case
            (call-with-frame context 100 100 draw
              :events (vector (event-make :kind :press :x 1 :y 1)
                              (event-make :kind :move :x 1 :y 1)))
          (simple-error () nil)))
      (assert (null (context-root context)))
      (assert (null (context-active context)))
      (assert (null (context-focus context)))
      (assert (not (context-building-p context)))
      (setf (lui::context-input-handler context) nil)
      (call-with-frame context 100 100 draw
        :events (vector (event-make :kind :release :x 1 :y 1)))
      (assert (not clicked)))))

(fn test-frame-memo ()
  (let ((context (make-test-context)) (other (make-test-context))
        (calls 0) (text (copy-seq "one")))
    (labels ((value (key)
               (memoized key (lambda () (incf calls))))
             (frame (target &rest keys)
               (with-frame (target 80 36)
                 (dolist (key keys) (value key)))))
      (frame context (list text) '(2))
      (assert (= calls 2))
      (frame context (list text) '(2))
      (assert (= calls 2))
      ;; Mutable text is snapshotted rather than retained as a live key.
      (setf (char text 0) #\O)
      (frame context (list text) '(2))
      (assert (= calls 3))
      (frame other (list text))
      (assert (= calls 4))
      ;; Removed entries cannot survive a frame in which they were not used.
      (frame context (list text))
      (assert (= calls 4))
      (frame context (list text) '(2))
      (assert (= calls 5))
      ;; Aborted declarations must not become a source of reusable results.
      (catch 'abort
        (with-frame (context 80 36)
          (value '(3))
          (throw 'abort nil)))
      (frame context '(3))
      (assert (= calls 7))
      (frame context '(3))
      (assert (= calls 7))
      (frame context)
      (assert (zerop (length (context-memo context))))
      ;; There is no indefinitely retained cache outside a building frame.
      (value '(3)) (value '(3))
      (assert (= calls 9)))))

(fn (test-side-effect-values (values)) ()
  (let ((context (make-test-context)) (root (make-element)) (visits 0))
    (append-child root (make-element))
    (assert (null (multiple-value-list
                   (walk-elements root (lambda (node)
                                         (declare (ignore node))
                                         (incf visits))))))
    (assert (= visits 2))
    (assert (null (multiple-value-list
                   (advance-scroll context 0))))
    (let ((stats (context-statistics context)))
      (assert (null (multiple-value-list
                     (record-frame-statistics stats 2 0))))
      (assert (= 1 (frame-statistics-count stats)))))
  (values))

(fn (test-conditions (values)) ()
  (let ((failure
          (handler-case
              (run (lambda () (values)) :backend :missing-test-backend)
            (configuration-error (condition) condition))))
    (assert (typep failure 'lui-error))
    (assert (eq :backend (error-setting failure)))
    (assert (eq :missing-test-backend (error-value failure)))
    (assert (eq :backend-run (error-operation failure)))
    (assert (search "not loaded" (princ-to-string failure))))
  (let ((failure
          (make-condition 'backend-error :backend :x11
                          :operation :open-window
                          :format-control "Cannot open display ~A."
                          :format-arguments '("test"))))
    (assert (eq :x11 (error-backend failure)))
    (assert (string= "Cannot open display test." (princ-to-string failure))))
  (values))

(defun test-toolkit-identities ()
  (dolist (identity '(lui.toolkit:glass lui.toolkit:motif lui.toolkit:garnet
                     lui.toolkit:macos lui.toolkit:qt))
    (assert (constantp identity))
    (assert (eq identity (symbol-value identity)))
    (assert (eq (symbol-package identity) (find-package :lui.toolkit)))
    (assert (with-toolkit (identity) (eq identity (current-toolkit)))))
  (dolist (name '(:glass :motif :garnet :macos :qt))
    (assert (handler-case (with-toolkit (name) nil)
              (configuration-error () t))))
  (values))

(defun test-call-with-scopes ()
  (let ((toolkit (current-toolkit))
        (palette (toolkit-palette))
        (scope *key-scope*))
    (assert
     (equal '(1 2)
            (multiple-value-list
             (call-with-toolkit lui.toolkit:motif
               (lambda ()
                 (assert (eq lui.toolkit:motif (current-toolkit)))
                 (call-with-palette :dark
                   (lambda ()
                     (call-with-key 42
                       (lambda ()
                         (assert (= 42 (first *key-scope*)))
                         (values 1 2))))))))))
    (assert
     (eq :escaped
         (catch 'scope-exit
           (with-toolkit (lui.toolkit:qt)
             (with-palette (:light)
               (with-key :nested (throw 'scope-exit :escaped)))))))
    (assert (eq toolkit (current-toolkit)))
    (assert (equal palette (toolkit-palette)))
    (assert (eq scope *key-scope*)))
  (let ((context (make-test-context)) (calls 0))
    (assert (eq (call-with-frame context 20 10
                  (lambda () (incf calls)))
                (context-root context)))
    (assert (= calls 1))
    (assert (eq :escaped
                (catch 'frame-exit
                  (call-with-frame context 20 10
                    (lambda () (throw 'frame-exit :escaped))))))
    (assert (null (context-root context)))
    (assert (not (context-building-p context)))
    (assert (typep (with-frame (context 20 10)
                     (let ((ignored 1))
                       (declare (ignore ignored))
                       (incf calls)))
                   'element))
    (assert (= calls 2))))

(defun test-absolute-placement ()
  (dolist (direction '(:row :column))
    (dolist (manual-first '(nil t))
      (let* ((root (make-element :direction direction :gap 5 :padding 2))
             (manual (make-element :position :fixed :offset-x 17
                                   :offset-y 17
                                   :width (fixed 20) :height (fixed 20)))
             (a (make-element :width (fixed 20) :height (fixed 20)))
             (b (make-element :width (fixed 20) :height (fixed 20))))
        (when manual-first (append-child root manual))
        (append-child root a)
        (append-child root b)
        (unless manual-first (append-child root manual))
        (dolist (placement '((:fixed 17) (:fixed 100) (:absolute 17)))
          (setf (element-position manual) (first placement)
                (element-offset-x manual) (second placement)
                (element-offset-y manual) (second placement))
          (solve root 200 200)
          (let ((axis (if (eq direction :row) #'box-x #'box-y)))
            (assert (= 2 (funcall axis (element-box a))))
            (assert (= 27 (funcall axis (element-box b))))))))))

(defun test-positioned-fit-container ()
  (let* ((root (make-element))
         (parent (append-child root (make-element :padding 2)))
         (flow (append-child parent
                 (make-element :width (fixed 20) :height (fixed 10)))))
    (append-child parent
      (make-element :position :fixed :offset-x 200
                    :offset-y 200
                    :width (fixed 20) :height (fixed 20)))
    (let ((following (append-child root (make-element :height (fixed 10)))))
      (solve root 300 300)
      (assert (= 2 (box-y (element-box flow))))
      (assert (= 14 (box-height (element-box parent))))
      (assert (= 14 (box-y (element-box following))))
      ;; An explicit automatic container reserves space for manual contents.
      (setf (element-height parent) (fixed 50))
      (solve root 300 300)
      (assert (= 50 (box-y (element-box following)))))))

(defun test-absolute-scroll-and-parent ()
  (let* ((root (make-element :padding 10))
         (parent (append-child root
                   (make-element :width (fixed 80) :height (fixed 60)
                                 :scroll-p t :scroll-y 20)))
         (flow (append-child parent (make-element :width (fixed 30)
                                                  :height (fixed 200))))
         (relative (append-child parent
                     (make-element :position :absolute :offset-y 30
                                   :width (fixed 20) :height (fixed 20))))
         (manual (append-child parent
                   (make-element :position :fixed :offset-x 30
                                 :offset-y 35
                                 :width (fixed 20)
                                 :height (fixed 20)))))
    (solve root 200 200)
    (assert (= -10 (box-y (element-box flow))))
    (assert (= 20 (box-y (element-box relative))))
    (assert (= 30 (box-x (element-box manual))))
    (assert (= 35 (box-y (element-box manual))))
    (setf (element-scroll-y parent) 999)
    (solve root 200 200)
    (assert (= 140 (element-scroll-y parent)))
    (assert (= -100 (box-y (element-box relative))))
    (assert (= 35 (box-y (element-box manual))))))

(defun test-positioned-widget-events ()
  (let ((context (make-test-context)) (x 20) (activated nil))
    (flet ((draw ()
             (setf activated
                   (button "Manual"
                     :id :manual :position :fixed :offset-x x
                     :offset-y 10
                     :width (fixed 20) :height (fixed 5)))))
      (with-frame (context 100 60) (draw))
      (with-frame (context 100 60
                   :events (list (event-make :kind :press :button :primary
                                             :x 22 :y 12))) (draw))
      (assert (not activated))
      (with-frame (context 100 60
                   :events (list (event-make :kind :release :button :primary
                                             :x 22 :y 12))) (draw))
      (assert activated)
      (setf x 60)
      (with-frame (context 100 60) (draw))
      (let ((*context* context))
        (assert (= 60 (box-x
                        (element-box (gethash (widget-id :manual)
                                              (context-ids context)))))))
      (with-frame (context 100 60)
        (column (:id :scroll :scroll-p t :height (fixed 10))
          (assert (equal '(0 0)
                         (multiple-value-list (parent-scroll-position))))
          (label "Tall" :height (fixed 40))))
      (let ((*context* context)) (scroll-to :scroll 0 5))
      (with-frame (context 100 60)
        (column (:id :scroll :scroll-p t :height (fixed 10))
          (assert (equal '(0 5)
                         (multiple-value-list (parent-scroll-position))))
          (label "Tall" :height (fixed 40)))))))

(fn test-container-identities ()
  "Keep child IDs local to keyed and anonymous container instances."
  (let ((context (make-test-context))
        (saved nil)
        (current nil))
    (labels ((draw (keys)
               (setf current nil)
               (table ()
                 (dolist (key keys)
                   (table-row (:id key)
                     (table-cell ()
                       (multiple-value-bind (value changed id)
                           (button "Value" :id :value)
                         (declare (ignore value changed))
                         (assert (equal id (widget-id :value)))
                         (push (cons key id) current))))))))
      (with-frame (context 80 30) (draw '(1 2)))
      (setf saved current)
      (with-frame (context 80 30) (draw '(2 1)))
      (dolist (entry saved)
        (assert (equal (cdr entry) (cdr (assoc (car entry) current)))))
      (assert (not (equal (cdar current) (cdadr current))))
      (with-frame (context 80 30)
        (dotimes (i 2)
          (with-key i
            (panel ()
              (row (:id :row)
                (column ()
                  (button "Anonymous"))))))))
    (assert
     (handler-case
         (progn
           (with-frame (context 80 30)
             (dotimes (i 2)
               (button "Duplicate" :id :same)))
           nil)
       (configuration-error () t))))
  (values))

(defun test-space-distribution-bounds ()
  "Level mixed sizes through bounds without changing declaration order."
  (let* ((root (make-element :direction :row))
         (a (append-child root (make-element :width (grow 0 10))))
         (b (append-child root (make-element :width (grow 5 20))))
         (c (append-child root (make-element :width (grow 10)))))
    (solve root 36 10)
    (assert (equal '(10 13 13)
                   (map 'list (lambda (node) (box-width (element-box node)))
                        (element-children root))))
    (solve root 100 10)
    (assert (equal '(10 20 70)
                   (map 'list (lambda (node) (box-width (element-box node)))
                        (element-children root))))
    (assert (equalp (vector a b c) (element-children root))))
  (let ((root (make-element :direction :row)))
    (loop for width in '(30 20 10) for minimum in '(0 12 8) do
      (append-child root
        (make-element :width (fit minimum) :content width
          :measure (lambda (content available)
                     (declare (ignore available)) (values content 1)))))
    (solve root 30 10)
    (assert (equal '(9 12 9)
                   (map 'list (lambda (node) (box-width (element-box node)))
                        (element-children root))))
    (solve root 10 10)
    (assert (equal '(0 12 8)
                   (map 'list (lambda (node) (box-width (element-box node)))
                        (element-children root))))))

(defun test-lazy-child-storage ()
  "Appending children isolates empty leaves and preserves a supplied vector."
  (let* ((first (make-element))
         (second (make-element))
         (parent (make-element :children (vector first))))
    (assert (eq second (append-child parent second)))
    (assert (equalp (vector first second) (element-children parent)))
    (append-child first (make-element))
    (assert (= 1 (length (element-children first))))
    (assert (zerop (length (element-children second))))))

(defun test-uncached-renderer-key ()
  "Uncached drawing evaluates the body once without constructing a cache key."
  (let ((draws 0))
    (renderer-call-with-cache
     (renderer-make) (lambda () (error "Uncached renderer evaluated key"))
     (lambda () (incf draws)))
    (assert (= draws 1))))

(defun test-repeated-identity-hashes ()
  "Repeated keys retain identity across order changes without ECL hash pileups."
  (let ((context (make-test-context))
        (ids nil)
        (hashes (make-hash-table)))
    (labels ((draw (keys)
               (setf ids nil)
               (dolist (key keys)
                 (push (cons key (nth-value 2 (button "Repeated" :id key)))
                       ids))))
      (let ((keys (loop :for i :below 128 :collect i)))
        (with-frame (context 80 30) (draw keys))
        (let ((saved ids))
          (with-frame (context 80 30) (draw (reverse keys)))
          (dolist (entry saved)
            (assert (equal (cdr entry) (cdr (assoc (car entry) ids)))))))
      (dolist (entry ids) (setf (gethash (sxhash (cdr entry)) hashes) t))
      ;; This is an ECL-specific performance regression, not a CL hash promise.
      #+ecl (assert (> (hash-table-count hashes) 64)))))

(defun test-defaults-cache-isolation ()
  "Dynamic providers stay live and returned defaults cannot mutate shared state."
  (let ((context (make-test-context))
        (defaults (list :palette (list :foreground "#112233")))
        (calls 0))
    (register-toolkit :test-defaults-cache :parent lui.toolkit:qt
      :defaults (lambda () (incf calls) defaults))
    (with-frame (context 80 30)
      (with-toolkit (:test-defaults-cache)
        (label "Before")
        (setf (getf (getf defaults :palette) :foreground) "#445566")
        (label "After")
        (multiple-value-bind (options palette) (toolkit-defaults)
          (setf (getf options :foreground) "#badbad"
                (getf palette :border) "#badbad"))
        (multiple-value-bind (options palette) (toolkit-defaults)
          (assert (equal "#445566" (getf options :foreground)))
          (assert (not (equal "#badbad" (getf palette :border)))))))
    (assert (>= calls 4))
    (let ((children (element-children (context-root context))))
      (assert (equal "#112233" (widget-foreground
                                (element-content (aref children 0)))))
      (assert (equal "#445566" (widget-foreground
                                (element-content (aref children 1))))))))

(defun test-default-scroll-panel-id ()
  "Keep a scrolling panel's state when a sibling appears before it."
  (let ((context (make-test-context)))
    (flet ((frame (sibling &optional events)
             (with-frame (context 40 20 :events events)
               (when sibling (spacer :height (fixed 1)))
               (panel (:scroll-p t :width (fixed 30) :height (fixed 8))
                 (label "Tall content" :height (fixed 24))))))
      (let* ((first (aref (element-children (frame nil)) 0))
             (id (element-id first))
             (wheel (event-make :kind :scroll :scroll-mode :immediate
                                :x 1 :y 2 :value 5))
             (second (aref (element-children (frame t (list wheel))) 1))
             (third (aref (element-children (frame t)) 1)))
        (assert id)
        (assert (equal id (element-id second)))
        (assert (equal id (element-id third)))
        (assert (= 5 (element-scroll-y third))))))
  (values))

(defun run-tests ()
  (test-toolkit-identities)
  (test-default-scroll-panel-id)
  (test-container-identities)
  (test-space-distribution-bounds)
  (test-lazy-child-storage)
  (test-uncached-renderer-key)
  (test-repeated-identity-hashes)
  (test-defaults-cache-isolation)
  (test-conditions)
  (test-side-effect-values)
  (test-absolute-placement)
  (test-positioned-fit-container)
  (test-absolute-scroll-and-parent)
  (test-positioned-widget-events)
  (test-call-with-scopes)
  (test-input-unwind)
  (test-frame-memo)
  (let ((checks 0))
    (flet ((check (value)
             (incf checks)
             (assert value () "Check ~D failed." checks)))
      (check (typep (make-hash-table) 'object-id))
      (check (typep (make-element) 'object-id))
      (check (equal '(7 t (1 "two" :three))
                    (typed-bindings 3 4 1 "two" :three)))
      (check (= (typed-example 2) 3))
      (check (= (typed-aux 2) 3))
      (check (equal '(5 nil nil) (typed-bindings 3)))
      (check (equal '(7 t (a b)) (typed-bindings 3 4 'a 'b)))
      (check (equal '(nil nil) (supplied-option)))
      (check (equal '(nil t) (supplied-option nil)))
      (check (equal '(nil nil) (supplied-key)))
      (check (equal '(nil t) (supplied-key :paint nil)))
      (check (stringp (documentation 'typed-example 'function)))
      (let ((%*default-backend-function* (constantly :test-terminal))
            (*backend* nil))
        (check (eq :test-terminal (run #'identity)))
        (let ((*backend* :test-x11))
          (check (eq :test-x11 (run #'identity)))
          (check (eq :test-terminal (run #'identity :backend :test-terminal)))))
      (check (handler-case
                 (progn (macroexpand-1 '(table-cell (:column-gap 1))) nil)
               (error () t)))
      (let ((context (make-test-context))
            (options (list :width (grow) :column-gap 1))
            (calls 0))
        (flet ((draw ()
                 (table (:options (progn (incf calls) options) :column-gap 2)
                   (table-row (:id :header)
                     (table-cell (:column-span 2)
                       (label "Header")))
                   (table-row ()
                     (label "A")
                     (table-cell ()
                       (%lui.tests.support::draw-button "Edit" (list :id
                                                                :edit))))
                   (table-row () (label "First") (label "B"))
                   (table-row () (label "C")))))
          (dolist (width '(32 12))
            (setf calls 0)
            (with-frame (context width 12) (draw))
            (check (= calls 1))
            (check (equal (cdr options)
                          (list (getf options :width) :column-gap 1)))
            (let* ((table (aref (element-children (context-root context)) 0))
                   (rows (element-children table)))
              (check (eq :header (widget-key (element-id (aref rows 0)))))
              (flet ((cell-box (row col)
                       (element-box (aref (element-children (aref rows row))
                          col))))
                (check (= width (box-width (cell-box 0 0))))
                (check (< (abs (- (box-x (cell-box 1 1))
                                  (box-width (cell-box 1 0)) 2))
                          0.000001d0))
                (check (= (box-x (cell-box 1 1)) (box-x (cell-box 2 1))))
                (check (= (box-width (cell-box 1 0)) (box-width (cell-box 3
                          0))))
                (check (= width (+ (box-x (cell-box 1 1))
                                   (box-width (cell-box 1 1))))))
              (check (visible-text-p context "Header"))))))
      ;; Growth redistributes space after a maximum is reached.
      (let* ((root (make-element :direction :row :padding 2 :gap 2))
             (a (append-child root (make-element :width (fixed 10))))
             (b (append-child root (make-element :width (grow 0 20))))
             (c (append-child root (make-element :width (grow)))))
        (solve root 100 20)
        (check (= (box-width (element-box a)) 10))
        (check (= (box-width (element-box b)) 20))
        (check (= (box-width (element-box c)) 62))
        (check (= (box-x (element-box c)) 36)))
      ;; Percentage basis excludes padding and inter-child gaps.
      (let* ((root (make-element :direction :row :padding 5 :gap 10))
             (a (append-child root (make-element :width (percent 0.5))))
             (b (append-child root (make-element :width (grow)))))
        (solve root 100 20)
        (check (= (box-width (element-box a)) 40))
        (check (= (box-width (element-box b)) 40)))
      ;; Shrink largest first, but never shrink fixed sizes or violate minima.
      (let* ((root (make-element :direction :row))
             (a (append-child
                 root
                 (make-element :width (fit 8) :content :measured
                               :measure (lambda (content width)
                                          (declare (ignore width))
                                          (assert (eq content :measured))
                                          (values 30 1)))))
             (b (append-child root (make-element :width (fixed 10)))))
        (solve root 20 10)
        (check (= (box-width (element-box a)) 10))
        (solve root 12 10)
        (check (= (box-width (element-box a)) 8))
        (check (= (box-width (element-box b)) 10)))
      (let* ((root (make-element :direction :row :align :end
                                 :cross-align :center))
             (a (append-child root
                              (make-element :width (fixed 10)
                                            :height (fixed 4)))))
        (solve root 40 20)
        (check (= (box-x (element-box a)) 30))
        (check (= (box-y (element-box a)) 8)))
      ;; Clipping reserves fractional padding without clipping the container.
      (let* ((root (make-element :padding 1.5 :clip-p t))
             (child (append-child
                     root (make-element :width (fixed 20) :height (fixed 12)
                                        :position :absolute :offset-x -1
                                        :offset-y -1))))
        (solve root 10 8)
        (check (= (box-width (element-clip root)) 10))
        (check (= (box-x (element-clip child)) 1.5))
        (check (= (box-y (element-clip child)) 1.5))
        (check (= (box-width (element-clip child)) 7))
        (check (= (box-height (element-clip child)) 5)))
      ;; Fractional row heights can sum to slightly more than the viewport.
      (let ((root (make-element :scroll-p t)))
        (dotimes (i 3)
          (append-child root (make-element :height (fixed 0.1d0))))
        (solve root 1 0.3d0)
        (check (zerop (element-scroll-limit-y root)))
        (solve root 1 0.25d0)
        (check (> (element-scroll-limit-y root) 0.049d0)))
      ;; Scrolled children stay inside padding; the last row can reach its end.
      (let* ((root (make-element :padding 2 :scroll-p t :scroll-y 1.5))
             (first (append-child
                     root (make-element :width (fixed 20)
                                        :height (fixed 8)))))
        (append-child root (make-element :height (fixed 8)))
        (solve root 20 10)
        (check (= (box-y (element-box first)) 0.5))
        (check (= (box-y (element-clip first)) 2))
        (check (= (box-height (element-clip first)) 6))
        (check (= (element-scroll-limit-y root) 10))
        (setf (element-scroll-y root) 100
              (element-scroll-x root) 100)
        (solve root 20 10)
        (check (= (element-scroll-y root) 10))
        (check (= (element-scroll-x root) 4))
        (let ((last (aref (element-children root) 1)))
          (check (= (box-y (element-clip last)) 2))
          (check (= (box-height (element-clip last)) 6))))
      ;; Padding has no child hit/cursor region, even behind a scrolled row.
      (let ((context (make-test-context))
            (clicked nil))
        (labels ((draw ()
                   (column (:id :scroll :width (fixed 20) :height
                     (fixed 10)
                                :padding 2 :scroll-p t)
                     (setf clicked
                       (with-toolkit (lui.toolkit:motif)
                         (%lui.tests.support::draw-button "Row" (list
                        :id :row :height (fixed 16))))))))
          (with-frame (context 20 10) (draw))
          (check (eq :default (cursor-at context 3 1)))
          (check (eq :pointer (cursor-at context 3 2)))
          (with-frame
              (context 20 10 :events
                       (list (event-make :kind :scroll :x 3 :y 3 :value 1.5)
                             (event-make :kind :press :x 3 :y 1)
                             (event-make :kind :release :x 3 :y 1)))
            (draw))
          (check (not clicked))
          (check (eq :default (cursor-at context 3 1)))
          (check (eq :default (cursor-at context 3 8)))
          (check (eq :pointer (cursor-at context 3 3)))))
      ;; Wrapped height reaches the parent before vertical positioning.
      (let ((context (make-test-context)))
        (with-frame (context 5 10)
          (column (:width (grow))
            (glass-label "ab cd ef")
            (glass-label "next")))
        (let* ((column (aref (element-children (context-root context)) 0))
               (second (aref (element-children column) 1)))
          (check (= (box-height (element-box column)) 3))
          (check (= (box-y (element-box second)) 2)))
        (check (has-text-p context "ab cd ef")))
      (check (equalp (test-lines (format nil "a~%~%b~%") 3)
                    #("a" "" "b" "")))
      (check (equalp (test-lines "longword ok" 3) #("longword" "ok")))
      ;; Previous-frame hit testing; release requires capture of the same ID.
      (let ((context (make-test-context))
            (clicked nil))
        (with-frame (context 20 5) (with-toolkit (lui.toolkit:glass)
                                     (%lui.tests.support::draw-button "OK"
                                       (list :id :button))))
        (with-frame
            (context 20 5 :events
                     (list (event-make :kind :press :x 1 :y 0)
                           (event-make :kind :release :x 1 :y 0)))
          (setf clicked (with-toolkit (lui.toolkit:glass)
                          (%lui.tests.support::draw-button "OK" (list :id
                                                                 :button)))))
        (check clicked)
        (with-frame (context 20 5)
          (setf clicked (with-toolkit (lui.toolkit:glass)
                          (%lui.tests.support::draw-button "OK" (list :id
                                                                 :button)))))
        (check (not clicked))
        (with-frame
            (context 20 5 :events
                     (list (event-make :kind :press :x 1 :y 0)
                           (event-make :kind :release :x 19 :y 4)))
          (setf clicked (with-toolkit (lui.toolkit:glass)
                          (%lui.tests.support::draw-button "OK" (list :id
                                                                 :button)))))
        (check (not clicked))
        (with-frame
            (context 21 5 :events
                     (list (event-make :kind :press :x 1 :y 0)
                           (event-make :kind :release :x 1 :y 0)))
          (setf clicked (with-toolkit (lui.toolkit:glass)
                          (%lui.tests.support::draw-button "OK" (list :id
                                                                 :button)))))
        (check (not clicked))
        (with-frame
            (context 21 5 :events
                     (list (event-make :kind :tab)
                           (event-make :kind :activate)))
          (setf clicked (with-toolkit (lui.toolkit:glass)
                          (%lui.tests.support::draw-button "OK" (list :id
                                                                 :button)))))
        (check clicked)
        (with-frame (context 21 5))
        (check (null (widget-key (context-focus context))))
        (check (null (widget-key (context-active context))))
        (check (handler-case
                   (progn
                     (with-frame (context 20 5)
                     (with-toolkit (lui.toolkit:glass)
                       (%lui.tests.support::draw-button "A" (list :id
                                                             :same)))
                     (with-toolkit (lui.toolkit:motif)
                       (%lui.tests.support::draw-button "B" (list :id
                                                             :same))))
                     nil)
                 (error () t)))
        ;; Aborted frame must not leave stale geometry or prevent the next frame.
        (check (null (context-root context)))
        (with-frame (context 20 5) (with-toolkit (lui.toolkit:motif)
                                     (%lui.tests.support::draw-button "New"
                                       (list :id :new))))
        (check (visible-text-p context "[ New ]")))

      (check (handler-case (progn (percent 2) nil) (error () t)))
      (check (handler-case (progn (fixed -1) nil) (error () t)))
      (check (handler-case (progn (fit 10 5) nil) (error () t))))
    (format t "~&~D LUI checks passed.~%" checks)
    t))
