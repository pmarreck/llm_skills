app [Model, Msg, init, subscriptions, update, view] {
	html: "https://github.com/niclas-ahden/joy-html/releases/download/0.18.0/6XAQypURmG12GNMHHZmjcXVGtctYy52mmPZoaUMWejRK.tar.zst",
	pf: platform "https://github.com/niclas-ahden/joy/releases/download/0.35.0/FtRCTy7CSPSdS2vLzGJPwYfcGurQfoaADXPNT8aJBBCr.tar.zst",
}

import html.Html exposing [div, text]
import html.Attribute exposing [id, on_pointer_down, style]
import pf.Effect
import pf.Sub
import pf.Wire

Model : { tick : U64, x : F64, vx : F64, presses : U64 }

Msg : [Frames(List(U8)), Pressed(Attribute.PointerEvent)]

init : Str -> (Model, List(Effect(Msg)))
init = |_| ({ tick: 0, x: 0.5, vx: 0.25, presses: 0 }, [])

## A pure fixed step: no host calls, so it can run inside update.
step : Model -> Model
step = |m| {
	x = m.x + m.vx * 0.008
	if (x > 1.0) { ..m, tick: m.tick + 1, x: 1.0, vx: F64.negate(m.vx) } else { ..m, tick: m.tick + 1, x }
}

run : Model, U32 -> Model
run = |m, n| if (n == 0) m else run(step(m), n - 1)

update : Model, Msg -> (Model, List(Effect(Msg)))
update = |model, msg|
	match msg {
		Frames(bytes) =>
			match Wire.reader(bytes).u32() {
				Ok((n, _)) => {
					next = run(model, n)
					(next, [Effect.send("air/draw", Wire.writer({}).u64(next.tick).f64(next.x).done())])
				}
				Err(_) => (model, [])
			}

		Pressed(_) => ({ ..model, presses: model.presses + 1 }, [])
	}

view : Model -> Html(Msg)
view = |model|
	div([id("table"), style([("touch-action", "none")]), on_pointer_down(|e| Pressed(e))], [text("tick ${model.tick.to_str()}")])

subscriptions : Model -> List(Sub(Msg))
subscriptions = |_| [Sub.listen("air/frames", [], |bytes| Frames(bytes))]

expect run({ tick: 0, x: 0.5, vx: 0.25, presses: 0 }, 3).tick == 3
