app [step!] { pf: platform "platform/main.roc" }

import pf.Io
import pf.Math

## Reads a vector from slots 0 and 1, writes its length to slot 2 and the
## length's clamp into [0, 1] to slot 3.
step! : () => {}
step! = || {
	length = Math.hypot!(Io.get!(0), Io.get!(1))
	Io.set!(2, length)
	Io.set!(3, unit_clamp(length))
}

## Pure code needs no host, so `roc test` can check it.
unit_clamp : F64 -> F64
unit_clamp = |x| if (x < 0.0) 0.0 else if (x > 1.0) 1.0 else x

expect unit_clamp(2.0) == 1.0
expect unit_clamp(0.25) == 0.25
