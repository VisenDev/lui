(in-package #:asdf-user)

(defsystem "lui/protocols"
  :description "Shared input and backend runtime contracts"
  :version "0.1.0"
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "01-protocols/01-package")
                             (:file "01-protocols/02-fn")
                             (:file "01-protocols/03-conditions")
                             (:file "02-key/01-package")
                             (:file "02-key/02-key")
                             (:file "01-protocols/04-text")
                             (:file "01-protocols/05-runtime")
                             (:file "01-protocols/06-geometry")
                             (:file "01-protocols/07-session")
                             (:file "01-protocols/08-font")
                             (:file "01-protocols/09-renderer")))))

(defsystem "lui/immediate"
  :description "Portable dependency-free immediate-mode UI core"
  :version "0.1.0"
  :depends-on ("lui/protocols")
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "03-immediate/01-package")
                             (:file "03-immediate/02-layout")
                             (:file "03-immediate/03-frame")
                             (:file "03-immediate/04-widgets")
                             (:file "03-immediate/05-palette")
                             (:file "03-immediate/06-toolkit")
                             (:file "03-immediate/07-session")
                             (:file "03-immediate/08-lui")
                             (:file "03-immediate/09-interaction")
                             (:file "03-immediate/10-glass")
                             (:file "03-immediate/11-motif")
                             (:file "03-immediate/12-macos")
                             (:file "03-immediate/13-qt")
                             (:file "03-immediate/14-garnet"))))
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/graphics"
  :description "Immediate graphical geometry and painters without host dependencies"
  :depends-on ("lui/immediate")
  :serial t
  :components ((:module "modules/03-immediate" :serial t
                :components ((:file "15-draw") (:file "16-paint-glass")
                             (:file "17-paint-motif") (:file "18-paint-macos")
                             (:file "19-paint-qt") (:file "20-paint-garnet")))))

(defsystem "lui/core"
  :description "Portable UI composition"
  :depends-on ("lui/immediate")
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/backend-base"
  :description "Built-in backend package without platform dependencies"
  :depends-on ("lui/protocols")
  :components ((:file "modules/04-backend/01-package")))

(defsystem "lui/backend"
  :description "Host backends without immediate or retained UI"
  :defsystem-depends-on ("trivial-features")
  :version "0.1.0"
  :depends-on ("lui/protocols" "lui/terminal"
               (:feature (:or :linux (:and :bsd (:not :darwin))) "lui/x11")
               (:feature :linux "lui/wayland")
               (:feature :windows "lui/win32")
               (:feature (:and :darwin :sbcl) "lui/cocoa"))
  :components ((:file "modules/04-backend/08-backend-host")))

(defsystem "lui"
  :description "Immediate UI and this host's backends"
  :version "0.1.0"
  :depends-on ("lui/graphics" "lui/backend" "lui/terminal-ui")
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/coalton/base"
  :description "Coalton native-value interop without UI or host dependencies"
  :depends-on ("coalton")
  :serial t
  :components ((:file "modules/07-coalton/01-package")
               (:file "modules/07-coalton/02-native")))

(defsystem "lui/coalton/protocols"
  :description "Backend-neutral Coalton protocols and keyboard constants"
  :depends-on ("lui/coalton/base" "lui/protocols")
  :components ((:file "modules/07-coalton/03-api-protocols")))

(defsystem "lui/coalton"
  :description "Optional typed Coalton bindings for the immediate-mode UI"
  :depends-on ("lui/core" "lui/coalton/protocols")
  :serial t
  :components ((:file "modules/07-coalton/04-coalton")
               (:file "modules/07-coalton/05-controls")
               (:file "modules/07-coalton/06-api-core"))
  :in-order-to ((test-op (test-op "lui/coalton/tests"))))

(defsystem "lui/coalton/graphics"
  :description "Coalton bindings for graphics APIs"
  :depends-on ("lui/coalton" "lui/graphics")
  :components ((:file "modules/07-coalton/07-api-graphics")))

(defsystem "lui/coalton/retained"
  :description "Coalton bindings for retained APIs"
  :depends-on ("lui/coalton" "lui/retained")
  :components ((:file "modules/07-coalton/08-api-retained")))

(defsystem "lui/coalton/debug"
  :description "Coalton bindings for debug APIs"
  :depends-on ("lui/coalton" "lui/debug")
  :components ((:file "modules/07-coalton/09-api-debug")))

(defsystem "lui/coalton/terminal"
  :description "Coalton bindings for terminal APIs"
  :depends-on ("lui/coalton" "lui/terminal-ui")
  :components ((:file "modules/07-coalton/10-api-terminal")))

(defsystem "lui/coalton/font"
  :description "Coalton bindings for font APIs"
  :depends-on ("lui/coalton/protocols" "lui/font")
  :components ((:file "modules/07-coalton/11-api-font")))

(defsystem "lui/coalton/pdf"
  :description "Coalton bindings for pdf APIs"
  :depends-on ("lui/coalton/protocols" "lui/pdf")
  :components ((:file "modules/07-coalton/12-api-pdf")))

(defsystem "lui/coalton/web"
  :description "Coalton bindings for web APIs"
  :depends-on ("lui/coalton/protocols" "lui/backend-base")
  :components ((:file "modules/07-coalton/13-api-web")))

(defsystem "lui/coalton/backend"
  :description "Coalton access to the backend backend"
  :depends-on ("lui/coalton/protocols" "lui/backend"))

(defsystem "lui/coalton/native"
  :description "Coalton access to the native backend"
  :depends-on ("lui/coalton/protocols" "lui/native"))

