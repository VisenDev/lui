(in-package #:%lui.example.tetris-demo)

;; This file runs in its own process: accidentally loading UI must fail here.
(dolist (package '("LUI" "LUI.RETAINED"))
  (assert (null (find-package package))))

(let* ((game (make-game-state))
       (bag (loop :repeat 7 :collect (take-piece game))))
  (assert (equal '(0 1 2 3 4 5 6) (sort bag #'<))))

(dotimes (piece 7)
  (let ((before nil)
        (after nil))
    (map-piece (lambda (x y) (push (cons x y) before)) piece 0 0 0)
    (map-piece (lambda (x y) (push (cons x y) after)) piece 4 0 0)
    (assert (equal before after))
    (assert (= 4 (length (remove-duplicates before :test #'equal))))))

(let ((game (new-game)))
  (setf (game-piece game) 2 (game-rotation game) 1
        (game-x game) -1 (game-y game) 5)
  (assert (fits-p game -1 5 1))
  (assert (rotate-piece game -1))
  (assert (= 0 (game-x game)))
  (assert (not (move-piece game -1 0)))
  (let ((row (landing-row game)))
    (assert (fits-p game (game-x game) row (game-rotation game)))
    (assert (not (fits-p game (game-x game) (1+ row) (game-rotation game))))))

(let ((game (new-game)))
  (loop :for row :from 18 :to 19
        :do (dotimes (column 10) (setf (aref (game-board game) row column) 1)))
  (setf (aref (game-board game) 17 3) 6)
  (assert (= 2 (clear-lines game)))
  (assert (= 6 (aref (game-board game) 19 3)))
  (assert (zerop (aref (game-board game) 0 3)))
  (assert (= 300 (game-score game))))

(let ((game (new-game)))
  (loop :for row :from 16 :to 19
        :do (dotimes (column 9) (setf (aref (game-board game) row column) 1)))
  (setf (game-piece game) 0 (game-rotation game) 1
        (game-x game) 7 (game-y game) 16)
  (lock-piece game)
  (assert (= 4 (game-lines game)))
  (assert (= 800 (game-score game)))
  (assert (loop :for i :below 200 :always (zerop (row-major-aref
                                               (game-board game) i)))))

(let* ((game (new-game))
       (backend (lui.protocols:backend-create :raw nil)))
  (setf (game-paused-p game) t)
  (dotimes (tick 10) (advance-game game 1))
  (assert (zerop (game-y game)))
  (handle-command game lui.protocols:key-p backend)
  (dotimes (tick 3) (advance-game game 0.25))
  (assert (= 1 (game-y game)))
  (hard-drop game)
  (assert (plusp (game-score game)))
  (assert (not (game-over-p game)))
  (let ((restarted (handle-command game lui.protocols:key-r backend)))
    (assert (not (eq restarted game)))
    (assert (zerop (game-score restarted))))
  (handle-command game lui.protocols:key-q backend)
  (assert (lui.protocols:backend-close-requested-p backend)))

(let ((game (new-game)))
  (setf (aref (game-board game) 0 4) 1 (game-next game) 1)
  (spawn-piece game)
  (assert (game-over-p game)))

(assert (eq lui.protocols:key-space
            (event-command (lui.protocols:event-make :kind :text :value " "))))
(assert (eq lui.protocols:key-r
            (event-command (lui.protocols:event-make :kind :text :value "R"))))

(defstruct (recording-renderer (:include lui.protocols:renderer))
  (fills 0 :type integer)
  (text nil :type list))
(defmethod lui.protocols:renderer-polygons
    ((renderer recording-renderer) paths color alpha)
  (declare (ignore paths color alpha))
  (incf (recording-renderer-fills renderer)))
(defmethod lui.protocols:renderer-text
    ((renderer recording-renderer) font text x y color)
  (declare (ignore font x y color))
  (push text (recording-renderer-text renderer)))

(let* ((renderer (make-recording-renderer :font (lui.protocols:font-make)))
       (backend (lui.protocols:backend-create :raw renderer)))
  (lui.protocols:backend-update backend 720 520 (make-draw))
  (lui.protocols:backend-draw backend renderer)
  (assert (> (recording-renderer-fills renderer) 200))
  (assert (member "TETRIS / RAW BACKEND" (recording-renderer-text renderer)
                  :test #'equal))
  (assert (lui.protocols:backend-next-frame backend)))

;; Resizing below the board dimensions must clip rather than abort the loop.
(dolist (size '((1 1) (20 8) (80 24)))
  (paint-terminal-game (new-game)
    (lui.backend:terminal-make-buffer (first size) (second size))))

(let ((output (make-string-output-stream)))
  (let ((*standard-output* output))
    (main :backend :terminal :interactive nil))
  (assert (search "TETRIS / RAW BACKEND" (get-output-stream-string output))))
(assert (null (find-package "LUI")))
(assert (null (find-package "LUI.RETAINED")))
(format t "Tetris rules, raw rendering, terminal snapshot and UI isolation passed.~%")
