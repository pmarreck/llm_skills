(assert_return (invoke "tree_height" (i32.const 0)) (i32.const 0))
(assert_return (invoke "tree_height" (i32.const 1)) (i32.const 1))
(assert_return (invoke "tree_height" (i32.const 5)) (i32.const 5))
