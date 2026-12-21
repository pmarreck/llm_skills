---
name: planning-work
description: Use the plans CLI to record and rate ideas, decide which work merits a checkbox, and manage PLAN.md. Use for triage, editing, validation, migrations, handoffs and commits that touch PLAN.md.
metadata:
  tags: "planning-work, skill, planning, plans, PLAN.md, tasks, triage, tags, priorities, backlog"
---

# Planning work

Keep ideas and near-term commitments in the same PLAN.md. Reserve open
checkboxes for work you definitely expect to finish in the near future.
Use plain bullets for prospective, lower-priority, deferred or shelved work.
Run `plans` for commitments and `plans --ideas` for plain bullets. Keep enough
context to make a later decision without repeating the investigation.

Use `plans` as the default interface for `PLAN.md`. Use
`plans add`, `plans promote`, `plans demote`, `plans edit`, `plans finish`, and
`plans validate` for routine changes and checks. The shared executable is
at `bin/plans` in the skills checkout.

Scope: apply this to the planning work you were asked to do. Do not migrate
other projects' plans unrequested. Where a project already has a canonical
home for any of the kinds below (a plan kept elsewhere, an Obsidian or business
plan, an existing ADR or context directory), use that home instead of creating
a competing one; the table names the default only.

| Content | Home |
|---|---|
| Ideas, open commitments and recent completions | `PLAN.md` |
| Completed items, retired verbatim with their section path | `docs/PLAN_LOG.md` (append-only) |
| Background, evidence and design notes an open item needs | `docs/plan_context/<topic>.md`, linked from the item |
| Durable lessons that outlive any one item | project `MEMORIES/` (see the `memories` skill) |
| Decisions bound to specific code paths | the project's ADR log, if it keeps one (optional) |
| Purpose, scope and non-goals | `INTENT.md` |

## Decide what to work on

- Record a new observation or planned task as a plain bullet by default.
  Say what would justify promoting it, such as a second incident, a measured
  slowdown or a cheaper way to verify the behavior.
  Bullets can stay on file indefinitely.
- Before promoting an item, ask whether you definitely expect to finish it
  soon. An important long-term goal can stay a plain bullet while its next
  concrete step gets a checkbox. Use your judgment. Ask the owner only
  when their judgment is critical, such
  as choosing between product directions or accepting a material risk.
  Honor explicit holds, budgets and action-specific approvals.
- Compare the harm and frequency of deferring the work with what it would
  displace today and what it would cost to maintain. Prefer a cheap check
  covering a class of failures when it protects the same behavior. Preserve
  required coverage. Rare severe failures can still merit immediate work.
- When a commitment is genuinely deferred or loses priority, use
  `plans demote --id ID` to remove its checkbox. Record why the priority
  changed and keep the original ID. Never quietly demote a direct request,
  hide blocked work, reclassify items just to silence a reminder or promote
  ideas to stay busy. Changing a parent leaves each child's commitment intact.
- Every agent is responsible for the whole plan, including old or forgotten
  items and those recorded by earlier sessions. Never dismiss an item as
  another session's queue. Report it as done (with its commit), still open,
  or demoted (with the reason).

## Rate every item

Estimate all four dimensions when recording or reviewing an item. Use
`--ratings 10,5,3,1` in the following order or use the individual flags.
These are ordinal estimates. A single calculated priority would hide tradeoffs.

| Key | What to estimate | Scale |
|---|---|---|
| `impact` | Cost of leaving the problem unresolved when it occurs | 1 low (minor friction), 5 medium (lost work or significant workaround), 10 high (critical failure or data loss) |
| `exposure` | Frequency under real usage | 1 low (exceptional), 5 medium (occasional), 10 high (routine) |
| `upfront` | Cost to implement, review, test and deploy today | Integer 1–10, from a localized edit through a multi-system change. Keep agent-hours in `ETC`. |
| `carrying` | Continuing cost of tests, runtime, maintenance and support | Integer 1–10. Use 1 for negligible overhead, 5 for recurring upkeep, 10 for persistent drag on a frequent workflow. |

For impact and exposure, low, medium and high normalize to 1, 5 and 10.
Estimate recurring costs over a representative year. A minute on the critical
path at 60 runs per working day and 250 days per year adds 250 hours per year
for as long as the test runs. Distinguish machine time from developer waiting.
Record measurements and assumptions in context when they affect the decision.

Expect tooling and models to improve. For deferrable work, consider whether
halving implementation effort in a year changes the decision. Weigh that
saving against a year of exposure. Keep today's estimate honest and revisit
it when capabilities or evidence change. Recurring costs can outlive the
initial implementation by years.

## PLAN.md format

- A `# PLAN` title and a short preamble before the first `##` section (lint
  default: at most 5 lines), for example pointers to the log and the context
  directory.
