---
name: writing-elm
description: Write, test, review or debug Elm code, elm.json projects and Elm builds. Covers the Elm compiler from nixpkgs, offline Nix builds with elm-test-rs and elm-review, domain modeling, The Elm Architecture at scale, JSON decoder traps, JavaScript interop, rendering performance and the compile errors agents commonly hit. Use for Elm source, elm.json, elm-test/elm-review setup or Elm packaging; not merely for serving an already-built Elm bundle.
metadata:
  tags: "writing-elm, skill, Elm, frontend, HTML, JS, JavaScript, ports, testing, Nix"
---

# Writing Elm

For frontend work, also follow [writing-frontend](../writing-frontend/SKILL.md).
It covers migration to Elm, browser integration and release behavior.

Researched on **2026-11-27**. The example project under `examples/` builds
with `--optimize`, passes `elm-format`, its tests and `elm-review`, all offline
in the Nix sandbox with Elm **0.19.2** from nixpkgs, and this repository's CI
reruns all of it on every commit. Claims marked *researched* come from
official docs and package metadata but were not exercised here.

Review after: **2027-02-27**. Past that date, re-check the toolchain
versions and tool behavior here against nixpkgs and the linked sources before
relying on them, then update this date and the research date.

## Establish the toolchain first

Read `elm.json` (`"elm-version"` and dependencies) and the project's Nix pin
before changing anything. `elm --version` must equal `elm.json`'s
`elm-version`, and the test runner must use the same compiler.

- **Use the Elm in the project's nixpkgs pin**, with nixpkgs' `elm-format`,
  `elm-test-rs` and `elm-review`. As of 2026-11-27 that is **0.19.2**. Do not
  install the compiler from npm or a release download.
- Elm 0.19.2 brought faster builds and **no language changes**, so 0.19.1
  code, tutorials and packages still apply. Upgrading means changing
  `elm-version`, the compiler and the test runner together, by advancing the
  nixpkgs pin.
- Builds and checks run inside Nix with no network. Copy the example's
  `default.nix`, `checks.nix` and `nix/` directory, and read
  [toolchain and Nix](references/toolchain-and-nix.frontmatter.md) before setting up or
  changing an Elm build, test runner, minifier or elm-review.

## Verification loop

1. `elm make src/Main.elm --output=/dev/null` while editing.
2. `elm make src/Main.elm --optimize` for release. It refuses to generate
   output if any `Debug.log`, `Debug.todo` or `Debug.toString` remains. Judge
   by the exit status and the output file: Elm prints "Success! Compiled N
   modules." before the DEBUG REMNANTS failure.
3. `elm-format --validate src tests review/src`. Never hand-align code;
   elm-format has no options by design.
4. `elm-test-rs --offline --compiler "$(command -v elm)"` and
   `elm-review --offline --compiler "$(command -v elm)"`.
5. `nix flake check`, with `default.nix` exposed as the package and as a
   check, and `checks.nix` as a check. [checks.nix](examples/checks.nix) runs
   steps 3 and 4 in the sandbox; `./test` runs the flake checks.

