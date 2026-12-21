---
name: mfic
description: Apply Mechanically-Falsifiable Independent Control and test-driven development when changing behavior, designing tests, reviewing evidence or deciding whether a gate should accept work.
metadata:
  tags: "mfic, skill, testing, TDD, controls, evidence, correctness, verification, performance"
---

# MFIC | Mechanically-Falsifiable Independent Control

**TDD for behavior changes** First edit only the tests. Run them against unchanged code. Stop and inspect the failure. Only after the intended assertion fails may you edit the implementation. Make the smallest passing change. Keep the regression. Refactor as needed, rerunning the suite after each step.

**Performance** For every function handling variable-size input, declare dimensions and expected Big-O up front in machine-readable form. In the suite, verify results and enforce explicit tolerances on every doubling ratio and fixed-size cost. Exclude harness setup and warmup. Track verified operations, Linux retired instructions or CPU time by qualified function, workload, platform and architecture. Wall time only guards against hangs.

Before accepting a handoff, name the claim, scope and decision. What plausible wrong result could pass? Use the cheapest check that catches it.

- **M** Derive cases mechanically from the contract. Exhaust tractable mappings. Otherwise generate boundaries, mutations or properties. Reconcile required IDs exactly once. Check what discovery missed.
- **F** Try to falsify the claim. Run known-good and faulty cases under equivalent conditions. Verify acceptance and rejection for the intended reason. Score only required detections.
- **I** Independently verify conclusions and reasons against primary evidence, external references or necessary invariants. Identify shared assumptions. Round trips can hide paired errors. Without an independent oracle, have a separate approver derive criteria from the contract before seeing the implementation or rationale.
- **C** Give the check authority to block or return failed or unverified work. Identify bypasses. Hard gates require separate authority, exact scope and replay protection. Authorize, log and review overrides.

Record revision, inputs, expected and actual results, decision and limits. If both outcomes fit, report unknown. Reserve rejection of a claim for contrary evidence. Name the next decisive check.

For [performance gates](../performance-profiling/references/time-and-complexity.frontmatter.md#declaring-cost-before-implementation), demonstrate rejection of both worse scaling and an extra pass with unchanged scaling.

[Full guide and examples](https://gist.github.com/pmarreck/b30aa3ca69cb70a5526f8a63ab8c8d7e#file-mfic-md) for human readers or when an agent needs clarification. Use the concise guidance above by default.
