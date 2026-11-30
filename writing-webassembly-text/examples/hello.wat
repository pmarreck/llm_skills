;; A WASI preview 1 command written directly in WAT.
;;
;; Run: wasmtime run hello.wat a b
;; Prints "Hello, WASI!" and "argc=3", then exits with status 3 (argc counts
;; the program name). Wasmtime runs .wat text directly; other runtimes need
;; the binary from `wasm-tools parse`.
;;
;; Techniques shown:
;; - preview1 functions return an errno (0 = success) and write results through
;;   pointer parameters, here argc and the argument buffer size.
;; - fd_write takes an array of iovecs: 8-byte records {u32 buf, u32 len}, and
;;   the array length counts records, not bytes.
;; - A command exports `_start` and `memory`. proc_exit does not return.
;; - Wrapped as a component (wasm-tools component new --adapt ...), proc_exit(3)
;;   ends the host with status 1: WASI 0.2's exit only carries ok or error.
(module
  (import "wasi_snapshot_preview1" "fd_write" (func $fd_write (param i32 i32 i32 i32) (result i32)))
  (import "wasi_snapshot_preview1" "args_sizes_get" (func $args_sizes_get (param i32 i32) (result i32)))
  (import "wasi_snapshot_preview1" "proc_exit" (func $proc_exit (param i32)))
  (memory (export "memory") 1)

  ;; Memory map:
  ;;   0  argc (u32)          4  argv buffer size (u32)
  ;;   8  bytes written (u32) 16 iovec {buf, len}
  ;;   64 greeting            128 "argc=" followed by digits and "\n"
  (data (i32.const 64) "Hello, WASI!\n")
  (data (i32.const 128) "argc=")

  ;; Write len bytes at ptr to stdout (fd 1); trap if WASI reports an error.
  (func $print (param $ptr i32) (param $len i32)
    (i32.store (i32.const 16) (local.get $ptr))
    (i32.store (i32.const 20) (local.get $len))
    (if (call $fd_write (i32.const 1) (i32.const 16) (i32.const 1) (i32.const 8))
      (then (unreachable))))

  ;; Write $n in decimal at $dst; return the number of bytes written.
  (func $utoa (param $n i32) (param $dst i32) (result i32)
    (local $len i32) (local $t i32) (local $p i32)
    ;; Count the digits first so they can be written front to back.
    (local.set $t (local.get $n))
    (loop $count
      (local.set $len (i32.add (local.get $len) (i32.const 1)))
      (br_if $count (local.tee $t (i32.div_u (local.get $t) (i32.const 10)))))
    (local.set $p (i32.add (local.get $dst) (local.get $len)))
    (loop $digits
      (local.set $p (i32.sub (local.get $p) (i32.const 1)))
      (i32.store8 (local.get $p) (i32.add (i32.const 48) (i32.rem_u (local.get $n) (i32.const 10))))
      (br_if $digits (local.tee $n (i32.div_u (local.get $n) (i32.const 10)))))
    (local.get $len))

  ;; Command entry point: print the greeting, then print "argc=N" where N is the
  ;; argument count, then exit with N as the status. Traps if a WASI call fails.
  (func (export "_start")
    (local $argc i32) (local $len i32)
    (call $print (i32.const 64) (i32.const 13))
    (if (call $args_sizes_get (i32.const 0) (i32.const 4)) (then (unreachable)))
    (local.set $argc (i32.load (i32.const 0)))
    (local.set $len (call $utoa (local.get $argc) (i32.const 133)))   ;; just after "argc="
    (i32.store8 (i32.add (i32.const 133) (local.get $len)) (i32.const 10))
    (call $print (i32.const 128) (i32.add (local.get $len) (i32.const 6)))
    (call $proc_exit (local.get $argc)))
)
