---json
{"skill":"writing-roc-joy","description":"Games and deterministic simulations with Joy","tags":["writing-roc-joy","reference","Roc","Joy","games","simulation","determinism"]}
---

# Games and deterministic simulations with Joy

Joy renders a DOM and runs a pure `update` per message. A game adds a frame
loop, drawing, input at frame rate and often networking, none of which Joy
provides. Its custom effects make each of them a small JavaScript piece.

## Where the simulation runs

- **Inside `update`.** A fixed-step simulation written in pure Roc, using
  only Roc's own arithmetic, runs fine in `update`. Every player runs the
  same wasm bytes, and wasm's `f64` arithmetic gives the same bits on every
  engine, so the simulation stays deterministic across browsers.
- **In its own wasm module.** Pure code cannot call the host, and Joy binds no
  extra imports, so a simulation that must call a correctly rounded math
  library (or match another implementation bit for bit) runs as a separate
  Roc module on a small custom platform whose host forwards to the library.
  JavaScript drives that module each frame; Joy keeps the interface. The
  platform recipe is in `writing-roc`'s wasm-platforms reference.

Roc's transcendental builtins are fdlibm ports evaluated without fused
multiply-add: identical across engines for the same wasm, but not correctly
rounded. That matters only when results must agree with a different program.

## Frame loop

Do not drive a game with `Time.every`: it is `setInterval`, unaligned with
display frames and throttled in background tabs. Write a custom subscription
that runs `requestAnimationFrame` with a fixed-step accumulator and emits how
many steps are due, then step that many times in `update`:

```roc
Frames(bytes) =>
	match Wire.reader(bytes).u32() {
		Ok((due, _)) => {
			next = run(model, due)
			(next, [Effect.send("my_game/draw", encode(next))])
		}
		Err(_) => (model, [])
	}
```

Each emitted event costs a wasm `update` and a view diff, so emit once per
frame with a step count rather than once per step, and keep `view` cheap
during play. Measure on the target phones; Joy's per-frame cost on mobile is
not established here.

## Drawing

Send the state to a custom draw effect and paint a Canvas from JavaScript,
or let the JavaScript game loop read the simulation module directly. Give the
canvas a stable `id` and leave its contents to JavaScript; whether a view
change can replace the element is not established here, so keep the canvas
element's attributes constant across renders.

## Laying out the interface around a canvas

Keep the canvas out of Joy's tree entirely: make the mount root and the
view's root element `display: contents`, so the elements the app renders
become grid items of the page's container, and place the canvas there as a
sibling with its own grid area. Joy then never renders, patches or replaces
the canvas, and the drawing code can hold the element from page load
(verified in Chromium, air_hockey `5a81913`):

```css
main { display: grid; grid-template-areas: "header" "score" "table" "footer"; }
#ui, .ui { display: contents; }   /* mount root and the view's root div */
header { grid-area: header; }  canvas { grid-area: table; }
```

## Modal dialogs

Open and close a `<dialog>` with an effect that calls `showModal()` and
`close()`. Do not learn about closes from the dialog's `close` event: it runs
as a later task, and if an effect reopens the dialog first (say a network
event arrives just after the person closed it), Chromium does not fire it,
and the app keeps believing the dialog is open. Handle the close button as an
ordinary `on_click` (not `<form method="dialog">`) and Escape as
`on("cancel", Msg)`, both synchronous. If a browser closes the dialog
without `cancel`, have the page report its `close` event only when the
dialog is still closed by the time the event runs (verified in Chromium).

The model's `open` flag and the page's dialog are two copies of one fact.
Derive the open and close effects from the flag in one place, never by
hand in each branch: wrap `update` so every message goes through it, and
append an effect whenever `open` differs between the model before and
after. No branch can then change the flag and forget the dialog, and the
branches stop mentioning the dialog at all. Air Hockey sent the effects by
hand, and one branch cleared the flag without closing the dialog, so its
close button did nothing (air_hockey `71534dd` fixed the branch, and
`484ba46` the structure; disabling the wrapper there fails six expects):

```roc
## `change` is what `update` was: it handles each message.
update = |model, msg| {
	(next, effects) = change(model, msg)
	shown = if (next.lobby.open == model.lobby.open) [] else [show_lobby(next.lobby.open)]
	(next, effects.concat(shown))
}
```

Joy's `DOM.show_modal` and `DOM.close_modal` do the opening and closing,
but their JavaScript is not in the bare `www/runtime.js` (see
[build.md](build.frontmatter.md)). A site that serves that file alone needs its own
small custom effect instead.

## Input and networking

- `on_pointer_down` and friends report one pointer without an id. Track
  several touches, or capture a pointer during a drag, with a custom
  subscription over the DOM's pointer events.
- Keep WebRTC in JavaScript: offers and answers through `Effect.call`, data
  channel messages delivered as `Sub.listen` events, outgoing packets through
  `Effect.send`, all Wire-encoded bytes.
- A service worker is a plain file registered from the page; Joy has no
  support for it and needs none. List the app's hashed assets in its cache
  yourself.
