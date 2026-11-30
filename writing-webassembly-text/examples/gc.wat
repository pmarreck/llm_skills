;; WebAssembly GC (3.0): structs, arrays, casts and i31ref, with no linear memory.
;;
;; Techniques shown:
;; - A type that refers to itself needs no explicit (rec ...): a lone type
;;   definition is its own recursion group. Mutually recursive types must share
;;   one (rec ...) group.
;; - A bare (type $t (struct ...)) is final. Write (sub ...) to allow subtypes;
;;   final types let engines and optimizers skip subtype checks.
;; - Nullable references, (ref null $t), for links that may be absent;
;;   br_on_null and ref.is_null to branch on them.
;; - No recursion over data-dependent depth: a degenerate tree of n nodes is n
;;   levels deep, and engines allow tens of thousands of frames at most (V8's
;;   baseline tier allows fewer). tree_height uses an explicit stack in GC arrays.
;; - Mixed values in one anyref array: i31ref for small integers (unboxed, no
;;   allocation), a struct box for wider ones, told apart with br_on_cast.
;; - i31ref keeps 31 bits: i31.get_s sign-extends bit 30, and bit 31 is lost.
(module
  (type $node (struct (field $head i32) (field $tail (mut (ref null $node)))))
  (type $tnode (struct (field $key i32)
                       (field $left (mut (ref null $tnode)))
                       (field $right (mut (ref null $tnode)))))
  (type $i32s (array (mut i32)))
  (type $tnodes (array (mut (ref null $tnode))))
  (type $anys (array (mut anyref)))
  (type $box64 (struct (field i64)))

  ;; ---- Linked list ----------------------------------------------------------

  ;; [1, 2, ..., n], built back to front so each cons is O(1).
  (func $range (param $n i32) (result (ref null $node))
    (local $list (ref null $node))
    (block $done
      (loop $build
        (br_if $done (i32.eqz (local.get $n)))
        (local.set $list (struct.new $node (local.get $n) (local.get $list)))
        (local.set $n (i32.sub (local.get $n) (i32.const 1)))
        (br $build)))
    (local.get $list))

  ;; In-place reversal by relinking.
  (func $reverse (param $list (ref null $node)) (result (ref null $node))
    (local $prev (ref null $node)) (local $cur (ref $node)) (local $next (ref null $node))
    (block $done
      (loop $walk
        ;; br_on_null leaves the non-null reference on the stack, typed (ref $node).
        (local.set $cur (br_on_null $done (local.get $list)))
        (local.set $next (struct.get $node $tail (local.get $cur)))
        (struct.set $node $tail (local.get $cur) (local.get $prev))
        (local.set $prev (local.get $cur))
        (local.set $list (local.get $next))
        (br $walk)))
    (local.get $prev))

  ;; Exercise the list code: build [1..n], reverse it to [n..1], and return the
  ;; sum of (1-based position * value), wrapping in i32. Uses no linear memory.
  (func (export "list_weighted") (param $n i32) (result i32)
    (local $list (ref null $node)) (local $k i32) (local $sum i32)
    (local.set $list (call $reverse (call $range (local.get $n))))
    (block $done
      (loop $walk
        (br_if $done (ref.is_null (local.get $list)))
        (local.set $k (i32.add (local.get $k) (i32.const 1)))
        ;; struct.get on a nullable reference traps on null; checked above.
        (local.set $sum (i32.add (local.get $sum)
          (i32.mul (local.get $k) (struct.get $node $head (local.get $list)))))
        (local.set $list (struct.get $node $tail (local.get $list)))
        (br $walk)))
    (local.get $sum))

  ;; ---- Arrays ---------------------------------------------------------------

  ;; Exercise GC arrays: fill an array of $n i32 with i*i (0-based) and return
  ;; their sum, wrapping in i32. Traps if $n is too large to allocate.
  (func (export "array_squares") (param $n i32) (result i32)
    (local $a (ref $i32s)) (local $i i32) (local $sum i32)
    (local.set $a (array.new_default $i32s (local.get $n)))
    (block $filled
      (loop $fill
        (br_if $filled (i32.ge_u (local.get $i) (array.len (local.get $a))))
        (array.set $i32s (local.get $a) (local.get $i) (i32.mul (local.get $i) (local.get $i)))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $fill)))
    (local.set $i (i32.const 0))
    (block $summed
      (loop $sum_loop
        (br_if $summed (i32.ge_u (local.get $i) (array.len (local.get $a))))
        (local.set $sum (i32.add (local.get $sum) (array.get $i32s (local.get $a) (local.get $i))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $sum_loop)))
    (local.get $sum))

  ;; ---- Binary search tree ---------------------------------------------------

  ;; Iterative insert. A separate function called once per key is also what
  ;; lets V8 tier it up: V8 has no on-stack replacement for Wasm, so a long
  ;; loop inside a function called once stays in baseline code.
  (func $insert (param $root (ref null $tnode)) (param $k i32) (result (ref null $tnode))
    (local $cur (ref $tnode)) (local $next (ref null $tnode)) (local $fresh (ref $tnode))
    (local.set $fresh (struct.new $tnode (local.get $k) (ref.null $tnode) (ref.null $tnode)))
    (if (ref.is_null (local.get $root)) (then (return (local.get $fresh))))
    (local.set $cur (ref.as_non_null (local.get $root)))
    (loop $descend
      (if (i32.lt_s (local.get $k) (struct.get $tnode $key (local.get $cur)))
        (then
          (local.set $next (struct.get $tnode $left (local.get $cur)))
          (if (ref.is_null (local.get $next))
            (then (struct.set $tnode $left (local.get $cur) (local.get $fresh)) (return (local.get $root)))))
        (else
          (local.set $next (struct.get $tnode $right (local.get $cur)))
          (if (ref.is_null (local.get $next))
            (then (struct.set $tnode $right (local.get $cur) (local.get $fresh)) (return (local.get $root))))))
      (local.set $cur (ref.as_non_null (local.get $next)))
      (br $descend))
    (unreachable))

  ;; Height by depth-first search with an explicit stack of (node, depth).
  (func $height (param $root (ref null $tnode)) (param $capacity i32) (result i32)
    (local $nodes (ref $tnodes)) (local $depths (ref $i32s)) (local $top i32)
    (local $n (ref null $tnode)) (local $d i32) (local $best i32)
    (if (ref.is_null (local.get $root)) (then (return (i32.const 0))))
    (local.set $nodes (array.new_default $tnodes (local.get $capacity)))
    (local.set $depths (array.new_default $i32s (local.get $capacity)))
    (array.set $tnodes (local.get $nodes) (i32.const 0) (local.get $root))
    (array.set $i32s (local.get $depths) (i32.const 0) (i32.const 1))
    (local.set $top (i32.const 1))
    (block $done
      (loop $visit
        (br_if $done (i32.eqz (local.get $top)))
        (local.set $top (i32.sub (local.get $top) (i32.const 1)))
        (local.set $n (array.get $tnodes (local.get $nodes) (local.get $top)))
        (local.set $d (array.get $i32s (local.get $depths) (local.get $top)))
        (if (i32.gt_u (local.get $d) (local.get $best)) (then (local.set $best (local.get $d))))
        ;; Push the non-null children. The stack never holds more than n entries.
        (if (i32.eqz (ref.is_null (struct.get $tnode $left (local.get $n))))
          (then
            (array.set $tnodes (local.get $nodes) (local.get $top) (struct.get $tnode $left (local.get $n)))
            (array.set $i32s (local.get $depths) (local.get $top) (i32.add (local.get $d) (i32.const 1)))
            (local.set $top (i32.add (local.get $top) (i32.const 1)))))
        (if (i32.eqz (ref.is_null (struct.get $tnode $right (local.get $n))))
          (then
            (array.set $tnodes (local.get $nodes) (local.get $top) (struct.get $tnode $right (local.get $n)))
            (array.set $i32s (local.get $depths) (local.get $top) (i32.add (local.get $d) (i32.const 1)))
            (local.set $top (i32.add (local.get $top) (i32.const 1)))))
        (br $visit)))
    (local.get $best))

  ;; Insert the keys 0 .. $n-1 in ascending order into an unbalanced binary
  ;; search tree and return its height. Ascending insertion makes a chain, so
  ;; the result is $n; it demonstrates that depth does not cost call stack.
  (func (export "tree_height") (param $n i32) (result i32)
    (local $root (ref null $tnode)) (local $i i32)
    (block $built
      (loop $build
        (br_if $built (i32.ge_u (local.get $i) (local.get $n)))
        (local.set $root (call $insert (local.get $root) (local.get $i)))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $build)))
    (call $height (local.get $root) (local.get $n)))

  ;; ---- anyref, i31ref and casts ---------------------------------------------

  ;; Exercise anyref with mixed contents: build an array of $n elements where
  ;; index i holds an i31ref of i when i mod 3 = 0, a boxed i64 of i * 10^12
  ;; when i mod 3 = 1, and null otherwise. Return the sum of the i31 values
  ;; and the boxed values; nulls are skipped.
  (func (export "mixed_sum") (param $n i32) (result i64)
    (local $a (ref $anys)) (local $i i32) (local $sum i64) (local $m i32)
    (local.set $a (array.new_default $anys (local.get $n)))  ;; every element starts null
    (block $filled
      (loop $fill
        (br_if $filled (i32.ge_u (local.get $i) (local.get $n)))
        (local.set $m (i32.rem_u (local.get $i) (i32.const 3)))
        (if (i32.eqz (local.get $m))
          (then (array.set $anys (local.get $a) (local.get $i) (ref.i31 (local.get $i)))))
        (if (i32.eq (local.get $m) (i32.const 1))
          (then (array.set $anys (local.get $a) (local.get $i)
            (struct.new $box64 (i64.mul (i64.extend_i32_u (local.get $i)) (i64.const 1000000000000))))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $fill)))
    (local.set $i (i32.const 0))
    (block $summed
      (loop $sum_loop
        (br_if $summed (i32.ge_u (local.get $i) (local.get $n)))
        ;; Each block receives the element already cast to its target type.
        (block $next
          (block $is_box (result (ref $box64))
            (block $is_i31 (result (ref i31))
              (br_on_cast $is_i31 anyref (ref i31) (array.get $anys (local.get $a) (local.get $i)))
              (br_on_cast $is_box anyref (ref $box64))
              (drop)            ;; null, or a type this loop does not count
              (br $next))
            ;; The cast value is on the stack. Consume it before pushing $sum: a folded
            ;; (i64.add (local.get $sum) (i31.get_s)) would make i31.get_s pop $sum.
            (local.set $sum (i64.add (i64.extend_i32_s (i31.get_s)) (local.get $sum)))
            (br $next))
          (local.set $sum (i64.add (struct.get $box64 0) (local.get $sum))))
        (local.set $i (i32.add (local.get $i) (i32.const 1)))
        (br $sum_loop)))
    (local.get $sum))

  ;; Round-trip $x through an i31ref: keeps the low 31 bits and sign-extends
  ;; bit 30, so values outside [-2^30, 2^30) come back changed.
  (func (export "i31_roundtrip") (param $x i32) (result i32)
    (i31.get_s (ref.i31 (local.get $x))))
)
