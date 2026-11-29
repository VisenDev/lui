(in-package #:lui.protocols)

(deftype object-id ()
  "An application-defined identity compared with EQUAL. Any Lisp object is valid;
keep compound IDs stable and do not mutate them after declaration."
  't)

(defvar *event-modifiers* 0)

(defstruct (event (:constructor event-make) (:copier event-copy))
  "Backend-neutral input: a kind, target ID, optional key/value, and coordinates.
BUTTONS is NIL when unknown; otherwise bit 0 means primary and bit 1 secondary,
with zero meaning no buttons held. :CANCEL ends capture without activation.
KEY holds a KEY-* constant; KEY-BACKWARD marks reverse Tab traversal.
DRAGGING-P is resolved from capture and the supplied physical button state.
MODIFIERS records keyboard Shift, Control, Alt and Super/Command in bits 0-3."
  (kind :move :type
        (member :move :press :release :tab :activate :change
                :key :text :scroll :cancel))
  (button :primary :type (member :primary :secondary))
  (clicks 1 :type integer)
  (dragging-p nil :type boolean)
  ;; NIL means unknown; otherwise bit0=primary, bit1=secondary, 0=unpressed.
  (buttons nil :type (or null integer))
  (modifiers *event-modifiers* :type (unsigned-byte 4))
  ;; Precise OS inertia uses :IMMEDIATE; :AUTO keeps plain text contexts direct.
  (scroll-mode :auto :type (member :auto :smooth :immediate))
  (id nil :type object-id)
  value
  (key nil :type (or null key-code))
  (x 0 :type real)
  (y 0 :type real))

(fn (modifier-mask (unsigned-byte 4))
    ((shift boolean) (control boolean) (alt boolean) (super boolean))
  "Encode Shift, Control, Alt and Super/Command as bits 0 through 3."
  (logior (if shift 1 0) (if control 2 0)
          (if alt 4 0) (if super 8 0)))

(fn (modified-character-key (or null key-code))
    ((name string) (modifiers integer))
  "Resolve a printable command key, leaving Control+Alt text (AltGr) alone."
  (when (and (logtest modifiers 14) (/= 6 (logand modifiers 6))
             (= 1 (length name)) (<= 32 (char-code (char name 0)) 126))
    (key-from-char (char-downcase (char name 0)))))

(fn (clipboard-shortcut-key (or null key-code))
    ((name string) (modifiers integer))
  "Resolve native clipboard chords without treating AltGr as a command."
  (when (and (logtest modifiers 10) (not (logtest modifiers 4)))
    (cond ((string-equal name "c") key-copy)
          ((string-equal name "v") key-paste)
          (t nil))))

(fn (event-shortcut-p boolean)
    ((event event) (key key-code) &key ((primary boolean) nil)
     ((shift boolean) nil) ((control boolean) nil) ((alt boolean) nil)
     ((super boolean) nil))
  "Match a key and exact modifiers, ignoring unrelated input events.
PRIMARY accepts either Control or Super/Command. SHIFT must be explicit.
Clipboard semantic keys match C/V; single-character text matches plain keys.
EVENT-MODIFIERS uses bits 0=Shift, 1=Control, 2=Alt, 3=Super/Command."
  (let* ((value (event-value event))
         (actual (case (event-kind event)
                   (:key (case (event-key event)
                           (key-copy key-c)
                           (key-paste key-v)
                           (otherwise (event-key event))))
                   (:text (when (and (stringp value) (= 1 (length value)))
                            (key-from-char
                             (char-downcase (char value 0)))))
                   (otherwise nil)))
         (mask (modifier-mask shift control alt super)))
    (and (eq actual key)
         (if primary
             (not (null (member (event-modifiers event)
                                (list (logior mask 2) (logior mask 8)))))
             ;; else
             (= mask (event-modifiers event))))))

(defvar *backend-names* nil "Names of loaded built-in and application backends.")
(defvar %*default-backend-function* nil "Host-specific default backend selector.")
(defvar *backend* nil "Default backend override; NIL selects an available backend.")

(fn (backend-names (vector symbol)) ()
  "Return the names of loaded backend implementations."
  (coerce *backend-names* '(vector symbol)))

(defgeneric backend-run (name draw &key title width height interactive)
  (:documentation "Run DRAW using a named backend; its method owns the loop and resources."))
(defmethod backend-run (name draw &key title width height interactive)
  (declare (ignore draw title width height interactive))
  (error 'configuration-error
         :setting :backend :value name :operation :backend-run
         :format-control "Backend ~S is not loaded. Available: ~S"
         :format-arguments (list name (backend-names))))

(fn (backend-open t)
    ((draw function) &key ((backend symbol) *backend*) ((title string) "LUI")
     ((width (or null real)) nil) ((height (or null real)) nil)
     ((interactive boolean) t))
  "Choose a backend and invoke its loop without loading UI state."
  (backend-run (or backend
                   (and %*default-backend-function*
                        (funcall %*default-backend-function*))
                   (first *backend-names*))
               draw :title title :width width :height height :interactive interactive))

(fn (horizontal-selection-key key-code)
    ((key key-code) (extend boolean))
  "Map horizontal arrows to selection-extending commands when EXTEND is true."
  (if extend
      (case key
        (key-left key-shift-left)
        (key-right key-shift-right)
        (otherwise key))
      ;; else
      key))

(fn (readline-key (or null key-code))
    ((key string) &key ((control boolean) nil) ((alt boolean) nil)
     ((shift boolean) nil))
  "Translate modified keys to shared editor commands; NIL leaves native handling."
  (let* ((name (string-downcase key))
         (arrow (cond ((member name '("left" "arrowleft") :test #'string=)
                       key-word-left)
                      ((member name '("right" "arrowright") :test #'string=)
                       key-word-right))))

    ;; Handle shared clipboard and word-navigation shortcuts first.
    (cond
      ((and control (string= name "c")) key-copy)
      ((and control shift (string= name "a")) key-select-all)
      ((and (or control alt) arrow)
       (if shift
           (if (eq arrow key-word-left) key-shift-word-left
               key-shift-word-right)
           ;; else
           arrow))

      ;; Control bindings implement readline-style editing and movement.
      (control
       (let ((command (cdr (assoc name
                                  '(("a" . key-home) ("e" . key-end)
                                    ("b" . key-left) ("f" . key-right)
                                    ("p" . key-up) ("n" . key-down)
                                    ("d" . key-delete)
                                    ("h" . key-backspace)
                                    ("k" . key-kill-end)
                                    ("u" . key-kill-start)
                                    ("w" . key-kill-word)
                                    ("y" . key-yank)
                                    ("t" . key-transpose))
                                  :test #'string=))))
         (if shift
             (case command
               (key-home key-shift-home)
               (key-end
                key-shift-end)
               (key-left key-shift-left)
               (key-right
                key-shift-right)
               (otherwise command))

             ;; else
             command)))

      ;; Alt keeps the smaller set of word movement and deletion commands.
      (alt
       (cdr (assoc name '(("b" . key-word-left) ("f" . key-word-right)
                          ("d" . key-kill-word-forward)
                          ("backspace" . key-kill-word))
                   :test #'string=))))))
