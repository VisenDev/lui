(in-package #:lui.files)

(define-condition file-service-error (lui-error) ()
  (:documentation "An optional file service failed. ERROR-OPERATION identifies the failing operation.
Native file dialogs require lui/files and a platform file-select provider.
Browser uploads and downloads require the explicit ECL/WebAssembly files component."))
