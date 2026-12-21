# llm_skills

[![Mechatron Prime CI](https://img.shields.io/endpoint?url=https%3A%2F%2Fthelio-nixos.tail66c90.ts.net%2Fbadges%2Fllm_skills.json&style=for-the-badge)](https://thelio-nixos.tail66c90.ts.net/mechatron-prime/)

Teach [Claude Code](https://docs.claude.com/en/docs/claude-code/overview)
and [Codex](https://developers.openai.com/codex/skills/) your workflow once
and reuse it across projects. Install the skills from one checkout, then
edit a procedure in one place for both agents. For example, from this
checkout you can give Codex a repeatable README review in two steps.

```sh
./install --codex
```

Then ask Codex in a project with a README.

> Use $writing-documentation to review the opening. What can I do with
> this project, and what example would prove it?

This repo is the canonical home for general-purpose skills that aren't
tied to any single project. Project-coupled skills (skills whose job IS
to document one specific tool's protocol or workflow) live in their own
project's repo and are symlinked in.

For Codex compatibility, link the entire project-coupled skill directory and
keep `SKILL.md` as a real file in the target. Codex 0.146 follows the directory
link but ignores a symlink used only for `SKILL.md`.

## Install

```sh
git clone https://github.com/pmarreck/llm_skills.git
cd llm_skills
./install
```

The default installer links this physical repository to
`$HOME/.claude/skills`. It describes its plan before prompting, backs up a
displaced path, and is idempotent.

Current Codex releases discover personal skills under
`$HOME/.agents/skills` and follow skill-directory symlinks. Install the same
physical repository for Codex with:

```sh
./install --codex
```

That mode links `$HOME/.agents/skills` directly to this repository. During an
upgrade from the pre-0.146 materialized-copy layout, it moves only legacy
`$HOME/.codex/skills/<name>` directories owned by this repository into a
recoverable `$HOME/.codex/backups/llm-skills-zero-copy.*` directory. Codex's
`.system` bundle and unknown local-only skills remain in place.

No synchronization hook is needed because Claude and Codex read the same
files. The retired `--sync` and `--from-hook` options fail with an explanation
instead of silently preserving the old architecture. The installer uses
portable Bash, Git, `find`, `ln`, `mv`, and `mktemp` forms supported on macOS
and Linux.

Other LLM coding harnesses (Gemini CLI, etc.) often follow the same
`~/.<harness>/skills/` convention; symlinking this repo may work for
them, depending on their discovery rules. The skills themselves are
plain Markdown with YAML frontmatter and are not specific to either Claude or
Codex.

## How skills work

Each skill has a real `SKILL.md` entry point under a named directory.

```
i18n/
  SKILL.md            <- the skill content, with name + description frontmatter
  SKILL.frontmatter.md -> SKILL.md
```

When the agent's context matches the skill's `description` trigger
(e.g. "user mentions translating a CLI"), the harness presents the full
content for the agent to follow. Skills don't execute on their own —
they're invoked, read, and applied as the agent's working memory for
that turn or task.

See Anthropic's [Skills documentation](https://docs.claude.com/en/docs/agents-and-tools/skills/overview)
for the full mechanism.

## Find guidance by tag

With the [frontmatter CLI](https://github.com/pmarreck/dotfiles/blob/master/bin/frontmatter)
and ripgrep installed, search this checkout or pass its directory explicitly.

```sh
frontmatter --search Elm --search WASM .
frontmatter --json --search performance --search timing .
```

Repeat `--search` once per tag. Exact matches ignore ASCII case and one
leading `#`. Results containing every tag come first. Partial matches follow
by decreasing number of distinct matches, with ties sorted by path. Quote
multiword tags. Search reads headers only. Native skill discovery still works
without either tool.

Keep the YAML `name` and `description` in a regular `SKILL.md`. Add
`metadata.tags` as a quoted comma-separated string with the skill name,
`skill`, relevant topics and common spellings. Create a relative alias with
`ln -s SKILL.md SKILL.frontmatter.md` inside the skill directory.

Give each companion document a `.frontmatter.md` filename. Use a short
description specific to the document. Include the parent skill, `reference`
and topic tags in its JSON header. Link to the canonical filename from the
skill. An older `.md` path may remain as a relative link for existing callers.

```markdown
---json
{"skill":"writing-elm","description":"JSON decoders and encoders","tags":["writing-elm","reference","Elm","JSON","decoders","encoders"]}
---
```

## Skills in this repo

### Cross-cutting workflow

| Skill | Trigger |
|---|---|
| [`deep-code-review`](deep-code-review/SKILL.md) | Auditing a codebase or major subsystem for quality + missed issues |
| [`capture-collaboration-evidence`](capture-collaboration-evidence/SKILL.md) | Proactively preserving artifact-backed cases of exceptional human-agent synthesis |
| [`dispatch`](dispatch/SKILL.md) | Dispatching background subagents for substantial parallel work with checkpointing |
| [`gather-project-intentions`](gather-project-intentions/SKILL.md) | Establishing project intent, migrating legacy overviews, clarifying goals, and recording substantial later directions |
| [`clarify-before-building`](clarify-before-building/SKILL.md) | Resolving consequential ambiguity in change requests, preserving decisions, and deferring interviews behind active work when appropriate |
| [`handoff`](handoff/SKILL.md) | Writing a session handoff document so a fresh agent can pick up the work with full purpose + intent |
| [`herdr-runtime`](herdr-runtime/SKILL.md) | Herdr App and `hc` for agent identity, terminal controls, layouts, and inbox notifications |
| [`i18n`](i18n/SKILL.md) | Any user-facing UI work involving translations, locales, `--lang`, RTL, or bilingual errors |
| [`memories`](memories/SKILL.md) | Curate, validate, consolidate, and promote durable shared/project memory lessons |
| [`optimize-guidance`](optimize-guidance/SKILL.md) | Compare absent, full and condensed guidance on actual agent work and token use |
| [`optimizing-wasm-floating-point`](optimizing-wasm-floating-point/SKILL.md) | Evaluate CoreMath for deterministic simulation, replay, Worth programs and SIMD with real workload measurements |
| [`performance-profiling`](performance-profiling/SKILL.md) | Timing, CPU time, retired instructions, wall-clock hang timeouts, complexity ratios, memory gates and hardware-qualified baselines |
| [`simulating-world-environments`](simulating-world-environments/SKILL.md) | Share sky and ocean lighting, simulate waves and vessel wakes, and verify waterlines, reflections and replay |
| [`writing-demos`](writing-demos/SKILL.md) | Compile the full product to browser WASM and verify visitor inputs against the native release |
| [`writing-documentation`](writing-documentation/SKILL.md) | Markdown entry points, substantial HTML guides and reports, JSON frontmatter and terminal readability |
| [`writing-frontend`](writing-frontend/SKILL.md) | Convert existing pages to Elm and build responsive, working demos with reusable controls, terminal behavior and browser checks |
| [`writing-html`](writing-html/SKILL.md) | HTML pages and web apps with deep links, browser history, favicons and rich link previews |
| [`writing-nix`](writing-nix/SKILL.md) | Authoring, packaging, debugging, or contributing Nix code with current ecosystem context |
| [`writing-rust`](writing-rust/SKILL.md) | Current Rust tooling, type-driven completeness, ownership and FFI boundaries |
| [`writing-lua`](writing-lua/SKILL.md) | Lua and LuaJIT scripting, including safe long-string delimiters for embedded text and generated code |
| [`writing-zig`](writing-zig/SKILL.md) | Version-aware Zig language, stdlib, build, testing, FFI and Nix dependency work |
| [`upgrading-zig-16-to-17`](upgrading-zig-16-to-17/SKILL.md) | Assess and qualify authorized Zig 0.16 to 0.17 migrations |
| [`writing-roc`](writing-roc/SKILL.md) | Current Roc syntax, compiler/platform version guards, pure-core design and tested examples |
| [`writing-bend`](writing-bend/SKILL.md) | Bend 2 affine types, executable-linked proofs, exact arithmetic, generated-JS/native embedding and tested examples |
| [`writing-elm`](writing-elm/SKILL.md) | Elm toolchain and offline Nix builds, domain modeling, decoder traps, interop and tested examples |
| [`writing-webassembly`](writing-webassembly/SKILL.md) | Wasm, WASI and WAT/WAST: WASI's capability model and missing temp directory, targets and runtimes, testing under Wasmtime, embedding untrusted Wasm, and CI-run examples |
| [`writing-webassembly-text`](writing-webassembly-text/SKILL.md) | Hand-written WAT with a converter as the only build step: WebAssembly 3.0 GC, SIMD, memory64, numerics without floats, text processing, data structures, arm64/amd64 lowering, engine portability, and examples tested in wasmtime and V8 |
| [`writing-lean`](writing-lean/SKILL.md) | Lean 4 programs and proofs: agent proof workflow, traps and breaking changes, axiom audits, offline Nix builds, cross-language proofs and CI-compiled examples |
| [`cross-platform-project-build-arch`](cross-platform-project-build-arch/SKILL.md) | Required Nix builds, target-separated outputs, host-specific PATH entrypoints, and complete application bundles |
| [`multi-implementation-contracts`](multi-implementation-contracts/SKILL.md) | Interchangeable cores, separately built ABI consumers, shared acceptance suites and canonical core/frontend mappings |
| [`app-data-formats`](app-data-formats/SKILL.md) | Portable JSON preferences, local state, JSONL event history and the PrintableBinary JSON value profile |
| [`universal-app-frontend`](universal-app-frontend/SKILL.md) | Existing desktop GPUI integrations, compatible packages, platform pitfalls and qualification |
| [`test-isolation`](test-isolation/SKILL.md) | Disposable test state, safe publication tests and a Linux read-only-filesystem execution gate |
| [`ship-it`](ship-it/SKILL.md) | Shipping work — commit/push, CI watch, tagged releases (named to avoid Claude Code's built-in `/ship`) |
| [`mechatron-ci`](mechatron-ci/SKILL.md) | Configure or audit a project for Thelio-hosted Mechatron Prime CI |

### Zig-specific

| Skill | Trigger |
|---|---|
| [`scaffold-zig-project`](scaffold-zig-project/SKILL.md) | Starting a Nix-first Zig project using the shared writing-zig contract |
| [`fix-zig-deps-hash`](fix-zig-deps-hash/SKILL.md) | `nix build` fails with zigDeps/zigDepsHash mismatch after `build.zig.zon` changed |
| [`llvm-guided-optimization`](llvm-guided-optimization/SKILL.md) | Optimizing Zig hot paths via LLVM IR after algorithmic gains are exhausted |
| [`zig-microbenchmarks`](zig-microbenchmarks/SKILL.md) | Compatibility route to performance-profiling and its Zig adapter guidance |

### Project-coupled (symlinked in from their home projects)

| Skill | Lives in | Trigger |
|---|---|---|
| `llmsend` | [`llmsend`](https://github.com/pmarreck/llmsend) (separate repo) | Coordinating project agents via durable inbox notes, application hooks and Herdr |

## Authoring a new skill

Two principles decide where a new skill lives:

1. **Cross-cutting** (applies across many projects, owned by none) → in
   this repo, as `<skill-name>/SKILL.md`.
2. **Project-coupled** (the skill IS the canonical protocol or docs for
   one specific tool) → in that tool's repo, symlinked back here.

A `SKILL.md` looks like this:

```markdown
---
name: skill-name
description: Use when ...  (this string drives trigger matching — be specific about when this skill applies, not what it does)
---

# Skill title — short tagline

Brief overview of what the skill is for.

## When to invoke

- Concrete trigger 1
- Concrete trigger 2
...

## How to apply

The actual procedure / rules / checklist the agent should follow.
```

The `description` field is the most important word in the file — that's
what the harness pattern-matches against to decide whether to surface
the skill. Make it specific, name the conditions, mention the trigger
words a user is likely to say.

A skill whose facts come from fast-moving upstreams (compiler versions,
runtime flags, specifications in progress) records when it was researched
and adds a line such as `Review after: **2027-02-27**`, normally three months
later, telling agents to re-verify those facts once the date has passed and
then advance it. `bin/skill-review-dates` lists overdue skills, and `./test`
prints them as notes without failing, because stale guidance calls for
re-verification rather than a red build.

## License

MIT — see [`LICENSE`](LICENSE).
