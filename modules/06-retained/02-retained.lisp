(in-package #:lui.retained)

(defstruct (node (:constructor nil) (:copier nil))
  "Shared identity and placement for retained widgets; no public constructor.
Use MAKE-LABEL, MAKE-BUTTON, MAKE-TEXT-FIELD or another widget constructor.
Stored objects keep identity across mutation and sibling reordering.
ID keys allow rebuilding."
  (id nil :type lui.protocols:object-id)
  (context-menu :default :type (or function (member nil :default)))
  (visible-p t :type boolean)
  (width nil :type (or null real lui:units lui:sizing))
  (height nil :type (or null real lui:units lui:sizing))
  (padding nil :type (or null real lui:units))
  (position nil :type (or null keyword))
  (offset-x nil :type (or null real lui:units))
  (offset-y nil :type (or null real lui:units)))

(defstruct (styled-node (:include node) (:constructor nil) (:copier nil))
  "Shared appearance slots for painted retained widgets."
  (foreground nil :type (or null string))
  (background nil :type (or null string))
  (palette nil :type (or null lui:palette symbol))
  (radius nil :type (or null real lui:units))
  (frost nil :type (or null real lui:units))
  (font-size nil :type (or null real lui:units))
  (font-family nil :type (or null keyword))
  (font-weight nil :type (or null keyword))
  (opacity nil :type (or null real))
  (accent nil :type (or null string))
  (painter nil :type (or null function))
  (terminal-label nil :type (or null function))
  (terminal-border nil :type (or null string))
  (accessible-name nil :type (or null string)))

(defstruct (value-node (:include styled-node) (:constructor nil) (:copier nil))
  "Shared value storage and private write-back tracking for retained controls."
  (on-change nil :type (or function symbol))
  (current-value nil :type t)
  (default-value nil :type t)
  (controlled-p nil :type boolean))

(defstruct (container-node (:include node) (:constructor nil) (:copier nil))
  "Shared layout, subtree defaults and local flag overrides."
  (defaults nil :type (or null lui:defaults))
  (align nil :type (or null keyword))
  (cross-align nil :type (or null keyword))
  (local-clip-p :inherit :type (or boolean (member :inherit)))
  (local-scroll-p :inherit :type (or boolean (member :inherit)))
  (local-scrollbar-p :inherit :type (or boolean (member :inherit)))
  (scrollbar-width nil :type (or null real lui:units))
  (accessible-name nil :type (or null string))
  (local-clickable-p :inherit :type (or boolean (member :inherit)))
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (on-activate nil :type (or function symbol))
  (local-interactive-p :inherit :type (or boolean (member :inherit)))
  (local-keyboard-focus-p :inherit :type (or boolean (member :inherit)))
  (local-pointer-focus-p :inherit :type (or boolean (member :inherit)))
  (children (make-array 0 :element-type 'node)
            :type (or node (vector node) list)))

(lui.protocols:fn (visible-p boolean) ((node node))
  "Read NODE's local visibility flag, initially T.
NIL omits the node and its subtree from layout, input, painting and animation.
An ancestor's NIL flag also hides this node without changing its own flag."
  (node-visible-p node))

(lui.protocols:fn ((setf visible-p) boolean) ((visible boolean) (node node))
  "Set NODE's visibility for the next declaration; hidden nodes are not drawn."
  (setf (node-visible-p node) visible))

(lui.protocols:fn (children (or node (vector node) list)) ((node container-node))
  "Read any retained container's single child node, child vector or child list.
Leaf controls have no children; passing one signals a TYPE-ERROR."
  (check-type node container-node)
  (container-node-children node))

(lui.protocols:fn ((setf children) (or node (vector node) list))
    ((children (or node (vector node) list)) (node container-node))
  "Replace a retained container's children for the next declaration.
Use a node, a vector or a list of nodes; #() and NIL clear the children."
  (check-type node container-node)
  (setf (container-node-children node) children))

(defstruct (label
             (:include styled-node)
             (:constructor make-label
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name
                                 ((:disabled-p local-disabled-p) :inherit)))
             (:copier nil))
  "A retained label; see DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (button
             (:include styled-node)
             (:constructor make-button
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-activate
                                 ((:disabled-p local-disabled-p) :inherit)))
             (:copier nil))
  "A retained button; see DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (on-activate nil :type (or function symbol))
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (checkbox
             (:include value-node)
             (:constructor make-checkbox
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-change
                                 (value nil value-supplied-p) default-value
                                 ((:disabled-p local-disabled-p) :inherit)
                                 &aux (current-value value)
                                 (controlled-p value-supplied-p)))
             (:copier nil))
  "A retained checkbox whose VALUE defaults to NIL (unchecked).
See DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (radio
             (:include value-node)
             (:constructor make-radio
                           (choice text &key id (visible-p t) (context-menu :default)
                                   width height padding position offset-x
                                   offset-y foreground background palette radius frost
                                   font-size font-family font-weight opacity accent painter
                                   terminal-label terminal-border accessible-name on-change
                                   (value nil value-supplied-p) default-value
                                   ((:disabled-p local-disabled-p) :inherit)
                                   &aux (current-value value)
                                   (controlled-p value-supplied-p)))
             (:copier nil))
  "A retained radio whose VALUE defaults to NIL (initial selection).
See DRAW for mutation, identity and callback rules."
  (choice nil :type t)
  (text nil :type (or null string))
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (slider
             (:include value-node (current-value 0))
             (:constructor make-slider
                           (&key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x offset-y
                                 foreground background palette radius frost font-size
                                 font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-change
                                 (value 0 value-supplied-p) default-value
                                 ((:disabled-p local-disabled-p) :inherit)
                                 minimum maximum step text
                                 &aux (current-value value)
                                 (controlled-p value-supplied-p)))
             (:copier nil))
  "A retained slider whose VALUE defaults to zero.
See DRAW for mutation, identity and callback rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (minimum nil :type (or null real))
  (maximum nil :type (or null real))
  (step nil :type (or null real))
  (text nil :type (or null string)))

(defstruct (text-field (:include value-node (current-value ""))
                       (:constructor make-text-field
                                     (&key id (visible-p t) (context-menu :default)
                                           width height padding position offset-x offset-y
                                           foreground background palette radius frost font-size
                                           font-family font-weight opacity accent painter
                                           terminal-label terminal-border accessible-name on-change
                                           (value "" value-supplied-p) default-value
                                           ((:disabled-p local-disabled-p) :inherit)
                                           placeholder ((:password-p local-password-p) :inherit)
                                           &aux (current-value value)
                                           (controlled-p value-supplied-p)))
                       (:copier nil))
  "A retained text-field whose VALUE defaults to the empty string.
DRAW updates VALUE automatically before callbacks; see DRAW for ownership rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (placeholder nil :type (or null string))
  (local-password-p :inherit :type (or boolean (member :inherit))))

(defstruct (date-picker
             (:include value-node)
             (:constructor make-date-picker
                           (&key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x offset-y
                                 foreground background palette radius frost font-size
                                 font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-change
                                 (value nil value-supplied-p) default-value
                                 ((:disabled-p local-disabled-p) :inherit)
                                 &aux (current-value value)
                                 (controlled-p value-supplied-p)))
             (:copier nil))
  "A retained date-picker whose VALUE defaults to NIL (no date).
See DRAW for mutation, identity and callback rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (searchable-combobox (:include value-node (current-value ""))
                                (:constructor make-searchable-combobox
                                              (choices &key id (visible-p t) (context-menu :default)
                                                       width height padding position offset-x
                                                       offset-y foreground background palette radius frost
                                                       font-size font-family font-weight opacity accent painter
                                                       terminal-label terminal-border accessible-name on-change
                                                       (value "" value-supplied-p) default-value
                                                       ((:disabled-p local-disabled-p) :inherit)
                                                       placeholder max-results ((:password-p local-password-p) :inherit)
                                                       &aux (current-value value)
                                                       (controlled-p value-supplied-p)))
                                (:copier nil))
  "A retained searchable-combobox whose VALUE defaults to the empty string.
See DRAW for mutation, identity and callback rules."
  (choices nil :type (or null (vector string)))
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (placeholder nil :type (or null string))
  (max-results nil :type (or null integer))
  (local-password-p :inherit :type (or boolean (member :inherit))))

