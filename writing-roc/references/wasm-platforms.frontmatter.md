---json
{"skill":"writing-roc","description":"WebAssembly platforms and hosts","tags":["writing-roc","reference","Roc","WASM","WebAssembly","platforms"]}
---

# WebAssembly platforms and hosts

Verified on 2026-12-07 with the Roc 0.1.0 release binary (tag `0.1.0`, commit
`ee835686`) and Zig 0.17.1 on Linux x86_64, building `--target=wasm32` and
running the result in Node.js 24 and Chromium. The runnable version of this
recipe is [examples/wasm-platform](../examples/wasm-platform), built and
exercised by the skill's flake check.

## Shape of a wasm32 platform

```roc
platform ""
	requires {
		step! : () => {}
	}
	exposes [Io, Math]
	packages {}
	provides { "roc_step": step_for_host! }
	hosted {
		"ex_hypot": Math.hypot!,
		"ex_io_get": Io.get!,
		"ex_io_set": Io.set!,
	}
	targets: {
		inputs_dir: "targets/",
		wasm32: {
			inputs: ["host.wasm", app],
			output: Shared,
			exports: ["roc_step", "ex_io_ptr", "ex_io_len"],
		},
	}

import Math
import Io

step_for_host! : () => {}
step_for_host! = || step!()
```

- `targets:` takes the colon. Each target reads its inputs from a
  subdirectory named after the target: `host.wasm` above must be at
  `targets/wasm32/host.wasm`. The compiler reports the expected path when
  it is missing.
- `output: Shared` produces a reactor module: no entry point, the embedder
  calls exports. The `exports` list is the complete export set; any other
  symbol is stripped, however the host declares it. `memory`,
  `__stack_pointer`, `__stack_low` and `__stack_high` are exported as well.
- wasm32 builds need a relocatable host object or archive. Without one the
  build fails with "wasm32 LLVM builds require a relocatable wasm platform
  file or archive."

## Keeping app state between calls

A platform that calls the app repeatedly, such as a game session or an
Elm-style model, can let Roc own the state: require a platform-level type and
hand it to the host as an opaque `Box`:

```roc
	requires {
		[Session : session] for bot! : () => {},
		session_event! : Session, U64 => Session,
		session_new! : () => Session,
		step! : () => {}
	}
	provides {
		"roc_session_new": session_new_for_host!,
		"roc_session_event": session_event_for_host!,
		"roc_session_drop": session_drop_for_host,
	}

session_new_for_host! : () => Box(Session)
session_new_for_host! = || Box.box(session_new!())

session_event_for_host! : Box(Session), U64 => Box(Session)
session_event_for_host! = |boxed, kind| Box.box(session_event!(Box.unbox(boxed), kind))

session_drop_for_host : Box(Session) -> {}
session_drop_for_host = |_| {}
```

A `Box` crosses the C ABI as one pointer: the host declares
`extern fn roc_session_event(session: *anyopaque, kind: u64) callconv(.c)
*anyopaque`, keeps the returned pointer, and passes it back on the next call;
Roc consumes the box it receives. To free the state, pass the box to the drop
entry point. The app declares the type in its header,
`app [Session, session_new!, ...]`, with `Session : MyModule.Session`.

Roc 0.1.0's formatter sorts `requires` entries alphabetically, but the
`[Session : session] for` clause must stay on the first entry for the header
to parse. Put the clause on the entry that sorts first, even when that entry
does not use the type; otherwise `roc fmt` produces a header the compiler
rejects (verified on 0.1.0).

## Hosted functions are always effectful

```roc
# Math.roc
Math := [].{
	hypot! : F64, F64 => F64
}
```

Declaring a hosted function with `->` is an error: "Every function the host
provides is effectful." Code that calls one must itself be effectful (`=>`,
name ending in `!`). This matters for platforms whose application entry points
are pure, such as Elm-architecture `update` functions: they cannot call host
functions directly, only return effects as data.

A hosted function the host neither defines nor references does not become
a wasm import. The compiler emits `unreachable` at each call, so the program
traps at runtime. Define every hosted symbol in the host, even if it only
forwards to an import.

Application modules may import platform modules (`import pf.Math` in a module
the app imports), and type modules may nest type aliases in their associated
block (`Physics :: [].{ Point : { x : F64, y : F64 } ... }`).

## A Zig host for wasm32

Build the host object with Zig 0.17.1:

```sh
zig build-obj -target wasm32-freestanding -O ReleaseSmall -fno-entry \
  platform/host.zig -femit-bin=platform/targets/wasm32/host.wasm
```

The host defines Roc's six runtime callbacks with the C calling convention:
`roc_alloc(len, alignment)`, `roc_dealloc(ptr, alignment)`,
`roc_realloc(ptr, new_len, alignment)`, `roc_dbg(ptr, len)`,
`roc_expect_failed(ptr, len)` and `roc_crashed(ptr, len)`. `roc_dealloc`
receives no length, so record it in a header ahead of each block; 16 bytes
keeps every alignment Roc requests on wasm32. See
[the example host](../examples/wasm-platform/platform/host.zig).

