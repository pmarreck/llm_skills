---
name: writing-roc-joy
description: Build, test or review web apps on Joy, the Roc framework that runs the Elm architecture (init, update, view, subscriptions) in a WebAssembly module with a JavaScript runtime. Covers the pinned Joy and Roc versions, effects and subscriptions, custom JavaScript effects and the Wire format, offline Nix builds, mounting, and how to structure games and deterministic simulations around Joy's pure entry points. Use with writing-roc for any Joy app, platform package or custom effect.
metadata:
  tags: "writing-roc-joy, skill, Roc, Joy, frontend, web, WASM, games"
---

# Writing Roc + Joy

[Joy](https://github.com/niclas-ahden/joy) runs a Roc app in the browser with
the Elm architecture. The app compiles to a wasm32 module linked with Joy's
prebuilt Rust host; Joy's JavaScript runtime mounts it, diffs a virtual DOM
and carries out the effects `update` returns. Read `writing-roc` first: Joy
apps are ordinary Roc 0.1.0 code.

Verified on 2026-12-07 with Joy 0.35.0 (released 2026-11-24), joy-html 0.18.0
and the Roc 0.1.0 release binary: an app built offline and ran in headless
Chromium with custom effects and subscriptions
([examples/game-shell](examples/game-shell),
[examples/checks.nix](examples/checks.nix)). Joy is 0.x and changes weekly;
the README says to expect changes. Follow the project's pinned versions.

## Pin the versions together

Joy 0.35.0 pins exactly Roc 0.1.0 (commit `ee835686`). The app names both
packages by URL, and the platform's own header names the same joy-html URL,
so the `Html` types agree:

```roc
app [Model, Msg, init, subscriptions, update, view] {
	html: "https://github.com/niclas-ahden/joy-html/releases/download/0.18.0/6XAQypURmG12GNMHHZmjcXVGtctYy52mmPZoaUMWejRK.tar.zst",
	pf: platform "https://github.com/niclas-ahden/joy/releases/download/0.35.0/FtRCTy7CSPSdS2vLzGJPwYfcGurQfoaADXPNT8aJBBCr.tar.zst",
}
```

A different joy-html URL in the app makes its `Html` a different nominal type
from the one `view` must return. Upgrade Joy and joy-html together, from the
release notes.

## The app

```roc
init : Str -> (Model, List(Effect(Msg)))          # Str: the embedder's flags
update : Model, Msg -> (Model, List(Effect(Msg)))
view : Model -> Html(Msg)
subscriptions : Model -> List(Sub(Msg))
```

All four are pure. Effects are data the runtime performs after `update`
returns; results come back later as messages. Subscriptions are a list Joy
diffs after each update, starting new entries and stopping dropped ones by
their id and arguments. Read [references/api.frontmatter.md](references/api.frontmatter.md) for the
modules, events, custom JavaScript effects and the Wire format.

Hosted platform functions are always effectful in Roc, and Joy's entry points
are pure, so app code cannot call into the host or another wasm module
synchronously. Joy also instantiates the app with a fixed import object, so
extra wasm imports cannot be bound. Code that needs a synchronous external
library during an update belongs in a separate wasm module; see
[references/games.frontmatter.md](references/games.frontmatter.md).

## Build, test and serve

Read [references/build.frontmatter.md](references/build.frontmatter.md). In short: the platform bundle
contains Joy's prebuilt `targets/wasm32/host.wasm` and its JavaScript runtime
under `www/`, so a sandboxed `nix build` can fetch both bundles by hash,
point the app and platform headers at the unpacked copies and run
`roc check`, `roc test` and `roc build --target=wasm32`. `roc test` also runs
the platform's own expectations when the platform is a local path.

## Games and simulations

Joy has no Canvas, `requestAnimationFrame` or WebRTC module. A game keeps
those in custom JavaScript effects and subscriptions: a frame subscription
emits how many fixed steps are due, `update` runs pure Roc steps, and a draw
effect sends the state to a Canvas. Simulations that need correctly rounded
math from another wasm module run in their own Roc module on a small custom
platform. See [references/games.frontmatter.md](references/games.frontmatter.md).
