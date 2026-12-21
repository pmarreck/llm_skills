---json
{"skill":"writing-webassembly-text","description":"Platforms","tags":["writing-webassembly-text","reference","WAT","WASM","platforms","runtime"]}
---

# Platforms

Which WebAssembly runs where, and what changes between 32-bit and 64-bit
memories, WASI and the JavaScript boundary. Engine support changes monthly:
everything below was checked on **2026-11-29** against primary sources (the
proposals repository, engine source trees and release notes, and the
webassembly.org feature data, which was stale in several cells) and by
running modules locally.

## Passing here does not mean it runs everywhere

This skill's tests run in **wasmtime** and in **Node's V8**. They never run
in Safari (JavaScriptCore) or Firefox (SpiderMonkey), and wasmtime enables
features browsers lack. Two gaps matter right now:

- **Stable Safari has no 64-bit memory (memory64).** Only Safari Technology
  Preview has it (since 251, 2026-08). A module with `(memory i64 ...)` fails
  to compile on iPhones and Macs.
- **Node 24's V8 rejects the wide-arithmetic instructions**
  (`i64.mul_wide_u` and friends), which wasmtime runs by default.

So:

1. Write down the target engines before writing code.
2. Validate with exactly the features they share, for example
   `wasm-tools validate -f wasm3,-memory64 m.wat` for a module that must run
   in Safari, or `-f wasm3` for the 3.0 standard without later proposals.
   Without `-f`, wasm-tools accepts everything at phase 4 or later, which no
   browser matches.
