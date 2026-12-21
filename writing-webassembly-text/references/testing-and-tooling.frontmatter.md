---json
{"skill":"writing-webassembly-text","description":"Testing and tooling","tags":["writing-webassembly-text","reference","WAT","WASM","WAST","testing","tooling"]}
---

# Testing and tooling

Checked on 2026-11-29 with wasm-tools 1.263.0, wasmtime 50.0.1, wabt 1.0.41,
binaryen 133 and Node 24.22.

## Converters

| Tool | Text to binary | Notes |
|---|---|---|
| `wasm-tools parse m.wat -o m.wasm` | yes, every 3.0 feature and current proposals | **Use this.** Keeps `$names` in a name section by default; `--generate-dwarf lines` maps machine code back to `.wat` lines |
| binaryen `wasm-as -all m.wat -o m.wasm` | yes, including GC | needs `-all` or explicit `--enable-*` flags for GC, memory64 and exceptions |
| wabt `wat2wasm m.wat` | partially | **could not parse the GC example even with `--enable-all`** (GC is not among its supported proposals); omits names unless `--debug-names`; fine for 2.0-era modules |
| wasmtime | runs `.wat` directly | `wasmtime run m.wat`, `wasmtime wast`, `wasmtime explore` all take text |

Back to text: `wasm-tools print m.wasm` (`--name-unnamed` invents names).
Structure: `wasm-tools objdump m.wasm` (sections) and `wasm-tools dump`
(annotated bytes). Components: `wasm-tools component wit m.c.wasm`.

binaryen's `wasm-opt` is an optimizer, not a converter, and this skill's
premise is that the WAT you write ships unchanged. It can still teach: run
`wasm-opt -all -O3 -g m.wasm --print` and read what it would have done.
Without `-g` it drops the name section, and never pass `-tnh`
(traps-never-happen) for code that relies on traps.

## Validation

```bash
wasm-tools validate m.wat                      # everything at phase 4 or later (very permissive)
wasm-tools validate -f wasm3 m.wat             # exactly the 3.0 standard
wasm-tools validate -f wasm3,-memory64 m.wat   # 3.0 minus memory64 (stable Safari)
wasm-tools validate -f wasm2 m.wat             # 2.0: SIMD yes, GC no
wasm-tools validate -f wasm3,wide-arithmetic m.wat
```

Feature names include `simd`, `relaxed-simd`, `threads`, `tail-call`,
`multi-memory`, `exceptions`, `memory64`, `extended-const`,
`function-references`, `gc`, `custom-page-sizes`, `legacy-exceptions`,
`stack-switching`, `wide-arithmetic` and `compact-imports`; an unknown name
prints the full list. The validator catches type errors precisely and
names the function and byte offset; most first drafts fail here, not in tests.

## WAST

WAST is the specification's own test format. A script is a sequence of
modules and commands:

```wat
(module $M ...)                          ;; define and instantiate; current module
(register "m" $M)                        ;; make its exports importable as "m"
(module (import "m" "f" (func ...)) ...) ;; a probe module that imports them
(invoke "reset")                         ;; call, ignore results
(assert_return (invoke "f" (i32.const 1)) (i32.const 2))
(assert_return (invoke $M "g") (i64.const 1) (i32.const 0))   ;; multiple results
(assert_return (invoke "h") (f64.const nan:canonical))        ;; or nan:arithmetic
(assert_return (invoke "v") (v128.const i32x4 1 2 3 4))
(assert_trap (invoke "f" (i32.const 0)) "integer divide by zero")
(assert_exhaustion (invoke "deep") "call stack exhausted")
(assert_invalid (module ...) "type mismatch")
(assert_malformed (module quote "(func") "unexpected end")
(assert_unlinkable (module (import "m" "nope" (func))) "unknown import")
```

Runners:

