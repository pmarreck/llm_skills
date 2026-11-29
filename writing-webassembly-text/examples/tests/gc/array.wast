(assert_return (invoke "array_squares" (i32.const 0)) (i32.const 0))
(assert_return (invoke "array_squares" (i32.const 4)) (i32.const 14))
(assert_return (invoke "array_squares" (i32.const 10)) (i32.const 285))
(assert_return (invoke "array_squares" (i32.const 1000)) (i32.const 332833500))
