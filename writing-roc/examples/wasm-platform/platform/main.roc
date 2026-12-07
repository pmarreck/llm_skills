platform ""
	requires {
		step! : () => {}
	}
	exposes [Io, Math]
	packages {}
	provides { "roc_step": step_for_host! }
	hosted {
		"ex_hypot": Math.hypot!,
		"ex_io_get": Io.get!,
		"ex_io_set": Io.set!,
	}
	targets: {
		inputs_dir: "targets/",
		wasm32: {
			inputs: ["host.wasm", app],
			output: Shared,
			exports: ["roc_step", "ex_io_ptr", "ex_io_len"],
		},
	}

import Math
import Io

step_for_host! : () => {}
step_for_host! = || step!()
