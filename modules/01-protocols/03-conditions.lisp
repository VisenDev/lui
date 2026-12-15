(in-package #:lui.protocols)

(define-condition lui-error (simple-error)
  ((operation :initarg :operation :initform nil :reader error-operation
              :documentation "Operation that failed, or NIL when unspecified."))
  (:documentation
   "Base class for LUI failures. The inherited SIMPLE-CONDITION format control
and arguments retain the diagnostic message; ERROR-OPERATION identifies the
operation. Catch a more specific subtype when recovery depends on the cause.
Assertion-based diagnostics require :LUI-DEBUG in *FEATURES* before compiling
or source-loading LUI. Normal builds omit assertions; explicit errors and type
checks remain. Use separate compiled caches and rebuild LUI when changing modes."))

(define-condition configuration-error (lui-error)
  ((setting :initarg :setting :reader error-setting
            :documentation "Configuration setting that could not be resolved.")
   (value :initarg :value :initform nil :reader error-value
          :documentation "Requested value for the invalid or missing setting."))
  (:documentation
   "An invalid or unavailable backend, toolkit, palette, control, rendering callback, or widget key.
ERROR-SETTING identifies the setting and ERROR-VALUE contains its requested
value. Configure or load the missing capability before retrying the operation.
For ambiguous widget keys, use the resolved ID returned by the widget.
Invalid measurement callbacks signal operation :MEASURE and setting :WIDTH or :HEIGHT.
Backend updates reject negative dimensions and non-event input. Malformed hexadecimal
colors and invalid resolved sizing policies also signal this condition.
Repeated control declarations signal this condition with operation :DECLARE-WIDGET
and setting :ID. Supply distinct :id keys or WITH-KEY scopes for instances."))

(define-condition backend-error (lui-error)
  ((backend :initarg :backend :reader error-backend
            :documentation "Backend keyword whose platform operation failed."))
  (:documentation
   "A platform operation failed during initialization, input, rendering, or cleanup.
ERROR-BACKEND identifies the platform and ERROR-OPERATION names the failing
operation. X11 rejects invalid input-method counts/statuses and clipboard buffer
metadata before reading foreign memory. Wayland rejects invalid logical/scaled
dimensions with operation :FRAMEBUFFER-SIZE; Cocoa rejects unrepresentable rectangle
coordinates or invalid extents with :RECTANGLE. Win32 rejects invalid Unicode or
pending surrogate state with :CHARACTER-INPUT. The inherited diagnostic includes any
available platform status."))

(define-condition font-error (backend-error)
  ((request :initarg :request :reader error-font-request
            :documentation "Font family/weight request that could not be loaded."))
  (:documentation
   "No usable font was found for ERROR-FONT-REQUEST. Configure a matching font
path or font directory before opening the next graphical window. Native font access
also signals this condition for closed loaders or nonpositive units per em."))

(define-condition frame-state-error (lui-error) ()
  (:documentation
   "An operation requires a completed frame or another unavailable frame state.
ERROR-OPERATION identifies the attempted operation; complete a frame before
retrying an operation that reads its solved layout. Same-context frame reentry
also signals this condition, as do invalid internal editor ranges or positions."))
