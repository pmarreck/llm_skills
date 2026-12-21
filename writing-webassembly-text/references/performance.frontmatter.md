---json
{"skill":"writing-webassembly-text","description":"Performance","tags":["writing-webassembly-text","reference","WAT","WASM","performance","optimization"]}
---

# Performance

There is no compiler between you and the engine, so the instruction choices
and loop shapes in your WAT are the optimization. The engines still compile
it (V8 in two tiers, wasmtime with Cranelift), so what costs what depends on
the engine and the CPU. The rule that held up in every experiment here:
**measure each change, in each engine, on realistic input.** One textbook
technique made code slower until it was restructured, and a vector fast path
lost to scalar code on mixed text.

Sources: Cranelift's lowering rules and V8's code generators (read
2026-11-29), Emscripten's SIMD cost notes, the V8 and SpiderMonkey blogs, and
disassembly of wasmtime 50 and Node 24 (V8 13.6) output on x86-64. Nothing
here was measured on arm64; arm64 claims come from the engines' source.

## The loop

1. Write a probe: a WAST file that imports the module's exports, runs a
   workload of a second or more, and asserts on the result so a wrong answer
   cannot time fast. [`examples/bench/`](../examples/bench/) has examples.
2. Time it in both engines: `scripts/bench-wat module.wat probe.wast 3`.
3. Change one thing; re-run the module's tests, then the probe.
4. When a result surprises you, read the machine code (below).
5. Record the measurement next to the code, with the date, engines and CPU.

## Measured results

x86-64, wasmtime 50.0.1 (Cranelift) and Node 24.22 (V8 13.6), 2026-11-29.
Times include compilation (tens of milliseconds); each is one run or the
minimum of three, and runs varied by up to 8 percent.

| Workload | Variant | wasmtime | V8 |
|---|---|---|---|
| Count one byte value, 30 GB | baseline: `i8x16.bitmask` + `popcnt` per block | 1160 ms | 1270 ms |
| | accumulate compare masks, end test inside the inner loop | 1580 ms | 890 ms |
| | accumulate, one counter per batch | 820 ms | 780 ms |
| | accumulate, one counter, 4 blocks (64 bytes) per iteration | **535 ms** | **585 ms** |
| Validate UTF-8, 10 GB ASCII | 8-byte SWAR test | 1000 ms | 1100 ms |
| | 16-byte v128 test | 300 ms | 465 ms |
| | 64-byte v128 test (4 loads ORed) | **180 ms** | **235 ms** |
| Validate UTF-8, 3 GB English-like (one two-byte sequence per 100 bytes) | 8-byte SWAR | 667 ms | 677 ms |
| | 64-byte v128 test, then bytewise | 1226 ms | 1247 ms |
| | 64-byte, then 16-byte, then bytewise | **540 ms** | **561 ms** |
| Validate UTF-8, 3 GB alternating "aé" | 8-byte SWAR (tests at every position) | 2610 ms | 2500 ms |
| | 64-byte v128, retried at every ASCII byte | 3920 ms | 4800 ms |
| | 64 then 16, not retried for 16 bytes after a failure | 2500 ms | 2690 ms |
| Validate UTF-8, 3 GB of three-byte CJK | one classifier that sets a length variable | 2600 ms | 2640 ms |
| | one branch per sequence length, `select` for bounds | **1840 ms** | **1880 ms** |
| Sort 5 x 1M random i32 | heapsort | 545 ms | 605 ms |
| | introsort | **405 ms** | **420 ms** |
| 1M random inserts + 1M deletes, red-black tree | left-leaning, GC structs | 2330 ms | 3070 ms |
| | conventional (CLRS), linear memory, free list | **590 ms** | **525 ms** |

What they teach:

