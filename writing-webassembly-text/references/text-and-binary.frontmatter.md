---json
{"skill":"writing-webassembly-text","description":"Text and binary data","tags":["writing-webassembly-text","reference","WAT","WASM","binary","encoding"]}
---

# Text and binary data

Strings and buffers in linear memory are (pointer, length) pairs. Do not rely
on NUL terminators: lengths are explicit at every boundary that matters (WASI,
the component model's canonical ABI, JavaScript's `TextDecoder`).
[utf.wat](../examples/utf.wat), [bytes.wat](../examples/bytes.wat) and
[fmt.wat](../examples/fmt.wat) implement most of what follows.

## Byte order

Wasm is little-endian on every host: `i32.load` of bytes `01 02 03 04` gives
0x04030201. There is no byte-swap instruction. For big-endian fields (network
order, many file formats), load bytes and shift, or swap with masks:

```text
bswap32(x) = rotl(x & 0xFF00FF00, 8) | rotr(x & 0x00FF00FF, 8)
```

For vectors, `i8x16.shuffle 3 2 1 0 7 6 5 4 11 10 9 8 15 14 13 12` swaps every
32-bit lane in one instruction.

## UTF-8

A well-formed sequence, by lead byte (the Unicode Standard, Table 3-7):

| Lead byte | Second byte | Further bytes | Code points |
|---|---|---|---|
| 00..7F | | | U+0000..U+007F |
| C2..DF | 80..BF | | U+0080..U+07FF |
| E0 | **A0**..BF | 80..BF | U+0800..U+0FFF |
| E1..EC, EE..EF | 80..BF | 80..BF | U+1000..U+CFFF, U+E000..U+FFFF |
| ED | 80..**9F** | 80..BF | U+D000..U+D7FF (no surrogates) |
| F0 | **90**..BF | 80..BF x2 | U+10000..U+3FFFF |
| F1..F3 | 80..BF | 80..BF x2 | U+40000..U+FFFFF |
| F4 | 80..**8F** | 80..BF x2 | U+100000..U+10FFFF |

Bytes 80..C1 and F5..FF never start a sequence. Checking the second byte's
range against this table rejects overlong encodings, surrogates and values
above U+10FFFF without decoding. A range check lo <= x <= hi is one unsigned
compare: `(x - lo) <=u (hi - lo)`. Always check that the whole sequence lies
inside the buffer before reading its later bytes.

Test inputs that catch real validators: `C0 AF`, `E0 80 AF`, `E0 9F BF`
(overlongs), `ED A0 80` (a surrogate), `F4 90 80 80` (above U+10FFFF), a
lone `80`, a sequence cut by the length (`E2 82` followed by a valid `AC`
beyond the end), and ASCII runs of 15, 16, 17 and 20 bytes followed by a bad
byte, which catch vector paths that skip the block containing the error.

### Fast paths

