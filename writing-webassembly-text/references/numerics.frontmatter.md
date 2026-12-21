---json
{"skill":"writing-webassembly-text","description":"Numerics","tags":["writing-webassembly-text","reference","WAT","WASM","numerics","floating-point"]}
---

# Numerics

Integer arithmetic in Wasm is exact, deterministic and portable. Floating
point is deterministic too, with two exceptions (NaN bits and relaxed SIMD).
Exact results with no float surprises therefore come from integers: rationals,
fixed point and scaled decimals. [exact.wat](../examples/exact.wat) and
[fmt.wat](../examples/fmt.wat) implement the techniques below, tested against
exact BigInt arithmetic.

## Integer semantics

- Integers have no sign; the instruction decides: `div_s`/`div_u`,
  `rem_s`/`rem_u`, `lt_s`/`lt_u`, `shr_s`/`shr_u`, `extend_i32_s`/`_u`,
  `load8_s`/`load8_u`. `add`, `sub`, `mul`, `and`, `or`, `xor`, `shl` and
  `eq` are the same for both.
- Arithmetic wraps modulo 2^32 or 2^64. Nothing traps on overflow except
  `div_s` of INT_MIN by -1.
- Traps: `div_s`, `div_u`, `rem_s` and `rem_u` by zero; `div_s` INT_MIN / -1.
  `rem_s` INT_MIN % -1 is 0 and does not trap. Trapping float-to-int
  conversions (`i32.trunc_f64_s` and so on) trap on NaN or out of range; the
  `trunc_sat` forms saturate instead (NaN becomes 0).
- Shift and rotate counts are taken modulo the width: `(i32.shl x (i32.const 32))`
  is x and `(i64.shr_u x (i64.const 64))` is x. Guard a computed count that
  can reach the width (the normalization step of a division routine is the
  classic case).
- `clz`, `ctz` and `popcnt` are single instructions on modern hardware:
  `clz(0)` is the width, `ctz(0)` is the width. floor(log2 n) = 31 - clz(n)
  for n > 0. Power-of-two test: `popcnt(x) == 1`.
- `i32.extend8_s`, `i32.extend16_s`, `i64.extend8_s/16_s/32_s` sign-extend in
  place; `i64.extend_i32_s/u` widens; `i32.wrap_i64` truncates.
- `select` evaluates both operands and is branch-free for integers on x86 and
  arm64 (`cmov`/`csel`). An `i32` comparison result is 0 or 1 and can be added
  directly: `count += (x == y)`.

## Overflow detection without wider types

| Operation | Overflow when |
|---|---|
| signed `r = a + b` | `((a ^ r) & (b ^ r)) < 0` |
| signed `r = a - b` | `((a ^ b) & (a ^ r)) < 0` |
| unsigned `r = a + b` | `r <u a` |
| unsigned `r = a - b` | `a <u b` (borrow) |
| unsigned `a * b` | high half of the 128-bit product is nonzero |
| signed `a * b` | the signed high half differs from the low half's sign extension (`lo >>s 63`) |

Checking a signed multiply by dividing back (`r / a != b`) needs care: it
traps when a is 0, and when a is -1 and r is INT_MIN.

## 128-bit arithmetic

The wide-arithmetic proposal (phase 4 since 2026-08-10) adds
`i64.mul_wide_s`, `i64.mul_wide_u`, `i64.add128` and `i64.sub128`, each
returning (low, high) with the high word on top of the stack. Wasmtime 50 runs
them by default. Node 24's V8 rejects the opcodes, and newer V8 (Node 26)
has them only behind `--wasm-wide-arithmetic`; Firefox has them behind a flag,
and among Apple builds only Safari Technology Preview has them. Until your targets ship it, build the operations
from 32-bit limbs, as `$mul_wide_u` in [exact.wat](../examples/exact.wat)
does:

```text
a = a1:a0, b = b1:b0 (32-bit halves)
w0 = a0*b0;  t = a1*b0 + (w0 >> 32);  w1 = a0*b1 + (t & 0xFFFFFFFF)
hi = a1*b1 + (t >> 32) + (w1 >> 32);  lo = a*b (the ordinary wrapping product)
```

Every partial product is a 32x32 multiply that fits in an i64, and no sum
overflows. For the signed high half, subtract b when a < 0 and a when b < 0.

