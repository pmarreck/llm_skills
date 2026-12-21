---
name: erect-agent-stack
description: Start or rejoin a project's persistent coding agent in Herdr, preserving its directory, agent identity and conversation context. Use when asked to spin up an agent, restore an exited project agent, or establish a recipient for a cross-project handoff. Default to Claude for a new agent; preserve the backend when restoring one.
metadata:
  tags: "erect-agent-stack, skill, agents, Herdr, Codex, Claude, launch, resume, delegation"
---

# Erect agent stack

Use Herdr App and `hc` for current project-agent work. Consult
[herdr-runtime](../herdr-runtime/SKILL.md) for the matching installed manual
and server identity. Use the TUI procedure only for an explicitly requested
legacy session.

Herdr is the default project-agent multiplexer (Peter, 2026-09-10). Keep one
project per named space unless Peter requests another layout. This workflow
is shared by all agent clients.

The standard project layout has an `AI` tab for the agent and a `CLI` tab with
a shell in the project directory. The launcher names both when creating a new
workspace. Preserve extra/custom tabs. During an explicitly requested cleanup,
numeric default labels may be replaced only after inspecting their processes;
tab order does not establish which one is the agent. When restoring into two
shells, select the unique single-pane `AI` tab, not an arbitrary matching cwd.

The dotfiles executable `erect-agent-stack` implements this Herdr workflow.
Use it for routine launches and reuse; use native controls below for inspection
and exceptional cases. tmux is only for explicitly requested legacy work.

## herdr-core

Project agents run in herdr-core (`hc`), the runtime behind the Herdr
desktop and phone apps. The `erect-agent-stack` command defaults to herdr-core
even outside an hc terminal (Peter, 2026-12-02). It:

- reuses the project's live agent (an agent terminal whose folder is the
  project; shells are not agents), refusing two and never relaunching a
  blocked one;
- otherwise applies the same launch rules (saved exact ID by default;
  `--fresh`, `--continue` or `--resume` explicitly; never a guess) and starts
  the agent in the project's Herdr app space: a new `AI` tab in the space for
  that folder, or a new space with `AI` and `CLI` tabs. Without an app window
  it uses `hc run --bg --no-parent`. The terminal is labeled `project`,
  `backend` and `session`;
- saves a resume's ID as the record's `requested_session_id` (and reports it
  as `session_id` with `--json`); herdr-core reports no native ID, so the
  record stays `unconfirmed`. `--note` only says the durable note is the delivery.

Either path refuses (exit 69) to launch while the project's agent is live on the
other server, since that would resume a second copy of one conversation; from the
TUI it also refuses when herdr-core cannot be asked. Codex always starts with
`--no-daemon`, so a shared app-server cannot lend it another terminal's identity.
Without an app window the agent gets fresh `herdr.space`/`herdr.tab` labels and
`--keep`, so the app adopts it as a space when it next opens.

Set `ERECT_BACKEND=tui` for an explicitly selected legacy TUI session. Inspect
with `hc ls`, `hc get T`, `hc read T` and `herdr-app ls`; never set `HERDR_ENV`
or `HC_TERMINAL_SOCKET` by hand. Move an agent from the TUI with dotfiles
`herdr-move-to-core`.

## CLI

```bash
erect-agent-stack --latest-context --json "$project_dir"
erect-agent-stack --dry-run --json "$project_dir"
erect-agent-stack --resume-latest --no-attach "$project_dir"
erect-agent-stack --no-attach "$project_dir"
erect-agent-stack --agent codex --resume "$session_id" --no-attach "$project_dir"
erect-agent-stack --agent claude --fresh --no-attach "$project_dir"
```