- Section headings ordered by priority. Lint accepts headings of any level.
- Each item occupies one line. Use `- text` for an idea, `- [ ] text` for
  open work and `- [x] text` for a completion. Indent children one tab per
  level. Lint accepts any deeper indentation.
- Put metadata at the end of the item in one parenthesized list of unquoted
  `key: value` pairs separated by `, `. Use each key once and reserve the
  literal comma-space for separating pairs. Put longer prose in a context
  file.
- `id` is required for every new item. Use `plans add` or generate a compact
  UUIDv7 with `uuidv7`. Keep the ID when editing. `plans validate` also
  reports legacy items that still need IDs.
- `context` links to a file relative to its PLAN.md or to an HTTP(S) URL.
  Use Markdown links or bare HTTP(S) URLs for other links in item text.
- `done` is required on checked items. Use `datetime --rfc3339` for new
  completion times.
- `commit` records the Git commit that delivered the work or is being tracked.
  Use a full or unambiguous abbreviated hash, such as `commit: 0cb48e9`.
- `blocker` records what prevents progress. Use `SCS review` for review by
  the Senior Construct Swarmlord. SCS replaces BDFN. You can also name an
  agent or project or give the reason in English. Clear the blocker when it
  is resolved.
- `tags` is a space-separated list of hashtags. Hyphens are allowed inside
  tags. `ETC` is a nonnegative number of estimated agent-hours to completion.
- Keep each item on one line. Put longer notes in `docs/plan_context/` and
  link them via `context`. Keep prose paragraphs, block quotes and fenced
  code out of the list.
- **Completed questions must carry their answers.** When an item records a
  question from the owner, retain the question (or its recognizable subject)
  and append a concise `Answer: ...` on that same checked-off line. Include the
  actual conclusion and any qualification that changes its meaning. “Answered,”
  “discussed,” a chat reference or a link alone is insufficient. For a long
  answer, keep the useful summary inline and link the detailed explanation or
  evidence in `docs/plan_context/`. The owner must be able to review completed
  questions without searching conversation history. If the question remains
  unresolved or awaits a decision, leave it open and record what is missing;
  do not invent certainty just to close it. Preserve the question, answer and
  detail link together when retiring it to `docs/PLAN_LOG.md`.

Example:

```markdown
- Reconsider indexing stdin if callers need random access. (impact: 5, exposure: 1, upfront: 7, carrying: 4, id: 019a2749000070008000000000000002)
- [x] Can the decoder consume stdin? Answer: Sequential input works. Random access requires a seekable source. (impact: 5, exposure: 10, upfront: 2, carrying: 1, context: docs/plan_context/input-modes.md, done: 2026-12-04T14:17:36.275021030-05:00, commit: abc1234, id: 019a2749000070008000000000000001)
```

## Execute open work continuously

Only open checkboxes are standing work to complete as soon as possible, including
overnight, without sacrificing correctness, performance, testing or other project
values. No separate overnight approval is required. A milestone is a checkpoint;
it does not end work when actionable items remain.

Clock, bedtime and wake-time notices are informational context about the owner's
availability. They never imply an agent sleep/wake schedule. Human biological
rest requirements do not suspend actionable agent work.

Before voluntarily ending a turn, review the open items in priority order:

1. If an item needs no owner decision, work on it. If a missing detail is easily
   reversible, choose reasonably, record the assumption and proceed.
2. If an item truly needs the owner's judgment, record the precise question and
   affected dependency; continue independent items. A question on one item is
   not a project-wide stop. Do not request approval already given.
   Where the owner has chosen email for decisions, send the question once
   from the verified project mailbox as well as asking in chat. Include the
   item ID, context, options, recommendation and scope so a reply makes sense
   in a fresh session. Record delivery evidence or a pending send privately.
   Check the existing thread before retrying. Keep the owner's address, mail
   IDs and quoted messages out of public project records.
3. Stop when no actionable work remains, every remaining item is genuinely
   blocked, the owner explicitly stops/pauses work, or an actual execution or
   resource limit prevents progress. Report the specific blocker or limit and
   checkpoint the next action. Do not describe the owner's absence, bedtime or
   a completed milestone as a blocker.

Explicit holds, budgets and action-specific approval requirements remain in
force. Keep shelved ideas separate from actionable work. A checkbox does not
authorize irreversible external actions or manufacturing new tasks to stay busy.
Guidance cannot restart a terminated client; durable checkpoints support an
existing authorized restart mechanism without pretending a scheduler exists.

## Scripts

The helpers use LuaJIT and POSIX calls and print usage with `--help`. The
editing and linting helpers take a plan path and default to `PLAN.md` in the
current directory.
Supported inputs are readable ordinary files, or symlinks to them, with no
concurrent writers. Writes follow symlinks: the link stays and its target is
replaced, keeping the target's permission bits.

