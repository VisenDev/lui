(in-package #:%lui.example.daw-audio)

(defun queued-size (device)
  "Read the remaining scheduled mono samples as bytes, matching SDL's queue."
  (round (%lui.example.daw-web:operation 1 device)))

(defun close-device (device)
  "Stop and disconnect every scheduled source for this player."
  (%lui.example.daw-web:operation 2 device)
  (values))

(defun quit-audio (flags)
  "The page owns its shared AudioContext; closing a player leaves it reusable."
  (declare (ignore flags))
  (values))

(defun last-error ()
  "Return the browser adapter's latest failure message."
  (%lui.example.daw-web:result-text))

(defun queue-samples (device samples)
  "Schedule one mixed block without retaining a pointer into Lisp memory."
  (%lui.example.daw-web:queue-samples device samples))

(defun open-player (song start end loop-p metronome)
  "Use the shared Lisp synthesizer and live mixer with a Web Audio queue."
  (let ((player (prepare-player song start end loop-p metronome :rate 22050)))
    (setf (player-device player)
          (round (%lui.example.daw-web:operation 0 (player-rate player)))
          (player-queue-frames player) 8192)
    (unless (active-p player) (error 'audio-error :message (last-error)))
    (handler-case (progn (pump player song) player)
      (error (condition) (close-player player) (error condition)))))
