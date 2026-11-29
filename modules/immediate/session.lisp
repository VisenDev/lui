(defpackage #:%lui.session
  (:use #:cl #:%lui.fn)
  (:export #:*queries* #:query #:make-client #:*graphics-client*))
(in-package #:%lui.session)

(defvar *queries* (make-hash-table :test 'eq)
  "Optional surface-specific client queries.")

(fn (query t) ((context %lui.frame:context) (operation symbol) (arguments list))
  "Answer backend input and scheduling queries against immediate UI state."
  (case operation
    (:wait (apply #'%lui.frame:frame-wait context arguments))
    (:close (apply #'%lui.frame:accept-close-p context arguments))
    (:pending (apply #'%lui.frame:pending-input-context context arguments))
    (:text-input (%lui.widgets:text-field-focused-p context))
    (:activation (%lui.widgets:activation-focused-p context))
    (:cursor (apply #'%lui.widgets:cursor-at context arguments))
    (:frame-rate-limit
     (let ((%lui.frame:*context* context)) (%lui.frame:frame-rate-limit)))
    (:root (%lui.frame:context-root context))
    (:close-requested
     (setf (%lui.frame:context-close-requested-p context) (first arguments)))
    (:posted-events (%lui.frame:context-posted-events context))
    (:page-height (%lui.frame:context-height context))
    (:take-page-scroll
     (shiftf (%lui.frame:context-requested-page-top context) nil))
    (:page-viewport
     (setf (%lui.frame:context-page-height-p context) (first arguments)
           (%lui.frame:context-page-top context) (second arguments)))
    (:on-close (%lui.frame:context-on-close context))
    (otherwise
     (let ((query (gethash operation *queries*)))
       (when query (apply query context arguments))))))

(fn (make-client lui.session:client)
    ((create function) &optional ((paint (or null function)) nil))
  "Adapt immediate frames to a backend-owned session and update loop."
  (lui.session:make-client
   :create create
   :update (lambda (context width height draw events)
             (%lui.frame:call-with-frame context width height draw
                                         :events events))
   :paint paint :query #'query))

(defvar *graphics-client* nil "Immediate-mode graphical session adapter.")
