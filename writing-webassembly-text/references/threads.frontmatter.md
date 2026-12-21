---json
{"skill":"writing-webassembly-text","description":"Threads","tags":["writing-webassembly-text","reference","WAT","WASM","threads","atomics"]}
---

# Threads

Shared memories, atomics, and `wait`/`notify`, plus how hosts run threads and
how to test them. Checked on 2026-11-29: instruction behavior in wasmtime
50.0.1 and Node 24.22 (V8 13.6) by running it; support data from the
WebAssembly proposals repository and webassembly.org's feature table.
[threads.wat](../examples/threads.wat) implements every pattern here, and its
tests run on real threads in both engines.

## Status

| Proposal | Phase | Support |
|---|---|---|
| Threads: shared memory, atomics, wait/notify | 4, shipped; not merged into 3.0 | Chrome 74, Firefox 79, Safari 14.1, Node 16.4, wasmtime 15, on by default |
| Acquire-release atomics | 2 | Chrome behind a flag only |
| Shared-everything threads: thread creation, shared globals and tables | 1 | none by default |

So today every atomic is sequentially consistent, nothing in core Wasm can
start a thread, and only memory can be shared.

## The model

- **The host starts threads; each thread instantiates the module itself.**
  Every instance imports the same shared memory. Memory is shared; globals,
  tables, locals and the call stack belong to one instance, so they are
  thread-local. A global is the natural home for per-thread state such as a
  thread id or a stack pointer.
- **A shared memory must declare a maximum:** `(memory 2 64 shared)`.
  `(memory 1 shared)` is invalid. Each instance's import must match the
  memory's limits and sharedness.
- **Active data segments run at every instantiation.** A thread that
  instantiates late copies the segment over memory that other threads are
  already using. Keep mutable shared state in memory that starts as zero (so
  it needs no segment), as [threads.wat](../examples/threads.wat) does for its
  id counter. For tables of constants, use a passive segment that exactly one
  thread copies in, guarded by an atomic flag:

  ```wat
  (data $table "...")                                    ;; passive: copied only by memory.init
  ;; Flag at 8: 0 = not started, 1 = copying, 2 = ready.
  (func $ensure_table (local $state i32)
    (local.set $state (i32.atomic.rmw.cmpxchg (i32.const 8) (i32.const 0) (i32.const 1)))
    (if (i32.eqz (local.get $state))
      (then   ;; this thread won: copy, publish, wake the others
        (memory.init $table (i32.const 512) (i32.const 0) (i32.const 64))
        (i32.atomic.store (i32.const 8) (i32.const 2))
        (drop (memory.atomic.notify (i32.const 8) (i32.const -1)))
        (return)))
    (loop $wait   ;; another thread is copying: sleep until it publishes 2
      (if (i32.ne (i32.atomic.load (i32.const 8)) (i32.const 2))
        (then (drop (memory.atomic.wait32 (i32.const 8) (i32.const 1) (i64.const -1))) (br $wait)))))
  ```

- **Growth is shared.** `memory.grow` in one thread grows the memory for all.
  In JavaScript, fetch `memory.buffer` again after anything that may grow it.

## Instructions

```wat
(i32.atomic.load (local.get $p))                         ;; also load8_u, load16_u; i64 forms up to load32_u
(i32.atomic.store (local.get $p) (local.get $v))
(i32.atomic.rmw.add (local.get $p) (local.get $v))        ;; returns the old value
;; rmw: add sub and or xor xchg cmpxchg, plus narrow forms such as i32.atomic.rmw8.add_u
(i32.atomic.rmw.cmpxchg (local.get $p) (local.get $expected) (local.get $new))   ;; returns the old value
(memory.atomic.wait32 (local.get $p) (local.get $expected) (i64.const -1))      ;; timeout in ns; negative = forever
(memory.atomic.notify (local.get $p) (i32.const -1))     ;; returns how many it woke; the count is unsigned, -1 = all
(atomic.fence)
```

Verified behavior, identical in wasmtime and V8:

- `wait` returns 0 when woken, 1 at once if the value is not `$expected`, and
  2 on timeout. A wake can be spurious or meant for someone else, so every
  wait sits in a loop that rechecks its condition.
