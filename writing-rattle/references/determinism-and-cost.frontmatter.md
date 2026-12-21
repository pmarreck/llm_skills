---json
{"skill":"writing-rattle","description":"Determinism and cost","tags":["writing-rattle","reference","Rattle","determinism","cost","performance"]}
---

# Determinism and cost

## Decide which executions have to agree

Write the observation before restricting the implementation. A decoder
might promise equal returned bytes and errors while allowing any allocation
addresses. A distributed log may require identical ordered records. An
identical output file can be produced by different system call traces.

For an input and initial state, consider all executions allowed by the
model, varying every choice outside the contract. Specify environment
responses as a policy when calls can occur in different orders.

- **At most one answer** means any two returning executions agree under
  the chosen observation. Equality to the same mathematical function is
  enough. An arbitrary relation needs a uniqueness argument.
- **Progress** asks whether executions actually produce an answer.
  Include fairness, blocking, panic and resource-abort assumptions.
  If abort is observable, include it in the outcomes being compared.
- **Replay** fixes choices such as schedule, device responses and seed.
  It can reproduce one outcome even when other outcomes are possible.

## Two designs to evaluate

These are design techniques. The upstream compiler provides no general
determinism switch.

**Restrict effects.** Start from the entry point and traverse reachable
calls, including dynamic dispatch, callbacks, destructors and generated
code. Allow only operations with defined deterministic semantics for the
chosen target and observation. Reject unresolved calls and unmodeled FFI.
Report the path from the caller to the rejected operation. A source scan
is useful for finding candidates. Enforcement needs resolved semantics.

Pass time, entropy and input data explicitly. Keep shared mutation out of
the restricted core. Check pointer-derived ordering, randomized containers,
parallel reductions, NaN payloads and signed zero if output bits matter.
Test an indirect clock read hidden behind a helper and an otherwise
identical version taking an explicit timestamp. Rejecting both is a defect.

**Prove agreement.** Allow internal choices. For each implementation
show that every return equals the same value of the specification.
For mutable state, state which fields may change and which must agree.
For concurrent accumulation, establish ownership, exactly-once
contributions, arithmetic bounds and an order-independent reduction.
Locking alone only serializes the updates.

In `rattle/tests/programs/counter/src/main.rt`, two workers each make
50 contributions to each of two counters. The contract fixes the result
at 200. It leaves lock acquisition order open. Contrast a mutex-protected
slot where one worker writes 1 and the other writes 2. Both orders are
race-free and the last writer changes the result. Drive both schedules
with explicit events. A deterministic return checker should distinguish
the examples. If both workers also append their IDs to a log, reconsider
the conclusion when log order becomes observable.

For machine-model experiments compare `x86-model/x86-examples/README.md`
with `x86-model/x86-run/docs/DETAILS.md`. The initial runner sends stores
straight to memory. Try two initially zero locations. One thread writes
1 to X then reads Y. The other writes 1 to Y then reads X. Under immediate
stores with program order preserved, both reads cannot return zero.
With per-thread store buffers both reads can precede both flushes.
Changing the runner's schedule alone cannot exercise that distinction.
Report the runner's choices separately from what the model permits.

## Example of a linear-work claim

Consider a byte encoder that emits one Unicode scalar per byte. Fix a
published injective map. Let `n` count input bytes and `w` be the maximum
UTF-8 width of any mapped scalar. Exclude optional headers or account
for them separately. Check capacity arithmetic in machine integers.

1. Specify the encoded prefix after `i` inputs and prove its byte length
   is at most `w * i`. Include the base case at zero.
2. Count table lookups and emitted bytes at their actual operations.
   With one lookup per input and one write per output byte, this work is
   at most `(1 + w) * n`. Prove the link to the implementation. A ghost
   counter that increments once per loop cannot detect a hidden scan.
3. Track allocation and copying separately. Rebuilding the entire prefix
   on each iteration can be quadratic while the lookup count stays linear.
4. Exercise the empty input, widest glyph, boundaries and malformed decode
   cases. Check both directions against an independent mapping. Swapping
   the same two entries in both implementations preserves round trips.
5. Use the [performance guidance](../../performance-profiling/references/time-and-complexity.frontmatter.md)
   for measured growth and absolute limits. Inject an extra pass and a
   quadratic prefix copy. Confirm the intended gates detect each defect.
   Report the abstract bound separately from CPU or instruction evidence.

The shared profiler has no Rattle source adapter at this revision. Use
explicit workload registration and check the mapping manually.
