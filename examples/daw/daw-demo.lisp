(defpackage #:%lui.example.daw-demo
  (:use #:cl)
  (:import-from #:%lui.example.daw-state #:session #:make-session #:session-song #:session-track #:session-selected #:session-selection #:session-page #:session-octave #:session-duration #:session-velocity #:session-path #:session-port #:session-status #:session-player #:session-midi #:session-recorder #:session-started #:session-last-time #:session-scratch #:session-playhead #:session-play-start #:session-play-end #:session-play-loop-p #:session-cycle-p #:session-cycle-start #:session-cycle-end #:session-metronome-p #:session-snap #:session-view-bars #:session-tool #:session-undo #:session-redo #:session-dirty-p #:session-gesture #:session-pending #:session-pending-path #:session-close-after-save-p #:session-file-input #:session-devices #:session-device-index #:gesture #:make-gesture #:gesture-kind #:gesture-beat #:gesture-pitch #:gesture-end-beat #:gesture-end-pitch #:gesture-originals #:gesture-snapshot #:gesture-notes #:gesture-changed-p #:current-track #:recording-p #:playing-p #:editable-p #:checkpoint #:undo-edit #:redo-edit #:select-notes #:clear-selection #:delete-selected #:copy-selected #:paste-notes #:duplicate-selected #:quantize-selected #:move-selected #:set-note-property #:change-bars #:select-track #:reset-session-song #:snap-beat #:commit-gesture #:cancel-gesture #:edit-note #:push-history)
  (:import-from #:%lui.example.daw-model #:note #:song #:make-song #:make-track #:clone-track #:track-name #:track-notes #:track-volume #:track-muted-p #:track-solo-p #:track-wave #:song-tracks #:song-tempo #:song-beats #:note-start #:note-duration #:note-pitch #:note-velocity #:make-recorder #:midi-event #:finish-recording #:render-wav #:save-song #:load-song)
  (:export #:main #:draw #:make-session #:session-song #:session-track
           #:session-selected #:session-status #:close-session #:start-recording
           #:stop-recording #:drain-midi #:session-midi #:session-recorder
           #:session-path #:export-song #:play-song #:session-player #:session-scratch
           #:transport-position #:stop-player #:request-file-action
           #:request-session-close #:resolve-close #:resolve-file-confirmation
           #:update-transport #:request-track-removal #:resolve-track-removal))
(in-package #:%lui.example.daw-demo)

(defun elapsed (session)
  "Seconds since the transport's monotonic start."
  (/ (- (get-internal-real-time) (session-started session)) internal-time-units-per-second))

(defun output-path (session type)
  "Choose a project/export extension without shell interpolation."
  (make-pathname :type type
                 :defaults (if (plusp (length (session-path session)))
                               (pathname (session-path session))
                               (merge-pathnames "Untitled.lisp" (user-homedir-pathname)))))

#-lui-web
(defun scratch-path (session)
  "Allocate one private temporary WAV per window."
  (or (session-scratch session)
      (setf (session-scratch session)
            (uiop:with-temporary-file (:pathname path :keep t :type "wav") path))))

(defun run-action (session function)
  "Report file/device failures without losing the current project."
  (declare (values))
  (handler-case (funcall function)
    (error (condition) (setf (session-status session) (format nil "~A" condition))))
  (values))

(defun transport-position (session)
  "Read consumed audio frames, with device-buffer latency still approximate."
  (if (playing-p session)
      (%lui.example.daw-audio:position-beat (session-player session))
      (session-playhead session)))

(defun stop-player (session)
  "Pause at the consumed position and release the native audio device."
  (declare (values))
  (when (session-player session)
    (setf (session-playhead session) (transport-position session))
    (%lui.example.daw-audio:close-player (session-player session))
    (setf (session-player session) nil))
  (values))

(defun play-song (session)
  "Play from the cursor or cycle range; optionally include metronome clicks."
  (declare (values))
  (stop-player session)
  (let* ((loop-p (and (session-cycle-p session) (not (recording-p session))))
         (end (if loop-p (session-cycle-end session)
                  (song-beats (session-song session))))
         (start (if loop-p (session-cycle-start session) (session-playhead session))))
    (when (>= start end) (setf start 0))
    (launch-playback session start end loop-p)
    (setf (session-status session) "Playing. Volume and effects are live; note edits apply on the next Play."))
  (values))

(defun launch-playback (session start end loop-p)
  "Open a native stem mixer and establish the shared transport clock."
  (declare (values))
  (setf (session-player session)
        (%lui.example.daw-audio:open-player
         (session-song session) start end loop-p (session-metronome-p session))
        (session-play-start session) start (session-play-end session) end
        (session-play-loop-p session) loop-p
        (session-playhead session) start
        (session-started session) (get-internal-real-time))
  (values))

(defun export-song (session type &optional (path (output-path session type)))
  "Export the full mix, excluding transport metronome and cycle settings."
  (declare (values))
  (if (string= type "wav")
      (render-wav (session-song session) path)
      ;; else
      #+lui-web (error "MP3 export requires the native app; use WAV here.")
      #-lui-web
      (progn
        (render-wav (session-song session) (scratch-path session))
        (ensure-directories-exist path)
        (uiop:run-program
         (list "ffmpeg" "-nostdin" "-v" "error" "-y" "-i"
               (namestring (scratch-path session)) "-codec:a" "libmp3lame"
               "-q:a" "2" (namestring path))
         :output nil :error-output :string)))
  (lui.files:publish-file path)
  (setf (session-status session) (format nil "Exported ~A" path))
  (values))

(defun start-recording (session)
  "Record an undoable take on the selected track, starting at the cursor."
  (declare (values))
  (stop-player session)
  (when (>= (session-playhead session) (song-beats (session-song session)))
    (setf (session-playhead session) 0))
  ;; Prepare audio before opening MIDI; synthesis must not shift event timing.
  (launch-playback session (session-playhead session) (song-beats (session-song session)) nil)
  (let ((input (handler-case
                   (%lui.example.daw-midi:open-input (parse-integer (session-port session)))
                 (error (condition) (stop-player session) (error condition)))))
    (checkpoint session)
    (setf (session-midi session) input
          (session-recorder session)
          (make-recorder :track (current-track session)
                         :tempo (song-tempo (session-song session))
                         :offset (session-playhead session)
                         :beats (song-beats (session-song session)))
          (session-last-time session) 0
          (session-play-start session) (session-playhead session)
          (session-started session) (get-internal-real-time)
          (session-status session) "Recording over backing mix; new notes are not monitored."))
  (values))

(defun drain-midi (session)
  "Poll the native MIDI queue; no external interpreter or foreign-thread Lisp."
  (declare (values))
  (%lui.example.daw-midi:poll-input
   (session-midi session) (elapsed session)
   (lambda (seconds status data1 data2)
     (setf (session-last-time session) seconds)
     (midi-event (session-recorder session) seconds status data1 data2)))
  (values))

(defun stop-recording (session)
  "Flush pending MIDI, close held notes, and always free the native input."
  (declare (values))
  (when (session-midi session)
    (unwind-protect (drain-midi session)
      (%lui.example.daw-midi:close-input (session-midi session))
      (finish-recording (session-recorder session)
                        (max (session-last-time session) (elapsed session)))
      (setf (session-midi session) nil (session-recorder session) nil)
      (stop-player session)))
  (values))

(defun close-session (session)
  "Release input, playback and temporary audio even when the window errors."
  (declare (values))
  (unwind-protect (stop-recording session)
    (stop-player session)
    (%lui.example.daw-state:stop-preview session)
    (when (session-scratch session)
      (when (probe-file (session-scratch session))
        (delete-file (session-scratch session)))))
  (values))

(defun update-transport (session)
  "Update a visible playhead, poll MIDI, and handle natural completion."
  (declare (values))
  (when (playing-p session)
    (setf (session-playhead session) (transport-position session))
    (handler-case
        (unless (%lui.example.daw-audio:pump (session-player session) (session-song session))
          (stop-player session)
          (setf (session-status session) "Playback finished."))
      (error (condition)
        (when (recording-p session)
          (ignore-errors (stop-recording session)))
        (stop-player session)
        (error condition))))
  (when (recording-p session)
    (handler-case
        (progn
          (drain-midi session)
          (setf (session-playhead session)
                (min (song-beats (session-song session))
                     (+ (session-play-start session)
                        (* (elapsed session)
                           (/ (song-tempo (session-song session)) 60)))))
          (when (>= (session-playhead session) (song-beats (session-song session)))
            (stop-recording session)
            (setf (session-status session) "Recording finished.")))
      (error (condition) (ignore-errors (stop-recording session)) (error condition))))
  (values))

(defun toggle-play (session)
  "Space and the transport button share pause/resume behavior."
  (declare (values))
  (unless (recording-p session)
    (run-action session
                (lambda () (if (playing-p session) (stop-player session)
                               (play-song session)))))
  (values))

(defun cycle-control (session)
  "Allow cycle exit during playback without stopping or replacing the device."
  (declare (values))
  (let* ((old (session-cycle-p session))
         (new (lui:checkbox "Cycle" :id :cycle :value old :disabled-p (recording-p session))))
    (unless (eql old new)
      (setf (session-cycle-p session) new)
      (when (playing-p session)
        (%lui.example.daw-audio:set-cycle
         (session-player session) new (session-cycle-start session)
         (session-cycle-end session))
        (setf (session-play-loop-p session) new
              (session-play-end session)
              (if new (session-cycle-end session) (song-beats (session-song session)))))))
  (values))

(defun request-track-removal (session track)
  "Capture the intended track and ask before deleting any notes."
  (declare (values))
  (when (and (editable-p session)
             (> (length (song-tracks (session-song session))) 1))
    (cancel-gesture session)
    (setf (%lui.example.daw-state:session-pending-track session) track
          (session-pending session) :remove-track))
  (values))

(defun resolve-track-removal (session answer)
  "Cancel safely or delete the captured track as one undoable edit."
  (declare (values))
  (let* ((track (%lui.example.daw-state:session-pending-track session))
         (tracks (song-tracks (session-song session))))
    (when (and (eq answer :confirm) (find track tracks) (> (length tracks) 1))
      (checkpoint session)
      (setf (song-tracks (session-song session)) (delete track tracks))
      (select-track session (min (session-track session)
                                 (1- (length (song-tracks (session-song session)))))))
    (setf (session-pending session) nil
          (%lui.example.daw-state:session-pending-track session) nil))
  (values))

(defun track-removal-confirmation (session)
  "Require an explicit decision before removing a track and all its notes."
  (declare (values))
  (let ((answer (lui:confirm
                 (format nil "Delete track ~S and all its notes?"
                         (track-name (%lui.example.daw-state:session-pending-track session)))
                 :title "Delete track" :confirm-label "Delete track"
                 :cancel-label "Cancel")))
    (when answer (resolve-track-removal session answer)))
  (values))

(defun transport (session)
  "Keep transport buttons together and stack coherent setting groups on small screens."
  (declare (values))
  (let ((busy (or (recording-p session) (playing-p session))))
    (lui:toolbar (:collapse-width (lui:units 140))
      (lui:toolbar (:width (lui:fit))
        (when (lui:button "Rewind" :accessible-name "Return to start" :disabled-p (recording-p session))
          (stop-player session)
          (setf (session-playhead session) 0))
        (when (lui:button (if (playing-p session) "Pause" "Play")
                          :id :play :disabled-p (recording-p session))
          (toggle-play session))
        (when (lui:button "Stop" :id :stop)
          (run-action session
                      (lambda ()
                        (stop-recording session)
                        (stop-player session)
                        (setf (session-status session) "Stopped."))))
        (when (lui:button "Record" :accessible-name "Record MIDI" :disabled-p #+lui-web t #-lui-web busy)
          (run-action session (lambda () (start-recording session)))))
      (lui:toolbar (:collapse-width (lui:units 85))
        (lui:label (format nil "Bar ~D / Beat ~,2F"
                           (1+ (floor (session-playhead session) 4))
                           (1+ (mod (session-playhead session) 4))))
        (lui:toolbar (:width (lui:fit))
          (lui:label "Tempo")
          (let* ((old (song-tempo (session-song session)))
                 (value (round (lui:slider :value old :minimum 40 :maximum 240
                                           :step 1 :width (lui:units 10) :disabled-p busy))))
            (unless (= old value)
              (checkpoint session)
              (setf (song-tempo (session-song session)) value))
            (lui:label (format nil "~D BPM" value))))
        (lui:toolbar (:width (lui:fit))
          (cycle-control session)
          (setf (session-metronome-p session)
                (lui:checkbox "Click" :value (session-metronome-p session) :disabled-p busy))))))
  (values))

(defun history-controls (session)
  "Keep selection and history commands in the Edit menu."
  (declare (values))
  (let ((disabled (not (editable-p session)))
        (empty (zerop (length (session-selection session)))))
    (when (lui:menu-item "Undo" :id :undo :disabled-p
                         (or disabled (playing-p session) (zerop (length (session-undo session)))))
      (undo-edit session))
    (when (lui:menu-item "Redo" :id :redo :disabled-p
                         (or disabled (playing-p session) (zerop (length (session-redo session)))))
      (redo-edit session))
    (lui:hr)
    (when (lui:menu-item "Select all" :disabled-p disabled)
      (select-notes session (copy-seq (track-notes (current-track session)))))
    (when (lui:menu-item "Copy" :disabled-p empty) (copy-selected session))
    (when (lui:menu-item "Paste at cursor" :disabled-p disabled) (paste-notes session))
    (when (lui:menu-item "Duplicate" :disabled-p (or disabled empty)) (duplicate-selected session))
    (when (lui:menu-item "Quantize" :disabled-p (or disabled empty)) (quantize-selected session))
    (lui:hr)
    (when (lui:menu-item "Delete" :id :delete-note :disabled-p (or disabled empty))
      (delete-selected session)))
  (values))

(defun track-menu (session)
  "Group track creation and destructive actions away from the arrangement."
  (declare (values))
  (let* ((tracks (song-tracks (session-song session)))
         (disabled (or (not (editable-p session)) (>= (length tracks) 32))))
    (lui:menu "Add track" (:id :add-menu)
      (when (lui:menu-item "Instrument track" :id :add-track :disabled-p disabled)
        (checkpoint session)
        (vector-push-extend (make-track :name (format nil "Track ~D" (1+ (length tracks)))) tracks)
        (select-track session (1- (length tracks))))
      (when (lui:menu-item "Drum track" :id :add-drums :disabled-p disabled)
        (checkpoint session)
        (vector-push-extend (make-track :name "Drums" :wave :drums :volume 0.7) tracks)
        (select-track session (1- (length tracks)))
        (setf (%lui.example.daw-state:session-editor-p session) t)))
    (lui:hr)
    (track-context-menu session (current-track session)))
  (values))

(defun project-menu (session)
  "Present the project's command hierarchy in an optional native menu bar."
  (declare (values))
  (lui:menu-bar (:id :project-menu :native-p t)
    (lui:menu "File" (:id :file-menu) (file-menu session))
    (lui:menu "Edit" (:id :edit-menu) (history-controls session))
    (lui:menu "Track" (:id :track-menu) (track-menu session))
    (lui:menu "View" ()
      (when (lui:menu-item (if (%lui.example.daw-state:session-editor-p session)
                              "Hide note editor" "Show note editor"))
        (cancel-gesture session)
        (setf (%lui.example.daw-state:session-editor-p session)
              (not (%lui.example.daw-state:session-editor-p session))))
      (when (lui:menu-item (if (%lui.example.daw-state:session-effects-p session)
                              "Hide effects" "Show effects"))
        (setf (%lui.example.daw-state:session-effects-p session)
              (not (%lui.example.daw-state:session-effects-p session)))
        (when (%lui.example.daw-state:session-effects-p session)
          (setf (%lui.example.daw-state:session-editor-p session) t)))))
  (values))

(defun terminal-track-bars (session track index)
  "Keep keyboard-accessible bar buttons in terminal mode."
  (declare (values))
  (dotimes (bar (/ (song-beats (session-song session)) 4))
    (let ((count (count-if
                  (lambda (note)
                    (and (< (note-start note) (* 4 (1+ bar)))
                         (> (+ (note-start note) (note-duration note)) (* 4 bar))))
                  (track-notes track))))
      (when (lui:button (format nil "~D~A" (1+ bar) (if (plusp count) " +" ""))
                        :id bar :width (lui:units 8)
                        :accessible-name
                        (format nil "Bar ~D, ~D notes" (1+ bar) count)
                        :background (if (plusp count) "#286752" "#29313d")
                        :disabled-p (recording-p session))
        (%lui.example.daw-roll:navigate-lane session index (* 4 bar)))))
  (values))

(defun compact-name (name)
  "Keep track captions compact; the inspector retains the complete name."
  (if (> (length name) 20)
      (concatenate 'string (subseq name 0 19) "…")
      name))

(defun duplicate-track (session track)
  "Copy the requested track as one undoable edit and select its copy."
  (declare (values))
  (let ((tracks (song-tracks (session-song session))))
    (when (and (editable-p session) (find track tracks) (< (length tracks) 32))
      (checkpoint session)
      (let ((copy (clone-track track)))
        (setf (track-name copy)
              (concatenate 'string (track-name track) " copy"))
        (vector-push-extend copy tracks)
        (select-track session (1- (length tracks))))))
  (values))

(defun track-context-menu (session track)
  "Offer actions for the clicked track, independent of the current selection."
  (declare (values))
  (let* ((tracks (song-tracks (session-song session)))
         (index (position track tracks))
         (disabled (or (null index) (not (editable-p session)))))
    (when (lui:menu-item "Open editor" :id :track-menu-edit :disabled-p disabled)
      (select-track session index)
      (setf (%lui.example.daw-state:session-editor-p session) t))
    (when (lui:menu-item "Duplicate track" :id :track-menu-duplicate :disabled-p (or disabled (>= (length tracks) 32)))
      (duplicate-track session track))
    (lui:hr)
    (when (lui:menu-item (if (track-muted-p track) "Unmute track" "Mute track")
                         :id :track-menu-mute :disabled-p disabled)
      (checkpoint session)
      (setf (track-muted-p track) (not (track-muted-p track))))
    (when (lui:menu-item (if (track-solo-p track) "Unsolo track" "Solo track")
                         :id :track-menu-solo :disabled-p disabled)
      (checkpoint session)
      (setf (track-solo-p track) (not (track-solo-p track))))
    (lui:hr)
    (when (lui:menu-item "Remove track…" :id :track-menu-remove :disabled-p (or disabled (= (length tracks) 1)))
      (request-track-removal session track)))
  (values))

(defun track-header (session track index)
  "Group selection, mix controls and activity in a consistent track header."
  (declare (values))
  (lui:column (:id :track-header :width (lui:units 26)
                   :padding 4 :gap (lui:units 0.5f0)
                   :context-menu (lambda () (track-context-menu session track)))
    (when (lui:button (compact-name (track-name track)) :id :select-track :accessible-name (track-name track)
                      :width (lui:grow)
                      :background (if (= index (session-track session))
                                      "#36586b" "#343e4b")
                      :disabled-p (recording-p session))
      (select-track session index))
    (lui:row (:width (lui:grow) :gap (lui:units 0.5f0)
                     :cross-align :center)
      (let* ((busy (recording-p session))
             (muted (lui:checkbox "M" :value (track-muted-p track)
                                  :accessible-name "Mute track"
                                  :disabled-p busy))
             (solo (lui:checkbox "S" :value (track-solo-p track)
                                 :accessible-name "Solo track"
                                 :disabled-p busy)))
        (unless (and (eql muted (track-muted-p track))
                     (eql solo (track-solo-p track)))
          (checkpoint session)
          (setf (track-muted-p track) muted (track-solo-p track) solo)))
      (lui:label
       (if (and (or (playing-p session) (recording-p session))
                (%lui.example.daw-roll:track-active-p session track))
           "Playing" "")
       :width (lui:units 7) :foreground "#58c49c")))
  (values))

(defun track-strip (session track index)
  "Align each grouped header with its full-song lane."
  (declare (values))
  (lui:with-key track
    (lui:row (:id :track-strip :width (lui:grow) :gap 0
                  :cross-align :center)
      (track-header session track index)
      (if (lui:text-mode-p)
          (terminal-track-bars session track index)
          ;; else
          (%lui.example.daw-roll:draw-lane session track index))))
  (values))

(defun track-controls (session)
  "Rename, duplicate or remove tracks; keep the complete mix undoable."
  (declare (values))
  (let* ((track (current-track session))
         (tracks (song-tracks (session-song session)))
         (disabled (not (editable-p session))))
    (lui:toolbar ()
      (lui:label "Arrangement" :font-weight :bold)
      (lui:label (format nil "~D tracks" (length tracks)) :foreground "#96a4b5")
      (lui:spacer :width (lui:grow))
      (lui:label "Bars")
      (let ((bars (round (lui:slider :value (/ (song-beats (session-song session)) 4)
                                     :minimum 1 :maximum 32 :step 1 :width (lui:units 10)
                                     :disabled-p (or disabled (playing-p session))))))
        (change-bars session bars)
        (lui:label (write-to-string (/ (song-beats (session-song session)) 4)))))
    (lui:panel (:height (if (lui:text-mode-p) (lui:units 8)
                            (if (%lui.example.daw-state:session-editor-p session)
                                (+ 4 (* 72 (min 4 (length tracks))))
                                (lui:grow 216)))
                        :id :track-list :width (lui:grow) :scroll-p t :padding 2 :gap 0)
      (loop :for item :across (song-tracks (session-song session))
            :for index :from 0 :do (track-strip session item index))
      (unless (or (lui:text-mode-p) (%lui.example.daw-state:session-editor-p session))
        (%lui.example.daw-roll:draw-lane-space session)))
    (setf track (current-track session))
    (lui:panel (:id :track-inspector :width (lui:grow) :scroll-p nil
                    :padding (lui:units 0.75) :background "#202730")
     (lui:toolbar (:collapse-width (lui:units 140))
      (lui:row (:gap (lui:units 0.5) :cross-align :center)
        (lui:label "Name")
        (let ((name (lui:text-field :id :track-name :value (track-name track) :width (lui:units 20)
                                    :disabled-p disabled)))
          (unless (string= name (track-name track))
            (checkpoint session) (setf (track-name track) name))))
      (lui:row (:gap (lui:units 0.5) :cross-align :center)
        (lui:label (format nil "Track volume ~D%" (round (* 100 (track-volume track)))))
        (let ((volume (lui:slider :id :track-volume :value (track-volume track) :minimum 0 :maximum 1
                                  :step 0.01 :width (lui:units 12)
                                  :disabled-p disabled)))
          (unless (= volume (track-volume track))
            (checkpoint session) (setf (track-volume track) volume))))
      (lui:row (:gap (lui:units 0.5) :cross-align :center)
        (lui:label (format nil "Master volume ~D%"
                           (round (* 100 (%lui.example.daw-model:song-master-volume
                                          (session-song session))))))
        (let* ((song (session-song session))
               (old (%lui.example.daw-model:song-master-volume song))
               (volume (lui:slider :id :master-volume :value old
                                   :minimum 0 :maximum 1 :step 0.01
                                   :width (lui:units 12) :disabled-p disabled)))
          (unless (= old volume)
            (checkpoint session)
            (setf (%lui.example.daw-model:song-master-volume song) volume))))
      (lui:menu-bar (:width (lui:fit))
        (lui:menu (format nil "Sound: ~A" (string-capitalize (track-wave track)))
            (:id :sound-menu :disabled-p (or disabled (eq (track-wave track) :drums)))
          (dolist (wave '(:sine :triangle :organ))
            (when (lui:menu-item (string-capitalize wave) :id wave)
              (unless (eq wave (track-wave track))
                (checkpoint session)
                (setf (track-wave track) wave))))))))
  (values)))

(defun effect-controls (session)
  "Expose per-track distortion, low-pass cutoff/resonance and reverb live."
  (declare (values))
  (let ((track (current-track session))
        (disabled (not (editable-p session))))
    (lui:toolbar (:collapse-width (lui:units 130))
      (dolist (kind '(:distortion :cutoff :resonance :reverb))
        (lui:column (:id (list :effect kind) :width (lui:grow) :gap (lui:units 0.5f0))
          (let* ((old (ecase kind
                        (:distortion (%lui.example.daw-model:track-distortion track))
                        (:cutoff (%lui.example.daw-model:track-cutoff track))
                        (:resonance (%lui.example.daw-model:track-resonance track))
                        (:reverb (%lui.example.daw-model:track-reverb track))))
                 (cutoff (eq kind :cutoff))
                 (value (if cutoff (/ (log (/ old 40)) (log 500)) old)))
            (lui:label (if cutoff (format nil "Cutoff ~D Hz" (round old))
                           (format nil "~A ~D%" (string-capitalize kind) (round (* old 100)))))
            (multiple-value-bind (new changed)
                (lui:slider :id kind :value value :minimum 0 :maximum 1
                            :step 0.01 :width (lui:units 18) :disabled-p disabled)
              (when (and changed (/= new value))
                (checkpoint session)
                (ecase kind
                  (:distortion (setf (%lui.example.daw-model:track-distortion track) new))
                  (:cutoff (setf (%lui.example.daw-model:track-cutoff track)
                                 (min 20000 (* 40 (expt 500 new)))))
                  (:resonance (setf (%lui.example.daw-model:track-resonance track) new))
                  (:reverb (setf (%lui.example.daw-model:track-reverb track) new))))))))))
  (values))

(defun roll-toolbar (session)
  "Keep tools immediately available; group grid and view settings in menus."
  (declare (values))
  (lui:toolbar (:collapse-width (lui:units 100))
    (lui:toolbar (:width (lui:fit))
      (lui:label "Piano roll")
      (dolist (tool '(:draw :select :erase))
        (when (lui:tab (string-capitalize tool) :selected-p (eq tool (session-tool session))
                       :id tool :disabled-p (not (editable-p session)))
          (cancel-gesture session)
          (setf (session-tool session) tool))))
    (lui:menu-bar (:width (lui:fit))
      (lui:menu (format nil "Grid 1/~D" (/ 4 (session-snap session))) (:id :grid-menu)
        (dolist (snap '(1 1/2 1/4 1/8))
          (when (lui:menu-item (format nil "1/~D note" (/ 4 snap)) :id snap)
            (setf (session-snap session) snap))))
      (lui:menu (format nil "View ~D bars" (session-view-bars session)) (:id :roll-view-menu)
        (lui:menu "Visible bars" ()
          (dolist (bars '(1 2 4))
            (when (lui:menu-item (format nil "~D bars" bars) :id bars)
              (setf (session-view-bars session) bars))))
        (lui:menu "Octave" ()
          (loop :for octave :from -1 :to 8 :do
            (when (lui:menu-item (format nil "Octave ~D" octave) :id octave)
              (setf (session-octave session) octave))))
        (lui:hr)
        (when (lui:menu-item "Loop view" :disabled-p (or (playing-p session) (recording-p session)))
          (setf (session-cycle-p session) t
                (session-cycle-start session) (* 4 (session-page session))
                (session-cycle-end session)
                (min (song-beats (session-song session))
                     (+ (* 4 (session-page session)) (* 4 (session-view-bars session))))))))
    (%lui.example.daw-drums:bar-navigation session "Bar"))
  (values))

(defun note-editor (session)
  "Edit insertion defaults or the primary selection's exact properties."
  (declare (values))
  (let ((note (session-selected session))
        (disabled (not (editable-p session))))
    (lui:toolbar (:collapse-width (lui:units 100))
      (lui:toolbar (:collapse-width (lui:units 55))
        (lui:label (if note "Note" "New note"))
        (lui:label "Length")
        (let ((duration (lui:slider :value (if note (note-duration note)
                                               (session-duration session))
                                    :minimum (if note (min (session-snap session)
                                                           (note-duration note))
                                                 (session-snap session))
                                    :maximum (if note (song-beats (session-song session)) 4)
                                    :step (session-snap session) :width (lui:units 14)
                                    :disabled-p disabled)))
          (if note (set-note-property session :duration duration)
              (setf (session-duration session) duration))
          (lui:label (format nil "~,2F beats" duration))))
      (lui:toolbar (:collapse-width (lui:units 55))
        (lui:label "Velocity")
        (let ((velocity (round (lui:slider :value (if note (note-velocity note)
                                                      (session-velocity session))
                                           :minimum 1 :maximum 127 :step 1
                                           :width (lui:units 12) :disabled-p disabled))))
          (if note (set-note-property session :velocity velocity)
              (setf (session-velocity session) velocity)))
        (when note
          (lui:label (%lui.example.daw-roll:pitch-name (note-pitch note)))
          (lui:label (format nil "Start ~,2F" (note-start note)))))))
  (values))

(defun perform-file-action (session action &optional path)
  "Execute an action, committing the selected path only after successful I/O."
  (declare (values))
  (ecase action
    (:new (reset-session-song session (make-song))
          (vector-push-extend (make-track :name "Keys") (song-tracks (session-song session)))
          (setf (session-path session) ""
                (session-status session) "New project."))
    (:load (let ((song (load-song path)))
             (reset-session-song session song)
             (setf (session-path session) (namestring path)
                   (session-status session) "Project loaded.")))
    ((:save :save-as)
     (let ((path (or path
                     (let ((current (pathname (session-path session))))
                       (if (pathname-type current) current
                           (output-path session "lisp"))))))
       (save-song (session-song session) path)
       (lui.files:publish-file path)
       (setf (session-path session) (namestring path)
             (session-dirty-p session) nil
             (session-status session) "Project saved.")))
    (:wav (export-song session "wav" path))
    (:mp3 (export-song session "mp3" path)))
  (when (and (member action '(:save :save-as))
             (session-close-after-save-p session))
    (setf (session-close-after-save-p session) nil)
    (lui:request-close))
  (values))

(defun prepare-file-action (session action)
  "Choose a path asynchronously and confirm destructive changes before I/O."
  (declare (values))
  (labels ((receive (path)
             (when (eq (session-pending session) :file-picker)
               (setf (session-pending session) nil))
             (run-action session
                         (lambda ()
                           (cond
                             ((and (not (eq action :new)) (null path))
                              (setf (session-close-after-save-p session) nil))
                             ((if (member action '(:new :load))
                                  (session-dirty-p session)
                                  (probe-file path))
                              (setf (session-pending session) action
                                    (session-pending-path session) path))
                             (t (perform-file-action session action path)))))))
    (if (eq action :new)
        (receive nil)
        ;; else
        (let* ((type (case action (:wav "wav") (:mp3 "mp3") (t "lisp")))
               (title (ecase action (:load "Open project")
                             (:save-as "Save project as") (:wav "Export WAV")
                             (:mp3 "Export MP3"))))
          (if (eq lui:*backend* :terminal)
              (receive (make-pathname :type type :defaults (session-file-input session)))
              ;; else
              (progn
                (setf (session-pending session) :file-picker)
                (handler-case
                    (lui.files:request-file
                     (eq action :load) title (output-path session type) type
                     #'receive)
                  (error (condition) (setf (session-pending session) nil) (error condition))))))))
  (values))

(defun request-file-action (session action)
  "Save an established project directly; choose paths for all other I/O."
  (declare (values))
  (run-action session
              (lambda ()
                (if (and (eq action :save) (plusp (length (session-path session))))
                    (perform-file-action session :save)
                    ;; else
                    (prepare-file-action session (if (eq action :save) :save-as action)))))
  (values))

(defun resolve-file-confirmation (session answer)
  "Apply or cancel a selected file operation without losing its destination."
  (declare (values))
  (let ((action (session-pending session))
        (path (session-pending-path session)))
    (setf (session-pending session) nil (session-pending-path session) nil)
    (if (eq answer :confirm)
        (run-action session (lambda () (perform-file-action session action path)))
        ;; else
        (setf (session-close-after-save-p session) nil)))
  (when (session-close-after-save-p session)
    (setf (session-close-after-save-p session) nil
          (session-pending session) :close))
  (values))

(defun request-session-close (session)
  "Stop transport and veto closing while unsaved changes need a decision."
  (cancel-gesture session)
  (run-action session
              (lambda ()
                (unwind-protect
                     (when (recording-p session) (stop-recording session))
                  (stop-player session))))
  (if (session-dirty-p session)
      (progn (setf (session-pending session) :close) nil)
      t))

(defun resolve-close (session answer)
  "Keep the project open on cancellation or save failure; close after success."
  (declare (values))
  (case answer
    (:cancel (setf (session-pending session) nil
                   (session-close-after-save-p session) nil))
    (:alternate
     (setf (session-dirty-p session) nil (session-pending session) nil
           (session-close-after-save-p session) nil)
     (lui:request-close))
    (:confirm
     (setf (session-pending session) nil
           (session-close-after-save-p session) t)
     (request-file-action session :save)
     (when (and (session-close-after-save-p session)
                (null (session-pending session)))
       (setf (session-pending session) :close))))
  (values))

(defun close-confirmation (session)
  "Offer Save, Discard and Cancel without losing edits after a failed save."
  (declare (values))
  (let ((answer (lui:confirm
                 (format nil "Save changes before closing?~%~A~%~A"
                         (output-path session "lisp") (session-status session))
                 :title "Unsaved project" :confirm-label "Save"
                 :alternate-label "Discard" :cancel-label "Cancel")))
    (when answer (resolve-close session answer)))
  (values))

(defun file-menu (session)
  "Organize project files and nested export choices without a permanent button row."
  (declare (values))
  (let ((disabled (or (playing-p session) (recording-p session) (session-pending session))))
    (dolist (action '(:new :load :save :save-as))
      (when (lui:menu-item (ecase action (:new "New") (:load "Open…")
                                    (:save "Save") (:save-as "Save As…"))
                           :id action :disabled-p disabled)
        (request-file-action session action)))
    (lui:hr)
    (lui:menu "Export" (:id :export-menu :disabled-p disabled)
      (when (lui:menu-item "Export WAV…" :id :wav) (request-file-action session :wav))
      #-lui-web
      (when (lui:menu-item "Export MP3…" :id :mp3) (request-file-action session :mp3))))
  (values))

(defun file-controls (session)
  "Keep terminal file destinations and pending confirmation available outside menus."
  (declare (values))
  (when (eq lui:*backend* :terminal)
    (setf (session-file-input session)
          (lui:text-field :id :file-destination :value (session-file-input session)
                          :width (lui:units 30))))
  (when (and (session-pending session)
             (member (session-pending session) '(:new :load :save :save-as :wav :mp3)))
    (let ((result (lui:confirm
                   (if (member (session-pending session) '(:new :load))
                       "Discard unsaved changes to this project?"
                       (format nil "Replace the existing file?~%~A" (session-pending-path session)))
                   :confirm-label "Continue" :cancel-label "Cancel")))
      (when result
        (resolve-file-confirmation session result))))
  (values))

(defun midi-controls (session)
  "List native input devices by name and select one without guessing indices."
  (declare (values))
  (lui:toolbar (:collapse-width (lui:units 140))
    (lui:toolbar (:collapse-width (lui:units 65))
      (lui:label "MIDI")
      (when (lui:button "Refresh devices" :disabled-p (recording-p session))
        (run-action session
                    (lambda ()
                      (setf (session-devices session) (%lui.example.daw-midi:list-inputs)
                            (session-device-index session) 0 (session-port session) "0")
                      (when (zerop (length (session-devices session)))
                        (setf (session-status session) "No MIDI input devices found."))))))
    (lui:toolbar (:collapse-width (lui:units 65))
      (let ((devices (session-devices session)))
        (if (plusp (length devices))
            (when (lui:button (format nil "~D/~D ~A" (1+ (session-device-index session))
                                      (length devices)
                                      (aref devices (session-device-index session)))
                              :width (lui:grow) :disabled-p (recording-p session))
              (setf (session-device-index session)
                    (mod (1+ (session-device-index session)) (length devices))
                    (session-port session) (write-to-string (session-device-index session))))
            ;; else
            (setf (session-port session)
                  (lui:text-field :value (session-port session) :width (lui:units 4)
                                  :disabled-p (recording-p session)))))
      ))
  (lui:label "Record selected track from cursor. Native RtMidi; no live monitoring."
             :width (lui:grow))
  (values))

(defun save-shortcut-p (session)
  "Remember Save before fields consume input; perform it after model updates."
  (and (not (or (session-pending session) (playing-p session) (recording-p session)))
       (loop :for event :across (lui:events-for (lui:focused-widget))
             :thereis (lui:event-shortcut-p event lui.key:s :primary t))))

(defun session-footer (session)
  "Keep status visible and reveal optional MIDI setup and instructions on demand."
  (declare (values))
  (let ((details nil))
    (lui:row (:width (lui:grow) :gap (lui:units 0.5f0) :cross-align :center)
      (setf details (lui:checkbox #+lui-web "Help" #-lui-web "MIDI & Help" :id :daw-details))
      (lui:label (session-status session) :id :session-status :width (lui:grow)))
    (when details
      (lui:label
       "Click a track lane to open its editor. Use Close editor to return to the arrangement."
       :width (lui:grow))
      (lui:label
       "Draw notes in empty space. Drag to move; drag the edge to resize. Right-click deletes."
       :width (lui:grow))
      (lui:label
       "Roll: Space, Delete, arrows, Q. Ctrl/Cmd+A/C/V/D; Z undo, Shift+Z redo."
       :width (lui:grow))
      (lui:label "Ctrl/Cmd+S saves. Closing asks about unsaved changes." :width (lui:grow))
      #-lui-web (midi-controls session)
      #+lui-web
      (progn
        (lui:label "Save downloads a project file. Open imports it. Download your changes before leaving this page."
                   :width (lui:grow))
        (lui:label "Browser edition: WAV export; MIDI recording and MP3 export require the native app."
                   :width (lui:grow)))))
  (values))

(defun draw (session)
  "Draw an arrangement overview and direct-manipulation piano-roll editor."
  (declare (values))
  (run-action session
              (lambda ()
                (when (lui.files:poll-files) (lui:request-frame 0.1))))
  (let ((save-p (save-shortcut-p session)))
    (%lui.example.daw-state:update-preview session)
    (run-action session (lambda () (update-transport session)))
    (lui:with-toolkit (lui.toolkit:qt)
      (lui:with-palette (:dark)
       (lui:with-palette ((lui:make-palette :accent "#63cbb2" :selection "#294c50"))
        (lui:panel (:id :daw-page :width (lui:grow) :height (lui:grow) :scroll-p t
                        :padding (lui:units 1) :gap (lui:units 0.5))
          (lui:toolbar (:collapse-width (lui:units 75))
            (lui:label "POCKET STUDIO" :font-weight :bold)
            (project-menu session)
            (lui:label (format nil "~A~A"
                               (if (plusp (length (session-path session)))
                                   (file-namestring (session-path session)) "Untitled project")
                               (if (session-dirty-p session) " (unsaved)" ""))
                       :width (lui:grow) :foreground "#96a4b5"))
          (lui:hr)
          (transport session)
          (lui:hr)
          (track-controls session)
          (when (%lui.example.daw-state:session-editor-p session)
            (lui:toolbar (:collapse-width (lui:units 85))
              (lui:label (compact-name (track-name (current-track session))) :font-weight :bold)
              (lui:label (format nil "~D selected" (length (session-selection session)))
                         :foreground "#96a4b5")
              (lui:spacer :width (lui:grow))
              (when (lui:button "Close editor" :id :close-editor :accessible-name "Close note editor")
                (%lui.example.daw-state:cancel-gesture session)
                (setf (%lui.example.daw-state:session-editor-p session) nil
                      (session-status session) "Click a track lane to open its editor.")))
            (if (%lui.example.daw-drums:drum-track-p session)
                (%lui.example.daw-drums:draw session)
                ;; else
                (progn
                  (roll-toolbar session)
                  (when (%lui.example.daw-roll:draw session) (toggle-play session))
                  (note-editor session)))
            (when (%lui.example.daw-state:session-effects-p session)
              (effect-controls session)))
          (file-controls session)
          (lui:hr)
          (session-footer session)))))
    (when save-p
      (request-file-action session :save)
      (lui:request-frame)))
  (when (eq (session-pending session) :close)
    (close-confirmation session))
  (when (eq (session-pending session) :remove-track)
    (track-removal-confirmation session))
  (when (plusp (length (lui:activated-ids))) (lui:request-frame))
  (when (or (playing-p session) (recording-p session)
            (%lui.example.daw-state:session-preview session))
    (lui:request-frame 0.03))
  (values))

(defun main (&key (interactive t))
  "Run natively with make daw-demo; make daw-web-build builds the browser edition.
Native MIDI uses RtMidi and native playback uses SDL2 audio.
The browser uses Web Audio and project/WAV downloads, without MIDI or MP3.
The editor supports drag/marquee/resize, right-click deletion, undo/redo,
quantization, track duplication, variable song lengths and cycle playback.
Play snapshots notes and streams synthesis; gains and effects stay live.
The playhead is approximate, not sample synchronized.
Recording plays the backing mix and optional click, without live monitoring."
  (let ((session (make-session)))
    (unwind-protect
         (lui:run (lambda () (draw session)) :title "LUI Pocket Studio"
                  :interactive interactive :max-fps 30
                  :on-close (lambda () (request-session-close session))
                  :width (unless (eq lui:*backend* :terminal) 1200)
                  :height (unless (eq lui:*backend* :terminal) 880))
      (close-session session))))
