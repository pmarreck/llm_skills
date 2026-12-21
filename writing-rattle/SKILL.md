---
name: writing-rattle
description: Write, prove, optimize or review Anthropic Rattle (.rt), its AnTT specifications and proofs (.antt), or its verified builds. Use for Rattle determinism claims and proof failures. Ordinary Rust and Lean use their own skills.
metadata:
  tags: "writing-rattle, skill, Rattle, determinism, proofs, verification, contracts, compiler"
---

# Writing Rattle

Use the checkout matching the compiler revision. From its root read
`skills/rattle/SKILL.md`, `skills/antt/SKILL.md` and `rattle/docs/GUIDE.md`.
For an external crate, locate the toolchain in its Bazel module. The
[source snapshot](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56)
includes both skills. Check `rattle/docs/THREAT_MODEL.md` before making
assurance claims. This research toolchain has known soundness holes.
Use trusted sources and isolated proof caches. Keep it out of production.

## Pick a starting point

| Task | Read next |
| --- | --- |
| Bootstrap, verify a target or audit a cached result | [Build and evidence](references/build-and-evidence.frontmatter.md) |
| Write a contract or repair a failing goal | [Worked proof walkthrough](references/proof-workshop.frontmatter.md) |
| Disallow an effect, prove deterministic output or bound work | [Determinism and cost](references/determinism-and-cost.frontmatter.md) |

Paths beginning with `rattle/`, `antt/` or `x86-model/` are relative to
the checkout. Bazel labels below refer to the module rooted at `rattle/`.
For a first exercise follow the existing `separate/a` library through
the `separate/c` executable. Its expected exit status is **42**.

## Write the smallest useful contract

| Need | Express it in Rattle |
| --- | --- |
| Caller must establish a precondition | `requires { P }`. Validate arbitrary external input in code. |
| Property on normal return | `ensures { Q }`. Include relevant errors and state changes. |
| Panic freedom | `#[never_panics]` still permits divergence. |
| Termination and panic freedom | `#[total]` assumes no thread starvation and precludes blocking I/O. Resource aborts remain possible. |
| Borrowed state | `x.now` for shared references. For mutable borrows compare `x.old` with `x.new` at borrow end. |
| Effects during a call | Use `always io` for every prefix and `ensures io` for the return. See `rattle/tests/programs/cat/src/main.rt`. |

Keep parsing, I/O and recovery around a small total core where possible.
In a contract, unsigned integers are mathematical naturals. A statement
about their sum still needs bounds for the machine operation. Spell out
overflow behavior. Rattle's Rust dialect has its own panic and cast rules.

## Specify and check

1. State the observable result, errors and allowed changes to state. Specify
   them independently of the optimized algorithm. Review preconditions for
   satisfiability and exercise a real caller. Keep the contract fixed when
   optimizing. For a worked example compare `rattle/examples/zlib/zip/src/lib.rt`
   with `rattle/examples/zlib/format/specs/Zlib.antt`.
2. Put mathematical definitions in `specs/` and proof terms in `proofs/`.
   Callers can use a callee's contracts. Give loops invariants and a decreasing
   measure where termination is required. Use `.rt` for contracts, even when
   starting from the Rust dialect.
3. Use the project's pinned Nix build and test entry points. Check for an
   existing compiler before starting the expensive bootstrap in
   `rattle/README.md`. Inside the configured Bazel module iterate with
   `bazel run //PACKAGE:NAME.dev -- --only PREFIX`. Read the actual goal and
   available facts. Repair the invariant, implementation or lemma. Report
   impossible obligations. Never quietly narrow inputs, weaken a guarantee,
   introduce an axiom or disable proofs to pass.
4. Require a proof-enabled `bazel build //PACKAGE:NAME` for the program.
   Development goals, an unproved binary and a library build give insufficient
   evidence. Check the verdict and any `NAME.verdict.axioms`. Rebuild from
   immutable inputs with fresh caches when dependencies or assumptions change.
   For standalone AnTT finish with `antt check src` without holes.
5. Run the result against an independent oracle. Demonstrate that a deliberate
   defect breaks the intended check and that a valid case succeeds. A proof
   can faithfully implement a mistaken specification. Record revision, target,
   proof mode, assumptions, checks and remaining gaps. Foreign contracts are
   axioms and limit verification to MIR. Even without FFI, source lowering,
   the checker and the machine model remain trust boundaries.

## Reporting the result

State the strongest claim actually checked. For example, a checked
postcondition for a decoder's successful return can leave error handling,
termination and compatibility with the published format open. Report those
separately. Use [MFIC](../mfic/SKILL.md) to test the specification itself.

## Determinism and cost

Define which inputs, initial state and environmental responses are fixed.
Choose the observation explicitly (return value, final state, output bytes or
ordered effects). Require **any two** admissible runs on equal inputs to agree
on it. For a pure result, equality to the same mathematical function suffices
on returning runs. Prove progress separately, including the assumptions about
scheduling and resources. `#[total]` alone cannot establish unique results.

Make clocks, randomness and external data explicit inputs. Audit transitive
calls, shared state, iteration order, address dependence, NaNs and FFI.
When enforcing a restricted subset reject unknown effects. A fixed replay
only demonstrates one schedule. Test a known schedule-sensitive counterexample
and an order-independent control. Report the exact coverage of any checker.

Track mathematical work bounds separately from measured performance. Define
the counted operation and input size. Prove the counter tracks real work
before claiming a bound. Use the performance-profiling skill for measured
growth and platform-specific regression checks.
