(cl:in-package #:lui.key)

;; Keyboard names follow CLGFW; each constant evaluates to its own symbol.
(cl:defconstant quote 'quote
  "The QUOTE key.")
(cl:defconstant comma 'comma
  "The COMMA key.")
(cl:defconstant minus 'minus
  "The MINUS key.")
(cl:defconstant period 'period
  "The PERIOD key.")
(cl:defconstant slash 'slash
  "The SLASH key.")
(cl:defconstant zero 'zero
  "The ZERO key.")
(cl:defconstant one 'one
  "The ONE key.")
(cl:defconstant two 'two
  "The TWO key.")
(cl:defconstant three 'three
  "The THREE key.")
(cl:defconstant four 'four
  "The FOUR key.")
(cl:defconstant five 'five
  "The FIVE key.")
(cl:defconstant six 'six
  "The SIX key.")
(cl:defconstant seven 'seven
  "The SEVEN key.")
(cl:defconstant eight 'eight
  "The EIGHT key.")
(cl:defconstant nine 'nine
  "The NINE key.")
(cl:defconstant semicolon 'semicolon
  "The SEMICOLON key.")
(cl:defconstant equal 'equal
  "The EQUAL key.")
(cl:defconstant a 'a
  "The A key.")
(cl:defconstant b 'b
  "The B key.")
(cl:defconstant c 'c
  "The C key.")
(cl:defconstant d 'd
  "The D key.")
(cl:defconstant e 'e
  "The E key.")
(cl:defconstant f 'f
  "The F key.")
(cl:defconstant g 'g
  "The G key.")
(cl:defconstant h 'h
  "The H key.")
(cl:defconstant i 'i
  "The I key.")
(cl:defconstant j 'j
  "The J key.")
(cl:defconstant k 'k
  "The K key.")
(cl:defconstant l 'l
  "The L key.")
(cl:defconstant m 'm
  "The M key.")
(cl:defconstant n 'n
  "The N key.")
(cl:defconstant o 'o
  "The O key.")
(cl:defconstant p 'p
  "The P key.")
(cl:defconstant q 'q
  "The Q key.")
(cl:defconstant r 'r
  "The R key.")
(cl:defconstant s 's
  "The S key.")
(cl:defconstant t 't
  "The T key.")
(cl:defconstant u 'u
  "The U key.")
(cl:defconstant v 'v
  "The V key.")
(cl:defconstant w 'w
  "The W key.")
(cl:defconstant x 'x
  "The X key.")
(cl:defconstant y 'y
  "The Y key.")
(cl:defconstant z 'z
  "The Z key.")
(cl:defconstant left-bracket 'left-bracket
  "The LEFT-BRACKET key.")
(cl:defconstant backslash 'backslash
  "The BACKSLASH key.")
(cl:defconstant right-bracket 'right-bracket
  "The RIGHT-BRACKET key.")
(cl:defconstant backtick 'backtick
  "The BACKTICK key.")
(cl:defconstant space 'space
  "The SPACE key.")
(cl:defconstant escape 'escape
  "The ESCAPE key.")
(cl:defconstant enter 'enter
  "The ENTER key.")
(cl:defconstant tab 'tab
  "The TAB key.")
(cl:defconstant backspace 'backspace
  "The BACKSPACE key.")
(cl:defconstant insert 'insert
  "The INSERT key.")
(cl:defconstant delete 'delete
  "The DELETE key.")
(cl:defconstant right 'right
  "The RIGHT key.")
(cl:defconstant left 'left
  "The LEFT key.")
(cl:defconstant down 'down
  "The DOWN key.")
(cl:defconstant up 'up
  "The UP key.")
(cl:defconstant page-up 'page-up
  "The PAGE-UP key.")
(cl:defconstant page-down 'page-down
  "The PAGE-DOWN key.")
(cl:defconstant home 'home
  "The HOME key.")
(cl:defconstant end 'end
  "The END key.")
(cl:defconstant caps-lock 'caps-lock
  "The CAPS-LOCK key.")
(cl:defconstant scroll-lock 'scroll-lock
  "The SCROLL-LOCK key.")
(cl:defconstant num-lock 'num-lock
  "The NUM-LOCK key.")
(cl:defconstant print-screen 'print-screen
  "The PRINT-SCREEN key.")
(cl:defconstant pause 'pause
  "The PAUSE key.")
(cl:defconstant f1 'f1
  "The F1 key.")
(cl:defconstant f2 'f2
  "The F2 key.")
(cl:defconstant f3 'f3
  "The F3 key.")
(cl:defconstant f4 'f4
  "The F4 key.")
(cl:defconstant f5 'f5
  "The F5 key.")
(cl:defconstant f6 'f6
  "The F6 key.")
(cl:defconstant f7 'f7
  "The F7 key.")
(cl:defconstant f8 'f8
  "The F8 key.")
(cl:defconstant f9 'f9
  "The F9 key.")
(cl:defconstant f10 'f10
  "The F10 key.")
(cl:defconstant f11 'f11
  "The F11 key.")
(cl:defconstant f12 'f12
  "The F12 key.")
(cl:defconstant left-shift 'left-shift
  "The LEFT-SHIFT key.")
(cl:defconstant right-shift 'right-shift
  "The RIGHT-SHIFT key.")
(cl:defconstant left-control 'left-control
  "The LEFT-CONTROL key.")
(cl:defconstant right-control 'right-control
  "The RIGHT-CONTROL key.")
(cl:defconstant left-alt 'left-alt
  "The LEFT-ALT key.")
(cl:defconstant right-alt 'right-alt
  "The RIGHT-ALT key.")
(cl:defconstant left-super 'left-super
  "The LEFT-SUPER key.")
(cl:defconstant right-super 'right-super
  "The RIGHT-SUPER key.")
(cl:defconstant left-meta 'left-meta
  "The LEFT-META key.")
(cl:defconstant right-meta 'right-meta
  "The RIGHT-META key.")
(cl:defconstant left-hyper 'left-hyper
  "The LEFT-HYPER key.")
(cl:defconstant right-hyper 'right-hyper
  "The RIGHT-HYPER key.")
(cl:defconstant kb-menu 'kb-menu
  "The KB-MENU key.")
(cl:defconstant keypad-0 'keypad-0
  "The KEYPAD-0 key.")
(cl:defconstant keypad-1 'keypad-1
  "The KEYPAD-1 key.")
(cl:defconstant keypad-2 'keypad-2
  "The KEYPAD-2 key.")
(cl:defconstant keypad-3 'keypad-3
  "The KEYPAD-3 key.")
(cl:defconstant keypad-4 'keypad-4
  "The KEYPAD-4 key.")
(cl:defconstant keypad-5 'keypad-5
  "The KEYPAD-5 key.")
(cl:defconstant keypad-6 'keypad-6
  "The KEYPAD-6 key.")
(cl:defconstant keypad-7 'keypad-7
  "The KEYPAD-7 key.")
(cl:defconstant keypad-8 'keypad-8
  "The KEYPAD-8 key.")
(cl:defconstant keypad-9 'keypad-9
  "The KEYPAD-9 key.")
(cl:defconstant keypad-decimal 'keypad-decimal
  "The KEYPAD-DECIMAL key.")
(cl:defconstant keypad-divide 'keypad-divide
  "The KEYPAD-DIVIDE key.")
(cl:defconstant keypad-multiply 'keypad-multiply
  "The KEYPAD-MULTIPLY key.")
(cl:defconstant keypad-subtract 'keypad-subtract
  "The KEYPAD-SUBTRACT key.")
(cl:defconstant keypad-add 'keypad-add
  "The KEYPAD-ADD key.")
(cl:defconstant keypad-enter 'keypad-enter
  "The KEYPAD-ENTER key.")
(cl:defconstant keypad-equal 'keypad-equal
  "The KEYPAD-EQUAL key.")
(cl:defconstant shift-left 'shift-left
  "The SHIFT-LEFT key command.")
(cl:defconstant shift-right 'shift-right
  "The SHIFT-RIGHT key command.")
(cl:defconstant shift-home 'shift-home
  "The SHIFT-HOME key command.")
(cl:defconstant shift-end 'shift-end
  "The SHIFT-END key command.")
(cl:defconstant word-left 'word-left
  "The WORD-LEFT key command.")
(cl:defconstant word-right 'word-right
  "The WORD-RIGHT key command.")
(cl:defconstant shift-word-left 'shift-word-left
  "The SHIFT-WORD-LEFT key command.")
(cl:defconstant shift-word-right 'shift-word-right
  "The SHIFT-WORD-RIGHT key command.")
(cl:defconstant select-all 'select-all
  "The SELECT-ALL key command.")
(cl:defconstant copy 'copy
  "The COPY key command.")
(cl:defconstant kill-end 'kill-end
  "The KILL-END key command.")
(cl:defconstant kill-start 'kill-start
  "The KILL-START key command.")
(cl:defconstant kill-word 'kill-word
  "The KILL-WORD key command.")
(cl:defconstant kill-word-forward 'kill-word-forward
  "The KILL-WORD-FORWARD key command.")
(cl:defconstant yank 'yank
  "The YANK key command.")
(cl:defconstant transpose 'transpose
  "The TRANSPOSE key command.")

(cl:defconstant backward 'backward
  "Reverse keyboard focus traversal.")

(cl:defconstant paste 'paste
  "Paste text from the system clipboard.")

(cl:deftype key ()
  "A keyboard key or semantic editor command, independent of the backend."
  '(cl:member
    quote comma minus period slash
    zero one two three four
    five six seven eight nine
    semicolon equal a b c d
    e f g h i j k
    l m n o p q r
    s t u v w x y
    z left-bracket backslash right-bracket
    backtick space escape enter tab
    backspace insert delete right
    left down up page-up page-down
    home end caps-lock scroll-lock
    num-lock print-screen pause f1 f2
    f3 f4 f5 f6 f7 f8
    f9 f10 f11 f12 left-shift
    right-shift left-control right-control
    left-alt right-alt left-super right-super
    left-meta right-meta left-hyper
    right-hyper kb-menu keypad-0 keypad-1
    keypad-2 keypad-3 keypad-4 keypad-5
    keypad-6 keypad-7 keypad-8 keypad-9
    keypad-decimal keypad-divide keypad-multiply
    keypad-subtract keypad-add keypad-enter
    keypad-equal shift-left shift-right
    shift-home shift-end word-left word-right
    shift-word-left shift-word-right select-all
    copy paste kill-end kill-start
    kill-word kill-word-forward yank transpose backward))

