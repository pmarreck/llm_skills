---
name: writing-nix
description: Use when authoring, reviewing, packaging, or debugging Nix expressions, flakes, derivations, NixOS or nix-darwin modules, Nixpkgs contributions, or Nix build/check failures. Do not invoke merely because an ordinary command happens to use the nix CLI.
metadata:
  tags: "writing-nix, skill, Nix, NixOS, build, packaging, flakes, dependencies, derivations, cross-platform"
---

# Writing Nix

Produce Nix code whose source closure, dependency roles, checks, and activation
effects are explicit. Supply enough current ecosystem context to contribute
without applying obsolete technical or community assumptions.

## Start with the source boundary

Fleet policy (2026-10-23): builds require `nix build` through pinned flakes.
Language builders run inside derivations; a devShell-only compilation is not
the canonical build. Follow [cross-platform-project-build-arch](../cross-platform-project-build-arch/SKILL.md)
for thin wrappers, target selection, publication and migration away from optional
Nix/direct backends. Keep native runtime testing and credentialed release steps
explicitly separate from artifact construction.

## Design for downstream reuse

Default to content addressing for deterministic stages that often produce
identical output after an input changes. Apply this when designing new builds
and revising existing ones. Start where a generator feeds expensive consumers.
Give each consumer the generated tree and its other real inputs. Keep a direct
compiler dependency when the consumer actually uses the compiler.

Follow [Content-addressed derivations](references/content-addressed-derivations.frontmatter.md)
to prove output parity, reuse and correct invalidation. Enable each proven
stage by default once its evaluation, build and retrieval routes qualify.
Until then, keep it opt-in and record the specific missing proof. Enabling
`ca-derivations` on the daemon alone leaves existing derivations unchanged.

## Check the flake inputs

Before `nix build`, `nix develop`, or `nix flake check` after adding, renaming,
or generating a referenced file:

1. Run `git status --short` at the flake's Git root.
2. Identify only the new paths required by the current change.
3. Run `scripts/check-flake-inputs --repo "$root" PATH...` from this skill.
4. If it reports an untracked path, review it and stage that exact path with
   `git add -- PATH`. Never substitute `git add -A` in a dirty worktree.
5. If it reports an ignored path, review the ignore policy before considering
   `git add -f` or changing the flake source design.

The checker reports state and never mutates the index. A Git-backed flake sees
staged files and tracked files with unstaged edits. It does not see untracked
files. This preflight is part of the build, not optional cleanup.

Read [references/sources-and-flakes.frontmatter.md](references/sources-and-flakes.frontmatter.md) for
source filtering, path inputs, flake outputs, or missing-source failures.

## Route by the work being done

- Read [references/build-revisions.frontmatter.md](references/build-revisions.frontmatter.md) when
  stamping `rN-abcdef` build revisions in packages, release receipts, CLI
  output or About boxes.
- Read [references/dependency-portability.frontmatter.md](references/dependency-portability.frontmatter.md)
  before adding or repairing Rust/Zig dependencies, private-repository sources,
  workspace paths or Nix source staging. Server-local paths are not portable
  dependency pins; distinguish valid in-repository paths from undeclared
  sibling checkouts. Use staged-manifest checks plus a clean Nix build.
- Read
  [references/consuming-build-outputs.frontmatter.md](references/consuming-build-outputs.frontmatter.md)
  before a build, test, run or release script reads a build product, before
  publishing a command to `bin/<PF>/`, and whenever a step would copy from or
  search `/nix/store`. Also read its runtime-independence gate before shipping
  an executable or application to users. On Linux each project uses one libc
  for every build: static musl by default, dynamic glibc when the program
  must load host GPU, display or audio libraries, never static glibc, and no
  Nix store path in a standalone artifact. Outputs are consumed in place
  through retained out-links; the copy guard override is for release
  delivery only.
- Read
  [references/derivations-and-packaging.frontmatter.md](references/derivations-and-packaging.frontmatter.md)
  for dependency roles, phases, hooks, overrides, cross compilation, and
  package-language dependency caches.
- Read
  [references/diagnostics-and-activation.frontmatter.md](references/diagnostics-and-activation.frontmatter.md)
  for build failures, fixed-output hashes, closure diagnosis, NixOS activation,
  garbage collection, or store inspection.
- Read
  [references/ecosystem-and-community.frontmatter.md](references/ecosystem-and-community.frontmatter.md)
  before contributing to Nixpkgs or Nix itself, choosing among upstream Nix,
  Lix, Determinate Nix, Snix, or Guix, or when ecosystem lore about governance,
  debates, and forks could affect the work.

Read only the references relevant to the task.

## Working sequence

1. Establish the supported Nix/Nixpkgs version and target systems. Treat
   experimental features and release-note behavior as versioned contracts.
2. Separate evaluation, realization, and activation. Test the cheapest layer
   that can falsify the current hypothesis.
3. Keep derivation computation pure. Put network access in declared fetchers
   or fixed-output derivations and pin every external input.
4. Expose intentional packages and checks. `nix flake check` evaluates many
   output types, but it builds only `checks`; alias a package into `checks` if
   the package must be realized by CI.
5. Test every supported system explicitly, including `--all-systems` when
   checking the whole flake.
6. Verify the resulting executable, closure, or activation behavior rather
   than accepting a successful evaluation as proof.

Evaluation and realization are normally reversible diagnostics. Lock-file
updates, profile changes, garbage collection, service actions, and system
activation mutate state. Keep them within Peter's stated scope and preserve a
rollback path.
