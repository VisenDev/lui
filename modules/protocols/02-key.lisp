(in-package #:lui.protocols)

;; Keyboard names follow CLGFW; each constant evaluates to its own symbol.
(cl:defconstant key-quote 'key-quote
  "The QUOTE key.")
(cl:defconstant key-comma 'key-comma
  "The COMMA key.")
(cl:defconstant key-minus 'key-minus
  "The MINUS key.")
(cl:defconstant key-period 'key-period
  "The PERIOD key.")
(cl:defconstant key-slash 'key-slash
  "The SLASH key.")
(cl:defconstant key-zero 'key-zero
  "The ZERO key.")
(cl:defconstant key-one 'key-one
  "The ONE key.")
(cl:defconstant key-two 'key-two
  "The TWO key.")
(cl:defconstant key-three 'key-three
  "The THREE key.")
(cl:defconstant key-four 'key-four
  "The FOUR key.")
(cl:defconstant key-five 'key-five
  "The FIVE key.")
(cl:defconstant key-six 'key-six
  "The SIX key.")
(cl:defconstant key-seven 'key-seven
  "The SEVEN key.")
(cl:defconstant key-eight 'key-eight
  "The EIGHT key.")
(cl:defconstant key-nine 'key-nine
  "The NINE key.")
(cl:defconstant key-semicolon 'key-semicolon
  "The SEMICOLON key.")
(cl:defconstant key-equal 'key-equal
  "The EQUAL key.")
(cl:defconstant key-a 'key-a
  "The A key.")
(cl:defconstant key-b 'key-b
  "The B key.")
(cl:defconstant key-c 'key-c
  "The C key.")
(cl:defconstant key-d 'key-d
  "The D key.")
(cl:defconstant key-e 'key-e
  "The E key.")
(cl:defconstant key-f 'key-f
  "The F key.")
(cl:defconstant key-g 'key-g
  "The G key.")
(cl:defconstant key-h 'key-h
  "The H key.")
(cl:defconstant key-i 'key-i
  "The I key.")
(cl:defconstant key-j 'key-j
  "The J key.")
(cl:defconstant key-k 'key-k
  "The K key.")
(cl:defconstant key-l 'key-l
  "The L key.")
(cl:defconstant key-m 'key-m
  "The M key.")
(cl:defconstant key-n 'key-n
  "The N key.")
(cl:defconstant key-o 'key-o
  "The O key.")
(cl:defconstant key-p 'key-p
  "The P key.")
(cl:defconstant key-q 'key-q
  "The Q key.")
(cl:defconstant key-r 'key-r
  "The R key.")
(cl:defconstant key-s 'key-s
  "The S key.")
(cl:defconstant key-t 'key-t
  "The T key.")
(cl:defconstant key-u 'key-u
  "The U key.")
(cl:defconstant key-v 'key-v
  "The V key.")
(cl:defconstant key-w 'key-w
  "The W key.")
(cl:defconstant key-x 'key-x
  "The X key.")
(cl:defconstant key-y 'key-y
  "The Y key.")
(cl:defconstant key-z 'key-z
  "The Z key.")
(cl:defconstant key-left-bracket 'key-left-bracket
  "The LEFT-BRACKET key.")
(cl:defconstant key-backslash 'key-backslash
  "The BACKSLASH key.")
(cl:defconstant key-right-bracket 'key-right-bracket
  "The RIGHT-BRACKET key.")
(cl:defconstant key-backtick 'key-backtick
  "The BACKTICK key.")
(cl:defconstant key-space 'key-space
  "The SPACE key.")
(cl:defconstant key-escape 'key-escape
  "The ESCAPE key.")
(cl:defconstant key-enter 'key-enter
  "The ENTER key.")
(cl:defconstant key-tab 'key-tab
  "The TAB key.")
(cl:defconstant key-backspace 'key-backspace
  "The BACKSPACE key.")
(cl:defconstant key-insert 'key-insert
  "The INSERT key.")
(cl:defconstant key-delete 'key-delete
  "The DELETE key.")
(cl:defconstant key-right 'key-right
  "The RIGHT key.")
(cl:defconstant key-left 'key-left
  "The LEFT key.")
(cl:defconstant key-down 'key-down
  "The DOWN key.")
(cl:defconstant key-up 'key-up
  "The UP key.")
(cl:defconstant key-page-up 'key-page-up
  "The PAGE-UP key.")
(cl:defconstant key-page-down 'key-page-down
  "The PAGE-DOWN key.")
(cl:defconstant key-home 'key-home
  "The HOME key.")
(cl:defconstant key-end 'key-end
  "The END key.")
(cl:defconstant key-caps-lock 'key-caps-lock
  "The CAPS-LOCK key.")
(cl:defconstant key-scroll-lock 'key-scroll-lock
  "The SCROLL-LOCK key.")
(cl:defconstant key-num-lock 'key-num-lock
  "The NUM-LOCK key.")
(cl:defconstant key-print-screen 'key-print-screen
  "The PRINT-SCREEN key.")
(cl:defconstant key-pause 'key-pause
  "The PAUSE key.")
(cl:defconstant key-f1 'key-f1
  "The F1 key.")
(cl:defconstant key-f2 'key-f2
  "The F2 key.")
(cl:defconstant key-f3 'key-f3
  "The F3 key.")
(cl:defconstant key-f4 'key-f4
  "The F4 key.")
(cl:defconstant key-f5 'key-f5
  "The F5 key.")
(cl:defconstant key-f6 'key-f6
  "The F6 key.")
(cl:defconstant key-f7 'key-f7
  "The F7 key.")
(cl:defconstant key-f8 'key-f8
  "The F8 key.")
(cl:defconstant key-f9 'key-f9
  "The F9 key.")
(cl:defconstant key-f10 'key-f10
  "The F10 key.")
(cl:defconstant key-f11 'key-f11
  "The F11 key.")
(cl:defconstant key-f12 'key-f12
  "The F12 key.")
(cl:defconstant key-left-shift 'key-left-shift
  "The LEFT-SHIFT key.")
(cl:defconstant key-right-shift 'key-right-shift
  "The RIGHT-SHIFT key.")
(cl:defconstant key-left-control 'key-left-control
  "The LEFT-CONTROL key.")
(cl:defconstant key-right-control 'key-right-control
  "The RIGHT-CONTROL key.")
(cl:defconstant key-left-alt 'key-left-alt
  "The LEFT-ALT key.")
(cl:defconstant key-right-alt 'key-right-alt
  "The RIGHT-ALT key.")
(cl:defconstant key-left-super 'key-left-super
  "The LEFT-SUPER key.")
(cl:defconstant key-right-super 'key-right-super
  "The RIGHT-SUPER key.")
(cl:defconstant key-left-meta 'key-left-meta
  "The LEFT-META key.")
(cl:defconstant key-right-meta 'key-right-meta
  "The RIGHT-META key.")
(cl:defconstant key-left-hyper 'key-left-hyper
  "The LEFT-HYPER key.")
(cl:defconstant key-right-hyper 'key-right-hyper
  "The RIGHT-HYPER key.")
(cl:defconstant key-kb-menu 'key-kb-menu
  "The KB-MENU key.")
(cl:defconstant key-keypad-0 'key-keypad-0
  "The KEYPAD-0 key.")
(cl:defconstant key-keypad-1 'key-keypad-1
  "The KEYPAD-1 key.")
(cl:defconstant key-keypad-2 'key-keypad-2
  "The KEYPAD-2 key.")
(cl:defconstant key-keypad-3 'key-keypad-3
  "The KEYPAD-3 key.")
(cl:defconstant key-keypad-4 'key-keypad-4
  "The KEYPAD-4 key.")
(cl:defconstant key-keypad-5 'key-keypad-5
  "The KEYPAD-5 key.")
(cl:defconstant key-keypad-6 'key-keypad-6
  "The KEYPAD-6 key.")
(cl:defconstant key-keypad-7 'key-keypad-7
  "The KEYPAD-7 key.")
(cl:defconstant key-keypad-8 'key-keypad-8
  "The KEYPAD-8 key.")
(cl:defconstant key-keypad-9 'key-keypad-9
  "The KEYPAD-9 key.")
(cl:defconstant key-keypad-decimal 'key-keypad-decimal
  "The KEYPAD-DECIMAL key.")
(cl:defconstant key-keypad-divide 'key-keypad-divide
  "The KEYPAD-DIVIDE key.")
(cl:defconstant key-keypad-multiply 'key-keypad-multiply
  "The KEYPAD-MULTIPLY key.")
(cl:defconstant key-keypad-subtract 'key-keypad-subtract
  "The KEYPAD-SUBTRACT key.")
(cl:defconstant key-keypad-add 'key-keypad-add
  "The KEYPAD-ADD key.")
(cl:defconstant key-keypad-enter 'key-keypad-enter
  "The KEYPAD-ENTER key.")
(cl:defconstant key-keypad-equal 'key-keypad-equal
  "The KEYPAD-EQUAL key.")
(cl:defconstant key-shift-left 'key-shift-left
  "The SHIFT-LEFT key command.")
(cl:defconstant key-shift-right 'key-shift-right
  "The SHIFT-RIGHT key command.")
(cl:defconstant key-shift-home 'key-shift-home
  "The SHIFT-HOME key command.")
(cl:defconstant key-shift-end 'key-shift-end
  "The SHIFT-END key command.")
(cl:defconstant key-word-left 'key-word-left
  "The WORD-LEFT key command.")
(cl:defconstant key-word-right 'key-word-right
  "The WORD-RIGHT key command.")
(cl:defconstant key-shift-word-left 'key-shift-word-left
  "The SHIFT-WORD-LEFT key command.")
(cl:defconstant key-shift-word-right 'key-shift-word-right
  "The SHIFT-WORD-RIGHT key command.")
(cl:defconstant key-select-all 'key-select-all
  "The SELECT-ALL key command.")
(cl:defconstant key-copy 'key-copy
  "The COPY key command.")
(cl:defconstant key-kill-end 'key-kill-end
  "The KILL-END key command.")
(cl:defconstant key-kill-start 'key-kill-start
  "The KILL-START key command.")
(cl:defconstant key-kill-word 'key-kill-word
  "The KILL-WORD key command.")
(cl:defconstant key-kill-word-forward 'key-kill-word-forward
  "The KILL-WORD-FORWARD key command.")
(cl:defconstant key-yank 'key-yank
  "The YANK key command.")
(cl:defconstant key-transpose 'key-transpose
  "The TRANSPOSE key command.")

(cl:defconstant key-backward 'key-backward
  "Reverse keyboard focus traversal.")

(cl:defconstant key-paste 'key-paste
  "Paste text from the system clipboard.")

(cl:deftype key-code ()
  "A keyboard key or semantic editor command, independent of the backend."
  '(cl:member
    key-quote key-comma key-minus key-period key-slash
    key-zero key-one key-two key-three key-four
    key-five key-six key-seven key-eight key-nine
    key-semicolon key-equal key-a key-b key-c key-d
    key-e key-f key-g key-h key-i key-j key-k
    key-l key-m key-n key-o key-p key-q key-r
    key-s key-t key-u key-v key-w key-x key-y
    key-z key-left-bracket key-backslash key-right-bracket
    key-backtick key-space key-escape key-enter key-tab
    key-backspace key-insert key-delete key-right
    key-left key-down key-up key-page-up key-page-down
    key-home key-end key-caps-lock key-scroll-lock
    key-num-lock key-print-screen key-pause key-f1 key-f2
    key-f3 key-f4 key-f5 key-f6 key-f7 key-f8
    key-f9 key-f10 key-f11 key-f12 key-left-shift
    key-right-shift key-left-control key-right-control
    key-left-alt key-right-alt key-left-super key-right-super
    key-left-meta key-right-meta key-left-hyper
    key-right-hyper key-kb-menu key-keypad-0 key-keypad-1
    key-keypad-2 key-keypad-3 key-keypad-4 key-keypad-5
    key-keypad-6 key-keypad-7 key-keypad-8 key-keypad-9
    key-keypad-decimal key-keypad-divide key-keypad-multiply
    key-keypad-subtract key-keypad-add key-keypad-enter
    key-keypad-equal key-shift-left key-shift-right
    key-shift-home key-shift-end key-word-left key-word-right
    key-shift-word-left key-shift-word-right key-select-all
    key-copy key-paste key-kill-end key-kill-start
    key-kill-word key-kill-word-forward key-yank key-transpose key-backward))