- `plans [list | show] [--open | --ideas | --done | --closed | --completed | --all] [PLAN.md]`
  lists the nearest plan from your current directory or an explicit file. It
  defaults to open items. `--done` and `--closed` show completed items still in
  the plan. `--ideas` shows plain bullets. `--all` includes all three states.
  Pass `docs/PLAN_LOG.md` to view retired work.
  A parent outside the filter appears as a context line if a child matches.
  TTY output uses color and UTF-8 markers where available. Redirected
  output uses Markdown lines and retains the text's original UTF-8.
  The executable is available as `bin/plans` in the shared skills checkout.
- `plans --id ID` and `plans show --id ID` look up an item by literal
  substring. Both include all states unless you specify a
  status filter.
- `plans --missing-ids` filters to items without an ID field. It defaults
  to open items like other list filters. Add `--all` to include every state.
  `plans --ideas --count` counts ideas separately. `--count` includes matching
  nested items and breakouts. Headings, blank lines, and context-only parents
  do not count.
- `plans list` accepts `--blocked` or `blocked`, `--filter REGEX` (an `rg`
  expression), and `--filter-tags '#tag-one #tag-two'` or `filter-tags`.
  Tag matches are ranked by how many requested tags they contain. Ties keep
  plan order. `--added-at` prefixes each item with its UUIDv7 timestamp or
  `UNKNOWN`. `--stale` groups open items aged 7 to 27 days and open items at
  least 28 days old. `--stale YYYY-MM-DD` selects open items added before that
  local date. Items without a valid ID have no known age. Tag and stale
  views print matching rows in ranked order. Terminals get underlined OSC 8
  links and color for recognized metadata keys. Context paths are linked at
  display time relative to the plan that contains them, including legacy
  items. Plain output preserves the source text.
- `plans add TEXT` (aliases `insert`, `new`) and `plans propose TEXT` create
  a plain idea with an ID. For an immediate commitment use
  `plans add --open 'Restore the missing output' --ratings 10,5,2,1`.
  `--sub` or `--subheading` creates a section. `--existing-sub` or
  `--existing-subheading` requires one section matching a literal search.
  Use `--tags`, `--context` and `--meta` to set metadata. `--meta` accepts a
  JSON object with string values such as `'{"blocker":"SCS review","ETC":"1.5"}'`
  or a suffix such as `'(blocker: SCS review, ETC: 1.5)'`.
- `plans promote --id ID` adds a checkbox. `plans demote --id ID` removes an
  open checkbox. Both also accept `--filter TEXT`. Each changes one item
  and preserves its identity. Finish only open work.
- Use `--impact`, `--exposure`, `--upfront`, `--carrying` or `--ratings` on
  add, propose, edit, promote or demote. Quick capture marks estimates still
  unknown with `?`. Rate these before promotion. New commitments require
  all four ratings. Use `plans --all --unrated` to find gaps and
  `plans edit --id ID --ratings 5,1,4,2` to rate without retyping the item.
- `plans finish` (`complete`), `plans edit` (`update`) and `plans delete`
  (`drop`) accept `--id ID` or `--filter TEXT`. Both selectors use a literal
  substring for legacy compatibility and need exactly one matching row.
  `finish` checks the row off, stamps it and clears its blocker. `edit` takes
  replacement text and the same metadata options as `add`. An explicit
  replacement suffix replaces optional metadata and preserves ratings, ID and
  existing completion time unless a new completion time is supplied.
  `delete` keeps a
  private recovery copy and moves nested children up. Use `--file PATH` to
  target a specific file.
- `plans add-missing-ids [--dry-run] [--count] [PLAN.md]` assigns compact
  UUIDv7 IDs to ideas and checkboxes in the selected file. It prints
  the changed lines with line numbers. It uses the recorded completion
  date for checked items. For open items, one unambiguous past date in the
  text can approximate when the item was added. It recognizes ISO, year-first
  slash, and US slash dates. It skips dates found only in paths, URLs, or
  inline code, as well as deadlines and conflicting dates. Date-only values
  use local midnight. When a time and supported zone are recorded, they are
  preserved.
  With no usable date, it uses the current time. The report on stderr
  identifies the items that used completion or inferred dates. Review
  those dates in `--dry-run`, which previews lines without allocating IDs.
  `--count` limits stdout to the number of affected rows. Existing ID fields
  stay in place, including malformed values, which `plans validate` can flag.