(defstruct (gauge
             (:include styled-node)
             (:constructor make-gauge
                           (fraction &key id (visible-p t) (context-menu :default)
                                     width height padding position offset-x
                                     offset-y foreground background palette radius frost
                                     font-size font-family font-weight opacity accent painter
                                     terminal-label terminal-border accessible-name
                                     ((:disabled-p local-disabled-p) :inherit)))
             (:copier nil))
  "A retained gauge; see DRAW for mutation, identity and callback rules."
  (fraction nil :type (or null real))
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (spinner (:include styled-node) (:copier nil)
             (:constructor make-spinner
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                foreground background palette radius frost font-size font-family font-weight opacity accent painter
                terminal-label terminal-border accessible-name ((:disabled-p local-disabled-p) :inherit))))
  "A retained spinner; see DRAW for mutation, identity and callback rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (spacer (:include node) (:copier nil))
  "A retained spacer; see DRAW for mutation, identity and callback rules.")

(defstruct (hr (:include styled-node) (:copier nil)
             (:constructor make-hr
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                foreground background palette radius frost font-size font-family font-weight opacity accent painter
                terminal-label terminal-border accessible-name ((:disabled-p local-disabled-p) :inherit))))
  "A retained hr; see DRAW for mutation, identity and callback rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (vr (:include styled-node) (:copier nil)
             (:constructor make-vr
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                foreground background palette radius frost font-size font-family font-weight opacity accent painter
                terminal-label terminal-border accessible-name ((:disabled-p local-disabled-p) :inherit))))
  "A retained vr; see DRAW for mutation, identity and callback rules."
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (cell
             (:include styled-node)
             (:constructor make-cell
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-activate
                                 ((:disabled-p local-disabled-p) :inherit) ((:selected-p local-selected-p) :inherit)))
             (:copier nil))
  "A retained cell; see DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (on-activate nil :type (or function symbol))
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (local-selected-p :inherit :type (or boolean (member :inherit))))

(defstruct (list-item
             (:include styled-node)
             (:constructor make-list-item
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-activate
                                 ((:disabled-p local-disabled-p) :inherit) ((:selected-p local-selected-p) :inherit)))
             (:copier nil))
  "A retained list-item; see DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (on-activate nil :type (or function symbol))
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (local-selected-p :inherit :type (or boolean (member :inherit))))

(defstruct (tab
             (:include styled-node)
             (:constructor make-tab
                           (text &key id (visible-p t) (context-menu :default)
                                 width height padding position offset-x
                                 offset-y foreground background palette radius frost
                                 font-size font-family font-weight opacity accent painter
                                 terminal-label terminal-border accessible-name on-activate
                                 ((:disabled-p local-disabled-p) :inherit) ((:selected-p local-selected-p) :inherit)))
             (:copier nil))
  "A retained tab; see DRAW for mutation, identity and callback rules."
  (text nil :type (or null string))
  (on-activate nil :type (or function symbol))
  (local-disabled-p :inherit :type (or boolean (member :inherit)))
  (local-selected-p :inherit :type (or boolean (member :inherit))))

(defstruct (canvas
             (:include styled-node)
             (:constructor make-canvas
                           (commands &key id (visible-p t) (context-menu :default)
                                     width height padding position offset-x
                                     offset-y foreground background palette radius frost
                                     font-size font-family font-weight opacity accent painter
                                     terminal-label terminal-border accessible-name
                                     ((:disabled-p local-disabled-p) :inherit)))
             (:copier nil))
  "A retained canvas; see DRAW for mutation, identity and callback rules."
  (commands nil :type list)
  (local-disabled-p :inherit :type (or boolean (member :inherit))))

(defstruct (row (:include container-node) (:copier nil)
             (:constructor make-row
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit)
                gap)))
  "A retained row container with a single child node or a CHILDREN vector.
Edit children with (SETF ROW-CHILDREN); see DRAW for identity rules."
  (gap nil :type (or null real lui:units)))

(defstruct (column (:include container-node) (:copier nil)
             (:constructor make-column
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit)
                gap)))
  "A retained column container with a single child node or a CHILDREN vector.