;; US-layout character tables; text input itself remains Unicode.
(cl:declaim (cl:type cl:simple-string *characters* *shifted-characters*)
            (cl:type (cl:vector key) *character-keys*))
(cl:defparameter *characters*
  "abcdefghijklmnopqrstuvwxyz0123456789',-./;=[\\]` ")
(cl:defparameter *shifted-characters*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZ)!@#$%^&*(\"<_>?:+{|}~ ")
(cl:defparameter *character-keys*
  (cl:make-array 48 :element-type 'key :initial-contents
    '(a b c d e f g
      h i j k l m
      n o p q r s
      t u v w x y
      z zero one two three
      four five six seven eight
      nine quote comma minus
      period slash semicolon equal
      left-bracket backslash right-bracket
      backtick space)))

(fn (key->char (cl:or cl:null cl:character))
    ((key key))
  "Return the unshifted US-layout character for KEY, or NIL."
  (cl:let ((index (cl:position key *character-keys*)))
    (cl:cond (index (cl:char *characters* index))
             ((cl:eq key escape) (cl:code-char 27)))))

(fn (char->key
             (cl:values (cl:or cl:null key) cl:&optional key key key))
    ((char cl:character))
  "Return a US-layout key and modifier, or NIL for an unmapped character.
Ambiguous control characters also return an alternate key/modifier pair."
  (cl:let ((plain (cl:position char *characters*))
           (shifted (cl:position char *shifted-characters*)))
    (cl:cond
      (plain (cl:values (cl:aref *character-keys* plain)))
      (shifted
       (cl:values (cl:aref *character-keys* shifted) left-shift))
      (cl:t
       (cl:case (cl:char-code char)
         ((10 13) (cl:values enter))
         (9 (cl:values tab))
         (8 (cl:values backspace))
         (27 (cl:values escape))
         (0 (cl:values two left-control))
         (28 (cl:values backslash left-control
                        four left-control))
         (29 (cl:values right-bracket left-control
                        five left-control))
         (30 (cl:values six left-control))
         (31 (cl:values minus left-control
                        seven left-control))
         (cl:otherwise cl:nil))))))