Hosted functions use the C ABI with scalars passed directly: `F64, F64 => F64`
is `fn (f64, f64) callconv(.c) f64`, `U64 => F64` takes a `u64` (a wasm
`i64`), and `U64, F64 => {}` returns `void`.

## Calling another wasm module wasm to wasm

To let Roc code call functions exported by another WebAssembly module, such
as a math library, have the host forward each hosted function to an import
named like that module's export:

```zig
const math = struct {
    extern "math" fn cr_hypot(x: f64, y: f64) f64;
};

export fn ex_hypot(x: f64, y: f64) callconv(.c) f64 {
    return math.cr_hypot(x, y);
}
```

The built module then imports `math.cr_hypot`. Host imports that nothing can
reach are dropped at link time: a reporting callback used only by
`roc_dbg`, `roc_expect_failed` and `roc_crashed` appears only when the Roc
program can reach one of those at runtime. Pass it anyway; extra entries in an
import object are ignored. Instantiate the library first and pass its exports
as that import module:

```js
const library = new WebAssembly.Instance(libraryModule, {}).exports;
const {exports} = new WebAssembly.Instance(rocModule, {
  math: {cr_hypot: library.cr_hypot},
  env: {ex_report: report},
});
```

Engines call an imported wasm function directly; no JavaScript runs between
the two modules. This is how a Roc simulation can use a pinned, correctly
rounded math library instead of Roc's builtins.

## Passing data across the boundary

Roc's record and list layouts are part of the compiler's ABI. A simple stable
interface is a fixed array of `f64` owned by the host, read and written by
hosted `Io.get!(slot)` and `Io.set!(slot, value)` calls on the Roc side, with
the host exporting the array's address and length:

```js
let slots = null;
const io = () => {
  // A growing memory detaches earlier views.
  if (!slots || slots.buffer !== exports.memory.buffer) {
    slots = new Float64Array(exports.memory.buffer, exports.ex_io_ptr(), exports.ex_io_len());
  }
  return slots;
};
io()[0] = 3; io()[1] = 4;
exports.roc_step();
console.log(io()[2]);
```

A hosted call per value costs little next to a JavaScript boundary crossing,
and it keeps the embedder independent of Roc's internal representations.

## Determinism notes

- `+ - * /` and `F64.sqrt` on wasm32 are IEEE-754 binary64 operations, which
  produce the same bits on every conforming engine. Core WebAssembly has no
  fused multiply-add, so `a + b * c` stays two rounded operations.
- Roc's transcendental builtins (`sin`, `cos`, `pow` and others) are fdlibm
  ports evaluated without FMA, so they agree across targets, but they are not
  correctly rounded. A program that must match another implementation
  bit for bit should take those functions from a shared library, as above.
- `F64.max` and `F64.min` are `if a > b a else b` and `if a < b a else b`.
  WebAssembly's `f64.max`/`f64.min` and JavaScript's `Math.max`/`Math.min`
  return NaN when either input is NaN and order `-0` below `+0`. Write a
  helper with those rules when matching such code bit for bit.
- An `F64`-typed decimal literal parses to the nearest binary64 value: 54
  constants from a JavaScript physics module, including
  `0.0020833333333333333`, matched JavaScript's parse bit for bit. Write a
  leading zero (`0.5`, not `.5`); a leading dot does not parse.

## Sending all arithmetic through a library

Native binary64 arithmetic is already deterministic on wasm32, but a project
may require every rounding operation to come from one library, so that a
Roc module and another program provably use the same code. Roc operators
cannot be effectful, so the arithmetic itself becomes hosted calls: declare
`add! : F64, F64 => F64` and friends in the hosted module, forward each from
the Zig host to the library's export (for example core_math_wasm's
`cm_add_f64`), and write `add!(a, mul!(b, c))` where the source said
`a + b * c`, keeping the original evaluation order. Every function that does
arithmetic becomes effectful; effectful local closures (`at! = |a, c| ...`),
effectful calls inside record fields and inside `and` conditions all
compile (verified on 0.1.0, air_hockey `8f4e970`).

Make the rule a build check, because the type checker cannot tell a
forgotten `+` from an intended one: disassemble the linked module with
wabt's `wasm-objdump -d` and fail on `(f32|f64|f32x4|f64x2).(add|sub|mul|div|sqrt)`.
Also require the expected imports (`wasm-objdump -x -j Import`) and some
float code in the disassembly, so a format change or an empty module cannot
pass vacuously. Exact instructions (comparisons, `f64.neg`, `f64.abs`,
`f64.floor`, integer conversions) can stay. Observed on 0.1.0:

- Top-level constants derived from literals (`right = width - r`) are
  evaluated at compile time and leave no instructions.
- `F64.round_to_u64_try` compiles to `x + 0.5` then `f64.floor` (and
  `x - 0.5` then `f64.ceil`), which such a check flags. For a value known to
  be a whole number, `floor_to_u64_try` converts without arithmetic.
- The cost of a call per operation was about 47% per physics step through a
  JavaScript interface in Node, still a few microseconds.
