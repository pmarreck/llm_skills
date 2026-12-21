---json
{"skill":"performance-profiling","description":"SIMD and vectorization opportunity review","tags":["performance-profiling","reference","performance","SIMD","vectorization","branchless","optimization"]}
---

# SIMD and vectorization opportunity review

Use this checkpoint during CPU hot-path profiling, throughput optimization and
performance reviews. Ordinary small edits do not require a vectorization audit.
The goal is to stop overlooking useful parallel computation while retaining
measurement and correctness as the acceptance criteria.

## Establish the opportunity before editing

1. Profile representative workloads in the actual optimized configuration.
   Identify time spent in the candidate and whether computation, memory traffic,
   I/O, allocation or synchronization limits the complete operation. Prefer
   eliminating unnecessary work and improving algorithms/layout where warranted.
2. Save a repeatable baseline with inputs, compiler/options, CPU features,
   dispatched implementation, thread count and warmup policy. Include small and
   realistic large inputs. Follow the main skill's measurement/history contract.
3. Inspect optimized assembly, IR or compiler vectorization remarks. Check
   dependency feature flags and runtime dispatch: a fast implementation may
   already exist but be disabled. A vector instruction alone does not establish
   useful acceleration, and an opaque library call is not evidence of scalar code.
4. Consider independent repeated arithmetic, comparisons, transforms, checksums,
   scans and byte processing. Serial dependencies, tiny inputs or memory bandwidth
   may limit gains. Record the reason if SIMD is inapplicable or deferred.

