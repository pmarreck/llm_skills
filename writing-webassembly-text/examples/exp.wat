;; exp(x) for f64, within 1 ulp, from + - * / and bit operations only
;; (after fdlibm's e_exp.c, Sun Microsystems 1993, as kept in musl and
;; FreeBSD: "Developed at SunPro... Permission to use, copy, modify, and
;; distribute this software is freely granted, provided that this notice is
;; preserved.").
;;
;; Techniques shown:
;; - Cody-Waite argument reduction: x = k*ln2 + r with ln2 split into a high
;;   part with trailing zero bits (so k*ln2_hi is exact) and a low part kept
;;   separate until the last step, so no FMA is needed.
;; - A rational correction instead of a long polynomial: with
;;   c = r - r^2 (P1 + r^2 (P2 + ... P5)), exp(r) = 1 + 2r / (2 - c), which
;;   needs only five coefficients for under 1 ulp.
;; - Scaling by 2^k through the exponent bits, in two steps near the ends of
;;   the range so that subnormal results round once.
;; - Hex-float constants, which copy library values bit for bit.
;; The result is the same on every engine: only + - * / and conversions are
;; used, and all are exactly specified (NaN payloads aside).
;; Tested within 1 ulp of correctly rounded values from an exact BigInt oracle.
(module
  (func $scale (param $y f64) (param $k i32) (result f64)
    ;; y * 2^k for k in [-1021, 1023] by building 2^k from its exponent bits.
    (f64.mul (local.get $y)
             (f64.reinterpret_i64 (i64.shl (i64.extend_i32_s (i32.add (local.get $k) (i32.const 1023)))
                                           (i64.const 52)))))

  ;; exp(x) for f64, accurate to within 1 ulp. Returns NaN for NaN input, +inf
  ;; when x is above about 709.78 (overflow), and +0 when x is below about
  ;; -745.13 (underflow to zero). Pure computation: touches no memory, never traps.
  (func (export "exp") (param $x f64) (result f64)
    (local $k i32) (local $kd f64) (local $hi f64) (local $lo f64) (local $r f64)
    (local $t f64) (local $c f64) (local $y f64)
    ;; Special values and the range where the result over- or underflows.
    (if (f64.ne (local.get $x) (local.get $x)) (then (return (f64.add (local.get $x) (local.get $x)))))  ;; NaN
    (if (f64.gt (local.get $x) (f64.const 0x1.62e42fefa39efp+9))   ;; 709.782712893384: exp overflows
      (then (return (f64.const inf))))
    (if (f64.lt (local.get $x) (f64.const -0x1.74910d52d3051p+9))  ;; -745.1332191019411: rounds to 0
      (then (return (f64.const 0))))
    ;; fdlibm's formula returns e one ulp high; V8's port special-cases it too.
    (if (f64.eq (local.get $x) (f64.const 1)) (then (return (f64.const 0x1.5bf0a8b145769p+1))))
    ;; |x| < 2^-28: exp(x) rounds to 1 + x.
    (if (f64.lt (f64.abs (local.get $x)) (f64.const 0x1p-28))
      (then (return (f64.add (f64.const 1) (local.get $x)))))
    ;; k = nearest(x / ln2); hi - lo = r = x - k*ln2, with lo kept apart.
    (local.set $kd (f64.nearest (f64.mul (local.get $x) (f64.const 0x1.71547652b82fep+0))))   ;; 1/ln2
    (local.set $k (i32.trunc_f64_s (local.get $kd)))
    (local.set $hi (f64.sub (local.get $x) (f64.mul (local.get $kd) (f64.const 0x1.62e42feep-1))))  ;; ln2_hi
    (local.set $lo (f64.mul (local.get $kd) (f64.const 0x1.a39ef35793c76p-33)))                     ;; ln2_lo
    (local.set $r (f64.sub (local.get $hi) (local.get $lo)))
    ;; c = r - t*(P1 + t*(P2 + t*(P3 + t*(P4 + t*P5)))), t = r^2
    (local.set $t (f64.mul (local.get $r) (local.get $r)))
    (local.set $c (f64.sub (local.get $r)
      (f64.mul (local.get $t)
        (f64.add (f64.const 0x1.555555555553ep-3)                    ;; P1  1.66666666666666019037e-01
          (f64.mul (local.get $t)
            (f64.add (f64.const -0x1.6c16c16bebd93p-9)               ;; P2 -2.77777777770155933842e-03
              (f64.mul (local.get $t)
                (f64.add (f64.const 0x1.1566aaf25de2cp-14)           ;; P3  6.61375632143793436117e-05
                  (f64.mul (local.get $t)
                    (f64.add (f64.const -0x1.bbd41c5d26bf1p-20)      ;; P4 -1.65339022054652515390e-06
                      (f64.mul (local.get $t) (f64.const 0x1.6376972bea4d0p-25))))))))))))   ;; P5 4.13813679705723846039e-08
    ;; y = exp(r) = 1 - ((lo - r*c/(2 - c)) - hi)
    (local.set $y (f64.sub (f64.const 1)
      (f64.sub (f64.sub (local.get $lo)
                        (f64.div (f64.mul (local.get $r) (local.get $c)) (f64.sub (f64.const 2) (local.get $c))))
               (local.get $hi))))
    ;; Scale by 2^k. k is in [-1075, 1024] here; split the extremes so each
    ;; factor is a normal power of two and only the last multiply rounds.
    (if (i32.gt_s (local.get $k) (i32.const 1023))
      (then (return (f64.mul (call $scale (local.get $y) (i32.const 1023)) (f64.const 2)))))
    (if (i32.lt_s (local.get $k) (i32.const -1021))
      (then (return (f64.mul (call $scale (local.get $y) (i32.add (local.get $k) (i32.const 1000)))
                             (f64.const 0x1p-1000)))))
    (call $scale (local.get $y) (local.get $k)))
)
