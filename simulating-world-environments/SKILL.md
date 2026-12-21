---
name: simulating-world-environments
description: Design, implement or verify realistic skies, volumetric clouds, weather, ocean waves, boat motion and two-way wake coupling in games or interactive 3D worlds. Use for sailing and submarine simulations, WebGL or GLSL water and sky shaders, reflections, foam, caustics, moving waterlines, replay consistency and mobile rendering budgets. Includes Quiet Depths implementation and test pointers.
metadata:
  tags: "simulating-world-environments, skill, simulation, graphics, lighting, water, waves, weather, rendering"
---

# Simulate world environments

Use [the implementation map](references/quiet-depths.frontmatter.md) for the tested
Quiet Depths code, original sources, tuning choices and browser probes.
Treat its values as starting points. Decide what the player must see,
what they can interact with and what must survive a replay.

## Establish the shared world

- Define axes, sea level, depth sign, distance units, wind **from** versus
  travel **toward**, heading convention and clock. Keep a single conversion
  at the renderer boundary. Test a cardinal wave against a known hull pose.
- Save the seed, weather, simulation time, accumulated wave phase and active
  wake sources. Integrate phase as conditions change. Multiplying the
  current speed by all elapsed time makes a wind change teleport the sea.
  Allow clear, windy days and a residual swell after the wind drops.
- Give physics and rendering a shared description of the large waves and
  disturbances. Let the CPU answer height queries and drive gameplay.
  Generate shader inputs from that description. Add fine appearance on the
  GPU. If a feature starts affecting navigation, visibility or collisions,
  give it a reproducible simulation representation.
- For exact replay and batched samples, use
  [optimizing-wasm-floating-point](../optimizing-wasm-floating-point/SKILL.md).
  Compare authoritative state exactly and rendered geometry within a
  justified precision budget.

## Build a sky the water can reflect

1. Combine a broad weather map with a repeating, seeded 3D density field.
   Shape a flatter base and billowing tops by altitude. Shear the top with
   wind. Spend fine erosion samples near cloud edges. Keep density
   independent of the sun so moving the light preserves the silhouette.
2. March the visible interval through the cloud layer. Integrate opacity
   front to back, attenuating the remaining light by density and step
   length. Probe toward the light from occupied samples. Skip empty space
   and stop when remaining transmission is negligible. Bound grazing rays.
3. Cache direct light, ambient light, haze and opacity in a panorama.
   Sample the same field along view and reflection directions. Use its
   transmission for sun and moon occlusion and glints. Keep sharp disks,
   stars and lightning at display resolution.
4. Reuse the panorama on camera turns. Reproject for small changes in eye
   position and wind. Freeze inputs while filling a second map in strips
   and blend only complete captures. Rebuild after a seek, scene change,
   large jump or graphics context restoration, even when paused. Budget
   for accelerated simulation. Skip updates when no view consumes them.

## Build water a boat can cross

1. Start with directional long waves and analytic slopes. Let traveling
   groups carry crests and troughs through the scene. Use the same height
   query for hull support, spray, camera immersion and shoreline effects.
2. Add shorter, nonoverlapping bands in the shader. Use the appropriate
   dispersion relation for the water depth. Filter by screen-space
   footprint before summing slopes. Derive bright breaking crests from
   steepness and horizontal compression. Check the distant horizon for
   flicker and the near field for repeating patterns.
3. Sample the hull along and across its length. Mean height gives lift,
   fore/aft differences give pitch and port/starboard differences give
   roll. Set support distances and response lag by vessel. For a sailing
   model, separately balance sail load, righting moment and drag. Verify
   steady heel in flat water before adding wave motion.
4. At a fixed simulation cadence, record where the moving hull intersects
   the disturbed surface. Emit from the leading end, reversing it astern.
   Keep crossings in world space after turns. Derive spreading, decaying
   crests and troughs from age, motion and exposed section. Bound lifetime,
   overlap and work. Query the previous disturbance for the new pose and
   crossing, then publish the updated history for the next step.
5. Displace the water mesh and add wake slopes to its normals. Place foam
   on the moving surface, including narrow mast cuts. Use a local mask for
   detail below grid spacing. Clear it when history empties. A useful
   acceptance test is crossing the trail with all foam disabled.
6. Gate refracted sunlight by each fragment's immersion below the **local**
   moving surface and its orientation toward the light. Blur and attenuate
   with depth. A camera underwater can still see a dry deck in a trough.

## Verify in the actual renderer

- Fix a seed, clock, position, camera and exposure. Change one input per
  comparison. Remove clouds and measure changes in both sky and reflection.
  Relight a fixed volume and require unchanged opacity. Compare a completed
  strip refresh with a full pass at its capture time. Test the azimuth seam.
- Read back actual shader heights and slopes. Compare with the CPU sampler
  around groups, overlapping wakes, boundaries and empty history. Disable
  displacement, crest foam, fine foam and caustics independently. Confirm
  dry pixels stay unchanged and submerged surfaces respond.
- Turn, reverse, cross the wake, dive, save, restore and seek backward.
  Check pose, history and expiration. Test calm, clear high wind, storm,
  low sun, night, fog and a camera passing through the waterline.
- Capture desktop and phone views in motion. Count passes, updated pixels,
  uploads and CPU work. Measure GPU cost separately when possible. Preserve
  the shared geometry when reducing visual quality. Check sustained power
  and thermals on actual mobile hardware before claiming a mobile budget.