LLVM documents its loop and SLP vectorizers and diagnostic remarks in
[Auto-Vectorization in LLVM](https://llvm.org/docs/Vectorizers.html). For deeper
Zig code-generation work, use the existing `llvm-guided-optimization` skill.

## Branchless reductions for scans

Start with the caller's question. A Boolean predicate over an in-memory
slice often allows a different loop from a parser that must return a position.
Compare the production implementation and the library primitive with these
candidates. Keep the simplest one that meets the measured need.

| Required result | Candidate | What to preserve |
| --- | --- | --- |
| All bytes ASCII | Start at zero, OR every byte, test `(bits & 0x80) == 0` once | Empty input passes. NUL and DEL are ASCII. Valid UTF-8 can contain non-ASCII bytes. |
| Any byte equals a delimiter | Compare each byte first, then OR the match flags | OR of the raw bytes loses equality information. For example, 1 OR 2 is 3 even though neither byte is 3. |
| First failure and offset | Check consecutive blocks, then inspect the first failing block in order | Retain the base index and the exact error. Combining masks across blocks loses the block number. |

The high bit of an OR is set exactly when some input high bit is set.
Associativity lets the compiler regroup work into independent accumulators.
The loop still has length control. Removing a data-dependent exit gives
the vectorizer an opportunity, with no guarantee about its choice.
See the [Rust](../../writing-rust/SKILL.md#performance-and-verification)
and [Zig](../../writing-zig/SKILL.md#performance-and-deeper-checks) examples.

- **Check semantics first.** A full scan reads the entire slice on failure.
  Keep short-circuiting when later reads could trap, perform I/O, consume
  a stream or violate a work limit. For UTF-8, use a failed ASCII check
  to enter the decoder at a known character boundary. Never treat it as
  proof of malformed text. Preserve decoder state across input chunks.
- **Inspect the loop.** Look for packed loads and ORs in the hot loop,
  independent accumulators, a final reduction and bounded tail handling.
  Count bytes advanced per iteration separately from register width.
  Unrolling can process several vectors. A requested wide vector can split
  into narrower operations. Check for spills and scalar fallback paths.
- **Measure the trade.** Compare all-valid input with failures near the
  start, middle and end, including a failure in the tail. Exercise realistic
  short lengths, reused hot buffers and a rotating working set larger than
  cache. Record CPU time or retired instructions per verified request with
  the build, target features, cache regime and frequency policy. Distinguish
  supplied bytes from bytes examined on early exit. Verify the result and
  keep input generation outside the measurement.
- **Scale only where useful.** Compare independent requests on separate
  workers before partitioning one buffer. If splitting a large Boolean scan,
  reduce per worker, combine once and include scheduling and synchronization
  in total CPU work. Reusing cache-resident partitions can flatter a benchmark.

Guillaume Endignoux's [UTF-8 vs. ASCII validation in Rust](https://gendx.dev/blog/2026/12/14/ascii-validation.html)
illustrates how target features, input length and cache residency changed
the relative results. Derive thresholds from the project's own workload.

### Reading the generated loop

These are observations from compiling the linked examples on 2026-12-15.
They illustrate how to identify each strategy. No speed ranking follows
from the assembly alone.

| Probe | Main loop observed |
| --- | --- |
| Rust 1.99.1, `-O`, generic x86-64, `iter().all(u8::is_ascii)` | One byte comparison and a conditional exit per byte |
| Same build, `ascii_only` | Two independent 16-byte `por` accumulators, 32 bytes per iteration, then a final combine |
| Same build, slice `is_ascii()` | Four 16-byte loads, ORs and `pmovmskb` with an early exit per 64 bytes on large inputs |
| Zig 0.17.1, ReleaseFast, LLVM x86-64 znver2 | `asciiOnly` used byte ORs. `asciiBlocks` used 16-byte `vpor` and a scalar tail. |
| Zig 0.17.1, ReleaseFast, wasm32 with SIMD128 | `asciiOnly` unrolled scalar loads. `asciiBlocks` emitted `v128.load` and `v128.or`. |

Compare the real library call even when a hand-written per-byte check
looks slow. The library may already combine early rejection with SIMD.

## Choose and verify the smallest candidate

Try an existing accelerated library path, clearer vectorizable scalar code or
portable vectors before maintaining architecture-specific intrinsics, when those
options meet the requirement. Explicit intrinsics remain appropriate when they
produce a demonstrated improvement that simpler code does not.

Keep a scalar reference or another independent oracle. Differential tests must
compare results and relevant error behavior, not merely assert that neither path
crashes. Cover empty/short inputs, lengths around vector boundaries, non-multiple
tails, unaligned starts, malformed/truncated inputs and extreme values. Check
overflow, saturation, signedness, endianness and floating-point rounding against
the actual contract. Do not silently relax numerical accuracy for speed.

Never read beyond the valid input merely because a vector load is convenient.
Use bounded loads or a scalar tail; where appropriate, exercise protected-page
boundaries in isolated integration tests so readable neighboring memory cannot
hide overreads. Run the relevant sanitizers/fuzz regressions as well as the complete
correctness suite. Verify outputs are consumed during benchmarks so the compiler
cannot optimize away the measured work.

## Qualify dispatch and platforms

Keep a compatible baseline path. Detect required CPU features and OS support
before entering an optional ISA implementation; prefer the language/runtime's
supported detection facilities over an improvised CPUID check. Do not distribute
a host-native build as though every machine of the same architecture supports it.
AVX-family execution, for example, also depends on OS-enabled register state.

The [Rust architecture module](https://doc.rust-lang.org/std/arch/index.html)
documents architecture-specific intrinsics, target features and runtime detection
with a fallback. amd64 and arm64 require their own qualification; do not presume
an x86 gain transfers to ARM or that the widest vectors are always fastest.
Exercise each available path explicitly, including baseline dispatch. Never force
unsupported instructions to run. Cross-compilation alone is not runtime evidence;
record platforms or ISA paths that remain unqualified.

For Rust AVX2 work that must still run on older x86-64 CPUs, consider the
[`multiversion` crate](https://docs.rs/multiversion/latest/multiversion/).
Its `#[multiversion(targets("x86_64+avx2"))]` function attribute can compile
an AVX2 variant alongside a generic fallback and dispatch to a supported
variant at runtime. Treat it as one dispatch option, not a substitute for
qualification: keep the baseline path, test both paths, measure dispatch and
code-size costs, and pin the crate through the project's Nix/Cargo dependency
setup. Avoid globally enabling a CPU target that assumes AVX2 when the binary
must support older machines; the crate documents that known compile-time target
features can elide runtime dispatch.

## Accept on evidence

Compare baseline and candidate with equivalent inputs, optimization settings,
thread counts and setup. Use repeated, preferably interleaved measurements to
expose drift and noise. Report both kernel and complete-operation timings; a
threefold kernel gain does not imply a threefold application gain. Include dispatch
overhead on small inputs, memory usage and code-size costs when material.

Retain the candidate only when correctness holds and repeatable gains justify
maintenance on intended targets. Reject a noisy or negative result rather than
loosening acceptance bounds. A valid platform-specific improvement may warrant
dispatch instead of replacing every platform's implementation.

Keep a short durable result with the benchmark command, input identity, platform,
compiler/options, chosen path, before/after measurements and correctness checks.
Label kernel-only, single-machine and reported-but-unverified gains accurately.
Use the existing external measurement history instead of creating a second
logging scheme. Required bounded regressions remain reachable through `./test`.