;; US-layout character tables; text input itself remains Unicode.
(cl:declaim (cl:type cl:simple-string *characters* *shifted-characters*)
            (cl:type (cl:vector key-code) *character-keys*))
(cl:defparameter *characters*
  "abcdefghijklmnopqrstuvwxyz0123456789',-./;=[\\]` ")
(cl:defparameter *shifted-characters*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZ)!@#$%^&*(\"<_>?:+{|}~ ")
(cl:defparameter *character-keys*
  (cl:make-array 48 :element-type 'key-code :initial-contents
    '(key-a key-b key-c key-d key-e key-f key-g
      key-h key-i key-j key-k key-l key-m
      key-n key-o key-p key-q key-r key-s
      key-t key-u key-v key-w key-x key-y
      key-z key-zero key-one key-two key-three
      key-four key-five key-six key-seven key-eight
      key-nine key-quote key-comma key-minus
      key-period key-slash key-semicolon key-equal
      key-left-bracket key-backslash key-right-bracket
      key-backtick key-space)))

(fn (key-to-char (cl:or cl:null cl:character))
    ((key-code key-code))
  "Return the unshifted US-layout character for KEY, or NIL."
  (cl:let ((index (cl:position key-code *character-keys*)))
    (cl:cond (index (cl:char *characters* index))
             ((cl:eq key-code key-escape) (cl:code-char 27)))))

(fn (key-from-char
             (cl:values (cl:or cl:null key-code) cl:&optional key-code key-code key-code))
    ((char cl:character))
  "Return a US-layout key and modifier, or NIL for an unmapped character.
Ambiguous control characters also return an alternate key/modifier pair."
  (cl:let ((plain (cl:position char *characters*))
           (shifted (cl:position char *shifted-characters*)))
    (cl:cond
      (plain (cl:values (cl:aref *character-keys* plain)))
      (shifted
       (cl:values (cl:aref *character-keys* shifted) key-left-shift))
      (cl:t
       (cl:case (cl:char-code char)
         ((10 13) (cl:values key-enter))
         (9 (cl:values key-tab))
         (8 (cl:values key-backspace))
         (27 (cl:values key-escape))
         (0 (cl:values key-two key-left-control))
         (28 (cl:values key-backslash key-left-control
                        key-four key-left-control))
         (29 (cl:values key-right-bracket key-left-control
                        key-five key-left-control))
         (30 (cl:values key-six key-left-control))
         (31 (cl:values key-minus key-left-control
                        key-seven key-left-control))
         (cl:otherwise cl:nil))))))