- **Loop overhead dominates simple SIMD kernels.** The accumulator idea was
  sound, but two exit tests per 16-byte block made it lose in wasmtime.
  Hoisting the bound (one counter per batch) and processing 64 bytes per
  iteration made it 2.2 times faster than the baseline in both engines.
  Cranelift does not unroll loops; V8's optimizing tier does, which is why the
  first version was already faster in V8.
- **A failed vector test is expensive** (load, and, reduction, branch).
  Gate fast paths on the data, and back off after a miss.
- **Benchmark the common case, not only the extremes.** A validator tuned on
  pure ASCII and on alternating text dropped its 16-byte level; on English-like
  text with one accented letter per 100 bytes it was 2.3 times slower than with
  it and 1.8 times slower than plain SWAR. No benchmark had covered that input.
- **Algorithm and layout beat micro-tuning.** The red-black result mixes two
  effects (left-leaning deletes rotate far more, and GC links are checked
  loads) and was the largest win measured.

## Engine tiers

- **V8** compiles each function first with Liftoff, a single-pass baseline
  compiler, and recompiles hot functions with TurboFan in the background.
  Liftoff code runs roughly 1.5 to 2 times slower. V8 has **no on-stack
  replacement** for Wasm: a long loop inside a function called once stays in
  Liftoff code. Structure hot work as a function called repeatedly on chunks,
  which also helps benchmarks reach steady state. With DevTools open, V8 uses
  Liftoff only.
- **TurboFan inlines** direct calls and, since Chrome 137 (2025-06), also
  `call_ref` and `call_indirect` call sites with up to four observed targets,
  guarded by deoptimization. Small helper functions cost nothing there, and
  a real call in Liftoff.
- **Wasmtime** compiles with Cranelift (optimizing) by default; Winch is its
  baseline compiler. Cranelift's inliner is opt-in (`-C inlining=y`), and it
  does not unroll loops, so manual unrolling helps wasmtime more than V8.
- **Divisions by literal constants** become multiply-high sequences in
  Cranelift and TurboFan (verified in both); a divisor in a local stays a
  hardware divide. Liftoff does not strength-reduce.

## Memory access

- **Guard pages.** A 32-bit memory needs no bounds checks on 64-bit hosts in
  V8, SpiderMonkey and wasmtime: the memory sits inside a 4 GiB-plus
  reservation and stray accesses fault. Keep `offset=` immediates below
  32 MiB, the guard size wasmtime and SpiderMonkey assume; larger offsets
  bring explicit checks back. 64-bit memories pay a compare and branch per
  access (less when accesses share a base and the check is deduplicated).
- **`offset=` and addressing modes.** On x86 a base plus an index plus
  `offset=` (up to 32 bits) is one instruction. On arm64 an immediate offset
  fits only in 0..4095 times the access size (scaled) or -256..255
  (unscaled), and the register-plus-extended-index mode has no immediate at
  all, so `base + index` plus a nonzero offset costs an extra `add`. For array
  walks, bump a pointer in a local by the stride and use small offsets from
  it; that is the fast form on both.
- **Zero extension.** An i32 address needs a `mov r32, r32` on x86 (often
  free); arm64 folds it into the addressing mode. Do not add
  `i64.extend_i32_u` yourself.
- **Alignment hints are ignored** for codegen (vector accesses use unaligned
  moves). Real alignment still matters to the hardware: keep 16-byte-aligned
  arrays for vector loops, since cache-line-crossing accesses are slower.
- **Bulk operations.** wasmtime inlines `memory.copy` with a constant length
  of at most 128 bytes and calls a library routine otherwise; `memory.fill`
  is always a call; V8 calls a routine for both. For small fixed sizes, write
  explicit `v128.store`s; for large or variable sizes use the bulk
  instructions.
- **Loads that touch exactly what you need** (`v128.load32_splat`,
  `load64_zero`, `load*_lane`, `load8x8_u`) are one or two instructions and
  avoid moving values between general and vector registers.

## Scalar lowering