- `wasmtime wast FILE.wast` executes everything; proposals are toggled with
  the same `-W` flags as `wasmtime run`. Its `assert_trap` matches the message
  as a substring, so `""` accepts any trap. It provides the `spectest` host
  module (`print_i32` and friends) for printf-style debugging.
  **It does not fail when a bare `(invoke ...)` traps**
  ([wasmtime#15475](https://github.com/bytecodealliance/wasmtime/issues/15475)):
  a trapping setup step passes silently. Seen in 50.0.1; 51.0.0 predates the
  fix ([#15480](https://github.com/bytecodealliance/wasmtime/pull/15480),
  merged 2026-11-30), so expect it in every release through 51. Write setup
  calls as `assert_return` or `assert_trap` regardless: they state the
  expectation and work on every version. The Node runner also reports the
  trap. **It also ignores `-W max-memory-size`, `-W max-table-elements`
  and the other store limits** that `wasmtime run` applies
  ([wasmtime#15476](https://github.com/bytecodealliance/wasmtime/issues/15476)),
  so test growth failure with `wasmtime run` or with a 64-bit memory grown past
  what the host can reserve. `-W fuel` is applied.
- [`scripts/run-wast-node.mjs`](../scripts/run-wast-node.mjs) executes the
  same scripts in V8. It converts with `wasm-tools json-from-wast`, accepts any
  trap for `assert_trap` (V8's messages differ from the spec's), and reports a
  command whose signature has v128 as skipped, because JavaScript cannot pass
  v128. It runs the threads proposal's `thread` and `wait` commands on worker
  threads, as `wasmtime wast` does natively; see
  [testing threaded code](threads.frontmatter.md#testing-threaded-code).
- `wasm-tools wast` parses and validates without executing.
- The spec's reference interpreter (`wasm`, OCaml) runs scripts with the
  reference semantics of the latest draft; wabt's `spectest-interp` needs
  `wast2json` first.

## Test design

These rules come from mistakes made while writing this skill's tests.

1. **Test the unchanged module.** Concatenate the production `.wat`,
   `(register "m")` and the assertions, as `scripts/check-examples` does. Do
   not add test-only exports; write probe modules that import the module's
   exports and memory and do the setup and checking themselves.
   When a test must instantiate the module itself (once per thread, or after
   creating a memory it imports), `scripts/check-examples` substitutes the
   module for each line `;; @include-example` instead of prepending it.
2. **Compute expected values with an independent oracle,** never by hand and
   never with the code under test. Two of the four scaffolding mistakes
   caught here were expected values worked out mentally (a sum that forgot
   byte wraparound, a product off by about 79 million). The rational and rounding tests come from
   exact BigInt arithmetic in
   [generate-vectors.mjs](../examples/tests/exact/generate-vectors.mjs),
   committed next to the vectors it writes.
3. **Validate probe modules too.** A probe is WAT and has the same pitfalls: a
   malformed `br_table` and a negative base address with `offset=` both
   happened in this skill's probes.
4. **Keep each test's memory regions disjoint from everything earlier in the
   script.** Active data segments are written once, at instantiation; a later
   step that fills memory overwrites them. One test here failed because a
   2 MB fill ran over the expected-output data placed after it.
5. **Hit the edges on purpose:** length 0 and 1; 15, 16 and 17 bytes (vector
   block boundaries); the last bytes of memory (a 16-byte load there traps);
   INT_MIN, INT_MAX, -1 and 0; divisors above 2^62; empty structures; sizes
   that force growth; and inputs that force worst cases (sorted, reversed and
   all-equal input for sorts, colliding keys and insert/delete churn for hash
   tables, sorted inserts for trees).
6. **Assert properties when outputs are large.** A sort test checks order plus
   a sum and an order-independent hash of the elements; a tree test calls a
   validator and checks black-height bounds; timeouts expose quadratic
   behavior (sorted inserts into an unbalanced tree).
7. **Check that the tests can fail.** Break the module (make a function return
   early, flip a rounding mode) and confirm the suite goes red. A suite that
   passes a broken module proves nothing, and harness bugs (a script reading
   the wrong path, a runner treating a crash as a skip) show up exactly here.
. **Check that each fast path fires.** A vector path that never succeeds
   still returns correct results, so no functional test notices. One
   skill-guided validator dropped the `v128.and` with 0x80 from its ASCII test
   (`any_true` of raw text is true for any nonzero byte): every test passed
   and it ran 58 times slower on ASCII. Add a fuel budget (below).

## Cost budgets with fuel

Wasmtime fuel makes cost a deterministic, machine-independent number, so a
test can assert it:

```bash
wasmtime wast -W fuel=120000 run.wast   # traps "all fuel consumed" past the budget
```

- **Cost model** (wasmtime 50, measured): about one unit per operator (a
  1,000-iteration loop of 7 operators cost 6,995); `memory.fill` and
  `memory.copy` cost 1 up to 128 bytes and then about one per byte (4,096
  bytes cost 4,102). Fuel in `wasmtime wast` is cumulative over the whole
  script, module instantiation and setup included.
- **Calibrate by bisection:** the smallest N for which
  `wasmtime wast -W fuel=N` passes is the exact cost. Set the budget 15 to 30
  percent above it; since fuel is deterministic, it changes only when the code
  does.
- **Choose inputs that separate the structures:** for 64 KiB of ASCII the
  example validator costs 92,208 (65,542 of it the fill), an 8-byte SWAR loop
  about 246,000 and a bytewise loop about 1,577,000.
- **Fuel counts instructions, not their cost.** On English-like text a SWAR
  validator used fewer instructions than the vector one (315,938 against
  344,163) yet ran 21 to 24 percent longer. Budgets catch structural regressions
  (a dead fast path, a missing loop level, quadratic growth); speed still needs
  timing in both engines.
- `scripts/check-examples` runs any test whose first line is
  `;; fuel-budget: N` a third time under that budget;
  [utf](../examples/tests/utf/) and [bytes](../examples/tests/bytes/) have
  examples. Node has no fuel.

## Differential testing and fuzzing

- **Across engines:** run every test in wasmtime and V8 (both are in this
  repository's CI). Disagreement means an engine bug or, more often,
  nondeterminism you relied on (NaN bits, relaxed SIMD, stack depth).
- **Against a model:** for functions with a simple specification, generate
  random inputs in a probe (or in JavaScript), compute the answer in a
  reference implementation (BigInt, a straightforward scalar version), and
  compare. Keep the generator and seed so failures reproduce.
- **Fast versus simple:** keep a slow, obviously correct scalar version of
  each SIMD kernel and compare the two on random lengths and alignments.
- `wasm-tools smith` generates random valid modules, `mutate` perturbs a
  module, and `shrink` minimizes a module while a predicate script keeps
  succeeding. They are for testing engines and tools; for your own module,
  `shrink` is the useful one: it reduces a module that triggers an engine
  disagreement to a small reproducer.

## Debugging

- **Backtraces with names:** traps in wasmtime print function names when the
  binary has a name section (`wasm-tools parse` keeps it; `wasmtime run m.wat`
  has it automatically). For source lines:

  ```bash
  wasm-tools parse --generate-dwarf lines m.wat -o m.wasm
  WASMTIME_BACKTRACE_DETAILS=1 wasmtime run --invoke go m.wasm
  #   0: 0x2a - inner
  #        at ./m.wat:3:6
  ```

  `-D max-backtrace=N` lengthens the backtrace; `-D coredump=FILE` writes a
  Wasm core dump on trap.
- **Stepping:** `wasmtime run -g PORT m.wasm` (since wasmtime 44) serves a
  gdbstub that LLDB 32 or later attaches to (`process connect --plugin wasm
  connect://localhost:PORT`) for instruction-level debugging. Browsers'
  DevTools show disassembled Wasm with names from the name section and can
  set breakpoints (documentation dates from before 2025; verify in your
  browser version).
- **Print debugging:** import a host function. In WAST under wasmtime,
  `(import "spectest" "print_i32" (func (param i32)))` prints its argument.
  Remove debug imports before shipping, since every import must be provided
  at instantiation.
- **Runaway loops:** `wasmtime run -W fuel=N` or `-W timeout=2s` turns a hang
  into a trap with a backtrace.

Profiling tools and machine-code inspection are in
[performance](performance.frontmatter.md#reading-the-machine-code).