- **Atomic accesses must be naturally aligned or they trap** ("unaligned
  atomic" in wasmtime, "operation does not support unaligned accesses" in V8).
  Plain loads and stores may be misaligned.
- Atomics also work on unshared memory. `wait` on unshared memory traps;
  `notify` there returns 0.
- Memory indexes and `offset=` work as for other loads:
  `(memory.atomic.wait32 offset=4 (local.get $addr) (local.get $gen) (i64.const -1))`.
- Plain loads and stores that race with another thread's writes are not
  undefined behavior, but they can return stale values, and accesses wider than
  a byte can tear. Use atomics for every location another thread may be
  writing at the same time.

## Where threads come from

- **Node:** `worker_threads`. Pass the compiled `WebAssembly.Module` and the
  shared `WebAssembly.Memory` to each worker (both can be cloned into
  `workerData` or `postMessage`), and instantiate there. Node's main thread
  may block in `wait`.
- **Browsers:** Web Workers, the same way. Shared memory needs a
  cross-origin isolated page: serve it with `Cross-Origin-Opener-Policy:
  same-origin` and `Cross-Origin-Embedder-Policy: require-corp` (or
  `credentialless`), and check `crossOriginIsolated`. The page's main thread
  is not allowed to block (the HTML specification sets [[CanBlock]] false for
  it), so keep calls that may `wait` in workers.
- **wasmtime:** the CLI runs one thread. wasi-threads was removed in wasmtime
  47; `-S threads` is still listed in 50.0.1's help but fails with "the
  `-Sthreads` flag is no longer supported". Embed wasmtime and create one
  instance per OS thread, all importing one shared memory.
- **WASI 0.2 and 0.3** have no thread creation. Component-model threading
  (`-W component-model-threading` in wasmtime) and shared-everything threads
  are still in development.

## Patterns

[threads.wat](../examples/threads.wat) has each of these with comments:

- **Mutex:** the three-state futex mutex (Drepper, "Futexes Are Tricky"):
  0 free, 1 locked, 2 locked with possible sleepers. Uncontended lock and
  unlock cost one atomic each, and unlock calls `notify` only from state 2.
- **Barrier:** count plus generation. Read the generation before arriving; the
  last arrival resets the count, then advances the generation and notifies
  all; the rest sleep until the generation changes.
- **Accumulate locally, publish once:** one `i64.atomic.rmw.add` per call, not
  one per element.
- **Pad per-thread data to its own cache line.** Four threads each
  incrementing their own counter 20 million times took 738 ms in wasmtime and
  817 ms in Node with the counters 4 bytes apart, against 112 ms and 209 ms 64
  bytes apart (x86-64; 128 bytes apart measured the same as 64).
- **What atomics cost on x86-64** (disassembled): an atomic load is a plain
  `mov`; an atomic store is `mov` plus `mfence` in wasmtime and `xchg` in V8; a
  read-modify-write is a locked instruction (`lock xadd` in wasmtime, a
  `lock cmpxchg` in V8). Poll with atomic loads, and keep atomic stores and
  read-modify-writes out of inner loops. arm64 lowering was not measured.

## Testing threaded code

WAST has thread commands from the threads proposal, and both of this skill's
runners execute them: `wasmtime wast`, and
[`scripts/run-wast-node.mjs`](../scripts/run-wast-node.mjs), which runs each
thread on its own worker.

```wat
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(thread $T1 (shared (module $Mem))     ;; the thread sees $Mem's shared memory
  (register "env" $Mem)
  (module ...)                         ;; this thread's own instance
  (assert_return (invoke "work") (i32.const 1)))
(thread $T2 (shared (module $Mem)) ...)
(wait $T1)
(wait $T2)
(module (import "env" "memory" (memory 2 64 shared)) ...)   ;; then check the results
```

- **Start the threads together.** Without a start gate, workers can run one
  after another and a race never happens: here, a counter updated without
  atomics passed in Node, and a non-atomic total passed in wasmtime. With each
  thread counting itself in at an address and sleeping until all have arrived,
  all five planted bugs below failed in both engines on every run. The gate
  uses its own atomics, never the code under test.
- **Plant the bugs the test must catch** and watch it fail: a non-atomic
  read-modify-write in place of `atomic.rmw.add`, a mutex that does nothing, a
  barrier that does not wait, a total updated with plain load and store, and
  a counter initialized by an active data segment (caught only if a thread
  instantiates while another is running, which the test must arrange).
- **Check invariants, not just totals:** count entries into a critical section
  while another thread is inside (must stay 0), check that each value a
  counter returned appeared once (their sum is known), and check that one
  thread per barrier round got the leader result.
- **Always `wait` for every thread.** The Node runner reports failures from a
  thread nobody waited for; `wasmtime wast` did not.
- **Bound the run.** A deadlock hangs both engines. The Node runner fails a
  thread after `WAST_THREAD_TIMEOUT_MS`, and `scripts/check-examples` stops
  each engine after `CHECK_TIMEOUT` seconds.
- Setup calls inside threads also need `assert_return`: `wasmtime wast`
  ignores a trap in a bare `(invoke ...)` there too
  ([testing and tooling](testing-and-tooling.frontmatter.md#wast)).
