(module
  (import "m" "memory" (memory 1))
  (import "m" "run" (func $run (param i32 i32) (result i64)))
  ;; push 2, push 3, add, halt
  (data (i32.const 40000) "\01\02\00\00\00\00\00\00\00\01\03\00\00\00\00\00\00\00\02\00")
  ;; push 10, push 3, sub, halt -> 7
  (data (i32.const 40100) "\01\0a\00\00\00\00\00\00\00\01\03\00\00\00\00\00\00\00\03\00")
  ;; push -7, push 2, div_s, halt -> -3
  (data (i32.const 40200) "\01\f9\ff\ff\ff\ff\ff\ff\ff\01\02\00\00\00\00\00\00\00\05\00")
  ;; push 1, push 0, div_s, halt -> exception
  (data (i32.const 40300) "\01\01\00\00\00\00\00\00\00\01\00\00\00\00\00\00\00\00\05\00")
  ;; push 5, push 9, swap, sub, halt -> 4
  (data (i32.const 40400) "\01\05\00\00\00\00\00\00\00\01\09\00\00\00\00\00\00\00\07\03\00")
  ;; push 6, dup, mul, halt -> 36
  (data (i32.const 40500) "\01\06\00\00\00\00\00\00\00\06\04\00")
  ;; push 3000000; loop: push 1, sub, dup, jnz -14; halt -> 0  (12 million instructions)
  (data (i32.const 40600) "\01\c0\c6\2d\00\00\00\00\00\01\01\00\00\00\00\00\00\00\03\06\08\f2\ff\00")
  ;; jnz forward: push 1, jnz +9 (skip a push), push 99, push 7, halt -> 7
  (data (i32.const 40700) "\01\01\00\00\00\00\00\00\00\08\09\00\01\63\00\00\00\00\00\00\00\01\07\00\00\00\00\00\00\00\00")
  ;; unknown opcode
  (data (i32.const 40800) "\ff")
  ;; push 1 with no halt
  (data (i32.const 40900) "\01\01\00\00\00\00\00\00\00")
  ;; push 40 with mul by large values -> wraps like i64.mul
  (data (i32.const 41000) "\01\00\00\00\00\00\00\00\40\01\04\00\00\00\00\00\00\00\04\00")
  (func (export "add") (result i64) (call $run (i32.const 40000) (i32.const 20)))
  (func (export "sub") (result i64) (call $run (i32.const 40100) (i32.const 20)))
  (func (export "div") (result i64) (call $run (i32.const 40200) (i32.const 20)))
  (func (export "div0") (result i64) (call $run (i32.const 40300) (i32.const 20)))
  (func (export "swap") (result i64) (call $run (i32.const 40400) (i32.const 21)))
  (func (export "dup") (result i64) (call $run (i32.const 40500) (i32.const 12)))
  (func (export "loop") (result i64) (call $run (i32.const 40600) (i32.const 24)))
  (func (export "fwd") (result i64) (call $run (i32.const 40700) (i32.const 31)))
  (func (export "bad_op") (result i64) (call $run (i32.const 40800) (i32.const 1)))
  (func (export "past_end") (result i64) (call $run (i32.const 40900) (i32.const 9)))
  (func (export "trunc_imm") (result i64) (call $run (i32.const 40900) (i32.const 5)))
  (func (export "wrap") (result i64) (call $run (i32.const 41000) (i32.const 20))))
(assert_return (invoke "add") (i64.const 5))
(assert_return (invoke "sub") (i64.const 7))
(assert_return (invoke "div") (i64.const -3))
(assert_return (invoke "div0") (i64.const -9223372036854775808))
(assert_return (invoke "swap") (i64.const 4))
(assert_return (invoke "dup") (i64.const 36))
(assert_return (invoke "fwd") (i64.const 7))
(assert_trap (invoke "bad_op") "")
(assert_trap (invoke "past_end") "")
(assert_trap (invoke "trunc_imm") "")
(assert_return (invoke "wrap") (i64.const 0))
(assert_return (invoke "loop") (i64.const 0))
