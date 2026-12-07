## Functions from a separate math library module. The host forwards each call
## to the library export of the same name, bound by the embedder as the
## `math` import module.
Math := [].{
	hypot! : F64, F64 => F64
}
