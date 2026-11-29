;; fuel-budget: 120000
;; Deterministic cost check (wasmtime fuel, about one unit per instruction and
;; one per byte for bulk operations over 128 bytes). Validating 64 KiB of ASCII
;; takes 92,208 fuel here, 65,542 of it the fill. An 8-byte SWAR loop takes
;; about 246,000 and a bytewise loop about 1,577,000, so a vector path that
;; never fires fails this budget while every functional test still passes.
(module
  (import "m" "memory" (memory 1))
  (import "m" "utf8_valid" (func $v (param i32 i32) (result i32)))
  (func (export "ascii64k") (result i32)
    (memory.fill (i32.const 0) (i32.const 97) (i32.const 65536))
    (call $v (i32.const 0) (i32.const 65536))))
(assert_return (invoke "ascii64k") (i32.const 1))
