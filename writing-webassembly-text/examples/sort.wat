;; In-place introsort of signed i32 values in linear memory.
;;
;; Techniques shown:
;; - Insertion sort below 17 elements, where it beats partitioning.
;; - Median of three moved to the front, then Hoare's partition with the pivot
;;   at the front (CLRS problem 7-1): both scans stop on elements equal to the
;;   pivot, so all-equal input still splits evenly instead of degrading to
;;   O(n^2), and the split point always leaves both sides nonempty.
;; - Recursion only on the smaller side and a loop on the larger, so the Wasm
;;   call stack holds at most log2(n) frames (engines allow tens of thousands,
;;   fewer in a baseline tier, so deep recursion is a portability bug).
;; - A depth limit of 2*log2(n) that switches to heapsort, bounding the worst
;;   case at O(n log n) for adversarial input.
;; - Byte addresses in locals and small constant offsets (offset=4) instead of
;;   recomputing base + 4*i in hot loops.
(module
  (memory (export "memory") 1)

  ;; Exchange the i32 values stored at byte addresses $a and $b.
  (func $swap (param $a i32) (param $b i32)
    (local $t i32)
    (local.set $t (i32.load (local.get $a)))
    (i32.store (local.get $a) (i32.load (local.get $b)))
    (i32.store (local.get $b) (local.get $t)))

  ;; Insertion sort of [lo, hi), byte addresses.
  (func $insertion (param $lo i32) (param $hi i32)
    (local $i i32) (local $j i32) (local $v i32)
    (local.set $i (i32.add (local.get $lo) (i32.const 4)))
    (block $done
      (loop $outer
        (br_if $done (i32.ge_u (local.get $i) (local.get $hi)))
        (local.set $v (i32.load (local.get $i)))
        (local.set $j (local.get $i))
        (block $placed
          (loop $inner
            (br_if $placed (i32.le_u (local.get $j) (local.get $lo)))
            (br_if $placed (i32.le_s (i32.load offset=0 (i32.sub (local.get $j) (i32.const 4))) (local.get $v)))
            (i32.store (local.get $j) (i32.load (i32.sub (local.get $j) (i32.const 4))))
            (local.set $j (i32.sub (local.get $j) (i32.const 4)))
            (br $inner)))
        (i32.store (local.get $j) (local.get $v))
        (local.set $i (i32.add (local.get $i) (i32.const 4)))
        (br $outer))))

  ;; Restore the max-heap property below node $i of the heap of $n elements at $base.
  (func $sift_down (param $base i32) (param $i i32) (param $n i32)
    (local $child i32) (local $ca i32) (local $ia i32)
    (loop $down
      (local.set $child (i32.add (i32.shl (local.get $i) (i32.const 1)) (i32.const 1)))
      (if (i32.ge_u (local.get $child) (local.get $n)) (then (return)))
      (local.set $ca (i32.add (local.get $base) (i32.shl (local.get $child) (i32.const 2))))
      ;; Pick the larger child.
      (if (i32.lt_u (i32.add (local.get $child) (i32.const 1)) (local.get $n))
        (then (if (i32.lt_s (i32.load (local.get $ca)) (i32.load offset=4 (local.get $ca)))
          (then
            (local.set $child (i32.add (local.get $child) (i32.const 1)))
            (local.set $ca (i32.add (local.get $ca) (i32.const 4)))))))
      (local.set $ia (i32.add (local.get $base) (i32.shl (local.get $i) (i32.const 2))))
      (if (i32.ge_s (i32.load (local.get $ia)) (i32.load (local.get $ca))) (then (return)))
      (call $swap (local.get $ia) (local.get $ca))
      (local.set $i (local.get $child))
      (br $down)))

  ;; Sort the $n signed i32 values at byte address $base in ascending order,
  ;; in place, in O(n log n) time with O(1) extra space. It is introsort's
  ;; fallback when quicksort partitioning has gone too deep.
  (func $heapsort (param $base i32) (param $n i32)
    (local $i i32)
    (local.set $i (i32.shr_u (local.get $n) (i32.const 1)))
    (block $built (loop $build
      (br_if $built (i32.eqz (local.get $i)))
      (local.set $i (i32.sub (local.get $i) (i32.const 1)))
      (call $sift_down (local.get $base) (local.get $i) (local.get $n))
      (br $build)))
    (block $sorted (loop $extract
      (br_if $sorted (i32.le_u (local.get $n) (i32.const 1)))
      (local.set $n (i32.sub (local.get $n) (i32.const 1)))
      (call $swap (local.get $base) (i32.add (local.get $base) (i32.shl (local.get $n) (i32.const 2))))
      (call $sift_down (local.get $base) (i32.const 0) (local.get $n))
      (br $extract))))

  ;; Sort [lo, hi), byte addresses, with $depth partitioning levels left.
  (func $introsort (param $lo i32) (param $hi i32) (param $depth i32)
    (local $n i32) (local $mid i32) (local $last i32) (local $pivot i32) (local $i i32) (local $j i32)
    (loop $again
      (local.set $n (i32.shr_u (i32.sub (local.get $hi) (local.get $lo)) (i32.const 2)))
      (if (i32.le_u (local.get $n) (i32.const 16))
        (then (call $insertion (local.get $lo) (local.get $hi)) (return)))
      (if (i32.eqz (local.get $depth))
        (then (call $heapsort (local.get $lo) (local.get $n)) (return)))
      (local.set $depth (i32.sub (local.get $depth) (i32.const 1)))
      ;; Order lo, mid, last so the median lands in mid, then move it to lo.
      (local.set $mid (i32.add (local.get $lo) (i32.shl (i32.shr_u (local.get $n) (i32.const 1)) (i32.const 2))))
      (local.set $last (i32.sub (local.get $hi) (i32.const 4)))
      (if (i32.lt_s (i32.load (local.get $mid)) (i32.load (local.get $lo))) (then (call $swap (local.get $mid) (local.get $lo))))
      (if (i32.lt_s (i32.load (local.get $last)) (i32.load (local.get $mid))) (then (call $swap (local.get $last) (local.get $mid))))
      (if (i32.lt_s (i32.load (local.get $mid)) (i32.load (local.get $lo))) (then (call $swap (local.get $mid) (local.get $lo))))
      (call $swap (local.get $lo) (local.get $mid))
      (local.set $pivot (i32.load (local.get $lo)))
      ;; Hoare partition: afterwards [lo, j] <= pivot <= [j + 4, hi), lo <= j < last.
      (local.set $i (i32.sub (local.get $lo) (i32.const 4)))
      (local.set $j (local.get $hi))
      (block $partitioned
        (loop $scan
          (loop $up
            (local.set $i (i32.add (local.get $i) (i32.const 4)))
            (br_if $up (i32.lt_s (i32.load (local.get $i)) (local.get $pivot))))
          (loop $down
            (local.set $j (i32.sub (local.get $j) (i32.const 4)))
            (br_if $down (i32.gt_s (i32.load (local.get $j)) (local.get $pivot))))
          (br_if $partitioned (i32.ge_u (local.get $i) (local.get $j)))
          (call $swap (local.get $i) (local.get $j))
          (br $scan)))
      ;; Recurse into the smaller side, iterate on the larger.
      (local.set $j (i32.add (local.get $j) (i32.const 4)))   ;; first element of the right side
      (if (i32.lt_u (i32.sub (local.get $j) (local.get $lo)) (i32.sub (local.get $hi) (local.get $j)))
        (then
          (call $introsort (local.get $lo) (local.get $j) (local.get $depth))
          (local.set $lo (local.get $j)))
        (else
          (call $introsort (local.get $j) (local.get $hi) (local.get $depth))
          (local.set $hi (local.get $j))))
      (br $again)))

  ;; Sort $len signed i32 values starting at byte address $ptr into ascending
  ;; order, in place. $ptr should be 4-byte aligned; lengths of 0 and 1 are
  ;; no-ops. Traps only if the range runs past the end of memory.
  (func (export "sort_i32") (param $ptr i32) (param $len i32)
    (if (i32.lt_u (local.get $len) (i32.const 2)) (then (return)))
    ;; depth limit 2 * floor(log2(len)); 31 - clz(len) is floor(log2(len)).
    (call $introsort (local.get $ptr)
                     (i32.add (local.get $ptr) (i32.shl (local.get $len) (i32.const 2)))
                     (i32.shl (i32.sub (i32.const 31) (i32.clz (local.get $len))) (i32.const 1))))
)
