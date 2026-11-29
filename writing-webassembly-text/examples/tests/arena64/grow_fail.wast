(module
  (import "m" "arena_alloc" (func $alloc (param i64 i64) (result i64)))
  (import "m" "arena_reset" (func $reset))
  (func (export "huge") (result i32)
    (call $reset)
    (if (i64.ne (call $alloc (i64.const 0x0001000000000000) (i64.const 1)) (i64.const 0)) (then (return (i32.const 1))))
    (if (i64.eqz (call $alloc (i64.const 64) (i64.const 8))) (then (return (i32.const 2))))
    (i32.const 0)))
(assert_return (invoke "huge") (i32.const 0))
