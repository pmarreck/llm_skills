---json
{"skill":"writing-rattle","description":"Build and evidence","tags":["writing-rattle","reference","Rattle","Bazel","build","evidence"]}
---

# Build and evidence

## Before starting a bootstrap

Check the checkout revision, lockfiles, active jobs, available memory
and existing Nix outputs. The initial upstream target is x86-64 Linux
with AVX2. Upstream estimates 32 GiB RAM and four to six hours on 12
cores for a source bootstrap. These are planning estimates. Consult
`rattle/README.md` for the selected revision.

1. Use the fork's pinned `nix build` from the repository root. Inspect
   what the default package actually builds. A compiler package may
   leave program proofs and execution tests to other targets.
2. Keep source immutable and caches private to a build. Upstream
   `rattle/bootstrap.sh` clears stage directories. Concurrent writers can
   overwrite AnTT modules. Use separate build roots for competing inputs.
3. Check actual parallelism. At the initial release, `JOBS` controls
   part of stage 1. In `rattle/bootstrap/steps.sh`, later steps start
   background processes and query `nproc`. Cap these independently
   on a shared host. Nix job counts alone cannot bound a subprocess tree.
4. Record the last **completed** stage. Cargo builds AnTT at stage 0.
   AnTT produces the small compiler at 1. Stage 2 adds the prover, 3
   produces the development build, 4 and 5 build optimized compilers.
   Compare 4 and 5 byte for byte. Matching compilers establish a fixed
   point for those inputs. They can still share a bug.

If the build starts with a supplied compiler, record its provenance
and the additional trust. For independent rechecking see
`rattle/bootstrap/recheck/README.md`. Check the supported subset first.
The initial route excludes async, assembly and foreign code. Do not apply
it blindly to the async example in the proof walkthrough.

## Determine what actually ran

Read `BUILD.bazel` and any macro generating the target. In the initial
release, `rattle/bazel/rules.bzl` defines the build paths and
`rattle/tests/defs.bzl` defines `program_test`.

| Evidence | What it supports |
| --- | --- |
| `NAME.dev` with `--only` | Feedback about selected obligations. Confirm that the requested name matched. |
| `antt check src` | The standalone AnTT modules reached from the project root checked under the selected assumptions. Confirm every intended child is imported. |
| `rattle_library` built | Inspect `proves_on_build`, unproved modules and deferred goals. Follow the library into a program. |
| Proof-enabled `rattle_binary` | Inspect the verdict, actual optimization level, target, linked modules and axioms. Compare the theorem to the user's claim. |
| `program_test` execution | A concrete input, status and output were exercised. Select interpreter and optimized variants explicitly when comparing them. |

Treat `proved = False`, `--unproved` and code-only output groups as
development paths. A normal proved build can be quiet on success.
Check printed assumptions and `NAME.verdict.axioms` when emitted.
For a plain binary the initial rule declares this file only when axioms
are requested and the target is outside the I/O harness. Absence alone
establishes neither that proofs ran nor that the result is assumption-free.
With foreign code, verify each declared contract independently. A false
one can invalidate even memory safety. Report the conditional MIR result
and the unverified foreign execution separately.

Check `fallback` before crediting an optimization. A successful build
may have retried with fewer optimizations. The upstream `program_test`
macro disables fallback for its main and optimized cases.

## Leave a reproducible record

Record the source revision, target label, Nix derivation, compiler and
input identities, cache provenance, proof mode, axioms and exact claim.
Include the command, expected and observed result, and which deliberate
defect failed which check. Record unresolved obligations explicitly.

If the source changed during checking or a cache came from different
assumptions, repeat on a fixed snapshot in a new private build root.
Preserve the original evidence. Inspect `rattle/docs/THREAT_MODEL.md`
and `rattle/docs/THREAT_MODEL_DETAILS.md` for known unsound cases.
