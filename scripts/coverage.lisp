;;; SBCL-only instrumentation, with a separate ASDF cache selected by Make.
(require :sb-cover)
(load "scripts/setup.lisp")
;; Do not leave an older successful summary beside a failed new run.
(when (probe-file "build/coverage/summary.json")
  (delete-file "build/coverage/summary.json"))
(declaim (optimize (sb-cover:store-coverage-data 3)))

;; Load tests first, then discard load-time coverage before exercising behavior.
(asdf:load-system "lui/tests")
(asdf:load-system "lui/retained/tests")
(asdf:load-system "lui/native/tests")
(defparameter *coverage-host-p* (equal "1" (uiop:getenv "COVERAGE_HOST")))
(when (and *coverage-host-p* (not (member :linux *features*)))
  (error "COVERAGE_HOST=1 requires Linux; use the default coverage suite on other hosts."))
(when *coverage-host-p*
  (dolist (system '("lui/x11" "lui/wayland" "lui/cocoa" "lui/terminal/tests" "lui/pdf/tests"))
    (asdf:load-system system))
  (load (compile-file "modules/04-backend/08-backend-host.lisp"
                      :output-file "build/coverage-cache/backend-host.fasl")))
(sb-cover:reset-coverage)
(unwind-protect
     (progn
       (asdf:test-system "lui/core")
       (asdf:test-system "lui/retained")
       (asdf:test-system "lui/native")
       (load "scripts/fuzz.lisp")
       (when *coverage-host-p*
         (asdf:test-system "lui/terminal")
         (asdf:test-system "lui/pdf")
         (load "tests/host.lisp")
         (load "tests/native-clipboard.lisp")
         (load "tests/native-ime.lisp")
         (load "tests/gl.lisp")
         (load "tests/cocoa.lisp")
         (load "tests/win32-keys.lisp")
         (load "tests/stress-invariants.lisp")
         (load "tests/ui-fuzz.lisp")))
  (sb-cover:report "build/coverage/"
                   :if-matches (lambda (path) (search "/modules/" path))))
