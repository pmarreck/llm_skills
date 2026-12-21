---json
{"skill":"performance-profiling","description":"Memory growth and cleanup","tags":["performance-profiling","reference","performance","memory","leaks","allocators","profiling"]}
---

# Memory growth and cleanup

Use a tracking allocator or adapter to collect requested live bytes, peak live bytes,
total requested bytes and allocation count. State coverage: language-managed
objects, a specific native allocator, selected FFI allocations or whole process.
Counters must not imply broader coverage than they have. Keep allocator/runtime,
target pointer width, profile and concurrency in the measurement identity.

Run input-doubling sweeps for relevant memory metrics. Gate growth and unexpected
reductions under the common history policy after independent output verification.
Record all size/sample sets, not just the biggest RSS value.

For leaks, repeat a fixed workload through complete lifecycle/cleanup cycles after
warmup in one process. Record residual live requested bytes after every cycle.
Zero unowned residuals or a declared, bounded cache allowance is a stronger check
than comparing leaks with a rolling average. State cache ownership and eviction
expectations. Genuine leaks fail regardless of how frequently they occurred before;
they do not get an acceptance epoch or a timing-noise retry.

RSS/native working set is supplemental telemetry. An allocator can retain pages
after freeing objects, so elevated RSS alone is not an object leak. Conversely,
language allocation counters can miss leaking native FFI buffers. Use relevant
native instrumentation or sanitizers and preserve those checks in `./test`.

Dependency-inject allocation recording where practical without exposing test-only
branches in the kernel. Track each allocation/reallocation/free boundary and
failure cleanup; do not treat an arena/page/heap/stack choice itself as a defect.
Assess per-worker buffers and realistic concurrency as well as a serial case.

## Choosing an allocator or buffer pool

Start with a profile of the application. If allocation contributes little to
CPU cost or memory pressure, keep the existing allocator. Check whether the
caller can eliminate the allocation, reserve once or reuse a buffer directly.

### Choose candidates from the workload

| Observed behavior | Candidate to compare with the current allocator |
|---|---|
| One temporary buffer repeatedly needs similar capacity | Reuse the last released block when it fits within a stated slack limit. |
| Alternating sizes with little overlap | Keep one block per power-of-two size class. A single slot can thrash. |
| Mixed sizes with many live objects | Try four classes per doubling. Above 128 bytes, round up to 160, 192, 224 or 256 bytes. Compare equal cache depths against power-of-two bins. |
| Idle memory matters, workers multiply or phases change | Cap bytes as well as block count per class. Measure aggregate retention across all workers and test trimming. |

In a warmed Zig and Rust experiment on x86-64 Linux and ARM64 macOS, four
classes per doubling with up to 64 blocks per class came within 5% of the
lowest median CPU cost in 46 of 48 overlapping-lifetime comparisons. With
one live buffer varying from 192 to 256 bytes in Zig on ARM64 macOS, the
same policy cost 55% more CPU than native despite zero timed cache misses.
Adding a 16 KiB per-class cap cut idle payload about 75% with 2,048 live
objects drawn from a log-normal distribution. Treat these as hypotheses
to test on the target workload.
The traces used 16-byte alignment, 16 B to 16 KiB requests, same-worker
frees and endpoint writes. The 5% band is descriptive and has no gate role.

### Test the recommendation

1. Capture sizes, alignment, resize outcomes, lifetimes, peak concurrency,
   worker handoffs and phase changes. A test suite is useful if it resembles
   real use. Preserve event order with opaque allocation IDs. A size histogram
   alone loses overlap and reuse distance. Bound recording overhead and report
   dropped events. Avoid allocating recursively in hooks or exporting payloads
   and raw addresses.
2. Replay the same trace for each policy. For synthetic controls, hold sizes
   fixed while varying lifetimes, then reverse the experiment. Include bursts,
   survivors and realistic payload touches. Separate warm reuse from startup,
   draining and teardown. An immediate allocate/free loop can bypass the
   algorithm under study. Count backing calls, splits and merges when relevant.
   Fibonacci-spaced bins alone do not exercise buddy splitting or coalescing.
3. Compare CPU time or retired instructions per verified operation within
   each target. Rotate policy order, retain paired samples and check payload
   integrity. If a gain grows sharply with threads, compare the same total
   work in separate one-worker processes. A change suggests sensitivity to
   shared state, without identifying a particular lock.
4. Report peak requested bytes, peak backing capacity, idle cached payload,
   metadata and resident pages separately. Include large direct mappings.
   Test remote frees both before and after the allocating worker exits.
   Check whether memory is reclaimed without a replacement worker.
5. Repeat on a held-out workload and check the whole application with tracing
   disabled. Prefer a policy that fits the memory budget and improves useful
   work. Report tradeoffs, near ties or insufficient evidence when appropriate.
