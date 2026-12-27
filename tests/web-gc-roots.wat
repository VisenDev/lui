;; Values on the operand stack must remain visible while a later operand calls
;; the collector. No ECL or application workaround participates in these cases.
(module
 (type $pair (func (param i32 i32) (result i32)))
 (import "test" "allocate" (func $allocate (result i32)))
 (import "test" "collect" (func $collect (result i32)))
 (import "test" "consume" (func $consume (param i32 i32) (result i32)))
 (import "test" "verify" (func $verify (result i32)))
 (memory (export "memory") 4)
 (global $__stack_pointer (export "__stack_pointer") (mut i32) (i32.const 65536))
 (table 1 funcref)
 (elem (i32.const 0) $consume)

 (func (export "live_local") (result i32) (local $p i32)
  (local.set $p (call $allocate))
  (drop (call $collect))
  (call $consume (local.get $p) (i32.const 0)))

 (func (export "nested_argument") (result i32)
  (call $consume (call $allocate) (call $collect)))

 (func (export "store_address") (result i32)
  (i32.store (call $allocate) (call $collect))
  (call $verify))

 (func (export "binary_operand") (result i32)
  (drop (i32.add (call $allocate) (call $collect)))
  (call $verify))

 (func (export "overwritten_local") (result i32) (local $p i32)
  (local.set $p (call $allocate))
  (call $consume (local.get $p)
   (block (result i32)
    (local.set $p (i32.const 0))
    (call $collect))))

 (func (export "indirect_argument") (result i32)
  (call_indirect (type $pair) (call $allocate) (call $collect) (i32.const 0)))

 (func (export "indirect_target") (result i32)
  (call_indirect (type $pair) (call $allocate) (i32.const 0)
   (i32.sub (call $collect) (i32.const 1))))

 (func (export "block_value") (result i32)
  (call $consume (block (result i32) (call $allocate)) (call $collect)))

 (func (export "select_operands") (result i32)
  (drop (select (call $allocate) (call $allocate) (call $collect)))
  (call $verify))

 (func $collect_then_allocate (result i32)
  (drop (call $collect))
  (call $allocate))
 (func (export "nested_callee") (result i32)
  (drop (call $consume (call $allocate) (call $collect_then_allocate)))
  (call $verify))
)
