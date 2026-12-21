---json
{"skill":"optimizing-wasm-floating-point","description":"Check a Worth program before timing it","tags":["optimizing-wasm-floating-point","reference","WASM","Worth","floating-point","verification"]}
---

# Check a Worth program before timing it

Use this when repeated point transforms, sampling or projection show up in
a profile. Compare a resident register frame with the same operation done
one point at a time. Keep a scalar check even when the shipping path uses
SIMD. For a single query, try just the direct call.

## One pose, five points

The five points stay resident. Each update computes a sine/cosine pair
once, broadcasts it and returns two live columns. Five f64 rows exercise
two SIMD pairs and one scalar tail on a host with two-wide execution.
The test changes the angle without recompiling and checks every output,
including signed zero. The last point has deliberately distinct values.

Save this block as `check-pose.mjs` in the consuming project's test area.
Pass the Nix output root as its only argument. The scalar reference takes
sine and cosine from separate exports, independent of the paired call and
the register program. It checks the integration. Use the upstream C or
MPFR vectors to qualify the kernels themselves.

```js
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = process.argv[2];
const { Batch } = await import(pathToFileURL(join(root, 'share/core-math/batch.mjs')));
const wasm = await WebAssembly.compile(await readFile(join(root, 'lib/core-math.wasm')));
const { cr_sin, cr_cos } = new WebAssembly.Instance(wasm, {}).exports;
const batch = new Batch(wasm);
const pose = batch.compileDirect('$0 sincos f. f.', ['f64'], ['f64', 'f64']);
const x = [-0, 1, -3.25, 400, 0.125];
const y = [0, -2, 6, 0.5, -81];
const frame = batch.registerFrame({ lanes: x.length, banks: ['f64'] });
const r = frame.registers;
r.rf64_0.set(x);
r.rf64_1.set(y);
const source = `
  rf64_0 rf64_2 fmul rf64_1 rf64_3 fmul fsub wf64_4
  rf64_0 rf64_3 fmul rf64_1 rf64_2 fmul fadd wf64_5
`;
const uniform = ['rf64_2', 'rf64_3'];
const scalar = frame.compile(source, { uniform, simd: false });
const auto = frame.compile(source, { uniform });
assert.equal(scalar.lanes, 1);
for (const angle of [0, -0, 0.25, -8.5, 0.25]) {
  const [s, c] = pose(angle);
  const sin = cr_sin(angle);
  const cos = cr_cos(angle);
  assert.deepEqual([s, c], [sin, cos]);
  r.rf64_2[0] = c;
  r.rf64_3[0] = s;
  for (const run of [scalar, auto]) {
    r.rf64_4.fill(NaN);
    r.rf64_5.fill(NaN);
    run();
    for (let i = 0; i < x.length; ++i) {
      assert.equal(r.rf64_4[i], x[i] * cos - y[i] * sin);
      assert.equal(r.rf64_5[i], x[i] * sin + y[i] * cos);
    }
  }
}
console.log({ points: x.length, scalarWidth: scalar.lanes, autoWidth: auto.lanes });
```

```sh
pin=ce39b043079618565ebed206da2e2f2d29c93dd2
product=$(nix build --no-link --print-out-paths "github:pmarreck/core_math_wasm/$pin#batch-3d")
node check-pose.mjs "$product"
```

Swap the sine and cosine stores as a negative control. The assertion must
fail. Poisoning the two output columns before each invocation prevents a
missed store from inheriting a correct answer from the previous run.
Keep assertions and poisoning outside the CPU sample. In the real loop,
charge for all writes, dispatch, consumption and any snapshots of the views.
If the points change every tick, include both input copies.

## Adapt the shape

- `sincos f. f.` emits sine first. A direct call with one result returns
  a scalar. Multiple results allocate an array in the JS adapter. At high
  frequency, compare several direct calls with one operation returning
  the values a caller actually uses.
- Uniform columns read index zero. A varying angle per point belongs in
  a regular column. Use `rf64_0 sincos wf64_1 wf64_2` to store each
  point's sine and cosine. Choose the needed banks explicitly. For f32
  use the f32 bank and `f32 stacktypes`, with a precision-matched oracle.
- Read output views before another run writes them. Give concurrent
  workers separate instances and scratch storage. Avoid an unbounded
  cache keyed by changing input values or arbitrary row counts.
- Test empty, singleton, odd, full and shrinking inputs. Skip empty
  requests. For a partially filled frame ensure unused rows are safe to
  evaluate, consume only active outputs and prevent stale stores.
  `sum: ['rf64_4']` adds **all** physical rows in order from positive zero,
  including untouched rows. Use it only if that exactly matches the
  intended fold. Mask or overwrite invalid lanes before the fold.
- Guard partial operations with `if … else … then` when the unchosen
  expression must never execute. A selection between precomputed values
  evaluates both. Branches can force scalar execution.
- The frame width reports grouping. Standard SIMD can accelerate the
  surrounding arithmetic while the linked transcendental runs per lane.
  Inspect the generated program when attribution matters. The base Wasm
  artifact and the code generated for a frame have separate SIMD choices.
  A scalar frame cannot make a SIMD-only base module load on an older host.

Recheck limits, available words, dispatch and fallback behavior against the
consumer's pin in the upstream [integration guide](https://github.com/pmarreck/core_math_wasm/blob/ce39b043079618565ebed206da2e2f2d29c93dd2/docs/llm-integration.md)
and [batch runtime](https://github.com/pmarreck/core_math_wasm/blob/ce39b043079618565ebed206da2e2f2d29c93dd2/docs/batch-runtime.md).
