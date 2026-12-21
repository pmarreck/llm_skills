---
name: writing-frontend
description: Build, convert, test or review any user-facing frontend in Elm. Use for HTML, CSS, JS, JavaScript, TypeScript, websites, web apps, PWAs, interactive READMEs, GitHub Pages, responsive layouts, forms, UI components, browser WASM and Ghostty demos. Includes existing pages even when the requested change is small.
metadata:
  tags: "writing-frontend, skill, frontend, HTML, CSS, Elm, JS, JavaScript, TypeScript, UI, UX, web, PWA, WASM, Ghostty, Cobalt2, Berkeley Mono, cursor shader, responsive design, accessibility, GitHub Pages, README"
---

# Writing frontends

**If the front-facing webpage doesn't yet use Elm, it needs to get converted to Elm.**
Use Elm for all current and future frontend work. This includes landing
pages, existing products, browser games, interactive documentation and demos.
Inventory every entry point, including secondary pages and the existing app
behind a new guide. A small edit to a legacy page still calls for migration.
Preserve a working release throughout. Track any unfinished conversion explicitly.

**Every browser demo must compile the full original product to WASM.**
Apply [writing-demos](../writing-demos/SKILL.md) before choosing a build
strategy, including for upgrades to existing demos. Elm owns the interface.
The product owns all behavior. A partial port is unfinished.

Runtime failures in shipped demos motivated this rule. Elm's types catch
incompatible values and missing cases before deployment. Model valid states
directly so the UI cannot claim a failed command succeeded or display results
from a canceled request. Ports, browser APIs, CSS and WASM still need real tests.

## Give Elm ownership

- Put the model, transitions, validation, rendering, navigation, errors and
  effects policy in Elm. Use explicit variants for loading, running, success,
  cancellation and failure. Give asynchronous requests IDs and ignore stale replies.
- Use semantic HTML and CSS. Keep static metadata, meaningful initial HTML and
  script-free fallback. Generate shared prose and examples from one source.
  Mount Elm into its own node. A token Elm widget beside the old JS app leaves
  the migration unfinished. Retire superseded handlers and state.
- Keep existing domain engines, CLIs and WASM. Isolate unavoidable JavaScript
  in small adapters for startup, ports, workers, canvas, audio and platform APIs.
  A renderer may own an isolated custom element's internals. Give every DOM node
  one owner. Decode inbound data, surface malformed replies and initialization
  failures in Elm, and release listeners, workers and timers on disposal.
- When two projects need the same behavior, extract one tested, versioned
  implementation and use it in both. Check for an existing one first. Share
  Elm controls, worker protocol, terminal adapter and browser checks where they
  match. Keep product commands, assets, themes and copy configurable. Pin the
  dependency in Nix. Prove reuse with two real consumers before generalizing.
- Follow [writing-elm](../writing-elm/SKILL.md) for the offline Nix build,
  optimized compilation, formatting, tests and elm-review. Use
  [writing-html](../writing-html/SKILL.md) for URLs, history and metadata and
  [writing-documentation](../writing-documentation/SKILL.md) for publication.

## Let visitors run the product

