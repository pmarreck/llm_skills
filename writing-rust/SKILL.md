---
name: writing-rust
description: Write, test, review, or debug Rust code. Covers current toolchains, explicit module dependencies, type-driven completeness, allocator selection, ownership at FFI boundaries, and Nix-controlled builds.
metadata:
  tags: "writing-rust, skill, Rust, Cargo, modules, dependencies, ownership, concurrency, safety"
---

# Writing Rust

Use the project's pinned toolchain and dependencies. Read its intent, Rust
version, Cargo features, and Nix derivations before changing the build. Run
`nix build` as the canonical build and the project's complete `./test` entry
point for verification. `cargo check` and focused tests are useful diagnostics
inside the declared Nix environment; they do not replace the project build
contract.

When stamping build identity, follow the shared
[build revision rule](../writing-nix/references/build-revisions.frontmatter.md).

## Declare module dependencies up front

In new and changed modules, put explicit `use` declarations for project-owned
cross-module dependencies in the module's leading import block. Call through the
imported item or module alias. Apply the same rule to inline modules. Use
rust-analyzer to resolve ambiguous names and method origins. For enforceable
checks, graph limits and avoiding expensive crate rebuilds, read the
[module dependencies and recompilation guide](references/module-dependencies.frontmatter.md).

## Encode completeness in types

Prefer closed enums and exhaustive `match` expressions for finite domain
variants. Avoid wildcard arms when a newly added variant should force review.
Use one authoritative typed model to derive or serialize each external
representation. For event logs, for example, let the event enum and typed
fields drive internal handling, NDJSON serialization and human-readable output;
make missing representations compile-time failures where practical. Keep
serialization formats explicitly versioned when they are persisted or shared.

The compiler only checks paths represented in the type system. It does not
prove runtime data is valid, a serializer includes every semantically required
field, or all event variants are exercised. Add independent contract tests for
round trips, schema shape and output behavior. Avoid hand-maintained tuple
layouts or parallel string-key maps when a typed struct or enum can make
omission visible.

In Rust generators, parenthesize a `let ... else` initializer when it can
end with `}`. A shared emitter may produce a direct expression for one
layout and a `match` or block for another. Compile a fixture that exercises
each emitted form.

Parenthesize a generated method receiver when it can be a borrow expression.
For example, `(&value).iter()` calls `iter` on the borrowed value.
`&value.iter()` borrows the result of `iter`. Compile both forms of the
receiver when the emitter handles owned and borrowed values.

When a generator emits runtime definitions on demand, compile a fixture
whose entry uses the changed feature by itself. Common operations such as
printing can pull in a declaration that the feature also needs. Keep the
combined application fixture to check integration separately.

## Generating Rust with Lua

