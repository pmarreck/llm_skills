---json
{"skill":"optimizing-wasm-floating-point","description":"What changed in Quiet Depths","tags":["optimizing-wasm-floating-point","reference","WASM","floating-point","optimization","performance","benchmarks"]}
---

# What changed in Quiet Depths

Use these observations to choose experiments. The game already used
CoreMath on both sides of the water benchmark. Those figures measure
a change in how the game uses the library.

## A reproducible numerical difference

In the [binary64 bearing check](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/core-math-wasm.md#binary64-atan2-now-available-2026-12-01-0831-est),
a Node host and the qualified Wasm kernel disagreed by one unit in the
last place for identical operands. The kernel agreed with the MPFR reference.

| Binary64 word, most significant byte first | Hex |
| --- | --- |
| y | `c0877d9553fb9f75` |
| x | `4091290ee4d9cf7f` |
| `cr_atan2(y, x)` | `bfe334e681d829bb` |
| Observed host `Math.atan2(y, x)` | `bfe334e681d829bc` |

Use the qualified result as a fixture. Another host may already match it.
Sharing only the bearing function left divergence at replay call 4.
[Sharing sine and cosine as well](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/core-math-wasm.md#shared-binary64-trig-replay-result-2026-12-01-0843-est)
brought all 1,962 calls in that recording into agreement.

Later the [packaged worker audit](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/core-math-wasm.md#authoritative-patrol-arithmetic-gate)
validated 993 program shapes. The compiler had erased numeric types, so
the audit checked generated code, including aliases and generic comparisons.
Node, Chromium, Firefox and Linux WebKit agreed on 25,080 calls across 17
recordings. This covers those recordings and engines. A new project needs
its own inputs, target devices and comparison of stored state.

## A large saving and a small one in the same update

[Seven buoys](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/core-math-wasm.md#rendering-a-moving-sea-and-fleet)
sampled the center and four neighbors each. In Node 26 on one Linux CPU,
three fresh processes each ran nine warmed samples. Median thread CPU
time per set of 35 points was as follows.

| Work measured | Before | After |
| --- | ---: | ---: |
| Full sample with 19 wake crossings | 400 µs | 41 µs |
| Regular wave kernel alone | 12.4 µs | 11.6 µs |

One shared decode and clock removed most of the cost. A five-row frame
reused coefficients, grouped arithmetic in f64 pairs and kept the
original wave order. With no wake, direct sampling already skipped the
decoder and took about 14 µs per set. The game kept that route. Changes
to draw calls, uploads and water coverage also affected renderer CPU.
Attributing a whole-frame gain to SIMD would overstate the evidence.

## When the large demonstration is misleading

A [contact projection census](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/core-math-wasm.md#bulk-contact-projection)
found at most eight usable contacts in 24,902 snapshots. A demonstration
with 8,192 points answered a different question. The game retained direct
projection. Before adopting a crossover threshold, count real inputs
and include the work of packing five columns and reading two back.
