(defpackage #:%lui.example.tetris-demo
  (:use #:cl)
  (:export #:main))
(in-package #:%lui.example.tetris-demo)

(defparameter *shapes*
  #(#((0 . 1) (1 . 1) (2 . 1) (3 . 1))
    #((1 . 0) (2 . 0) (1 . 1) (2 . 1))
    #((1 . 0) (0 . 1) (1 . 1) (2 . 1))
    #((1 . 0) (2 . 0) (0 . 1) (1 . 1))
    #((0 . 0) (1 . 0) (1 . 1) (2 . 1))
    #((0 . 0) (0 . 1) (1 . 1) (2 . 1))
    #((2 . 0) (0 . 1) (1 . 1) (2 . 1)))
  "The seven tetrominoes in their spawn orientation.")

(defparameter *colors*
  #("#172638" "#53d8ed" "#f5ce59" "#b88afa" "#6edb9a"
    "#ef7d8e" "#7a9df5" "#eea766"))

(defstruct (game (:constructor make-game-state))
  "Application-owned board, seven-piece bag, and gravity clock."
  (board (make-array '(20 10) :element-type '(unsigned-byte 4)
                             :initial-element 0)
         :type (simple-array (unsigned-byte 4) (20 10)))
  (bag (make-array 7 :element-type '(unsigned-byte 4)
                    :initial-contents '(0 1 2 3 4 5 6))
       :type (simple-array (unsigned-byte 4) (7)))
  (bag-index 7 :type (integer 0 7))
  (random-state (make-random-state t) :type random-state)
  (piece 0 :type (integer 0 6))
  (next 0 :type (integer 0 6))
  (rotation 0 :type (integer 0 3))
  (x 3 :type integer)
  (y 0 :type integer)
  (score 0 :type (integer 0))
  (lines 0 :type (integer 0))
  (paused-p nil :type boolean)
  (over-p nil :type boolean)
  (elapsed 0 :type real)
  (last-time nil :type (or null real)))

(defun take-piece (game)
  "Draw from a shuffled bag containing each tetromino exactly once."
  (when (= 7 (game-bag-index game))
    (loop :for i :from 6 :downto 1
          :for j := (random (1+ i) (game-random-state game))
          :do (rotatef (aref (game-bag game) i) (aref (game-bag game) j)))
    (setf (game-bag-index game) 0))
  (prog1 (aref (game-bag game) (game-bag-index game))
    (incf (game-bag-index game))))

(defun map-piece (function piece rotation x y)
  "Visit the four occupied board coordinates of a piece."
  (loop :for point :across (aref *shapes* piece)
        :do (let ((dx (car point))
                  (dy (cdr point))
                  (edge (if (zerop piece) 3 2)))
              (unless (= piece 1)
                (dotimes (turn rotation)
                  (psetf dx (- edge dy) dy dx)))
              (funcall function (+ x dx) (+ y dy))))
  (values))

(defun fits-p (game x y rotation)
  "Allow cells above the board, but reject walls, floor and occupied cells."
  (block check
    (map-piece (lambda (column row)
                 (unless (and (<= 0 column 9) (< row 20)
                              (or (minusp row)
                                  (zerop (aref (game-board game) row column))))
                   (return-from check nil)))
               (game-piece game) rotation x y)
    t))

(defun spawn-piece (game)
  "Advance the preview and end the game if the spawn position is blocked."
  (setf (game-piece game) (game-next game)
        (game-next game) (take-piece game)
        (game-x game) 3
        (game-y game) 0
        (game-rotation game) 0
        (game-elapsed game) 0
        (game-over-p game) (not (fits-p game 3 0 0)))
  (values))

(defun new-game (&optional (random-state (make-random-state t)))
  "Create an empty board and two pieces, optionally with a repeatable RNG."
  (let ((game (make-game-state :random-state random-state)))
    (setf (game-next game) (take-piece game))
    (spawn-piece game)
    game))

(defun clear-lines (game)
  "Compact non-full rows downward, including adjacent completed rows."
  (let ((destination 19)
        (cleared 0))
    (loop :for row :from 19 :downto 0
          :do (if (loop :for column :below 10
                        :always (plusp (aref (game-board game) row column)))
                  (incf cleared)
                  ;; else
                  (progn
                    (dotimes (column 10)
                      (setf (aref (game-board game) destination column)
                            (aref (game-board game) row column)))
                    (decf destination))))
    (loop :for row :from 0 :to destination
          :do (dotimes (column 10)
                (setf (aref (game-board game) row column) 0)))
    (incf (game-score game)
          (* (aref #(0 100 300 500 800) cleared)
             (1+ (floor (game-lines game) 10))))
    (incf (game-lines game) cleared)
    cleared))

(defun lock-piece (game)
  "Store the current piece, clear rows, and spawn unless it tops out."
  (map-piece (lambda (x y)
               (if (minusp y)
                   (setf (game-over-p game) t)
                   ;; else
                   (setf (aref (game-board game) y x)
                         (1+ (game-piece game)))))
             (game-piece game) (game-rotation game)
             (game-x game) (game-y game))
  (unless (game-over-p game)
    (clear-lines game)
    (spawn-piece game))
  (values))

(defun move-piece (game dx dy)
  "Move only if all four destination cells are available."
  (when (fits-p game (+ (game-x game) dx) (+ (game-y game) dy)
                (game-rotation game))
    (incf (game-x game) dx)
    (incf (game-y game) dy)
    t))

(defun rotate-piece (game direction)
  "Rotate with small horizontal wall kicks; this demo does not implement SRS."
  (let ((rotation (mod (+ (game-rotation game) direction) 4)))
    (dolist (offset '(0 -1 1 -2 2))
      (when (fits-p game (+ (game-x game) offset) (game-y game) rotation)
        (incf (game-x game) offset)
        (setf (game-rotation game) rotation)
        (return t)))))

(defun landing-row (game)
  "Find the ghost/hard-drop row without changing the active piece."
  (loop :for row :from (game-y game)
        :while (fits-p game (game-x game) (1+ row) (game-rotation game))
        :finally (return row)))

(defun hard-drop (game)
  "Drop, score the traveled rows, and lock immediately."
  (let ((row (landing-row game)))
    (incf (game-score game) (* 2 (- row (game-y game))))
    (setf (game-y game) row)
    (lock-piece game))
  (values))

(defun advance-game (game delta)
  "Advance gravity with a bounded delta so resuming never fast-forwards."
  (unless (or (game-paused-p game) (game-over-p game))
    (incf (game-elapsed game) (max 0 (min delta 0.25)))
    (let ((interval (max 0.08 (* 0.65 (expt 0.85
                                         (floor (game-lines game) 10))))))
      (loop :while (>= (game-elapsed game) interval)
            :do (decf (game-elapsed game) interval)
                (unless (move-piece game 0 1)
                  (lock-piece game)
                  (return)))))
  (values))
