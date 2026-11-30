(in-package #:asdf-user)

(defsystem "lui/protocols"
  :description "Shared input and backend runtime contracts"
  :version "0.1.0"
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "protocols/package")
                             (:file "protocols/01-fn")
                             (:file "protocols/02-conditions")
                             (:file "key/package")
                             (:file "key/02-key")
                             (:file "protocols/03-text")
                             (:file "protocols/04-runtime")
                             (:file "protocols/05-geometry")
                             (:file "protocols/06-session")
                             (:file "protocols/07-font")
                             (:file "protocols/08-renderer")))))

#+sb-unicode
(defsystem "lui/grapheme"
  :description "Optional pure-Lisp grapheme segmentation using SBCL Unicode"
  :depends-on ("lui/protocols")
  :serial t
  :components ((:file "modules/grapheme/package")
               (:file "modules/grapheme/grapheme"))
  :in-order-to ((test-op (test-op "lui/grapheme/tests"))))

#+sb-unicode
(defsystem "lui/grapheme/tests"
  :depends-on ("lui/grapheme" "lui/graphics")
  :components ((:file "tests/grapheme"))
  :perform (test-op (operation component)
             (declare (ignore operation component))
             (uiop:symbol-call :%lui.tests.grapheme :run-tests)))

(defsystem "lui/immediate"
  :description "Portable dependency-free immediate-mode UI core"
  :version "0.1.0"
  :depends-on ("lui/protocols")
  :serial t
  :components ((:module "modules"
                :serial t
                :components ((:file "immediate/package")
                             (:file "immediate/04-layout")
                             (:file "immediate/05-frame")
                             (:file "immediate/06-widgets")
                             (:file "immediate/07-palette")
                             (:file "immediate/08-toolkit")
                             (:file "immediate/session")
                             (:file "immediate/09-lui")
                             (:file "immediate/10-interaction")
                             (:file "immediate/11-glass")
                             (:file "immediate/12-motif")
                             (:file "immediate/13-macos")
                             (:file "immediate/14-qt")
                             (:file "immediate/15-garnet"))))
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/graphics"
  :description "Immediate graphical geometry and painters without host dependencies"
  :depends-on ("lui/immediate")
  :serial t
  :components ((:module "modules/immediate" :serial t
                :components ((:file "draw") (:file "paint-glass")
                             (:file "paint-motif") (:file "paint-macos")
                             (:file "paint-qt") (:file "paint-garnet")))))

(defsystem "lui/core"
  :description "Portable UI composition"
  :depends-on ("lui/immediate")
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/backend-base"
  :description "Built-in backend package without platform dependencies"
  :depends-on ("lui/protocols")
  :components ((:file "modules/backend/package")))

(defsystem "lui/backend"
  :description "Host backends without immediate or retained UI"
  :defsystem-depends-on ("trivial-features")
  :version "0.1.0"
  :depends-on ("lui/protocols" "lui/terminal"
               (:feature (:or :linux (:and :bsd (:not :darwin))) "lui/x11")
               (:feature :linux "lui/wayland")
               (:feature :windows "lui/win32")
               (:feature (:and :darwin :sbcl) "lui/cocoa"))
  :components ((:file "modules/backend/backend-host")))

(defsystem "lui"
  :description "Immediate UI and this host's backends"
  :version "0.1.0"
  :depends-on ("lui/graphics" "lui/backend" "lui/terminal-ui")
  :in-order-to ((test-op (test-op "lui/tests"))))

(defsystem "lui/retained"
  :description "Data-driven retained trees over the immediate-mode core"
  :depends-on ("lui/core")
  :serial t
  :components ((:file "modules/retained/package")
               (:file "modules/retained/17-retained"))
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
                             (:file "composition")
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
  :components ((:file "modules/font/package")
               (:file "modules/font/config")
               (:file "modules/font/discovery")
               (:file "modules/font/native")))

(defsystem "lui/native"
  :description "Shared dependencies for native graphical backends"
  :depends-on ("lui/backend-base" "lui/font" "cffi"))

(defsystem "lui/pdf"
  :description "Render a layout to a single vector PDF page"
  ;; The cl-pdf writer uses EXTENDED-ASCII-P from its parser system.
  :depends-on ("lui/native" "cl-pdf-parser")
  :components ((:module "modules" :components ((:file "backend/backend-pdf"))))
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
  :depends-on ("lui/backend-base" (:version "uncursed" "0.7.0"))
  :components ((:module "modules" :components ((:file "backend/backend-terminal"))))
  :in-order-to ((test-op (test-op "lui/terminal/tests"))))

(defsystem "lui/terminal-ui"
  :description "Immediate UI adapter for the independent terminal backend"
  :depends-on ("lui/immediate" "lui/terminal")
  :components ((:file "modules/immediate/terminal-ui")))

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
