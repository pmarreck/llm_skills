---json
{"skill":"writing-webassembly-text","description":"GC, references, tail calls and exceptions","tags":["writing-webassembly-text","reference","WAT","WASM","GC","references","exceptions","tail calls"]}
---

# GC, references, tail calls and exceptions

All of this is standard WebAssembly 3.0 (announced 2025-09-17) and runs by
default in wasmtime 50, Node 24 (V8 13.6) and current Chrome, Firefox and
Safari, except as noted in [platforms](platforms.frontmatter.md#feature-support).
[gc.wat](../examples/gc.wat) and [vm.wat](../examples/vm.wat) exercise every
form below.

## Types

```wat
(type $point (struct (field $x i32) (field $y (mut i32))))   ;; fields immutable unless (mut ...)
(type $bytes (array (mut i8)))                              ;; packed i8 / i16 element types
(type $node (struct (field $v i32) (field $next (ref null $node))))   ;; self-reference: fine alone
(rec                                                         ;; mutual recursion: one rec group
  (type $tree (struct (field $root (ref null $branch))))
  (type $branch (struct (field $kids (ref $forest)))) 
  (type $forest (array (ref null $tree))))
(type $shape (sub (struct (field $tag i32))))                ;; open: may have subtypes
(type $circle (sub final $shape (struct (field $tag i32) (field $r f64))))   ;; a subtype repeats the parent's fields first
```

- A lone type definition is its own recursion group, so a type that refers
  only to itself needs no `(rec ...)`. Types that refer to each other must be
  in one `rec` group. Two structurally identical types in different groups
  are the same type (isorecursive equivalence).
- `(type $t (struct ...))` abbreviates `(sub final ...)`: final, no
  supertypes. To allow subtypes write `(sub ...)` without `final`. Keep types
  final wherever you can; it lets engines and optimizers skip subtype checks.
- Reference types: `(ref $t)` non-nullable, `(ref null $t)` nullable.
  Abbreviations: `anyref` = `(ref null any)`, `eqref`, `i31ref`, `structref`,
  `arrayref`, `nullref` = `(ref null none)`, `funcref`, `nullfuncref`,
  `externref`, `nullexternref`, `exnref`, `nullexnref`. The hierarchies
  `any`, `func`, `extern` and `exn` are separate: nothing converts between
  them except `any.convert_extern` and `extern.convert_any`.

## Structs and arrays

```wat
(struct.new $point (i32.const 1) (i32.const 2))       ;; all fields, in order
(struct.new_default $point)                            ;; zero / null fields (defaultable types only)
(struct.get $point $x (local.get $p))                  ;; field by name or index
(struct.get_s $packed 0 (...)) (struct.get_u ...)      ;; packed i8/i16 fields need _s or _u
(struct.set $point $y (local.get $p) (i32.const 5))    ;; only mutable fields
(array.new $bytes (i32.const 0) (i32.const 64))        ;; init value, then length
(array.new_default $bytes (i32.const 64))
(array.new_fixed $bytes 3 (i32.const 1) (i32.const 2) (i32.const 3))   ;; literal count, then values
(array.new_data $bytes $blob (i32.const 0) (i32.const 16))   ;; from a passive data segment
(array.get_u $bytes (local.get $a) (local.get $i))     ;; packed: _s or _u
(array.set $bytes (local.get $a) (local.get $i) (i32.const 7))
(array.len (local.get $a))                              ;; no type immediate
(array.fill $bytes (local.get $a) (i32.const 0) (i32.const 9) (i32.const 64))   ;; ref, start, value, count
(array.copy $dst $src (local.get $d) (i32.const 0) (local.get $s) (i32.const 0) (i32.const 64))
```

- Accessing through a nullable reference traps on null. Out-of-range array
  indexes trap.
- GC arrays cannot be read with `v128.load`; SIMD needs linear memory. A
  multibyte-array-access proposal (phase 2, 2026-07) may change this later.
- There are no interior pointers: you cannot reference a field or element,
  only the whole object.
- Struct and array allocation is engine-managed and cheap (bump allocation in
  a young generation), but every link is a typed, null-checked load. For
  pointer-heavy structures with many operations, linear memory with 32-bit
  offsets measured faster here: a linear-memory red-black tree ran 4 to 6
  times faster than a GC-struct tree on the same workload (see
  [performance](performance.frontmatter.md#measured-results); the two trees also used
  different algorithms, so this is not a pure GC-versus-memory comparison).

## Null handling and casts

```wat
(ref.null $node)  (ref.is_null (local.get $r))  (ref.as_non_null (local.get $r))   ;; as_non_null traps on null
(br_on_null $l (local.get $r))       ;; null: branch to $l; else leave (ref $t) on the stack
(br_on_non_null $l (local.get $r))   ;; non-null: branch with the ref; else continue
(ref.test (ref $circle) (local.get $s))    ;; i32 0/1
(ref.cast (ref $circle) (local.get $s))    ;; traps if the cast fails
(br_on_cast $l anyref (ref i31) (local.get $x))       ;; input type, then target type
(br_on_cast_fail $l anyref (ref i31) (local.get $x))  ;; branch when the cast fails
(ref.eq (local.get $a) (local.get $b))                ;; identity, for eqref subtypes
```

`br_on_cast` delivers the value already typed as the target to its label,
which avoids a second cast. A chain of nested blocks sorts mixed values:

```wat
(block $next
  (block $is_box (result (ref $box64))
    (block $is_i31 (result (ref i31))
      (br_on_cast $is_i31 anyref (ref i31) (local.get $v))
      (br_on_cast $is_box anyref (ref $box64))
      (drop) (br $next))            ;; null or another type
    ;; here: (ref i31) on the stack
    ... (br $next))
  ;; here: (ref $box64) on the stack
  ...)
```

Engines eliminate a `ref.cast` that follows a `ref.test` of the same type
(V8 documents this), but `br_on_cast` is the clearer single test.

## i31ref

An unboxed 31-bit integer in the `any` hierarchy, for small values mixed with
references (tagged values in an interpreter, for example):

```wat
(ref.i31 (local.get $x))   ;; keeps the low 31 bits
(i31.get_s (local.get $r)) ;; sign-extends bit 30
(i31.get_u (local.get $r)) ;; zero-extends
```

`(i31.get_s (ref.i31 (i32.const 0x40000000)))` is -1073741824 and
`0x7FFFFFFF` round-trips to -1: bit 31 is dropped and bit 30 becomes the
sign. Range-check before boxing when values may exceed [-2^30, 2^30).

## The JavaScript side of GC

GC references can be passed to and from JavaScript as opaque values; their
fields are not readable from JavaScript without exported accessor functions.
`externref` holds arbitrary host values. JS string builtins (3.0, JS API)
let a module import `wasm:js-string` functions and work on JavaScript strings
without copying; Node 24 supports them with `builtins: ["js-string"]` at
compile time.

## Function references

```wat
(type $handler (func (param i32) (result i64)))
(table $ops 9 (ref null $handler))                      ;; a typed table
(elem (table $ops) (i32.const 0) (ref null $handler) (ref.func $a) (ref.func $b))
(elem declare func $c)                                   ;; needed for ref.func $c in code
...
(call_ref $handler (local.get $arg) (local.get $fref))  ;; traps on null
(return_call_ref $handler (local.get $arg) (table.get $ops (local.get $op)))
```

- `ref.func $f` inside a function body validates only if `$f` is declared:
  listed in some element segment (`(elem declare func $f)` exists for exactly
  this), used in a table initializer, or exported. A missing declaration is a
  validation error naming an undeclared function reference.
- `call_ref` needs no signature check (the type is static), while
  `call_indirect` checks the table bound and the signature on every call.
  Prefer `call_ref` with typed references; prefer a direct `call` over both.
- `table.get` on an index past the table traps, which a dispatcher can use as
  its bounds check.

## Tail calls

`return_call $f`, `return_call_indirect` and `return_call_ref $t` replace the
current frame instead of adding one, so an interpreter whose handlers
tail-call each other, or a recursion written in tail form, runs in constant
stack. [vm.wat](../examples/vm.wat) runs 12 million instructions this way.
The callee's results must match the caller's.

A tail call made inside `try_table` ends the frame that owns the handler, so
an exception thrown later is not caught there. Enter a tail-calling chain
with an ordinary `call` from inside the `try_table`.

## Exceptions

Wasm 3.0 exceptions use tags, `throw`, `try_table` and `exnref`. The older
`try`/`catch`/`delegate` instructions ("legacy exceptions") are not part of
3.0; browsers still accept them, wasmtime does not. Write the 3.0 form.

```wat
(tag $overflow (param i64))          ;; a tag's params are the payload
...
(throw $overflow (local.get $v))
...
(block $caught (result i64)
  (return (try_table (result i64) (catch $overflow $caught)
    (call $risky))))                 ;; body result if nothing was thrown
;; here: the i64 payload from $overflow
```

Catch clauses, tried in order:

| Clause | Pushes at the label |
|---|---|
| `(catch $tag $l)` | the tag's parameters |
| `(catch_ref $tag $l)` | the parameters, then an `exnref` |
| `(catch_all $l)` | nothing |
| `(catch_all_ref $l)` | an `exnref` |

`throw_ref` rethrows an `exnref`. Traps (division by zero, out-of-bounds,
`unreachable`) are not exceptions and cannot be caught in Wasm; the host sees
them.
