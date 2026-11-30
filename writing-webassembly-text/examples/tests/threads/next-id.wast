;; Ids stay unique and gap-free when a thread instantiates the module while
;; another is already handing out ids (an active data segment would reset state).
(module $Mem (memory (export "memory") 2 64 shared))
(register "env" $Mem)
(thread $A (shared (module $Mem))
  (register "env" $Mem)
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "next_id" (func $next (result i32)))
    ;; take $n ids; count each id in a table at 65536 (index id - 1000), and
    ;; count ids outside [1000, 11000) separately
    (func $take (param $n i32) (local $i i32) (local $idx i32)
      (loop $l
        (local.set $idx (i32.sub (call $next) (i32.const 1000)))
        (if (i32.lt_u (local.get $idx) (i32.const 10000))
          (then (drop (i32.atomic.rmw.add (i32.add (i32.const 65536) (i32.shl (local.get $idx) (i32.const 2))) (i32.const 1))))
          (else (drop (i32.atomic.rmw.add (i32.const 1120) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (local.get $n)))))
    ;; 2,000 ids, then raise the flag at 1116 for thread B, then 3,000 more
    (func (export "go") (result i32)
      (call $take (i32.const 2000))
      (i32.atomic.store (i32.const 1116) (i32.const 1))
      (drop (memory.atomic.notify (i32.const 1116) (i32.const -1)))
      (call $take (i32.const 3000))
      (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(thread $B (shared (module $Mem))
  (register "env" $Mem)
  ;; thread B instantiates the module only after thread A has handed out ids
  (module
    (import "env" "memory" (memory 2 64 shared))
    (func (export "wait_flag") (result i32)
      (loop $l
        (if (i32.eqz (i32.atomic.load (i32.const 1116)))
          (then (drop (memory.atomic.wait32 (i32.const 1116) (i32.const 0) (i64.const -1))) (br $l))))
      (i32.const 1)))
  (assert_return (invoke "wait_flag") (i32.const 1))
  ;; @include-example
  (register "t")
  (module
    (import "env" "memory" (memory 2 64 shared))
    (import "t" "next_id" (func $next (result i32)))
    ;; take $n ids; count each id in a table at 65536 (index id - 1000), and
    ;; count ids outside [1000, 11000) separately
    (func $take (param $n i32) (local $i i32) (local $idx i32)
      (loop $l
        (local.set $idx (i32.sub (call $next) (i32.const 1000)))
        (if (i32.lt_u (local.get $idx) (i32.const 10000))
          (then (drop (i32.atomic.rmw.add (i32.add (i32.const 65536) (i32.shl (local.get $idx) (i32.const 2))) (i32.const 1))))
          (else (drop (i32.atomic.rmw.add (i32.const 1120) (i32.const 1)))))
        (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (local.get $n)))))
    (func (export "go") (result i32) (call $take (i32.const 5000)) (i32.const 1)))
  (assert_return (invoke "go") (i32.const 1)))
(wait $A)
(wait $B)
(module
  (import "env" "memory" (memory 2 64 shared))
  ;; how many of the 10,000 ids 1000..10999 were handed out exactly once
  (func (export "once") (result i32) (local $i i32) (local $n i32)
    (loop $l
      (local.set $n (i32.add (local.get $n)
        (i32.eq (i32.load (i32.add (i32.const 65536) (i32.shl (local.get $i) (i32.const 2)))) (i32.const 1))))
      (br_if $l (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (i32.const 10000))))
    (local.get $n))
  (func (export "outside") (result i32) (i32.atomic.load (i32.const 1120))))
(assert_return (invoke "once") (i32.const 10000))
(assert_return (invoke "outside") (i32.const 0))