**Elm code you write or change must pass elm-review before you report the
work done**, along with the formatter and tests. Fix findings rather than
disabling rules; on the example, elm-review caught unused constructor
arguments, missing `let` annotations and unexposed types. If the project has
no `review/` configuration, add one as
[toolchain and Nix](references/toolchain-and-nix.frontmatter.md#elm-review) describes and
wire it into the checks. Running `elm-review --template ...` without a local
configuration does not work: the template targets Elm 0.19.1 and fails with
ELM VERSION MISMATCH.

A public function annotation makes each local type it names part of the module
interface. Expose the type name or use an inline annotation, including for
extensible record aliases. Elm can compile while `NoMissingTypeExpose` still
fails. Expose an opaque custom type by name to keep its constructors private.
For a browser entry with no Elm callers, use `port module TimeControls exposing
(main)`. JavaScript still receives the declared ports. Keeping `Model` and
`Msg` private lets them refer to private records added later, such as
`SaveStatus`.

**`elm-review --fix-all` deletes code it thinks is unused.** Its `NoUnused`
fixes remove exports, functions, type aliases and constructors that nothing
uses yet, and re-run until none remain, so code written ahead of its callers
(a module the next commit will use, a constructor a later port will create)
disappears, sometimes down to one constructor of a type. Apply fixes with
`--rules NoPrematureLetComputation,Simplify,...` naming only the rules you
mean, review the diff before keeping it, and commit first so the fixer cannot
destroy uncommitted work.

**Keep branch-only computations and their inputs in that branch.**
When `NoPrematureLetComputation` flags the final expression, trace its
bindings back to the branch guard. After the guard rules out a helm turn,
only the active branch needs the turn angle, target heading and chart lookup.
Move those bindings together so the next review can check the whole change.

When adding an early return to an existing pipeline, scan the surrounding
`let` for values that the new exit skips. A recovery dock used only by the
last pipeline step can be computed at that step. A steering correction used
only when the vehicle moves belongs inside the moving branch. Run the
pinned formatter and review together after moving these bindings.

Treat a `Maybe.map`, `Maybe.mapN` or `Maybe.andThen` callback as a branch.
If a value only feeds the callback, bind it inside that callback. For
example, when four readings must all be present to build a pose, compute
the rotation in the function passed to `Maybe.map4`. An outer `let` would
compute it even when a reading is missing. A named local function keeps
a longer callback readable and delays that work until the call.

A successful compile proves types, not behavior. Test decoders against real
payloads, including missing, `null` and wrong-typed fields.

**Negate a call's result with parentheses.** Use `-(rad heading)` or
`negate (rad heading)` when porting JavaScript's `-rad(heading)`. Elm reads
`-rad heading` as applying the negated function to the argument and reports
that it cannot negate `Float -> Float`. A bare `-heading` is fine.

**Check the numeric range of `truncate` and `//` on the JavaScript target.**
Both use signed 32-bit coercion in Elm's JavaScript kernel. They wrap larger
numbers even when the `Int` value would still fit exactly in a JavaScript
number. For wide clocks and saved counters, use `ceiling` on negative values
and `floor` on nonnegative values when truncating a `Float` toward zero.
Compare the compiled result to the previous implementation on both sides
of ±2³¹ and at the domain's actual limits. In Quiet Depths, saved contact
numbers avoid `//` for this reason, and a 1,000-hour saved clock exposed the
same wrap in torpedo ETA formatting with `truncate`.

## Model the domain before writing views

- Replace booleans, strings and clusters of `Maybe` fields with custom types.
  `{ loading : Bool, error : Maybe String, data : Maybe a }` allows impossible
  states; `type Remote a = Loading | Failed Http.Error | Loaded a` does not.
- Wrap identifiers and validated values in opaque types with smart
  constructors (`type CardId = CardId String`, exposing the type but not the
  constructor). Parse untrusted input once at the boundary into precise types.
- Keep structured errors such as `Http.Error` in the model and render them in
  `view`, rather than flattening them to strings in `update`.
- For grouping by a constructor that carries data, add a payload-free kind
  type (`StatusKind`) instead of placeholder values such as `Blocked ""`.
- Derive an "every value" list from an exhaustive `case` (see `allKinds` in
  [Card.elm](examples/src/Card.elm)) so a new constructor cannot be silently
  left out of menus or columns.
- Annotate every top-level definition and every `let` binding. Elm rejects
  shadowing in parameters, local bindings, and patterns. Check names against
  the entire module, including private definitions declared later. Give a
  top-level decoder a role in its name, such as `shipDecoder`. This leaves
  `ship` available for the local value in functions that use it. In a browser
  module with a top-level `view`, bind `Switch requestedView ->`.
- Record aliases define constructors with the alias's name. When a pattern
  unexpectedly resolves to a record constructor, check the alias names as
  well as the imports. For example, use `RovOrders` for a record and
  `UiStation.Rov` for the station variant.
- Before passing a domain record to a function typed with an extensible
  record, compare their shared field types and look up an existing caller.
  Extra fields are accepted, but shared fields must match exactly, including
  nested records and `Maybe` wrappers. For example, a patrol's environment
  configuration can be required on the world and optional on a weather
  function's input. Reuse the caller's projection if you need that weather
  function, or read the concrete configuration if that already answers the
  question.
- A message carries only data its handler uses: `Time.every 1000 (\_ -> Tick)`
  rather than `Tick Time.Posix` with the time ignored.

Read [architecture](references/architecture.frontmatter.md) for scaling an app, effects,
interop, rendering performance and testing.

## JSON decoding: the trap that compiles

`Json.Decode.maybe` and `oneOf [ field ..., succeed default ]` treat a field
that is **present but malformed** exactly like a missing one. A wrong-typed
`assignee` becomes `Nothing`, and one malformed nested item silently empties
a whole `subtasks` list. An unaided agent wrote both patterns in testing and
then described its own code as failing on bad input, which it does not. Fall
back only when the field is absent:

```elm
optional : String -> Decoder a -> Decoder (Maybe a)
optional name valueDecoder =
    Decode.oneOf
        [ Decode.field name Decode.value |> Decode.map (\_ -> True)
        , Decode.succeed False
        ]
        |> Decode.andThen
            (\present ->
                if present then
                    Decode.map Just (Decode.field name valueDecoder)

                else
                    Decode.succeed Nothing
            )
```

[DecodeField.elm](examples/src/DecodeField.elm) adds the `null`-tolerant form,
and [Tests.elm](examples/tests/Tests.elm) proves both the trap and the fix.
Recursive decoders need `Decode.lazy`; tagged unions decode with `andThen` on
the tag; report failures with `Decode.errorToString`. Read
[JSON](references/json.frontmatter.md) before writing or reviewing decoders or encoders.

## Architecture in brief

- Choose the lightest program: `Browser.element` to embed in a page,
  `Browser.document` to own the body, `Browser.application` for URL routing.
- Do not build nested "components" with their own `Model`/`Msg`/`update` by
  default. Use view functions that take data and message constructors; give a
  page or a genuinely stateful widget its own module when it earns it.
- Organize modules around a central type. Split along types when a file
  passes about 500 lines (the fleet's limit) rather than into
  Model/Update/View files.
- `subscriptions` is a pure function of the model: return `Sub.none` to stop.
  `Cmd.batch` runs commands in no guaranteed order.
- Decode flags from `Json.Decode.Value`. Prefer one tagged port pair over a
  port per JavaScript function. Ports are asynchronous, carry only
  JSON-compatible values, and are not allowed in published packages.

### Check the compiled boundary

For multiple Elm mounts, derive the entry points, flag shapes and port
directions from Elm. Quiet Depths checks the optimized bundle against this
inventory. Check both missing and extra exports, each initializer, and
which side sends and subscribes. Reject unrecognized declarations instead of
silently dropping them. Exercise actual payloads in the browser too. A port
name alone cannot prove the decoder and adapter agree.

Optimized builds can rename internal record fields when the module graph
changes. Instrument a semantic operation, such as a lookup or a traversal.
If a probe must inspect emitted code, require the expected number of matches
at each insertion point. A missed probe must fail the check. Prove the
counter detects a slower implementation with identical output.

### Run examples and uploads through the same engine

For large binary inputs, keep raw bytes in the adapter or worker. Give Elm
an opaque input ID and metadata. Fetching a sample and choosing a file should
converge on the same validation and processing path. Invalidate the previous
result on edit. Bind exports to the analyzed input snapshot. Test that a
late reply for an old input cannot replace the current result.

Separate loading from processing when claiming local execution. Stage the
input and engine, disable network access, then trigger the real operation
and check its output. Model meaningful outcomes separately. A scan without
a text layer, a parsed document with zero matches and a failed parser call
for different next actions. Keep progress formatting pure and inject its
time input. Send worker failures to Elm so users can recover.

### Browser controls inside dialogs

A mounted Elm view can render controls while its containing dialog is still
closed. Before a browser test presses one, wait for `dialog.open`, the
control’s enabled state, and a hit test at the pointer coordinates when using
real input. Wait for the resulting port reply or native effect before checking
the readout. This covers independent startup of multiple Elm views and the
page that hosts them.

### Moving rules across the browser boundary

Before the long suite, run the affected host wiring tests from a checkout
that contains both the source and the installed Elm artifacts. Search for
the named handler, command table entry and retired source path in the
tests. If a source assertion followed an old inline calculation, keep its
command and effect checks and follow the new Elm dispatch. Exercise the
actual handler separately with input values that distinguish the rule
from an unconditional command or a missing effect.

For exact browser parity, compare numeric primitives at the edges as well
as ordinary inputs. When a port preserves the output of native
`Math.exp` or `Math.hypot`, pass that primitive into the compiled Elm
calculation if a replacement produces different bits. Test the exported
browser entry point with the same arguments as the original.

A comparison between two Elm floats can give an ordering for NaN in the
optimized JavaScript. For a port of JavaScript's `a > b`, write `b < a`.
Use a strict comparison plus equality for inclusive bounds when NaN must
fail them. Exercise NaN and signed zero through the compiled entry point
where the input contract permits them.

## Compile errors agents commonly hit

| Mistake | Fix |
|---|---|
| `{ model.sub \| x = 1 }` (PROBLEM IN RECORD) | bind `model.sub` in a `let`, then update it |
| a module named `Task`, `List`, `Dict`, ... (AMBIGUOUS IMPORT) | a domain name (`Card`) |
| importing an indirect dependency (MODULE NOT FOUND) | `elm install` it to make it direct |
| a parameter named like a top-level value (SHADOWING) | a distinct name (`cardStatus`) |
| a tuple of four or more | a record |
| `/` on `Int`, or `//` on `Float` | `//` for `Int`, `toFloat n / 2` for `Float` |

When passing an asymmetric operator as a function, write the lambda with
both operands in order. Use `\time -> time >= 0` for a nonnegative saved
timestamp and `\label -> " · " ++ label` for a caption prefix. Both
`((<=) 0)` and `((++) " · ")` compile, but a project's
`NoConfusingPrefixOperator` review rule can reject them.

Read [mistakes](references/mistakes.frontmatter.md) for the full catalog with causes and
fixes: numeric types, `comparable` keys, recursion depth, DOM pitfalls,
interop and tooling.

### JavaScript string offsets

For JavaScript text contracts that index UTF-16, use `String.indexes` and
`String.slice` at the original code-unit offsets. Elm character traversal such
as `String.map` can consume the next unit after an unpaired high surrogate.
A port of JavaScript’s default word boundary can inspect the one-unit slices on
each side of a token against the ASCII letters, digits, and underscore. Include
both lone surrogates and ordinary non-ASCII characters in parity fixtures.

## Dependencies

Add packages with `elm install author/package`, including packages that are
already indirect dependencies but are now imported directly. Set up tests
with `elm-test-rs init`: in an application, `elm install elm-explorations/test`
wrongly lands in production `dependencies`. Review the `elm.json` diff instead
of piping `yes` into prompts, never hand-edit application dependency
versions, and keep `elm-stuff/` out of version control. Regenerate
`elm-srcs.nix` with `elm2nix convert` whenever an `elm.json` changes, in the
application and in `review/`; evaluation fails until you do.

## Worked example

[examples/](examples/) is a small `Browser.element` board: decoded flags,
an opaque `CardId`, a `Remote` loading type, strict optional-field decoders, a
recursive decoder, an exhaustive kind list, a keyed list, a conditional
subscription and one tagged port. [default.nix](examples/default.nix) builds
it offline with nixpkgs' Elm and the official minifier settings,
[checks.nix](examples/checks.nix) runs elm-format, the
[tests](examples/tests/Tests.elm) and elm-review with the
[standard rule set](examples/review/src/ReviewConfig.elm), and
[nix/elm-home.nix](examples/nix/elm-home.nix) supplies the packages offline.
