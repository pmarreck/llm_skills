(module
  (import "m" "memory" (memory 1))
  (import "m" "sort_i32" (func $sort (param i32 i32)))
  (func (export "bench") (result i32) (local $i i32) (local $x i32) (local $base i32) (local $r i32)
    (local.set $base (i32.mul (memory.grow (i32.const 64)) (i32.const 65536)))
    (loop $rep
      (local.set $i (i32.const 0)) (local.set $x (i32.add (local.get $r) (i32.const 1)))
      (loop $f (local.set $x (i32.add (i32.mul (local.get $x) (i32.const 1103515245)) (i32.const 12345)))
        (i32.store (i32.add (local.get $base) (i32.shl (local.get $i) (i32.const 2))) (local.get $x))
        (br_if $f (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 1000000))))
      (call $sort (local.get $base) (i32.const 1000000))
      (br_if $rep (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 5))))
    (i32.const 0)))
(assert_return (invoke "bench") (i32.const 0))
