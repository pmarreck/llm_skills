;; A bump (arena) allocator for a 32-bit linear memory.
;;
;; Techniques shown:
;; - Address 0 is never handed out, so 0 can mean "no allocation"; the first
;;   1024 bytes are reserved.
;; - Every addition on an address is checked for unsigned wraparound
;;   (sum <u operand means it wrapped), and failure returns 0 instead of trapping.
;; - Growth is computed in i64 pages: memory.size * 65536 itself wraps to 0 in
;;   i32 once the memory reaches 4 GiB (65536 pages).
;; - memory.grow returns the old size in pages, or -1 on failure; it never
;;   shrinks memory, so releasing memory only moves the bump pointer back.
(module
  (memory (export "memory") 1)
  (global $base i32 (i32.const 1024))
  (global $brk (mut i32) (i32.const 1024))

  (func (export "arena_alloc") (param $size i32) (param $align i32) (result i32)
    (local $start i32) (local $end i32) (local $pages i64) (local $have i64)
    ;; align must be a nonzero power of two: exactly one bit set.
    (if (i32.ne (i32.popcnt (local.get $align)) (i32.const 1)) (then (return (i32.const 0))))
    ;; start = (brk + align - 1) & -align, failing on wraparound.
    (local.set $start (i32.add (global.get $brk) (i32.sub (local.get $align) (i32.const 1))))
    (if (i32.lt_u (local.get $start) (global.get $brk)) (then (return (i32.const 0))))
    (local.set $start (i32.and (local.get $start) (i32.sub (i32.const 0) (local.get $align))))
    (local.set $end (i32.add (local.get $start) (local.get $size)))
    (if (i32.lt_u (local.get $end) (local.get $start)) (then (return (i32.const 0))))
    ;; Pages needed to cover [0, end), in i64 so the rounding cannot wrap.
    (local.set $pages (i64.shr_u (i64.add (i64.extend_i32_u (local.get $end)) (i64.const 65535)) (i64.const 16)))
    (local.set $have (i64.extend_i32_u (memory.size)))
    (if (i64.gt_u (local.get $pages) (local.get $have))
      (then
        (if (i32.eq (memory.grow (i32.wrap_i64 (i64.sub (local.get $pages) (local.get $have)))) (i32.const -1))
          (then (return (i32.const 0))))))
    (global.set $brk (local.get $end))
    (local.get $start))

  ;; Current break: the address the next allocation would start at before
  ;; alignment. Pass it to arena_release later to free everything allocated
  ;; after this call.
  (func (export "arena_mark") (result i32) (global.get $brk))

  ;; Restoring a mark that was never handed out is a caller bug: trap.
  (func (export "arena_release") (param $mark i32)
    (if (i32.or (i32.lt_u (local.get $mark) (global.get $base))
                (i32.gt_u (local.get $mark) (global.get $brk)))
      (then (unreachable)))
    (global.set $brk (local.get $mark)))

  ;; Free every allocation at once by moving the break back to the base.
  ;; Memory already grown is kept; only the bump pointer moves.
  (func (export "arena_reset") (global.set $brk (global.get $base)))
)