3. Run the tests in every engine you can: `wasmtime wast` and
   [`scripts/run-wast-node.mjs`](../scripts/run-wast-node.mjs) for V8. For
   Safari and Firefox, load the module in the browser (or SpiderMonkey's and
   JavaScriptCore's shells) before shipping; this repository's CI cannot.

## Standards

| Version | Status | Adds |
|---|---|---|
| 1.0 | W3C Recommendation, 2019 | the MVP |
| 2.0 | official 2025-03-20 | fixed-width SIMD, bulk memory, multi-value, reference types, non-trapping float-to-int, sign extension |
| 3.0 | announced 2025-09-17 | GC, typed function references, tail calls, exceptions (exnref), memory64 and table64, multiple memories, relaxed SIMD, extended constant expressions, branch hints, custom annotations, the deterministic profile, JS string builtins |

No 3.1 or 4.0 exists; the living draft is still 3.0. Proposals worth knowing:
threads and atomics (phase 4, shipped widely but never merged into 3.0), wide
arithmetic (phase 4), compact import section (phase 4), JS Promise
Integration (phase 5: approved, not yet merged), custom page sizes, stack
switching and ESM integration (phase 3), half precision, rounding variants and
multibyte array access (phase 2), memory control, shared-everything threads
and flexible vectors (phase 1).

## Feature support

D = on by default, F = behind a flag, N = not supported, ? = no primary source
found. Browser versions are the first with default support.

| Feature | Chrome (V8) | Firefox | Safari | Node 24 | wasmtime 50 | WasmEdge 0.17 | wazero 1.12 |
|---|---|---|---|---|---|---|---|
| SIMD, bulk memory, multi-value (2.0) | D | D | D | D | D | D | D |
| GC | D 119 | D 120 | D 18.2 | D | D | D | N |
| Typed function references | D 119 | D 120 | D 18 | D | D | D | F |
| Tail calls | D 112 | D 121 | D 18.2 | D | D | D | F |
| Exceptions (exnref) | D 137 | D 131 | D 18.4 | D | D | D | F |
| Legacy exceptions (try/catch) | D | D | D | D | N | ? | N |
| **memory64** | D 133 | D 134 | **N** (preview only) | D | D | D | N |
| Multiple memories | D 120 | D 125 | ? | D | D | D | N |
| Relaxed SIMD | D 114 | D 145 or 146 | F | D | D | D | N |
| Extended constant expressions | D 114 | D 112 | D 17.4 | D | D | D | F |
| Threads and atomics | D 74 | D 79 | D 14.1 | D | D | F | F |
| **Wide arithmetic** (phase 4) | F | F | N (preview only) | **N** | D | N (F in 0.19) | N |
| Custom page sizes (phase 3) | N | F (build) | ? | N | F | N | N |
| Stack switching (phase 3) | F | ? | ? | ? | F (x86-64 Linux) | ? | N |
| JS Promise Integration | D 137 | D 153 | D 27 | ? (D in Node 26) | n/a | n/a | n/a |

Notes: Node 26 (Active LTS since 2026-10-28, V8 14.6) has wide arithmetic
behind `--wasm-wide-arithmetic`. Wasmer's and WAMR's support depends on the
compiler backend or build options (WAMR builds GC, exceptions, memory64 and
tail calls only when configured), and wazero implements 2.0 plus a few opt-in
features. WasmEdge 0.17 runs GC, exceptions and memory64 by default.

## wasm32 or wasm64

Use a 32-bit memory unless you need more than 4 GiB.

- **Speed.** A 32-bit memory on a 64-bit host sits inside a large virtual
  reservation with guard pages, so loads and stores need no bounds checks. A
  64-bit memory cannot be covered that way: SpiderMonkey measured memory64 at
  10 percent to over 100 percent slower (2025-01-15), JavaScriptCore always
  bounds-checks memory64, wasmtime checks unless configured with a huge
  reservation, and V8 has a trap-handler path that narrows but does not close
  the gap (no published numbers).
- **Reach.** Browsers cap a 64-bit memory at 16 GiB (262,144 pages), not
  2^64. A 32-bit memory reaches 4 GiB.
- **Support.** Stable Safari lacks memory64; WASI preview 1 is 32-bit by
  construction; the component model's 64-bit memory support sits behind a
  gate no WASI release has adopted.
- **Code.** With `(memory i64 ...)`, addresses, `memory.size`, `memory.grow`
  and data segment offsets are i64. In `memory.copy` between memories of
  different widths, each address uses its own memory's type and the length
  uses the narrower type ([multi.wat](../examples/multi.wat)).
- **Middle ground.** Multiple memories let a module keep hot data in a fast
  32-bit memory and bulk data in a 64-bit one.

## WASI

WASI gives a module system access through imports. Version status as of
2026-11: preview 1 (`wasi_snapshot_preview1`, frozen, the most widely
supported), 0.2.x (latest 0.2.12, components), and 0.3 (released 2026-06-11,
async; latest 0.3.2), which wasmtime enables by default since version 46.
WASI 1.0 has no date. `wasi-threads` is a legacy proposal that wasmtime
removed in version 47.

### Preview 1 from bare WAT

```wat
(import "wasi_snapshot_preview1" "fd_write"       (func (param i32 i32 i32 i32) (result i32)))  ;; fd, iovs, iovs_len, nwritten_ptr
(import "wasi_snapshot_preview1" "fd_read"        (func (param i32 i32 i32 i32) (result i32)))  ;; fd, iovs, iovs_len, nread_ptr
(import "wasi_snapshot_preview1" "args_sizes_get" (func (param i32 i32) (result i32)))          ;; argc_ptr, buf_size_ptr
(import "wasi_snapshot_preview1" "args_get"       (func (param i32 i32) (result i32)))          ;; argv_ptr, argv_buf_ptr
(import "wasi_snapshot_preview1" "environ_get"    (func (param i32 i32) (result i32)))          ;; environ_ptr, buf_ptr
(import "wasi_snapshot_preview1" "clock_time_get" (func (param i32 i64 i32) (result i32)))      ;; clock id, precision ns, time_ptr (u64)
(import "wasi_snapshot_preview1" "random_get"     (func (param i32 i32) (result i32)))          ;; buf, len
(import "wasi_snapshot_preview1" "proc_exit"      (func (param i32)))                           ;; does not return
(import "wasi_snapshot_preview1" "path_open"      (func (param i32 i32 i32 i32 i32 i64 i64 i32 i32) (result i32)))
;; path_open: dirfd, lookup flags, path, path_len, open flags, rights base, rights inheriting, fd flags, opened_fd_ptr
```

- Every function returns an errno (0 is success) and writes results through
  pointer parameters.
- An iovec is 8 bytes, `{u32 buf, u32 len}`, and iovec counts are counts of
  records, not bytes.
- A command exports `_start` (no parameters, no results) and `memory`. A
  reactor exports `_initialize` instead, called once before other exports.
- fd 0, 1 and 2 are stdin, stdout and stderr; preopened directories start at
  fd 3 (`fd_prestat_get` names them). The host grants nothing by default; see
  [writing-webassembly](../../writing-webassembly/SKILL.md) for preopens,
  environment variables and the missing temporary directory.
- Wasmtime runs `.wat` directly: `wasmtime run hello.wat a b`.
  [hello.wat](../examples/hello.wat) is a complete command.

### Components

- **Adapting preview 1:** `wasm-tools component new m.wasm --adapt
  wasi_snapshot_preview1=wasi_snapshot_preview1.command.wasm -o m.c.wasm`.
  The adapter files (`.command`, `.reactor`, `.proxy`) are wasmtime release
  assets, and the v50 adapter targets WASI 0.2.12; no 0.3 adapter shipped.
  After adaptation `proc_exit(3)` ends the host with status 1, because WASI
  0.2's exit carries only success or failure.
- **Writing to a WIT world directly:** `wasm-tools component embed w.wit m.wat
  --world NAME -o m.emb.wasm`, then `wasm-tools component new m.emb.wasm`.
  The core module exports `memory` and `cabi_realloc` with type
  `(func (param i32 i32 i32 i32) (result i32))` (old pointer, old size,
  alignment, new size). Strings and lists cross as (pointer, length) in code
  units (UTF-8 bytes by default) or elements; a function returning a string or
  list returns one i32, the address of a `{ptr, len}` record. At most 16 flat
  parameters and 1 flat result cross in registers.
- Node's `node:wasi` and browsers' WASI shims implement preview 1 only;
  components run in wasmtime, or in JavaScript through jco transpilation.

## Limits

The JS API fixes limits every engine must accept; modules beyond them are
rejected. The ones hand-written code can reach:

| Limit | Value |
|---|---|
| Function body, including locals | 7,654,321 bytes |
| Locals per function, including parameters | 50,000 |
| Parameters or results per function or block | 1,000 |
| Data segments | 100,000 |
| Struct fields | 10,000 |
| `array.new_fixed` operands | 10,000 |
| Table size | 10,000,000 |
| Memory | 65,536 pages (4 GiB) for 32-bit; 262,144 pages (16 GiB) at run time for 64-bit |

**Stack depth** is not specified and varies widely. A one-instruction
recursive function reached about 32,750 frames in wasmtime (512 KiB default,
`-W max-wasm-stack=N` to change), about 20,800 in Node's baseline tier
(Liftoff) and about 156,000 once optimized (TurboFan), and 63,900 with
`node --stack-size=3000`. Larger frames overflow sooner, the limit can change
as a function tiers up, and mobile Safari reportedly allows far less. Write
loops, or recursion bounded by log(n). Overflow is a trap ("call stack
exhausted" in wasmtime, `RangeError` in JavaScript).

## The JavaScript boundary

- **i64** crosses as `BigInt`, in both directions.
- **v128** cannot cross: calling an export with a v128 parameter or result
  from JavaScript throws a `TypeError`. Pass data through memory. (The Node
  runner reports such tests as skipped, never as passed.)
- **Multiple results** arrive as an array.
- **Memory:** `instance.exports.memory.buffer` is an `ArrayBuffer` that is
  replaced when the memory grows; recreate every typed-array view after any
  call that might grow memory.
- **References:** `externref` holds any JavaScript value; GC structs and
  arrays are opaque objects; `funcref` values are callable functions.
- **Errors:** traps arrive as `WebAssembly.RuntimeError`; stack overflow as
  `RangeError`; Wasm exceptions as `WebAssembly.Exception`.
- **Text:** the JavaScript API accepts binary only. Convert with
  `wasm-tools parse` first; only wasmtime (among the runtimes checked) reads
  `.wat` directly. WasmEdge and wazero reject text too.
