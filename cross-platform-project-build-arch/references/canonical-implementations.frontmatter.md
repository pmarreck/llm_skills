---json
{"skill":"cross-platform-project-build-arch","description":"Canonical executable implementations","tags":["cross-platform-project-build-arch","reference","cross-platform","build","executables","CLI","packaging"]}
---

# Canonical executable implementations

Use one `./build` entrypoint backed by `nix build`. Keep language build graphs
inside Nix derivations; adapt package selection/publication instead of maintaining
a second direct build backend.
This contract applies to projects with independently executable implementations,
not every project containing more than one source language.

## Selection

Track `CANONICAL_IMPL` at the project root. Its entire content is one registered
implementation identifier, optionally followed by one LF. Typical identifiers
are `zig`, `rust`, `lean`, `luajit`, `c` and `elixir`. A mixed Rust/Zig product is
one implementation; distinct implementations in the same language may use
distinct identifiers. Declare identifiers in the existing build configuration,
not by guessing which source directories happen to exist.

### Separate core identity from frontend language

When interchangeable library cores have consumers written in other languages,
implementation identifiers name the **core/backend**, not the CLI's source
language. Declare a mapping from each identifier to its library artifacts and
default frontend. For example:

| CANONICAL_IMPL | Selected core | Declared CLI consumer |
| --- | --- | --- |
| `zig` | Zig library through its public C ABI | Rust CLI |
| `rust` | Rust library through its public C ABI | Zig CLI |

`./build canonize zig` selects the complete declared Zig-core route; the public
CLI can therefore be written in Rust. Its frontend does not make it the Rust
implementation. The same rule applies if an existing C CLI is the chosen
consumer. A Rust frontend over one Zig core is one mixed-language product, not
two independent implementations. Two interchangeable cores are two
implementations even when they share one frontend.

For this layout, `./build` builds the selected core and its declared consumer;
`./build --all-impls` builds all declared core routes and their required
consumers. Frontend/backend test combinations are a separately declared matrix,
not extra canonical selections. `./test` checks every required combination,
not just the current canonical route. Do not introduce a second selector merely
because the frontend uses a different language.

Expose the mapping in build configuration, help and output metadata. An
assembled `zig-out/<PF>/.../bin/tool` can contain a Rust CLI over the Zig core;
that tree identifies the selected implementation route, not the language of
every file inside it. Keep separately built component artifacts distinguishable
and publish the complete product with its runtime libraries/resources.

Preserve the existing qualified core and frontend as the default during a port.
Do not silently switch to a newer, faster or more convenient route. Record any
intentional frontend change and qualify it before publication. For ABI boundary
enforcement and shared acceptance suites, use
[multi-implementation-contracts](../../multi-implementation-contracts/SKILL.md).

`./build canonize rust` validates the identifier, atomically writes the file,
then prints to stdout and exits successfully:

```text
rust implementation canonized. Rerun ./build to rebuild.
```

No compilation, download or public-command switch occurs during canonization.
Repeating the same selection leaves the file unchanged. Never source or eval
the file. Reject empty, unknown, whitespace-padded or multiline contents with
an actionable error. Before an adopting multi-implementation project builds,
require a valid selection; do not silently fall back to a different language.
Ensure a new selection file is Git-tracked so a Git-backed Nix flake sees it.

## Build scopes

The default is canonical implementation, current platform. The two scope flags
are independent, order-insensitive and idempotent:

- `--all-impls` aliases `--all-implementations`.
- `--all-plats` aliases `--all-platforms`.
- `--all` enables both dimensions.

Resolve the scope against the declared implementation/platform support matrix.
A missing required builder is an incomplete/failed build, not an excluded
target invented after failure. Do not combine `canonize` with build-scope flags;
it is a configuration action. Keep help and CLI tests aligned with this table.

## Output and publication

Use project-relative product trees:

```text
rust-out/linux-amd64/gnu/release/bin/tool
rust-out/linux-amd64/musl/release/bin/tool
zig-out/linux-amd64/musl/release/bin/tool
lean-out/macos-arm64/release/bin/tool
bin/linux-amd64/tool -> selected compatible product
```

`VARIANT` is `gnu` or `musl` where applicable, otherwise unset and absent from
the path. Keep it out of PF/PLATFORM and PATH. The build configuration selects
the applicable variant(s); `--all-platforms` does not by itself mean every ABI.
Retain existing explicit profile names. Product trees may also contain `lib`,
`include`, `share` and `Applications`; preserve runtime resources and bundles.

Nix builds implementation packages into its store. Retained output links expose
them under these project paths; do not write through those links or confuse
them with writable scratch prefixes. Keep generated links/products ignored.
Make the selector choose the package rather than making every package depend
on it unnecessarily, so canonization does not force unrelated recompilation.

Only the canonical implementation publishes the project's declared public
commands in `bin/<PF>/`. Other implementations remain directly runnable at
their namespaced paths. Generic `bin/` is for portable scripts. Publishing a
foreign target cannot change the current platform's commands. Reject a missing
required canonical command rather than leaving an accidental mix of languages.

Publish only verified successful products, preserving the previous working
selection on failure. Update only build-managed entries, serialize competing
publishers, and retain rollback for a command set. A changed CANONICAL_IMPL
records intent; until a successful build, installed commands can still be the
previous selection. Preserve Windows DLL adjacency and support publication
without requiring Unix symlink privileges, per the parent skill.

## Migration and proof

Apply [test-isolation](../../test-isolation/SKILL.md) before running these cases.
Use disposable project trees, CANONICAL_IMPL files and publication links; never
exercise canonization or build publication against live project outputs. Compile
prerequisites once, then test the adapter with confined private outputs. Changing
cwd or snapshotting live links afterward does not prevent a symlink escape.

1. Inventory implementations, supported targets, commands, existing build-all
   semantics and callers. Preserve a recoverable starting state.
2. Add failing behavioral tests for selection/scope/publication using recording
   build adapters; implement the thin selection layer against the existing graph.
3. During transition `./build --all` may exec legacy `./build-all` only if its
   behavior covers both dimensions and builds through Nix. Do not drop profile/target arguments. Never
   also make build-all delegate back to build --all: that creates recursion.
4. Once consolidated, retire build-all recoverably or keep a one-way alias if
   required by actual users. Update CI, run/test helpers and documentation.
5. Run the complete test entrypoint and an actual canonical host build. Report
   which foreign builds/runtimes remain unverified. No automatic fleet rollout.

Required cases, reached through `./test`:

- Scope combinations, short/long aliases, reversed order and repeated flags
  select identical expected sets; unsupported combinations are handled honestly.
- Selection with/without LF; rejected empty/unknown/multiline values; no command
  execution from hostile contents; canonize invokes no builder and changes no
  published command; repeated canonize leaves persisted state unchanged.
- A canonical switch selects the expected executable(s); other implementations
  and platform outputs coexist; missing required commands and forced build
  failures preserve the prior working publication.
- VARIANT present/absent produces the intended paths without ABI collisions;
  paths with spaces work; native target triples reach the actual build adapter.
- Nix sees the tracked selector; product links retain required store outputs;
  no mutation writes into a Nix store link. Pair fake-adapter tests with a
  focused real build/publication check; naming-only assertions are insufficient.
- Missing Nix fails clearly without a compiler fallback; all build scopes select
  declared Nix outputs. Test preparation reuses exact Nix-built prerequisites.
