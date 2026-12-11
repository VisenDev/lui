(lui.protocols:defenum #:key
  (:package #:lui.key
    (:use #:cl)
    (:import-from #:lui.protocols #:fn)
    (:export #:char->key #:key->char))
  (:documentation
    "A keyboard key or semantic editor command, independent of the backend.")
  (:member-documentation "The ~A key.")
  (:members
    #:quote #:comma #:minus #:period #:slash #:semicolon #:equal
    #:zero #:one #:two #:three #:four #:five #:six #:seven #:eight #:nine
    #:a #:b #:c #:d #:e #:f #:g #:h #:i #:j #:k #:l #:m
    #:n #:o #:p #:q #:r #:s #:t #:u #:v #:w #:x #:y #:z
    #:left-bracket #:backslash #:right-bracket #:backtick #:space
    #:escape #:enter #:tab #:backspace #:insert #:delete
    #:right #:left #:down #:up #:page-up #:page-down #:home #:end
    #:caps-lock #:scroll-lock #:num-lock #:print-screen #:pause
    #:f1 #:f2 #:f3 #:f4 #:f5 #:f6 #:f7 #:f8 #:f9 #:f10 #:f11 #:f12
    #:left-shift #:right-shift #:left-control #:right-control
    #:left-alt #:right-alt #:left-super #:right-super
    #:left-meta #:right-meta #:left-hyper #:right-hyper #:kb-menu
    #:keypad-0 #:keypad-1 #:keypad-2 #:keypad-3 #:keypad-4
    #:keypad-5 #:keypad-6 #:keypad-7 #:keypad-8 #:keypad-9
    #:keypad-decimal #:keypad-divide #:keypad-multiply
    #:keypad-subtract #:keypad-add #:keypad-enter #:keypad-equal
    (#:shift-left "The SHIFT-LEFT key command.")
    (#:shift-right "The SHIFT-RIGHT key command.")
    (#:shift-home "The SHIFT-HOME key command.")
    (#:shift-end "The SHIFT-END key command.")
    (#:word-left "The WORD-LEFT key command.")
    (#:word-right "The WORD-RIGHT key command.")
    (#:shift-word-left "The SHIFT-WORD-LEFT key command.")
    (#:shift-word-right "The SHIFT-WORD-RIGHT key command.")
    (#:select-all "The SELECT-ALL key command.")
    (#:copy "The COPY key command.")
    (#:kill-end "The KILL-END key command.")
    (#:kill-start "The KILL-START key command.")
    (#:kill-word "The KILL-WORD key command.")
    (#:kill-word-forward "The KILL-WORD-FORWARD key command.")
    (#:yank "The YANK key command.")
    (#:transpose "The TRANSPOSE key command.")
    (#:backward "Reverse keyboard focus traversal.")
    (#:paste "Paste text from the system clipboard.")))
