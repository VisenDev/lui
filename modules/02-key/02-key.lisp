(in-package #:lui.key)

;; Keyboard names follow CLGFW; each constant evaluates to its own symbol.
(defconstant quote 'quote
  "The QUOTE key.")
(defconstant comma 'comma
  "The COMMA key.")
(defconstant minus 'minus
  "The MINUS key.")
(defconstant period 'period
  "The PERIOD key.")
(defconstant slash 'slash
  "The SLASH key.")
(defconstant zero 'zero
  "The ZERO key.")
(defconstant one 'one
  "The ONE key.")
(defconstant two 'two
  "The TWO key.")
(defconstant three 'three
  "The THREE key.")
(defconstant four 'four
  "The FOUR key.")
(defconstant five 'five
  "The FIVE key.")
(defconstant six 'six
  "The SIX key.")
(defconstant seven 'seven
  "The SEVEN key.")
(defconstant eight 'eight
  "The EIGHT key.")
(defconstant nine 'nine
  "The NINE key.")
(defconstant semicolon 'semicolon
  "The SEMICOLON key.")
(defconstant equal 'equal
  "The EQUAL key.")
(defconstant a 'a
  "The A key.")
(defconstant b 'b
  "The B key.")
(defconstant c 'c
  "The C key.")
(defconstant d 'd
  "The D key.")
(defconstant e 'e
  "The E key.")
(defconstant f 'f
  "The F key.")
(defconstant g 'g
  "The G key.")
(defconstant h 'h
  "The H key.")
(defconstant i 'i
  "The I key.")
(defconstant j 'j
  "The J key.")
(defconstant k 'k
  "The K key.")
(defconstant l 'l
  "The L key.")
(defconstant m 'm
  "The M key.")
(defconstant n 'n
  "The N key.")
(defconstant o 'o
  "The O key.")
(defconstant p 'p
  "The P key.")
(defconstant q 'q
  "The Q key.")
(defconstant r 'r
  "The R key.")
(defconstant s 's
  "The S key.")
(defconstant t 't
  "The T key.")
(defconstant u 'u
  "The U key.")
(defconstant v 'v
  "The V key.")
(defconstant w 'w
  "The W key.")
(defconstant x 'x
  "The X key.")
(defconstant y 'y
  "The Y key.")
(defconstant z 'z
  "The Z key.")
(defconstant left-bracket 'left-bracket
  "The LEFT-BRACKET key.")
(defconstant backslash 'backslash
  "The BACKSLASH key.")
(defconstant right-bracket 'right-bracket
  "The RIGHT-BRACKET key.")
(defconstant backtick 'backtick
  "The BACKTICK key.")
(defconstant space 'space
  "The SPACE key.")
(defconstant escape 'escape
  "The ESCAPE key.")
(defconstant enter 'enter
  "The ENTER key.")
(defconstant tab 'tab
  "The TAB key.")
(defconstant backspace 'backspace
  "The BACKSPACE key.")
(defconstant insert 'insert
  "The INSERT key.")
(defconstant delete 'delete
  "The DELETE key.")
(defconstant right 'right
  "The RIGHT key.")
(defconstant left 'left
  "The LEFT key.")
(defconstant down 'down
  "The DOWN key.")
(defconstant up 'up
  "The UP key.")
(defconstant page-up 'page-up
  "The PAGE-UP key.")
(defconstant page-down 'page-down
  "The PAGE-DOWN key.")
(defconstant home 'home
  "The HOME key.")
(defconstant end 'end
  "The END key.")
(defconstant caps-lock 'caps-lock
  "The CAPS-LOCK key.")
(defconstant scroll-lock 'scroll-lock
  "The SCROLL-LOCK key.")
(defconstant num-lock 'num-lock
  "The NUM-LOCK key.")
(defconstant print-screen 'print-screen
  "The PRINT-SCREEN key.")
(defconstant pause 'pause
  "The PAUSE key.")
(defconstant f1 'f1
  "The F1 key.")
(defconstant f2 'f2
  "The F2 key.")
(defconstant f3 'f3
  "The F3 key.")
(defconstant f4 'f4
  "The F4 key.")
(defconstant f5 'f5
  "The F5 key.")
(defconstant f6 'f6
  "The F6 key.")
(defconstant f7 'f7
  "The F7 key.")
(defconstant f8 'f8
  "The F8 key.")
(defconstant f9 'f9
  "The F9 key.")
(defconstant f10 'f10
  "The F10 key.")
(defconstant f11 'f11
  "The F11 key.")
(defconstant f12 'f12
  "The F12 key.")
(defconstant left-shift 'left-shift
  "The LEFT-SHIFT key.")
(defconstant right-shift 'right-shift
  "The RIGHT-SHIFT key.")
(defconstant left-control 'left-control
  "The LEFT-CONTROL key.")
(defconstant right-control 'right-control
  "The RIGHT-CONTROL key.")
(defconstant left-alt 'left-alt
  "The LEFT-ALT key.")
(defconstant right-alt 'right-alt
  "The RIGHT-ALT key.")
(defconstant left-super 'left-super
  "The LEFT-SUPER key.")
(defconstant right-super 'right-super
  "The RIGHT-SUPER key.")
(defconstant left-meta 'left-meta
  "The LEFT-META key.")
(defconstant right-meta 'right-meta
  "The RIGHT-META key.")
(defconstant left-hyper 'left-hyper
  "The LEFT-HYPER key.")
(defconstant right-hyper 'right-hyper
  "The RIGHT-HYPER key.")
(defconstant kb-menu 'kb-menu
  "The KB-MENU key.")
(defconstant keypad-0 'keypad-0
  "The KEYPAD-0 key.")
(defconstant keypad-1 'keypad-1
  "The KEYPAD-1 key.")
(defconstant keypad-2 'keypad-2
  "The KEYPAD-2 key.")
(defconstant keypad-3 'keypad-3
  "The KEYPAD-3 key.")
(defconstant keypad-4 'keypad-4
  "The KEYPAD-4 key.")
(defconstant keypad-5 'keypad-5
  "The KEYPAD-5 key.")
(defconstant keypad-6 'keypad-6
  "The KEYPAD-6 key.")
(defconstant keypad-7 'keypad-7
  "The KEYPAD-7 key.")
(defconstant keypad-8 'keypad-8
  "The KEYPAD-8 key.")
(defconstant keypad-9 'keypad-9
  "The KEYPAD-9 key.")
(defconstant keypad-decimal 'keypad-decimal
  "The KEYPAD-DECIMAL key.")
(defconstant keypad-divide 'keypad-divide
  "The KEYPAD-DIVIDE key.")
(defconstant keypad-multiply 'keypad-multiply
  "The KEYPAD-MULTIPLY key.")
(defconstant keypad-subtract 'keypad-subtract
  "The KEYPAD-SUBTRACT key.")
(defconstant keypad-add 'keypad-add
  "The KEYPAD-ADD key.")
(defconstant keypad-enter 'keypad-enter
  "The KEYPAD-ENTER key.")
(defconstant keypad-equal 'keypad-equal
  "The KEYPAD-EQUAL key.")
(defconstant shift-left 'shift-left
  "The SHIFT-LEFT key command.")
(defconstant shift-right 'shift-right
  "The SHIFT-RIGHT key command.")
(defconstant shift-home 'shift-home
  "The SHIFT-HOME key command.")
(defconstant shift-end 'shift-end
  "The SHIFT-END key command.")
(defconstant word-left 'word-left
  "The WORD-LEFT key command.")
(defconstant word-right 'word-right
  "The WORD-RIGHT key command.")
(defconstant shift-word-left 'shift-word-left
  "The SHIFT-WORD-LEFT key command.")
(defconstant shift-word-right 'shift-word-right
  "The SHIFT-WORD-RIGHT key command.")
(defconstant select-all 'select-all
  "The SELECT-ALL key command.")
(defconstant copy 'copy
  "The COPY key command.")
(defconstant kill-end 'kill-end
  "The KILL-END key command.")
(defconstant kill-start 'kill-start
  "The KILL-START key command.")
(defconstant kill-word 'kill-word
  "The KILL-WORD key command.")
(defconstant kill-word-forward 'kill-word-forward
  "The KILL-WORD-FORWARD key command.")
(defconstant yank 'yank
  "The YANK key command.")
(defconstant transpose 'transpose
  "The TRANSPOSE key command.")

(defconstant backward 'backward
  "Reverse keyboard focus traversal.")

(defconstant paste 'paste
  "Paste text from the system clipboard.")

(deftype key ()
  "A keyboard key or semantic editor command, independent of the backend."
  '(member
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
(declaim (type simple-string *characters* *shifted-characters*)
         (type (vector key) *character-keys*))
(defparameter *characters*
  "abcdefghijklmnopqrstuvwxyz0123456789',-./;=[\\]` ")
(defparameter *shifted-characters*
  "ABCDEFGHIJKLMNOPQRSTUVWXYZ)!@#$%^&*(\"<_>?:+{|}~ ")
(defparameter *character-keys*
  (make-array 48 :element-type 'key :initial-contents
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

(fn (key->char (or null character)) ((key key))
  "Return the unshifted US-layout character for KEY, or NIL."
  (let ((index (position key *character-keys*)))
    (cond (index (char *characters* index))
          ((eq key escape) (code-char 27)))))

(fn (char->key (values (or null key) &optional key key key)) ((char character))
  "Return a US-layout key and modifier, or NIL for an unmapped character.
Ambiguous control characters also return an alternate key/modifier pair."
  (let ((plain (position char *characters*))
        (shifted (position char *shifted-characters*)))
    (cond
      (plain (values (aref *character-keys* plain)))
      (shifted
       (values (aref *character-keys* shifted) left-shift))
      (cl:t
       (case (char-code char)
         ((10 13) (values enter))
         (9 (values tab))
         (8 (values backspace))
         (27 (values escape))
         (0 (values two left-control))
         (28 (values backslash left-control four left-control))
         (29 (values right-bracket left-control five left-control))
         (30 (values six left-control))
         (31 (values minus left-control seven left-control))
         (otherwise nil))))))
