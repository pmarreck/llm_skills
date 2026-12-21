---json
{"skill":"writing-roc","description":"Modules, platforms and version-sensitive APIs","tags":["writing-roc","reference","Roc","modules","platforms","compiler"]}
---

# Modules, platforms and version-sensitive APIs

Reviewed against Roc 0.1.0 (see `../SKILL.md`). Statements marked
"verified" were checked with the 0.1.0 compiler.

## Type modules and public APIs

`Label.roc` must declare the nominal type `Label` at top level. Put public
functions/constants/nested types in its associated `.{ ... }` block; unrelated
top-level helpers are private. A header like old `module [name]` is not the
current type-module pattern. For utilities with no constructible values, use
`Util :: [].{ ... }`. A type alias alone is not a supported module export.
Type aliases nested in the associated block are exported with it (verified):
`Physics :: [].{ Point : { x : F64, y : F64 } ... }` lets other modules write
`Physics.Point`. Modules an app imports may themselves import the app's
packages, including `import pf.Stdout` (verified).

```roc
# Label.roc
Label :: { text : Str }.{
	new : Str -> Label
	new = |text| { text: normalize(text) }

	to_str : Label -> Str
	to_str = |label| label.text
}

normalize = |text| text.trim()
```

Elsewhere, `import Label` permits `Label.new(" example ")` and the associated
method `label.to_str()`. It does not expose `normalize` or the opaque backing
record. `import Label as L` renames the import; `exposing [new]` brings an
associated item into unqualified scope. Do not list the type itself:
`import Label exposing [Label, new]` is a `redundant expose` error on 0.1.0,
because importing a type module already exposes its type (verified
2026-12-07). The same holds for a package's type modules, such as
`import html.Html exposing [Html, div]` in a Joy app; write
`exposing [div]` and use `Html(msg)` as before.

Directory traversal uses `/`, nested type selection uses `.`. For example,
`import Internal/Parser` loads `Internal/Parser.roc`, while `import Url.ParseErr`
selects a type within `Url.roc`. Package imports begin with the lowercase
alias, e.g. `import json.Parser`. Import cycles are disallowed; place mutually
recursive types together rather than creating cyclic modules.

Source: [module rules](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/modules.md).

## App/package/platform boundary

```roc
app [main!] { pf: platform "../platform/main.roc" }
import pf.Stdout

main! = |_args| {
	Stdout.line!("Hello")?
	Ok({})
}
```

This is a shape example, not a universal entrypoint contract. Inspect the
selected platform's `requires` declarations and actual `Stdout` API before
using it. Downloaded platform URLs identify immutable content; retain the
project's compatible URL/hash rather than inventing a current release URL.
Headerless apps can use the compiler's built-in Echo platform; that is not a
general filesystem/network platform.

A `package [Label] {}` header exposes the package's type modules. Packages
using platform functionality must agree with the app's selected platform.
The platform's host, commonly Zig or Rust, supplies allocation and I/O, calls
the app entrypoint and owns foreign-function access. Cross-compiling an app
therefore requires a compatible host artifact; Roc syntax alone does not
guarantee every OS/architecture is supported.

Every function a host provides is effectful; a hosted declaration with `->`
is rejected (verified). A platform whose app entry points are pure can only
receive effects as data from them. Platform headers, `hosted` blocks,
`targets:` and wasm32 hosts are covered in
[wasm-platforms.md](wasm-platforms.frontmatter.md).

Sources: [platform architecture](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/platforms.md),
[packages](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/packages.md).

## Toolchain and advanced-feature traps

Prefer the release binary pinned by hash, as shown in `../SKILL.md` and
[examples/checks.nix](../examples/checks.nix) (verified on Linux x86_64). The
official `roc-lang/roc-overlay` flake carries nightlies only; it has no 0.1.0
entry. Building the compiler from source uses `src/flake.nix` and needs Zig
0.17.1 or newer (`build.zig.zon` at the tag); upstream itself recommends the
overlay to avoid long builds. A wasm32 platform host built with Zig 0.17.1
links with the 0.1.0 release (verified).

Downloaded packages and platforms are fetched by URL at build time and are
capped at 10 MB per package, 100 MB per transitive group and 512 MB for a
platform (`--max-package-mb` raises the cap; from the release's CLI help).
A sandboxed `nix build` has no network, so fetch each URL package as a
fixed-output derivation and point the build at the unpacked copy, or vendor
it. Keep package fetching declared in Nix so ordinary app tests can run
without network access in the sandbox.

Sources: [upstream Nix flake](https://github.com/roc-lang/roc/blob/0.1.0/src/flake.nix),
[compiler build manifest](https://github.com/roc-lang/roc/blob/0.1.0/build.zig.zon).

- A header `roc: "nightly-..."` pin diagnoses mismatches but is not an enforced
  Nix toolchain selection. `roc fmt` can update an older nightly pin; inspect
  formatter diffs and do not treat a pin rewrite as a reviewed upgrade.
- In generic APIs, current constraints use `where [a.to_str : a -> Str]`.
  Do not copy older `implements`/ability examples without checking the dialect.
- Nominal type identity depends on defining module content and imported module
  content. Even structurally identical types can become distinct after a
  dependency change. Inspect the resolved module graph before adding casts or
  weakening a public API to work around a mismatch.
- Documentation sometimes contains planned features. Use compiler checks
  before adopting alias modules, record builders or newly added syntax; a
  published design paragraph is not proof of implementation.
- A custom `--target=luajit` backend is a fork feature, not an assumed upstream
  CLI option. Inspect that fork's help, tests and limitations separately.

Sources: [version pins and nominal identity](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/modules.md#pinning-a-roc-version),
[generic types](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/types.md#where-clauses).