Edit children with (SETF COLUMN-CHILDREN); see DRAW for identity rules."
  (gap nil :type (or null real lui:units)))

(defstruct (panel (:include container-node) (:copier nil)
             (:constructor make-panel
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit)
                gap direction foreground background
                palette radius frost font-size font-family font-weight opacity accent painter terminal-label
                terminal-border)))
  "A retained panel container with a single child node or a CHILDREN vector.
Edit children with (SETF PANEL-CHILDREN); see DRAW for identity rules."
  (foreground nil :type (or null string))
  (background nil :type (or null string))
  (palette nil :type (or null lui:palette symbol))
  (radius nil :type (or null real lui:units))
  (frost nil :type (or null real lui:units))
  (font-size nil :type (or null real lui:units))
  (font-family nil :type (or null keyword))
  (font-weight nil :type (or null keyword))
  (opacity nil :type (or null real))
  (accent nil :type (or null string))
  (painter nil :type (or null function))
  (terminal-label nil :type (or null function))
  (terminal-border nil :type (or null string))
  (gap nil :type (or null real lui:units))
  (direction nil :type (or null keyword)))

(defstruct (table (:include container-node) (:copier nil)
             (:constructor make-table
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit)
                gap column-gap)))
  "A retained table container with a single child node or a CHILDREN vector.
Edit children with (SETF TABLE-CHILDREN); see DRAW for identity rules."
  (gap nil :type (or null real lui:units))
  (column-gap nil :type (or null real lui:units)))

(defstruct (table-row (:include container-node) (:copier nil)
             (:constructor make-table-row
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit))))
  "A retained table-row container with a single child node or a CHILDREN vector.
Edit children with (SETF TABLE-ROW-CHILDREN); see DRAW for identity rules.")

(defstruct (table-cell (:include container-node) (:copier nil)
             (:constructor make-table-cell
               (&key id (visible-p t) (context-menu :default) width height padding position offset-x offset-y
                defaults align cross-align scrollbar-width accessible-name on-activate children
                ((:clip-p local-clip-p) :inherit)
                ((:scroll-p local-scroll-p) :inherit)
                ((:scrollbar-p local-scrollbar-p) :inherit)
                ((:clickable-p local-clickable-p) :inherit)
                ((:disabled-p local-disabled-p) :inherit)
                ((:interactive-p local-interactive-p) :inherit)
                ((:keyboard-focus-p local-keyboard-focus-p) :inherit)
                ((:pointer-focus-p local-pointer-focus-p) :inherit)
                gap column-span)))
  "A retained table-cell container with a single child node or a CHILDREN vector.
Edit children with (SETF TABLE-CELL-CHILDREN); see DRAW for identity rules."
  (gap nil :type (or null real lui:units))
  (column-span nil :type (or null integer)))

(lui.protocols:fn (defaults (or null lui:defaults)) ((node container-node))
  "Read the subtree defaults applied while drawing NODE's children."
  (container-node-defaults node))

(lui.protocols:fn ((setf defaults) (or null lui:defaults))
    ((settings (or null lui:defaults)) (node container-node))
  "Replace descendant defaults for the next draw. NIL removes the local scope."
  (setf (container-node-defaults node) settings))

(defvar *renderers* (make-hash-table :test #'eq))
(defvar *ancestors* nil)
(defvar *callbacks* nil)

(lui.protocols:fn (set-current-value t) ((node value-node) (value t))
  "Record an explicit application assignment, including NIL and equal values."
  (setf (value-node-controlled-p node) t
        (value-node-current-value node) value))

(lui.protocols:fn (use-owned-value (values)) ((node value-node))
  "Return NODE to scoped LUI-owned state for subsequent draws.
Keep its mirrored value until the next DRAW. DEFAULT-VALUE only initializes
new scoped state; this operation does not reset existing state."
  (setf (value-node-controlled-p node) nil)
  (values))

(lui.protocols:fn (checkbox-value t) ((node checkbox))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf checkbox-value) t) ((value t) (node checkbox))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(lui.protocols:fn (radio-value t) ((node radio))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf radio-value) t) ((value t) (node radio))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(lui.protocols:fn (slider-value t) ((node slider))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf slider-value) t) ((value t) (node slider))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(lui.protocols:fn (text-field-value t) ((node text-field))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf text-field-value) t) ((value t) (node text-field))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(lui.protocols:fn (date-picker-value t) ((node date-picker))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf date-picker-value) t) ((value t) (node date-picker))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(lui.protocols:fn (searchable-combobox-value t) ((node searchable-combobox))
  "Read the current value; SETF supplies an application value."
  (value-node-current-value node))

