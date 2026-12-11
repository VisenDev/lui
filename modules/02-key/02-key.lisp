(in-package #:lui.key)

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
