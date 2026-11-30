(in-package #:%lui.example.daw-audio)

(cffi:define-foreign-library sdl-audio
    (:darwin (:or "libSDL2.dylib" (:framework "SDL2")))
  (:windows "SDL2.dll")
  (:unix (:or "libSDL2-2.0.so.0" "libSDL2.so")))

(defvar *library* nil "Lazily loaded SDL2 shared library.")

(cffi:defcstruct audio-spec
    (frequency :int) (format :uint16) (channels :uint8) (silence :uint8)
    (samples :uint16) (padding :uint16) (size :uint32)
    (callback :pointer) (userdata :pointer))
(cffi:defcfun ("SDL_SetMainReady" main-ready) :void)
(cffi:defcfun ("SDL_InitSubSystem" init-audio) :int (flags :uint32))
(cffi:defcfun ("SDL_QuitSubSystem" quit-audio) :void (flags :uint32))
(cffi:defcfun ("SDL_GetError" last-error) :string)
(cffi:defcfun ("SDL_OpenAudioDevice" open-device) :uint32
  (name :pointer) (capture :int) (desired :pointer) (obtained :pointer)
  (changes :int))
(cffi:defcfun ("SDL_CloseAudioDevice" close-device) :void (device :uint32))
(cffi:defcfun ("SDL_PauseAudioDevice" pause-device) :void
  (device :uint32) (pause :int))
(cffi:defcfun ("SDL_GetQueuedAudioSize" queued-size) :uint32 (device :uint32))
(cffi:defcfun ("SDL_QueueAudio" queue-audio) :int
  (device :uint32) (data :pointer) (length :uint32))


(defun open-player (song start end loop-p metronome)
  "Render dry stems and open a lazily loaded SDL2 queue without Lisp callbacks."
  (let ((player (prepare-player song start end loop-p metronome))
        (initialized nil)
        (success nil))
    (unwind-protect
         (progn
           (handler-case
               (or *library*
                   (setf *library*
                         (cffi:load-foreign-library
                          (or (uiop:getenv "LUI_DAW_AUDIO_LIBRARY") 'sdl-audio))))
             (error (condition)
               (error 'audio-error :message (format nil "Install SDL2 audio: ~A" condition))))
           (main-ready)
           (when (minusp (init-audio #x10))
             (error 'audio-error :message (last-error)))
           (setf initialized t)
           (cffi:with-foreign-object (spec '(:struct audio-spec))
             (dotimes (i (cffi:foreign-type-size '(:struct audio-spec)))
               (setf (cffi:mem-aref spec :uint8 i) 0))
             (cffi:with-foreign-slots
                 ((frequency format channels samples) spec (:struct audio-spec))
               (setf frequency (player-rate player)
                     format #+big-endian #x9120 #-big-endian #x8120
                     channels 1 samples 1024))
             (setf (player-device player)
                   (open-device (cffi:null-pointer) 0 spec (cffi:null-pointer) 0)))
           (unless (active-p player)
             (error 'audio-error :message (last-error)))
           (pump player song)
           (pause-device (player-device player) 0)
           (setf success t)
           player)
      (unless success
        (if (active-p player) (close-player player)
            (when initialized (quit-audio #x10)))))))

(defun queue-samples (device samples)
  "Copy one mixed block to the native SDL queue."
  (let ((count (length samples)))
    (cffi:with-foreign-object (buffer :float count)
      (dotimes (i count)
        (setf (cffi:mem-aref buffer :float i) (aref samples i)))
      (queue-audio device buffer (* count 4)))))