(defsystem "lui/coalton/gl"
  :description "Coalton access to the gl backend"
  :depends-on ("lui/coalton/protocols" "lui/gl"))

(defsystem "lui/coalton/x11"
  :description "Coalton access to the x11 backend"
  :depends-on ("lui/coalton/protocols" "lui/x11"))

(defsystem "lui/coalton/wayland"
  :description "Coalton access to the wayland backend"
  :depends-on ("lui/coalton/protocols" "lui/wayland"))

(defsystem "lui/coalton/win32"
  :description "Coalton access to the win32 backend"
  :depends-on ("lui/coalton/protocols" "lui/win32"))

(defsystem "lui/coalton/cocoa"
  :description "Coalton access to the cocoa backend"
  :depends-on ("lui/coalton/protocols" "lui/cocoa"))

(defsystem "lui/coalton/tests"
  :depends-on ("lui/coalton")
  :components ((:file "tests/coalton"))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.coalton :run-tests)))

(defsystem "lui/coalton/integration-tests"
  :depends-on ("lui/coalton/graphics" "lui/coalton/retained"
               "lui/coalton/debug" "lui/coalton/terminal" "lui/coalton/font"
               "lui/coalton/pdf" "lui/coalton/web")
  :components ((:file "tests/coalton-api"))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.coalton-api :run-tests)))

(defsystem "lui/retained"
  :description "Data-driven retained trees over the immediate-mode core"
  :depends-on ("lui/core")
  :serial t
  :components ((:file "modules/06-retained/01-package")
               (:file "modules/06-retained/02-retained"))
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
  :components ((:module "modules" :components ((:file "03-immediate/21-debug")))))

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

(defsystem "lui/engine-example"
  :description "Engine-owned update loop and renderer without a built-in backend"
  :depends-on ("lui/graphics")
  :components ((:file "examples/engine")))

(defsystem "lui/manual-demo"
  :depends-on ("lui/core")
  :components ((:module "examples" :components ((:file "manual-demo")))))

(defsystem "lui/daw-demo"
  :description "Native piano-roll sequencer with optional MIDI and MP3 export"
  :depends-on ("lui/native" "lui/graphics" "file-select")
  :serial t
  :components ((:module "examples/daw" :serial t
                :components ((:file "daw-model") (:file "daw-audio")
                             (:file "daw-audio-native") (:file "daw-midi")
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

(defsystem "lui/font"
  :description "Native font discovery, TrueType parsing, metrics and outlines"
  :defsystem-depends-on ("trivial-features")
  :depends-on ("lui/protocols" "zpb-ttf"
               (:feature (:and :linux (:not :darwin)) "font-discovery"))
  :serial t
  :components ((:file "modules/05-font/01-package")
               (:file "modules/05-font/02-config")
               (:file "modules/05-font/03-discovery")
               (:file "modules/05-font/04-native")))

(defsystem "lui/native"
  :description "Shared dependencies for native graphical backends"
  :depends-on ("lui/backend-base" "lui/font" "cffi")
  :in-order-to ((test-op (test-op "lui/native/tests"))))

(defsystem "lui/pdf"
  :description "Render a layout to a single vector PDF page"
  ;; The cl-pdf writer uses EXTENDED-ASCII-P from its parser system.
  :depends-on ("lui/native" "cl-pdf-parser")
  :components ((:module "modules" :components ((:file "04-backend/09-backend-pdf"))))
  :in-order-to ((test-op (test-op "lui/pdf/tests"))))

(defsystem "lui/pdf/tests"
  :depends-on ("lui/pdf" "lui/graphics")
  :components ((:module "tests" :components ((:file "pdf"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.pdf :run-tests)))

(defsystem "lui/x11"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "04-backend/03-backend-x11")))))

(defsystem "lui/gl"
  :depends-on ("lui/native")
  :components ((:module "modules"
                :components ((:file "04-backend/02-backend-common-gl")))))

(defsystem "lui/wayland"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "04-backend/04-backend-wayland")))))

(defsystem "lui/win32"
  :depends-on ("lui/native")
  :components ((:module "modules"
                :components ((:file "04-backend/05-backend-win32")))))

(defsystem "lui/cocoa"
  :depends-on ("lui/gl")
  :components ((:module "modules"
                :components ((:file "04-backend/06-backend-cocoa")))))

(defsystem "lui/terminal"
  :depends-on ("lui/backend-base" (:version "uncursed" "0.7.0"))
  :components ((:module "modules" :components ((:file "04-backend/07-backend-terminal"))))
  :in-order-to ((test-op (test-op "lui/terminal/tests"))))

(defsystem "lui/terminal-ui"
  :description "Immediate UI adapter for the independent terminal backend"
  :depends-on ("lui/immediate" "lui/terminal")
  :components ((:file "modules/03-immediate/22-terminal-ui")))

(defsystem "lui/terminal/tests"
  :depends-on ("lui/terminal-ui" "lui/demo")
  :components ((:module "tests" :components ((:file "terminal-render"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.terminal-render :run-tests)))

(defsystem "lui/native/tests"
  :depends-on ("lui/native" "lui/graphics")
  :components ((:module "tests"
                :serial t
                :components ((:file "render-support") (:file "native"))))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.native :run-tests)))

(defsystem "lui/glfw-demo"
  :description "Custom GLFW backend, bitmap font and OpenGL painter; no host backends"
  :depends-on ("lui/graphics" "glfw")
  :components ((:file "examples/glfw-demo")))

(defsystem "lui/tetris-demo"
  :description "Tetris using raw host backend surfaces without either UI module"
  :depends-on ("lui/backend")
  :serial t
  :components ((:file "examples/tetris-model")
               (:file "examples/tetris-demo")))
