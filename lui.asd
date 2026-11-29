(in-package #:asdf-user)

(defsystem "lui/protocols"
  :description "Shared input and backend runtime contracts"
  :version "0.1.0"
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "protocols/01-fn")
                             (:file "protocols/02-conditions")
                             (:file "protocols/02-key")
                             (:file "protocols/03-text")
                             (:file "protocols/04-runtime")))))

(defsystem "lui/immediate"
  :description "Portable dependency-free immediate-mode UI core"
  :version "0.1.0"
  :depends-on ("lui/protocols")
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "immediate/04-layout")
                             (:file "immediate/05-frame")
                             (:file "immediate/06-widgets")
                             (:file "immediate/07-palette")
                             (:file "immediate/08-toolkit")
                             (:file "immediate/09-lui")
                             (:file "immediate/10-interaction")
                             (:file "immediate/11-glass")
                             (:file "immediate/12-motif")
                             (:file "immediate/13-macos")
                             (:file "immediate/14-qt")
                             (:file "immediate/15-garnet"))))
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/core"
  :description "Portable UI composition"
  :depends-on ("lui/immediate")
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui"
  :description "LUI core with this host's supported backends"
  :defsystem-depends-on ("trivial-features")
  :version "0.1.0"
  :depends-on ("lui/core" "lui/terminal"
               (:feature (:or :linux (:and :bsd (:not :darwin))) "lui/x11")
               (:feature :linux "lui/wayland")
               (:feature :windows "lui/win32")
               (:feature (:and :darwin :sbcl) "lui/cocoa"))
  :components ((:module "modules" :components ((:file "backend/backend-host"))))
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/retained"
  :description "Data-driven retained trees over the immediate-mode core"
  :depends-on ("lui/core")
  :components ((:module "modules" :components ((:file "retained/17-retained"))))
  :in-order-to ((test-op (test-op "lui/retained/tests"))))

(defsystem "lui/retained/tests"
  :depends-on ("lui/retained-demo")
  :serial t
  :components ((:module "tests" :components ((:file "support")
                                             (:file "retained")
                                             (:file "retained-demo"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.retained :run-tests)
             (uiop:symbol-call :%lui.tests.retained-demo :run-tests)))

(defsystem "lui/debug"
  :depends-on ("lui/core")
  :components ((:module "modules" :components ((:file "immediate/16-debug")))))

(defsystem "lui/demo"
  :depends-on ("lui/debug")
  :serial t
  :components ((:module "examples"
                :serial t
                :components ((:file "seven-model")
                             (:file "seven-circles")
                             (:file "seven-cells")
                             (:file "seven")
                             (:file "demo")))))

(defsystem "lui/retained-demo"
  :depends-on ("lui/retained")
  :components ((:module "examples" :components ((:file "retained-demo")))))

(defsystem "lui/manual-demo"
  :depends-on ("lui/core")
  :components ((:module "examples" :components ((:file "manual-demo")))))

(defsystem "lui/daw-demo"
  :description "Native piano-roll sequencer with optional MIDI and MP3 export"
  :depends-on ("lui/native" "file-select")
  :serial t
  :components ((:module "examples/daw" :serial t
                :components ((:file "daw-model") (:file "daw-audio") (:file "daw-midi")
                             (:file "daw-files")
                             (:file "daw-state") (:file "daw-drums") (:file "daw-roll")
                             (:file "daw-demo")))))

(defsystem "lui/tests"
  :depends-on ("lui/demo" "lui/manual-demo")
  :serial t
  :components ((:module "tests"
                :serial t
                :components ((:file "support")
                             (:file "debug")
                             (:file "core")
                             (:file "widgets")
                             (:file "interaction")
                             (:file "gallery")
                             (:file "seven-model")
                             (:file "seven-circles")
                             (:file "seven-cells")
                             (:file "seven"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.debug :run-tests)
             (uiop:symbol-call :%lui.tests.core :run-tests)
             (uiop:symbol-call :%lui.tests.widgets :run-tests)
             (uiop:symbol-call :%lui.tests.interaction :run-tests)
             (uiop:symbol-call :%lui.tests.gallery :run-tests)
             (uiop:symbol-call :%lui.tests.seven.model :run-tests)
             (uiop:symbol-call :%lui.tests.seven :run-tests)
             (uiop:symbol-call :%lui.tests.seven.circles :run-tests)
             (uiop:symbol-call :%lui.tests.seven.cells :run-tests)))

(defsystem "lui/native"
  :defsystem-depends-on ("trivial-features")
  :depends-on ("lui/core" "cffi" "zpb-ttf"
               (:feature (:and :linux (:not :darwin)) "font-discovery"))
  :components ((:module "modules"
                :serial t
                :components ((:file "backend/backend-common")
                             (:file "immediate/paint-glass")
                             (:file "immediate/paint-motif")
                             (:file "immediate/paint-macos")
                             (:file "immediate/paint-qt")
                             (:file "immediate/paint-garnet")))))

(defsystem "lui/pdf"
  :description "Render a layout to a single vector PDF page"
  ;; The cl-pdf writer uses EXTENDED-ASCII-P from its parser system.
  :depends-on ("lui/native" "cl-pdf-parser")
  :components ((:module "modules" :components ((:file "backend/backend-pdf"))))
  :in-order-to ((test-op (test-op "lui/pdf/tests"))))

(defsystem "lui/pdf/tests"
  :depends-on ("lui/pdf")
  :components ((:module "tests" :components ((:file "pdf"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.pdf :run-tests)))

(defsystem "lui/x11"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "backend/backend-x11")))))

(defsystem "lui/gl"
  :depends-on ("lui/native")
  :components ((:module "modules"
                :components ((:file "backend/backend-common-gl")))))

(defsystem "lui/wayland"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "backend/backend-wayland")))))

(defsystem "lui/win32"
  :depends-on ("lui/native")
  :components ((:module "modules"
                :components ((:file "backend/backend-win32")))))

(defsystem "lui/cocoa"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "backend/backend-cocoa")))))

(defsystem "lui/terminal"
  :depends-on ("lui/core" (:version "uncursed" "0.7.0"))
  :components ((:module "modules" :components ((:file "backend/backend-terminal"))))
  :in-order-to ((test-op (test-op "lui/terminal/tests"))))

(defsystem "lui/terminal/tests"
  :depends-on ("lui/terminal" "lui/demo")
  :components ((:module "tests" :components ((:file "terminal-render"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.terminal-render :run-tests)))

(defsystem "lui/native/tests"
  :depends-on ("lui/native")
  :components ((:module "tests"
                :components ((:file "native"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.native :run-tests)))
