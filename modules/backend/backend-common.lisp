(in-package #:lui.backend)

(defstruct (native-font (:include font) (:conc-name native-font-) (:constructor native-make-native-font) (:copier native-copy-native-font))
  "Built-in font data and caches; engine fonts need none of these slots."
  (loader nil :type t)
  (owner nil :type (or null native-font))
  (faces (make-array 4 :element-type '(or null native-font) :initial-element nil)
         :type (vector (or null native-font) 4))
  (css-value nil :type (or null string))
  (css-size nil :type (or null real))
  (metrics (make-hash-table :test 'equal) :type hash-table)
  (cache (make-hash-table) :type hash-table)
  (wrapped (make-hash-table :test 'equal) :type hash-table))

;;; Browser fonts measure text through Canvas.
#+(or jscl lui-ecl-web)
(progn


  (defmethod font-open (&optional path (size 16))
    "Create a browser font at SIZE; PATH is accepted for API compatibility."
    (declare (ignore path))
    (let ((canvas (#j:document:createElement #j"canvas")))
      (native-make-native-font :loader ((ecl-oget canvas "getContext") #j"2d")
                 :size size)))

  (defmethod font-close ((font native-font))
    (dotimes (index (length (native-font-faces font)))
      (setf (aref (native-font-faces font) index) nil))
    (clrhash (native-font-metrics font))
    (clrhash (native-font-wrapped font))
    (setf (native-font-loader font) nil)
    (values))

  (defmethod font-css ((font native-font))
    "Return the CSS font shorthand used by measurement and drawing."
    (unless (eql (native-font-css-size font) (font-size font))
      (setf (native-font-css-size font) (font-size font)
            (native-font-css-value font)
            (format nil "~A ~Apx ~A"
                    (if (eq (font-weight font) :bold) "bold" "normal")
                    (ecl-clstring (#j:String (font-size font)))
                    (if (eq (font-family font) :monospace)
                        "monospace"
                        ;; else
                        "sans-serif"))))
    (native-font-css-value font))

  (fn (native-measure-text t) ((font font) (text string))
    (let ((css (font-css font))
          (cache (native-font-metrics font))
          (key (list (font-size font) text)))
      (or (gethash key cache)
          (let ((context (native-font-loader font)))
            (when (>= (hash-table-count cache) 2048) (clrhash cache))
            (setf (ecl-oget context "font") (ecl-jsstring css))
            (setf (gethash key cache)
                  ((ecl-oget context "measureText")
                   (ecl-jsstring text)))))))

  (defmethod font-text-width ((font native-font) text)
    (ecl-oget (native-measure-text font text) "width"))

  (defmethod font-line-height ((font native-font))
    (let* ((metrics (native-measure-text font "Mg"))
           (ascent (ecl-oget metrics "fontBoundingBoxAscent"))
           (descent (ecl-oget metrics "fontBoundingBoxDescent")))
      (if (and (numberp ascent) (numberp descent)
               (plusp (+ ascent descent)))
          (max (* (font-size font) 1.2f0) (+ ascent descent))
          ;; else
          (* (font-size font) 1.2f0))))

  (defmethod font-baseline ((font native-font))
    "Match the font-baseline of a native label with the same CSS line height."
    (let* ((metrics (native-measure-text font "Mg"))
           (ascent (ecl-oget metrics "fontBoundingBoxAscent"))
           (descent (ecl-oget metrics "fontBoundingBoxDescent")))
      (if (and (numberp ascent) (plusp ascent) (numberp descent))
          (+ ascent (/ (- (font-line-height font) ascent descent) 2))
          ;; else
          (* (font-size font) 0.8f0))))

  (defmethod font-glyph-polygons ((font native-font) char)
    (declare (ignore font char))
    (error 'backend-error
           :backend :web
           :operation :font-glyph-polygons
           :format-control "Browser text is drawn by the renderer text callback."))

  (fn (native-uncached-wrap-text (vector string))
    ((font font) (text string) (width (or null real)))
    "Split TEXT into lines at newlines and spaces; NIL width preserves explicit breaks."
    (wrap-lines text width
                         (lambda (text start end)
                           (font-text-width font (subseq text start end)))))

  (defmethod font-wrap-text ((font native-font) text width)
    (let ((cache (native-font-wrapped font))
          (key (list (font-size font) text width)))
      (cond ((gethash key cache))
            (t
             (when (>= (hash-table-count cache) 512) (clrhash cache))
             (setf (gethash key cache)
                   (native-uncached-wrap-text font text width)))))))

;;; Native fonts measure and outline text through zpb-ttf.
#-(or jscl lui-ecl-web)
(progn


  (fn (native-font-search-directories list) ()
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

  (fn (native-find-font-file (or null pathname)) ((names list) (directories list))
    "Find a candidate directly in these directories, preserving filename order."
    (loop :for name :in names
          :thereis (loop :for directory :in directories
                         :thereis
                         (ignore-errors
                           (probe-file
                            (merge-pathnames
                             name
                             (uiop:ensure-directory-pathname directory)))))))

  (fn (native-font-subdirectories list) ((directories list))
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
  (fn (native-discover-system-face (or null pathname))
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
  (fn (native-restore-font-discovery (values)) ()
    "Replace upstream backend handles after restoring an SBCL saved image."
    ;; Upstream 1.0.0 retains foreign handles but has no image restore hook.
    ;; Recreate backend instances without freeing addresses from the old process.
    (let ((backends (find-symbol "*BACKENDS*" :org.shirakumo.font-discovery)))
      (set backends
           (mapcar (lambda (backend) (make-instance (class-of backend)))
                   (symbol-value backends))))
    (values))

  #+(and linux (not darwin) sbcl)
  (pushnew 'native-restore-font-discovery sb-ext:*init-hooks*)

  (fn (native-resolve-face (or pathname string)) ((family symbol) (weight symbol))
    "Resolve overrides and filename searches before Linux system discovery."
    (let* ((key (list family weight))
           (names (cdr (assoc key *font-names* :test #'equal)))
           (directories (native-font-search-directories)))
      (or (cdr (assoc key *font-paths* :test #'equal))
          (native-find-font-file names directories)
          (and names
               (native-find-font-file names (native-font-subdirectories directories)))
          #+(and linux (not darwin))
          (native-discover-system-face family weight)
          (error 'font-error
                 :backend :native :request key
                 :operation :resolve-face
                 :format-control
                 "No TrueType font for ~S. Set lui.protocols:*FONT-PATHS* or LUI_FONT_DIR."
                 :format-arguments (list key)))))

  (fn (native-default-font (or pathname string)) ()
    (or *font-path* (uiop:getenvp "LUI_FONT")
        (native-resolve-face :sans-serif :normal)))

  (defmethod font-open (&optional path (size 16))
    "Open a TrueType file at SIZE; a missing PATH uses the configured base face."
    (let ((loader (zpb-ttf:open-font-loader (or path (native-default-font)))))
      (native-make-native-font :loader loader :units-per-em (zpb-ttf:units/em loader)
                 :size size)))

  (defmethod font-close ((font native-font))
    "Release the loader, cached faces, and glyph outlines owned by FONT."
    (dotimes (index 4)
      (let ((face (aref (native-font-faces font) index)))
        (when face (font-close face))))
    (fill (native-font-faces font) nil)
    (when (native-font-loader font)
      (zpb-ttf:close-font-loader (native-font-loader font))
      (setf (native-font-loader font) nil))
    (clrhash (native-font-cache font))
    (clrhash (native-font-metrics font))
    (values))

  (fn (native-scale-font real) ((font font))
    (/ (font-size font) (zpb-ttf:units/em (native-font-loader font))))

  (defmethod font-baseline ((font native-font))
    "Return the ascent from the top of a line to its font-baseline."
    (* (native-scale-font font) (zpb-ttf:ascender (native-font-loader font))))

  (defmethod font-line-height ((font native-font))
    "Return baseline-to-baseline spacing including the font’s line gap."
    (* (native-scale-font font)
       (+ (zpb-ttf:ascender (native-font-loader font))
          (- (zpb-ttf:descender (native-font-loader font)))
          (zpb-ttf:line-gap (native-font-loader font)))))

  (defstruct (native-glyph-metrics (:constructor native-make-glyph-metrics) (:copier native-copy-glyph-metrics))
    "Font-unit advance and kerning for a character and its predecessor."
    (advance 0 :type real)
    (kerning 0 :type real))

  (defmethod font-glyph-metrics ((font native-font) char previous)
    "Return cached font-unit advance and predecessor kerning."
    (let* ((key (+ (char-code char)
                   (* char-code-limit (if previous
                                          (1+ (char-code previous)) 0))))
           (cache (native-font-metrics font))
           (metrics (gethash key cache)))
      (unless metrics
        (when (>= (hash-table-count cache) 4096) (clrhash cache))
        (setf metrics
              (native-make-glyph-metrics
               :advance (zpb-ttf:advance-width
                         (zpb-ttf:find-glyph char (native-font-loader font)))
               :kerning (if previous
                            (zpb-ttf:kerning-offset
                             previous char (native-font-loader font)) 0))
              (gethash key cache) metrics))
      (values (native-glyph-metrics-advance metrics)
              (native-glyph-metrics-kerning metrics))))

  (defmethod font-text-width ((font native-font) text)
    "Measure a string using glyph advances and pair kerning at the current size."
    (let ((previous nil)
          (width 0))
      (loop :for char :across text
            :do (multiple-value-bind (advance kerning)
                    (font-glyph-metrics font char previous)
                  (incf width (+ advance kerning)))
            (setf previous char))
      (* (native-scale-font font) width)))

  (defmethod font-wrap-text ((font native-font) text width)
    "Split TEXT into lines at newlines and spaces; NIL width preserves explicit breaks."
    (wrap-lines text width
                         (lambda (text start end)
                           (font-text-width font (subseq text start end)))))

  (defmethod font-glyph-polygons ((font native-font) char)
    "Flatten TrueType curves into shared, cached font-unit contours.
Copy the returned contours before modifying them."
    (let ((cached (gethash char (native-font-cache font)))
          (polygons nil))
      (when cached (return-from font-glyph-polygons cached))

      (zpb-ttf:do-contours
          (contour (zpb-ttf:find-glyph char (native-font-loader font)))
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
      (setf (gethash char (native-font-cache font))
            (coerce (nreverse polygons) 'contours)))))

(defmethod font-face ((font native-font) family weight)
  "Resolve a sans-serif or monospace face at normal or bold weight; reuse it until the owner is closed."
  (let ((owner (or (native-font-owner font) font))
        (index (+ (ecase family (:sans-serif 0) (:monospace 2))
                  (ecase weight (:normal 0) (:bold 1)))))
    (if (zerop index) owner
        ;; else
        (or (aref (native-font-faces owner) index)
            (let ((face
                   #+(or jscl lui-ecl-web)
                   (native-make-native-font :loader (native-font-loader owner)
                              :size (font-size owner)
                              :family family :weight weight)
                   #-(or jscl lui-ecl-web)
                   (font-open (native-resolve-face family weight)
                              (font-size owner))))
              (setf (native-font-owner face) owner
                    (aref (native-font-faces owner) index) face))))))
