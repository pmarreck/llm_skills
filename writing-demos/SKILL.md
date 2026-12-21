---
name: writing-demos
description: Build, port, optimize or review a browser demo, interactive README, playground, online compiler or GitHub Pages demo. Compile the full original product to WebAssembly and verify arbitrary visitor inputs against the native release. Use before choosing the implementation or cutting download size.
metadata:
  tags: "writing-demos, skill, demo, demos, interactive README, playground, GitHub Pages, WASM, WebAssembly, WASI, compiler, CLI, TUI, gzip, Elm"
---

# Writing demos

**Compile the full product from its original source to WASM.** This applies
to existing demos too. The product defines the feature set. Presets only
teach visitors how to use it. Never shrink the feature set to fit the
examples, a download target or a deadline.

## Start with the build

- Pin the same source revision, dependencies and features as the native
  release. Trace its entry point through every stage to the result. Build
  that path for the browser in Nix. Keep the artifact tied to that revision.
  Compiling a demo-only implementation to WASM still fails this requirement.
- Port the environment around the product. Use [writing-webassembly](../writing-webassembly/SKILL.md)
  for WASI, virtual files, streams and runtime support. For interpreted code,
  compile the actual interpreter to WASM and ship the original program and
  its libraries. A compiler playground needs the real compiler, dependencies
  and target support, including execution when the product runs the result.
- Give [Elm](../writing-frontend/SKILL.md) the interface. Keep host adapters
  thin. Never implement a second parser, evaluator or command dispatcher to
  approximate product behavior. Never substitute a server call, lookup table,
  recording, replay or cached answer for local execution.
- If a dependency, host capability or redistribution right blocks the full
  port, the demo is **blocked**. Record the failing step, evidence and next
  action. Keep working on the port where possible. A disclosure, smaller
  scope or local installation command cannot make a partial demo complete.

## Let the visitor surprise you

Expose the product's full input surface. Allow arbitrary source, arguments,
flags, stdin, files and combinations the product accepts. Give malformed
input to the real product for diagnostics. Keep the workspace disposable,
isolate host resources and bound execution. Surface resource limits honestly.
Give visitors help, cancel, retry and reset.

Presets populate the same editable controls visitors use. Every run invokes
the same WASM entry path with the current inputs. Show the actual output,
diagnostics, exit status and generated files where applicable.

## Optimize delivery after preserving behavior

Ship a 20 MB gzipped compiler over a 5 MB imitation. Gzip the build and
verify the bytes transferred on a cold load. Use HTTP content encoding or
unpack a gzip asset once in the loader. Show download and startup progress,
using an indeterminate indicator when the total is unknown. Keep the page
responsive during compilation and execution.

Cache immutable, content-hashed build assets for about a week where permitted.
Refresh the manifest on release. Keep user inputs and results out of that
cache. A cold browser with storage disabled must still work.

## Prove the shipped build runs the product

1. Compare the native build graph and feature inventory with the WASM build.
   Explain target adaptations. Passing a handful of examples cannot establish
   that all stages are present.
2. Run the product's existing conformance cases through WASM. In a browser,
   compare the optimized release with the same native revision on fresh
   inputs outside every preset. Exercise a feature the examples never use,
   change its input again, then try malformed input and recover. Compare
   results, files, diagnostics and status. Account for target differences.
3. For a compiler, combine two supported language features absent from the
   samples. Change an operand that affects the result. Verify both results
   and a real error location after introducing a syntax error.
4. In a clean browser, block the product WASM asset. Both presets and manual
   runs must fail visibly without producing an answer. Restore it and verify
   both paths invoke the engine again. Check the published URL after release.
   Record the source revision, artifact identity, inputs and observed results.
