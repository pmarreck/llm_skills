---
name: mechatron-ci
description: Configure or audit a local project for Peter's Thelio-hosted Mechatron Prime Nix CI, including the exact-commit target manifest, GitHub webhook provisioning, dynamic README badge, and live verification. Use when asked to add Mechatron Prime CI, configure the Thelio runner, add or repair its badge, or bring a pmarreck repository onto local CI.
metadata:
  tags: "mechatron-ci, skill, Mechatron, CI, builds, Nix, runners, verification"
---

# Mechatron Prime CI

Mechatron Prime exists because **Garnix CI shut down on 2026-07-15** — Garnix was
acquired by Shopify and switched everything off, taking the fleet's cloud Nix CI
with it. Peter's Thelio (`mechatron-prime` / `thelio-nixos`) replaced it: a
self-hosted Nix build service that builds signed GitHub `push` events for
every `pmarreck/*` repo — no GitHub Actions, no Garnix config.

## Execution budget and worker capacity

The **30-minute execution timeout** is the final wall-clock backstop for
hung or effectively hung jobs. Report an expired job as incomplete. For
work budgets and performance comparisons use scoped CPU time or retired
instructions grouped by executor architecture and CPU model. See
[counter selection](../performance-profiling/references/time-and-complexity.frontmatter.md#choosing-a-counter).
A longer run requires explicit permission from the **mechatron-prime agent**
before starting or extending it. Give that agent the project, exact job/commit,
requested bound and reason; record the approved scope. Do not silently increase
a timeout, remove it, or split/retry work merely to evade the limit. Queue waiting
is reported separately from execution time.

The CI service is to run **two workers** against the shared queue so a slow or
stuck job does not consume the only execution slot while awaiting its timeout.
This means two CI jobs can progress, not unlimited nested compilation. Preserve
the existing CPU/memory/resource controls. Verify deployed worker capacity and
timeout enforcement with the infrastructure owner before claiming they are live;
this policy update is not evidence of service activation.

Default to content addressing for deterministic stages that can spare
downstream builds. Require the project's [early cutoff checks](../writing-nix/references/content-addressed-derivations.frontmatter.md#verify-early-cutoff)
and proof through the actual CI worker, remote builders and any required
cache before switching the affected targets. Keep unverified routes opt-in.
Preserve the full check matrix. Measure source-changing runs before counting
on savings within a job budget. The CPU time and instruction-count pilot is
observe-only. Preserve the hang backstop while qualifying counters.

Read the canonical human guide before acting:

```text
/home/pmarreck/Code/mechatron-prime/MECHATRON_PRIME_CI.md
```

It is the sole source of the badge Markdown. Copy its fenced snippet exactly;
replace only `REPOSITORY` with the case-preserving GitHub basename. Never invent
or reformat a badge URL.

## Workflow

1. Read the current project's `AGENTS.md`, relevant memories, `flake.nix`, and
   existing test/build scripts. Confirm its GitHub owner is exactly `pmarreck`.
   Do not configure a repository owned by anyone else.
2. Determine real targets with `nix flake show` or the project's documented CI
   contract. Add `.mechatron-prime/targets` with one valid flake attribute per
   line. Permit blank lines and `#` comments only. The target set must be
   intentional: never guess output names or copy a target list from another
   project.
3. Follow the project's TDD and validation rules. Run its full tests and a
   direct Nix evaluation/build for each selected target before committing. Keep
   the manifest in the normal project commit; the worker fetches it from that
   exact pushed SHA.
4. Replace any retired Garnix or static Mechatron claim in the README with the
   canonical dynamic badge. Preserve unrelated badges and README content.
5. Ensure the Thelio hook exists. From Thelio only (not via `/ops`):

   ```bash
   mechatron-ci provision --project REPOSITORY --dry-run
   mechatron-ci provision --project REPOSITORY
   ```

   The canonical guide records standing approval for dedicated Mechatron Prime
   CI webhooks on all current and future `pmarreck/*` repositories, including
   private repositories and forks. Do not ask for per-project approval again.
   Preserve unrelated hooks and settings, and follow the guide's credential
   and privacy boundaries. If the installed CLI rejects `provision`, use the
   source-script fallback documented there. The local Unix-socket broker holds
   the credentials; project agents need neither sudo nor secret-file access.
   `--json` returns the sanitized result. A missing/unavailable broker is an
   infrastructure blocker, not a reason to ask for redundant project approval.
   Never put the webhook secret in a repo, shell argument, log, or chat response.
   The ops Services tab reports the provisioner's state and most recent request.
   Bulk provisioning remains a separate administrator-only helper operation.
6. Push `yolo`, `master`, or `main`, then verify the public endpoint
   `/badges/<REPOSITORY>.json` and the README badge. A new badge appears after
   its first accepted build. Verify `PASSING` only after the worker completes;
   do not describe `BUILDING` as green.
7. Give the project agent a self-service verification command. On any
   Nix-capable tailnet machine with the `mechatron-ci` package installed, use:

   ```bash
   mechatron-ci queue --project REPOSITORY --commit SHA_PREFIX --json
   mechatron-ci log --project REPOSITORY --commit SHA_PREFIX --json
   ```

   Inspect active jobs across both workers separately from claimed work
   and the FIFO waiting queue; the queue API includes enqueue/start timestamps and elapsed
   seconds. `log` reports recent completed outcomes with their terminal run
   duration. `FAIL` + `nix-build` is a test/build failure. `TIMEOUT` +
   `github-timeout` is a GitHub brownout after retries; do not debug the
   project's tests for that outcome. An execution-budget timeout is different:
   inspect the recorded stage/reason and seek an approved exception only when
   warranted. `STOPPED` is an operator interrupt, OOM, or hang bound that
   is not a GitHub blip. `SHA_PREFIX` is 7–40 hexadecimal characters. Prefer the
   JSON form for agents; it is a private Tailscale operations API, never a
   README link.

## Binary cache and remote consumers

Do not equate a successful CI build with a published binary cache entry. The
worker and local builds share the host's Nix store, which can reuse outputs on
that machine. A separate authenticated Attic cache exists for the private
network, but the worker's cache push was deliberately disabled pending CPU
portability review. Check deployed configuration and current infrastructure
policy before claiming publication is enabled; do not enable fleet-wide
publication just to make a project pass.

For a machine intended to use the private cache, inspect `nix config show` for
its effective substituters and trusted public keys, then ask the infrastructure
owner to verify reachability, read authorization, and an actual cache hit for a
known published path. Credentials belong in protected host configuration, never
in a flake, repository, log, or public documentation. Host-level configuration
can serve all local projects without adding a cache URL to every flake. A
trusted signing key allows its holder to supply store objects, so verify the
cache and key before trusting them.

```bash
nix config show | rg '^(substituters|trusted-public-keys) ='
nix path-info --store "$CACHE_URL" "$KNOWN_PUBLISHED_STORE_PATH"
```

The second command checks metadata, not a successful substitution. To prove a
cache hit, use `nix copy --from "$CACHE_URL" --to "$EMPTY_DISPOSABLE_STORE"
"$KNOWN_PUBLISHED_STORE_PATH"` with the trusted signing key and the consumer's
read credentials configured securely, then inspect the downloaded output.
Use a genuinely empty, disposable store and retain normal signature checks.
Record the producer commit, target, consumer platform and result. A producer
and consumer on the same host sharing `/nix/store` do not prove a cache hit.
If an authenticated HTTP request finds a newly uploaded path but Nix reports it
missing, repeat the diagnostic with a fresh, private `XDG_CACHE_HOME`: cached
negative metadata can obscure new entries. This is a diagnostic, not permission
to discard the user's existing cache. Use a short-lived, narrowly scoped
read-only credential, and keep it out of command arguments and persistent logs.

Nix identifies builds by derivation inputs, including the declared build system
and target. Use the project's actual cross-target contract rather than a
hand-written cache namespace per platform. CPU-specific choices must also be
explicit inputs to the derivation; host auto-detection hidden from the
derivation can make identical-looking cache keys yield incompatible binaries.
For actual reuse, verify that producer and consumer request the same derivation
and output, including source, platform, revision-stamp inputs and overrides.
Publishing an output's runtime closure does not automatically publish its
build-time compiler or other build-only inputs. If a compiler needs caching,
the infrastructure owner must explicitly select and audit that output and its
own transitive closure. CI's private ledger already records output paths per
target; the sanitized public-facing log deliberately omits them. A registered
deriver is not always proof of the precise invocation that made a shared output.

An ordinary GitHub-hosted runner cannot use a tailnet-only cache merely because
its project has Mechatron CI. For public deploys, coordinate a separately
reviewed, reachable cache or authenticated network access with the
infrastructure owner. Keep private artifacts and their transitive closure out
of public caches, establish CPU/architecture portability, and verify both
publication and substitution on an independent consumer before declaring it
working. Do not expose the private cache publicly or publish private contents
without an explicit security and visibility decision.

## Boundaries

- Mechatron accepts only HMAC-signed pushes to `yolo`, `master`, or `main` for
  `pmarreck/*`; two workers consume the shared queue under the policy above.
  GitHub's declared default
  branch is retained as signed event telemetry, not an admission constraint.
- Do not edit `/etc/mechatron-prime` policy files or require a host rebuild to
  add a project. The per-repo manifest is the self-service control plane.
- Do not expose `/ops/` or private host data in a badge/readme link.
- If selected targets lack a reproducible Nix flake, stop and report that gap;
  do not substitute an ad-hoc command as CI evidence.
