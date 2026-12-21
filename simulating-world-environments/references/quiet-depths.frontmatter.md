---json
{"skill":"simulating-world-environments","description":"Quiet Depths implementation map","tags":["simulating-world-environments","reference","graphics","simulation","water","quiet_depths"]}
---

# Quiet Depths implementation map

The links point to the same [tested revision](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/rough-seas.md)
so the producer, shader and test agree. For a local checkout, the path
after the revision is relative to the repository root. Port the contracts
and checks first. The component sizes below describe this game.

## Sky and cloud lighting

Start with [Lovis Odin's Cloud Lab](https://cloud-lab-lovis.vercel.app/)
and its [source and reading list](https://github.com/lovisdotio/cloud-lab).
Quiet Depths generates its own volume locally.

| Where to look | What to reuse |
| --- | --- |
| [cloud-volume.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/cloud-volume.js) | Repeatable 64³ tile with separate coarse and fine billow channels. Wrap every axis. |
| [cloud-march.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/cloud-march.js) | `field` combines banks, altitude, shear and erosion. `sunlight` samples four distances toward the light. The ray integrates premultiplied direct light, ambient light, haze and opacity. World meters become kilometers at the cloud boundary. |
| [cloud-dome.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/cloud-dome.js) | `CloudDome.update` captures immutable inputs per map. Two targets, 1536 × 384 or 2304 × 576, refresh in 24 strips. More strips per frame handle accelerated time. The completed captures crossfade over one simulation second. |
| [sky-shader.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/sky-shader.js) | `skyUV` inverts the elevation mapping with extra resolution near the horizon. `skyRadiance` shares transmission and light with the water. Horizontal wrap hides the panorama seam. |
| [scene.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/scene.js) and [water-shader.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/water-shader.js) | Follow the shared uniforms through the actual sky, reflection, glint and underwater passes. |

Keep the distinction between visual gaps and weather used by the rules.
The simulation never looks up an individual cloud texel to decide visibility.

## Open water, hull response and wake

[Algis et al., *Arc Blanc*](https://jcgt.org/published/0014/01/05/paper.pdf#page=1)
motivated separating the open sea, vessel response and the waves a vessel
emits. The game uses an analytic approximation. The paper also covers
spectral simulation and fluid grids that this implementation omits.

| Where to look | What to reuse |
| --- | --- |
| [SurfaceMotion.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/SurfaceMotion.elm) and [WavePacket.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/WavePacket.elm) | Five long components, a traveling group and a saved wave clock. `surfaceHeight` and `surfaceHeights` handle single and grouped queries. East and north map to scene X and negative Z. Height is positive up, depth positive down. |
| [SeaShading.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/SeaShading.elm) and [water-shader.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/water-shader.js) | Generate large-wave GLSL from simulation coefficients. Add 28 short waves in seven directional bands for lighting. `detailNormal` filters subpixel waves with derivatives, sharpens slopes and estimates folding from horizontal compression. |
| [SurfaceWake.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/SurfaceWake.elm) and [WakeField.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/WakeField.elm) | Record one crossing per second. Keep 26 seconds of history. Use world positions, heading, speed and exposed area to reconstruct traveling pulses. Bound combined displacement to one meter. |
| [wake-field.js](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/wake-field.js) and [WakeRibbons.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/WakeRibbons.elm) | Cull vertices outside conservative bounds, add wake height and analytic slopes, then layer crest foam with a local 25 cm coverage mask. Keep foam on the displaced surface. |
| [SurfaceMotion.elm, wakeSupport](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/SurfaceMotion.elm#L303-L352) | Sample both shoulders at bow, center and stern. A centerline-only measurement would miss the two arms. Pose changes affect the next waterline crossing. |
| [VesselSea.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/VesselSea.elm) and [Sailing.elm](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/elm/Sim/Sailing.elm) | Use a five-point support sampler for other vessels. Combine apparent wind and keel response with waves. Only the player submarine emits the coupled wake here. |
| [Hull lighting](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/src/scene.js#L106-L133) | Mask caustics with the sum of swell and wake at each fragment, upper-hull position and sky-facing orientation. |

For a compact pulse, normalize distance across the crest to `u`. Use
`(1 - u²)² (1 - 7u²)` inside `|u| < 1`, zero elsewhere. This is the
derivative of `u (1 - u²)³`. Its signed integral is zero and both the
height and slope vanish at the edges. Test that property before applying
spreading, clipping and overlap limits. It does not imply volume
conservation for the entire bounded wake.

## Repeat the checks

From the Quiet Depths root, use the Nix-built site and Chromium. The
browser runner accepts the directory containing the packaged `index.html`.

```sh
node scripts/browser-checks.mjs "$site" browser-sky-check.mjs browser-sea-check.mjs
```

- [Sky check](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/scripts/browser-sky-check.mjs) measures sky and sea pixels after replacing just the cloud map with a transparent texture. It tests camera turns, strip coverage, relighting, rewinds and invalidation while paused.
- [Sea check](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/scripts/browser-sea-check.mjs) uses WebGL transform feedback at 1,275 points. The limits here are 3 mm in height and 0.001 in slope. It also isolates wake displacement, crest foam, fine detail and mast cuts in a 390 × 844 viewport.
- [Wake tests](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/tests/wake-field.test.mjs) and [rough sea tests](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/tests/rough-seas.test.mjs) exercise the simulation. Follow the [verification notes](https://github.com/pmarreck/quiet_depths/blob/aa88af5cfd72abab2b38fcd06bf5413bd424c7f7/docs/plan_context/rough-seas.md#verification) for the cross-engine turn, save, restore and dive sequence.
