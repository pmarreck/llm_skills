;; An i32 -> i32 hash map in linear memory: Robin Hood open addressing with
;; backward-shift deletion.
;;
;; Techniques shown:
;; - Every i32 is a valid key, so emptiness lives in a separate field: each
;;   12-byte slot is {key, value, dist}, where dist is the probe distance plus
;;   one and 0 means empty.
;; - The murmur3 32-bit finalizer mixes the key before masking, so keys that
;;   differ only in high bits (such as multiples of 65536) do not all collide.
;; - Robin Hood insertion: an entry farther from its home slot takes the place
;;   of one closer to home, which keeps probe lengths short and lets a lookup
;;   stop as soon as it meets an entry closer to home than the key would be.
;; - Backward-shift deletion instead of tombstones: following entries move back
;;   one slot until an empty slot or an entry at its home. Insert/delete churn
;;   therefore never fills the table with tombstones.
;; - Growth rehashes into scratch space just past the table, then moves the
;;   new table down with one memory.copy, which handles overlapping ranges.
(module
  (memory (export "memory") 1)
  (global $table i32 (i32.const 1024))     ;; the table always starts here
  (global $cap (mut i32) (i32.const 16))   ;; a power of two
  (global $len (mut i32) (i32.const 0))

  ;; Murmur3 32-bit finalizer: scramble the key so that every input bit
  ;; affects the low bits that select the home slot.
  (func $hash (param $k i32) (result i32)
    (local.set $k (i32.xor (local.get $k) (i32.shr_u (local.get $k) (i32.const 16))))
    (local.set $k (i32.mul (local.get $k) (i32.const 0x85EBCA6B)))
    (local.set $k (i32.xor (local.get $k) (i32.shr_u (local.get $k) (i32.const 13))))
    (local.set $k (i32.mul (local.get $k) (i32.const 0xC2B2AE35)))
    (i32.xor (local.get $k) (i32.shr_u (local.get $k) (i32.const 16))))

  ;; Address of slot $i in the table starting at $base (slots are 12 bytes).
  (func $slot (param $base i32) (param $i i32) (result i32)
    (i32.add (local.get $base) (i32.mul (local.get $i) (i32.const 12))))

  ;; Make sure memory covers [0, end); trap if it cannot grow.
  (func $ensure (param $end i32)
    (local $pages i32)
    (local.set $pages (i32.shr_u (i32.add (local.get $end) (i32.const 0xFFFF)) (i32.const 16)))
    (if (i32.gt_u (local.get $pages) (memory.size))
      (then (if (i32.eq (memory.grow (i32.sub (local.get $pages) (memory.size))) (i32.const -1))
        (then (unreachable))))))

  ;; Insert (k, v) into the table at $base with capacity $cap. Returns 1 if a
  ;; new key was added, 0 if an existing key's value was replaced.
  (func $insert (param $base i32) (param $cap i32) (param $k i32) (param $v i32) (result i32)
    (local $mask i32) (local $i i32) (local $dist i32) (local $s i32) (local $sd i32) (local $t i32)
    (local.set $mask (i32.sub (local.get $cap) (i32.const 1)))
    (local.set $i (i32.and (call $hash (local.get $k)) (local.get $mask)))
    (local.set $dist (i32.const 1))
    (loop $probe
      (local.set $s (call $slot (local.get $base) (local.get $i)))
      (local.set $sd (i32.load offset=8 (local.get $s)))
      (if (i32.eqz (local.get $sd))
        (then
          (i32.store (local.get $s) (local.get $k))
          (i32.store offset=4 (local.get $s) (local.get $v))
          (i32.store offset=8 (local.get $s) (local.get $dist))
          (return (i32.const 1))))
      (if (i32.eq (i32.load (local.get $s)) (local.get $k))
        (then (i32.store offset=4 (local.get $s) (local.get $v)) (return (i32.const 0))))
      (if (i32.lt_u (local.get $sd) (local.get $dist))
        (then  ;; take this slot; carry the displaced entry onward
          (local.set $t (i32.load (local.get $s)))
          (i32.store (local.get $s) (local.get $k)) (local.set $k (local.get $t))
          (local.set $t (i32.load offset=4 (local.get $s)))
          (i32.store offset=4 (local.get $s) (local.get $v)) (local.set $v (local.get $t))
          (i32.store offset=8 (local.get $s) (local.get $dist)) (local.set $dist (local.get $sd))))
      (local.set $i (i32.and (i32.add (local.get $i) (i32.const 1)) (local.get $mask)))
      (local.set $dist (i32.add (local.get $dist) (i32.const 1)))
      (br $probe))
    (unreachable))

  ;; Slot address of key k, or 0 if absent.
  (func $find (param $k i32) (result i32)
    (local $mask i32) (local $i i32) (local $dist i32) (local $s i32) (local $sd i32)
    (local.set $mask (i32.sub (global.get $cap) (i32.const 1)))
    (local.set $i (i32.and (call $hash (local.get $k)) (local.get $mask)))
    (local.set $dist (i32.const 1))
    (loop $probe
      (local.set $s (call $slot (global.get $table) (local.get $i)))
      (local.set $sd (i32.load offset=8 (local.get $s)))
      ;; Empty, or an entry closer to home than k would be: k is absent.
      (if (i32.lt_u (local.get $sd) (local.get $dist)) (then (return (i32.const 0))))
      (if (i32.eq (i32.load (local.get $s)) (local.get $k)) (then (return (local.get $s))))
      (local.set $i (i32.and (i32.add (local.get $i) (i32.const 1)) (local.get $mask)))
      (local.set $dist (i32.add (local.get $dist) (i32.const 1)))
      (br $probe))
    (unreachable))

  ;; Double the table capacity. Rehash every entry into zeroed scratch space
  ;; just past the old table, then move the new table down over the old one
  ;; and update the capacity. Traps if memory cannot grow to hold the scratch.
  (func $grow
    (local $newcap i32) (local $scratch i32) (local $bytes i32) (local $i i32) (local $s i32)
    (local.set $newcap (i32.shl (global.get $cap) (i32.const 1)))
    (local.set $bytes (i32.mul (local.get $newcap) (i32.const 12)))
    (local.set $scratch (call $slot (global.get $table) (global.get $cap)))  ;; just past the old table
    (call $ensure (i32.add (local.get $scratch) (local.get $bytes)))
    (memory.fill (local.get $scratch) (i32.const 0) (local.get $bytes))
    (loop $move
      (local.set $s (call $slot (global.get $table) (local.get $i)))
      (if (i32.load offset=8 (local.get $s))
        (then (drop (call $insert (local.get $scratch) (local.get $newcap)
                              (i32.load (local.get $s)) (i32.load offset=4 (local.get $s))))))
      (br_if $move (i32.lt_u (local.tee $i (i32.add (local.get $i) (i32.const 1))) (global.get $cap))))
    (memory.copy (global.get $table) (local.get $scratch) (local.get $bytes))
    (global.set $cap (local.get $newcap)))

  ;; Set the value for key $k to $v, inserting the key if it is new. Doubles
  ;; the table first when the insertion would push the load factor over 7/8.
  ;; Traps only if memory cannot grow.
  (func (export "map_put") (param $k i32) (param $v i32)
    ;; Keep the load factor at or below 7/8.
    (if (i32.gt_u (i32.mul (i32.add (global.get $len) (i32.const 1)) (i32.const 8))
                  (i32.mul (global.get $cap) (i32.const 7)))
      (then (call $grow)))
    (global.set $len (i32.add (global.get $len)
      (call $insert (global.get $table) (global.get $cap) (local.get $k) (local.get $v)))))

  ;; Look up key $k. Returns (1, value) if present and (0, 0) if absent.
  (func (export "map_get") (param $k i32) (result i32 i32)
    (local $s i32)
    (local.set $s (call $find (local.get $k)))
    (if (result i32 i32) (local.get $s)
      (then (i32.const 1) (i32.load offset=4 (local.get $s)))
      (else (i32.const 0) (i32.const 0))))

  ;; Delete key $k. Returns 1 if it was present and removed, 0 if absent.
  ;; Later entries in the probe run are shifted back so no tombstone is left.
  (func (export "map_del") (param $k i32) (result i32)
    (local $s i32) (local $mask i32) (local $i i32) (local $next i32) (local $nd i32)
    (local.set $s (call $find (local.get $k)))
    (if (i32.eqz (local.get $s)) (then (return (i32.const 0))))
    (local.set $mask (i32.sub (global.get $cap) (i32.const 1)))
    (local.set $i (i32.div_u (i32.sub (local.get $s) (global.get $table)) (i32.const 12)))
    (loop $shift
      (local.set $next (call $slot (global.get $table)
                         (i32.and (i32.add (local.get $i) (i32.const 1)) (local.get $mask))))
      (local.set $nd (i32.load offset=8 (local.get $next)))
      (if (i32.le_u (local.get $nd) (i32.const 1))
        (then  ;; next is empty or at home: the hole stops here
          (i32.store offset=8 (local.get $s) (i32.const 0))
          (global.set $len (i32.sub (global.get $len) (i32.const 1)))
          (return (i32.const 1))))
      (i32.store (local.get $s) (i32.load (local.get $next)))
      (i32.store offset=4 (local.get $s) (i32.load offset=4 (local.get $next)))
      (i32.store offset=8 (local.get $s) (i32.sub (local.get $nd) (i32.const 1)))
      (local.set $s (local.get $next))
      (local.set $i (i32.and (i32.add (local.get $i) (i32.const 1)) (local.get $mask)))
      (br $shift))
    (unreachable))

  ;; Number of keys currently in the map.
  (func (export "map_len") (result i32) (global.get $len))

  ;; The initial table must be zeroed memory; a fresh memory already is.
  (start $init)
  ;; Start function, run once at instantiation: grow memory if needed so it
  ;; covers the initial table. Fresh memory is zero, which already means
  ;; "every slot empty", so nothing is written.
  (func $init (call $ensure (call $slot (global.get $table) (global.get $cap))))
)
