(defpackage #:%lui.tests.pdf
  (:use #:cl)
  (:export #:run-tests))
(in-package #:%lui.tests.pdf)

(defun check-searchable-text ()
  "Check actual PDF extraction, Unicode, clipping and password masking."
  (uiop:with-temporary-file (:pathname path :type "pdf")
    (let ((text "A (\\) café Ελληνικά Кириллица 😀"))
      (lui.backend:render-pdf
       (lambda ()
         (let* ((backend lui.protocols:*active-backend*)
                (renderer (lui.protocols:backend-renderer backend))
                (font (lui.protocols:renderer-font renderer)))
           (lui.protocols:renderer-text renderer font text 10 30 "#000000")
           (lui.protocols:renderer-clip renderer
             (lui.protocols:box-make :x 0 :y 40 :width 400 :height 30))
           (lui.protocols:renderer-text renderer font "Clipped secret"
                                        10 100 "#000000")
           (lui.protocols:renderer-text renderer font "Visible"
                                        10 60 "#000000")))
       path :kind :raw :width 500 :height 150)
      (let ((extracted (uiop:run-program
                        (list "pdftotext" (namestring path) "-")
                        :output :string :external-format :utf-8)))
        (assert (search text extracted))
        (assert (search "Visible" extracted))
        (assert (not (search "secret" extracted)))))
    (lui.backend:render-pdf
     (lambda () (lui:text-field :id :password :value "SECRET"
                               :password-p t))
     path :kind :immediate :width 250 :height 60)
    (let ((extracted (uiop:run-program
                      (list "pdftotext" (namestring path) "-")
                      :output :string :external-format :utf-8)))
      (assert (not (search "SECRET" extracted)))
      (assert (search "******" extracted)))))

(defun run-tests ()
  (uiop:with-temporary-file (:pathname path :type "pdf")
    (let ((lui.backend:*pdf-output* path) (frames 0) (pdf:*compress-streams* nil))
      (assert (equal path
                (lui:run (lambda () (incf frames) (lui:button "Save"
                                                    :id :save))
                              :backend :pdf :width 180 :height 60)))
      (assert (= frames 1))
      (let ((file (uiop:read-file-string path :external-format :latin-1)))
        (dolist (token '("%PDF-" "/Count 1" "/MediaBox [ 0 0 180 60 ]"
                         " W" " rg" " l" "%%EOF"))
          (assert (search token file))))))
  (check-searchable-text)
  (format t "PDF outlines, Unicode extraction, clipping and masking passed.~%"))