Rust indexing and array syntax can contain `]]`. Follow the
[Lua long-string rules](../writing-lua/SKILL.md#long-strings) when embedding
Rust source in a Lua generator.

## Ownership and effects

Make ownership and borrowing explicit at API boundaries. Prefer slices for
borrowed input and return owned values only when the caller needs ownership.
Keep lifetimes local and simple; do not add lifetime parameters speculatively.
Use `Result` for recoverable failures and preserve useful error context. Avoid
panics for malformed input or expected environmental failures.

Do not make code compile by cloning whole collections, wrapping every resource
in `Arc<Mutex<_>>`, or replacing error handling with `unwrap`/`expect`. Choose
the owner, data access boundary and failure behavior first. For new clones and
shared mutable state, check copied volume/frequency, lock scope/contention and
consistency; record the reason where the choice is non-obvious. Prefer the
simplest design that meets those requirements, without speculative frameworks.
Read [ownership, concurrency and panic traps](references/ownership-and-concurrency.frontmatter.md)
when introducing shared state, database access, borrowing workarounds or lint
policy. These are review triggers, not blanket bans on legitimate Rust tools.

At C FFI boundaries, arbitrary bytes are `(pointer, length)`, never assumed to
be NUL-terminated. Specify who allocates and frees each buffer, whether pointers
may be retained, and how errors cross the ABI. Do not unwind Rust panics across
C ABI boundaries. Catch or translate panics at the exported boundary where the
ABI contract requires containment; C++ exceptions and Zig panics also need
explicit boundary handling.

## Unsafe code

Treat `unsafe` as a last resort that must earn its place with evidence. Add it
only for a measured performance win the owner accepts, or for an operation with
no safe equivalent (FFI, intrinsics). For performance, never write the unsafe
version first: write and benchmark a safe version, then an unsafe one with the
same harness, choose on the numbers, and keep the loser alive with both
measurements and the compromise explained: preferably compiled behind a
non-default Cargo feature with both paths under test, otherwise commented out
and intact. Cargo features are also the tool when an application needs to
choose per build how much `unsafe` to lean on. Crates that need
no `unsafe` declare `#![forbid(unsafe_code)]`; crates that do confine it with a
crate-level `deny` and module-level `allow`, with a `// SAFETY:` comment on
every block. Read [unsafe Rust](references/unsafe-code.frontmatter.md) before adding or
keeping any `unsafe`, and report each addition to the owner. Its
`scripts/unsafe-advisory-hook` warns agents when an edit adds `unsafe`.

When a public ABI has CLI consumers or interchangeable core implementations,
use [multi-implementation-contracts](../multi-implementation-contracts/SKILL.md)
to make acceptance consumers link only the packaged ABI. Same-crate CLI tests
can stay green while the exported interface becomes unusable.

## Performance and verification

Before writing or changing a function handling variable-size inputs, declare
its [Big-O expectation](../performance-profiling/references/time-and-complexity.frontmatter.md#declaring-cost-before-implementation),
including cold paths and O(1) access. Use the qualified Rust path, including
the impl or trait where needed. Enforce growth and fixed-size cost through
`./big_o` in `./test`. The Rust `big_o` crate can infer models from measurements
and check bounds. It does not discover or require declarations by itself.

For [allocator comparisons](../performance-profiling/references/memory.frontmatter.md#choosing-an-allocator-or-buffer-pool),
start with safe caller-owned buffer reuse and compare with the application's
current allocator. Identify any custom global allocator before labeling the
baseline `System`. Keep experiments local to the caller where possible.
For a pool, preserve the backing allocation's original `Layout` for release
even when a smaller request reuses it. Check alignment, failed growth with
the original allocation intact, and worker exit if ownership can move.
Direct `GlobalAlloc` calls alone cannot qualify a process-wide replacement.
Its methods must avoid unwinding and recursive allocation, including through
logging or profiling hooks. Verify observable work in optimized builds.

For a hot ASCII predicate on a byte slice, baseline [`bytes.is_ascii()`](https://doc.rust-lang.org/std/primitive.slice.html#method.is_ascii).
Compare the short-circuiting iterator with a safe [branchless reduction](../performance-profiling/references/simd-and-vectorization.frontmatter.md#branchless-reductions-for-scans)
on the same inputs and target features.

```rust
pub fn ascii_only(bytes: &[u8]) -> bool {
    let bits = bytes.iter().copied().fold(0u8, |seen, byte| seen | byte);
    bits & 0x80 == 0
}
```

This answers a Boolean question. Keep `str::from_utf8` for general UTF-8
validation and its error offsets. A byte slice can start at any byte.
Avoid [transmuting references](https://doc.rust-lang.org/std/mem/fn.transmute.html)
to more strictly aligned words. If explicit chunks win, use safe loads
such as `u32::from_ne_bytes` on complete four-byte arrays and handle the tail.

Use `cargo fmt --check`, Clippy where configured, and focused Rust tests through
the project test path. Keep tests isolated and fast. A compile success is not
behavioral verification. Use property, differential, and exhaustive finite
domain checks where the contract supports them.

When Clippy's `large_unopt_stack_frames` flags a large dispatcher, inspect the
whole unoptimized frame. The highlighted local can predate the changes that
crossed the threshold. Move related operations and their large operand locals
into a separate function when they belong together. Keep the configured bound
and rerun Clippy on the combined configuration that failed. Use the existing
behavior tests to verify the moved operations.

For semantic fixtures that compile generated Rust, measure compilation and
execution separately. If LLVM work dominates, try `CARGO_PROFILE_RELEASE_LTO=off`
and `CARGO_PROFILE_RELEASE_OPT_LEVEL=0` scoped to those fixture builds. Compare
fresh builds and verify the same behavior against the same oracle. Retain
shipping-profile checks for optimizer-sensitive behavior, size, and performance.
Give compilation and fixture execution separate deadlines when they need
different budgets.

When generated Rust grows unexpectedly, preserve the emitted crate and measure
its source size, compile time, and rustc peak memory under the same profile.
Group generated declarations by their source definition to find repeated
specializations. If representation changes reduce the duplication, rerun the
same behavioral comparison on the smaller crate.

## Linux libc and dead code

Each project uses one libc for all of its Linux builds. Static musl is the
default; dynamic glibc is for programs that must load host GPU, display or
audio libraries (GUI and GPU applications). Neither may depend on a Nix
store path. The policy and its blocking gate live in
[writing-nix's runtime-independence gate](../writing-nix/references/consuming-build-outputs.frontmatter.md).
The musl items below were verified with rustc 1.97.0:

- **Static musl:** build with `pkgs.pkgsStatic.rustPlatform.buildRustPackage`,
  which uses a cached cross rustc for the musl target and links statically.
- **Never static glibc:** do not use `-C target-feature=+crt-static` on the gnu
  target. The standard library reaches `getaddrinfo` (`std::net`) and
  `getpwuid_r` (`std::env::home_dir`), which a static glibc still resolves
  through shared libraries at run time. Under Nix's linker wrapper the link
  failed outright ("DSO missing from command line").
- **glibc:** a Nix-built gnu binary names the store's loader and glibc, and
  references the newest glibc symbol versions. A standalone artifact needs
  the standard interpreter path, no store RUNPATH, and a declared glibc floor
  that the writing-nix gate checks.
- The standard library supports glibc 2.17 and later, and it probes newer
  functions through weak references. Those references still record a hard
  version requirement. A rustc 1.97 build against glibc 2.42 required
  `GLIBC_2.39` because of `pidfd_spawnp`. A lower floor therefore needs
  linking against an older glibc, not just avoiding new APIs.
- **Archives:** every C or Zig archive the program links must be built for
  the same libc.
- **Rust staticlibs:** a `staticlib` built with `std` bundles the Rust runtime.
  When the application is also Rust, keep std-using crates in its Cargo graph
  to use a single runtime. This applies even when the entry point uses the C
  ABI. For a standalone statically linked C ABI, a `no_std` crate can emit an
  optimized object and package it with `ar`. Audit undefined symbols with
  `nm -u` for the intended target, then link and run a representative consumer.
  ExNative's fat-LTO musl build reproduced duplicate symbols with `staticlib`
  and missing allocator and panic symbols with a std-using object. A `no_std`
  object with only expected libc symbols linked and ran.
- Dead-code elimination: rustc emits a section per function and passes
  `--gc-sections` for executables. In the release profile, set `lto = true`
  (fat) and `codegen-units = 1` so cross-crate dead code is removed too.
  `opt-level = "s"` or `"z"` trades speed for size; adopt it only on
  measurement. `panic = "abort"` shrinks binaries further but changes how
  panics are contained at FFI boundaries, so treat it as a contract decision.
- Strip debug information (Nix's fixup phase does by default; otherwise set
  `strip = "debuginfo"`). Keep the symbol table when tests inspect it with
  `nm`.

## Dependency and toolchain policy

Rust 1.100.0 was released on 2026-11-12. When assessing that upgrade, read
[the 1.100 upgrade reference](references/rust-1.100.frontmatter.md) for inference and Cargo
layout changes. This records a verified release, not a requirement to use the
newest compiler. Check the current official release notes again for later work.

Distinguish the compiler selected by the Nix derivation from Cargo's
`rust-version` minimum supported Rust version (MSRV). Updating one does not
automatically update the other. Keep rustc, Cargo, Clippy, rustfmt and required
target standard libraries consistent through the declared Nix toolchain;
check native and cross-build routes for separate older compiler selections.

Before adding or changing a dependency, follow
[`writing-nix`](../writing-nix/SKILL.md) and its
[dependency-portability reference](../writing-nix/references/dependency-portability.frontmatter.md).
That reference defines the Rust/Cargo and Nix source model, lock/vendor hashes,
private sources, source staging and clean-build proof. Never commit absolute
machine paths, local file URLs, undeclared sibling checkouts, or an implicit
host Cargo cache dependency. In `Cargo.toml`, reserve `path = "..."` strictly
for tracked intra-repository workspace members whose target `Cargo.toml` is
committed in Git. External Rust crates in separate repositories must be declared
with pinned `git` + `rev` (or registry) dependencies in `Cargo.toml` and
`Cargo.lock` (with `cargoLock.outputHashes` in Nix), never as untracked
relative paths such as `deps/...` synthesized by `flake.nix`; Nix-staged Cargo
paths pass only the repo's own flake build while breaking every external Cargo
consumer and plain checkout, and are hard-blocked by the global pre-commit gate.
Verify a clean, source-bounded `nix build`; a warm local target directory or
devShell-only build does not prove CI portability.

When a repeated Rust-specific mistake exposes a gap, make a small evidence-based
update to this skill with the Rust version and a minimal reproduction. Do not
copy project-specific workarounds or speculate about future compiler behavior.
