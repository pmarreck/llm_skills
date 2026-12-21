---json
{"skill":"writing-webassembly-text","description":"Memory and data structures","tags":["writing-webassembly-text","reference","WAT","WASM","memory","data structures"]}
---

# Memory and data structures

Hand-written modules manage their own memory, so layout decisions are the
design. This covers linear memory first and then each structure, with the
GC alternative where it matters. The examples ([arena.wat](../examples/arena.wat),
[hashmap.wat](../examples/hashmap.wat), [sort.wat](../examples/sort.wat),
[rbtree.wat](../examples/rbtree.wat), [gc.wat](../examples/gc.wat)) pass
tests aimed at the failure modes named here.

## Linear memory

- A memory is a byte array of 64 KiB pages: `(memory 1)` is 64 KiB,
  `(memory 1 16)` caps growth at 16 pages, `(memory i64 1)` uses 64-bit
  addresses. Fresh memory is zero.
- `memory.grow n` returns the old size in pages, or -1 on failure. Memory
  never shrinks; the memory-control proposal that would add `memory.discard`
  is at phase 1, so freeing memory only makes it reusable inside the module.
- Growth is the expensive path (the engine may remap, and JavaScript views
  of the buffer become detached), so grow in large steps, geometrically, or
  declare the expected size up front.
- In 32-bit arithmetic, `memory.size * 65536` wraps to 0 at 65536 pages
  (4 GiB). Do page arithmetic in i64, or in pages rather than bytes.
- Out-of-bounds accesses trap. There is no memory protection inside the
  module: a stray store corrupts your own data silently. Keep every buffer's
  bounds explicit.

### Write a memory map

Put the layout in a comment at the top of the module, and give each region's
base a global so code and tests agree:

```wat
;; Memory map:
;;   0      .. 1024    reserved: address 0 means "none"
;;   1024   .. 3072    VM operand stack, 256 x i64
;;   3072   .. 3584    scratch for number formatting
;;   65536  ..         heap, grown on demand
(global $STACK i32 (i32.const 1024))
```

Hand-written code has no linker to keep addresses consistent. Hard-coded
numbers drifting out of sync is the most-reported mistake from people who
write WAT by hand.

### Records

