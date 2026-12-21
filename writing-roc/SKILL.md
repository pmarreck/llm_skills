---
name: writing-roc
description: Write, test, review or debug Roc language code using the project's actual compiler and platform versions. Provides current syntax for the new Zig-based compiler (Roc 0.1.0), old-compiler traps, wasm32 platform and host recipes, and pure-core/platform-boundary guidance. Use for Roc source or Roc platform work, not merely for invoking an existing Roc executable. For apps on the Joy web framework, also use writing-roc-joy.
metadata:
  tags: "writing-roc, skill, Roc, roc-lang, compiler, platforms, WASM"
---

# Writing Roc

An agent quick reference for the new Zig-based Roc compiler. Roc 0.1.0 was
released on 2026-11-30 (tag `0.1.0`, commit
`ee835686f9eae076bee7422c26e7cf8deb20aa0e`) with no stability promise: "0.1 is
not 1.0." Old Rust-compiler tutorials describe incompatible syntax.

## Establish the dialect first

Read the project's intent, toolchain pin, app/package header and platform
sources. Run the project-provided `roc version` and consult its `--help`.
Use its pinned Nix environment for tool inspection; do not silently upgrade
the compiler or platform to make an example compile. Project builds require
`nix build`, with Roc invoked inside the derivation. Follow
`cross-platform-project-build-arch`; a devShell-only compile or optional direct
backend does not satisfy the build contract.

This reference was verified on **2026-12-07** against the Roc 0.1.0 release
binary. The quick-reference example passed unchanged on 0.1.0. For an older
project, follow its actual dialect and identify the differences before
changing source.

Read [syntax.md](references/syntax.frontmatter.md) when writing Roc expressions, types,
numbers, error handling or tests. Read [modules.md](references/modules.frontmatter.md)
for imports, public APIs, platform headers, toolchain pins or dependency
diagnosis. Read [wasm-platforms.md](references/wasm-platforms.frontmatter.md) when
building for `--target=wasm32`, writing a host, calling another wasm module
from Roc, or when results must match another implementation bit for bit.

## Pin the compiler

Pin the release binary by hash. The official `roc-lang/roc-overlay` carries
nightlies only, and building from source needs Zig 0.17.1 or newer:

```nix
roc = pkgs.stdenvNoCC.mkDerivation {
  pname = "roc"; version = "0.1.0";
  src = pkgs.fetchurl {
    url = "https://github.com/roc-lang/roc/releases/download/0.1.0/roc-linux_x86_64-0.1.0.tar.gz";
    hash = "sha256-QPPkP3YtvxhZcgFzmm9kW63NBe2/nqNTgFxUU6kzbP0=";
  };
  sourceRoot = "."; dontConfigure = true; dontBuild = true; dontFixup = true;
  installPhase = ''install -Dm755 "$(find . -name roc -type f | head -n 1)" "$out/bin/roc"'';
};
```

The other assets are `linux_arm64`
(`sha256-Y1w4oBKP3HfP5PIl7NLiE+JPBP5l48y6/qXKIOBB0B8=`),
`macos_apple_silicon` (`sha256-YUPtfrK1vrrvpsS0j5fe3g6XZE1P3gdrYlgHbL7PxQQ=`)
and `macos_x86_64` (`sha256-EqwkoO6hRxNNdLBgdGOI5/GYHbmWwvvrR8IfL6/ZykU=`).
[examples/checks.nix](examples/checks.nix) selects one per system. Each
archive holds the `roc` binary, statically linked on Linux. A header pin such as `roc: "0.1.0"` only
warns on a mismatch; it does not select the compiler.

## Architecture that fits functional projects

Keep domain transformations pure. Pass clocks, deterministic RNG state and
external results as values; keep I/O in effectful boundary functions. This fits
a functional core with dependency-injected adapters. Roc's platform owns I/O
primitives and the host ABI; do not invent a standard-library file API or assume
an arbitrary C FFI is callable from app code.

`->` marks a pure function type; `=>` marks an effectful one. Name effectful
functions with `!`. Every function a platform host provides is effectful, so
pure code cannot call the host at all; see
[wasm-platforms.md](references/wasm-platforms.frontmatter.md). Purity does not prove
termination or prevent `crash`, allocation failure or diagnostic
`dbg`/`expect`. A deterministic algorithm implemented in Roc still needs
behavioral tests or a separate proof.

Use immutable values by default. Local `var $name` state is available for loops
and does not automatically make a function effectful. Match known error cases
explicitly; report failures with `Try` and tags rather than `crash`.

Sources: [functions](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/functions.md),
[platforms](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/platforms.md).

## Verify with the actual compiler

Prefer the project's complete `./test` entry point. Typical underlying checks
for this generation are:

```sh
roc version
roc fmt --check .
roc check main.roc
roc test main.roc
roc build --target=wasm32 --output=app.wasm main.roc   # when targeting wasm
```

Check every exit status: 0 is clean, 1 means errors, and 2 means warnings
only (for example, a redeclared name). Treat 2 as a failure in test runners.
The compiler can continue running code with errors; printed results do not
establish a passing build. `roc fmt` is opinionated: it indents with tabs,
parenthesizes inline `if (c) a else b` conditions but leaves block-form
`if c { ... }` bare, sorts a platform's `exposes` and `requires` lists and rewrites
`requires {} { ... }` as `requires { ... }`. Run it rather than hand-matching.

Top-level `expect`s run with `roc test`. Expectations inside executed functions
are developer checks and may be omitted in optimized execution. Never implement
license, security or input-validation enforcement with `expect`. `roc test`
cannot run hosted functions, so put the logic worth unit-testing in pure
functions and test effectful paths through the built program.

The runnable [example](examples/main.roc) and its [type module](examples/Label.roc)
exercise the quick reference with the built-in Echo platform; real app
entrypoint types come from the selected platform. The
[wasm platform example](examples/wasm-platform) builds a reactor module with a
Zig host and calls another wasm module from Roc. The skill's flake check
builds and runs both with the pinned release
([examples/checks.nix](examples/checks.nix)).

## Keep this reference useful

If a repeated issue exposes a missing or misleading Roc rule, an agent may
make a small update to this shared skill. First reproduce or verify it against
the affected compiler/platform, include a source or regression example and
label version-specific behavior. Prefer correcting existing text over adding
another rule. Routine mistakes and one-off project quirks need no skill edit;
this is permission to learn from recurrence, not a required maintenance step.

Latest documentation: [official language reference](https://www.roc-lang.org/docs/main/langref/),
the [langref at the 0.1.0 tag](https://github.com/roc-lang/roc/tree/0.1.0/docs/langref)
and the [release announcement](https://rtfeldman.com/roc-0.1.0). Check these
again when the project changes compiler versions.