Start with a working, editable example. Accept arbitrary visitor inputs and
send them and presets through the same real WASM path. Show the invocation,
output, diagnostics and exit status. Never simulate behavior or replay results.
Use structured arguments and a disposable browser workspace. Protect host
files, credentials and private data. Preserve publication and persistence
restrictions. Run the [demo release checks](../writing-demos/SKILL.md#prove-the-shipped-build-runs-the-product)
before claiming parity.

## Use Berkeley Mono for all monospace text

Use `"Berkeley Mono", ui-monospace, monospace` everywhere monospace appears,
including code, keyboard hints, editors, form fields, tables, terminal output
and canvas labels. Share one font stack across CSS and renderers. Set it
explicitly in Ghostty and canvas code. Use a local installation with fallback
for missing fonts or glyphs. Only ship font files with explicit permission
for web distribution. Recheck terminal sizing and selection after fonts load.

## Credit the font and terminal style

At the bottom of every page that uses Berkeley Mono, link the font name to
its product page. For every in-browser terminal, credit the actual theme
beside the font and link to its source. If the palette differs, say “adapted
from” and name the original. For a custom theme, link to its definition.

When the cursor uses the Ghostty pulse, link to the public gist with the
Linux and macOS shaders and installation instructions. Credit the effect
even when the browser implements the curve in its own renderer. Use these
exact link destinations for Berkeley Mono, Cobalt2 and the pulse.

> [Berkeley Mono](https://usgraphics.com/products/berkeley-mono) by U.S. Graphics Company ·
> [Cobalt2 theme](https://github.com/mbadolato/iTerm2-Color-Schemes/blob/master/ghostty/Cobalt2) ·
> [Get the pulsing cursor for Ghostty](https://gist.github.com/pmarreck/b56d94f6c936e5438c7a432e25452cf7)

Include only the credits that apply. Keep them visible outside collapsed
disclosures and verify the links on mobile and desktop.

## Make the prompt a real line editor

The block marks the next insertion point. For a custom prompt, keep the
editable buffer and cursor together in Elm. Decode Ghostty key sequences
into editing actions, including sequences split across input chunks. Dropping
every Escape-prefixed event silently disables arrow keys. If a real shell or
TUI owns editing, forward input to it exactly once and honor its cursor.

- Left and Right move through the input. Home and End go to its boundaries.
  Up and Down traverse history or move vertically where supported. Restore
  the draft when returning from history. Never move into the prompt prefix.
- Insert typing and paste at the cursor. Backspace removes the preceding
  character, Delete the following one. Respect boundaries. Enter submits
  the whole edited line even when the cursor is in the middle.
- Redraw the changed text, clear stale cells and put the block at the new
  position. Preserve the insertion point through wrapping, resize and refocus.
  For Unicode input distinguish grapheme boundaries from terminal cell widths.
- Verify with real keys, painted coordinates and submitted results. For
  example, type `82 2`, press Left, type `8` and press Enter. Expect `82 82`.
  Compare with direct entry. Exercise both deletion directions, edge keys,
  wrapped lines and a narrow viewport. Verify normal field editing still works.

## One terminal cursor

- In an editable Ghostty terminal, show only its block. Scope
  `caret-color: transparent` to the mount, nested editable nodes and keyboard
  textarea. Keep normal carets in separate fields and hide the block on
  output-only displays. Preserve selection, focus outlines and keyboard access.
- Anchor the hidden textarea inside its host, usually with `position: relative`.
  Otherwise focus can jump to the document origin mid-drag. Respect existing
  focus, fragment links and touch layouts during both immediate and deferred
  focus calls from Ghostty Web 0.4.
- Animate only while the document is visible and focused and the terminal
  contains focus. Synchronize on mount, focusin/out, window focus/blur and
  visibility changes. On blur or reduced motion leave the block steady and
  visible. Respect an application-hidden cursor. Restart at full strength on
  movement or refocus.
- Match the Ghostty fragment shader. Fade out over **500 ms** and back over
  **500 ms**. For elapsed milliseconds since the last move or focus, let
  `u = abs(1 - (elapsed % 1000) / 500)` and `strength = u*u*(3 - 2*u)`.
  Mix the bare cell with the rendered cursor cell at that strength, preserving
  the glyph. Use the renderer's cursor pass or a cell-local equivalent.
  Disable native blinking during the pulse. Never fade the whole canvas or
  draw a second cursor. If the renderer only supports binary visibility, use
  a single 500 ms half-cycle blink. Document any fixed-cadence limitation.
- Drive the animation clock in tests. Inspect painted pixels at 0, 250, 500,
  750 and 1000 ms. Expect full, half, bare, half, full for the pulse. Check
  blur during the dimmest frame, refocus, typing, both native caret colors
  and a real drag after scrolling. Assert stable page position and copied text.

## Make controls obvious and use the screen

Use real links, buttons and `details`/`summary`. Give every enabled clickable
control a **pointer cursor**, including the whole Licenses disclosure and its
icon. Include visible hover, keyboard focus and expanded states. Verify the
computed cursor under the pointer, keyboard activation and touch behavior.
Keep text selectable and disabled controls visibly inactive.

Design from 320 px through **3440 × 1440**. Let the workspace grow. Place
input, live output, visualizations and reference material beside each other
when useful. Keep prose around 60–80 characters per line. Avoid a phone-width
column on an ultrawide display and stretched full-width paragraphs. Stack
panels on narrow screens in a sensible reading order. Refit the terminal
after resize, contain wide output locally and preserve input and focus.

## Verify the release

Reproduce reported failures first. Test Elm transitions and decoders, then
exercise the optimized build in a real browser. Fail on unexpected console
errors, uncaught exceptions or rejected promises. Check deep links, reload,
keyboard, touch, zoom, reset, blocked assets and script-free fallback. Inspect
rendered layouts at phone, laptop and 3440 × 1440 sizes. Confirm the deployed
revision and exercise it at its real base URL. Report remaining limits and
distinguish emulation from physical device testing.
