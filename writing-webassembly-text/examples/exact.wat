;; Exact integer arithmetic without floats: rationals and fixed-point decimals.
;;
;; Techniques shown:
;; - 64x64 -> 128-bit multiply from 32-bit limbs ($mul_wide_u) and 128/64
;;   division ($divlu, Knuth's algorithm D with 32-bit digits, after Hacker's
;;   Delight). Engines with the wide-arithmetic proposal can replace
;;   $mul_wide_u with i64.mul_wide_u, but V8 (Node, Chrome) rejects it today.
;; - Shift counts are taken modulo the bit width: (i64.shr_u x (i64.const 64))
;;   returns x, not 0. $divlu special-cases a zero normalization shift for it.
;; - Binary GCD with i64.ctz on unsigned magnitudes, so |INT64_MIN| = 2^63 is
;;   representable during the computation.
;; - Knuth's fraction addition (TAOCP 4.5.1): reduce the inputs, split the
;;   denominators by d1 = gcd(b, d), and divide the 128-bit cross sum by
;;   d2 = gcd(t, d1). Intermediates overflow only when the true result does.
;; - Rounding a quotient in seven modes from (q, r) alone. "Is the remainder at
;;   least half the divisor" compares |r| with |d| - |r| instead of doubling
;;   |r|, which would overflow once |d| > 2^62.
;; - i64.div_s traps on division by zero and on INT64_MIN / -1, which is exactly
;;   when div_round must trap anyway; i64.rem_s never traps on INT64_MIN % -1.
(module
  ;; ---- 128-bit helpers ------------------------------------------------------

  ;; Full unsigned product of two u64 values, returned as (lo, hi).
  (func $mul_wide_u (param $a i64) (param $b i64) (result i64 i64)
    (local $a0 i64) (local $a1 i64) (local $b0 i64) (local $b1 i64)
    (local $w0 i64) (local $t i64) (local $w1 i64)
    (local.set $a0 (i64.and (local.get $a) (i64.const 0xFFFFFFFF)))
    (local.set $a1 (i64.shr_u (local.get $a) (i64.const 32)))
    (local.set $b0 (i64.and (local.get $b) (i64.const 0xFFFFFFFF)))
    (local.set $b1 (i64.shr_u (local.get $b) (i64.const 32)))
    (local.set $w0 (i64.mul (local.get $a0) (local.get $b0)))
    (local.set $t (i64.add (i64.mul (local.get $a1) (local.get $b0)) (i64.shr_u (local.get $w0) (i64.const 32))))
    (local.set $w1 (i64.add (i64.mul (local.get $a0) (local.get $b1)) (i64.and (local.get $t) (i64.const 0xFFFFFFFF))))
    (i64.mul (local.get $a) (local.get $b))                          ;; lo: the wrapping product
    (i64.add (i64.add (i64.mul (local.get $a1) (local.get $b1)) (i64.shr_u (local.get $t) (i64.const 32)))
             (i64.shr_u (local.get $w1) (i64.const 32))))           ;; hi

  ;; (hi:lo) / d for unsigned values with hi < d (so the quotient fits in 64
  ;; bits). Returns (quotient, remainder).
  (func $divlu (param $hi i64) (param $lo i64) (param $d i64) (result i64 i64)
    (local $s i64) (local $dh i64) (local $dl i64) (local $l1 i64) (local $l0 i64)
    (local $q1 i64) (local $q0 i64) (local $r i64) (local $rem i64)
    ;; Normalize so the divisor's top bit is set.
    (local.set $s (i64.clz (local.get $d)))
    (if (i64.ne (local.get $s) (i64.const 0))
      (then
        (local.set $d (i64.shl (local.get $d) (local.get $s)))
        (local.set $hi (i64.or (i64.shl (local.get $hi) (local.get $s))
                               (i64.shr_u (local.get $lo) (i64.sub (i64.const 64) (local.get $s)))))
        (local.set $lo (i64.shl (local.get $lo) (local.get $s)))))
    (local.set $dh (i64.shr_u (local.get $d) (i64.const 32)))
    (local.set $dl (i64.and (local.get $d) (i64.const 0xFFFFFFFF)))
    (local.set $l1 (i64.shr_u (local.get $lo) (i64.const 32)))
    (local.set $l0 (i64.and (local.get $lo) (i64.const 0xFFFFFFFF)))
    ;; First quotient digit: estimate from the top digits, correct at most twice.
    (local.set $q1 (i64.div_u (local.get $hi) (local.get $dh)))
    (local.set $r (i64.rem_u (local.get $hi) (local.get $dh)))
    (block $q1_ok
      (loop $fix1
        (br_if $q1_ok (i64.ge_u (local.get $r) (i64.const 0x100000000)))
        (br_if $q1_ok (i32.and
          (i64.lt_u (local.get $q1) (i64.const 0x100000000))
          (i64.le_u (i64.mul (local.get $q1) (local.get $dl))
                    (i64.or (i64.shl (local.get $r) (i64.const 32)) (local.get $l1)))))
        (local.set $q1 (i64.sub (local.get $q1) (i64.const 1)))
        (local.set $r (i64.add (local.get $r) (local.get $dh)))
        (br $fix1)))
    (local.set $rem (i64.sub (i64.or (i64.shl (local.get $hi) (i64.const 32)) (local.get $l1))
                             (i64.mul (local.get $q1) (local.get $d))))
    ;; Second quotient digit, the same way.
    (local.set $q0 (i64.div_u (local.get $rem) (local.get $dh)))
    (local.set $r (i64.rem_u (local.get $rem) (local.get $dh)))
    (block $q0_ok
      (loop $fix0
        (br_if $q0_ok (i64.ge_u (local.get $r) (i64.const 0x100000000)))
        (br_if $q0_ok (i32.and
          (i64.lt_u (local.get $q0) (i64.const 0x100000000))
          (i64.le_u (i64.mul (local.get $q0) (local.get $dl))
                    (i64.or (i64.shl (local.get $r) (i64.const 32)) (local.get $l0)))))
        (local.set $q0 (i64.sub (local.get $q0) (i64.const 1)))
        (local.set $r (i64.add (local.get $r) (local.get $dh)))
        (br $fix0)))
    (i64.or (i64.shl (local.get $q1) (i64.const 32)) (local.get $q0))
    (i64.shr_u (i64.sub (i64.or (i64.shl (local.get $rem) (i64.const 32)) (local.get $l0))
                        (i64.mul (local.get $q0) (local.get $d)))
               (local.get $s)))

  ;; (hi:lo) mod d for any unsigned 128-bit value and d != 0.
  (func $rem128 (param $hi i64) (param $lo i64) (param $d i64) (result i64)
    (call $divlu (i64.rem_u (local.get $hi) (local.get $d)) (local.get $lo) (local.get $d))
    (return))  ;; the remainder is on top; the quotient below it is dropped by return

  ;; |x| as an unsigned value (|INT64_MIN| = 2^63 is fine as u64).
  (func $abs_u (param $x i64) (result i64)
    (select (i64.sub (i64.const 0) (local.get $x)) (local.get $x) (i64.lt_s (local.get $x) (i64.const 0))))

  ;; ---- Rationals ------------------------------------------------------------

  ;; Binary GCD of unsigned values; ugcd(0, 0) = 0.
  (func $ugcd (param $a i64) (param $b i64) (result i64)
    (local $shift i64) (local $t i64)
    (if (i64.eqz (local.get $a)) (then (return (local.get $b))))
    (if (i64.eqz (local.get $b)) (then (return (local.get $a))))
    (local.set $shift (i64.ctz (i64.or (local.get $a) (local.get $b))))
    (local.set $a (i64.shr_u (local.get $a) (i64.ctz (local.get $a))))
    (loop $l
      (local.set $b (i64.shr_u (local.get $b) (i64.ctz (local.get $b))))
      (if (i64.gt_u (local.get $a) (local.get $b))
        (then (local.set $t (local.get $a)) (local.set $a (local.get $b)) (local.set $b (local.get $t))))
      (local.set $b (i64.sub (local.get $b) (local.get $a)))
      (br_if $l (i64.ne (local.get $b) (i64.const 0))))
    (i64.shl (local.get $a) (local.get $shift)))

  ;; Greatest common divisor of two signed i64 values, always non-negative;
  ;; gcd(0, 0) = 0. Traps only when the true result is 2^63, which does not fit
  ;; in a signed i64 (gcd of INT64_MIN with 0 or with INT64_MIN).
  (func (export "gcd") (param $a i64) (param $b i64) (result i64)
    (local $g i64)
    (local.set $g (call $ugcd (call $abs_u (local.get $a)) (call $abs_u (local.get $b))))
    ;; Only 2^63 (from INT64_MIN and 0 or INT64_MIN) is not a valid result.
    (if (i64.lt_s (local.get $g) (i64.const 0)) (then (unreachable)))
    (local.get $g))

  ;; Exact sum of the rationals an/ad and bn/bd, returned as (numerator,
  ;; denominator) in lowest terms with a positive denominator; the sign lives in
  ;; the numerator and a zero sum is (0, 1). Either denominator may be negative.
  ;; Traps if a denominator is zero or if the reduced result does not fit in
  ;; i64. Intermediate values are held in 128 bits, so it traps only when the
  ;; true answer overflows.
  (func (export "rat_add") (param $an i64) (param $ad i64) (param $bn i64) (param $bd i64) (result i64 i64)
    (local $a i64) (local $b i64) (local $c i64) (local $d i64)   ;; magnitudes: a/b + c/d
    (local $aneg i32) (local $cneg i32) (local $g i64)
    (local $d1 i64) (local $x i64) (local $y i64)
    (local $p_lo i64) (local $p_hi i64) (local $q_lo i64) (local $q_hi i64)
    (local $t_lo i64) (local $t_hi i64) (local $tneg i32) (local $d2 i64)
    (local $num i64) (local $den_lo i64) (local $den_hi i64) (local $r i64)
    (if (i32.or (i64.eqz (local.get $ad)) (i64.eqz (local.get $bd))) (then (unreachable)))
    ;; Sign-magnitude form, sign carried by the numerator, each input reduced.
    (local.set $aneg (i32.xor (i64.lt_s (local.get $an) (i64.const 0)) (i64.lt_s (local.get $ad) (i64.const 0))))
    (local.set $cneg (i32.xor (i64.lt_s (local.get $bn) (i64.const 0)) (i64.lt_s (local.get $bd) (i64.const 0))))
    (local.set $a (call $abs_u (local.get $an)))
    (local.set $b (call $abs_u (local.get $ad)))
    (local.set $c (call $abs_u (local.get $bn)))
    (local.set $d (call $abs_u (local.get $bd)))
    (local.set $g (call $ugcd (local.get $a) (local.get $b)))
    (local.set $a (i64.div_u (local.get $a) (local.get $g)))
    (local.set $b (i64.div_u (local.get $b) (local.get $g)))
    (local.set $g (call $ugcd (local.get $c) (local.get $d)))
    (local.set $c (i64.div_u (local.get $c) (local.get $g)))
    (local.set $d (i64.div_u (local.get $d) (local.get $g)))
    ;; t = a*(d/d1) +- c*(b/d1) as a signed 128-bit sign-magnitude value.
    (local.set $d1 (call $ugcd (local.get $b) (local.get $d)))
    (local.set $x (i64.div_u (local.get $d) (local.get $d1)))
    (local.set $y (i64.div_u (local.get $b) (local.get $d1)))
    (call $mul_wide_u (local.get $a) (local.get $x)) (local.set $p_hi) (local.set $p_lo)
    (call $mul_wide_u (local.get $c) (local.get $y)) (local.set $q_hi) (local.set $q_lo)
    (if (i32.eq (local.get $aneg) (local.get $cneg))
      (then  ;; same signs: add magnitudes (cannot pass 2^128: each is below 2^127)
        (local.set $t_lo (i64.add (local.get $p_lo) (local.get $q_lo)))
        (local.set $t_hi (i64.add (i64.add (local.get $p_hi) (local.get $q_hi))
                                  (i64.extend_i32_u (i64.lt_u (local.get $t_lo) (local.get $p_lo)))))
        (local.set $tneg (local.get $aneg)))
      (else  ;; opposite signs: subtract the smaller magnitude from the larger
        (if (i32.or (i64.gt_u (local.get $p_hi) (local.get $q_hi))
                    (i32.and (i64.eq (local.get $p_hi) (local.get $q_hi)) (i64.ge_u (local.get $p_lo) (local.get $q_lo))))
          (then
            (local.set $t_lo (i64.sub (local.get $p_lo) (local.get $q_lo)))
            (local.set $t_hi (i64.sub (i64.sub (local.get $p_hi) (local.get $q_hi))
                                      (i64.extend_i32_u (i64.lt_u (local.get $p_lo) (local.get $q_lo)))))
            (local.set $tneg (local.get $aneg)))
          (else
            (local.set $t_lo (i64.sub (local.get $q_lo) (local.get $p_lo)))
            (local.set $t_hi (i64.sub (i64.sub (local.get $q_hi) (local.get $p_hi))
                                      (i64.extend_i32_u (i64.lt_u (local.get $q_lo) (local.get $p_lo)))))
            (local.set $tneg (local.get $cneg))))))
    (if (i64.eqz (i64.or (local.get $t_lo) (local.get $t_hi)))
      (then (return (i64.const 0) (i64.const 1))))
    ;; d2 = gcd(t, d1) = gcd(t mod d1, d1); numerator = t / d2.
    (local.set $d2 (call $ugcd (call $rem128 (local.get $t_hi) (local.get $t_lo) (local.get $d1)) (local.get $d1)))
    (if (i64.ge_u (local.get $t_hi) (local.get $d2)) (then (unreachable)))   ;; quotient needs > 64 bits
    (call $divlu (local.get $t_hi) (local.get $t_lo) (local.get $d2)) (local.set $r) (local.set $num)
    ;; denominator = (b/d1) * (d/d2)
    (call $mul_wide_u (local.get $y) (i64.div_u (local.get $d) (local.get $d2))) (local.set $den_hi) (local.set $den_lo)
    (if (i32.or (i64.ne (local.get $den_hi) (i64.const 0)) (i64.lt_s (local.get $den_lo) (i64.const 0)))
      (then (unreachable)))
    ;; A negative numerator may reach 2^63; a positive one must stay below it.
    (if (i64.lt_s (local.get $num) (i64.const 0))
      (then (if (i32.or (i32.eqz (local.get $tneg)) (i64.ne (local.get $num) (i64.const 0x8000000000000000)))
        (then (unreachable)))))
    (select (i64.sub (i64.const 0) (local.get $num)) (local.get $num) (local.get $tneg))
    (local.get $den_lo))

  ;; ---- Rounding and decimal fixed point -------------------------------------

  ;; a / b rounded per mode: 0 toward zero, 1 floor, 2 ceiling, 3 half away
  ;; from zero, 4 half to even, 5 half toward zero, 6 away from zero.
  (func $div_round (export "div_round") (param $a i64) (param $b i64) (param $mode i32) (result i64)
    (local $q i64) (local $r i64) (local $away i64) (local $neg i32)
    (local $rabs i64) (local $rest i64)
    (if (i32.gt_u (local.get $mode) (i32.const 6)) (then (unreachable)))
    (local.set $q (i64.div_s (local.get $a) (local.get $b)))   ;; traps: b = 0, INT64_MIN / -1
    (local.set $r (i64.rem_s (local.get $a) (local.get $b)))   ;; sign follows a
    (if (i64.eqz (local.get $r)) (then (return (local.get $q))))
    (local.set $neg (i64.lt_s (i64.xor (local.get $a) (local.get $b)) (i64.const 0)))
    ;; One unit away from zero. Cannot overflow: r != 0 implies |b| >= 2.
    (local.set $away (i64.add (local.get $q) (select (i64.const -1) (i64.const 1) (local.get $neg))))
    (local.set $rabs (call $abs_u (local.get $r)))
    (local.set $rest (i64.sub (call $abs_u (local.get $b)) (local.get $rabs)))   ;; |b| - |r| > 0
    (block $toward (block $up
      (block $m6 (block $m5 (block $m4 (block $m3 (block $m2 (block $m1 (block $m0
        (br_table $m0 $m1 $m2 $m3 $m4 $m5 $m6 (local.get $mode)))
        (br $toward))                                                              ;; 0 toward zero
        (br_if $up (local.get $neg)) (br $toward))                                 ;; 1 floor
        (br_if $toward (local.get $neg)) (br $up))                                 ;; 2 ceiling
        (br_if $up (i64.ge_u (local.get $rabs) (local.get $rest))) (br $toward))   ;; 3 half away
        (br_if $up (i64.gt_u (local.get $rabs) (local.get $rest)))                 ;; 4 half even
        (br_if $toward (i64.lt_u (local.get $rabs) (local.get $rest)))
        (br_if $up (i32.wrap_i64 (i64.and (local.get $q) (i64.const 1)))) (br $toward))
        (br_if $up (i64.gt_u (local.get $rabs) (local.get $rest))) (br $toward))   ;; 5 half toward zero
      (br $up))                                                                    ;; 6 away from zero
      (return (local.get $away)))
    (local.get $q))

  ;; Product of two decimals with 6 fractional digits, rounded half to even.
  (func (export "dec_mul") (param $a i64) (param $b i64) (result i64)
    (local $neg i32) (local $lo i64) (local $hi i64) (local $q i64) (local $r i64)
    (local.set $neg (i64.lt_s (i64.xor (local.get $a) (local.get $b)) (i64.const 0)))
    (call $mul_wide_u (call $abs_u (local.get $a)) (call $abs_u (local.get $b)))
    (local.set $hi) (local.set $lo)
    ;; |a*b| < 2^126 and 10^6 > 2^19, so hi / 10^6 fits; it must be zero for
    ;; the quotient to fit in 64 bits at all.
    (if (i64.ge_u (local.get $hi) (i64.const 1000000)) (then (unreachable)))
    (call $divlu (local.get $hi) (local.get $lo) (i64.const 1000000)) (local.set $r) (local.set $q)
    ;; Anything above 2^63 cannot fit; rejecting it now also keeps q + 1 from wrapping.
    (if (i64.gt_u (local.get $q) (i64.const 0x8000000000000000)) (then (unreachable)))
    ;; Half to even on the magnitude (symmetric, so the sign does not matter).
    (if (i32.or (i64.gt_u (local.get $r) (i64.sub (i64.const 1000000) (local.get $r)))
                (i32.and (i64.eq (local.get $r) (i64.const 500000))
                         (i32.wrap_i64 (i64.and (local.get $q) (i64.const 1)))))
      (then (local.set $q (i64.add (local.get $q) (i64.const 1)))))
    ;; Fit check: positive results stop at 2^63 - 1, negative ones at 2^63.
    (if (i64.lt_s (local.get $q) (i64.const 0))
      (then (if (i32.or (i32.eqz (local.get $neg)) (i64.ne (local.get $q) (i64.const 0x8000000000000000)))
        (then (unreachable)))))
    (select (i64.sub (i64.const 0) (local.get $q)) (local.get $q) (local.get $neg)))
)
