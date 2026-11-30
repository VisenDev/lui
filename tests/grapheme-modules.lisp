;; The SBCL provider must not pull in UI, native font or backend dependencies.
(load "scripts/setup.lisp")
(asdf:load-system "lui/grapheme")
(dolist (name '("LUI" "LUI.BACKEND" "LUI.FONT" "LUI.RETAINED" "CFFI" "ZPB-TTF"))
  (assert (null (find-package name))))
(assert (equalp #(0 2)
                (lui.protocols:text-segmenter-boundaries
                 (lui.grapheme:make-segmenter) "é")))
(format t "Optional grapheme module dependency isolation passed.~%")