(lui.protocols:fn ((setf searchable-combobox-value) t) ((value t) (node searchable-combobox))
  "Supply VALUE on later draws; USE-OWNED-VALUE restores automatic state."
  (set-current-value node value))

(defstruct sibling-scope
  (seen (make-hash-table :test #'equal) :type hash-table)
  (children nil :type (or null sibling-scope)))

(defvar *sibling-scope*)

(lui.protocols:fn (invalid-tree (values)) ((value t) (message string))
  "Signal a configuration error for an invalid retained declaration."
  (error 'lui.protocols:configuration-error :operation :retained-draw :setting :tree :value value :format-control "~A"
         :format-arguments (list message)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *option-groups*
    '((placement id width height padding position offset-x offset-y)
      (appearance foreground background palette radius frost font-size
       font-family font-weight opacity accent painter terminal-label
       terminal-border accessible-name)
      (container align cross-align clip-p scroll-p scrollbar-p scrollbar-width
       clickable-p disabled-p accessible-name
       interactive-p keyboard-focus-p pointer-focus-p)
      (value default-value))
    "Shared slot sets used by retained renderer adapters."))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *flags*
    '(clip-p scroll-p scrollbar-p clickable-p disabled-p interactive-p
      keyboard-focus-p pointer-focus-p password-p selected-p)
    "Flags with distinct inherited and explicitly false states."))

(defmacro define-flags (name &rest flags)
  "Expose boolean predicates while keeping omission visible to the draw adapter."
  `(progn
     ,@(loop :for flag :in flags
             :for reader := (intern (format nil "~A-~A" name flag))
             :for local := (intern (format nil "~A-LOCAL-~A" name flag))
             :for fallback := (or (member flag '(scrollbar-p keyboard-focus-p))
                                  (and (eq name 'table-cell) (eq flag 'clip-p)))
             :append
             `((lui.protocols:fn (,reader boolean) ((node ,name))
                 "Read the local flag or its ordinary fallback outside inherited scopes."
                 (let ((value (,local node)))
                   (if (eq value :inherit) ,(and fallback t) value)))
               (lui.protocols:fn ((setf ,reader) boolean) ((value boolean) (node ,name))
                 "Override inherited settings, including with explicit NIL."
                 (setf (,local node) value))))))

(defmacro collect-options (node prefix groups &rest names)
  "Forward local overrides, leaving omitted flags to the immediate scope."
  `(let ((options (list :context-menu (node-context-menu ,node))))
     ,@(loop :for name :in (append (loop :for group :in groups
                                         :append (cdr (assoc group *option-groups*)))
                                   names)
             :for flag := (member name *flags*)
             :for reader := (intern (format nil "~A-~A~A" prefix (if flag "LOCAL-" "") name))
             :for key := (intern (symbol-name name) :keyword)
             :collect
             `(let ((value (,reader ,node)))
                (when ,(if flag '(not (eq value :inherit)) 'value)
                  (setf options (list* ,key value options)))))
     options))

(lui.protocols:fn (required-argument t) ((value t) (node node))
  "Reject omitted positional control data before calling the immediate API."
  (unless value
    (invalid-tree node "Missing required control data slot."))
  value)

(lui.protocols:fn (invoke-callback (values)) ((callback (or function symbol)) (arguments list))
  "Resolve a symbol at dispatch time so redefinitions affect existing nodes."
  (apply (if (symbolp callback) (symbol-function callback) callback) arguments)
  (values))

(lui.protocols:fn (value-options list) ((node value-node) (options list))
  "Supply the mirrored value only when the application owns this node."
  (if (value-node-controlled-p node)
      (list* :value (value-node-current-value node) options)
      ;; else
      options))

