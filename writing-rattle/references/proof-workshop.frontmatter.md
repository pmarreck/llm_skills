---json
{"skill":"writing-rattle","description":"Follow a contract through a program","tags":["writing-rattle","reference","Rattle","proofs","contracts","verification"]}
---

# Follow a contract through a program

Use the [separate compilation fixture](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/programs/separate).
Paths in the first exercise are relative to `rattle/tests/programs/separate/`.
Keep upstream fixtures intact. Make deliberate changes only in an isolated
copy with equivalent build settings and a private cache.

## One result, two branches

1. In `a/src/lib.rt`, find `max`. The contract `ensures { result ≡ specs.larger x y }`
   defines a unique answer for each pair. A weaker claim that the answer
   is at least both arguments would allow a constant 255.
2. Read `a/specs/Lib.antt`. The definition of `larger` uses the Boolean
   comparison `ltb` and `cond` on natural numbers. A clause can use this
   definition through `specs`. It cannot call the implementation under test.
3. In `a/proofs/Lib.antt`, locate `needs.max-needs`. Its `returns` field
   splits on `known.if-x-y.branch`. In each branch the comparison and the
   chosen result determine the equality. The false branch includes ties.
   The branch label comes from this source revision. Read a fresh goal
   after renaming variables or changing control flow.
4. Trace `a::best` through the `Pair` implementation in `b/src/lib.rt`.
   Its caller can use the contract of `score` without knowing how every
   future implementation computes it. In `c/src/main.rt`, check the tree
   score and baseline against the final contract. The program returns 42.

After the toolchain is ready, use these focused targets inside the pinned
environment from the `rattle/` Bazel module. See the [build guide](build-and-evidence.frontmatter.md)
for what each step establishes.

```sh
bazel run //tests/programs/separate/a:a.dev -- --only max
bazel build //tests/programs/separate/c:c
bazel test //tests/programs/separate/c:c_test //tests/programs/separate/c:c_interpreter_test
```

**Try to break the proof.** Change the smaller-input branch to return
`x` when `x < y`. Leave the specification fixed. The pair (1, 2) now
returns 1 instead of 2. Require failure of the return obligation. A syntax
error, missing module or unavailable compiler tells you nothing about it.
Restore the correct implementation and require the same checked target
to pass. Independently enumerate all 65,536 byte pairs if testing this
function directly. Check membership in the pair and both lower bounds.
Those properties also catch a mistaken shared specification.

## Carry a fact through a loop

For a real example see `rattle/tests/programs/counter/src/main.rt` and
`proofs/Invariants.antt` in the same crate. Two workers each update a
locked counter and an atomic counter 50 times. The proof connects the
local loop counter to the logical shares held by that worker.

| Obligation | What to establish |
| --- | --- |
| Entry | Zero iterations account for the original shares. |
| Preservation | After both updates, the shares represent one more turn. The signed counter still represents a natural number at most 50. |
| Progress | `50 - positive_part now.done` decreases on every back edge. The bound rules out relying on saturating subtraction. |
| Exit | The negated guard and upper bound imply 50 turns. The caller can combine both workers' shares. |

When adapting this to a slice scan, carry the processed prefix, its exact
relation to the accumulator and the current index bound. An index bound
alone proves little about the result. For a total `while` loop named
`scan`, look for `loop-scan` and `loop-scan-measure` in the generated
requirements. A loop label stabilizes names during edits.

## Repair the first missing fact

| Symptom | Inspect first |
| --- | --- |
| Clause cannot see a name | Use `specs.NAME`, generated `types.NAME` or a `ghost` import. Import operators explicitly in standalone AnTT files. |
| Boolean where a proposition is expected | Compare the Boolean to `true` with `≡`, or state the intended proposition directly. |
| Goal fails just after a call | Inspect the callee's guarantees. Add the missing true fact there and prove it. |
| Goal fails after one iteration | The proof retains only the invariant. Carry unchanged lengths, bounds and relationships to the original arguments. |
| No decrease or possible overflow | Check the guard, machine width and arithmetic domain. Mathematical natural subtraction stops at zero. |
| Tactic stalls on a true goal | Isolate a lemma, often by induction. Add it to the relevant rule set or fill the one remaining generated goal. |

For raw pointers or assembly read `rattle/docs/BY_HAND.md`. Prefer
slice splitting or checked indices when they express the same algorithm.
For AnTT on its own use `antt info FILE:LINE:COLUMN` to examine the
local goal. Generated Rattle modules require their Bazel context.

## When a true AnTT equality gets stuck

Read the expected type before adding tactics. AnTT proof terms occupy
the same expression positions as other values. A tactic needs to know
the goal type before it can produce a term.

1. Check which natural numbers you imported. Rattle uses native naturals.
   Match `Prim.Native.Nat` with `native.List` operations for arithmetic
   on lengths. The unary `std.Nat` has different reduction rules.
2. Check what computes. With native naturals, closed arithmetic such as
   `2 + 0 ≡ 2` reduces. For a variable `n`, use `omega` to prove
   `n + 0 ≡ n`. For a constructor pattern write `suc n`.
3. Ordinary definitions stay opaque. Open a definition locally with
   `unfolding f` under the signature, or use an exported lemma. Reserve
   `abbrev pub` for definitions that clients should reduce freely.
4. Use `omega` for native linear arithmetic, `grind` when equalities
   behind function applications matter and `rw` for selected rewrites.
   Inspect any counterexample. It may expose an omitted invariant or a
   genuine counterexample to the intended contract.
