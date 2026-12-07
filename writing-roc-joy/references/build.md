# Building and serving a Joy app

## What the platform bundle holds

The Joy 0.35.0 release URL is a zstd tarball (sha256
`sha256-M4IqsmDSxNVnRG+aXfL/MNyRWjYdySzAW4g/L/QkysI=`) containing:

- `main.roc` and the platform modules;
- `targets/wasm32/host.wasm`, Joy's prebuilt Rust host, and
  `host-hot.wasm` for hot reloading;
- `www/runtime.js` (every feature, for development), `www/joy.js` (the
  loader), `www/features/*.js` and minified copies under `www/min/`.

joy-html 0.18.0 is a separate zstd tarball (sha256
`sha256-6FlEAvDWaBqEcgS/vPG/HzM3AcpnvG2vYKwJgYEwbt4=`).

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
the build directory, so the source stays what Joy's tools expect.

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
(a string, `""` when unused) are required. Serve `.wasm` as
`application/wasm` so the browser can compile while downloading.

## Joy's own tools

Joy's documentation creates projects with `roc run <joy-cli-url> init` and
works with `./joy dev` (a server on port 8000 with hot reload) and
`./joy build` (a `dist/` with hashed assets and a `runtime.js` trimmed to the
effects the wasm uses). These were not exercised for this skill; check the
project's Joy version and its guide before relying on their flags.
`--joy-checkout` and `JOY_PROJECT_ROOT` build against a local Joy checkout.