128/64 division: `$divlu` in exact.wat is Knuth's algorithm D with 32-bit
digits (after Hacker's Delight `divlu`). Its precondition is hi <u d, which is
also the test for "the quotient fits in 64 bits", and it catches d = 0. To
divide a full 128-bit value, divide the high word first, then divide
(hi mod d):lo. Normalize the divisor with `clz` and guard the zero shift.

Division by a constant: write the literal (`(i64.div_u x (i64.const 1000000))`).
Cranelift and V8's optimizing tier replace it with a multiply-high sequence
(verified in both, 2026-11); a divisor held in a local or global stays a
hardware divide, tens of cycles on many CPUs. For a divisor reused many times
but unknown until run time, precompute a reciprocal (Granlund and Montgomery,
or Lemire's fastmod for 32-bit values).

## Exact rationals

Invariant: denominator > 0, gcd(|numerator|, denominator) = 1, zero is 0/1.

- **GCD.** Binary GCD (Stein) needs only `ctz`, shifts and subtraction:

  ```text
  if a == 0 return b; if b == 0 return a
  shift = ctz(a | b); a >>= ctz(a)
  loop: b >>= ctz(b); if a > b swap; b -= a; until b == 0
  return a << shift
  ```

  Work on unsigned magnitudes: |INT64_MIN| = 2^63 fits in a u64 even though it
  does not fit in an i64, so gcd(INT64_MIN, 0) = 2^63 is computable and then
  rejected as a result.
- **Addition** (Knuth, TAOCP vol. 2, 4.5.1). For a/b + c/d with both inputs
  reduced: d1 = gcd(b, d); t = a*(d/d1) + c*(b/d1) (up to 128 bits);
  d2 = gcd(t, d1); the result is (t/d2) / ((b/d1)*(d/d2)), already in lowest
  terms. Intermediates stay near the size of the result, so overflow means
  the result itself does not fit. The cross sum t can still need more than 64
  bits when the result fits ((2^62+1)/2 + (2^62+1)/2), so compute it in 128
  bits. Reduce the inputs first: unreduced inputs can overflow when the
  result fits.
- **Multiplication.** Cross-cancel before multiplying: with
  d1 = gcd(a, d) and d2 = gcd(c, b), (a/d1)*(c/d2) over (b/d2)*(d/d1) is
  already reduced.
- **Comparison.** a/b < c/d iff a*d < c*b, computed with a 128-bit signed
  product (denominators are positive).
- **Best approximation with a bounded denominator.** Expand into a continued
  fraction (Euclid's algorithm on numerator and denominator), take
  convergents h_n = a_n h_{n-1} + h_{n-2} and k_n = a_n k_{n-1} + k_{n-2}
  until k_n exceeds the bound, then compare the last convergent with the
  semiconvergent at t = floor((D - k_{n-2}) / k_{n-1}). Python's
  `Fraction.limit_denominator` is a convenient test oracle.

## Fixed point

A Qm.n number stores value * 2^n in an integer. Q16.16 in an i32 and Q32.32
in an i64 are common.

- Add and subtract directly (check overflow as above).
- Multiply: (a * b) >> n needs the double-width product. For Q16.16 use
  i64: `(i32.wrap_i64 (i64.shr_s (i64.mul (i64.extend_i32_s a) (i64.extend_i32_s b)) (i64.const 16)))`.
  For Q32.32, take bits 32..95 of the 128-bit product.
- Divide: (a << n) / b, with a double-width dividend.
- `shr_s` rounds toward negative infinity, not toward zero. To round to
  nearest, add 1 << (n-1) before shifting (ties toward +infinity), or use the
  remainder rules below for any other mode.

## Decimal fixed point

Money and other decimal quantities are integers with an implied scale:
1.5 at scale 10^6 is 1500000. Addition is exact. Multiplication produces
scale 10^12 and must be divided by 10^6 with an explicit rounding mode, which
needs a 128-bit product whenever operands exceed about 3 * 10^9 units
(`dec_mul` in exact.wat). Choose the scale for the smallest unit you must
represent, and the integer width for the largest value: an i64 at scale 10^6
reaches about 9.2 * 10^12. Libraries that need more use a 96-bit mantissa plus
a per-value scale of 0 to 28 (.NET `decimal`, Rust `rust_decimal`) or
arbitrary precision (Java `BigDecimal`).

## Rounding modes

Given n / d with truncated quotient q and remainder r (`div_s`, `rem_s`; r
takes the sign of n), let neg = the exact quotient is negative (n and d have
opposite signs), away = q - 1 if neg else q + 1, and compare |r| with
rest = |d| - |r| as unsigned numbers. **Do not compute 2|r|**: it overflows
once |d| > 2^62. If r = 0 every mode returns q.

| Mode | Also called | Result when r != 0 |
|---|---|---|
| toward zero | DOWN, truncate | q |
| away from zero | UP | away |
| floor | toward -infinity | neg ? away : q |
| ceiling | toward +infinity | neg ? q : away |
| half away from zero | HALF_UP (Java, Python), roundTiesToAway | \|r\| >= rest ? away : q |
| half toward zero | HALF_DOWN | \|r\| > rest ? away : q |
| half to even | HALF_EVEN, banker's, roundTiesToEven | \|r\| > rest, or \|r\| = rest and q odd ? away : q |
| half to odd | | \|r\| > rest, or \|r\| = rest and q even ? away : q |
| half ceiling, half floor | ICU | tie: toward +infinity, or toward -infinity |
| 05UP | Python ROUND_05UP | last digit of \|q\| is 0 or 5 ? away : q |
| stochastic | | away with probability \|r\| / \|d\| (a seeded PRNG passed in, never a clock) |

Notes:

- `q & 1` gives the parity of a negative two's-complement q correctly.
- away cannot overflow when r != 0, because then |d| >= 2.
- Round once, from the exact value. Rounding 2.4999 to 2.5 and then to 2 is
  the double-rounding bug; ROUND_05UP exists for unavoidable two-step cases.
- "Half up" means away from zero in Java and Python, which differs from the
  common floor(x + 0.5) (ties toward +infinity). JavaScript's `Math.round` is
  ties toward +infinity; Python's `round` is half to even.
- [exact.wat](../examples/exact.wat)'s `div_round` implements seven of these
  with a `br_table`, tested on 2,800 cases including INT64_MIN and divisors
  above 2^62.

## Floating point

- Scalar f32/f64 operations are IEEE 754 with round-to-nearest-even only;
  there is no rounding-mode control (a proposal is at phase 2).
- Results are bit-identical across engines for everything except NaN: when a
  result is NaN, its sign and payload are nondeterministic (canonical if all
  inputs were canonical, otherwise any arithmetic NaN). Compare NaNs with
  `f64.ne x x`, never by bits, and canonicalize before hashing or storing.
- Engines never fuse a separate `mul` and `add`. Core Wasm has no FMA; only
  relaxed SIMD's `relaxed_madd` may fuse, nondeterministically. Exact products
  come from Veltkamp splitting and Dekker's TwoProduct (multiply by
  134217729.0 = 2^27 + 1 to split), sums from Knuth's TwoSum.
- `f64.nearest` is round-half-even; `floor`, `ceil` and `trunc` exist. Use
  them rather than floor(x + 0.5).
- `f64.min`/`max` propagate NaN and order -0 below +0, unlike C's `fmin`.
  They cost a multi-instruction sequence on x86 (see performance).
- `f64.abs`, `neg` and `copysign` are bit operations and leave NaN payloads
  alone. Reinterpret (`i64.reinterpret_f64`) gives exact bit access.
- The deterministic profile (an appendix of the 3.0 spec) makes generated NaNs
  canonical and relaxed SIMD fixed; it is a definition embedders may
  implement, not a switch in your module.

## Transcendentals

A hand-written libm built from `+ - * / sqrt floor` produces the same bits on
every engine (except for NaNs), which is more than native libms promise.

**Method.** Reduce the argument to a small interval, approximate there with a
minimax polynomial (Remez or Sollya `fpminimax`, never a truncated Taylor
series of the same degree), then reconstruct.

- *exp*: x = k ln2 + r with k = nearest(x / ln2), |r| <= ln2/2, and
  exp(x) = 2^k exp(r), building 2^k by writing k + 1023 into the exponent
  bits. Use a two-part ln2 (Cody-Waite): ln2hi has trailing zero bits, so
  k*ln2hi is exact and r = (x - k*ln2hi) - k*ln2lo loses nothing without FMA.
  [exp.wat](../examples/exp.wat) is fdlibm's version (five coefficients and
  a rational correction, no table): within 1 ulp everywhere tested, correctly
  rounded on 90.2% of 20,000 random inputs, and bit-identical to V8's
  `Math.exp` (also an fdlibm port) on 200,000 inputs.
  Table-driven variants split further (2^(k/N) from a table of N = 128 entries,
  Tang's method), as musl and Arm's optimized-routines do, reaching about
  0.51 ulp.
- *log*: split x = 2^e * m with integer operations on the bits, choose a table
  entry near m, and approximate log(1 + small).
- *sin and cos*: reduce by pi/2 with a three-part constant (Cody-Waite; one
  round is good to 85 bits for |x| up to about 2^20 * pi/2), pick the kernel by
  the quadrant (n mod 4), and evaluate the fdlibm kernels. Arguments beyond
  that need Payne-Hanek reduction with a long table of 2/pi bits; either copy
  musl's `__rem_pio2_large` or document the supported domain.
- *pow*: exp(y log x) is only accurate to a few ulp unless log is computed in
  double-double; copy Arm's `pow` if you need under 1 ulp.

**Sources to copy from, with their licenses kept.** musl's `exp.c`,
`exp_data.c`, `log.c`, `log_data.c` and `pow.c` (Arm optimized-routines, MIT)
and its fdlibm-derived `__sin.c`, `__cos.c`, `__rem_pio2.c`, `atan.c` and
`atan2.c` (Sun's permissive notice), at <https://git.musl-libc.org/cgit/musl/tree/src/math>.
CORE-MATH (<https://core-math.gitlabpages.inria.fr/>, MIT) is correctly
rounded but relies on FMA, so porting it needs TwoProduct emulation.

Constants fetched from those sources on 2026-11-29 (copy them as hex floats;
WAT accepts them directly):

```text
musl exp (N = 128):  C2 = 0x1.ffffffffffdbdp-2  C3 = 0x1.555555555543cp-3
                     C4 = 0x1.55555cf172b91p-5  C5 = 0x1.1111167a4d017p-7
                     ln2hi/N = 0x1.62e42fefa0000p-8  ln2lo/N = 0x1.cf79abc9e3b3ap-47
                     (plus the 2^(i/N) table in exp_data.c)
Cody-Waite pi/2:     invpio2 = 0x3FE45F306DC9C883 (bits)  pio2_1 = 0x3FF921FB54400000
                     pio2_1t = 0x3DD0B4611A626331
fdlibm sin kernel:   S1 = -1.66666666666666324348e-01  S2 = 8.33333333332248946124e-03
                     S3 = -1.98412698298579493134e-04  S4 = 2.75573137070700676789e-06
                     S5 = -2.50507602534068634195e-08  S6 = 1.58969099521155010221e-10
```

**Testing.** Language models misremember digits, so never trust a constant or
a table without a test that would catch a wrong one. Compare against an
independent high-precision oracle (MPFR, mpmath, or exact BigInt series as in
[the vector generator](../examples/tests/exact/generate-vectors.mjs)) over
many inputs, including the edges (0, -0, subnormals, the overflow and
underflow thresholds, huge arguments, NaN, infinities), and assert an ulp
bound with integer arithmetic on the bit patterns: for finite positive
doubles, adjacent values differ by 1 in `i64.reinterpret_f64`.

A tolerance test certifies accuracy, not transcription. In exp.wat, zeroing the
lowest 8 to 12 bits of the P3, P5 or ln2lo constants changed none of 200,000
results, so those errors are harmless and no test can or should see them. The
same change to P1 (its lowest 8 bits) moved 5.9% of results by one ulp and
still passed the 1-ulp bound. To catch errors like that, also compare exact
bits against an independent implementation of the same algorithm (here V8's
fdlibm port, checked against the oracle when the vectors are generated), as
[exp's generator](../examples/tests/exp/generate-vectors.mjs) does, or
compare each constant's bits with its source text.

## Integer-only math

When floats are unwelcome, these cover most needs:

- **Integer square root.** Digit by digit: res = 0, bit = the highest even
  power of 4 <= n (from `clz`); while bit != 0: if n >= res + bit then
  n -= res + bit and res = (res >> 1) + bit, else res >>= 1; bit >>= 2.
  Exact floor(sqrt(n)), one bit per iteration. Newton from an overestimate
  converges faster for large n.
- **Logarithms.** floor(log2 n) = 63 - clz(n). Decimal digit count: Lemire's
  method, (x + table[31 - clz(x | 1)]) >> 32 with a 32-entry table (2021), or
  d = ((64 - clz(x | 1)) * 1233) >> 12 and then d + (x >= 10^d) for u64.
- **Trigonometry.** CORDIC rotates (x, y) by +-atan(2^-i) using only shifts
  and adds: about one bit per iteration, gain K = 0.6072529350088812561694.
  Generate the atan(2^-i) table with a high-precision tool and test it; do
  not type it from memory. Use arithmetic shifts with 2 to 4 guard bits, since
  `shr_s` floors.
- **exp and log in fixed point.** e^x = 2^(x log2 e): split into integer and
  fraction, evaluate 2^f with a fixed-point polynomial or table, and shift by
  the integer part.
