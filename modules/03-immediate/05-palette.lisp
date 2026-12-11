(in-package #:lui)

(defvar *palette* nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defstruct palette
    "Semantic color overrides. NIL roles inherit the enclosing scope."
    (control-background nil :type (or null string) :read-only t)
    (background nil :type (or null string) :read-only t)
    (foreground nil :type (or null string) :read-only t)
    (accent nil :type (or null string) :read-only t)
    (window-background nil :type (or null string) :read-only t)
    (selection nil :type (or null string) :read-only t)
    (border nil :type (or null string) :read-only t)
    (disabled nil :type (or null string) :read-only t)
    (disabled-accent nil :type (or null string) :read-only t)
    (disabled-surface nil :type (or null string) :read-only t)
    (disabled-bevel-light nil :type (or null string) :read-only t)
    (disabled-bevel-dark nil :type (or null string) :read-only t)
    (outline nil :type (or null string) :read-only t)
    (light nil :type (or null string) :read-only t)
    (shadow nil :type (or null string) :read-only t)
    (bevel-light nil :type (or null string) :read-only t)
    (bevel-dark nil :type (or null string) :read-only t)
    (track nil :type (or null string) :read-only t)
    (cell-background nil :type (or null string) :read-only t)
    (cell-foreground nil :type (or null string) :read-only t)
    (on-accent nil :type (or null string) :read-only t)
    (thumb nil :type (or null string) :read-only t)))

(defmethod make-load-form ((value palette) &optional environment)
  "Preserve immutable palette objects embedded in compiled application code."
  (make-load-form-saving-slots value :environment environment))

;; Preserve non-scalar constant identity when a source file or FASL is reloaded.
(defconstant +palette-default+
  (if (boundp '+palette-default+) (symbol-value '+palette-default+)
      ;; else
      (make-palette))
  "Built-in immutable palette for WITH-PALETTE.")
(defconstant +palette-light+
  (if (boundp '+palette-light+) (symbol-value '+palette-light+)
      ;; else
      (make-palette :control-background "#ffffff" :background "#eeeeee"
                    :foreground "#202124" :accent "#2563eb"
                    :window-background "#e4e7eb" :selection "#dbeafe" :border
                    "#808891"))
  "Built-in immutable palette for WITH-PALETTE.")
(defconstant +palette-dark+
  (if (boundp '+palette-dark+) (symbol-value '+palette-dark+)
      ;; else
      (make-palette :control-background "#424954" :background "#292d35"
                    :foreground "#eeeeee" :accent "#79b8ff"
                    :disabled "#89919d" :disabled-accent "#626c7a"
                    :disabled-surface
                    "#343a44"
                    :disabled-bevel-light "#424954" :disabled-bevel-dark
                    "#242830"
                    :window-background "#1d2026" :selection "#34465e" :border
                    "#78818f"
                    :outline "#aab4c3" :light "#424954" :shadow "#111318"
                    :bevel-light "#505866" :bevel-dark "#171a20" :track
                    "#626c7a"
                    :cell-background "#23272e" :cell-foreground "#eeeeee"
                    :on-accent
                    "#101820"))
  "Built-in immutable palette for WITH-PALETTE.")
(defconstant +palette-ocean+
  (if (boundp '+palette-ocean+) (symbol-value '+palette-ocean+)
      ;; else
      (make-palette :control-background "#f1fbfd" :background "#dceef3"
                    :foreground "#123544" :accent "#087e9a"
                    :window-background "#bfdce5" :selection "#b7e5ef" :border
                    "#4c8696"
                    :cell-background "#f1fbfd" :cell-foreground "#123544"))
  "Built-in immutable palette for WITH-PALETTE.")
(defconstant +palette-forest+
  (if (boundp '+palette-forest+) (symbol-value '+palette-forest+)
      ;; else
      (make-palette :control-background "#f5faf1" :background "#e4ecdf"
                    :foreground "#243b28" :accent "#387348"
                    :window-background "#cbdac4" :selection "#c5dfbd" :border
                    "#6b8762"
                    :cell-background "#f5faf1" :cell-foreground "#243b28"))
  "Built-in immutable palette for WITH-PALETTE.")

