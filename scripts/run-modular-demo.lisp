(load "scripts/setup.lisp")
(let* ((demo (uiop:getenv "LUI_MODULAR_DEMO"))
       (interactive (not (equal "1" (uiop:getenv "LUI_SMOKE_TEST")))))
  (unless (member demo '("glfw" "tetris") :test #'equal)
    (error "LUI_MODULAR_DEMO must be glfw or tetris."))
  (asdf:load-system (format nil "lui/~A-demo" demo))
  (let ((package (format nil "%LUI.EXAMPLE.~A-DEMO" (string-upcase demo))))
    (if (equal demo "tetris")
        (uiop:symbol-call package :main :interactive interactive
                          :backend (let ((platform (uiop:getenvp "PLATFORM")))
                                     (when platform (intern (string-upcase platform) :keyword))))
        ;; else
        (uiop:symbol-call package :main :interactive interactive))))
