---json
{"skill":"writing-roc-joy","description":"Building and serving a Joy app","tags":["writing-roc-joy","reference","Roc","Joy","build","WASM"]}
---

# Building and serving a Joy app

## What the platform bundle holds

The Joy 0.35.0 release URL is a zstd tarball (sha256
`sha256-M4IqsmDSxNVnRG+aXfL/MNyRWjYdySzAW4g/L/QkysI=`) containing:

- `main.roc` and the platform modules;
- `targets/wasm32/host.wasm`, Joy's prebuilt Rust host, and
  `host-hot.wasm` for hot reloading;
- `www/runtime.js` (Joy's core), `www/joy.js` (the loader),
  `www/features/*.js` and minified copies under `www/min/`. The platform
  modules' own effects, such as `DOM.show_modal`, `Clipboard` and `Http`,
  live only in `www/features/`; `./joy build` appends the ones an app's wasm
  names to its `runtime.js`. No file in the bundle holds them all.

joy-html 0.18.0 is a separate zstd tarball (sha256
`sha256-6FlEAvDWaBqEcgS/vPG/HzM3AcpnvG2vYKwJgYEwbt4=`).

Joy and joy-html are Apache-2.0, and neither bundle includes the license
text. A site that ships `runtime.js` or an app wasm (which links Joy's host
and joy-html code) should ship both licenses; fetch them pinned to the
release tags, as `https://raw.githubusercontent.com/niclas-ahden/joy/0.35.0/LICENSE`
and the joy-html equivalent. Neither project has a NOTICE file (checked at
0.35.0 and 0.18.0).

Building an app needs neither Rust nor Joy's source: Roc links the app with
the prebuilt host. The built module imports nothing; Joy's runtime talks to
it through exported functions and buffers.

## Offline Nix build

A sandboxed build has no network, so fetch both tarballs by hash, unpack them,
point the platform's `html` package at the unpacked copy, and build with local
paths ([examples/checks.nix](../examples/checks.nix) does exactly this):

```sh
tar --zstd -xf "$joy" -C joy && tar --zstd -xf "$html" -C html
sed -i 's|html: "https://[^"]*joy-html[^"]*"|html: "../html/main.roc"|' joy/main.roc
sed -i -e 's|pf: platform "https://[^"]*"|pf: platform "joy/main.roc"|' \
       -e 's|html: "https://[^"]*"|html: "html/main.roc"|' app.roc
roc fmt --check app.roc
roc check app.roc
roc test app.roc        # also runs the platform's expectations
roc build --target=wasm32 --output=app.wasm app.roc
```

Keep the canonical URLs in the committed `app.roc` and rewrite them only in
the build directory, so the source stays what Joy's tools expect. Roc
rejects an absolute path for a platform ("Absolute paths are not allowed for
platform specifications"), so rewrite to a relative one. Run `roc fmt
--check` on the app's own files before unpacking the bundles into the build
directory, or name the files, so the check does not walk Joy's sources. Use
`--opt=size` for an interface app: about 140 KB for a lobby-sized app, 50 KB
gzipped.

## Serving and mounting

Joy's loader mounts every element with a `data-joy-bundle` attribute:

```html
<div data-joy-bundle="main" data-joy-flags=""></div>
<script type="module" src="/joy.js"></script>
```

It loads `<bundle>/app.wasm` beside `joy.js` unless `data-joy-wasm` names
another URL, and passes `data-joy-flags` to `init`. A `joy:mount` event lets
the page set `detail.setup` to wire ports before `init` runs.

To mount by hand (verified), import the runtime directly:

```js
import {mount, loadCustomEffects} from './runtime.js';
loadCustomEffects(async () => ({default: ({defineEffect, defineSubscription, WireWriter}) => { /* ... */ }}));
const app = await mount({wasm: './app.wasm', root: document.getElementById('root'), flags: ''});
app.sendPort('name', 'text');        // Port.listen in Roc
app.onPort('name', text => { });     // Port.send in Roc
```

`mount` rejects unknown options; `wasm` (a URL or bytes), `root` and `flags`
(a string, `""` when unused) are required. Passing bytes lets the page check
the wasm against a digest first. Without hydration, mounting clears `root`
and renders the app into it, so markup inside `root` works as a loading
placeholder. `www/runtime.js` is self-contained (no dynamic imports), so
serving it alone with the wasm is enough for an app whose effects are its
own custom ones. A platform module's effect then has no JavaScript and
does nothing, which no build step catches: `DOM.show_modal` left a dialog
closed in Chromium (Joy 0.35.0, air_hockey, 2026-12-08). Adding
`www/features/*.js` to a hand-built runtime was not tried; Joy's
`tools/runtime` does it for `./joy build`. Serve `.wasm` as
`application/wasm` so the browser can compile while downloading.

## Joy's own tools

Joy's documentation creates projects with `roc run <joy-cli-url> init` and
works with `./joy dev` (a server on port 8000 with hot reload) and
`./joy build` (a `dist/` with hashed assets and a `runtime.js` trimmed to the
effects the wasm uses). These were not exercised for this skill; check the
project's Joy version and its guide before relying on their flags.
`--joy-checkout` and `JOY_PROJECT_ROOT` build against a local Joy checkout.
