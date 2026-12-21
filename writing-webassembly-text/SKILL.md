---
name: writing-webassembly-text
description: Use when hand-writing WebAssembly text (WAT, .wat files) or WAST test scripts directly, with a text-to-binary converter as the only build step. Covers WebAssembly 3.0 GC (struct, array, i31ref, casts), SIMD (v128, relaxed SIMD), wasm32 versus wasm64 (memory64), multiple memories, tail calls, exceptions, threads (shared memory, atomics, wait/notify), WASI preview 1 from bare WAT, linear-memory arenas and allocators, linked lists, red-black trees, hash tables, sorting, UTF-8 and UTF-16 processing, exact integer math (rationals, fixed-point decimals, rounding modes, 128-bit arithmetic), transcendentals, arm64 and amd64 lowering, and portability across wasmtime, V8 (Node, Chrome) and Safari. For compiling Rust or C to Wasm, WASI capabilities or embedding a runtime, use writing-webassembly.
metadata:
  tags: "writing-webassembly-text, skill, WebAssembly, WASM, WAT, WAST, SIMD, threads, memory"
---

# Writing WebAssembly text

The WAT you write is the program. The only build step is the converter
(`wasm-tools parse`), so correctness, portability and speed all come from the
text itself, and from checking it the way this skill describes.

Researched on **2026-11-29** with wasm-tools 1.263.0, wasmtime 50.0.1,
Node 24.22 (V8 13.6), binaryen 133 and wabt 1.0.41 from nixpkgs. Every
[example](examples/) is validated and then tested in both wasmtime and Node by
`scripts/check-examples`, which this repository's CI runs.

