---json
{"skill":"writing-roc","description":"Current Roc syntax","tags":["writing-roc","reference","Roc","syntax","language"]}
---

# Current Roc syntax

Scope: new Zig-based compiler; reviewed against Roc 0.1.0 (see `../SKILL.md`).
Resolve API names against the project's compiler/platform.

## Frequent syntax traps

| Purpose | Current form | Older form to avoid copying blindly |
|---|---|---|
| Function value | `\|x, y\| x + y` | `\x, y -> x + y` |
| Function call | `add(2, 3)` | `add 2 3` |
| Type application | `List(Str)`, `Try(I64, ParseErr)` | `List Str`, `Result I64 ParseErr` |
| Tag payload | `Ok(3)`, `Err(BadInput)` | `Ok 3` |
| Branching | `match x { ... }`, with `Ok(v) => v` branches on separate lines | `when x is` |
| Effects | `read! : Path => Try(Str, ReadErr)` | old `Task`-based API assumptions |
| Text interpolation | `"value=${n.to_str()}"` | expecting implicit numeric-to-string conversion |
| Record update | `{ ..old, count: 2 }` | `{ old & count: 2 }` |
| Built-in naming | `I64.from_str`, `List.fold` | camelCase names, `List.walk` |

Sources: [official syntax example](https://github.com/roc-lang/roc/blob/0.1.0/test/echo/all_syntax_test.roc),
[tutorial](https://github.com/roc-lang/roc/blob/0.1.0/docs/mini-tutorial-new-compiler.md).
The older column is a dialect warning, not a mechanical migration recipe.

`hosted` is a keyword (the platform header's section), so it cannot name a
record field: `{ ..model, hosted: x }` fails to parse with
`expected_expr_record_field_name ... KwHosted` (Roc 0.1.0, verified
2026-12-08). Pick another name, such as `table` or `host_settings`.

## Expressions and data

```roc
add : I64, I64 -> I64
add = |a, b| a + b

label = if add(1, 2) == 3 "three" else "other"
person = { name: "Ada", count: 1 }
updated = { ..person, count: 2 }
{ name, count } = updated
pair = (name, count)
names = ["Ada", "Grace"]
length = names.len()
mapped = names.map(|s| s.trim())
joined = mapped |> Str.join_with(", ")
```

Blocks return their last expression. Bindings, loops and `return` are statements;
use a block when they are needed inside an expression. Ordinary binding
reassignment/shadowing generates diagnostics. Local mutable loops use
`var $total = 0`, then `$total = $total + n`; inclusive ranges use `1..=10`.
`#` starts a comment; `##` introduces a documentation comment.

For a function `f(a, b)`, `a |> f(b)` passes the left side first. Dot-call methods
resolve statically through the value's type; they are not dynamic object dispatch.
So `record.field(x)` calls a method named `field`, even when the record has a
function in that field: Roc 0.1.0 reports a missing method. Bind the field to a
name first (`choose = on.level`, then `choose(x)`).

## Types and errors

Annotations go above definitions. Lowercase type names are variables, e.g.
`identity : a -> a`. A structural union can be `[Ready, Failed(Str)]`;
`Color := [Red, Blue]` defines a distinct nominal type. `::` makes a nominal
type opaque outside its module. `:` defines an alias, not a nominal type.
Use explicit construction for a numeric newtype, e.g. `UserId.(42)`.

```roc
first_number : List(Str) -> Try(I64, _)
first_number = |strings| {
	first = strings.first()?
	number = I64.from_str(first)?
	Ok(number)
}

message = match first_number(["7"]) {
	Ok(n) => n.to_str()
	Err(ListWasEmpty) => "empty input"
	Err(BadNumStr) => "invalid number"
}
```

`Try(a, e)` carries `Ok(a)` or `Err(e)`. Postfix `?` unwraps success or returns
the error from the enclosing function, which must return `Try`. `?? default`
supplies a fallback; it discards the error, so use it only intentionally.
`x ? |e| Mapped(e)` maps the error with a function, and `x ? Wrapped` wraps the
original error as a payload (`Err(Wrapped(BadNumStr))`). Error types are
structural tag unions that merge across `?`; a `Try` already held cannot widen
its error set, so rebuild it with `Ok(value?)` or `map_err`. `?` inside an
inline `expect` is a compile error. Match tags with payload parentheses. Lists
are homogeneous; list patterns include `[]`, `[head, .. as tail]`. Prefer
exhaustive named branches to `_` for closed, known outcomes. No null value is
needed; represent absence explicitly.

`return value` leaves a block early, in pure and effectful functions alike:

```roc
rail : Puck, F64 -> Puck
rail = |puck, nx| {
	if (puck.vx * nx >= 0.0) {
		return puck
	}
	{ ..puck, vx: F64.negate(puck.vx) }
}
```

Functions take all their arguments: there is no currying or partial
application, so write `|b| f(1, b)`. Polymorphic recursion is rejected;
mutual tail calls are eliminated.

## Numbers

Numeric types include signed/unsigned 8–128-bit integers, `F32`, `F64` and
fixed-point `Dec`. Unconstrained numbers default to `Dec`; annotate when
integer or IEEE floating-point behavior is required. Do not treat `Dec` as
arbitrary precision or assume overflow is impossible.

- Operators are methods: `+` is `plus`, `-` `minus`, `*` `times`, `/`
  `div_by`, `//` `div_trunc_by`, `%` `rem_by`. Both operands and the result
  share one type; there is no implicit widening between integer types.
  Comparisons cannot be chained.
- Integer overflow and integer division by zero crash, including through
  `+` (`250.U8 + 10`). Use `plus_wrap`, `plus_saturated`, `plus_try`,
  `plus_overflows` and the `minus`/`times` equivalents, or `div_try`, when
  that is the intended behavior. `F64` division by zero gives infinity;
  `Dec` division by zero crashes.
- Give a float literal its type with an annotation or a suffix:
  `0.61.F64`, `x : F64` then `x = 0.61`. Write the leading zero; `.5` does
  not parse. `F64` literals parse to the nearest binary64 value.
- Conversions: `n.to_f64()` on integers; on `F64`, `round_to_u64_try` (which
  compiles to an `f64.add` of 0.5 before flooring),
  `floor_to_u64_try`, `ceiling_to_u64_try` (each returns `Try`) and
  `to_u64_wrap`. `F64.to_bits` and `F64.from_bits` reinterpret the bits.
- `F64.negate(x)` flips the sign bit, so it turns `0.0` into `-0.0`.
  `F64.max` and `F64.min` are plain comparisons (`if a > b a else b`); they do
  not follow IEEE or WebAssembly rules for NaN and signed zeros.
- Transcendentals (`sin`, `cos`, `pow` and others) are fdlibm ports evaluated
  without fused multiply-add, so they agree across targets but are not
  correctly rounded. See [wasm-platforms.md](wasm-platforms.frontmatter.md#determinism-notes)
  for bit-exact work.
- A number in string interpolation needs `.to_str()`: `"${n}"` is a type
  mismatch.

Sources: [types](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/types.md),
[numbers](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/numbers.md),
[tag unions](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/tag-unions.md),
[static dispatch](https://github.com/roc-lang/roc/blob/0.1.0/docs/langref/static-dispatch.md).

## Tests

```roc
expect add(2, 3) == 5
expect first_number([]) == Err(ListWasEmpty)
expect first_number(["wrong"]) == Err(BadNumStr)
```

`roc test` discovers top-level expectations in the main module and imported
local modules, but not downloaded dependencies. Include required entrypoints
in the project's complete runner. `dbg value` is a diagnostic statement, not
an application logging API; optimization may change when diagnostics appear.

## Notes for Roc 0.1.0

Verified on the 0.1.0 release (Linux x86_64) unless marked otherwise. These
are API facts and gaps of this release, not permanent language rules.

- `List.rev` reverses a list (`list.rev()`); there is no `List.reverse`.
  `iter_rev()` walks backward without building a list.
- Scalar integers still have no shift methods: `x.shift_right_by(3)` on an
  `I64` is a missing-method error (only SIMD vector types shift). A signed
  arithmetic right shift by `n` is floor division by `2^n`:
  `x.div_floor_by(8192)` gives `-5` for `x = -40001`, while `//` truncates
  toward zero and gives `-4`. Bitwise `bitwise_and`, `bitwise_or`,
  `bitwise_xor` and `bitwise_not` exist.
- `var` rules: a `for` or `match` pattern cannot bind a `$var`; a value left
  unused in a loop body is an error, so write `_ = f()`; `$xs.append(x)` on a
  line by itself only warns, because its result is discarded.
- Redeclaring a name in the same scope is a warning, which makes the
  command exit with status 2.
- Ranges are values: `1..<5` and `1..=5`. Use `len_if_known()`, which returns
  `Ok(n)` or `Err(Unknown)`.
- Zero-argument functions are written `|| { ... }` with type `() => T` or
  `() -> T`.
- An effectful call inside a function annotated `->` reports the effectful
  name as not in scope.
- A value that is not a function cannot be polymorphic: `none : List(a)`
  with `none = []`, at the top level or in an associated block, is a
  `value is not polymorphic` error. Write a concrete type, `_` for the parts
  to infer, or make it a function of `{}` (`none : {} -> List(a)`,
  `none = |{}| []`, called as `none({})`). This catches shared effect
  constants in helper modules, such as `check : Effect.Effect(msg)` in a Joy
  app; write `check : {} -> Effect.Effect(msg)` instead.
- In a headerless script (`main! = |args| { ... }` with no `app` header),
  `echo!(s)` writes exactly `s` with no trailing newline.
- `roc check name` for an extensionless file is read as a package shorthand
  ("Nothing is installed under the name ..."). Write `roc check ./name`.
- Also confirmed working: `"\u(1b)"` escapes, `while` with `var` state,
  `Bool.True`/`Bool.False`, `and`/`or` in conditions, `!` for `Bool.not`,
  `I64.to_u64()`, `list.get(i) ?? fallback`, closures that capture locals,
  and record update with field punning (`{ ..puck, x, y }`).

## Verification evidence

On 2026-12-07 the pinned Roc 0.1.0 release binary (`Roc compiler version
0.1.0`) passed `fmt --check`, `check` and `test` on `examples/main.roc` with
all 16 expectations, and built and ran `examples/wasm-platform` in Node.js
(see [examples/checks.nix](../examples/checks.nix)). The same release built a
game physics core for wasm32 that matched a JavaScript reference bit for bit;
that project's evidence is the source of the determinism notes in
[wasm-platforms.md](wasm-platforms.frontmatter.md). Statements credited to the release's
documentation rather than a compiler run say so. No native macOS or Windows
compiler run is claimed.

An earlier pass on 2026-10-04 and 2026-10-06 used pre-release builds of the
new compiler; their observations are folded in above where 0.1.0 confirmed
them.
