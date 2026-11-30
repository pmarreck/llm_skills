;; The same bump allocator for a 64-bit linear memory (memory64, WebAssembly 3.0).
;;
;; Differences from the 32-bit version:
;; - `(memory i64 1)` makes addresses, memory.size, memory.grow and data
;;   segment offsets i64.
;; - The page count is (end + 65535) >> 16, which can wrap near 2^64, so the
;;   rounding is checked too.
;; - Growth past an engine's limit (V8 and SpiderMonkey cap 64-bit memories at
;;   16 GiB) makes memory.grow return -1, so failure is reachable in tests.
;; - Stable Safari does not ship memory64 yet; see the platforms reference.
(module
  (memory (export "memory") i64 1)
  (global $base i64 (i64.const 1024))
  (global $brk (mut i64) (i64.const 1024))

  ;; Allocate $size bytes aligned to $align (a nonzero power of two) and return
  ;; the start address, or 0 on failure. Failure means a bad alignment, address
  ;; arithmetic that would wrap past 2^64, or memory.grow refusing to grow.
  ;; Never traps. The break only advances on success, so a failed call leaves
  ;; the arena unchanged.
  (func (export "arena_alloc") (param $size i64) (param $align i64) (result i64)
    (local $start i64) (local $end i64) (local $rounded i64) (local $pages i64) (local $have i64)
    (if (i64.ne (i64.popcnt (local.get $align)) (i64.const 1)) (then (return (i64.const 0))))
    (local.set $start (i64.add (global.get $brk) (i64.sub (local.get $align) (i64.const 1))))
    (if (i64.lt_u (local.get $start) (global.get $brk)) (then (return (i64.const 0))))
    (local.set $start (i64.and (local.get $start) (i64.sub (i64.const 0) (local.get $align))))
    (local.set $end (i64.add (local.get $start) (local.get $size)))
    (if (i64.lt_u (local.get $end) (local.get $start)) (then (return (i64.const 0))))
    (local.set $rounded (i64.add (local.get $end) (i64.const 65535)))
    (if (i64.lt_u (local.get $rounded) (local.get $end)) (then (return (i64.const 0))))
    (local.set $pages (i64.shr_u (local.get $rounded) (i64.const 16)))
    (local.set $have (memory.size))
    (if (i64.gt_u (local.get $pages) (local.get $have))
      (then
        (if (i64.eq (memory.grow (i64.sub (local.get $pages) (local.get $have))) (i64.const -1))
          (then (return (i64.const 0))))))
    (global.set $brk (local.get $end))
    (local.get $start))

  ;; Current break (i64): the address the next allocation would start at before
  ;; alignment. Pass it to arena_release to free everything allocated after.
  (func (export "arena_mark") (result i64) (global.get $brk))

  ;; Roll the break back to a mark returned by arena_mark. Traps if the mark is
  ;; below the base or above the current break, since that is a caller bug.
  (func (export "arena_release") (param $mark i64)
    (if (i32.or (i64.lt_u (local.get $mark) (global.get $base))
                (i64.gt_u (local.get $mark) (global.get $brk)))
      (then (unreachable)))
    (global.set $brk (local.get $mark)))

  ;; Free every allocation at once by moving the break back to the base.
  ;; Memory already grown is kept; only the bump pointer moves.
  (func (export "arena_reset") (global.set $brk (global.get $base)))
)
