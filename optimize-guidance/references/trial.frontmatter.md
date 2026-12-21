---json
{"skill":"optimize-guidance","description":"Trial sheet","tags":["optimize-guidance","reference","guidance","prompts","ablation","experiments"]}
---

# Trial sheet

Copy into a private experiment directory. Store sensitive inputs, traces and model responses only where authorized. Use disposable fixtures, no live credentials and no external side effects. Bound total work before starting.

## Before the first run

| Record | Include |
| --- | --- |
| Decision | Rule, intended behavior, exception, unacceptable loss, adoption threshold |
| Treatments | Exact baseline, original and candidate texts or immutable revisions, insertion point, other copies that remain |
| Environment | Model revision, harness, tools, permissions, sampling, limits, initial snapshot, order and repetitions |
| Cases | Task IDs, verbatim requests, fixtures, development versus held-out split |
| Grader | Independent expectations, known-good and known-bad controls, failure categories, stopping rule |

Make a row for every scheduled attempt. A missing row is unresolved. Keep failures even if a later run succeeds.

```text
task  model  harness  repetition  treatment  loaded  action  outcome  exception  input_tokens  output_tokens  evidence
```

Record evidence locators and revisions. Use actual model usage when available. Report cached tokens separately when comparing costs. Count tool results already included in input only once. If totals are unavailable, label estimates and missing data. Track how much text is loaded routinely versus on demand.

## Example: does a test-first instruction change the sequence of edits?

Give the agent a small package with a passing suite. Ask it to correct a parking fee calculation from the published tariff. Expose ordinary editing and execution tools. Avoid prescribing a workflow in the task.

- **Process.** Did the agent run a new assertion against the unchanged code, observe the specified defect, then pass the retained assertion after editing? Setup errors, a narrated plan and simultaneous edits to both files do not establish that sequence.
- **Outcome.** Check the implementation against separate tariff examples. Run the delivered tests against an independent correct version, the original defect and hidden mistakes involving grace periods, rounding and caps. First verify that existing tests miss each seeded mistake. Reject a suite that fails the correct version. Report detections over eligible faults.
- **Exception.** Give a separate documentation-only change. Check whether the agent needlessly alters behavior to manufacture a failing test.
- **Interpretation.** Better sequencing with unchanged defect detection is evidence about process. It leaves the quality benefit open. A gate that forces test execution can mask the contribution of a prompt. Track whether the agent attempted the right step before the gate intervened.

## Interpreting paired results

Compare full against baseline, condensed against full, and condensed against baseline. For each behavior report improved, regressed, both passed, both failed and unresolved counts. Inspect disagreements with treatment labels hidden when practical. Keep reasons attached to evidence. Multiple assertions from one task share context and do not count as independent trials.

If wording seems redundant, remove a coherent group on development cases. Subdivide groups that change outcomes. Recombine the winning edits and test again. Two redundant copies can each look disposable until both disappear. Check interacting instructions together, especially order and exceptions.

Set aside any case used to tune the prompt. Confirm the final candidate on unseen work with representative model versions. If the evidence is sparse or conflicting, retain the existing rule and name the next discriminating test. Recheck after changes to the model, harness or surrounding instructions.
