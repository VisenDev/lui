;; Parse data, never Lisp forms, from the command-line environment.
(let ((seed (parse-integer (uiop:getenv "FUZZ_SEED")))
      (cases (parse-integer (uiop:getenv "FUZZ_CASES"))))
  (unless (and (typep seed '(unsigned-byte 32)) (plusp cases))
    (error "FUZZ_SEED must be a 32-bit unsigned integer; FUZZ_CASES must be positive."))
  (%lui.tests.fuzz:run-tests :seed seed :cases cases))