(lui.protocols:fn (sync-value (values)) ((node value-node) (value t))
  "Publish current control output before any queued callbacks are invoked."
  (setf (value-node-current-value node) value)
  (values))

(defmacro define-leaf (name arguments event groups &rest options)
  "Register an adapter for a concrete leaf structure and its own slots."
  `(progn
     (define-flags ,name ,@(intersection options *flags*))
     (setf (gethash ',name *renderers*)
           (lambda (node)
             (declare (type ,name node))
             (multiple-value-bind (value changed)
                 (,(intern (symbol-name name) :lui)
                   ,@(mapcar (lambda (slot)
                               (let ((reader (intern (format nil "~A-~A" name slot))))
                                 (if (member slot '(choice commands))
                                     `(,reader node)
                                     ;; else
                                     `(required-argument (,reader node) node))))
                             arguments)
                   :options ,(if (member 'value groups)
                                 `(value-options node (collect-options node ,name ,groups ,@options))
                                 ;; else
                                 `(collect-options node ,name ,groups ,@options)))
               (declare (ignorable value changed))
               ,@(when (member 'value groups) '((sync-value node value)))
               ,(when event
                  `(let ((callback
                          (,(intern (format nil "~A-~A" name event)) node)))
                     (when (and callback ,(if (eq event 'on-change)
                                              'changed 'value))
                       (push (lambda ()
                               (invoke-callback
                                callback ,(when (eq event 'on-change)
                                            '(list value))))
                             *callbacks*)))))))))

