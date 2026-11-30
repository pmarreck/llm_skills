;; Decimal formatting and parsing of i64 without floats.
;;
;; Techniques shown:
;; - Work on the unsigned magnitude: |INT64_MIN| = 2^63 does not fit in i64,
;;   but 0 - x computed in i64 and read as unsigned is exactly 2^63.
;; - Two digits per division with a 200-byte "00".."99" table in a data
;;   segment, filling a buffer from the end (about half the divisions of a
;;   digit-at-a-time loop).
;; - Overflow-checked accumulation while parsing: before value * 10 + digit,
;;   check value against (limit - digit) / 10, where the limit is 2^63 - 1 for
;;   positive input and 2^63 for negative. Accumulating in unsigned arithmetic
;;   makes "-9223372036854775808" parse without special cases.
;; - A multi-value result (i64 i32) instead of an out-pointer.
(module
  (memory (export "memory") 1)
  ;; Data lives below 1024; callers use the rest of memory.
  (data (i32.const 256)
    "00010203040506070809101112131415161718192021222324252627282930313233343536373839"
    "40414243444546474849505152535455565758596061626364656667686970717273747576777879"
    "8081828384858687888990919293949596979899")
  (global $PAIRS i32 (i32.const 256))
  (global $SCRATCH i32 (i32.const 512))   ;; 20-byte buffer, filled from the end

  ;; Write the signed value $x as decimal ASCII (with a leading '-' when
  ;; negative, no padding and no terminator) at $dst and return the number of
  ;; bytes written, at most 20. $dst needs room for that many bytes. Handles
  ;; the full i64 range including INT64_MIN. Uses the scratch buffer at 512..531
  ;; as workspace, so $dst should not overlap it.
  (func (export "i64_to_dec") (param $x i64) (param $dst i32) (result i32)
    (local $m i64) (local $p i32) (local $neg i32) (local $len i32) (local $r i32)
    (local.set $neg (i64.lt_s (local.get $x) (i64.const 0)))
    (local.set $m (select (i64.sub (i64.const 0) (local.get $x)) (local.get $x) (local.get $neg)))
    (local.set $p (i32.add (global.get $SCRATCH) (i32.const 20)))
    ;; Two digits at a time while at least three remain.
    (block $two_done
      (loop $two
        (br_if $two_done (i64.lt_u (local.get $m) (i64.const 100)))
        (local.set $r (i32.wrap_i64 (i64.rem_u (local.get $m) (i64.const 100))))
        (local.set $m (i64.div_u (local.get $m) (i64.const 100)))
        (local.set $p (i32.sub (local.get $p) (i32.const 2)))
        (i32.store16 (local.get $p) (i32.load16_u (i32.add (global.get $PAIRS) (i32.shl (local.get $r) (i32.const 1)))))
        (br $two)))
    ;; The last one or two digits.
    (if (i64.ge_u (local.get $m) (i64.const 10))
      (then
        (local.set $p (i32.sub (local.get $p) (i32.const 2)))
        (i32.store16 (local.get $p) (i32.load16_u (i32.add (global.get $PAIRS)
          (i32.shl (i32.wrap_i64 (local.get $m)) (i32.const 1))))))
      (else
        (local.set $p (i32.sub (local.get $p) (i32.const 1)))
        (i32.store8 (local.get $p) (i32.add (i32.const 48) (i32.wrap_i64 (local.get $m))))))
    (if (local.get $neg)
      (then (local.set $p (i32.sub (local.get $p) (i32.const 1)))
            (i32.store8 (local.get $p) (i32.const 45))))   ;; '-'
    (local.set $len (i32.sub (i32.add (global.get $SCRATCH) (i32.const 20)) (local.get $p)))
    (memory.copy (local.get $dst) (local.get $p) (local.get $len))
    (local.get $len))

  ;; Parse the $len bytes at $src as a decimal i64 with an optional '+' or '-'
  ;; sign. Returns (value, 1) on success and (0, 0) on failure. Failure means
  ;; an empty string, a sign with no digits, any non-digit byte, or a value
  ;; outside the i64 range (INT64_MIN is accepted). Only reads memory.
  (func (export "parse_dec") (param $src i32) (param $len i32) (result i64 i32)
    (local $end i32) (local $neg i32) (local $c i32) (local $v i64) (local $limit i64) (local $d i64)
    (local.set $end (i32.add (local.get $src) (local.get $len)))
    (block $fail
      (br_if $fail (i32.eqz (local.get $len)))
      (local.set $c (i32.load8_u (local.get $src)))
      (if (i32.or (i32.eq (local.get $c) (i32.const 43)) (i32.eq (local.get $c) (i32.const 45)))   ;; '+' '-'
        (then
          (local.set $neg (i32.eq (local.get $c) (i32.const 45)))
          (local.set $src (i32.add (local.get $src) (i32.const 1)))))
      (br_if $fail (i32.ge_u (local.get $src) (local.get $end)))   ;; a sign needs digits
      ;; 2^63 - 1 for positive input, 2^63 for negative.
      (local.set $limit (i64.add (i64.const 0x7FFFFFFFFFFFFFFF) (i64.extend_i32_u (local.get $neg))))
      (loop $digit
        (local.set $d (i64.extend_i32_u (i32.sub (i32.load8_u (local.get $src)) (i32.const 48))))
        (br_if $fail (i64.gt_u (local.get $d) (i64.const 9)))   ;; also catches bytes below '0'
        (br_if $fail (i64.gt_u (local.get $v)
                               (i64.div_u (i64.sub (local.get $limit) (local.get $d)) (i64.const 10))))
        (local.set $v (i64.add (i64.mul (local.get $v) (i64.const 10)) (local.get $d)))
        (br_if $digit (i32.lt_u (local.tee $src (i32.add (local.get $src) (i32.const 1))) (local.get $end))))
      (return (select (i64.sub (i64.const 0) (local.get $v)) (local.get $v) (local.get $neg)) (i32.const 1)))
    (i64.const 0) (i32.const 0))
)
