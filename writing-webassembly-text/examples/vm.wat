;; A stack virtual machine dispatching through typed function references, with
;; handlers chained by tail calls and division by zero raised as an exception
;; (WebAssembly 3.0: function references, tail calls, exception handling).
;;
;; Techniques shown:
;; - A table whose element type is a typed function reference,
;;   (ref null $handler), initialized by an active element segment. Calling an
;;   entry with return_call_ref needs no signature check, unlike
;;   call_indirect; an out-of-range opcode makes table.get trap.
;; - Threaded code with return_call / return_call_ref: each handler tail-calls
;;   the dispatcher, so millions of instructions never grow the call stack.
;; - Parameter names in a (type ...) definition do not name the parameters of a
;;   function declared with (type $handler): each function restates them,
;;   and the restated list must match the type exactly.
;; - VM state (pc, sp, end) passed as parameters, which engines keep in
;;   registers, rather than in globals, which are memory accesses.
;; - try_table catches an exception thrown arbitrarily deep in the tail-call
;;   chain. The call from run into the chain must be an ordinary call: a
;;   return_call inside try_table discards run's frame, and with it the
;;   handler, so the exception would escape.
;; - Unaligned i64.load / i64.load16_s for immediates: Wasm allows any
;;   alignment; the align= hint only promises, it never requires.
(module
  (type $handler (func (param $pc i32) (param $sp i32) (param $end i32) (result i64)))
  (memory (export "memory") 1)
  (tag $div_by_zero)

  ;; Operand stack: 256 i64 values at [1024, 3072).
  (global $STACK i32 (i32.const 1024))
  (global $DEPTH i32 (i32.const 256))

  (table $ops 9 (ref null $handler))
  (elem (table $ops) (i32.const 0) (ref null $handler)
    (ref.func $op_halt) (ref.func $op_push) (ref.func $op_add) (ref.func $op_sub)
    (ref.func $op_mul) (ref.func $op_div) (ref.func $op_dup) (ref.func $op_swap) (ref.func $op_jnz))

  ;; Address of operand stack slot $sp (each slot is 8 bytes) in the stack region.
  (func $slot (param $sp i32) (result i32)
    (i32.add (global.get $STACK) (i32.shl (local.get $sp) (i32.const 3))))

  ;; Address of the top value; traps on an empty stack.
  (func $top (param $sp i32) (result i32)
    (if (i32.eqz (local.get $sp)) (then (unreachable)))
    (call $slot (i32.sub (local.get $sp) (i32.const 1))))

  ;; Fetch the opcode at pc and tail-call its handler with pc past the opcode.
  (func $dispatch (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (if (i32.ge_u (local.get $pc) (local.get $end)) (then (unreachable)))   ;; ran off the code
    (return_call_ref $handler
      (i32.add (local.get $pc) (i32.const 1)) (local.get $sp) (local.get $end)
      (table.get $ops (i32.load8_u (local.get $pc)))))

  ;; Opcode 0, halt: return the top of the stack as the program's result.
  ;; Traps if the stack is empty. Does not dispatch further.
  (func $op_halt (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (i64.load (call $top (local.get $sp))))

  ;; Opcode 1, push: the next 8 bytes of code (little-endian, any alignment)
  ;; are an i64 immediate; push it and continue after the immediate. Traps if
  ;; the immediate runs past the end of the code or the stack is full.
  (func $op_push (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (if (i32.gt_u (i32.add (local.get $pc) (i32.const 8)) (local.get $end)) (then (unreachable)))
    (if (i32.ge_u (local.get $sp) (global.get $DEPTH)) (then (unreachable)))
    (i64.store (call $slot (local.get $sp)) (i64.load align=1 (local.get $pc)))
    (return_call $dispatch (i32.add (local.get $pc) (i32.const 8))
                           (i32.add (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Binary operators pop b, then a, and push a op b. $pair checks depth >= 2
  ;; and returns the address of a; b sits 8 bytes above it.
  (func $pair (param $sp i32) (result i32)
    (if (i32.lt_u (local.get $sp) (i32.const 2)) (then (unreachable)))
    (call $slot (i32.sub (local.get $sp) (i32.const 2))))

  ;; Opcode 2, add: pop b and a, push a + b (wrapping). Traps if fewer than
  ;; two values are on the stack.
  (func $op_add (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $a i32)
    (local.set $a (call $pair (local.get $sp)))
    (i64.store (local.get $a) (i64.add (i64.load (local.get $a)) (i64.load offset=8 (local.get $a))))
    (return_call $dispatch (local.get $pc) (i32.sub (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Opcode 3, sub: pop b and a, push a - b (wrapping). Traps if fewer than
  ;; two values are on the stack.
  (func $op_sub (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $a i32)
    (local.set $a (call $pair (local.get $sp)))
    (i64.store (local.get $a) (i64.sub (i64.load (local.get $a)) (i64.load offset=8 (local.get $a))))
    (return_call $dispatch (local.get $pc) (i32.sub (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Opcode 4, mul: pop b and a, push a * b (wrapping). Traps if fewer than
  ;; two values are on the stack.
  (func $op_mul (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $a i32)
    (local.set $a (call $pair (local.get $sp)))
    (i64.store (local.get $a) (i64.mul (i64.load (local.get $a)) (i64.load offset=8 (local.get $a))))
    (return_call $dispatch (local.get $pc) (i32.sub (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Opcode 5, div: pop b and a, push a / b (signed). Throws $div_by_zero when
  ;; b is 0; traps if fewer than two values are on the stack.
  (func $op_div (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $a i32)
    (local.set $a (call $pair (local.get $sp)))
    (if (i64.eqz (i64.load offset=8 (local.get $a))) (then (throw $div_by_zero)))
    ;; INT64_MIN / -1 still traps in i64.div_s; the spec only asks for /0.
    (i64.store (local.get $a) (i64.div_s (i64.load (local.get $a)) (i64.load offset=8 (local.get $a))))
    (return_call $dispatch (local.get $pc) (i32.sub (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Opcode 6, dup: push a copy of the top value. Traps if the stack is empty
  ;; or full.
  (func $op_dup (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $t i32)
    (local.set $t (call $top (local.get $sp)))
    (if (i32.ge_u (local.get $sp) (global.get $DEPTH)) (then (unreachable)))
    (i64.store offset=8 (local.get $t) (i64.load (local.get $t)))
    (return_call $dispatch (local.get $pc) (i32.add (local.get $sp) (i32.const 1)) (local.get $end)))

  ;; Opcode 7, swap: exchange the top two values. Traps if fewer than two
  ;; values are on the stack.
  (func $op_swap (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $a i32) (local $tmp i64)
    (local.set $a (call $pair (local.get $sp)))
    (local.set $tmp (i64.load (local.get $a)))
    (i64.store (local.get $a) (i64.load offset=8 (local.get $a)))
    (i64.store offset=8 (local.get $a) (local.get $tmp))
    (return_call $dispatch (local.get $pc) (local.get $sp) (local.get $end)))

  ;; Opcode 8, jnz: the next 2 bytes of code are a signed 16-bit offset,
  ;; relative to the first byte after the offset. Pop the top value and, if it
  ;; is nonzero, jump by the offset; otherwise fall through. Traps if the
  ;; offset runs past the end of the code or the stack is empty.
  (func $op_jnz (type $handler) (param $pc i32) (param $sp i32) (param $end i32) (result i64)
    (local $after i32) (local $v i64)
    (local.set $after (i32.add (local.get $pc) (i32.const 2)))
    (if (i32.gt_u (local.get $after) (local.get $end)) (then (unreachable)))
    (local.set $v (i64.load (call $top (local.get $sp))))
    (local.set $sp (i32.sub (local.get $sp) (i32.const 1)))
    (return_call $dispatch
      (select (i32.add (local.get $after) (i32.load16_s align=1 (local.get $pc)))
              (local.get $after)
              (i64.ne (local.get $v) (i64.const 0)))
      (local.get $sp) (local.get $end)))

  ;; Run the program in the $len bytes of bytecode at $code with an empty
  ;; stack and return its result: the top of the stack when it halts. Returns
  ;; INT64_MIN if the program divides by zero. Traps on a malformed program
  ;; (bad opcode, stack underflow or overflow, running off the end of the code).
  (func (export "run") (param $code i32) (param $len i32) (result i64)
    (block $caught
      (return
        (try_table (result i64) (catch $div_by_zero $caught)
          ;; An ordinary call, so this frame and its handler survive.
          (call $dispatch (local.get $code) (i32.const 0) (i32.add (local.get $code) (local.get $len))))))
    (i64.const 0x8000000000000000))
)