(defmacro define-container (name groups &rest options)
  "Register an adapter for a container and its child node, vector or list."
  `(progn
     (define-flags ,name ,@(intersection (cdr (assoc 'container *option-groups*)) *flags*))
     (setf (gethash ',name *renderers*)
           (lambda (node)
             (declare (type ,name node))
             (let ((callback (container-node-on-activate node)))
               (when (,(intern (symbol-name name) :lui)
                       (:options (append
                                  (when callback (list :clickable-p t))
                                  (collect-options node ,name ,groups ,@options)))
                       (lui:with-defaults (defaults node)
                         (draw-children (children node))))
                 (when callback
                   (push (lambda () (invoke-callback callback nil)) *callbacks*))))))))

(lui.protocols:fn (draw-node (values)) ((node node))
  "Validate identity and ancestry, then declare one retained node."
  (let* ((seen (sibling-scope-seen *sibling-scope*))
         (renderer (gethash (type-of node) *renderers*))
         (key (or (node-id node) node))
         (namespace (if (node-id node) :explicit :object))
         (previous (gethash key seen)))
    (unless renderer (invalid-tree node "Unknown retained control kind."))
    (when (member node *ancestors* :test #'eq)
      (invalid-tree node "Container children must not contain an ancestor."))
    ;; An explicit key may itself be an unkeyed sibling's node object.
    ;; Track both namespaces without allocating a tagged key per declaration.
    (when (or (eq previous namespace) (eq previous :both))
      (invalid-tree node "Duplicate sibling identity."))
    (setf (gethash key seen) (if previous :both namespace))
    ;; Keep sibling identity validation, but do not declare hidden subtrees.
    (unless (node-visible-p node)
      (return-from draw-node (values)))
    (let ((*ancestors* (cons node *ancestors*)))
      (if (node-id node)
          ;; Explicit IDs already inherit their parent's identity in core.
          (funcall renderer node)
          ;; else
          (lui:call-with-key node (lambda () (funcall renderer node))))))
  (values))

(lui.protocols:fn (check-child-list (values)) ((children (or node (vector node) list)))
  "Reject dotted or circular child lists before traversing or declaring nodes."
  #+lui-debug (assert (or (not (listp children))
              (handler-case (list-length children) (type-error () nil))) ()
          'lui.protocols:configuration-error :operation :retained-draw :setting :children :value children
          :format-control "Retained children must be a finite proper list, a node, or a node vector.")
  (values))

(lui.protocols:fn (draw-children (values)) ((children (or node (vector node) list)))
  "Reuse a sibling identity table at each depth within the current DRAW."
  #+lui-debug (check-child-list children)
  (when (or (node-p children) (plusp (length children)))
    (let ((*sibling-scope*
           (or (sibling-scope-children *sibling-scope*)
               (setf (sibling-scope-children *sibling-scope*)
                     (make-sibling-scope)))))
      (clrhash (sibling-scope-seen *sibling-scope*))
      (etypecase children
        (node (draw-node children))
        (vector (loop :for node :across children :do (draw-node node)))
        (list (loop :for node :in children :do (draw-node node))))))
  (values))

(define-leaf label (text) nil (placement appearance) disabled-p)
(define-leaf button (text) on-activate (placement appearance) disabled-p)
(define-leaf checkbox (text) on-change (placement appearance value)
             disabled-p)
(define-leaf radio (choice text) on-change (placement appearance value)
             disabled-p)
(define-leaf slider () on-change (placement appearance value)
             disabled-p minimum maximum step text)
(define-leaf text-field () on-change (placement appearance value)
             disabled-p placeholder password-p)
(define-leaf date-picker () on-change (placement appearance value) disabled-p)
(define-leaf searchable-combobox (choices) on-change (placement appearance value)
             disabled-p placeholder max-results password-p)
(define-leaf gauge (fraction) nil (placement appearance) disabled-p)
(define-leaf spinner () nil (placement appearance) disabled-p)
(define-leaf spacer () nil (placement))
(define-leaf hr () nil (placement appearance) disabled-p)
(define-leaf vr () nil (placement appearance) disabled-p)
(define-leaf cell (text) on-activate (placement appearance)
             disabled-p selected-p)
(define-leaf list-item (text) on-activate (placement appearance)
             disabled-p selected-p)
(define-leaf tab (text) on-activate (placement appearance)
             disabled-p selected-p)
(define-leaf canvas (commands) nil (placement appearance) disabled-p)
(define-container row (placement container) gap)
(define-container column (placement container) gap)
(define-container panel (placement container appearance) gap direction)
(define-container table (placement container) gap column-gap)
(define-container table-row (placement container))
(define-container table-cell (placement container) gap column-span)

(lui.protocols:fn (draw (values)) ((tree (or node (vector node) list)) &key ((id lui.protocols:object-id) :retained))
  "Declare a retained node, typed node vector or list inside the current frame.
Create data with MAKE-LABEL, MAKE-BUTTON, MAKE-COLUMN and other constructors.
Required arguments match the immediate control order; other slots are keywords.
CHILDREN accepts one node, a vector or a finite proper list of nodes; NIL means
no children. Circular/dotted lists signal CONFIGURATION-ERROR with setting :CHILDREN.
All layout containers accept CLICKABLE-P, DISABLED-P and ON-ACTIVATE.
ON-ACTIVATE implies clickability. Interactive descendants take precedence;
activation never bubbles. Disabling a container leaves its children enabled.
Use CHILDREN for any container and VISIBLE-P for any node, with SETF for edits.
VISIBLE-P defaults to T. NIL omits the subtree from the frame, including input
and animation; focus and scoped LUI-owned state are cleaned up as for removal.
The retained objects and their slots remain intact until subsequent edits/draws.
The former list-node format is not supported. A stored node keeps its identity
when reordered within its parent. Supply :ID when reconstructing nodes; explicit
keys must be stable and unique among siblings. Reusing a node twice in one
parent is an error. Containers scope child identities; moving to another parent
starts new LUI state. Removed nodes lose owned state after a completed frame.
Value slots mirror current control values after every declaration, before any
callbacks run, even without ON-CHANGE. Text fields and searchable comboboxes
default to the empty string, sliders to zero, and checkboxes, radio controls,
and date pickers to NIL (unchecked, initial selection, and no date).
Omitting :VALUE uses scoped LUI-owned state, initialized by DEFAULT-VALUE.
Supplying :VALUE or assigning the value slot supplies an application value,
including NIL. USE-OWNED-VALUE explicitly returns to scoped owned state.
Automatic write-back preserves ownership,
including NIL results. A node shared across scopes exposes its last drawn value.
Container :DEFAULTS applies a LUI:DEFAULTS object to descendants at draw time.
Explicit boolean options override inherited settings, including explicit NIL.
SCROLLBAR-P and KEYBOARD-FOCUS-P default to T; other flags default to NIL,
except VISIBLE-P and TABLE-CELL clipping, which default to T.
Other optional slots use NIL to restore their defaults.
Dimensional slots accept UNITS structures, resolved for the active backend.
Callbacks may be functions or symbols, resolved with SYMBOL-FUNCTION when
invoked. On-activate receives no arguments; on-change receives the new value.
Callbacks run in traversal order after successful declaration, before DRAW
returns, and DRAW requests another frame. They may mutate slots or replace
children; changes appear next frame. Traversal failures discard callbacks.
Callback errors stop dispatch without rolling back earlier edits. Use distinct
DRAW :ID values for multiple roots in the same parent scope. DRAW still solves
layout each frame; it does not cache layouts or automatically bind model data."
  #+lui-debug (check-child-list tree)
  (let ((*callbacks* nil)
        (*sibling-scope* (make-sibling-scope)))
    (lui:call-with-key
     id (lambda ()
          (if (node-p tree)
              (draw-node tree)
              ;; else
              (etypecase tree
                (vector (loop :for node :across tree :do (draw-node node)))
                (list (loop :for node :in tree :do (draw-node node)))))))
    (when *callbacks*
      (lui:request-frame)
      (dolist (callback (nreverse *callbacks*)) (funcall callback))))
  (values))

(lui.protocols:fn (build-error (values)) ((form list) (message string))
  "Report a malformed retained declaration during macro expansion."
  (error 'lui.protocols:configuration-error :operation :build :setting :tree
         :value form :format-control "~A: ~S" :format-arguments (list message form)))

(lui.protocols:fn (build-arguments (values list list list)) ((form list))
  "Separate required arguments, keyword pairs and child forms."
  (let ((kind (first form))
        (args (rest form)))
    (when (member kind '(:panel :row :column :table :table-row :table-cell))
      (unless (and args (listp (first args)))
        (build-error form "Expected a container option list"))
      (return-from build-arguments (values nil (first args) (rest args))))
    (let ((count (case kind
                   ((:spinner :hr :vr :text-field :slider :date-picker :spacer) 0)
                   ((:button :label :checkbox :gauge :canvas :tab :cell :list-item :searchable-combobox) 1)
                   (:radio 2)
                   (otherwise (build-error form "Unknown retained widget")))))
      (when (< (length args) count)
        (build-error form "Missing required widget argument"))
      (values (subseq args 0 count) (nthcdr count args) nil))))

(defmacro build (tree)
  "Construct one retained tree with keyword widget names.
Containers take an option list followed by children. Leaves take MAKE-*
arguments directly. For example, (:column () (:label \"Name\") (:text-field)).
Ordinary child expressions return one node. Use :CHILDREN for a computed
collection instead of a body. :BIND names a node lexically throughout BUILD.
Bindings start NIL and are assigned as constructors finish, left to right,
children before parents. Deferred callbacks may refer to later siblings."
  (let ((bindings nil))
    (labels ((expand-node (form)
               (unless (and (consp form) (keywordp (first form)))
                 (return-from expand-node form))
               (multiple-value-bind (required options children) (build-arguments form)
                 (when (oddp (length options))
                   (build-error form "Expected keyword/value pairs"))
                 (let ((constructor (find-symbol (format nil "MAKE-~A" (first form)) :lui.retained))
                       (name nil)
                       (args nil))
                   (loop :for (key value) :on options :by #'cddr
                         :do (case key
                               (:bind
                                (unless (and (symbolp value) (not (constantp value))
                                             (not name) (not (member value bindings)))
                                  (build-error form "Expected a unique variable for :BIND"))
                                (push value bindings)
                                (setf name value))
                               (otherwise
                                (when (and children (eq key :children))
                                  (build-error form "Cannot combine :CHILDREN and a body"))
                                (push key args)
                                (push value args))))
                   (let ((call `(,constructor ,@required ,@(nreverse args)
                                  ,@(when children
                                      `(:children (list ,@(mapcar #'expand-node children)))))))
                     (if name `(setf ,name ,call) call))))))
      (let ((result (expand-node tree)))
        `(let ,bindings ,result)))))