| Instruction | x86-64 | arm64 | Advice |
|---|---|---|---|
| `i32.div_u` by a literal | multiply-high, no `div` | multiply-high | write the literal inline |
| `rem_u`, `rem_s` | the `div` instruction | `udiv` + `msub` + zero check | avoid in hot loops; use a mask for powers of two |
| `select` (integers) | `cmov` | `csel` | branch-free; both operands are always evaluated |
| `popcnt` | 1 with POPCNT | 4 (moves through a vector register) | for many counts, use `i8x16.popcnt` and widen |
| `ctz`, `clz` | 1 with BMI1 or LZCNT, else 3 | `rbit` + `clz`, or `clz` | fine everywhere |
| `rotl` by a variable | 1 | `neg` + `ror` | prefer `rotr` or a constant count on arm64 |
| `f64.nearest`, `floor`, `ceil`, `trunc` | 1 with SSE4.1, else a library call | 1 (`frint*`) | see the target caveat below |
| `trunc_sat` (float to int) | short for signed; about 14 instructions for unsigned | 1 (`fcvtzs`/`fcvtzu`) | prefer signed conversions on x86 |
| `f32.min`, `f64.max` | branchy, about 11 | 1 | `select` on `lt` maps to `minss` if NaN and -0 handling can differ |
| `i64.mul_wide_u` (wide arithmetic) | 1 `mul` | `mul` + `umulh` | where supported; otherwise about 20 instructions of limb arithmetic |

Browsers detect CPU features at run time, so users on current CPUs get the
fast forms. `wasmtime compile --target x86_64-...` without feature flags
assumes baseline x86-64 (SSE2), turning `swizzle`, `popcnt` and `nearest`
into slow sequences or calls; pass the features you deploy on
(`-C cranelift-has_sse41=true` and so on; `wasmtime settings` lists them) or
compile on the host.

## SIMD lowering

| Instruction | x86-64 | arm64 | Advice |
|---|---|---|---|
| `i8x16.bitmask` | 1 (`pmovmskb`) | about 6 | use `any_true` for "any match?", bitmask once per hit |
| `v128.any_true`, `all_true` | 2 to 3 | 2 to 3 | the cheap reductions |
| `i8x16.swizzle`, runtime indexes | 2 (saturating add + `pshufb`) | 1 (`tbl`) | V8 drops the add for constant in-range indexes; wasmtime never does |
| `i8x16.shuffle`, native pattern | 1 to 2 | 1 to 2 | interleave, broadcast, byte rotate, 32-bit permutes |
| `i8x16.shuffle`, arbitrary two-source | 2 `pshufb` + `por` | `tbl` with two registers | fine, but not free |
| `i8x16.shl`, `shr_s`, `shr_u` | 6 to 11 | 1 to 3 | shift i16 lanes and mask instead |
| shifts by a variable count | extra masking | extra negation | use constant counts |
| `i64x2.mul` | about 8 | about 7 | prefer `i64x2.extmul_*_i32x4` when inputs fit in 32 bits |
| `f32x4.min`, `max` | about 7 | 1 | `pmin`/`pmax` are 1 on x86 but 2 on arm64; choose by target and NaN needs |
| `i32x4.trunc_sat_f32x4_u` | about 13 | 1 | prefer the signed form |
| `i32x4.dot_i16x8_s` | 1 (`pmaddwd`) | 2 to 3 | the one true multiply-add; mind its overflow case |
| `extmul`, `extadd_pairwise`, `narrow`, `avgr_u` | 1 to 3 | 1 | prefer them to hand-written widen-multiply-add chains |
| `f32x4.relaxed_madd` | 1 with FMA, else 2 (unfused) | 1 (`fmla`) | only where fused-or-not is acceptable |

## Calls and control flow

- **Direct calls** cost a call; **`call_ref`** adds only a null check;
  **`call_indirect`** adds a table bounds check and a signature comparison
  (three dependent loads in wasmtime). Prefer them in that order. Keep hot
  loops free of calls when you can: a call forces live values out of
  caller-saved registers, and on x86 no vector register survives a call in
  wasmtime's convention.