Test ASCII 16 bytes at a time with `(v128.any_true (v128.and v 0x80...))`, 64
at a time by ORing four loads first, or 8 at a time with
`(i64.and (i64.load p) (i64.const 0x8080808080808080))`. The `and` with 0x80 is
the test: `any_true` of raw text is true for any nonzero byte, which leaves
the fast path dead while every functional test passes (one skill-guided run
did this and was 58 times slower). Guard it with a
[fuel budget](testing-and-tooling.frontmatter.md#cost-budgets-with-fuel). On long ASCII runs the
64-byte form was 5.5 times faster than the 8-byte one, but every failed vector
test is wasted work, so the loop structure decides the speed on real text.
This structure was the best overall of nine variants measured (2026-11-29,
both engines): fastest, within noise, on pure ASCII, English-like and all-CJK
text, and 7 to 12% behind the best on alternating text.
[utf.wat](../examples/utf.wat) implements it, so start from that file:

1. **One main loop that loads one byte** and dispatches on it.
2. **ASCII byte, before the retry point:** step one byte.
3. **ASCII byte, at or past the retry point:** run a 64-byte loop, then a
   16-byte loop. Each loops on itself until its test fails or too few bytes
   remain; neither goes back through the main loop between blocks. Then set
   the retry point 16 bytes ahead and re-dispatch on the byte now at the
   pointer.
4. **Two-byte lead (C2..DF):** check one continuation byte, advance 2.
5. **Three- and four-byte leads:** one branch each with a fixed length, the
   second byte's bounds chosen with `select` (Table 3-7), then the remaining
   continuation bytes.
6. **Anything else:** invalid.

What each part bought, against variants that lacked it:

| Part | Input | Without it |
|---|---|---|
| retry point (step 2) | alternating ASCII and two-byte text | 43 to 78% slower |
| 16-byte loop (step 3) | English-like text, one two-byte sequence per 100 bytes | 2.2 to 2.3 times slower, and slower than plain SWAR |
| vector path only from an ASCII byte (step 3) | all-CJK text | 28% slower in wasmtime |
| tight vector loops (step 3) | pure ASCII | 15 to 54% slower |
| fixed-length branches (step 5) | all-CJK text | 40% slower |

Each row except "tight vector loops" compares two variants that differ in that
part alone; the tight-loop row compares three independently written
validators that returned to the main loop after every block.

Benchmark at least those four inputs (pure ASCII, English-like, alternating,
non-Latin); [`examples/bench/`](../examples/bench/) has all four. Results
from one engine do not predict the other: the ASCII-byte restriction alone
sped CJK up 22% in wasmtime but slowed alternating text 12% in V8.

- **Full SIMD validation.** The Keiser and Lemire algorithm ("Validating UTF-8
  in less than one instruction per byte", 2021) classifies each byte from
  three nibble lookups (`i8x16.swizzle` with nibble indexes, so swizzle's
  out-of-range behavior never matters) and checks continuation counts with
  saturating subtraction, carrying the previous block's last bytes with
  `i8x16.shuffle`. The Rust crate simdutf8 has a working wasm32 kernel to
  study; the C++ simdutf library had no Wasm kernel as of 2026-11. This is the
  route to large gains on non-ASCII text.
- **Counting code points.** Count the bytes that are not continuation bytes:
  continuation bytes 80..BF are -128..-65 as signed, so
  `(i8x16.gt_s v (i8x16.splat (i32.const -65)))` marks the rest; accumulate as
  in [SIMD](simd.frontmatter.md#accumulators-and-overflow).

## UTF-16

- Code units 0000..D7FF and E000..FFFF stand alone. A high surrogate
  D800..DBFF must be followed by a low surrogate DC00..DFFF; anything else
  (lone, reversed, or cut off by the buffer end) is ill-formed.
- Pair to code point: 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00).
- Test for "is a surrogate" with one mask: `(u & 0xF800) == 0xD800`; for "is a
  low surrogate": `(u & 0xFC00) == 0xDC00`.
- UTF-8 length per code point: 1 below 0x80, 2 below 0x800, 3 below 0x10000,
  else 4.
- ASCII in bulk: 8 units at a time, test with
  `(v128.any_true (v128.and v (v128.const i16x8 0xFF80 ...)))`, then
  `i8x16.narrow_i16x8_u` and store 8 bytes with `v128.store64_lane`. The other
  direction widens with `i16x8.extend_low_i8x16_u` and `extend_high`.
- JavaScript strings are UTF-16; `TextEncoder` and `TextDecoder` convert at
  the boundary, or JS string builtins avoid the copy (see
  [GC](gc-and-references.frontmatter.md#the-javascript-side-of-gc)).

## Scanning

- **Find a byte.** Compare 16 or 64 bytes against a splatted needle, OR the
  compares, and test with one `v128.any_true`. Only on a hit, compute
  `i8x16.bitmask` and `i32.ctz` for the position. `bitmask` costs about six
  instructions on arm64, so calling it per block in a hot loop is the slow
  way there.
- **Count a byte.** Accumulate compare masks with `i8x16.sub` and flush
  before 255 blocks; [bytes.wat](../examples/bytes.wat) does this 2.2 times
  faster than bitmask plus popcount, measured in both wasmtime and V8.
- **Several delimiters.** OR one compare per delimiter. For larger character
  classes (as in JSON or CSV scanners), classify by nibbles: two swizzles
  against 16-byte tables for the low and high nibble, then AND (the simdjson
  technique).
- **Without SIMD.** XOR with the broadcast needle and apply the zero-byte
  test, `(x - 0x0101010101010101) & ~x & 0x8080808080808080`; the lowest set
  bit is the first match, `ctz(mask) >> 3`.
- **ASCII case folding.** For uppercase to lowercase:
  `(i8x16.lt_u (i8x16.sub v (splat 'A')) (splat 26))` marks A..Z in two
  instructions (bytes >= 0x80 fall outside the range); OR 0x20 under that
  mask.

## Hex and base64

- **Hex encode.** Split nibbles with `(v128.and (i16x8.shr_u v 4) 0x0F...)` (an
  i16 shift, since x86 has no byte shift) and `(v128.and v 0x0F...)`, look up
  `"0123456789abcdef"` with `i8x16.swizzle`, and interleave with
  `i8x16.shuffle 0 16 1 17 ...` and `8 24 9 25 ...`. A scalar nibble needs no
  table: '0' + n, plus 39 when n > 9, as
  `(n + 48) + (((9 - n) >>s 31) & 39)`.
- **Hex decode.** Validate the character classes first ('0'..'9', 'a'..'f',
  'A'..'F'), map to nibble values, then combine pairs: shift the high nibbles
  left by 4 in i16 lanes, add, and narrow.
- **Base64.** Encoding expands 12 input bytes to 16 sextets with a shuffle,
  then masks and shifts in i16 or i32 lanes, then maps 0..63 to ASCII by
  range: a few compares choose an offset from a 16-entry table, and an add
  applies it. Decoding reverses it. Wasm has no `pmaddubsw`; use
  `i32x4.dot_i16x8_s` or `extmul` to pack four 6-bit values into three bytes.
  Muła and Lemire's AVX2 papers (2017, 2019) describe the algorithms; no
  published Wasm kernel had been verified as of 2026-11, so test any port
  exhaustively against a scalar reference.

## Numbers as text

- **Formatting integers.** Work on the unsigned magnitude (0 - x read as
  unsigned is |x|, including 2^63 for INT64_MIN). Produce two digits per
  division from a 200-byte "00".."99" table, filling a buffer backward;
  [fmt.wat](../examples/fmt.wat) shows it. Faster schemes (jeaiii) extract
  digits by fixed-point multiplication instead of division.
- **Parsing integers.** Before value = value * 10 + digit, check
  value <= (limit - digit) / 10, with limit 2^63 - 1 for positive input and
  2^63 for negative, accumulating unsigned. Reject empty input, a bare sign,
  and any other byte. Test 9223372036854775807, -9223372036854775808,
  9223372036854775808, 18446744073709551616 (which wraps to 0 in a careless
  u64 parser) and leading zeros.
- **Eight digits at once** (Lemire, 2018, restated equivalently and checked), for input known to be eight ASCII
  digits, loaded little-endian with `i64.load`:

  ```text
  v = v - 0x3030303030303030
  v = (v * 10 + (v >> 8)) & 0x00FF00FF00FF00FF
  v = (v * 100 + (v >> 16)) & 0x0000FFFF0000FFFF
  v = (v * 10000 + (v >> 32)) & 0x00000000FFFFFFFF
  ```

  Validate first: each byte must be in '0'..'9'.
- **Floats as text.** Shortest round-trip printing (Ryu, Schubfach, Dragonbox)
  and correct parsing (Eisel-Lemire with a fallback) all need 64x64 to 128-bit
  multiplies and tables of 128-bit powers of ten. They are large to write by
  hand. If the values are really decimals, store them as scaled integers (see
  [numerics](numerics.frontmatter.md#decimal-fixed-point)) and format those instead.

## Binary formats

- Read multi-byte fields with plain loads (any alignment is legal) and
  byte-swap big-endian ones.
- LEB128 (variable-length integers, used in the Wasm binary format itself):
  loop over bytes, OR (b & 0x7F) << shift, stop at a byte below 0x80, and cap
  the byte count (5 for u32, 10 for u64) so malformed input cannot run on.
- Hash byte strings eight bytes at a time with `i64.load`, and handle the tail
  with one overlapping load of the last eight bytes rather than a byte loop
  (when the input is at least eight bytes long).
