---
name: herdr-runtime
description: Use Herdr App and herdr-core (hc) to inspect or coordinate terminals, agents, panes, layouts, and notifications. Use when working with the desktop or mobile app, headless hc, or an explicitly requested legacy TUI session.
metadata:
  tags: "herdr-runtime, skill, Herdr, hc, terminals, links, notifications, clipboard"
---

# Herdr runtime

Use Herdr App and `hc` for current project-agent work on every platform. Start
with the installed manual for the surface you are using. Each inventory
describes its own server.

| Target | Read first | Use for |
|---|---|---|
| Herdr desktop/mobile terminal or headless herdr-core | `hc --skill`; `hc --version` | Terminal and agent identity, lifetime, state, logs, and coordination. Discover with `hc ls` and `hc get <terminal>`. Use `hc schema` for the installed RPC methods. |
| Herdr desktop window | `herdr-app --skill`; `herdr-app commands` | Spaces, tabs, panes, window commands and layouts. Read `~/.config/herdr-app/AGENTS.md` and the installed generated API types before editing mods. Use `herdr-app ls` or `status` to inspect the open window. |
| Legacy keyboard/terminal Herdr TUI | `herdr --skill`; `herdr --version` | An explicitly targeted legacy session. Check that the caller is in its intended TUI context before issuing controls. |

[Herdr's modern guide](https://herdr.dev/guide/) points to the installed app
guide and [herdr-core manual](https://herdr.dev/core/). The site's
[`llms.txt`](https://herdr.dev/llms.txt) and [`agent-guide.md`](https://herdr.dev/agent-guide.md)
described the legacy TUI when checked on 2026-11-30. Prefer the installed
reference for version-specific behavior. See [the upstream documentation
report](https://github.com/herdrdev/herdr/issues/6283) for the index status.

Review after: **2027-02-28**. Recheck the installed guides and upstream index.

### Sharing files with a remote desktop

In Codex terminal messages, put the full absolute path on its own line for
files a person should open. Keep it visible and free of trailing punctuation.
Codex 0.173.0 can underline a Markdown label for a `file://` target while
omitting the destination from the terminal stream. Herdr cannot recover a
missing target. A visible path lets Herdr detect the file directly. Cmd-click
the path on macOS or Ctrl-click on Windows and Linux. Use ordinary links for
HTTP and HTTPS.

For HTML shared through the Mac remote file handler, prefer a self-contained
page. Test a copy in an otherwise empty directory. Images chosen by JavaScript
can work on the source machine and disappear when only the page is copied.

Before changing anything, match the requested machine and its project root,
then check the exact terminal and foreground process. An app space label, an hc
terminal address, a legacy pane ID and a provider's conversation UUID are
different identities. Close, move or restart a terminal only within the
authorized scope. For persistent project launch or migration, use
[erect-agent-stack](../erect-agent-stack/SKILL.md), preserving the native
conversation and checking that it has only one live writer. The installed core
manual requires Codex's `--no-daemon` for the ordinary hc launch so tool
commands run under the correct terminal identity.

For inbox signaling, use the `llmsend` skill. Separate the durable
file, a human-facing app notice, model context on the next ordinary turn, and
a new model turn. `hc send` types and submits terminal input. A draft wait
does not make it a native notification channel. An app mod can display a toast
or badge, while native Codex delivery needs the app server that actually owns
the loaded thread. Check the installed APIs and the user's current wake policy
before choosing an integration. A status report, UI alert or accepted send
does not establish that the recipient read the note.
