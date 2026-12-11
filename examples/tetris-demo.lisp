(in-package #:%lui.example.tetris-demo)

(defun event-command (event)
  "Accept both backend command keys and ordinary printable input."
  (case (lui.protocols:event-kind event)
    ((:key :activate) (lui.protocols:event-key event))
    (:text
     (let ((text (lui.protocols:event-value event)))
       (when (and (stringp text) (= 1 (length text)))
         (lui.key:char->key (char-downcase (char text 0))))))))

(defun handle-command (game command backend)
  "Handle one command and return the current or restarted application model."
  (cond
    ((member command '(lui.key:q lui.key:escape))
     (lui.protocols:backend-request-close backend))
    ((or (eq command lui.key:r)
         (and (game-over-p game) (eq command lui.key:enter)))
     (return-from handle-command (new-game (game-random-state game))))
    ((eq command lui.key:p)
     (setf (game-paused-p game) (not (game-paused-p game))
           (game-elapsed game) 0
           (game-last-time game) (lui.protocols:backend-time backend)))
    ((not (or (game-paused-p game) (game-over-p game)))
     (case command
       (lui.key:left (move-piece game -1 0))
       (lui.key:right (move-piece game 1 0))
       (lui.key:down
        (when (move-piece game 0 1) (incf (game-score game))))
       ((lui.key:up lui.key:x) (rotate-piece game 1))
       (lui.key:z (rotate-piece game -1))
       (lui.key:space (hard-drop game)))))
  game)

(defun paint-box (renderer x y width height color &optional (alpha 1))
  "Paint one rectangle directly through the renderer protocol."
  (lui.protocols:renderer-shape renderer
                                (lui.protocols:box-make :x x :y y :width (max 0 width)
                                                        :height (max 0 height)) 0 color alpha)
  (values))

(defun paint-caption (renderer text x y &optional (color "#e2eaf4"))
  "Paint a baseline-aligned string without constructing a UI widget."
  (lui.protocols:renderer-paint-text renderer text x y color)
  (values))

(defun paint-graphical-game (game backend renderer)
  "Draw the board, ghost, preview and status directly on the current surface."
  (let* ((width (lui.protocols:backend-width backend))
         (height (lui.protocols:backend-height backend))
         (size (max 1 (min (/ (- width 200) 10) (/ (- height 100) 20))))
         (left 24)
         (top 58)
         (side (+ left (* 10 size) 24)))
    (paint-box renderer 0 0 width height "#0d1522")
    (paint-caption renderer "TETRIS / RAW BACKEND" left 28)
    (paint-caption renderer "No immediate or retained UI" left 46 "#8498b2")
    (labels ((cell (x y color &optional (alpha 1))
               (when (>= y 0)
                 (paint-box renderer (+ left (* x size)) (+ top (* y size))
                            (max 0 (- size 1)) (max 0 (- size 1)) color alpha))))
      (dotimes (y 20)
        (dotimes (x 10)
          (cell x y (aref *colors* (aref (game-board game) y x)))))
      (unless (game-over-p game)
        (map-piece (lambda (x y) (cell x y "#ffffff" 0.18))
                   (game-piece game) (game-rotation game)
                   (game-x game) (landing-row game))
        (map-piece (lambda (x y)
                     (cell x y (aref *colors* (1+ (game-piece game)))))
                   (game-piece game) (game-rotation game)
                   (game-x game) (game-y game))))
    (paint-caption renderer (format nil "Score  ~D" (game-score game)) side 80)
    (paint-caption renderer (format nil "Lines  ~D" (game-lines game)) side 106)
    (paint-caption renderer "Next" side 148)
    (map-piece (lambda (x y)
                 (paint-box renderer (+ side (* x 20)) (+ 164 (* y 20))
                            18 18 (aref *colors* (1+ (game-next game)))))
               (game-next game) 0 0 0)
    (loop :for text :in '("Arrows: move" "Up / X: rotate" "Z: rotate back"
                          "Space: drop" "P: pause" "R: restart" "Q / Esc: quit")
          :for y :from 272 :by 24
          :do (paint-caption renderer text side y "#aabbd0"))
    (when (or (game-paused-p game) (game-over-p game))
      (paint-box renderer left (+ top (* 8 size)) (* 10 size) (* 3 size)
                 "#0d1522" 0.92)
      (paint-caption renderer (if (game-over-p game) "GAME OVER / R TO RESTART"
                                  "PAUSED / P TO RESUME")
                     (+ left 8) (+ top (* 9.5 size)))))
  (values))

(defun paint-terminal-game (game cells)
  "Use uncursed's public cell operations on the raw terminal backend surface."
  (let* ((height (array-dimension cells 0))
         (width (array-dimension cells 1))
         (rect (uncursed:make-rect :x 0 :y 0 :rows height :cols width))
         (style (uncursed:make-style :fg #xe2eaf4 :bg #x0d1522)))
    (labels ((text (string x y &optional (ink style))
               (when (and (<= 0 x) (< x width) (<= 0 y) (< y height))
                 (uncursed:puts string (1+ y) (1+ x) rect ink cells)))
             (cell (x y color string)
               (when (>= y 0)
                 (text string (+ 1 (* 2 x)) (+ 2 y)
                       (uncursed:make-style
                        :fg (parse-integer color :start 1 :radix 16)
                        :bg #x0d1522)))))
      (text "TETRIS / RAW BACKEND" 1 0)
      (dotimes (y 20)
        (dotimes (x 10)
          (let ((value (aref (game-board game) y x)))
            (cell x y (aref *colors* value) (if (zerop value) ". " "[]")))))
      (unless (game-over-p game)
        (map-piece (lambda (x y) (cell x y "#60758f" "::"))
                   (game-piece game) (game-rotation game)
                   (game-x game) (landing-row game))
        (map-piece (lambda (x y)
                     (cell x y (aref *colors* (1+ (game-piece game))) "[]"))
                   (game-piece game) (game-rotation game)
                   (game-x game) (game-y game)))
      (text (format nil "Score: ~D" (game-score game)) 25 3)
      (text (format nil "Lines: ~D" (game-lines game)) 25 5)
      (text "Next" 25 7)
      (map-piece (lambda (x y)
                   (text "[]" (+ 25 (* 2 x)) (+ 9 y)
                         (uncursed:make-style
                          :fg (parse-integer
                               (aref *colors* (1+ (game-next game)))
                               :start 1 :radix 16)
                          :bg #x0d1522)))
                 (game-next game) 0 0 0)
      (loop :for string :in '("Arrows: move / Up: rotate" "Space: drop"
                              "P: pause / R: restart" "Q: quit")
            :for y :from 14 :by 2 :do (text string 25 y))
      (text (cond ((game-over-p game) "GAME OVER - R to restart")
                  ((game-paused-p game) "PAUSED - P to resume")
                  (t "Clear rows. Keep the stack low.")) 1 22)))
  (values))

(defun make-draw (&optional (game (new-game)))
  "Return a raw drawing callback; model, input and timing belong to this app."
  (lambda ()
    (let* ((backend lui.protocols:*active-backend*)
           (now (lui.protocols:backend-time backend))
           (renderer (lui.protocols:backend-renderer backend)))
      (loop :for event :across (lui.protocols:backend-input-events backend)
            :do (setf game (handle-command game (event-command event) backend)))
      (advance-game game (- now (or (game-last-time game) now)))
      (setf (game-last-time game) now)
      (etypecase renderer
        (lui.protocols:renderer (paint-graphical-game game backend renderer))
        (array (paint-terminal-game game renderer)))
      (unless (or (game-paused-p game) (game-over-p game))
        (lui.protocols:backend-request-frame backend (/ 1 60))))))

(defun main (&key backend (interactive t))
  "Play Tetris through raw host backends, with no immediate or retained UI.
Arrows move, Up/X and Z rotate, Space drops, P pauses, R restarts, Q quits.
The compact rules use seven-piece bags and simple horizontal wall kicks."
  (lui.protocols:backend-open (make-draw) :backend backend
                              :title "LUI Tetris - raw backend"
                              :interactive interactive))
