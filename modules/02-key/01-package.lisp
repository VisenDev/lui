(defpackage #:lui.key
  (:use #:cl)
  (:shadow #:quote #:equal #:t #:space #:delete)
  (:import-from #:lui.protocols #:fn)
  (:export #:quote #:comma #:minus #:period #:slash
           #:zero #:one #:two #:three #:four
           #:five #:six #:seven #:eight #:nine
           #:semicolon #:equal #:a #:b #:c
           #:d #:e #:f #:g #:h
           #:i #:j #:k #:l #:m
           #:n #:o #:p #:q #:r
           #:s #:t #:u #:v #:w
           #:x #:y #:z #:left-bracket #:backslash
           #:right-bracket #:backtick #:space #:escape #:enter
           #:tab #:backspace #:insert #:delete #:right
           #:left #:down #:up #:page-up #:page-down
           #:home #:end #:caps-lock #:scroll-lock #:num-lock
           #:print-screen #:pause #:f1 #:f2 #:f3
           #:f4 #:f5 #:f6 #:f7 #:f8
           #:f9 #:f10 #:f11 #:f12 #:left-shift
           #:right-shift #:left-control #:right-control #:left-alt #:right-alt
           #:left-super #:right-super #:left-meta #:right-meta #:left-hyper
           #:right-hyper #:kb-menu #:keypad-0 #:keypad-1 #:keypad-2
           #:keypad-3 #:keypad-4 #:keypad-5 #:keypad-6 #:keypad-7
           #:keypad-8 #:keypad-9 #:keypad-decimal #:keypad-divide #:keypad-multiply
           #:keypad-subtract #:keypad-add #:keypad-enter #:keypad-equal #:shift-left
           #:shift-right #:shift-home #:shift-end #:word-left #:word-right
           #:shift-word-left #:shift-word-right #:select-all #:copy #:kill-end
           #:kill-start #:kill-word #:kill-word-forward #:yank #:transpose
           #:backward #:paste #:key #:char->key #:key->char))
