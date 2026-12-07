;; Stands in for a separate math library: exports hypot and counts its calls,
;; so the runner can see that Roc reached it.
(module
  (global $calls (export "calls") (mut i32) (i32.const 0))
  (func (export "hypot") (param $x f64) (param $y f64) (result f64)
    (global.set $calls (i32.add (global.get $calls) (i32.const 1)))
    (f64.sqrt (f64.add (f64.mul (local.get $x) (local.get $x))
                       (f64.mul (local.get $y) (local.get $y))))))
