---json
{"skill":"performance-profiling","description":"Time and input growth","tags":["performance-profiling","reference","performance","timing","time","CPU","wallclock","wall-clock","instructions","complexity","big_o"]}
---

# Time and input growth

## Declaring cost before implementation

Declare the expected cost before writing or changing **any** function or
method that accepts, traverses or produces variable-size data. Include work
driven by a numeric argument, a stream, state behind a handle or a callee.
A rarely used import can be the first operation to see millions of rows.
Declare O(1) access too. A lookup can quietly turn into a scan.

Use native attributes when supported, otherwise a single comment immediately
above the function with the language's comment prefix, `@big_o`, then a JSON
object on one line. For example:

```text
// @big_o {"function":"stats::threshold_scan","id":"scan_full","n":"elements","work":"comparisons","model":"O(n)"}
// @big_o {"function":"index::lookup","id":"lookup_hit","n":"stored keys","work":"key probes","model":"O(1)","basis":"expected"}
// @big_o {"function":"join::pairs","id":"pairs_all","n":"left rows","m":"right rows","work":"pair visits","model":"O(n*m)"}
```

Each line illustrates a separate function. Use a fully qualified symbol,
including module, receiver and overload signature where relevant. Give each
workload a stable project-unique ID. Define each dimension in units, the
work counted and a growth model. Default to worst case. For expected or
amortized costs, name the basis and specify the distribution or sequence in
the case. Record distinct claims separately. A model alone cannot specify
fixtures, build flags, counter scope or numeric tolerances.

Keep the production function directly callable. Inject dependencies and
count work at the boundary that actually performs it. Use a small adapter to
bind each ID to that function, deterministic fixtures, independent expected
results, sizes and two acceptance checks. Run bounded cases via `./big_o`
in `./test`. Batch cheap cases in one process while keeping separate counts.

Check the inventory of in-scope functions against declarations, then match
IDs to registered probes and required results. Discover symbols independently
of the comments, using a compiler or language parser where available. Reject
missing declarations, duplicate IDs, wrong symbols, orphan cases and missing
or repeated results for the same case and condition. A comment search alone
cannot detect an omitted declaration. State any limits of discovery.

### Mapping to the existing engine

Check the consuming project's pin. Source discovery starts at `b27a31c`.
Earlier versions require explicit registration. From `0558030`, Elixir,
Ruby, LuaJIT, Roc, Zig, Rust and C all use Tree-sitter. Read the
[declaration examples](https://github.com/pmarreck/performance_profiling/blob/0558030/docs/DECLARATIONS.md).
Run `performance-profile inventory --source kernel.lua --module stats`
before annotating. Recheck Roc names on upgrade. The parser qualifies
nested functions and discovers lambdas in record and tuple patterns.
Unsupported syntax fails discovery. The pinned Roc grammar rejects some
package headers without bodies and `where` aliases. Check generated code,
anonymous functions and dialect extensions separately.

In `profiling.json`, list files and stable module prefixes in `big_o.sources`.
Each named function in these files needs a declaration or a reason for
fixed input in that source's `fixed` map. Register one pair per ID with
distinct case names. Both cases set `big_o` to the ID, `mode` to `cg`, and
`definition` to the same fixture version such as `v1`. Use `growth` and
`absolute` for their respective `comparison` values. The engine prefixes
the version with the qualified function and workload ID automatically.
It checks numerical bounds supplied by the project. It does not infer
tolerances or generate a benchmark from the model string.

Use `performance-profile declarations` to validate registration without
executing source. Run the complete `performance-profile run --mode cg`
from `./big_o` in `./test`. Filtered runs are diagnostic. Report unlisted
files and unmeasured workloads. Record the revision as provenance.
Keep rename history explicit and require review before reusing a baseline.
See [history and acceptance](history-and-acceptance.frontmatter.md) for cohort and
storage requirements.

### Two checks on verified work

1. **Growth.** Sweep N, 2N, 4N, 8N while holding other dimensions fixed.
   Test each axis and representative joint sweeps where inputs interact.
   Include typical and adversarial shapes. For a positive model f, use
   f(2n)/f(n) to set expectations over the actual range. Declare bounds and
   noise allowance before measuring. The v1 engine uses one interval per
   case. Split ranges when one interval would hide a violation.
2. **Fixed-size cost.** Compare work at a representative size against
   previously accepted history for that function and condition. Apply a
   declared absolute ceiling where available. Track whole-kernel CPU or
   instruction cost too if one counted operation can become more expensive.

Validate both checks with equivalent-output variants. For a scan promising
one comparison per element, 100, 200, 400 and 800 elements give ratios
2, 2, 2. A second scan gives identical ratios but 800 comparisons at size
400. The fixed-size check must reject it. An all-pairs scan should fail
growth. Keep the measurement small, excluding harness initialization and
warmup while charging per-call work. Record seeds, iterations and raw samples.
Prefer exact deterministic bounds when the contract supplies them.

### Interpreting growth

For Rust projects, consider the pinned `big_o` crate as the inference and
model-bound adapter. It fits measured sizes to candidate models, reports
confidence and warnings, and supports upper/lower model assertions. The crate
does not discover functions or force registration, so `./big_o` must still
check completeness. Include source locations in diagnostics.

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
