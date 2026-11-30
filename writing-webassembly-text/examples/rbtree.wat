;; A red-black tree set of i32 keys in linear memory (CLRS chapter 13).
;;
;; Techniques shown:
;; - A conventional red-black tree, not the left-leaning variant: left-leaning
;;   deletes do far more rotations (Kohler measured about 50x) for no less code.
;; - A shared black sentinel node ($NIL) in place of null children and parent,
;;   which removes most null checks from rotations and the delete fixup. The
;;   delete fixup relies on transplant writing the sentinel's parent field.
;; - Nodes as fixed 20-byte records addressed by byte offset, with field
;;   access through constant offset= immediates (left 0, right 4, parent 8,
;;   key 12, color 16), and a free list threaded through the left field.
;; - Every operation is iterative except rb_check, whose recursion depth is the
;;   tree height (at most 2 * log2(n + 1)).
(module
  (memory (export "memory") 1)
  (global $NIL i32 (i32.const 1024))          ;; sentinel: black, never freed
  (global $root (mut i32) (i32.const 1024))
  (global $size (mut i32) (i32.const 0))
  (global $bump (mut i32) (i32.const 1044))   ;; next never-used node address
  (global $free (mut i32) (i32.const 0))      ;; free list head, 0 when empty

  ;; Field accessors: the offsets are the record layout.
  (func $left (param $n i32) (result i32) (i32.load offset=0 (local.get $n)))
  (func $right (param $n i32) (result i32) (i32.load offset=4 (local.get $n)))   ;; right child address
  (func $parent (param $n i32) (result i32) (i32.load offset=8 (local.get $n)))   ;; parent address ($NIL for the root)
  (func $key (param $n i32) (result i32) (i32.load offset=12 (local.get $n)))   ;; the i32 key
  (func $red (param $n i32) (result i32) (i32.load offset=16 (local.get $n)))   ;; 1 if the node is red, 0 if black
  (func $set_left (param $n i32) (param $v i32) (i32.store offset=0 (local.get $n) (local.get $v)))   ;; set the left child address
  (func $set_right (param $n i32) (param $v i32) (i32.store offset=4 (local.get $n) (local.get $v)))   ;; set the right child address
  (func $set_parent (param $n i32) (param $v i32) (i32.store offset=8 (local.get $n) (local.get $v)))   ;; set the parent address
  (func $set_red (param $n i32) (param $v i32) (i32.store offset=16 (local.get $n) (local.get $v)))   ;; set the color flag (1 red, 0 black)

  ;; Return the address of a 20-byte node record, taken from the free list when
  ;; one is available and otherwise carved from the never-used area, growing
  ;; memory by 16 pages when needed. The fields are not initialized. Traps if
  ;; memory cannot grow.
  (func $alloc (result i32)
    (local $n i32)
    (if (global.get $free)
      (then
        (local.set $n (global.get $free))
        (global.set $free (call $left (local.get $n)))
        (return (local.get $n))))
    (local.set $n (global.get $bump))
    (global.set $bump (i32.add (local.get $n) (i32.const 20)))
    (if (i32.gt_u (global.get $bump) (i32.mul (memory.size) (i32.const 65536)))
      (then (if (i32.eq (memory.grow (i32.const 16)) (i32.const -1)) (then (unreachable)))))
    (local.get $n))

  ;; Replace the link to $u from its parent (or the root) with $v.
  (func $relink (param $u i32) (param $v i32)
    (local $p i32)
    (local.set $p (call $parent (local.get $u)))
    (if (i32.eq (local.get $p) (global.get $NIL))
      (then (global.set $root (local.get $v)))
      (else (if (i32.eq (local.get $u) (call $left (local.get $p)))
        (then (call $set_left (local.get $p) (local.get $v)))
        (else (call $set_right (local.get $p) (local.get $v)))))))

  ;; Left-rotate around $x: its right child $y becomes the subtree root and $x
  ;; becomes $y's left child. Requires $x's right child to be a real node.
  ;; Updates the root global when $x was the root.
  (func $rotate_left (param $x i32)
    (local $y i32)
    (local.set $y (call $right (local.get $x)))
    (call $set_right (local.get $x) (call $left (local.get $y)))
    (if (i32.ne (call $left (local.get $y)) (global.get $NIL))
      (then (call $set_parent (call $left (local.get $y)) (local.get $x))))
    (call $relink (local.get $x) (local.get $y))
    (call $set_parent (local.get $y) (call $parent (local.get $x)))
    (call $set_left (local.get $y) (local.get $x))
    (call $set_parent (local.get $x) (local.get $y)))

  ;; Right-rotate around $x: its left child $y becomes the subtree root and $x
  ;; becomes $y's right child. Requires $x's left child to be a real node.
  ;; Updates the root global when $x was the root.
  (func $rotate_right (param $x i32)
    (local $y i32)
    (local.set $y (call $left (local.get $x)))
    (call $set_left (local.get $x) (call $right (local.get $y)))
    (if (i32.ne (call $right (local.get $y)) (global.get $NIL))
      (then (call $set_parent (call $right (local.get $y)) (local.get $x))))
    (call $relink (local.get $x) (local.get $y))
    (call $set_parent (local.get $y) (call $parent (local.get $x)))
    (call $set_right (local.get $y) (local.get $x))
    (call $set_parent (local.get $x) (local.get $y)))

  ;; Add key $k to the set; a no-op if it is already present. Descends to the
  ;; leaf position, links a new red node there, then restores the red-black
  ;; invariants by recoloring and rotating. Traps only if memory cannot grow.
  (func (export "rb_insert") (param $k i32)
    (local $x i32) (local $y i32) (local $z i32) (local $g i32) (local $u i32)
    (local.set $y (global.get $NIL))
    (local.set $x (global.get $root))
    (block $found_slot
      (loop $descend
        (br_if $found_slot (i32.eq (local.get $x) (global.get $NIL)))
        (local.set $y (local.get $x))
        (if (i32.eq (local.get $k) (call $key (local.get $x))) (then (return)))   ;; already present
        (local.set $x (select (call $left (local.get $x)) (call $right (local.get $x))
                              (i32.lt_s (local.get $k) (call $key (local.get $x)))))
        (br $descend)))
    (local.set $z (call $alloc))
    (call $set_left (local.get $z) (global.get $NIL))
    (call $set_right (local.get $z) (global.get $NIL))
    (call $set_parent (local.get $z) (local.get $y))
    (i32.store offset=12 (local.get $z) (local.get $k))
    (call $set_red (local.get $z) (i32.const 1))
    (if (i32.eq (local.get $y) (global.get $NIL))
      (then (global.set $root (local.get $z)))
      (else (if (i32.lt_s (local.get $k) (call $key (local.get $y)))
        (then (call $set_left (local.get $y) (local.get $z)))
        (else (call $set_right (local.get $y) (local.get $z))))))
    (global.set $size (i32.add (global.get $size) (i32.const 1)))
    ;; Fixup: while the parent is red, recolor or rotate.
    (block $fixed
      (loop $fix
        (br_if $fixed (i32.eqz (call $red (call $parent (local.get $z)))))
        (local.set $g (call $parent (call $parent (local.get $z))))
        (if (i32.eq (call $parent (local.get $z)) (call $left (local.get $g)))
          (then
            (local.set $u (call $right (local.get $g)))
            (if (call $red (local.get $u))
              (then
                (call $set_red (call $parent (local.get $z)) (i32.const 0))
                (call $set_red (local.get $u) (i32.const 0))
                (call $set_red (local.get $g) (i32.const 1))
                (local.set $z (local.get $g)))
              (else
                (if (i32.eq (local.get $z) (call $right (call $parent (local.get $z))))
                  (then (local.set $z (call $parent (local.get $z))) (call $rotate_left (local.get $z))))
                (call $set_red (call $parent (local.get $z)) (i32.const 0))
                (call $set_red (call $parent (call $parent (local.get $z))) (i32.const 1))
                (call $rotate_right (call $parent (call $parent (local.get $z)))))))
          (else  ;; mirror image
            (local.set $u (call $left (local.get $g)))
            (if (call $red (local.get $u))
              (then
                (call $set_red (call $parent (local.get $z)) (i32.const 0))
                (call $set_red (local.get $u) (i32.const 0))
                (call $set_red (local.get $g) (i32.const 1))
                (local.set $z (local.get $g)))
              (else
                (if (i32.eq (local.get $z) (call $left (call $parent (local.get $z))))
                  (then (local.set $z (call $parent (local.get $z))) (call $rotate_right (local.get $z))))
                (call $set_red (call $parent (local.get $z)) (i32.const 0))
                (call $set_red (call $parent (call $parent (local.get $z))) (i32.const 1))
                (call $rotate_left (call $parent (call $parent (local.get $z))))))))
        (br $fix)))
    (call $set_red (global.get $root) (i32.const 0)))

  ;; Return the address of the node holding key $k, or $NIL if it is absent.
  (func $find (param $k i32) (result i32)
    (local $x i32)
    (local.set $x (global.get $root))
    (block $done
      (loop $descend
        (br_if $done (i32.eq (local.get $x) (global.get $NIL)))
        (br_if $done (i32.eq (local.get $k) (call $key (local.get $x))))
        (local.set $x (select (call $left (local.get $x)) (call $right (local.get $x))
                              (i32.lt_s (local.get $k) (call $key (local.get $x)))))
        (br $descend)))
    (local.get $x))

  ;; Return 1 if key $k is in the set, else 0.
  (func (export "rb_contains") (param $k i32) (result i32)
    (i32.ne (call $find (local.get $k)) (global.get $NIL)))

  ;; Replace subtree $u with subtree $v. Writes $v's parent even when $v is the
  ;; sentinel: the delete fixup below starts from that parent.
  (func $transplant (param $u i32) (param $v i32)
    (call $relink (local.get $u) (local.get $v))
    (call $set_parent (local.get $v) (call $parent (local.get $u))))

  ;; Remove key $k from the set. Returns 1 if it was present and removed, 0 if
  ;; it was absent. The node goes back on the free list, and the red-black
  ;; invariants are restored afterwards when a black node was removed.
  (func (export "rb_delete") (param $k i32) (result i32)
    (local $z i32) (local $y i32) (local $x i32) (local $w i32) (local $was_red i32)
    (local.set $z (call $find (local.get $k)))
    (if (i32.eq (local.get $z) (global.get $NIL)) (then (return (i32.const 0))))
    (local.set $y (local.get $z))
    (local.set $was_red (call $red (local.get $y)))
    (if (i32.eq (call $left (local.get $z)) (global.get $NIL))
      (then (local.set $x (call $right (local.get $z))) (call $transplant (local.get $z) (local.get $x)))
      (else (if (i32.eq (call $right (local.get $z)) (global.get $NIL))
        (then (local.set $x (call $left (local.get $z))) (call $transplant (local.get $z) (local.get $x)))
        (else
          ;; Two children: splice out the successor y and put it in z's place.
          (local.set $y (call $right (local.get $z)))
          (block $min (loop $leftmost
            (br_if $min (i32.eq (call $left (local.get $y)) (global.get $NIL)))
            (local.set $y (call $left (local.get $y)))
            (br $leftmost)))
          (local.set $was_red (call $red (local.get $y)))
          (local.set $x (call $right (local.get $y)))
          (if (i32.eq (call $parent (local.get $y)) (local.get $z))
            (then (call $set_parent (local.get $x) (local.get $y)))
            (else
              (call $transplant (local.get $y) (local.get $x))
              (call $set_right (local.get $y) (call $right (local.get $z)))
              (call $set_parent (call $right (local.get $y)) (local.get $y))))
          (call $transplant (local.get $z) (local.get $y))
          (call $set_left (local.get $y) (call $left (local.get $z)))
          (call $set_parent (call $left (local.get $y)) (local.get $y))
          (call $set_red (local.get $y) (call $red (local.get $z)))))))
    ;; Return z to the free list.
    (call $set_left (local.get $z) (global.get $free))
    (global.set $free (local.get $z))
    (global.set $size (i32.sub (global.get $size) (i32.const 1)))
    (if (local.get $was_red) (then (return (i32.const 1))))
    ;; Fixup: x carries an extra black.
    (block $fixed
      (loop $fix
        (br_if $fixed (i32.eq (local.get $x) (global.get $root)))
        (br_if $fixed (call $red (local.get $x)))
        (if (i32.eq (local.get $x) (call $left (call $parent (local.get $x))))
          (then
            (local.set $w (call $right (call $parent (local.get $x))))
            (if (call $red (local.get $w))
              (then
                (call $set_red (local.get $w) (i32.const 0))
                (call $set_red (call $parent (local.get $x)) (i32.const 1))
                (call $rotate_left (call $parent (local.get $x)))
                (local.set $w (call $right (call $parent (local.get $x))))))
            (if (i32.and (i32.eqz (call $red (call $left (local.get $w)))) (i32.eqz (call $red (call $right (local.get $w)))))
              (then
                (call $set_red (local.get $w) (i32.const 1))
                (local.set $x (call $parent (local.get $x))))
              (else
                (if (i32.eqz (call $red (call $right (local.get $w))))
                  (then
                    (call $set_red (call $left (local.get $w)) (i32.const 0))
                    (call $set_red (local.get $w) (i32.const 1))
                    (call $rotate_right (local.get $w))
                    (local.set $w (call $right (call $parent (local.get $x))))))
                (call $set_red (local.get $w) (call $red (call $parent (local.get $x))))
                (call $set_red (call $parent (local.get $x)) (i32.const 0))
                (call $set_red (call $right (local.get $w)) (i32.const 0))
                (call $rotate_left (call $parent (local.get $x)))
                (local.set $x (global.get $root)))))
          (else  ;; mirror image
            (local.set $w (call $left (call $parent (local.get $x))))
            (if (call $red (local.get $w))
              (then
                (call $set_red (local.get $w) (i32.const 0))
                (call $set_red (call $parent (local.get $x)) (i32.const 1))
                (call $rotate_right (call $parent (local.get $x)))
                (local.set $w (call $left (call $parent (local.get $x))))))
            (if (i32.and (i32.eqz (call $red (call $right (local.get $w)))) (i32.eqz (call $red (call $left (local.get $w)))))
              (then
                (call $set_red (local.get $w) (i32.const 1))
                (local.set $x (call $parent (local.get $x))))
              (else
                (if (i32.eqz (call $red (call $left (local.get $w))))
                  (then
                    (call $set_red (call $right (local.get $w)) (i32.const 0))
                    (call $set_red (local.get $w) (i32.const 1))
                    (call $rotate_left (local.get $w))
                    (local.set $w (call $left (call $parent (local.get $x))))))
                (call $set_red (local.get $w) (call $red (call $parent (local.get $x))))
                (call $set_red (call $parent (local.get $x)) (i32.const 0))
                (call $set_red (call $left (local.get $w)) (i32.const 0))
                (call $rotate_right (call $parent (local.get $x)))
                (local.set $x (global.get $root))))))
        (br $fix)))
    (call $set_red (local.get $x) (i32.const 0))
    (i32.const 1))

  ;; Number of keys currently in the set.
  (func (export "rb_size") (result i32) (global.get $size))

  ;; Black height of the subtree at $n with keys strictly inside (lo, hi), or
  ;; -1 if it breaks a red-black or search-order rule. Bounds are i64 so the
  ;; open interval can include every i32 key.
  (func $check (param $n i32) (param $lo i64) (param $hi i64) (result i32)
    (local $k i64) (local $l i32) (local $r i32)
    (if (i32.eq (local.get $n) (global.get $NIL)) (then (return (i32.const 0))))
    (local.set $k (i64.extend_i32_s (call $key (local.get $n))))
    (if (i32.or (i64.le_s (local.get $k) (local.get $lo)) (i64.ge_s (local.get $k) (local.get $hi)))
      (then (return (i32.const -1))))
    (if (call $red (local.get $n))
      (then (if (i32.or (call $red (call $left (local.get $n))) (call $red (call $right (local.get $n))))
        (then (return (i32.const -1))))))
    (local.set $l (call $check (call $left (local.get $n)) (local.get $lo) (local.get $k)))
    (local.set $r (call $check (call $right (local.get $n)) (local.get $k) (local.get $hi)))
    (if (i32.or (i32.lt_s (local.get $l) (i32.const 0)) (i32.ne (local.get $l) (local.get $r)))
      (then (return (i32.const -1))))
    (i32.add (local.get $l) (i32.eqz (call $red (local.get $n)))))

  ;; Validity check for tests: return the black height of the tree if it
  ;; satisfies every red-black rule and search ordering (0 for an empty set),
  ;; or -1 if any rule is violated. Does not modify the tree.
  (func (export "rb_check") (result i32)
    (if (call $red (global.get $root)) (then (return (i32.const -1))))
    (if (call $red (global.get $NIL)) (then (return (i32.const -1))))
    (call $check (global.get $root) (i64.const -2147483649) (i64.const 2147483648)))
)
