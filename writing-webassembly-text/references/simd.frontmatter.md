---json
{"skill":"writing-webassembly-text","description":"SIMD","tags":["writing-webassembly-text","reference","WAT","WASM","SIMD","vectorization"]}
---

# SIMD

Fixed-width 128-bit SIMD (`v128`) has been standard since WebAssembly 2.0 and
is supported everywhere current. Relaxed SIMD joined in 3.0. There are no
wider vectors: the flexible-vectors proposal is at phase 1 (2026-11), so loops
process 16 bytes per vector and unroll by hand. Per-instruction costs on arm64
and amd64 are in [performance](performance.frontmatter.md#simd-lowering);
[bytes.wat](../examples/bytes.wat) and [utf.wat](../examples/utf.wat) apply
everything here.

## Lanes and shapes

A `v128` has no type of its own; each instruction picks a shape: `i8x16`,
`i16x8`, `i32x4`, `i64x2`, `f32x4`, `f64x2`.

```wat
(v128.load align=1 (local.get $p))                ;; any alignment works
(v128.load offset=16 (local.get $p))
(v128.load8x8_u (local.get $p))                   ;; 8 bytes widened to i16x8
(v128.load32_splat (local.get $p))                ;; one i32 into all four lanes
(v128.load64_zero (local.get $p))                 ;; low lane loaded, high lane zero
(v128.load32_lane 2 (local.get $p) (local.get $v))   ;; replace lane 2 from memory
(v128.store64_lane 0 (local.get $p) (local.get $v))  ;; store exactly 8 bytes
(i8x16.splat (local.get $b))                      ;; keeps the low 8 bits
(i32x4.extract_lane 3 (local.get $v))             ;; lane index is an immediate
(i8x16.extract_lane_u 0 ...) (i8x16.extract_lane_s 0 ...)   ;; i8/i16 extracts need _s or _u
(i32x4.replace_lane 1 (local.get $v) (local.get $x))
```

Lane immediates must be constants, and they come after any memory immediates:
`(v128.store64_lane offset=8 align=1 0 (local.get $p) (local.get $v))`. Use the
load and store forms that touch exactly the bytes you mean (`load*_zero`, `store*_lane`) at buffer edges.

## Arithmetic

- Wrapping: `i8x16.add`, `sub`, `i16x8.mul`, `i32x4.mul`, `i64x2.mul`.
- Saturating: `i8x16.add_sat_s/u`, `sub_sat_s/u` (also i16x8).
- Min, max, average: `i8x16.min_s/u`, `max_s/u`, `avgr_u` (rounding up).
- Widening: `i16x8.extend_low_i8x16_s/u` and `_high_`, `extmul_low/high`,
  `extadd_pairwise_i8x16_s/u` (sum adjacent pairs into the next width).
- Narrowing with saturation: `i8x16.narrow_i16x8_s/u`, `i16x8.narrow_i32x4_s/u`.
- Dot product: `i32x4.dot_i16x8_s` (multiply i16 pairs, add adjacent products
  into i32).
- Comparisons return all-ones or all-zero lanes: `i8x16.eq`, `ne`, `lt_s/u`,
  `gt_s/u`, `le_s/u`, `ge_s/u`. There are no unsigned i64x2 comparisons.
- Bitwise: `v128.and`, `or`, `xor`, `not`, `andnot`, `bitselect`.
- Shifts take a scalar i32 count, modulo the lane width: `i16x8.shr_u`,
  `i32x4.shl`. There is no byte shift on x86, so `i8x16.shl/shr_*` cost 6 to
  11 instructions there; shift i16 lanes and mask instead.
- Floats: `f32x4.add`, `mul`, `div`, `sqrt`, `min`, `max`, `pmin`, `pmax`,
  `ceil`, `floor`, `trunc`, `nearest`, conversions such as
  `i32x4.trunc_sat_f32x4_s` and `f32x4.convert_i32x4_s`.

## Reductions

```wat
(v128.any_true (local.get $v))     ;; i32: any bit set
(i8x16.all_true (local.get $v))    ;; i32: every lane nonzero
(i8x16.bitmask (local.get $v))     ;; i32: the top bit of each lane
(i8x16.popcnt (local.get $v))      ;; per-lane bit count
```

`any_true` and `all_true` are cheap on both architectures. `bitmask` is one
instruction on x86 and about six on arm64, so use it once per hit (to find a
position with `i32.ctz`), not once per block (to ask "any match?"). Horizontal
sums go through widening: `i16x8.extadd_pairwise_i8x16_u`, then
`i32x4.extadd_pairwise_i16x8_u`, then extract and add lanes once at the end.

## Shuffles and swizzles

```wat
(i8x16.shuffle 0 16 1 17 2 18 3 19 4 20 5 21 6 22 7 23 (local.get $a) (local.get $b))
(i8x16.swizzle (local.get $table) (local.get $indexes))
```

- `i8x16.shuffle` takes 16 constant lane indexes into the 32 bytes of its two
  operands (0..15 from the first, 16..31 from the second). Patterns that
  match a native instruction (interleave, broadcast, byte rotation, 32-bit
  permutes) are cheap; arbitrary two-source byte shuffles cost two table
  lookups plus an or on x86.
- `i8x16.swizzle` looks up runtime indexes in a 16-byte table and yields 0 for
  indexes 16 and above. On x86 this needs a saturating add before `pshufb`
  (x86 zeroes on the high bit instead), and wasmtime always emits it. When the
  indexes are nibbles (0..15) the semantics never differ, as in hex encoding
  and nibble-lookup classification. When the indexes are compile-time
  constants, use `i8x16.shuffle`.
- Carrying bytes from the previous block (x86 `palignr`, arm64 `ext`):
  `(i8x16.shuffle 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 (local.get $prev) (local.get $cur))`
  yields the last byte of `$prev` followed by the first 15 of `$cur`.

## Accumulators and overflow

Lane accumulators wrap silently. Plan their capacity:

- **Counting matches.** `i8x16.eq` produces -1 (0xFF) per match;
  `(i8x16.sub acc mask)` adds 1 per match. A u8 lane holds 255, so flush
  every 255 blocks or fewer: `i16x8.extadd_pairwise_i8x16_u` then
  `i32x4.extadd_pairwise_i16x8_u` into a wider accumulator.
- **Summing bytes.** `i16x8.extadd_pairwise_i8x16_u` adds at most 510 per
  lane per block, so a u16 accumulator takes 128 blocks before a flush.
- **Dot products.** `i32x4.dot_i16x8_s` computes a0*b0 + a1*b1 per lane, which
  overflows i32 in exactly one case: both pairs are (-32768, -32768), giving
  2^31, which wraps to INT32_MIN. No other input produces INT32_MIN, so count
  those lanes and add 2^32 per occurrence, or widen with `extmul` instead.
- **Batching.** Compute each batch's block count up front so the inner loop
  has a single counter; that one change made a counting loop 1.4 to 1.9 times
  faster (see [performance](performance.frontmatter.md#measured-results)).

## Loop structure

```text
whole 64-byte groups    4 loads, combine, one test or 4 accumulates
whole 16-byte blocks    1 load each
tail (< 16 bytes)       scalar, or load*_zero / an overlapping final load
```

- Never load past the end of the input. A 16-byte load at `end - 5` reads
  beyond the buffer and traps at the end of memory. For the tail, use a scalar
  loop, or when the input is at least 16 bytes long, one final overlapping
  load at `end - 16` whose already-counted lanes you mask off.
- For an ASCII-only Boolean result, start a zero vector and accumulate
  complete loads with `v128.or`. Once after the loop, test the accumulated
  high bits with `(v128.any_true (v128.and (local.get $bits) (i8x16.splat (i32.const 128))))`.
  Nonzero means some byte was outside ASCII. Raw `v128.any_true` also fires
  on the letter A. Check the remaining bytes separately. Compare this
  [full scan](../../performance-profiling/references/simd-and-vectorization.frontmatter.md#branchless-reductions-for-scans)
  with early exit when failures are common.
- When looking for the first non-ASCII byte at a UTF-8 character boundary,
  OR four loads and test their high bits to skip 64 ASCII bytes. Keep the
  16-byte level after it. A failed 64-byte test then skips
  the clean 16-byte blocks before the hit instead of stepping bytewise through
  up to 63 bytes. Dropping that level made a UTF-8 validator 2.3 times slower
  on English-like text (one accented letter per 100 bytes).
- A failed vector test costs far more than a failed scalar one. Enter vector
  paths when the data is likely to have long runs, and back off after a
  failure; see the measurements on mixed text in
  [performance](performance.frontmatter.md#measured-results).
- Keep constants (`v128.const`) inline. Engines load them from a constant pool
  and often fold them into the instruction; hoisting into locals mostly costs
  registers.

## Relaxed SIMD

Twenty instructions (Wasm 3.0) whose results may differ by CPU, for speed:
`i8x16.relaxed_swizzle`, `i32x4.relaxed_trunc_f32x4_s/u` and the f64x2 forms,
`f32x4.relaxed_madd`/`nmadd` and f64x2 forms, `*.relaxed_laneselect`,
`f32x4.relaxed_min/max` and f64x2 forms, `i16x8.relaxed_q15mulr_s`,
`i16x8.relaxed_dot_i8x16_i7x16_s` and `i32x4.relaxed_dot_i8x16_i7x16_add_s`.

Where they may differ: swizzle indexes 16..127, NaN and out-of-range
truncation, whether multiply-add rounds once (fused) or twice, laneselect
masks that are not all-ones or all-zero, min/max on NaN or signed zero,
q15mulr of INT16_MIN squared, and dot products whose second operand has the
top bit set. V8 picks the native x86 instruction on x86 and the native ARM one
on ARM, so the same module gives different answers on the two (verified in
V8's instruction selectors, 2026-11). Use relaxed instructions only when every
allowed result is acceptable; `relaxed_madd` is the main prize (one fused
instruction on arm64, and on x86 with FMA). Wasmtime's
`-W relaxed-simd-deterministic` forces one behavior, at a cost on x86 without
FMA.

## SWAR: SIMD within a register

`i64` is native on every 64-bit host, so eight bytes per scalar operation is
a good fallback and, for short inputs, often faster than v128 setup:

```wat
;; any byte with the high bit set (non-ASCII)?
(i64.and (i64.load align=1 (local.get $p)) (i64.const 0x8080808080808080))
;; zero-byte test after XOR with a broadcast needle (needle * 0x0101010101010101):
;; (x - 0x0101010101010101) & ~x & 0x8080808080808080, first match = ctz(mask) >> 3
```

The zero-byte formula can report false positives above the first true match,
so trust only its lowest set bit, which is all a "find first" needs.
Hashbrown uses exactly these tricks for 8-slot control groups in Wasm without
SIMD; see [memory and data structures](memory-and-data-structures.frontmatter.md#hash-tables).
