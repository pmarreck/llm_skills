;; Thread synchronization over one shared linear memory: an atomic counter, a
;; mutex that sleeps instead of spinning, a reusable barrier, an atomic
;; accumulation, and an id generator that survives threads joining late.
;;
;; How a host runs it: it creates one shared memory, then each thread
;; instantiates this module itself and imports that memory as env.memory.
;; Memory is shared; globals, tables and locals belong to one instance, so they
;; are thread-local. Hosts: Node worker_threads, browser Web Workers (the page
;; must be cross-origin isolated), or wasmtime's embedding API; the wasmtime
;; CLI cannot start threads. See references/threads.frontmatter.md.
;;
;; This module has no data segments, on purpose. An active data segment is
;; copied into memory at every instantiation, so a thread that instantiated
;; late would overwrite state other threads are already using. All shared
;; state starts as zeroed memory instead (next_id adds 1000 to a counter that
;; starts at 0, rather than storing 1000).
;;
;; Techniques shown:
;; - The three-state futex mutex (Drepper, "Futexes Are Tricky", mutex 3):
;;   0 unlocked, 1 locked, 2 locked with possible sleepers. An uncontended
;;   lock or unlock is one atomic; unlock wakes a sleeper only from state 2.
;; - A generation-counting barrier: the last thread to arrive resets the count,
;;   then advances the generation and wakes everyone; the others sleep until
;;   the generation changes, so a fast thread cannot slip into the next round.
;; - Every memory.atomic.wait32 sits in a loop that rechecks its condition. A
;;   wait returns 0 (woken), 1 (the value already differed) or 2 (timed out),
;;   and a wake can belong to an earlier round or another waiter.
;; - Sum locally, publish once: one contended atomic per call, not per element.
;; All atomics in Wasm are sequentially consistent, and an atomic access
;; must be naturally aligned or it traps.
;;
;; Memory map (bytes 0..1023 belong to this module; callers pass the rest):
;;   0..3   next_id: how many ids have been handed out
(module
  ;; Shared memories must declare a maximum; every thread imports the same one.
  (import "env" "memory" (memory 2 64 shared))

  ;; Add $n to the i32 at $addr atomically and return the value before the add.
  (func (export "counter_add") (param $addr i32) (param $n i32) (result i32)
    (i32.atomic.rmw.add (local.get $addr) (local.get $n)))

  ;; Take the mutex in the i32 at $addr (0 when free), sleeping while another
  ;; thread holds it.
  (func (export "mutex_lock") (param $addr i32) (local $c i32)
    ;; Fast path: a free lock goes 0 -> 1 with one compare-exchange.
    (local.set $c (i32.atomic.rmw.cmpxchg (local.get $addr) (i32.const 0) (i32.const 1)))
    (if (i32.eqz (local.get $c)) (then (return)))
    ;; Contended: mark the lock 2 so the holder knows to wake someone. If the
    ;; exchange returns 0, the holder released it in between and it is ours.
    (if (i32.ne (local.get $c) (i32.const 2))
      (then (local.set $c (i32.atomic.rmw.xchg (local.get $addr) (i32.const 2)))))
    (block $acquired
      (loop $sleep
        (br_if $acquired (i32.eqz (local.get $c)))
        ;; Sleep only while the word is still 2; if it changed first, the wait
        ;; returns 1 at once. Either way, try again to take it (as 2, since
        ;; other sleepers may remain).
        (drop (memory.atomic.wait32 (local.get $addr) (i32.const 2) (i64.const -1)))
        (local.set $c (i32.atomic.rmw.xchg (local.get $addr) (i32.const 2)))
        (br $sleep))))

  ;; Release the mutex at $addr; only the holder may call this.
  (func (export "mutex_unlock") (param $addr i32)
    ;; 1 -> 0 releases an uncontended lock. If it was 2, a thread may be
    ;; asleep: clear the lock completely, then wake one sleeper.
    (if (i32.ne (i32.atomic.rmw.sub (local.get $addr) (i32.const 1)) (i32.const 1))
      (then
        (i32.atomic.store (local.get $addr) (i32.const 0))
        (drop (memory.atomic.notify (local.get $addr) (i32.const 1))))))

  ;; Block until $n threads have called this with the same $addr; return 1 to
  ;; the last one to arrive and 0 to the rest. Uses 8 bytes: the arrival count
  ;; at $addr and the generation (rounds completed) at $addr + 4.
  (func (export "barrier_wait") (param $addr i32) (param $n i32) (result i32) (local $gen i32)
    ;; Read the generation before arriving. Reading it after would race with
    ;; the last arrival advancing it, and this thread would then sleep through
    ;; its own round into the next one.
    (local.set $gen (i32.atomic.load offset=4 (local.get $addr)))
    (if (i32.eq (i32.add (i32.atomic.rmw.add (local.get $addr) (i32.const 1)) (i32.const 1)) (local.get $n))
      (then
        ;; Last to arrive: reset the count before releasing anyone, because a
        ;; released thread may arrive for the next round immediately.
        (i32.atomic.store (local.get $addr) (i32.const 0))
        (drop (i32.atomic.rmw.add offset=4 (local.get $addr) (i32.const 1)))
        (drop (memory.atomic.notify offset=4 (local.get $addr) (i32.const -1)))   ;; -1 = all (count is unsigned)
        (return (i32.const 1))))
    ;; Not last: sleep until the generation moves past the one we arrived in.
    (loop $sleep
      (if (i32.eq (i32.atomic.load offset=4 (local.get $addr)) (local.get $gen))
        (then
          (drop (memory.atomic.wait32 offset=4 (local.get $addr) (local.get $gen) (i64.const -1)))
          (br $sleep))))
    (i32.const 0))

  ;; Add the $len signed i32 values starting at $ptr into the i64 at $total,
  ;; atomically with respect to other threads adding into the same total.
  (func (export "sum_slice") (param $ptr i32) (param $len i32) (param $total i32)
    (local $end i32) (local $sum i64)
    ;; The values are not being written while threads sum them, so plain loads
    ;; suffice; only the shared total needs an atomic.
    (local.set $end (i32.add (local.get $ptr) (i32.shl (local.get $len) (i32.const 2))))
    (block $done
      (loop $next
        (br_if $done (i32.ge_u (local.get $ptr) (local.get $end)))
        (local.set $sum (i64.add (local.get $sum) (i64.load32_s (local.get $ptr))))
        (local.set $ptr (i32.add (local.get $ptr) (i32.const 4)))
        (br $next)))
    (drop (i64.atomic.rmw.add (local.get $total) (local.get $sum))))

  ;; Hand out ids 1000, 1001, ... with no repeats or gaps across all threads.
  ;; The counter starts at zero in fresh memory, so no instantiation resets it.
  (func (export "next_id") (result i32)
    (i32.add (i32.atomic.rmw.add (i32.const 0) (i32.const 1)) (i32.const 1000)))
)