- `plans validate` rejects invalid ratings and partial sets of fields.
  It warns about quick captures and legacy entries without estimates. Use
  `plans validate --strict` to require four ratings on every item, including
  completions. Both check item format, metadata, IDs, relative paths and
  HTTP(S) URLs in the selected plan and child `PLAN.md` files. Child discovery
  uses `fd`, respects ignore rules, skips hidden directories and leaves
  directory symlinks untraversed. When the selected plan is in `~` or
  `~/Code`, discovery checks only immediate child directories. Start from a
  project plan to check its descendants. An explicitly selected plan can be
  inside an ignored directory. Use `--no-breakouts` to validate the selected
  file alone. Diagnostics include the source file and line. URL checks use
  `curl`, write commands use `uuidv7` and `datetime`, and JSON metadata uses
  LuaJIT's `lua-cjson` module.
- For a breakout, put a relative link such as `[project plan](repo/PLAN.md)`
  in an open checkbox. Only open checkboxes can pull in a child plan.
  `plans` also recognizes a directory name that uniquely identifies a child
  plan. Explicit links take priority. Each child plan is expanded once,
  with the same status filter. Use `--no-breakouts` for the selected file alone.
- `scripts/plan-unwrap [--check] PLAN.md` joins hard-wrapped continuation lines
  into their list item. `--check` exits 1 when anything is wrapped. Fenced
  blocks and prose are left alone for a human or agent to relocate.
- `scripts/plan-retire [--keep N] [--log PATH] [--date YYYY-MM-DD] PLAN.md`
  moves completed items, with their whole nested subtree (blank separators
  included), to the log (default `docs/PLAN_LOG.md` beside the plan), keeping
  the `N` most recent (default 10). A completed parent with completed children
  is one item. A completed item with an open or idea descendant is reported as blocked
  and stays. Each retired line gains its section path:
  `- [x] [Section › parent item] text`.
  Safety: a log that resolves to the plan itself (same path, alias or symlink)
  is refused before anything is written; hardlinks are not detected. Only a
  log that does not exist starts empty; a log that exists but cannot be read
  stops the run with both files untouched. Every
  write is checked and goes through a unique temporary file and a rename. The
  log is written and synced before the plan is replaced, so a failure never
  drops completed items: before the log lands both files are untouched, and
  after it lands a retry may duplicate entries but never lose them. Exit 1 on
  an I/O failure, 2 on a usage error. Do not run two instances on one plan at
  once; the last rename wins.
- `scripts/plan-lint [--max-bytes N] [--max-done N] [--max-preamble N] PLAN.md`
  exits 1 and prints `file:line: kind: text` for every line that is not a
  heading, preamble, blank, one-line idea or checkbox. It also fails when the
  preamble exceeds `--max-preamble` lines (default 5), the file exceeds
  `--max-bytes` (default 65536), or more than `--max-done` completed items
  (default 10) are retirable. It counts exactly what `plan-retire` can move,
  so `plan-retire --keep N` always satisfies `plan-lint --max-done N`.
  `--classify` prints each line's kind for debugging.
- `scripts/plan-lint --stats PLAN.md` prints one JSON line of counts and
  exits 0: `open` (top-level open items), `open_nested` (open steps beneath
  them), `ideas`, `ideas_nested`, `done_retirable` and `bytes`. The number of
  open items is deliberately not limited. A reminder (such as an agent hook,
  at most hourly) counts top-level open checkboxes only.

## Routine

1. Use `plans finish` to check and stamp an item. For an owner question,
   include the answer on the same line before marking it complete.
2. Before committing a PLAN.md change, run `plan-retire` and then `plan-lint`.
   Commit PLAN.md and `docs/PLAN_LOG.md` together.
3. If lint reports prose or a design note, move it to `docs/plan_context/`,
   `MEMORIES/` or the ADR log according to the table above. Do not delete it
   and do not fold it into a giant single line.

## Migrating a legacy PLAN.md

1. Commit or otherwise back up the current state first; migration rewrites the
   file.
2. Run `plan-unwrap` so each item is one line.
3. Run `plan-retire --keep 10` to archive completed items.
4. Run `plan-lint` and relocate each remaining violation: context and essays
   to `docs/plan_context/`, lessons to `MEMORIES/`, completed narrative to the
   log. Condense any open item whose line became a paragraph into a one-line
   task plus a context link.
5. Update pointers in other documents (READMEs, documentation guides, code
   comments) that referred to moved sections.
6. Convert completion stamps using their recorded offsets. Preview missing IDs
   with `plans add-missing-ids --dry-run` and assign them with
   `plans add-missing-ids`. Record when migration assigned an ID to an item of
   unknown age. Run `plans validate --no-breakouts` on the migrated file.

## Control

`plan-lint` is the mechanical check. A project can call it from its test suite
or a pre-commit hook to make the format blocking. It checks shape, not
content: it cannot tell whether an item is still relevant. That judgment stays
with the person or agent maintaining the plan.
