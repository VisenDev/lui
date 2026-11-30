;;; Run through make test-fonts: fresh processes isolate platform and image state.
(load "scripts/setup.lisp")

(when (equal "darwin" (uiop:getenv "LUI_FONT_TEST_MODE"))
  ;; Check reader/ASDF exclusion on Linux without claiming CoreText execution.
  (asdf:load-system "lui/core")
  (asdf:load-system "cffi")
  (asdf:load-system "zpb-ttf")
  (let* ((*features* (cons :darwin (remove :linux *features*)))
         (dependency
           (find-if (lambda (entry)
                      (and (consp entry)
                           (equal "font-discovery" (third entry))))
                    (asdf:system-depends-on (asdf:find-system "lui/font")))))
    (assert dependency)
    (assert (not (uiop:featurep (second dependency))))
    (load "modules/05-font/01-package.lisp")
    (load "modules/05-font/02-config.lisp")
    (load "modules/05-font/03-discovery.lisp")
    (load "modules/05-font/04-native.lisp")
    (assert (not (find-package :org.shirakumo.font-discovery)))
    (assert (not (fboundp (find-symbol "NATIVE-DISCOVER-SYSTEM-FACE" :lui.font)))))
  (format t "Darwin dependency and source exclusion passed (simulated).~%")
  (uiop:quit 0))

(asdf:load-system "lui/font")
(defpackage #:%lui.tests.font-discovery-image
  (:use #:cl))
(in-package #:%lui.tests.font-discovery-image)

(defun check-discovery ()
  "Force system discovery before and after saving, with no filename fallback."
  (let* ((lui.font:*font-discovery-p* t)
         (lui.font:*font-path* nil)
         (lui.font:*font-paths* nil)
         (lui.font:*font-directories* nil)
         (lui.font:*font-names* nil)
         (font (lui.protocols:font-open)))
    (unwind-protect
         (dolist (family '(:sans-serif :monospace))
           (dolist (weight '(:normal :bold))
             (assert (plusp (lui.protocols:font-text-width
                             (lui.protocols:font-face font family weight)
                             "Saved font discovery")))))
      (lui.protocols:font-close font))))

(defun main ()
  "Exercise restored Fontconfig handles in a new native process."
  (check-discovery)
  (format t "Saved executable font discovery passed.~%")
  (uiop:quit 0))

(check-discovery)
(sb-ext:save-lisp-and-die (uiop:getenv "LUI_OUTPUT")
                        :toplevel #'main :executable t)
