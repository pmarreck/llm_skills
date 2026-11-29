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

  (func (export "arena_mark") (result i64) (global.get $brk))

  (func (export "arena_release") (param $mark i64)
    (if (i32.or (i64.lt_u (local.get $mark) (global.get $base))
                (i64.gt_u (local.get $mark) (global.get $brk)))
      (then (unreachable)))
    (global.set $brk (local.get $mark)))

  (func (export "arena_reset") (global.set $brk (global.get $base)))
)
