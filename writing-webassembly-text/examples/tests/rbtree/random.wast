(module
  (import "m" "rb_insert" (func $ins (param i32)))
  (import "m" "rb_delete" (func $del (param i32) (result i32)))
  (import "m" "rb_contains" (func $has (param i32) (result i32)))
  (import "m" "rb_size" (func $size (result i32)))
  (import "m" "rb_check" (func $check (result i32)))
  (memory 1) ;; the probe's own presence bitmap, one byte per key
  (func (export "random") (result i32) (local $i i32) (local $x i32) (local $k i32) (local $n i32)
    (local.set $x (i32.const 99991))
    (loop $l
      (local.set $x (i32.add (i32.mul (local.get $x) (i32.const 1103515245)) (i32.const 12345)))
      (local.set $k (i32.sub (i32.rem_u (i32.shr_u (local.get $x) (i32.const 8)) (i32.const 5000)) (i32.const 2500)))
      (if (i32.and (local.get $x) (i32.const 0x10000))
        (then
          (if (i32.ne (call $del (local.get $k)) (i32.load8_u (i32.add (local.get $k) (i32.const 2500)))) (then (return (i32.const 1))))
          (if (i32.load8_u (i32.add (local.get $k) (i32.const 2500))) (then (local.set $n (i32.sub (local.get $n) (i32.const 1)))))
          (i32.store8 (i32.add (local.get $k) (i32.const 2500)) (i32.const 0)))
        (else
          (call $ins (local.get $k))
          (if (i32.eqz (i32.load8_u (i32.add (local.get $k) (i32.const 2500)))) (then (local.set $n (i32.add (local.get $n) (i32.const 1)))))
          (i32.store8 (i32.add (local.get $k) (i32.const 2500)) (i32.const 1))))
      (if (i32.eqz (i32.rem_u (local.get $i) (i32.const 997)))
        (then (if (i32.lt_s (call $check) (i32.const 0)) (then (return (i32.const 2))))))
      (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 60000))))
    (if (i32.ne (call $size) (local.get $n)) (then (return (i32.const 3))))
    (local.set $k (i32.const -2500))
    (loop $c
      (if (i32.ne (call $has (local.get $k)) (i32.load8_u (i32.add (local.get $k) (i32.const 2500)))) (then (return (i32.const 4))))
      (br_if $c (i32.lt_s (local.tee $k (i32.add (local.get $k) (i32.const 1))) (i32.const 2500))))
    (if (i32.lt_s (call $check) (i32.const 0)) (then (return (i32.const 5))))
    (i32.const 0)))
(assert_return (invoke "random") (i32.const 0))
