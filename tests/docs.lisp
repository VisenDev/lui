(defpackage #:%lui.tests.docs
  (:use #:cl #:lui #:%lui.tests.support)
  (:export #:run-tests))
(in-package #:%lui.tests.docs)

(defun nodes (context predicate)
  (let ((result nil))
    (walk-elements
     (context-root context)
     (lambda (node) (when (funcall predicate node) (push node result))))
    (nreverse result)))

(defun has-label (context text)
  (nodes context
         (lambda (node)
           (let ((widget (element-content node)))
             (and (widget-p widget) (eq (widget-kind widget) :label)
                  (string= text (widget-text widget)))))))

(defun frame (context draw &rest events)
  (with-frame (context 100 40 :events events) (funcall draw)))

(defun node-with-id (context id)
  (first (nodes context (lambda (node) (equal id (widget-key (element-id
                node)))))))

(defun test-live-widgets ()
  (let* ((lui.protocols:*unit* 1) (context (make-test-context))
         (draw (%lui.docs:make-docs)) (other (%lui.docs:make-docs))
         (second (make-test-context)))
    (labels ((widget (id)
               (element-content (node-with-id context id)))
             (activate (id)
               (frame context draw (lui.protocols:event-make :kind :activate :id id))))
      (frame context draw)
      (assert (has-label context "FPS: measuring… · Layout: measuring…"))
      ;; Cadence includes waits; layout time averages only measured work.
      (let ((stats (make-frame-statistics)))
        (setf (context-statistics context) stats)
        (record-frame-statistics stats 2 0)
        (record-frame-statistics stats 5 1)
        (frame context draw)
        (assert (has-label context "1.0 FPS · 3.50 ms/frame (layout)"))
        ;; Once full, the rolling window discards the older samples.
        (setf stats (make-frame-statistics)
              (context-statistics context) stats)
        (record-frame-statistics stats 100 0)
        (dotimes (i 30)
          (record-frame-statistics stats 4 (+ i 2)))
        (frame context draw)
        (assert (has-label context "1.0 FPS · 4.00 ms/frame (layout)")))
      ;; Symbols and details each retain an independent tall viewport.
      (let ((list (element-box (node-with-id context :docs-entries)))
            (detail (element-box (node-with-id context :docs-detail))))
        (assert (> (lui.protocols:box-height list) 20))
        (assert (>= (lui.protocols:box-x detail) (+ (lui.protocols:box-x list) (lui.protocols:box-width list)))))
      (activate '(:docs-guide :positioning))
      (assert (has-label context "Manual positioning"))
      (activate '(:docs-guide :previews))
      (dolist (kind '(:label :button :tab :checkbox :slider :text-field
                     :cell :list-item :gauge :canvas :panel))
        (assert (nodes context
                       (lambda (node)
                         (let ((widget (element-content node)))
                           (and (widget-p widget)
                                (eq kind (widget-kind widget))))))))
      (assert (has-label context "First child"))
      (assert (has-label context "Center"))
      (activate :docs-preview-button)
      (assert (has-label context "Button clicks: 1"))
      (activate :docs-preview-checkbox)
      (assert (null (widget-value (widget :docs-preview-checkbox))))
      (frame context draw (lui.protocols:event-make :kind :change :id :docs-preview-slider
                                      :value 0.8))
      (assert (< (abs (- 0.8 (widget-value (widget :docs-preview-gauge))))
                 0.00001))
      (frame context draw (lui.protocols:event-make :kind :change :id :docs-preview-text
                                      :value "Changed"))
      (assert (equal "Changed" (widget-value (widget :docs-preview-text))))
      (activate '(:docs-preview-tab :two))
      (frame context draw)
      (assert (widget-value (widget '(:docs-preview-tab :two))))
      (activate :docs-preview-cell)
      (frame context draw)
      (assert (widget-value (widget :docs-preview-cell)))
      (activate '(:docs-preview-item :two))
      (frame context draw)
      (assert (widget-value (widget '(:docs-preview-item :two))))
      (activate :docs-preview-panel)
      (assert (has-label context "Panel actions: 1"))
      ;; The same live declarations follow every selected toolkit.
      (dolist (style '(lui.toolkit:glass lui.toolkit:motif lui.toolkit:garnet
        lui.toolkit:macos lui.toolkit:qt))
        (activate :docs-toolkit)
        (frame context draw)
        (assert (eq style (widget-style (widget :docs-preview-checkbox)))))
      (dolist (palette '(:light :dark :ocean :forest :default))
        (activate :docs-palette)
        (frame context draw)
        (assert (has-label context (format nil "Palette: ~A"
                (string-capitalize (symbol-name palette)))))
        (assert (string= "Changed" (widget-value (widget
                  :docs-preview-text)))))
      (frame second other)
      (frame second other (lui.protocols:event-make :kind :activate
                                      :id '(:docs-guide :previews)))
      (assert (has-label second "Button clicks: 0"))
      (assert (string= "Edit this example"
                       (widget-value
                        (element-content
                         (node-with-id second :docs-preview-text))))))))

(defun test-narrow-reference ()
  (let* ((lui.protocols:*unit* 1) (context (make-test-context))
         (draw (%lui.docs:make-docs
                :entries '((:package "lui" :name "BUTTON" :kind :function
                              :signature "(button text &optional options)"
                            :documentation "Return activation.")))))
    (labels ((narrow (&rest events)
               (with-frame (context 60 40 :events events) (funcall draw))))
      (narrow)
      (assert (node-with-id context :docs-search))
      (assert (node-with-id context :docs-detail))
      (narrow (lui.protocols:event-make :kind :activate :id '(:docs-package "lui")))
      (assert (null (node-with-id context :docs-detail)))
      (assert (> (lui.protocols:box-height
                  (element-box (node-with-id context :docs-entries))) 20))
      (narrow (lui.protocols:event-make :kind :activate :id '(:docs-entry 0)))
      (assert (node-with-id context :docs-preview-button))
      (narrow)
      (assert (null (node-with-id context :docs-entries)))
      (assert (node-with-id context :docs-preview-button))
      (narrow (lui.protocols:event-make :kind :activate :id :docs-preview-button))
      (assert (has-label context "Button clicks: 1"))
      (narrow (lui.protocols:event-make :kind :change :id :docs-search :value "button"))
      (assert (node-with-id context :docs-entries))
      (assert (null (node-with-id context :docs-detail))))))

(defun test-symbol-wrapping ()
  (assert (equal (format nil "lui:AVAILABLE-~%BACKENDS")
                 (%lui.docs::wrap-symbol "lui:AVAILABLE-BACKENDS" 18)))
  (assert (equal (format nil "abcdef~%ghij")
                 (%lui.docs::wrap-symbol "abcdefghij" 6)))
  (let* ((lui.protocols:*unit* 8)
         (title "lui:AN-EXCEPTIONALLY-LONG-PUBLIC-SYMBOL-WITHOUT-TRUNCATION")
         (draw (%lui.docs:make-docs
                :entries (list (list :package "lui" :name (subseq title 4)
                                     :kind :function :signature "()"
                                     :documentation "A long entry."))))
         (context
           (make-context
            :measure
            (lambda (widget width)
              (let* ((extra (if (eq (widget-kind widget) :label) 0 24))
                     (lines (test-lines (widget-text widget)
                                        (when width
                                          (/ (max 1 (- width extra)) 8)))))
                (values (+ extra (* 8 (reduce #'max lines :key #'length)))
                        (+ extra (* 16 (length lines))))))))
         (previous nil))
    (dolist (width '(720 1000 520 720))
      (with-frame (context width 600) (funcall draw))
      (when (< width 640)
        (with-frame (context width 600
                             :events (list (lui.protocols:event-make
                                            :kind :activate
                                            :id '(:docs-package nil))))
          (funcall draw)))
      (let* ((row (node-with-id context '(:docs-entry 0)))
             (caption (widget-text (element-content row)))
             (lines (test-lines caption nil)))
        (assert (string= title (remove #\Newline caption)))
        (assert (> (length lines) 1))
        ;; Include both DOM padding and the narrower native text insets.
        (assert (<= (+ 24 (* 8 (reduce #'max lines :key #'length)))
                    (+ 0.001 (lui.protocols:box-width (element-box row)))))
        (assert (>= (lui.protocols:box-height (element-box row))
                    (+ 12 (* 16 (length lines)))))
      (let ((pane (node-with-id context :docs-entries)))
        (when (and previous (= width 1000))
          (assert (> (lui.protocols:box-width (element-box pane)) previous)))
        (setf previous (lui.protocols:box-width (element-box pane))))))))

(defun test-scrolled-selection ()
  (let* ((lui.protocols:*unit* 1) (context (make-test-context))
         (draw (%lui.docs:make-docs
                :entries
                (loop :for i :below 100
                      :collect (list :package "lui" :name (format nil "ROW~D"
                  i)
                                     :kind :function :signature "()"
                                     :documentation "An entry.")))))
    (frame context draw)
    (frame context draw)
    ;; Input order, rather than row order, decides the latest selection.
    (frame context draw
           (lui.protocols:event-make :kind :activate :id '(:docs-entry 7))
           (lui.protocols:event-make :kind :activate :id '(:docs-entry 2)))
    (assert (has-label context "lui:ROW2"))
    (let ((lui.protocols:box (element-box (node-with-id context :docs-entries))))
      ;; A wheel event batched after a click can virtualize its old row away.
      (frame context draw
             (lui.protocols:event-make :kind :activate :id '(:docs-entry 1))
             (lui.protocols:event-make :kind :scroll :x (+ (lui.protocols:box-x lui.protocols:box) 1)
                         :y (+ (lui.protocols:box-y lui.protocols:box) 1) :value 100 :scroll-mode
            :immediate)))
    (assert (null (node-with-id context '(:docs-entry 1))))
    (assert (has-label context "lui:ROW1"))
    (frame context draw (lui.protocols:event-make :kind :move :x 99 :y 39))
    (assert (has-label context "lui:ROW1"))))

(defun test-debugger-guide ()
  (let* ((lui.protocols:*unit* 1) (context (make-test-context))
         (other (make-test-context))
         (draw (%lui.docs:make-docs)) (second (%lui.docs:make-docs)))
    (frame context draw)
    (assert (string= "Show Debugger"
                     (widget-text
                      (element-content (node-with-id context :docs-debug)))))
    (frame context draw
           (lui.protocols:event-make :kind :activate :id '(:docs-guide :debug)))
    (assert (has-label context "Debugger"))
    (assert (node-with-id context :docs-open-debug))
    (assert (not (debugger-enabled-p context)))
    (frame context draw (lui.protocols:event-make :kind :activate :id :docs-open-debug))
    (assert (debugger-enabled-p context))
    (assert (node-with-id context '(:lui.debug :debugger nil)))
    (frame other second)
    (assert (not (debugger-enabled-p other)))
    (frame context draw
           (lui.protocols:event-make :kind :activate :id '(:lui.debug :close nil)))
    (assert (not (debugger-enabled-p context)))
    (frame context draw (lui.protocols:event-make :kind :activate :id :docs-debug))
    (assert (debugger-enabled-p context))
    (frame context draw (lui.protocols:event-make :kind :activate :id :docs-debug))
    (assert (debugger-enabled-p context))))

(defun test-shared-gallery ()
  (let ((lui.protocols:*unit* 1)
        (context (make-test-context))
        (draw (%lui.docs:make-docs)))
    (frame context draw)
    (frame context draw (lui.protocols:event-make :kind :activate :id :docs-demo))
    (frame context draw)
    (assert (has-label context "LUI feature gallery"))
    (dolist (page '(:controls :editing :layout :scroll :styles :menus :seven))
      (frame context draw
             (lui.protocols:event-make :kind :activate :id (list :page page)))
      (frame context draw)
      (assert (node-with-id context (list :body page))))
    (frame context draw (lui.protocols:event-make :kind :activate :id :docs-back))
    (frame context draw)
    (assert (has-label context "Getting started"))))

(defun run-tests ()
  (test-shared-gallery)
  (test-debugger-guide)
  (test-scrolled-selection)
  (test-symbol-wrapping)
  (test-live-widgets)
  (test-narrow-reference)
  (let* ((lui.protocols:*unit* 1)
         (entries
           (loop :for index :below 400
                 :collect
                 (list :package (if (evenp index) "alpha" "beta")
                       :name (format nil "ENTRY~D" index) :kind :function
                       :signature (format nil "(entry~D value)" index)
                       :documentation
                       (if (zerop index)
                           (format nil "~{~A ~}"
                                   (make-list 1000 :initial-element "Long"))
                           (format nil "Documentation ~D" index)))))
         (draw (%lui.docs:make-docs :entries entries))
         (other (%lui.docs:make-docs :entries entries))
         (context (make-test-context))
         (second (make-test-context)))
    (frame context draw)
    (frame second other)
    (assert (has-label context "Getting started"))
    (frame context draw
           (lui.protocols:event-make :kind :activate :id '(:docs-package "alpha")))
    (assert (has-label context "200 API entries"))
    (assert (has-label context "alpha:ENTRY0"))
    (assert (plusp (element-scroll-limit-y
                   (first (nodes context
                                 (lambda (node)
                                (eq :docs-detail (widget-key
                                                   (element-id node)))))))))
    (let ((rows (nodes context
                       (lambda (node)
                    (let ((id (widget-key (element-id node))))
                           (and (consp id) (eq (first id) :docs-entry)))))))
      ;; A large reference declares only a viewport of actual control rows.
      (assert (< 0 (length rows) 20))
      (assert (every (lambda (node) (evenp (second (widget-key
                                                     (element-id node)))))
                     rows)))
    (frame context draw (lui.protocols:event-make :kind :change :id :docs-search
                                    :value "Documentation 198"))
    (assert (has-label context "1 API entries"))
    (assert (has-label context "alpha:ENTRY198"))
    (frame context draw
           (lui.protocols:event-make :kind :change :id :docs-search :value "absent"))
    (assert (has-label context "No matching entries."))
    (frame second other)
    (assert (has-label second "Getting started"))
    (assert (not (has-label second "No matching entries."))))
  (let ((lui.protocols:*unit* 1) (context (make-test-context))
        (draw (%lui.docs:make-docs :entries nil)))
    (frame context draw)
    (frame context draw (lui.protocols:event-make :kind :activate
                                    :id '(:docs-package nil)))
    (assert (has-label context "0 API entries"))
    (assert (has-label context "No matching entries."))
    (assert (has-label context "Choose an API entry from the list.")))
  (format t "Documentation browser tests passed.~%"))
