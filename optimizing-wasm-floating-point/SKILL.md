---
name: optimizing-wasm-floating-point
description: Evaluate or optimize floating-point work in WebAssembly, especially core_math_wasm (CORE-MATH), Worth direct programs, register frames and SIMD. Use for cross-engine replay drift, deterministic simulation and multiplayer, CPU-heavy 3D geometry, repeated trig, JS/Wasm call overhead, or deciding whether a math dependency pays for itself. For GPU-only shader work, profile the renderer separately.
metadata:
  tags: "optimizing-wasm-floating-point, skill, WASM, WebAssembly, floating-point, FMA, optimization, performance, Worth"
---

# Optimize Wasm floating point

Researched on **2026-12-16** with CoreMath `ce39b04` and a production
consumer pinned to `dfb11d6`.

Review after: **2027-03-16**. Recheck the pinned export inventory, execution
modes, rounding contract and [worked example](references/worth.frontmatter.md) before
updating these dates.

Start by identifying the decision. **Reproducibility** can justify a CPU
cost. **Speed** needs a measured improvement in the caller. Report each
separately. Read [the field results](references/evidence.frontmatter.md) when weighing
the dependency or explaining an apparent speedup.

## Map the work

1. Trace one real update from inputs to consumed outputs. Separate state
   that affects the next update from presentation. A rendered wave can
   move a boat if the simulation samples it. Keep a deterministic CPU
   sampler for those interactions and let shaders add purely visual detail.
2. Inventory operations by argument order, units, precision, range,
   result count, frequency and neighbors. Capture actual batch sizes,
   including zero, and which inputs change together. Look for common
   angles, shared intermediates, repeated decoding and per-point object
   creation before optimizing an individual function.
3. Define a narrow interface in domain terms such as `sampleWater` or
   `advancePose`. Keep the host's rules, data layout and provider binding
   separable. A new language or frontend can reuse both the numerical
   contract and its fixtures.
4. Set the acceptance criteria up front. If the project requires all
   authoritative arithmetic in one provider, enforce that boundary.
   Otherwise decide whether shared transcendental kernels alone suffice.
   For infrequent visual-only math with no measured bottleneck, an existing
   host implementation may be the cheapest choice.

## Pick a candidate by data movement

| Shape | Try first | What can erase the gain |
| --- | --- | --- |
| One sensitive function | An exported kernel such as `cr_atan2(y, x)` | A new wrapper and crossing per trivial operator |
| Short repeated expression, one or several results | Compile a parameterized Worth `compileDirect` function once | Compiling inside the loop, returning unused results, allocations |
| Independent records already in columns | Compare `compileRows` with direct calls at observed sizes | Gathering records and scattering fresh arrays |
| Repeated geometry with persistent columns | `registerFrame`, uniforms for shared inputs, in-place outputs, automatic SIMD | Refilling everything each call or copying results back immediately |
| Bounded loops or words outside direct lowering | Rebind a compiled batch template and release its handle when finished | Setup and tagged results dominating small jobs |

Read [the executable pose check](references/worth.frontmatter.md) for the calling
conventions, lane tails, conditional stores and ordered reductions. Compile
once per bounded program shape per execution context. Pass changing values
as parameters or register writes. Check that compilation counts stay flat
while the workload changes. Share intermediates and hoist invariants without
reordering operations. Try paired `sincos` when both results are needed.
Keep the simpler path if the extra machinery buys nothing.

## Preserve the numerical contract

- JavaScript specifies binary64 [addition](https://tc39.es/ecma262/multipage/ecmascript-data-types-and-values.html#sec-numeric-types-number-add).
  Functions such as [Math.sin](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-math.sin)
  allow implementation approximations. Compare identical input bits at
  the first differing operation. Calling host math through a Wasm import
  retains that dependency.
- Match precision at each step, operand order, conversion and rounding.
  Rounding every step to f32 differs from rounding once at the end.
  Reassociation, fused multiply-add, replacing powers, folding a multi-input
  norm through binary hypot, and horizontal SIMD sums can all change bits.
  Keep ordered reductions and standard SIMD for exact replay.
- Specify zero signs, subnormals, infinities, domain errors and NaN handling.
  [Wasm permits variation in NaN bits](https://webassembly.github.io/spec/core/exec/numerics.html#floating-point-operations).
  Reject invalid state or canonicalize it before hashing. JSON alone loses
  negative zero and nonfinite values. Use explicit bit encodings for fixtures.
- Check each entry point's [numerical contract](https://github.com/pmarreck/core_math_wasm/blob/ce39b043079618565ebed206da2e2f2d29c93dd2/docs/scalar-contract.md).
  For example, a binary64 scalar `cr_atan2` NaN with finite inputs signals
  unresolved rounding. The default batch policy reports an error. Surface
  failures consistently and bypass invalid operations before evaluating
  them. A silent host fallback can split a replay.

## Prove the result and measure the cost

1. Check directed edge cases and representative captured inputs against
   the pinned reference. Assert exact results where required, including
   automatic versus forced scalar execution. Mutate a sign, lane or branch
   and require the check to fail. Verify the real consumer reads the result.
2. Compare canonical state at every tick across supported engines, plus
   save/resume. Fix the clock, seed, input order, tie breaks and worker
   ordering. Bisect the first mismatch. When coverage is required, audit
   the shipped code for native aliases, conversions and unsupported
   operations. Exercise the audit with deliberate violations.
3. Follow [performance-profiling](../performance-profiling/SKILL.md).
   Pair the current implementation with each candidate on the same
   optimized build configuration, hardware and inputs. Warm up, alternate
   order, consume results, repeat in fresh processes and report dispersion.
   Use CPU time or retired instructions for speed decisions. Measure
   compilation separately. Count crossings, bytes copied and allocations.
4. Include packing, decoding, dispatch, reads and downstream work in the
   complete update. Measure the kernel separately to explain the change.
   Check worker CPU as well as the main thread when moving work. A lower
   renderer CPU cost alone establishes neither GPU cost nor frame rate.
5. Deploy the smallest package covering the verified exports. Check its
   `share/core-math/kernels.json`, ship matching adapter imports and licenses,
   and test the actual browser bundle, worker startup, cache update and
   offline resume where applicable. Measure transfer and memory separately.
   Keep build provenance. Change replay compatibility when the observable
   contract changes. A new commit alone need not require another provider.
