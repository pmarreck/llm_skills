;; Single-threaded behavior of every export. The module imports a shared
;; memory, so the test creates and registers it first, then instantiates.
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
;; @include-example
(register "t")
(assert_return (invoke "counter_add" (i32.const 1024) (i32.const 5)) (i32.const 0))
(assert_return (invoke "counter_add" (i32.const 1024) (i32.const -2)) (i32.const 5))
(assert_return (invoke "counter_add" (i32.const 1024) (i32.const 0)) (i32.const 3))
;; ids start at 1000 and count up
(assert_return (invoke "next_id") (i32.const 1000))
(assert_return (invoke "next_id") (i32.const 1001))
;; With one thread, lock and unlock return at once, and the barrier for one
;; thread makes that thread the leader every round.
(module
  (import "t" "mutex_lock" (func $lock (param i32)))
  (import "t" "mutex_unlock" (func $unlock (param i32)))
  (import "t" "barrier_wait" (func $barrier (param i32 i32) (result i32)))
  (import "t" "sum_slice" (func $sum (param i32 i32 i32)))
  (import "env" "memory" (memory 2 64 shared))
  (func (export "lock_twice") (result i32)
    (call $lock (i32.const 1040)) (call $unlock (i32.const 1040))
    (call $lock (i32.const 1040)) (call $unlock (i32.const 1040))
    (i32.const 1))
  (func (export "barrier_rounds") (result i32) (local $r i32) (local $lead i32)
    (loop $l
      (local.set $lead (i32.add (local.get $lead) (call $barrier (i32.const 1056) (i32.const 1))))
      (br_if $l (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 5))))
    (local.get $lead))
  ;; sum_slice of 4, -10, 7 into an i64 that already holds 100
  (func (export "sum_small") (result i64)
    (i64.store (i32.const 1104) (i64.const 100))
    (i32.store (i32.const 2048) (i32.const 4))
    (i32.store (i32.const 2052) (i32.const -10))
    (i32.store (i32.const 2056) (i32.const 7))
    (call $sum (i32.const 2048) (i32.const 3) (i32.const 1104))
    (call $sum (i32.const 2048) (i32.const 0) (i32.const 1104))   ;; an empty slice adds nothing
    (i64.load (i32.const 1104))))
(assert_return (invoke "lock_twice") (i32.const 1))
(assert_return (invoke "barrier_rounds") (i32.const 5))
(assert_return (invoke "sum_small") (i64.const 101))