- **Arguments in registers.** Wasmtime passes 4 integer and 8 float or vector
  arguments in registers on both architectures and returns up to 8 of each.
  V8 passes 5 integer and 6 float arguments on x86-64 (6 and 8 on arm64),
  never passes or returns v128 in registers, and returns at most 2 values per
  register class. Keep hot callees to 4 integer parameters and no v128
  parameters, or let them be inlined.
- **`br_table`** becomes a jump table in Cranelift at any size and in V8 only
  above 4 cases (a compare chain below). For 2 or 3 targets write `br_if`s. A
  jump table on an unpredictable index mispredicts on any CPU.
- **Tail calls** cost an epilogue and a jump; use them for threaded
  interpreters and state machines.
- **Locals are registers** in the optimizing tiers; globals are memory loads
  and stores. Copy a global into a local before a loop, and write it back
  after.
- Loop alignment is not controllable and neither engine pads loops; do not
  insert `nop`s.

## Registers and unrolling

Allocatable registers: Cranelift has 14 general and 16 vector registers on
x86-64, and 26 general and 32 vector on arm64; V8's TurboFan has 11 general
and 15 vector on x86-64, and 24 general and 27 vector on arm64. On x86-64,
keep a hot loop to about 8 live integer values and 10 to 12 live v128
values, and unroll by 2 to 4. Unrolling further spills to the stack and gets
slower. arm64 tolerates about twice that. V8 already unrolls small loops, so
heavy hand-unrolling can hurt it while still helping wasmtime: measure both.

## Reading the machine code

```bash
# wasmtime: compile on the host (detects CPU features) and disassemble the ELF output
wasmtime compile m.wat -o m.cwasm && objdump -d -M intel --no-show-raw-insn m.cwasm
wasmtime explore m.wat                      # HTML page: WAT next to machine code
wasmtime compile --target x86_64-unknown-linux-gnu -C cranelift-has_sse41=true -C cranelift-has_popcnt=true m.wat -o m.cwasm
# V8: optimized code for every function, without waiting for tier-up
wasm-tools parse m.wat -o m.wasm
node --print-wasm-code --no-liftoff --no-wasm-lazy-compilation run.js m.wasm
```

`run.js` instantiates the module and calls an export once. For arm64,
`wasmtime compile --target aarch64-unknown-linux-gnu` needs a wasmtime built
with that backend (upstream release binaries are; the nixpkgs build reports
"Support for this target is disabled"), plus an aarch64-capable `objdump`;
or run the V8 command under Node on an arm64 machine. Keep probes' inputs in
memory: JavaScript cannot pass v128 values, and constant inputs get folded
away.

## Profiling and counting

- `perf record -k mono wasmtime run --profile=perfmap m.wasm`, then
  `perf report`; or `--profile=jitdump` with `perf inject --jit` for
  annotated instructions. Function names come from the name section, which
  `wasm-tools parse` keeps.
- `wasmtime run --profile=guest m.wasm` samples in-process on any platform
  and writes a profile for <https://profiler.firefox.com/>.
- `wasmtime hot-blocks` (since wasmtime 45) reports the hottest basic blocks
  from perf data.
- Node: `node --perf-basic-prof` writes a perf map; `--prof` writes V8's tick
  log.
- **Deterministic cost:** wasmtime fuel charges about one unit per Wasm
  operator (bulk memory operations over 128 bytes about one per byte), so
  `-W fuel=N` bisected to the trap point counts instructions exactly and
  independent of the machine. It catches algorithmic regressions and dead fast
  paths without timing noise; it says nothing about cache misses or slow
  instructions. Tests can assert a budget: see
  [cost budgets](testing-and-tooling.frontmatter.md#cost-budgets-with-fuel).
