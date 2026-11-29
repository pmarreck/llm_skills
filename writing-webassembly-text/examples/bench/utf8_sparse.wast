(module
  (import "m" "memory" (memory 1))
  (import "m" "utf8_valid" (func $v (param i32 i32) (result i32)))
  (func (export "sparse") (result i32) (local $i i32) (local $s i32) (local $p i32)
    ;; Mostly ASCII with one two-byte sequence every 100 bytes, like English
    ;; text with occasional accented letters or curly quotes.
    (if (i32.lt_u (memory.size) (i32.const 18)) (then (drop (memory.grow (i32.sub (i32.const 18) (memory.size))))))
    (memory.fill (i32.const 65536) (i32.const 97) (i32.const 1048576))
    (local.set $p (i32.const 65586))
    (loop $f (i32.store8 (local.get $p) (i32.const 0xC3)) (i32.store8 offset=1 (local.get $p) (i32.const 0xA9))
      (br_if $f (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 100))) (i32.const 1114000))))
    (loop $l (local.set $s (i32.add (local.get $s) (call $v (i32.const 65536) (i32.const 1048576))))
      (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 3000))))
    (local.get $s)))
(assert_return (invoke "sparse") (i32.const 3000))
