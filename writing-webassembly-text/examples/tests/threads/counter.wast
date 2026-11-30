;; Four threads, each with its own instance of the module, increment one counter.
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(thread $T1 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "counter_add" (func $add (param i32 i32) (result i32)))
    ;; 100,000 increments; add up the previous values counter_add returns and
    ;; publish the sum, so the test can check each value was returned once
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32) (local $olds i64)
      (call $gate)
      (loop $l
        (local.set $olds (i64.add (local.get $olds) (i64.extend_i32_u (call $add (i32.const 1024) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 100000))))
      (drop (i64.atomic.rmw.add (i32.const 1032) (local.get $olds)))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T2 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "counter_add" (func $add (param i32 i32) (result i32)))
    ;; 100,000 increments; add up the previous values counter_add returns and
    ;; publish the sum, so the test can check each value was returned once
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32) (local $olds i64)
      (call $gate)
      (loop $l
        (local.set $olds (i64.add (local.get $olds) (i64.extend_i32_u (call $add (i32.const 1024) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 100000))))
      (drop (i64.atomic.rmw.add (i32.const 1032) (local.get $olds)))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T3 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "counter_add" (func $add (param i32 i32) (result i32)))
    ;; 100,000 increments; add up the previous values counter_add returns and
    ;; publish the sum, so the test can check each value was returned once
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32) (local $olds i64)
      (call $gate)
      (loop $l
        (local.set $olds (i64.add (local.get $olds) (i64.extend_i32_u (call $add (i32.const 1024) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 100000))))
      (drop (i64.atomic.rmw.add (i32.const 1032) (local.get $olds)))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T4 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "counter_add" (func $add (param i32 i32) (result i32)))
    ;; 100,000 increments; add up the previous values counter_add returns and
    ;; publish the sum, so the test can check each value was returned once
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32) (local $olds i64)
      (call $gate)
      (loop $l
        (local.set $olds (i64.add (local.get $olds) (i64.extend_i32_u (call $add (i32.const 1024) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 100000))))
      (drop (i64.atomic.rmw.add (i32.const 1032) (local.get $olds)))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(wait $T1)
(wait $T2)
(wait $T3)
(wait $T4)
(module
  (import "env" "memory" (memory 2 64 shared))
  (func (export "count") (result i32) (i32.atomic.load (i32.const 1024)))
  (func (export "olds") (result i64) (i64.atomic.load (i32.const 1032))))
(assert_return (invoke "count") (i32.const 400000))
;; previous values 0..399999, each returned exactly once, sum to 399999 * 400000 / 2
(assert_return (invoke "olds") (i64.const 79999800000))
