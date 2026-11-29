(defpackage #:%lui.font-native
  (:use #:cl #:%lui.fn #:lui.geometry #:lui.font #:lui.renderer)
  (:shadow #:open-font #:close-font #:text-width #:line-height #:baseline
           #:wrap-text #:glyph-polygons #:font-face #:%glyph-metrics
           #:%font-css))
(in-package #:%lui.font-native)

;;; Browser fonts measure text through Canvas.
#+(or jscl lui-ecl-web)
(progn


  (fn (open-font font)
    (&optional ((path (or null string pathname)) nil) ((size real) 16))
    "Create a browser font at SIZE; PATH is accepted for API compatibility."
    (declare (ignore path))
    (let ((canvas (#j:document:createElement #j"canvas")))
      (make-font :loader ((jscl/ffi:oget canvas "getContext") #j"2d")
                 :size size)))

  (fn (close-font (values)) ((font font))
    (dotimes (index (length (font-faces font)))
      (setf (aref (font-faces font) index) nil))
    (clrhash (font-metrics font))
    (clrhash (font-wrapped font))
    (setf (font-loader font) nil)
    (values))

  (fn (%font-css string) ((font font))
    "Return the CSS font shorthand used by measurement and drawing."
    (unless (eql (font-css-size font) (font-size font))
      (setf (font-css-size font) (font-size font)
            (font-css-value font)
            (format nil "~A ~Apx ~A"
                    (if (eq (font-weight font) :bold) "bold" "normal")
                    (jscl/ffi:clstring (#j:String (font-size font)))
                    (if (eq (font-family font) :monospace)
                        "monospace"
                        ;; else
                        "sans-serif"))))
    (font-css-value font))

  (fn (measure-text t) ((font font) (text string))
    (let ((css (%font-css font))
          (cache (font-metrics font))
          (key (list (font-size font) text)))
      (or (gethash key cache)
          (let ((context (font-loader font)))
            (when (>= (hash-table-count cache) 2048) (clrhash cache))
            (setf (jscl/ffi:oget context "font") (jscl/ffi:jsstring css))
            (setf (gethash key cache)
                  ((jscl/ffi:oget context "measureText")
                   (jscl/ffi:jsstring text)))))))

  (fn (text-width real) ((font font) (text string))
    (jscl/ffi:oget (measure-text font text) "width"))

  (fn (line-height real) ((font font))
    (let* ((metrics (measure-text font "Mg"))
           (ascent (jscl/ffi:oget metrics "fontBoundingBoxAscent"))
           (descent (jscl/ffi:oget metrics "fontBoundingBoxDescent")))
      (if (and (numberp ascent) (numberp descent)
               (plusp (+ ascent descent)))
          (max (* (font-size font) 1.2f0) (+ ascent descent))
          ;; else
          (* (font-size font) 1.2f0))))

  (fn (baseline real) ((font font))
    "Match the baseline of a native label with the same CSS line height."
    (let* ((metrics (measure-text font "Mg"))
           (ascent (jscl/ffi:oget metrics "fontBoundingBoxAscent"))
           (descent (jscl/ffi:oget metrics "fontBoundingBoxDescent")))
      (if (and (numberp ascent) (plusp ascent) (numberp descent))
          (+ ascent (/ (- (line-height font) ascent descent) 2))
          ;; else
          (* (font-size font) 0.8f0))))

  (fn (glyph-polygons nil) ((font font) (char character))
    (declare (ignore font char))
    (error '%lui.conditions:backend-error
           :backend :web
           :operation :glyph-polygons
           :format-control "Browser text is drawn by the renderer text callback."))

  (fn (uncached-wrap-text (vector string))
    ((font font) (text string) (width (or null real)))
    "Split TEXT into lines at newlines and spaces; NIL width preserves explicit breaks."
    (%lui.text:wrap-lines text width
                         (lambda (text start end)
                           (text-width font (subseq text start end)))))

  (fn (wrap-text (vector string))
      ((font font) (text string) (width (or null
                                            real)))
    (let ((cache (font-wrapped font))
          (key (list (font-size font) text width)))
      (cond ((gethash key cache))
            (t
             (when (>= (hash-table-count cache) 512) (clrhash cache))
             (setf (gethash key cache)
                   (uncached-wrap-text font text width)))))))

;;; Native fonts measure and outline text through zpb-ttf.
#-(or jscl lui-ecl-web)
(progn


  (fn (font-search-directories list) ()
    "Combine explicit directories with runtime Linux system and user roots."
    (append
     (let ((extra (uiop:getenvp "LUI_FONT_DIR")))
       (when extra (list (uiop:ensure-directory-pathname extra))))
     *font-directories*
     #+linux
     (list (merge-pathnames
            "fonts/"
            (uiop:ensure-directory-pathname
             (or (uiop:getenvp "XDG_DATA_HOME")
                 (merge-pathnames ".local/share/" (user-homedir-pathname)))))
           (merge-pathnames ".fonts/" (user-homedir-pathname))
           ;; JSCL reads excluded forms but does not support #P literals.
           (pathname "/usr/local/share/fonts/")
           (pathname "/usr/share/fonts/")
           (pathname "/usr/share/Fonts/"))))

  (fn (find-font-file (or null pathname)) ((names list) (directories list))
    "Find a candidate directly in these directories, preserving filename order."
    (loop :for name :in names
          :thereis (loop :for directory :in directories
                         :thereis
                         (ignore-errors
                           (probe-file
                            (merge-pathnames
                             name
                             (uiop:ensure-directory-pathname directory)))))))

  (fn (font-subdirectories list) ((directories list))
    "Collect readable descendant directories once, avoiding symlink cycles."
    (let ((pending (copy-list directories))
          (seen (make-hash-table :test 'equal))
          (result nil))
      (loop :while pending
            :for directory := (ignore-errors (truename (pop pending)))
            :when (and directory (not (gethash directory seen)))
              :do (setf (gethash directory seen) t)
                  (push directory result)
                  (setf pending
                        (nconc (ignore-errors (uiop:subdirectories directory))
                               pending)))
      (nreverse result)))

  #+(and linux (not darwin))
  (fn (discover-system-face (or null pathname))
    ((family symbol) (weight symbol))
    "Find a readable standalone TrueType face through Linux Fontconfig."
    (when *font-discovery-p*
      (handler-case
          (loop :for face :in
                (org.shirakumo.font-discovery:list-fonts
                 :family (if (eq family :monospace) "monospace" "sans-serif")
                 :spacing (if (eq family :monospace) :monospace :proportional)
                 :slant :roman :weight (if (eq weight :bold) :bold :regular))
                :for path := (org.shirakumo.font-discovery:file face)
                ;; Collections and CFF/OpenType files cannot be read by zpb-ttf.
                :when (and path (string-equal "ttf" (pathname-type path))
                           (ignore-errors
                             (zpb-ttf:with-font-loader (loader path)
                               (plusp (zpb-ttf:units/em loader)))))
                  :return (pathname path))
        (error () nil))))

  #+(and linux (not darwin) sbcl)
  (fn (restore-font-discovery (values)) ()
    "Replace upstream backend handles after restoring an SBCL saved image."
    ;; Upstream 1.0.0 retains foreign handles but has no image restore hook.
    ;; Recreate backend instances without freeing addresses from the old process.
    (let ((backends (find-symbol "*BACKENDS*" :org.shirakumo.font-discovery)))
      (set backends
           (mapcar (lambda (backend) (make-instance (class-of backend)))
                   (symbol-value backends))))
    (values))

  #+(and linux (not darwin) sbcl)
  (pushnew 'restore-font-discovery sb-ext:*init-hooks*)

  (fn (resolve-face (or pathname string)) ((family symbol) (weight symbol))
    "Resolve overrides and filename searches before Linux system discovery."
    (let* ((key (list family weight))
           (names (cdr (assoc key *font-names* :test #'equal)))
           (directories (font-search-directories)))
      (or (cdr (assoc key *font-paths* :test #'equal))
          (find-font-file names directories)
          (and names
               (find-font-file names (font-subdirectories directories)))
          #+(and linux (not darwin))
          (discover-system-face family weight)
          (error '%lui.conditions:font-error
                 :backend :native :request key
                 :operation :resolve-face
                 :format-control
                 "No TrueType font for ~S. Set lui.font:*FONT-PATHS* or LUI_FONT_DIR."
                 :format-arguments (list key)))))

  (fn (default-font (or pathname string)) ()
    (or *font-path* (uiop:getenvp "LUI_FONT")
        (resolve-face :sans-serif :normal)))

  (fn (open-font font)
    (&optional ((path (or null string pathname)) nil) ((size real) 16))
    "Open a TrueType file at SIZE; a missing PATH uses the configured base face."
    (let ((loader (zpb-ttf:open-font-loader (or path (default-font)))))
      (make-font :loader loader :units-per-em (zpb-ttf:units/em loader)
                 :size size)))

  (fn (close-font (values)) ((font font))
    "Release the loader, cached faces, and glyph outlines owned by FONT."
    (dotimes (index 4)
      (let ((face (aref (font-faces font) index)))
        (when face (close-font face))))
    (fill (font-faces font) nil)
    (when (font-loader font)
      (zpb-ttf:close-font-loader (font-loader font))
      (setf (font-loader font) nil))
    (clrhash (font-cache font))
    (clrhash (font-metrics font))
    (values))

  (fn (scale-font real) ((font font))
    (/ (font-size font) (zpb-ttf:units/em (font-loader font))))

  (fn (baseline real) ((font font))
    "Return the ascent from the top of a line to its baseline."
    (* (scale-font font) (zpb-ttf:ascender (font-loader font))))

  (fn (line-height real) ((font font))
    "Return baseline-to-baseline spacing including the font’s line gap."
    (* (scale-font font)
       (+ (zpb-ttf:ascender (font-loader font))
          (- (zpb-ttf:descender (font-loader font)))
          (zpb-ttf:line-gap (font-loader font)))))

  (defstruct glyph-metrics
    "Font-unit advance and kerning for a character and its predecessor."
    (advance 0 :type real)
    (kerning 0 :type real))

  (fn (%glyph-metrics (values real real))
      ((font font) (char character) (previous (or null character)))
    "Return cached font-unit advance and predecessor kerning."
    (let* ((key (+ (char-code char)
                   (* char-code-limit (if previous
                                          (1+ (char-code previous)) 0))))
           (cache (font-metrics font))
           (metrics (gethash key cache)))
      (unless metrics
        (when (>= (hash-table-count cache) 4096) (clrhash cache))
        (setf metrics
              (make-glyph-metrics
               :advance (zpb-ttf:advance-width
                         (zpb-ttf:find-glyph char (font-loader font)))
               :kerning (if previous
                            (zpb-ttf:kerning-offset
                             previous char (font-loader font)) 0))
              (gethash key cache) metrics))
      (values (glyph-metrics-advance metrics)
              (glyph-metrics-kerning metrics))))

  (fn (text-width real) ((font font) (text string))
    "Measure a string using glyph advances and pair kerning at the current size."
    (let ((previous nil)
          (width 0))
      (loop :for char :across text
            :do (multiple-value-bind (advance kerning)
                    (%glyph-metrics font char previous)
                  (incf width (+ advance kerning)))
            (setf previous char))
      (* (scale-font font) width)))

  (fn (wrap-text (vector string))
    ((font font) (text string) (width (or null real)))
    "Split TEXT into lines at newlines and spaces; NIL width preserves explicit breaks."
    (%lui.text:wrap-lines text width
                         (lambda (text start end)
                           (text-width font (subseq text start end)))))

  (fn (glyph-polygons contours) ((font font) (char character))
    "Flatten TrueType curves into shared, cached font-unit contours.
Copy the returned contours before modifying them."
    (let ((cached (gethash char (font-cache font)))
          (polygons nil))
      (when cached (return-from glyph-polygons cached))

      (zpb-ttf:do-contours
          (contour (zpb-ttf:find-glyph char (font-loader font)))
        (let ((points nil))
          (zpb-ttf:do-contour-segments (p0 p1 p2) contour
            (if p1
                ;; Sample quadratic curves at the same twelve subdivisions.
                (loop :for i :from 1 :to 12
                      :for u = (/ i 12.0f0)
                      :for v = (- 1 u)
                      :for x = (+ (* v v (zpb-ttf:x p0))
                                  (* 2 u v (zpb-ttf:x p1))
                                  (* u u (zpb-ttf:x p2)))
                      :for y = (+ (* v v (zpb-ttf:y p0))
                                  (* 2 u v (zpb-ttf:y p1))
                                  (* u u (zpb-ttf:y p2)))
                      :do (push (cons x y) points))

                ;; Straight segments contribute only their endpoint.
                (push (cons (zpb-ttf:x p2) (zpb-ttf:y p2)) points)))
          (when points
            (push (coerce (nreverse points) 'contour) polygons))))

      ;; Contour and point order must match the original font outline.
      (setf (gethash char (font-cache font))
            (coerce (nreverse polygons) 'contours)))))

(fn (font-face font) ((font font) (family symbol) (weight symbol))
  "Resolve a sans-serif or monospace face at normal or bold weight; reuse it until the owner is closed."
  (let ((owner (or (font-owner font) font))
        (index (+ (ecase family (:sans-serif 0) (:monospace 2))
                  (ecase weight (:normal 0) (:bold 1)))))
    (if (zerop index) owner
        ;; else
        (or (aref (font-faces owner) index)
            (let ((face
                   #+(or jscl lui-ecl-web)
                   (make-font :loader (font-loader owner)
                              :size (font-size owner)
                              :family family :weight weight)
                   #-(or jscl lui-ecl-web)
                   (open-font (resolve-face family weight)
                              (font-size owner))))
              (setf (font-owner face) owner
                    (aref (font-faces owner) index) face))))))


(setf lui.font:%*open-font* #'open-font)
(setf (gethash :close-font lui.font:%*font-operations*) #'close-font)
(setf (gethash :text-width lui.font:%*font-operations*) #'text-width)
(setf (gethash :line-height lui.font:%*font-operations*) #'line-height)
(setf (gethash :baseline lui.font:%*font-operations*) #'baseline)
(setf (gethash :wrap-text lui.font:%*font-operations*) #'wrap-text)
(setf (gethash :glyph-polygons lui.font:%*font-operations*) #'glyph-polygons)
(setf (gethash :font-face lui.font:%*font-operations*) #'font-face)
#-(or jscl lui-ecl-web)
(setf (gethash :%glyph-metrics lui.font:%*font-operations*) #'%glyph-metrics)
#+(or jscl lui-ecl-web)
(setf (gethash :%font-css lui.font:%*font-operations*) #'%font-css)

#-(or jscl lui-ecl-web)
(fn (paint-font-text t) ((renderer renderer) (text string) (x real) (y real)
                    (color string))
  "Draw TEXT at horizontal position X and baseline Y in COLOR."
  (unless (zerop (length text))
    (if (renderer-text renderer)
        (funcall (renderer-text renderer) (renderer-font renderer)
                 text x y color)
        #+(or jscl lui-ecl-web)
        (error '%lui.conditions:configuration-error
               :setting :text-renderer :value nil
               :operation :paint-text
               :format-control "The browser renderer requires a text drawing callback.")
        #-(or jscl lui-ecl-web)
        (let* ((font (renderer-font renderer))
               (scale (/ (font-size font) (zpb-ttf:units/em (%font-loader
                                                             font))))
               (cursor x)
               (previous nil))
          (loop :for char :across text
                :do (multiple-value-bind (advance kerning)
                        (%glyph-metrics font char previous)
                      (incf cursor (* scale kerning))
                      (funcall
                       (renderer-polygons renderer)
                       (map 'contours
                            (lambda (points)
                              (map 'contour
                                   (lambda (point)
                                     (cons (+ cursor (* scale (car point)))
                                           (- y (* scale (cdr point)))))
                                   points))
                            (glyph-polygons font char))
                       color 1)
                      (incf cursor (* scale advance)))
                (setf previous char))))))
#-(or jscl lui-ecl-web)
(setf lui.renderer:%*paint-font-text* #'paint-font-text)
