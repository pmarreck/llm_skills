---json
{"skill":"writing-rust","description":"Rust module dependencies and recompilation","tags":["writing-rust","reference","Rust","modules","dependencies","rust-analyzer","compilation"]}
---

# Rust module dependencies and recompilation

## Make dependencies visible at the top of each module

Use the leading module-scope `use` block as the declaration for project-owned
cross-module dependencies. Import a specific item or an explicit module alias
and call through that binding. Put an inline module's imports at the top of
its own body. For example, `use crate::storage::read_record` followed by
`read_record(id)` makes the dependency visible. A rooted or relative path such
as `crate::storage::read_record(id)` or `super::storage::read_record(id)`, a
function-local import, and a project-owned glob import bypass that declaration
style. A `mod` declaration records ownership of a child module. Use a separate
import to consume its API. Keep public re-exports deliberate and respect the
crate's existing public API during adoption. [Rust `use` declarations](https://doc.rust-lang.org/reference/items/use-declarations.html)

For project-owned methods, declare the receiver type for an inherent method
and the trait for a trait method, either by item import or through an imported
module alias used to name it. Use a type annotation where inference would hide
an inherent receiver's dependency. An explicit trait import as `_` can enable
method syntax without adding a name binding. With a generic trait bound or trait
object, the static edge is to the trait contract. The concrete runtime
implementation may vary. Use Rust visibility to narrow access to internals,
including `pub(super)` or `pub(in crate::ancestor)` where appropriate.
[Rust visibility rules](https://doc.rust-lang.org/reference/visibility-and-privacy.html)

## Inspect and enforce the intended rule

- Use **rust-analyzer** for go-to-definition, references and semantic inspection
  in the pinned development environment. Its View Crate Graph shows crate
  edges. Its per-file analyzer status reports containing crates and their
  dependencies. Its HIR API provides `resolve_path` and `resolve_method_call`
  for a custom checker. An editor protocol request or a debugger dump is
  insufficient evidence of exhaustive module coverage. Pin matching analyzer
  libraries if you build on that API. [rust-analyzer architecture](https://rust-analyzer.github.io/book/contributing/architecture.html) · [Semantic API](https://docs.rs/ra_ap_hir/latest/ra_ap_hir/struct.Semantics.html)
- Use **`cargo modules dependencies --lib --no-externs --no-sysroot`** for a
  first look at a pinned library target's graph. Select the package, target and
  features being investigated. Treat import edges, module ownership and resolved
  call edges as different facts. Verify what the selected tool's graph covers
  before treating an absent edge or its optional `--acyclic` result as evidence.
  [cargo-modules](https://github.com/regexident/cargo-modules#cargo-modules-dependencies)
- **Clippy's `absolute_paths`** provides a partial lint for rooted paths. A
  stricter gate needs to compare actual cross-module references with the
  caller's leading imports and verify that they use an allowed binding.
  Account for aliases, re-exports, shadowing, method resolution and inline
  modules. Explicitly scope macro expansions and generated code, and exercise
  the supported feature and target combinations. A resolution failure in the
  enforced scope should be visible. Keep positive fixtures and negative controls
  for a direct qualified call and a function-local import. Add the gate to the
  existing `./test` and pinned Nix checks when a project adopts it.
  [Clippy lint catalog](https://clippy.rust-lang.org/master/index.html#absolute_paths)

In a two-module fixture on December 11, 2026, rust-analyzer `2026-11-23`
resolved an alias, rooted and relative direct calls, a function-local import,
and a trait method to the defining file. Clippy from Rust `1.99.1` rejected the
rooted call and passed the relative call and function-local import. `cargo-modules`
`0.28.0` drew a module-scope import edge and omitted it when the same function
was reached through the relative call or local import. Its cycle check also
flagged an ordinary type and trait method in the small fixture. Use these
tools within their proven coverage.

## Reduce recompilation at build boundaries

Cargo's reusable units are crate targets. A source module edit can trigger a
new rustc invocation for its crate even when other modules are untouched.
Rustc incremental compilation can reuse queries and code generation work
inside that invocation when the profile and build directory preserve the
cache. A module dependency graph helps find candidates for separation. It is
insufficient to decide which compiler inputs a build can omit.
[Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html#incremental) · [Rust compiler query reuse](https://rustc-dev-guide.rust-lang.org/queries/incremental-compilation.html)

Measure clean builds and representative source edits with the pinned toolchain.
Use `cargo build --timings` for the critical path and `cargo check
--message-format=json` artifact `fresh` flags to see which crates were reused.
A local fixture with an app depending on a model crate rebuilt only the app
after an app edit. A model module edit rebuilt the model and its app consumer,
while an independent crate stayed fresh in both cases.
[Cargo build timings](https://doc.rust-lang.org/cargo/reference/timings.html)

When measurements justify a split, put the expensive, stable code in a crate
that can build without the frequently edited consumer. Keep the dependency
direction one-way so downstream edits can reuse the upstream crate. For Nix
reuse across clean sandbox builds, use separate derivations or a declared
artifact stage whose inputs exclude unrelated application sources. Preserve
required lockfiles, features, build scripts, procedural macros and generated
inputs. Verify a clean `nix build` and the project's complete `./test` on the
resulting graph. [Nix dependency source boundaries](../../writing-nix/references/dependency-portability.frontmatter.md)
