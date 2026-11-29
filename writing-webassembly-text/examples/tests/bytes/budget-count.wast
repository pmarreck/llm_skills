;; fuel-budget: 230000
;; Deterministic cost check: count one byte value in 64 KiB. The example takes
;; 201,697 fuel, about 131,000 of it the setup; reducing every block with
;; bitmask and popcnt took 249,292, and a scalar loop takes several times more.
(module
  (import "m" "memory" (memory 1))
  (import "m" "count_byte" (func $c (param i32 i32 i32) (result i32)))
  (func (export "count64k") (result i32) (local $p i32)
    (memory.fill (i32.const 0) (i32.const 97) (i32.const 65536))
    (local.set $p (i32.const 3))
    (loop $f
      (i32.store8 (local.get $p) (i32.const 0x2A))
      (br_if $f (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 7))) (i32.const 65536))))
    (call $c (i32.const 0) (i32.const 65536) (i32.const 0x2A))))
(assert_return (invoke "count64k") (i32.const 9362))
