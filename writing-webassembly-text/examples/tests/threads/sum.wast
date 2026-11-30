;; Four threads sum quarters of 524,288 signed values into one i64 total, 16 at a time.
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(module
  (import "env" "memory" (memory 2 64 shared))
  ;; Grow to 34 pages, fill 524,288 values at 65536 with i * 0x9E3779B1 (both
  ;; signs occur), and store their sum, computed by a plain loop, at 1112.
  (func (export "fill") (result i32) (local $i i32) (local $v i32) (local $sum i64)
    (if (i32.eq (memory.grow (i32.const 32)) (i32.const -1)) (then (return (i32.const 0))))
    (loop $l
      (local.set $v (i32.mul (local.get $i) (i32.const 0x9E3779B1)))
      (i32.store (i32.add (i32.const 65536) (i32.shl (local.get $i) (i32.const 2))) (local.get $v))
      (local.set $sum (i64.add (local.get $sum) (i64.extend_i32_s (local.get $v))))
      (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 524288))))
    (i64.store (i32.const 1112) (local.get $sum))
    (i32.const 1)))
(assert_return (invoke "fill") (i32.const 1))
(thread $T1 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "sum_slice" (func $sum (param i32 i32 i32)))
    ;; thread q sums the q-th quarter of the 524,288 values into the shared
    ;; total, 16 values per call, so 32,768 updates of the total race each other
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (param $q i32) (result i32) (local $p i32) (local $end i32)
      (call $gate)
      (local.set $p (i32.add (i32.const 65536) (i32.mul (local.get $q) (i32.const 524288))))
      (local.set $end (i32.add (local.get $p) (i32.const 524288)))
      (loop $l
        (call $sum (local.get $p) (i32.const 16) (i32.const 1104))
        (br_if $l (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 64))) (local.get $end))))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 0)) (i32.const 1)))
(thread $T2 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "sum_slice" (func $sum (param i32 i32 i32)))
    ;; thread q sums the q-th quarter of the 524,288 values into the shared
    ;; total, 16 values per call, so 32,768 updates of the total race each other
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (param $q i32) (result i32) (local $p i32) (local $end i32)
      (call $gate)
      (local.set $p (i32.add (i32.const 65536) (i32.mul (local.get $q) (i32.const 524288))))
      (local.set $end (i32.add (local.get $p) (i32.const 524288)))
      (loop $l
        (call $sum (local.get $p) (i32.const 16) (i32.const 1104))
        (br_if $l (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 64))) (local.get $end))))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 1)) (i32.const 1)))
(thread $T3 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "sum_slice" (func $sum (param i32 i32 i32)))
    ;; thread q sums the q-th quarter of the 524,288 values into the shared
    ;; total, 16 values per call, so 32,768 updates of the total race each other
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (param $q i32) (result i32) (local $p i32) (local $end i32)
      (call $gate)
      (local.set $p (i32.add (i32.const 65536) (i32.mul (local.get $q) (i32.const 524288))))
      (local.set $end (i32.add (local.get $p) (i32.const 524288)))
      (loop $l
        (call $sum (local.get $p) (i32.const 16) (i32.const 1104))
        (br_if $l (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 64))) (local.get $end))))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 2)) (i32.const 1)))
(thread $T4 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "sum_slice" (func $sum (param i32 i32 i32)))
    ;; thread q sums the q-th quarter of the 524,288 values into the shared
    ;; total, 16 values per call, so 32,768 updates of the total race each other
    ;; start gate: count arrivals at 1200 and sleep until all four threads are
    ;; here, so the loops below really overlap and a race has a chance to show
    (func $gate (local $v i32)
      (drop (i32.atomic.rmw.add (i32.const 1200) (i32.const 1)))
      (drop (memory.atomic.notify (i32.const 1200) (i32.const -1)))
      (loop $w
        (local.set $v (i32.atomic.load (i32.const 1200)))
        (if (i32.lt_u (local.get $v) (i32.const 4))
          (then (drop (memory.atomic.wait32 (i32.const 1200) (local.get $v) (i64.const -1))) (br $w)))))
    (func (export "go") (param $q i32) (result i32) (local $p i32) (local $end i32)
      (call $gate)
      (local.set $p (i32.add (i32.const 65536) (i32.mul (local.get $q) (i32.const 524288))))
      (local.set $end (i32.add (local.get $p) (i32.const 524288)))
      (loop $l
        (call $sum (local.get $p) (i32.const 16) (i32.const 1104))
        (br_if $l (i32.lt_u (local.tee $p (i32.add (local.get $p) (i32.const 64))) (local.get $end))))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 3)) (i32.const 1)))
(wait $T1)
(wait $T2)
(wait $T3)
(wait $T4)
(module
  (import "env" "memory" (memory 2 64 shared))
  (func (export "matches") (result i32) (i64.eq (i64.atomic.load (i32.const 1104)) (i64.load (i32.const 1112)))))
(assert_return (invoke "matches") (i32.const 1))
