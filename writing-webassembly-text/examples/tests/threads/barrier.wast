;; Four threads meet at one reusable barrier for 2,000 rounds.
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(thread $T1 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "barrier_wait" (func $barrier (param i32 i32) (result i32)))
    ;; 2,000 rounds: publish the round number in this thread's slot (slots for
    ;; even and odd rounds alternate), wait at the barrier, then check that all
    ;; four threads published this round before anyone got past it.
    (func (export "go") (param $tid i32) (result i32) (local $r i32) (local $k i32) (local $slots i32) (local $leads i32)
      (loop $round
        (local.set $slots (i32.add (i32.const 1072) (i32.shl (i32.and (local.get $r) (i32.const 1)) (i32.const 4))))
        (i32.store (i32.add (local.get $slots) (i32.shl (local.get $tid) (i32.const 2))) (i32.add (local.get $r) (i32.const 1)))
        (local.set $leads (i32.add (local.get $leads) (call $barrier (i32.const 1056) (i32.const 4))))
        (local.set $k (i32.const 0))
        (loop $check
          (if (i32.ne (i32.load (i32.add (local.get $slots) (i32.shl (local.get $k) (i32.const 2))))
                      (i32.add (local.get $r) (i32.const 1)))
            (then (drop (i32.atomic.rmw.add (i32.const 1064) (i32.const 1)))))
          (br_if $check (i32.lt_u (local.tee $k (i32.add (local.get $k) (i32.const 1))) (i32.const 4))))
        (br_if $round (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 2000))))
      (drop (i32.atomic.rmw.add (i32.const 1068) (local.get $leads)))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 0)) (i32.const 1)))
(thread $T2 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "barrier_wait" (func $barrier (param i32 i32) (result i32)))
    ;; 2,000 rounds: publish the round number in this thread's slot (slots for
    ;; even and odd rounds alternate), wait at the barrier, then check that all
    ;; four threads published this round before anyone got past it.
    (func (export "go") (param $tid i32) (result i32) (local $r i32) (local $k i32) (local $slots i32) (local $leads i32)
      (loop $round
        (local.set $slots (i32.add (i32.const 1072) (i32.shl (i32.and (local.get $r) (i32.const 1)) (i32.const 4))))
        (i32.store (i32.add (local.get $slots) (i32.shl (local.get $tid) (i32.const 2))) (i32.add (local.get $r) (i32.const 1)))
        (local.set $leads (i32.add (local.get $leads) (call $barrier (i32.const 1056) (i32.const 4))))
        (local.set $k (i32.const 0))
        (loop $check
          (if (i32.ne (i32.load (i32.add (local.get $slots) (i32.shl (local.get $k) (i32.const 2))))
                      (i32.add (local.get $r) (i32.const 1)))
            (then (drop (i32.atomic.rmw.add (i32.const 1064) (i32.const 1)))))
          (br_if $check (i32.lt_u (local.tee $k (i32.add (local.get $k) (i32.const 1))) (i32.const 4))))
        (br_if $round (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 2000))))
      (drop (i32.atomic.rmw.add (i32.const 1068) (local.get $leads)))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 1)) (i32.const 1)))
(thread $T3 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "barrier_wait" (func $barrier (param i32 i32) (result i32)))
    ;; 2,000 rounds: publish the round number in this thread's slot (slots for
    ;; even and odd rounds alternate), wait at the barrier, then check that all
    ;; four threads published this round before anyone got past it.
    (func (export "go") (param $tid i32) (result i32) (local $r i32) (local $k i32) (local $slots i32) (local $leads i32)
      (loop $round
        (local.set $slots (i32.add (i32.const 1072) (i32.shl (i32.and (local.get $r) (i32.const 1)) (i32.const 4))))
        (i32.store (i32.add (local.get $slots) (i32.shl (local.get $tid) (i32.const 2))) (i32.add (local.get $r) (i32.const 1)))
        (local.set $leads (i32.add (local.get $leads) (call $barrier (i32.const 1056) (i32.const 4))))
        (local.set $k (i32.const 0))
        (loop $check
          (if (i32.ne (i32.load (i32.add (local.get $slots) (i32.shl (local.get $k) (i32.const 2))))
                      (i32.add (local.get $r) (i32.const 1)))
            (then (drop (i32.atomic.rmw.add (i32.const 1064) (i32.const 1)))))
          (br_if $check (i32.lt_u (local.tee $k (i32.add (local.get $k) (i32.const 1))) (i32.const 4))))
        (br_if $round (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 2000))))
      (drop (i32.atomic.rmw.add (i32.const 1068) (local.get $leads)))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 2)) (i32.const 1)))
(thread $T4 (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "barrier_wait" (func $barrier (param i32 i32) (result i32)))
    ;; 2,000 rounds: publish the round number in this thread's slot (slots for
    ;; even and odd rounds alternate), wait at the barrier, then check that all
    ;; four threads published this round before anyone got past it.
    (func (export "go") (param $tid i32) (result i32) (local $r i32) (local $k i32) (local $slots i32) (local $leads i32)
      (loop $round
        (local.set $slots (i32.add (i32.const 1072) (i32.shl (i32.and (local.get $r) (i32.const 1)) (i32.const 4))))
        (i32.store (i32.add (local.get $slots) (i32.shl (local.get $tid) (i32.const 2))) (i32.add (local.get $r) (i32.const 1)))
        (local.set $leads (i32.add (local.get $leads) (call $barrier (i32.const 1056) (i32.const 4))))
        (local.set $k (i32.const 0))
        (loop $check
          (if (i32.ne (i32.load (i32.add (local.get $slots) (i32.shl (local.get $k) (i32.const 2))))
                      (i32.add (local.get $r) (i32.const 1)))
            (then (drop (i32.atomic.rmw.add (i32.const 1064) (i32.const 1)))))
          (br_if $check (i32.lt_u (local.tee $k (i32.add (local.get $k) (i32.const 1))) (i32.const 4))))
        (br_if $round (i32.lt_u (local.tee $r (i32.add (local.get $r) (i32.const 1))) (i32.const 2000))))
      (drop (i32.atomic.rmw.add (i32.const 1068) (local.get $leads)))
      (i32.const 1)))
  (assert_return (invoke "go" (i32.const 3)) (i32.const 1)))
(wait $T1)
(wait $T2)
(wait $T3)
(wait $T4)
(module
  (import "env" "memory" (memory 2 64 shared))
  (func (export "early") (result i32) (i32.atomic.load (i32.const 1064)))
  (func (export "leaders") (result i32) (i32.atomic.load (i32.const 1068))))
;; nobody passed the barrier before all four arrived, and each round had one leader
(assert_return (invoke "early") (i32.const 0))
(assert_return (invoke "leaders") (i32.const 2000))