Read `erect-agent-stack --help` for the installed options. A live matching agent
is always reused, even with `--fresh`. Otherwise it resumes the saved exact ID.
`--resume-latest` resolves the newest exact native conversation and preserves
its harness. LLMsend uses this mode for project delivery. An ambiguous or
unavailable result leaves the durable note pending.
For new Claude conversations, the selected default is Opus 5.5
(`claude-opus-5-5`, selected 2026-09-24), unless the owner explicitly requests
another model. The helper has no model option: it starts Claude with the
user's Claude `model` setting, so it launches Opus 5.5 only when that setting
selects it. Otherwise launch natively (see Launch) and pass the model to Claude
after `--`, as `-- --dangerously-skip-permissions --model claude-opus-5-5`;
then run `erect-agent-stack --json --agent claude "$project_dir"` once while
the agent is live so the helper records its session ID for later resumes.
Verify the installed client supports that model. Do not silently fall back,
upgrade the pin on a schedule, or change a running/restored conversation's
model merely to apply a new-conversation default.
On first adoption, explicitly select `--fresh`, `--resume ID`, or `--continue`;
absence of this helper's record does not prove absence of older conversations.
`--continue` selects the weaker last-in-directory behavior. No speculative fresh
fallback occurs. Specify the known backend for a previously unrecorded agent.

Launch records live under `${XDG_STATE_HOME:-$HOME/.local/state}/erect-agent-stack`
(override `ERECT_STATE_DIR`); `--json` reports the exact file, backend, pane,
workspace and native session ID. They contain no credentials. Refresh a record
by invoking the helper while the agent is live if its ID arrived after startup.
Missing/ambiguous identity requires inspection rather than a guessed resume.

`--dry-run` performs discovery only, without creating workspaces, state, focus
changes or input. `--focus` explicitly selects the resulting workspace;
automation otherwise leaves focus alone. `--checker` sets `MFIC_ROLE=checker`
only in a newly created workspace's environment.

`--note PATH` takes an already-written project `inbox/*.frontmatter.md` note
and emits a human notification. It never types into an agent prompt. The old
`--ping` is retired; apply the `llmsend` wake workflow when a terminal wake is
needed. The helper leaves trust/login dialogs untouched and reports unready
startup; inspect and answer only the authorized project-trust case below.

### Find the newest saved context

Before choosing a fresh backend for a project with uncertain history, run:

```bash
erect-agent-stack --latest-context --json "$project_dir"
```

This mode is read-only and does not require Herdr. It inspects bounded native
metadata and transcript edges for Codex, Claude Code, Grok Build, Gemini, and
Antigravity CLI.
It does not launch, resume, reindex, use the network, create a helper record, or
read message bodies into its output. Without `--json`, success prints only the
canonical backend name: `codex`, `claude`, `grok`, `gemini`, or `agy`.

JSON reports the native session ID, conversation timestamp, source path,
evidence, provider status, warnings, and separately excluded child sessions.
Treat `status: "found"` and exit 0 as the only automatic-resume result.
`none` exits 1, an exact latest-time tie is `ambiguous` and exits 69, and an
unreadable store or newer unavailable native record is `incomplete` and exits
74. Never turn `none`, `ambiguous`, or `incomplete` into an implicit fresh
launch. `none` is evidence for Peter's explicit fresh choice, not permission
to choose a backend on his behalf.

The result uses native conversation times rather than file mtimes. It accepts
Codex root sessions from CLI, editor, and exec sources; reports Codex, Claude,
and Gemini child sessions without selecting them; checks Grok native summaries
against its search index; and requires exact cwd or native hash evidence. A
similarly normalized, hyphenated, underscored, copied, or moved path is not a
match without native relocation metadata.

## Legacy TUI procedure

The following steps apply only to an explicitly requested legacy TUI session.

### Discover and reuse

1. Except for `--latest-context`, verify `test "${HERDR_ENV:-}" = 1`. If absent, stop terminal orchestration
   and ask to resume inside the intended Herdr session. Do not manufacture the
   environment marker or target another client's focused session.
2. Read `herdr --skill` completely for the installed CLI's contract. Use
   command-group help or `--help`, never bare `herdr` (which attaches the
   TUI), nor a mutating command with omitted arguments as a discovery probe.
3. Resolve bare names under `$HOME/Code`, supplied paths as-is; confirm the
   directory exists. This skill does not scaffold missing projects.
4. Read `herdr workspace list`, `herdr agent list`, and candidate
   `herdr pane list --workspace ID` results. Match canonical cwd as well as
   label/name. A basename alone is insufficient. Resolve ambiguous matches
   with Peter rather than guessing.

