## A fixed array of binary64 values that the embedder fills before a call and
## reads after it.
Io := [].{
	get! : U64 => F64
	set! : U64, F64 => {}
}