Review after: **2027-02-28**. Engine support moves monthly; re-verify the
[platform table](references/platforms.frontmatter.md#feature-support) and update both dates.

## Work in this order

1. **Choose the target engines, then the feature set.** WebAssembly 3.0
   (2025) added GC, memory64, multiple memories, tail calls, exceptions,
   relaxed SIMD and typed function references, but engines differ: stable
   Safari has no memory64 and V8 rejects wide arithmetic. Use only what every
   target runs. See [platforms](references/platforms.frontmatter.md).
2. **Write the layout and the intent before the code.** Put a memory map
   comment at the top (which byte ranges hold what) and declare types, then
   functions, each with a comment saying what it is for. Most bugs in
   hand-written modules are two pieces of code disagreeing about a layout. See
   [comment the intent](#comment-the-intent).
3. **Convert and validate with the targets' features**:
   `wasm-tools parse m.wat -o m.wasm` and `wasm-tools validate -f FEATURES m.wat`.
   The default feature set is everything at phase 4 or later, which is broader
   than any browser. See [testing and tooling](references/testing-and-tooling.frontmatter.md).
4. **Test behavior with WAST in every engine you can run.** Load the unchanged
   module, then assert on its exports: `wasmtime wast` and
   [`scripts/run-wast-node.mjs`](scripts/run-wast-node.mjs) (V8). Compute
   expected values with an independent oracle, never by hand. Threaded code
   too: WAST `(thread ...)` and `(wait ...)` blocks run on real threads in both
   runners ([testing threaded code](references/threads.frontmatter.md#testing-threaded-code)).
5. **Measure before optimizing, on realistic input, in each engine.**
   [`scripts/bench-wat`](scripts/bench-wat) times a module under a probe. Then
   inspect the machine code for both arm64 and amd64 lowering, and guard each
   fast path with a fuel budget test so it cannot silently stop firing. See
   [performance](references/performance.frontmatter.md) and
   [cost budgets](references/testing-and-tooling.frontmatter.md#cost-budgets-with-fuel).

## What goes wrong

In this skill's evaluation, a strong model wrote 16 hand-written modules
(GC structures, SIMD, UTF-8, rationals, rounding, arenas, hash tables,
sorting, a red-black tree, a tail-calling VM, WASI, memory64) without any
tools, and all of them passed independent tests in two engines. Logic and
syntax were rarely the problem. The failures were elsewhere:

- **Uncertainty and guessed commands.** The model hedged on forms it got right
  (rec groups, `align=`, memory64 syntax) and wrote tool flags from memory.
  The references below state the forms; the commands here are verified.
- **Performance.** Correct code was 2 to 5 times slower than measured
  alternatives, and one textbook technique was *slower* until restructured.
  See [performance](references/performance.frontmatter.md).
- **The test harness.** The author of this skill made four mistakes in test
  scaffolding, all caught by validation or by an independent oracle: a probe
  whose data a previous step overwrote, a negative base address with an
  `offset=`, and two miscomputed expected values.

With this skill (and its examples hidden), the same model wrote byte
counting, byte search, UTF-8 validation, a hash map and a sort without tools.
Every test passed and its notes used only verified commands. Across seven
benchmarks in two engines, its code was 1.1 to 4 times faster than the
no-skill versions in 10 of 14 cases and equal within noise in 2. The other 2
were one workload: its UTF-8 validator dropped the 16-byte step and was 2.2
times slower than the no-skill version on English-like text, an input no
benchmark covered then. The skill now says to keep that step and to benchmark
that input.
A run that then followed the corrected recipe dropped the 0x80 mask from its
ASCII test: every test passed, and it was 58 times slower on ASCII. Fuel
budget tests now catch that class of regression.

The pitfalls below come from those runs and from the research. Each links
to the details.

| Pitfall | Rule |
|---|---|
| Operand order | Operands pop in push order: `(i32.sub a b)` is a - b. Swapping noncommutative operands validates and runs. [text format](references/text-format.frontmatter.md#operand-order-and-folding) |
| Folding plus stack values | An instruction that takes an operand from the stack takes whatever its folded siblings pushed last: `(i64.add (local.get $s) (struct.get $t 0))` makes struct.get pop `$s`. Consume the stack value first. [text format](references/text-format.frontmatter.md#operand-order-and-folding) |
| Addresses | Effective address = unsigned base + `offset=`, with no wraparound: a negative base traps even when base + offset is in range. The memory index precedes `offset=`/`align=`. [text format](references/text-format.frontmatter.md#memory-access) |
| Shift counts | Taken modulo the width: `(i64.shl x (i64.const 64))` is x, not 0. [numerics](references/numerics.frontmatter.md#integer-semantics) |
| Integer traps | `div_s`/`div_u`/`rem_*` trap on zero; `div_s` traps on INT_MIN / -1; `rem_s` does not. [numerics](references/numerics.frontmatter.md#integer-semantics) |
| Type-use names | Parameter names in `(type $t (func (param $x i32)))` do not name a function's parameters; restate them in each `(func (type $t) (param $x i32) ...)`. [text format](references/text-format.frontmatter.md#functions-and-types) |
| Final types | A bare `(type $t (struct ...))` is final; write `(sub ...)` to allow subtypes. Self-reference needs no `rec`; mutual recursion does. [GC](references/gc-and-references.frontmatter.md#types) |
| `ref.func` | A function referenced by `ref.func` in code must be declared in an element segment (`(elem declare func $f)`), a table initializer or an export. [GC](references/gc-and-references.frontmatter.md#function-references) |
| i31ref | Keeps 31 bits: `i31.get_s` sign-extends bit 30, and bit 31 is lost. [GC](references/gc-and-references.frontmatter.md#i31ref) |
| Tail calls and handlers | A `return_call` inside `try_table` discards the frame and its handler; the exception escapes. [GC](references/gc-and-references.frontmatter.md#exceptions) |
| Recursion depth | Engines allow roughly 20,000 to 150,000 frames, fewer in baseline tiers. Recurse only to a depth bounded by log(n). [platforms](references/platforms.frontmatter.md#limits) |
| SIMD overflow | Narrow lane accumulators wrap silently; `i32x4.dot_i16x8_s` wraps at (-32768)^2 * 2. Flush or widen on a schedule. [SIMD](references/simd.frontmatter.md#accumulators-and-overflow) |
| Memory growth | `memory.size` * 65536 wraps to 0 in i32 at 4 GiB; `memory.grow` returns -1 on failure; memory never shrinks. [memory](references/memory-and-data-structures.frontmatter.md#linear-memory) |
| Threads and data segments | Each thread instantiates the module, and every instantiation re-applies active data segments over live shared memory. Keep mutable shared state in zeroed memory; copy constant tables once behind an atomic flag. [threads](references/threads.frontmatter.md#the-model) |
| Atomics | Must be naturally aligned or they trap; all are sequentially consistent; every `wait` belongs in a loop that rechecks its condition; a browser's main thread may not `wait`. [threads](references/threads.frontmatter.md#instructions) |
| Floats | NaN payload and sign bits, and relaxed-SIMD results, differ across engines and CPUs; core Wasm has no FMA. [numerics](references/numerics.frontmatter.md#floating-point) |
| JavaScript boundary | i64 crosses as BigInt; v128 cannot cross at all; multiple results arrive as an array. [platforms](references/platforms.frontmatter.md#the-javascript-boundary) |
| Dead fast paths | A vector test that never succeeds still gives correct results, so functional tests pass. Assert the cost with a fuel budget. [testing](references/testing-and-tooling.frontmatter.md#cost-budgets-with-fuel) |
| `wasmtime wast` gaps | `wasmtime wast` does not fail when a bare `(invoke ...)` traps, and ignores `-W max-memory-size` and other store limits. Write setup calls as `assert_return`, and also run the Node runner. [testing](references/testing-and-tooling.frontmatter.md#wast) |

## Comment the intent

WAT records what the machine does and nothing about why. Write the intent
next to the code, generously, so that a person or agent reading it later knows
what it was trying to do, can check the code against that, and can fix it
without guessing. In this skill's runs, models without it wrote 0.09 comment
lines per code line and left 62% of functions without one. One skill-guided
validator labeled a loop ";; 16-byte loop" and dropped the mask that made the
loop work; a comment saying what the loop tests would have exposed that in
review.

- **Module header:** what the module is for, how a host uses it (imports,
  entry points, threads), the memory map, and the techniques used, with their
  sources and measurements.
- **Every function:** what it does and why it exists, then its contract where
  not obvious: what parameters and results mean (units, ranges),
  preconditions (alignment, sizes, non-overlap), which memory it reads and
  writes, and when it traps or reports failure.
- **Before each non-obvious step:** the goal of the next lines ("leave when any
  of these 16 bytes has its high bit set"), not a translation of them ("load
  and test").
- **Every invariant the code relies on:** why a value cannot overflow, why a
  wait sits in a loop, why an order of operations matters.
- **Every constant whose meaning is not obvious:** what it is and where it came
  from.
- **Change comments in the same edit as the code.** A stale comment misleads
  more than a missing one.

[threads.wat](examples/threads.wat) shows the style, and every example follows
it: the contract test fails if a function has no intent comment.

## Reference map

Read only what the task needs.

| Task | Read |
|---|---|
| Syntax: module fields, folding, blocks and branches, literals, memory access, data segments, names | [text-format.md](references/text-format.frontmatter.md) |
| GC structs and arrays, casts, i31ref, function references, tail calls, exceptions | [gc-and-references.md](references/gc-and-references.frontmatter.md) |
| v128 lanes, shuffles, branchless Boolean reductions, block searches, accumulators, relaxed SIMD, SWAR | [simd.md](references/simd.frontmatter.md) |
| Integer semantics, 128-bit math, rationals, fixed point, rounding modes, floats, transcendentals, integer-only math | [numerics.md](references/numerics.frontmatter.md) |
| Reproducible floating-point simulation, CoreMath kernels, Worth register frames and call overhead | [optimizing-wasm-floating-point](../optimizing-wasm-floating-point/SKILL.md) |
| Sky and ocean rendering, shared wave sampling, hull response and wakes | [simulating-world-environments](../simulating-world-environments/SKILL.md) |
| UTF-8 validation, UTF-16, ASCII fast paths, scanning, hex and base64, number formatting | [text-and-binary.md](references/text-and-binary.frontmatter.md) |
| Memory layout, arenas, allocators, linked lists, trees, hash tables, sorting | [memory-and-data-structures.md](references/memory-and-data-structures.frontmatter.md) |
| Shared memory, atomics, wait/notify, mutexes and barriers, hosts for threads, testing threaded code | [threads.md](references/threads.frontmatter.md) |
| Standards, engine support, wasm32 versus wasm64, WASI, limits, the JavaScript boundary | [platforms.md](references/platforms.frontmatter.md) |
| Engine tiers, measured results, arm64 and amd64 lowering, reading machine code | [performance.md](references/performance.frontmatter.md) |
| Converters, validation, WAST patterns, the Node runner, fuzzing, debugging, profiling | [testing-and-tooling.md](references/testing-and-tooling.frontmatter.md) |

## Examples

Each module is tested by the files in `examples/tests/NAME/`.

| Example | Demonstrates |
|---|---|
| [bytes.wat](examples/bytes.wat) | SIMD byte counting and sums with overflow-safe batching, exact `dot_i16x8_s`, hex encoding with swizzle and shuffle |
| [utf.wat](examples/utf.wat) | UTF-8 validation by Unicode byte ranges with a gated 64-byte ASCII path; UTF-16 to UTF-8 with surrogate pairs |
| [exact.wat](examples/exact.wat) | 128-bit multiply and divide from 32-bit limbs, binary GCD, overflow-free rational addition, seven rounding modes, decimal fixed point |
| [fmt.wat](examples/fmt.wat) | i64 to decimal with a two-digit table, overflow-checked parsing, INT64_MIN |
| [exp.wat](examples/exp.wat) | f64 exp within 1 ulp from + - * / only: Cody-Waite reduction, a rational correction, exact scaling into subnormals; tested against an exact BigInt oracle |
| [arena.wat](examples/arena.wat), [arena64.wat](examples/arena64.wat) | Bump allocation with wraparound checks for wasm32 and wasm64 |
| [hashmap.wat](examples/hashmap.wat) | Robin Hood hashing with backward-shift deletion, murmur3 mixing, rehash with an overlapping `memory.copy` |
| [sort.wat](examples/sort.wat) | Introsort: median of three, Hoare partition, bounded recursion, heapsort fallback |
| [rbtree.wat](examples/rbtree.wat) | A conventional red-black tree with a sentinel node and a free list in linear memory |
| [gc.wat](examples/gc.wat) | GC lists, arrays and trees without recursion, an anyref array split by `br_on_cast`, i31ref |
| [vm.wat](examples/vm.wat) | Typed function-reference dispatch table, threaded code with `return_call_ref`, `try_table` |
| [multi.wat](examples/multi.wat) | Two memories, 32-bit and 64-bit, and `memory.copy` between them |
| [hello.wat](examples/hello.wat) | A WASI preview 1 command: `fd_write` iovecs, `args_sizes_get`, `proc_exit` |
| [threads.wat](examples/threads.wat) | Shared memory imported by one instance per thread: atomic counter, three-state futex mutex, generation barrier, atomic accumulation, ids that survive late-joining threads; tested on real threads in both engines |

[`examples/bench/`](examples/bench/) holds the probes behind the measurements
in [performance](references/performance.frontmatter.md).

## Commands

```bash
wasm-tools parse m.wat -o m.wasm            # the build: keeps $names in a name section
wasm-tools validate -f FEATURES m.wat       # validate for your targets' feature set
wasm-tools print m.wasm                     # binary back to text
wasmtime wast tests.wast                    # run assertions (wasmtime accepts .wat directly)
wasmtime wast -W fuel=N tests.wast          # the same, failing past N units of fuel (a cost budget)
node scripts/run-wast-node.mjs tests.wast   # the same assertions in V8
wasmtime run m.wat ARGS                     # a WASI command
scripts/check-examples                      # every example, both engines
scripts/bench-wat m.wat probe.wast 3        # time a module under a probe, both engines
```