A shared provider app-server can inherit another client's `HERDR_PANE_ID`.
Before repairing identities, cross-check `pane process-info`, the native
conversation ID and its recorded project directory. A terminal title, saved
`agent_session`, or inherited pane ID alone is insufficient evidence. Use
explicit verified pane IDs; do not relabel a wrong conversation as the project
it was supposed to resume. Preserve clients while separating mistaken mirrors.

Prefer project basename for workspace label and agent name. Herdr agent names
must match `[a-z][a-z0-9_-]{0,31}` and be unique; record any necessary alias.
Names are live handles, not durable conversation IDs, and clear on agent exit.

| Observed state | Action |
|---|---|
| Matching live agent | Reuse; do not launch a second writer or change its context. |
| Existing workspace, confirmed idle shell | Start there; preserve workspace/tab. |
| Existing workspace, occupied/ambiguous pane | Inspect; use a confirmed spare shell or ask before replacing anything. |
| No matching workspace | Create one at the project root without taking focus. |

### Context and kickoff

Write the durable kickoff note first using `llmsend`. Include accepted
decisions, current implementation versus remaining work, tests, reply
destination and permission boundaries. A live recipient receives the note,
not a replacement agent.

For restoration, preserve the last backend and resume the exact native
conversation ID when known. Inspect Herdr `agent_session` metadata and saved
snapshot/handoff. If only last-in-directory continuation is available, verify
cwd and report that weaker identity guarantee. Never silently replace a failed
resume with fresh context. A genuinely new project agent starts fresh; avoid
accidental continuation through a shell wrapper.

### Launch

When a new project workspace is needed:

```bash
herdr workspace create --cwd "$project_dir" --label "$project_name" --no-focus
```

Parse the returned `.result.root_pane.pane_id` and workspace ID. Use those exact
handles, never sidebar positions or another client's focus. Confirm the pane
is at an interactive shell before starting an agent. Give the workspace the
standard layout the helper creates: `herdr tab rename "$tab_id" AI` for the
root tab, and `herdr tab create --workspace "$workspace_id" --cwd "$project_dir"
--label CLI --no-focus` for the shell tab.

Use Peter's requested backend, otherwise the existing backend on restoration,
otherwise Claude. Discover installed native options with `--help`. Use native
unrestricted mode per Peter's standing launch instruction, within task scope:

```bash
herdr agent start "$project_name" --kind claude --pane "$pane_id" -- --dangerously-skip-permissions
# Codex: --kind codex ... -- --dangerously-bypass-approvals-and-sandbox
```

Pass resume/model/permission arguments after `--`, using installed CLI syntax.
Do not require API-key variables when the client already has a subscription
login. Inspect actual authentication failures. Herdr remote access does not
require starting a separate provider remote-control daemon.

`agent start` waits for readiness. Timeout or `agent_not_ready` does not prove
the process failed to start. Inspect `agent get` and `agent read` before
retrying. Peter authorizes accepting a trust prompt for the explicitly requested
project after verifying cwd and actual displayed choices. Do not match entire
prompt wording, blindly press Enter, or approve unrelated dialogs.

### Deliver and verify

The inbox monitor may already have started work. Inspect before sending a
duplicate prompt. If an authorized wake is needed, follow `llmsend`'s
empty-prompt inspection and use:

```bash
herdr agent read "$project_name" --source recent-unwrapped --lines 40
herdr agent prompt "$project_name" "Read the kickoff note at $note_path and begin the assigned work."
herdr agent get "$project_name"
```

Use Herdr's agent API rather than recreating tmux/Kitty keystroke recipes.
Readiness, queued input and `done` alone do not prove the note was read; seek
acknowledgement or observed reading/action on that specific note. Inspect and
report blocked/unknown states.

Record workspace label/ID, pane ID, canonical cwd, backend and native session ID
when available in the existing launch snapshot/handoff. Report reuse, resume
or fresh launch accurately. Herdr topology is not a backup of transcripts.

Do not stop the Herdr server, move existing panes, close unrelated workspaces
or steal focus during a background launch.
