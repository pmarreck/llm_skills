# Time and input growth

During implementation, ask of each function: **Is this on a hot path?** For a
one-off operation, a theoretically suboptimal complexity is usually an
optimization-pass concern. Once a hot-path function first works correctly,
record an optimistic complexity estimate and add it to `./big_o`; later
measurements can refine the estimate. Do not wait for an optimization pass to
protect an important path from an obviously explosive algorithm.

For each declaration, state the expected model, meaningful input dimension(s),
and fixture distribution. Sweep N, 2N, 4N, 8N while holding other dimensions
fixed; multi-input algorithms need separate axes or representative joint sweeps.
Cover adversarial and typical distributions. Version cases/fixtures and record
seeds, iterations and raw samples. The gate must fail if a hot-path declaration
has no measurement, a measurement has no declaration, or a declaration is stale
or unexercised. An annotation not discovered and enforced by the runner is not
a gate.

For Rust projects, consider the pinned `big_o` crate as the inference and
model-bound adapter. It fits measured sizes to candidate models, reports
confidence and warnings, and supports upper/lower model assertions. The crate
does not discover hot paths or force registration, so `./big_o` must still
discover declarations and enforce completeness. Other languages should emit a
shared versioned declaration protocol; use structured metadata when the
language lacks a suitable annotation mechanism. Identify functions by stable
operation key plus source location, not line numbers alone.

Preserve every adjacent growth ratio. `[2,4,2]` has a median of 2 and an important
crossover; never gate only that median. Deterministic operation counts can provide
cheap portable controls when their coverage is explicit. Validate results against
an independent oracle/invariant so skipped work does not look like optimization.

Constant, linear and quadratic work ideally double by 1, 2 and 4. N*log2(N)
doubles by `2*(log2(N)+1)/log2(N)`, only 2.2 at N=1024 and 2.125 at N=65536.
A 10% interval does not generally separate linear from N*log(N). Timing sweeps
cannot establish an asymptotic theorem. A 2.8 cap is a declared practical bound,
not universal proof of linearity. Finite sweeps can still enforce a useful,
falsifiable operating contract over declared workloads.

Machine speed cancels only when it acts as one constant multiplier at all tested
sizes. Caches, allocator thresholds, SIMD, NUMA, frequency and I/O can break that
model. Record hardware/runtime/backend context and compare compatible histories.
Store transient load/thermal/frequency evidence separately from stable cohort identity.

## Choosing a counter

Use the same metric, measurement scope and normalization at every size.
For example, 10 and 20 ms of CPU work give a ratio of 2. If a busy worker
waits 60 ms to run the second sample, elapsed time suggests a ratio of 8.
Repetition and dividing by the first sample cannot guarantee cancellation.

- For `./big_o`, count operations that track the claimed cost, such as key
  comparisons. Counting inputs alone would miss a quadratic inner loop.
  Check the output and keep every adjacent ratio. Also test a fixed workload
  to catch increases in absolute cost.
- For CPU time use process CPU (all threads) for one process, thread CPU
  only for intentionally isolated work, or the change in cgroup v2
  `cpu.stat` / `usage_usec` for an exclusive Linux job scope. Include the
  relevant children. A launcher misses independent build daemons and remote
  workers. Attribute them separately or report incomplete coverage.
- On Linux, `perf stat -e instructions -- COMMAND` or `perf_event_open`
  with `PERF_COUNT_HW_INSTRUCTIONS` counts retired instructions. Record the
  executor architecture, CPU model, event filters, inheritance and counter
  running/enabled times. Keep user-only and user-plus-kernel counts separate.
  Reject missing, partial or multiplexed counts for a full-work comparison.
  Instructions vary by CPU, compiler and code path, even for equal results.
- If hardware counters are unavailable, use a separately calibrated CPU
  series when the contract allows it. Otherwise report missing evidence.
  Never substitute elapsed time, zero, or a different CPU's baseline.

The current `performance_profiling` schema accepts `operations` and `cpu_ns`.
It has no dedicated retired-instruction metric. Keep hardware counters
distinct from algorithmic operations. Existing `wall_ns` and elapsed
`startup_ns` cases need review before reuse. Verify a replacement against
the same workload and establish a fresh baseline before switching. Never
drop a required check or reinterpret seconds as CPU seconds.

Keep a separate monotonic watchdog generous enough for known healthy work
at the slowest supported load. On expiry stop the job and its descendants
through the runner, preserve diagnostics and report an incomplete run.
Exclude it from performance history. A CPU budget alone cannot catch a deadlock.

Sources include the [Linux counter interface](https://man7.org/linux/man-pages/man2/perf_event_open.2.html)
and [cgroup v2 CPU accounting](https://www.kernel.org/doc/html/latest/admin-guide/cgroup-v2.html#cpu).

## Measurement phases

1. Prepare/generate the fixture before the timed kernel.
2. If warmup is part of the workload, feed an explicit prefix Z through the
   same code path before timing. Record Z and whether complexity is in timed
   suffix size n (holding Z fixed) or total processed size N=Z+n. Measure
   scaling setup separately when it is user-visible or grows with input.
3. Warm the actual code inside its process; discard warmup samples and label
   cache state as cold, warmed or a defined mixture.
4. Measure repeated verified work with the declared counter or CPU clock.
5. Check the output/work invariant outside the timed region.
6. Teardown and check ownership separately.

For a presumed linear steady-state model `T(n)=b(n+Z)`, a fitted line
`T(n)=a+bn` implies `Z=a/b`; the x-intercept is `-a/b`. This estimate is valid
only when the linear model and fixed-offset interpretation fit the data. For
nonlinear models, fit an explicitly shifted form only when justified, and
validate it on held-out sizes. Never infer a warmup amount from the y-intercept
alone or from only three tail measurements. A geometric size ladder is useful
for detecting regime changes; a sparse decade sweep can reveal broad changes
but needs more points near any bend. A bend is evidence of a regime change, not
proof whether cache, buffer, allocator or algorithm behavior caused it.

Run timing cases at a declared core count: single-core (1) and multicore (12
by default), as separate cases with separate cohorts. Pinning also keeps other
work on a busy host off the measured CPUs only partly: pick the CPU pool
(`PERFORMANCE_CPUS`) away from known heavy jobs, and treat a noisy sweep as
inconclusive, never as a shape result.

Process CPU time sums work across threads. Record
which clock and thread/process scope was used. Keep repetitions long enough for
clock resolution, record aggregation and sample spread, and report excessive
noise as inconclusive. Do not hide noise with an unbounded best-of search.

Measure startup work to a defined ready marker separately from steady-state
work. State whether the counter covers loader and interpreter startup.
Elapsed spawn-to-ready includes scheduling and IPC delays. Exclude it from
cost comparisons. Do not subtract an unrelated no-op duration,
clamp negative residuals, or force a global governor/cache/ASLR change unasked.

Use optimized shipping builds for performance, and separate safety-enabled
profiles for correctness/UB checks. An optimized test cannot substitute for a
ReleaseSafe/sanitizer check. Assert that a debug banner/profile is absent rather
than merely hiding its stderr. Debug CLI builds announce themselves to stderr.

References: [Google Benchmark](https://google.github.io/benchmark/user_guide.html),
[variance guidance](https://google.github.io/benchmark/reducing_variance.html),
[Hyperfine calibration](https://github.com/sharkdp/hyperfine#shell-startup-time).
