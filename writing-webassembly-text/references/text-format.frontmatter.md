---json
{"skill":"writing-webassembly-text","description":"The text format","tags":["writing-webassembly-text","reference","WAT","WASM","syntax","format"]}
---

# The text format

Forms here follow the WebAssembly 3.0 specification's text grammar
(<https://webassembly.github.io/spec/core/text/>, living draft dated
2026-11-25) and were checked with wasm-tools 1.263.0.

## Module fields

A module is a list of fields in any order, with one rule: imports of a kind
must come before definitions of that kind. Typical order:

```wat
(module
  (type $pair (func (param i32 i32) (result i32)))   ;; types first: easiest to read
  (import "env" "log" (func $log (param i32)))        ;; then imports
  (memory (export "memory") 1)                         ;; memory, tables, globals
  (global $count (mut i32) (i32.const 0))
  (func $add (type $pair) (param $a i32) (param $b i32) (result i32)
    (i32.add (local.get $a) (local.get $b)))
  (export "add" (func $add))                           ;; or inline: (func (export "add") ...)
  (start $init)                                         ;; runs once at instantiation
  (func $init)
  (data (i32.const 1024) "bytes\00\ff"))               ;; active data segment
```

- `$names` are text-only. Converters turn them into indices and, by default
  in `wasm-tools parse` (not in `wat2wasm` without `--debug-names`), into a
  name section that backtraces and disassemblers show.
- Inline `(export "x")` and `(import "m" "n")` work on functions, memories,
  tables, globals and tags.
- Global initializers are constant expressions: constants, `global.get` of an
  immutable imported or earlier global, `ref.null`, `ref.func`, and (3.0
  extended constant expressions) `i32/i64.add`, `sub` and `mul`.
