;; Four threads take one mutex 20,000 times each around a non-atomic increment.
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(thread $T1 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "mutex_lock" (func $lock (param i32)))
    (import "t" "mutex_unlock" (func $unlock (param i32)))
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32)
      (call $gate)
      (loop $l
        (call $lock (i32.const 1040))
        ;; count entries into the critical section while another thread is inside
        (if (i32.atomic.rmw.add (i32.const 1048) (i32.const 1))
          (then (drop (i32.atomic.rmw.add (i32.const 1052) (i32.const 1)))))
        ;; a plain read-modify-write, which loses updates without mutual exclusion
        (i32.store (i32.const 1044) (i32.add (i32.load (i32.const 1044)) (i32.const 1)))
        (drop (i32.atomic.rmw.sub (i32.const 1048) (i32.const 1)))
        (call $unlock (i32.const 1040))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 20000))))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T2 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "mutex_lock" (func $lock (param i32)))
    (import "t" "mutex_unlock" (func $unlock (param i32)))
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32)
      (call $gate)
      (loop $l
        (call $lock (i32.const 1040))
        ;; count entries into the critical section while another thread is inside
        (if (i32.atomic.rmw.add (i32.const 1048) (i32.const 1))
          (then (drop (i32.atomic.rmw.add (i32.const 1052) (i32.const 1)))))
        ;; a plain read-modify-write, which loses updates without mutual exclusion
        (i32.store (i32.const 1044) (i32.add (i32.load (i32.const 1044)) (i32.const 1)))
        (drop (i32.atomic.rmw.sub (i32.const 1048) (i32.const 1)))
        (call $unlock (i32.const 1040))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 20000))))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T3 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "mutex_lock" (func $lock (param i32)))
    (import "t" "mutex_unlock" (func $unlock (param i32)))
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32)
      (call $gate)
      (loop $l
        (call $lock (i32.const 1040))
        ;; count entries into the critical section while another thread is inside
        (if (i32.atomic.rmw.add (i32.const 1048) (i32.const 1))
          (then (drop (i32.atomic.rmw.add (i32.const 1052) (i32.const 1)))))
        ;; a plain read-modify-write, which loses updates without mutual exclusion
        (i32.store (i32.const 1044) (i32.add (i32.load (i32.const 1044)) (i32.const 1)))
        (drop (i32.atomic.rmw.sub (i32.const 1048) (i32.const 1)))
        (call $unlock (i32.const 1040))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 20000))))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $T4 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "mutex_lock" (func $lock (param i32)))
    (import "t" "mutex_unlock" (func $unlock (param i32)))
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (result i32) (local $i i32)
      (call $gate)
      (loop $l
        (call $lock (i32.const 1040))
        ;; count entries into the critical section while another thread is inside
        (if (i32.atomic.rmw.add (i32.const 1048) (i32.const 1))
          (then (drop (i32.atomic.rmw.add (i32.const 1052) (i32.const 1)))))
        ;; a plain read-modify-write, which loses updates without mutual exclusion
        (i32.store (i32.const 1044) (i32.add (i32.load (i32.const 1044)) (i32.const 1)))
        (drop (i32.atomic.rmw.sub (i32.const 1048) (i32.const 1)))
        (call $unlock (i32.const 1040))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 20000))))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(wait $T1)
(wait $T2)
(wait $T3)
(wait $T4)
(module
  (import "env" "memory" (memory 2 64 shared))
  (func (export "plain") (result i32) (i32.atomic.load (i32.const 1044)))
  (func (export "overlaps") (result i32) (i32.atomic.load (i32.const 1052))))
(assert_return (invoke "plain") (i32.const 80000))
(assert_return (invoke "overlaps") (i32.const 0))
