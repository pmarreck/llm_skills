---
name: hulk-bug-handoff
description: Use when unrelated test failures or broken tools surface during another task, when Hulk delivers a bugfixN.diff, or when the pending-fix gate refuses a commit. Routes incidental bugs found outside your current work or an explicit Hulk assignment.
metadata:
  tags: "hulk-bug-handoff, skill, bugs, Hulk, triage, regression, handoff"
---

# Handing bugs to Hulk

Review after: **2027-05-28**. Hulk's delivery and gate were new on 2026-11-28; past
that date, check this against `~/Code/hulk/INTENT.md` and the dotfiles' `git-pending-fix-gate`.

Hulk takes incidental defects agents encounter while working on another task.
The owner of a project handles bugs assigned directly to that project. Follow an
explicit routing decision from the owner of the fleet.

## Fix it or hand it off; never walk past it

- Fix bugs in your project or caused by your own change. Test first.
- Send a bug directly assigned to a sibling project to that project's agent
  using `llmsend`, with the reproduction and acceptance evidence.
- Pipe incidental bugs outside your current work to `hulk-smash` and carry on
  with your task. Include reproduction evidence so Hulk can start independently.

A report looks like this (an illustration, not a real bug):

```sh
hulk-smash <<'EOF'
notify-session exits 0 but types nothing when the note path contains a space
repro: notify-session t5 --wake "/tmp/a b/inbox/n.md"  ->  {"status":"submitted"}
expected: the pointer in t5's prompt; actual: nothing arrives (hc read t5 shows an empty composer)
seen in: llmsend 3f2a1c9, while testing the mail watcher
EOF
```

The first line is the title. Give Hulk what it needs to reproduce without asking:
the exact command, the actual output (paste it), what you expected, and the file and line
or commit you saw it at. `hulk-smash` adds your project, branch, commit and host itself.
Options: `--title`, `--priority high|urgent`, `--from NAME`, `--no-wake`. If the command is
not on your PATH yet (your shell started before Hulk existed), use
`~/Code/hulk/bin/hulk-smash`. On a machine where Hulk is not installed, run it on Hulk's
host over ssh and name your project, since it cannot infer it there:
`ssh HULK_HOST '~/Code/hulk/bin/hulk-smash --from PROJECT' <<'EOF' ...`. The fleet brief
names the host.

## When Hulk sends a fix back

Hulk fixes the bug in its own worktree and delivers it one of two ways:

- **Direct:** your project had no live agent, a clean tree and an unmoved branch, so Hulk
  fast-forwarded it. You will just see the commit.
- **Pending:** a note `HULK FIX bugfixN: ...` arrives in your inbox, `bugfixN.diff` appears in
  your project root, and the fix is recorded as `refs/hulk/pending/BRANCH/N`.

To take a pending fix, run the apply command printed in the note (the gate's refusal
prints it too), then the project's full suite:

```sh
git cherry-pick refs/hulk/pending/BRANCH/N         # a fix of one commit
git cherry-pick BASE..refs/hulk/pending/BRANCH/N   # a fix of several commits; the note gives BASE
# or, either way: git am -3 bugfixN.diff
./test
```

Cherry-picking the ref alone applies only the last commit of a fix of several commits,
so use the command as printed. Until the fix is in, the commit gate refuses commits on
that branch. Deleting `bugfixN.diff` does not unblock it: git checks whether the fix is in
the code (the fix commit, a patch-identical commit, or the commit you are making). Once
git sees it, the gate retires the ref and moves `bugfixN.diff` to the Trash itself.

If you disagree with a fix, or applied it with deliberate changes, tell Hulk why
(`hulk-smash` or a note to `~/Code/hulk/inbox`). Hulk closes the fix with
`hulk-audit --close`, which retires the ref. Until then the gate refuses every commit on
that branch; `ALLOW_PENDING_BUGFIX='your reason'` lets one commit through. Never delete
Hulk's ref to get past the gate: Hulk audits every fix, re-files dropped ones and reports
them to Peter.

## Common mistakes

| Mistake | Instead |
|---|---|
| "This failure is pre-existing, unrelated to my change." | Identify the owner and route the evidence. Use Hulk for incidental bugs outside your current work. |
| A bug report with no repro ("tests are flaky somewhere") | The command, its output, expected versus actual. |
| Handing Hulk a bug in your own current change | Fix your own change; Hulk bounces those back. |
| Deleting `bugfixN.diff` to unblock a commit | Apply the fix; the gate checks git, not the file. |
| `git cherry-pick refs/hulk/pending/...` for a fix of several commits | Run the apply command the note prints (`BASE..ref`). |