- `(start $f)` runs after instantiation; it cannot take parameters or return
  values. For WASI commands use the exported `_start` instead (see
  [platforms](platforms.frontmatter.md#wasi)).

## Functions and types

```wat
(func $f (param $x i32) (param $y i64) (result i32 i64)   ;; multiple results
  (local $tmp i32) (local f64 f64)                         ;; a named local needs its own (local $n t)
  ...)
```

- Parameters and locals share one index space: params first.
- Locals start at zero (numbers) or null (nullable references). A local of a
  non-nullable reference type, `(ref $t)`, must be set before use; the
  validator tracks this per block, so set it on every path.
- A function may name a declared type: `(func $g (type $pair) ...)`. The
  parameter names inside `(type $pair (func (param $a i32) ...))` do **not**
  carry over. Restate the parameters in the function, and they must match the
  type exactly: `(func $g (type $pair) (param $a i32) (param $b i32) (result i32) ...)`.
- `return` may leave extra values below the results on the stack; they are
  discarded. A function body may also end with its results on the stack.

## Operand order and folding

Instructions pop operands in the order they were pushed: the left operand is
pushed first. For noncommutative operations (`sub`, `div_*`, `rem_*`, shifts,
comparisons, `select`'s condition is last) the wrong order validates, runs
and computes the wrong value.

```wat
;; Linear (stack) form: computes a - b.
local.get $a
local.get $b
i32.sub

;; Folded form: the same instruction, operands written in order.
(i32.sub (local.get $a) (local.get $b))
```

Prefer the folded form for arithmetic: it makes the order visible. Folded and
linear forms can be mixed, and the rule is mechanical: a folded expression
pushes its operands left to right, then executes. An instruction written
without some of its operands takes the missing ones from the stack *at the
moment it executes*:

```wat
;; The cast result (a struct ref) is on the stack.
(i64.add (local.get $sum) (struct.get $box 0))   ;; WRONG: struct.get pops $sum
(i64.add (struct.get $box 0) (local.get $sum))   ;; right: struct.get runs first
```

The validator rejects the wrong version only when the types differ. With
matching types it silently computes something else, so when mixing stack
values with folded code, consume the stack value first or put it in a local.

## Blocks, loops and branches

```wat
(block $done (result i32)       ;; br $done jumps to the END, carrying an i32
  (loop $again                  ;; br $again jumps to the START
    (br_if $done (local.get $x) (i32.eqz (local.get $n)))   ;; value, then condition
    ...
    (br $again))
  (i32.const 0))                ;; value when falling out of the block

(if (result i32) (local.get $c)
  (then (i32.const 1))
  (else (i32.const 2)))          ;; an if with a result needs both arms
```

- `br` to a block exits it; `br` to a loop continues it. A loop without a
  branch back runs once.
- Labels are resolved by name or by depth (`br 0` is the innermost). Names
  are clearer; depths break when you add a block.
- Block types can take parameters (multi-value): `(block (param i32) (result
  i32) ...)` consumes a value from the outer stack. Loops with parameters
  carry loop state on the stack without locals.
- After `br`, `return` or `unreachable` the rest of the block is
  unreachable and the validator accepts any stack shape there. A loop whose
  only exits are `return`s still needs a final value or `unreachable` after
  it if the function has results.

### br_table as a switch

`br_table` branches to the label at the operand's index, or to the last label
(the default) when out of range. Lay out nested blocks so that falling out of
block k runs case k:

```wat
(block $end
  (block $c2 (block $c1 (block $c0
    (br_table $c0 $c1 $c2 (local.get $i)))   ;; 0 -> $c0, 1 -> $c1, anything else -> $c2
    ;; case 0
    (br $end))
    ;; case 1
    (br $end))
  ;; case 2 and default
  )
```

The case body for label `$cK` sits *after* the `)` that closes `$cK`. Getting
this wrong is easy; [exact.wat](../examples/exact.wat) (`div_round`) and the
VM dispatch in [vm.wat](../examples/vm.wat) show working layouts.

## Literals

- Integers: decimal or hex, with `_` separators allowed: `0xFF_FF`, `1_000_000`.
  An i32 literal may be written unsigned (`0xFFFFFFFF`, `4294967295`) or
  signed (`-1`); both encode the same bits. The same holds for i64.
- Floats: decimal, hex float (`0x1.921fb54442d18p+1`), `inf`, `nan`,
  `nan:0x7fc00000` (an exact payload). Hex floats let you copy library
  constants bit for bit.
- `v128.const` takes a lane shape: `(v128.const i32x4 1 2 3 4)`,
  `(v128.const i8x16 0x80 ...)` (16 values), `(v128.const f64x2 1.5 -0.0)`.
- Strings in data segments: printable characters plus `\n`, `\t`, `\\`, `\"`,
  `\'`, `\hh` (two hex digits per byte) and `\u{hex}` (UTF-8 encoded).
  Several strings in one segment are concatenated. There is no float literal
  syntax inside data strings; write the bytes, or store with `f64.store` at
  start-up. A phase 2 proposal (numeric values in data segments) may change
  this; do not rely on it.

## Memory access

```wat
(i32.load offset=8 align=4 (local.get $p))          ;; memory 0
(i64.store $big offset=16 (local.get $q) (local.get $v))   ;; memory index first
(i32.load8_u (local.get $p))   (i32.load16_s ...)   (i64.load32_u ...)
(i32.store8 ...) (i32.store16 ...) (i64.store32 ...)  ;; stores keep the low bits
```

- `offset=` is an unsigned immediate: `offset=-4` does not parse. Subtract in the
  address operand instead.
- **Effective address** = the address operand read as unsigned, plus the
  `offset=` immediate, computed without wraparound (33 bits for a 32-bit
  memory). So `(i32.load offset=2500 (i32.const -10))` reads address
  4294967286 + 2500 and traps, even though -10 + 2500 is in range. Compute
  signed adjustments with `i32.add` into the address operand.
- `offset=` is free on x86 and on arm64 when there is no variable index
  register, so use it for struct fields: base pointer in a local, field
  offsets as immediates. See [performance](performance.frontmatter.md#memory-access).
- `align=` is a hint (a power of two, at most the access size). Any alignment
  works; misaligned accesses are only potentially slower. Atomics are the
  exception: they trap when misaligned.
- With several memories, the memory index goes **before** `offset=` and
  `align=`. Instructions without an index use memory 0. Bulk instructions
  take indices first too: `(memory.copy $dst $src ...)`, `(memory.fill $m ...)`.
- Wasm is little-endian everywhere: `i32.load` of bytes `01 02 03 04` is
  0x04030201 on every host.

## Data and element segments

```wat
(data (i32.const 256) "...")                 ;; active: copied at instantiation
(data (memory $big) (i64.const 0) "...")     ;; memory64 offsets are i64
(data $blob "...")                           ;; passive: memory.init / array.new_data later
(elem declare func $f $g)                    ;; declares functions for ref.func
(elem (table $t) (i32.const 0) func $f $g)   ;; active table initializer
```

- Active segments are applied in order at instantiation; an out-of-bounds
  segment fails instantiation.
- Overlapping active segments: later wins. Tests that share a memory with a
  module must avoid the module's data ranges.
- `data.drop` releases a passive segment after use.

## Comments

```wat
;; a line comment runs to the end of the line
(; a block comment (; nests ;) and can sit inside an expression ;)
(i32.add (local.get $a) (; inline ;) (local.get $b))
```

An unclosed `(;` is an error. Annotations `(@name ...)` are not comments:
they carry structured data, and engines may act on them (branch hints). For
what to write in comments, see
[comment the intent](../SKILL.md#comment-the-intent).

## Annotations and custom sections

Wasm 3.0 standardizes `(@name ...)` annotations in the text format; tools
ignore unknown ones. Branch hints use them:
`(@metadata.code.branch_hint "\01") (if ...)` marks the `if` as likely taken.
Engine support varies (on by default in V8 and Deno, behind flags in wasmtime
and Firefox as of 2026-11), so the portable hint is code layout: put the
common path where execution falls through.