(defparameter *named-palettes*
  (list (cons :default +palette-default+)
        (cons :light +palette-light+)
        (cons :dark +palette-dark+)
        (cons :ocean +palette-ocean+)
        (cons :forest +palette-forest+)))

(fn (available-palettes (vector symbol)) ()
  "Return the names accepted by WITH-PALETTE."
  (map '(vector symbol) #'car *named-palettes*))

(defparameter *palette-readers*
  '((:control-background . palette-control-background)
    (:background . palette-background)
    (:foreground . palette-foreground) (:accent . palette-accent)
    (:window-background . palette-window-background)
    (:selection . palette-selection)
    (:border . palette-border) (:disabled . palette-disabled)
    (:disabled-accent . palette-disabled-accent)
    (:disabled-surface . palette-disabled-surface)
    (:disabled-bevel-light . palette-disabled-bevel-light)
    (:disabled-bevel-dark . palette-disabled-bevel-dark)
    (:outline . palette-outline)
    (:light . palette-light) (:shadow . palette-shadow)
    (:bevel-light . palette-bevel-light) (:bevel-dark . palette-bevel-dark)
    (:track . palette-track) (:cell-background . palette-cell-background)
    (:cell-foreground . palette-cell-foreground)
    (:on-accent . palette-on-accent) (:thumb . palette-thumb))
  "Palette roles and their standard structure readers.")

(fn (palette-fields list) ((palette palette))
  "Translate non-NIL palette fields into semantic color overrides."
  (loop :for (role . reader) :in *palette-readers*
        :for color := (funcall reader palette)
        :when color :append (list role color)))

(fn (palette-options list) ((value (or palette symbol list)))
  "Resolve a palette object, built-in name or role plist; NIL roles inherit."
  (etypecase value
    (palette (palette-fields value))
    (list
     (unless (and (handler-case (list-length value) (type-error () nil))
                  (evenp (length value))
                  (loop :for (role color) :on value :by #'cddr
                        :always (and (keywordp role)
                                     (typep color '(or null string)))))
       (error 'configuration-error :operation :palette-options
              :setting :palette :value value
              :format-control "Expected a palette role/color plist."))
     (loop :for (role color) :on value :by #'cddr
           :when color :append (list role color)))
    (symbol
     (let ((entry (assoc value *named-palettes*)))
       (unless entry
         (error 'configuration-error :operation :palette-options
                :setting :palette :value value
                :format-control "Unknown palette ~S."
                :format-arguments (list value)))
       (palette-fields (cdr entry))))))

(fn (scoped-palette list) ((value (or palette symbol)))
  "Resolve a public palette designator over the current scope."
  (check-type value (or palette symbol))
  (append (palette-options value) *palette*))

(fn (call-with-palette (values &rest t))
    ((palette (or palette symbol)) (draw function))
  "Call DRAW with a resolved palette dynamically bound for declarations."
  (let ((*palette* (scoped-palette palette)))
    (funcall draw)))

(defmacro with-palette ((palette) &body body)
  "Draw BODY with a PALETTE instance or built-in name such as :DARK.
NIL roles inherit enclosing colors; the parent scope is restored on exit."
  `(call-with-palette ,palette (lambda () ,@body)))

(fn (%resolve-palette list) ((defaults list))
  "Resolve toolkit palette data beneath the current scoped color overrides."
  (labels ((colors (tail)
             (cond ((null tail) *base-palette*)
                   ((eq (car tail) :palette)
                    (append (palette-options (cadr tail))
                            (colors (cddr tail))))
                   ((member (car tail) '(:foreground :background :accent))
                    (list* (car tail) (cadr tail) (colors (cddr tail))))
                   (t (colors (cddr tail))))))
    (append *palette* (colors defaults))))
