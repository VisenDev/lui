(defpackage #:lui.runtime
  (:use #:cl #:%lui.fn)
  (:export #:%*backends*
                #:object-id #:event #:make-event #:copy-event
                #:event-p #:event-kind #:event-x #:event-y
                #:event-id #:event-value #:event-key #:event-button
                #:event-clicks #:event-dragging-p #:event-buttons
                #:event-scroll-mode
                #:event-modifiers #:*event-modifiers* #:modifier-mask
                #:modified-character-key
                #:clipboard-shortcut-key #:event-shortcut-p #:*backend*
                #:%*default-backend-function*
                #:register-backend #:available-backends #:run-backend))
(in-package #:lui.runtime)

(deftype object-id ()
  "An application-defined identity compared with EQUAL. Any Lisp object is valid;
keep compound IDs stable and do not mutate them after declaration."
  't)

(defvar *event-modifiers* 0)

(defstruct event
  "Backend-neutral input: a kind, target ID, optional key/value, and coordinates.
BUTTONS is NIL when unknown; otherwise bit 0 means primary and bit 1 secondary,
with zero meaning no buttons held. :CANCEL ends capture without activation.
KEY holds a LUI.KEY constant; LUI.KEY:BACKWARD marks reverse Tab traversal.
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
  (key nil :type (or null lui.key:key))
  (x 0 :type real)
  (y 0 :type real))

(fn (modifier-mask (unsigned-byte 4))
    ((shift boolean) (control boolean) (alt boolean) (super boolean))
  "Encode Shift, Control, Alt and Super/Command as bits 0 through 3."
  (logior (if shift 1 0) (if control 2 0)
          (if alt 4 0) (if super 8 0)))

(fn (modified-character-key (or null lui.key:key))
    ((name string) (modifiers integer))
  "Resolve a printable command key, leaving Control+Alt text (AltGr) alone."
  (when (and (logtest modifiers 14) (/= 6 (logand modifiers 6))
             (= 1 (length name)) (<= 32 (char-code (char name 0)) 126))
    (lui.key:char->key (char-downcase (char name 0)))))

(fn (clipboard-shortcut-key (or null lui.key:key))
    ((name string) (modifiers integer))
  "Resolve native clipboard chords without treating AltGr as a command."
  (when (and (logtest modifiers 10) (not (logtest modifiers 4)))
    (cond ((string-equal name "c") lui.key:copy)
          ((string-equal name "v") lui.key:paste)
          (t nil))))

(fn (event-shortcut-p boolean)
    ((event event) (key lui.key:key) &key ((primary boolean) nil)
     ((shift boolean) nil) ((control boolean) nil) ((alt boolean) nil)
     ((super boolean) nil))
  "Match a key and exact modifiers, ignoring unrelated input events.
PRIMARY accepts either Control or Super/Command. SHIFT must be explicit.
Clipboard semantic keys match C/V; single-character text matches plain keys.
EVENT-MODIFIERS uses bits 0=Shift, 1=Control, 2=Alt, 3=Super/Command."
  (let* ((value (event-value event))
         (actual (case (event-kind event)
                   (:key (case (event-key event)
                           (lui.key:copy lui.key:c)
                           (lui.key:paste lui.key:v)
                           (otherwise (event-key event))))
                   (:text (when (and (stringp value) (= 1 (length value)))
                            (lui.key:char->key
                             (char-downcase (char value 0)))))
                   (otherwise nil)))
         (mask (modifier-mask shift control alt super)))
    (and (eq actual key)
         (if primary
             (not (null (member (event-modifiers event)
                                (list (logior mask 2) (logior mask 8)))))
             ;; else
             (= mask (event-modifiers event))))))

(defvar %*backends* (make-hash-table :test 'eq))

(defvar %*default-backend-function* nil
  "A thunk that returns default backend when called.")

(defvar *backend* nil "Default backend override; NIL selects an available backend.")

(fn (register-backend function) ((name symbol) (runner function))
  "Install a runner function under NAME; normally called by a backend."
  (setf (gethash name %*backends*) runner))

(fn (available-backends (vector symbol)) ()
  "Return a vector of backend names registered in this Lisp image."
  (let ((results (make-array 1 :element-type 'symbol :initial-element nil
                             :adjustable t :fill-pointer 0)))
    (maphash (lambda (name runner)
               (declare (ignore runner))
               (vector-push-extend name results))
             %*backends*)
    results))

(fn (run-backend t)
    ((draw function) &key ((backend symbol) *backend*) ((title string) "LUI")
     ((width (or null real)) nil) ((height (or null real)) nil)
     ((interactive boolean) t))
  "Invoke a registered runner. The backend owns the loop and DRAW scheduling.
Runners receive DRAW and :TITLE, :WIDTH, :HEIGHT and :INTERACTIVE keywords.
This dispatcher requires neither a UI context nor a particular renderer."
  (let* ((name (or backend
                   (and %*default-backend-function*
                        (funcall %*default-backend-function*))
                   (loop :for backend :across (available-backends)
                         :return backend)))
         (runner (gethash name %*backends*)))
    (unless runner
      (error '%lui.conditions:configuration-error
             :setting :backend :value name
             :operation :run
             :format-control "Backend ~S is not loaded. Available: ~S"
             :format-arguments (list name (available-backends))))
    (funcall runner draw :title title :width width :height height
             :interactive interactive)))
