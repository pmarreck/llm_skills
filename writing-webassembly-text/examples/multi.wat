;; Two memories in one module, one 32-bit and one 64-bit (WebAssembly 3.0:
;; multiple memories and memory64).
;;
;; Techniques shown:
;; - A memory index goes before the offset and align immediates:
;;   (i64.load8_u $big offset=4 (...)). Instructions without one use memory 0.
;; - memory.copy names the destination memory first, then the source.
;; - With mixed address types each address operand uses its own memory's type,
;;   and the length uses the narrower of the two: copying from a 32-bit memory
;;   into a 64-bit one takes (i64 dst, i32 src, i32 len).
;; - Data segments for a 64-bit memory take an i64 offset expression.
(module
  (memory $small (export "small") 1)
  (memory $big (export "big") i64 1)

  ;; Copy $len bytes from the 32-bit memory at $src into the 64-bit memory at
  ;; $dst. Traps if either range is out of bounds for its memory.
  (func (export "copy_to_big") (param $src i32) (param $dst i64) (param $len i32)
    (memory.copy $big $small (local.get $dst) (local.get $src) (local.get $len)))

  ;; Sum the bytes in the 64-bit memory range [$ptr, $ptr + $len), each read as
  ;; an unsigned byte, and return the total as i64. Reads only; traps if the
  ;; range runs past the end of the memory.
  (func (export "sum_big") (param $ptr i64) (param $len i64) (result i64)
    (local $end i64) (local $sum i64)
    (local.set $end (i64.add (local.get $ptr) (local.get $len)))
    (block $done
      (loop $l
        (br_if $done (i64.ge_u (local.get $ptr) (local.get $end)))
        (local.set $sum (i64.add (local.get $sum) (i64.load8_u $big (local.get $ptr))))
        (local.set $ptr (i64.add (local.get $ptr) (i64.const 1)))
        (br $l)))
    (local.get $sum))
)