A struct in linear memory is a base address plus field offsets. Use constant
`offset=` immediates for fields: `(i32.load offset=12 (local.get $node))`.
They are free on x86, and on arm64 as long as there is no variable index (see
[performance](performance.frontmatter.md#memory-access)). Small accessor functions
(`$left`, `$set_left`) make field names explicit; optimizing tiers inline
them.

Prefer 32-bit offsets or indices over anything wider: in wasm32 they are the
pointers anyway, and an index into a typed pool (node number times record
size) survives copying the pool. Reserve 0 as null.

## Allocators

**Bump arena.** The simplest and fastest: a global pointer, aligned up, then
advanced. Freeing is wholesale (reset) or by saved marks. Check every
addition for wraparound (`sum <u operand`) and return 0 on failure instead of
trapping. [arena.wat](../examples/arena.wat) and
[arena64.wat](../examples/arena64.wat) do it for both address widths. Use
per-phase arenas (per request, per frame, per parse) and you rarely need
anything else.

**Fixed-size free list.** For one record size, thread the free list through
the freed records themselves: allocation pops the head (one load), freeing
pushes (one store). [rbtree.wat](../examples/rbtree.wat) recycles its nodes
this way.

**General allocators.** Lessons from small Wasm allocators:

- walloc (Andy Wingo, about 2 KB of Wasm): 8-byte granules, ten size classes
  for objects up to 256 bytes, each with a LIFO free list refilled by carving
  256-byte chunks; one header byte per chunk records the class, so `free`
  needs no size argument; large objects use a best-fit list with lazy
  coalescing; the heap grows by the larger of the request and half the heap.
- emmalloc (Emscripten): boundary tags (size at both ends) for eager
  coalescing, 64 size buckets, and a 64-bit "non-empty bucket" mask so finding
  a bucket is one `i64.ctz`. The bucket-mask trick ports directly to WAT.
- wee_alloc was abandoned (2022) after an unbounded leak with overlapping
  large allocations: free-list head handling is where allocators break. Test
  allocations of every size class, interleaved lifetimes, and sizes on both
  sides of every internal threshold.

**With GC.** Struct and array allocation is the engine's job, so there is no
allocator to write at all, which is the strongest argument for GC in data
that is allocated piecemeal and has tangled lifetimes.

## Linked lists

- Singly linked in GC: `(type $node (struct (field $v i32) (field $next (mut (ref null $node)))))`.
  Build lists back to front for O(1) cons; reverse in place by relinking; walk
  with `br_on_null` to get a non-null typed reference for free. See
  [gc.wat](../examples/gc.wat).
- Doubly linked in linear memory: records {prev, next, value}, with one
  sentinel node whose prev and next point to itself when the list is empty.
  The sentinel removes every null check from insertion and removal:

  ```text
  insert x after p: x.prev = p; x.next = p.next; p.next.prev = x; p.next = x
  remove x:         x.prev.next = x.next; x.next.prev = x.prev
  ```

- Intrusive lists (link fields inside the payload record) avoid a separate
  allocation per element, which matters more in hand-managed memory than in
  GC.

## Trees

- **Red-black trees.** Use the conventional algorithm (Cormen, Leiserson,
  Rivest and Stein, *Introduction to Algorithms*, chapter 13), not the
  left-leaning variant: Eddie Kohler measured left-leaning deletes doing about
  50 times as many rotations, for no less code.
  [rbtree.wat](../examples/rbtree.wat) implements insert, delete and a
  validator in linear memory with one black sentinel node standing in for
  every null child and the root's parent. The delete fixup relies on
  transplant writing the sentinel's parent field, so do not "optimize" that
  write away. Measured against a left-leaning GC-struct tree on a million
  random keys, it was 4 to 6 times faster.
- **WAVL trees** (Haeupler, Sen and Tarjan, 2015) rebalance in O(1) amortized
  time with at most two rotations per operation; the rank difference fits in
  two spare bits.
- **B-trees** suit caches better than binary trees: a node holds many keys in
  a contiguous array (64 to 256 bytes), searched linearly or with SIMD
  comparisons (`i32x4.lt_s` masks accumulated and summed counts the keys below
  a probe without branches). Fewer, larger nodes mean fewer cache misses and
  fewer allocations.
- **No recursion over data-dependent depth.** A degenerate binary search tree
  of n nodes is n levels deep, and engines allow roughly 20,000 (V8's baseline
  tier) to 150,000 frames. Use loops with an explicit stack (a GC array or a
  memory region) for traversals; recursion is fine when the depth is bounded
  by log(n), as in a balanced tree's validator or introsort's smaller side.
  [gc.wat](../examples/gc.wat) computes the height of a 20,000-level tree this
  way.

## Hash tables

- **Hash the key first.** Masking an unmixed key with capacity - 1 sends keys
  that differ only in high bits (multiples of 65536, aligned addresses) to
  one slot. The murmur3 finalizers are cheap and good:

  ```text
  fmix32: h ^= h >> 16; h *= 0x85EBCA6B; h ^= h >> 13; h *= 0xC2B2AE35; h ^= h >> 16
  fmix64: h ^= h >> 33; h *= 0xFF51AFD7ED558CCD; h ^= h >> 33; h *= 0xC4CEB9FE1A85EC53; h ^= h >> 33
  ```

  Fibonacci hashing (multiply by 0x9E3779B97F4A7C15 and take the *top* bits
  with a shift) is a cheap alternative for reducing an already-mixed hash to
  a table index. Hashes built on a 64x64 to 128-bit multiply (wyhash,
  rapidhash, XXH3's core) are slow in Wasm without wide arithmetic.
- **Every key value is a key.** If any i32 can be stored, emptiness cannot be
  a key value. Keep it in a separate field or control byte.
- **Robin Hood probing with backward-shift deletion** is the best simple
  design. An entry farther from its home slot displaces one closer to home,
  so lookups stop early. Deletion shifts the following entries back one slot
  until an empty slot or an entry at its home. No tombstones means insert and
  delete churn never degrades the table. [hashmap.wat](../examples/hashmap.wat)
  survives 300,000 insert/delete pairs on one live key, the test that hangs
  or bloats a tombstone table.
- **Tombstones**, if you use them, need cleanup: count them and rehash in
  place when live plus tombstones exceeds the load limit.
- **SwissTable-style groups.** Store one control byte per slot (7 hash bits
  or an empty or deleted marker) and test 16 at a time with
  `i8x16.eq` against a splatted hash byte, or 8 at a time with SWAR on an
  `i64` (hashbrown's portable group does exactly this, and lists wasm32 among
  its 64-bit-group targets). Lookups and misses become one group compare.
- **Growth.** Double the capacity at a load factor around 7/8 (Robin Hood
  and SwissTable both tolerate it). In linear memory, rehash into scratch
  space past the table and move it down with one `memory.copy`, which
  handles overlapping ranges.

## Sorting

- **Small inputs** (16 or fewer elements): insertion sort.
- **General comparison sort:** introsort. Take the median of three, move it
  to the front, and partition with Hoare's scheme so both scans stop on
  equal keys: all-equal input then splits evenly instead of going quadratic.
  Recurse on the smaller side and loop on the larger, so the stack depth is
  O(log n). Switch to heapsort below a depth limit of 2 log2(n) to bound the
  worst case. [sort.wat](../examples/sort.wat) sorts a million random i32s
  1.4 times faster than heapsort and handles sorted, reversed and all-equal
  input.
- **Further speedups to measure:** branchless Lomuto partitioning (`select`,
  or `l += (v < pivot)`) as in Rust's ipnsort; detecting already-sorted runs
  with one linear scan; sorting networks for fixed small sizes with
  `i32x4.min_s`/`max_s` (no blend needed, since min and max give both
  outputs).
- **Integer keys:** LSD radix sort with 8-bit digits (4 passes for u32),
  all histograms computed in one read pass, and passes skipped when every key
  falls into one bucket. It needs a scratch buffer the size of the input and
  often beats comparison sorts beyond a few thousand elements. For signed keys
  flip the sign bit; for floats flip the sign bit of positive values and all
  bits of negative ones.
- **Stable sort:** merge sort with a scratch buffer is simpler in linear
  memory than any in-place stable scheme.
