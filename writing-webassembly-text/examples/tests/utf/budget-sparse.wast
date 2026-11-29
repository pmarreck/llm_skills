;; fuel-budget: 450000
;; Deterministic cost check on English-like text: 64 KiB of ASCII with one
;; two-byte sequence every 100 bytes. The example takes 344,163 fuel; without
;; its 16-byte level (stepping bytewise through the clean part of each 64-byte
;; group) it took 614,400. Fuel counts instructions, not their cost: an 8-byte
;; SWAR loop took fewer (315,938) yet ran 21-24% longer, so this budget catches
;; structural regressions and timing still needs scripts/bench-wat.
(module
  (import "m" "memory" (memory 1))
  (import "m" "utf8_valid" (func $v (param i32 i32) (result i32)))
  (func (export "sparse64k") (result i32) (local $p i32)
    (memory.fill (i32.const 0) (i32.const 97) (i32.const 65536))
    (local.set $p (i32.const 50))
    (loop $f
      (i32.store16 (local.get $p) (i32.const 0xA9C3))   ;; "é" = C3 A9, little-endian
      (br_if $f (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 100))) (i32.const 65500))))
    (call $v (i32.const 0) (i32.const 65536))))
(assert_return (invoke "sparse64k") (i32.const 1))
