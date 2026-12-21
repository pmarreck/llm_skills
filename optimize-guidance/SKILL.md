---
name: optimize-guidance
description: Measure whether agent instructions change actual work. Use when evaluating, condensing, combining or retiring skills, prompts or repository guidance, or investigating the token cost of repeated rules.
metadata:
  tags: "optimize-guidance, skill, prompts, skills, guidance, experiments, ablation, tokens, evaluation"
---

# Optimize guidance

Choose the shortest guidance that preserves the behavior people rely on. A model can explain a rule and still skip it.

## Design the comparison

1. Identify a decision the guidance should change. Specify observable success, a plausible failure, a legitimate exception and the cost of each mistake. Decide which losses would rule out adoption before seeing results.
2. Trace where the rule reaches the model, including inherited instructions, descriptions, examples, hooks and tool feedback. Distinguish the value of this additional copy from the value of the rule itself. Leave mandatory safeguards in place.
3. Save the original and draft a shorter version. Preserve triggers, scope, ordering, exceptions, evidence and stopping conditions. Prefer a precise action at the decision point. Move explanations to linked references when safe.
4. Freeze realistic tasks, initial states, grading criteria and budgets. Reserve unseen cases for confirmation. Include ordinary work, a known past failure and a situation where applying the rule would be wrong. Keep the target behavior out of the assignment and visible feedback unless it belongs there naturally.

## Run matched trials

For **each model and harness**, run each task in fresh isolated sessions with **no target skill text**, **the full original**, and **the condensed candidate**. Hold other context, tools, permissions, input revision and sampling settings fixed. Rotate order. Verify which text actually loaded. If you force inclusion, test normal skill discovery separately.

Collect edits, tool results and deliverables. Score the choices made and the resulting quality separately. Check against independent evidence. Count unfinished runs and false alarms. A claim of compliance earns no credit. Keep infrastructure failures distinguishable from model errors. Use the [trial sheet and worked example](references/trial.frontmatter.md) to record paired outcomes.

## Decide

Compare gains and losses task by task, including rare costly failures. Count tokens over the whole job, including extra turns and reference loads. Report uncertainty and any remaining duplicated guidance. A tie on easy cases alone cannot establish redundancy.

If the candidate loses important behavior, restore the smallest missing instruction and retest on fresh cases. If results differ across models, keep the shared safe version or scope the change. Preserve the original and a rollback path. Apply only authorized changes, then verify discovery and behavior in the installed environment.
