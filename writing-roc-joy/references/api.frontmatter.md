---json
{"skill":"writing-roc-joy","description":"Joy's API","tags":["writing-roc-joy","reference","Roc","Joy","API","frontend"]}
---

# Joy's API

From the Joy 0.35.0 and joy-html 0.18.0 sources, with the parts marked
"verified" exercised by [the example](../examples/game-shell) in Chromium.

## Modules

The platform exposes `Effect`, `Sub`, `Wire`, `Http`, `Time`, `Keyboard`,
`Console`, `DOM`, `Navigation`, `Clipboard`, `Port`, `WebCrypto` and `Media`
(`import pf.Time`). Views come from the joy-html package: `import html.Html
exposing [div, text, button]` and `import html.Attribute exposing [id, style,
on_click]`.

A few common signatures:

```roc
Console.log : Str -> Effect(msg)
Time.after : U32, (I64 -> msg) -> Effect(msg)       # one-shot, delivers Date.now()
Time.every : U32, (I64 -> msg) -> Sub(msg)          # setInterval
Time.debounce : Str, U32, (I64 -> msg) -> Effect(msg)
Keyboard.on_down : (Sub.KeyEvent -> msg) -> Sub(msg)
Keyboard.on_down_keys_prevent_default : List(Str), (Sub.KeyEvent -> msg) -> Sub(msg)
DOM.focus : Str -> Effect(msg)                      # by element id
DOM.set_title : Str -> Effect(msg)
Port.listen : Str, (Str -> msg) -> Sub(msg)
Port.send : Str, Str -> Effect(msg)
Effect.map : Effect(a), (a -> b) -> Effect(b)       # wrap a page's messages
Sub.map : Sub(a), (a -> b) -> Sub(b)
```

`Sub.KeyEvent` is `{ key, code : Str, ctrl, shift, alt, meta, repeat,
is_composing : Bool }`. Subscriptions are identified by id and arguments:
changing `Time.every(1000, f)` to `Time.every(500, f)` restarts the timer.

## Events

Attribute handlers take typed functions (verified for `on_pointer_down`):

```roc
div([id("pad"), style([("touch-action", "none")]),
	on_pointer_down(|e| Pressed(e)),
	on_pointer("pointermove", |e| Dragged(e)).prevent_default()],
	[text("drag here")])
```

The runtime adds each handler to its own node, so `on("cancel", Msg)` on a
`<dialog>` hears events that do not bubble (verified in Chromium). For
attributes without a helper, use `attribute(name, value)`, `data(name,
value)` and `aria(name, value)`; `<output>` and other elements without a
function come from `element("output", attrs, children)`. `width` and `height`
take a `U64`.

`Attribute.PointerEvent` is `{ client_x, client_y, page_x, page_y, offset_x,
offset_y : F64, button, buttons : U8, ctrl, shift, alt, meta : Bool }`. It has
no pointer id, pressure or contact size, so multi-touch tracking and pointer
capture need a custom subscription (below). `on_keydown`, `on_keyup`,
`on_key`, `on_input`, `on_change`, `on_check`, `on_submit`, `on_file` and
`on_visible` cover the rest.

## Custom JavaScript effects

Anything Joy lacks (Canvas, `requestAnimationFrame`, WebRTC, a service worker)
is a custom effect or subscription: a Roc function that names an id and
passes Wire-encoded arguments, and JavaScript registered under that id.

```roc
draw : F64, F64 -> Effect(msg)
draw = |x, y| Effect.send("my_game/draw", Wire.writer({}).f64(x).f64(y).done())

frames : (List(U8) -> msg) -> Sub(msg)
frames = |to_msg| Sub.listen("my_game/frames", [], to_msg)

ask : (List(U8) -> msg) -> Effect(msg)
ask = |to_msg| Effect.call("my_game/locale", [], to_msg)
```

- `Effect.send(id, args)` runs JavaScript that answers nothing.
- `Effect.call(id, args, |reply| msg)` delivers the answer as a message. Pass
  the reply through `Effect.reply(bytes)`, which returns
  `Try(List(U8), [EffectFailed({ name, message })])`.
- `Sub.listen(id, args, |bytes| msg)` delivers each event the JavaScript
  emits while the subscription is active.
- Ids must be string literals written in the call: at most 100 bytes of
  letters, digits and `_ - . /`. The compiler marks them in the wasm, and a
  production build includes only the JavaScript for ids it finds there. An id
  built at runtime works in development and fails once built.

The JavaScript side (verified):

```js
defineEffect('my_game/draw', (args, host) => { paint(args.f64(), args.f64()); });
defineSubscription('my_game/frames', (args, host, emit) => {
  let id = requestAnimationFrame(function tick(now) {
    emit(new WireWriter().u32(stepsDue(now)));
    id = requestAnimationFrame(tick);
  });
  return () => cancelAnimationFrame(id);     // called when the app unsubscribes
});
```

`runtime.js` also exports `defineEffect`, `defineSubscription`, `WireWriter`,
`WireReader` and `NO_REPLY`, so a hand-mounted page can import and call them
directly before `mount` instead of going through `loadCustomEffects`
(verified). A subscription's JavaScript can keep its `emit` and call it
whenever the page has news; queue events the page produces before the
subscription starts and flush them when it does.

An effect's answer may be a `WireWriter`, bytes, nothing, `NO_REPLY`, or a
Promise of one; throwing fails the call with the error's name and message. In
a Joy project these live in `.js` files beside the Roc modules that call them,
and Joy's build bundles them. When mounting by hand, register them before
`mount` with `loadCustomEffects(async () => ({ default: ({ defineEffect,
defineSubscription, WireWriter }) => { ... } }))` (verified).

## The Wire format

Each value is a one-byte tag followed by its little-endian payload: `u8` (1),
`u16` (2), `u32` (3), `u64` (4), `i64` (5), `f64` (6, the raw IEEE-754 bits),
`bool` (7), `bytes` (8) and `str` (9), the last two with a `u32` length.

```roc
args = Wire.writer({}).u32(2).f64(0.5).str("hi").done()
when_read = Wire.reader(bytes).u32()   # Try((U32, Wire.Reader), Wire.Problem)
```

Read values in the order they were written; `Wire.explain(problem)` turns a
mismatch into a sentence. In JavaScript, `new WireWriter().u32(2).f64(0.5)`
writes and `args.u32()`, `args.f64()` read. `u64()` and `i64()` return a
JavaScript number, so values above 2^53 lose precision there.

## Testing

`roc test` runs top-level `expect`s in the app and its local modules. To test
`update` and `subscriptions` without a browser, inspect effects and
subscriptions as data: `Effect.identity(effect)` and `Sub.identity(sub)` return
`{ id, args }`, and `Sub.deliver(sub, bytes)` produces the message a
subscription would send for an event. `Effect.identity(e).id` compares equal
to the id's string literal (verified).

With the platform as a local path, `roc test` also runs Joy's and joy-html's
own expectations, about 230 of them, so a passing total says little about
the app's. Break one of your expects once to see that it runs.

Roc details that come up in `update` and decoders (verified with Roc 0.1.0):
tag constructors are not functions, so write `map_err(|p| BadWire(p))`, not
`map_err(BadWire)`; `Try` has no `try` or `and_then` method, so chain with a
`match` or a helper; `Wire.Reader` has no equality, so a `Try((Bool,
Wire.Reader), _)` cannot be compared with `==`; and `.0` on the result of
`?` is ambiguous, so destructure: `(value, _) = reader.str()?`.
