---
name: writing-documentation
description: Write and review GitHub About descriptions, README openings, terminal screenshots, Pages demos, guides and reports. Choose Markdown or HTML, publish from one source and check terminal readability. For application UI use writing-html.
---

# Writing documentation

Choose the format for the reader's task. Keep the answer easy to find
before adding navigation or interactive features.

| What the reader needs | Default |
| --- | --- |
| Understand a repository and get started | Concise `README.md` with purpose, installation, quick start and a link to the full guide when available |
| Follow instructions, edit a plan or look up a command | Markdown for short references, `PLAN.md`, `INTENT.md`, `AGENTS.md`, skills, inbox notes and `.frontmatter.md` |
| Understand a system, compare alternatives or learn a workflow | Semantic HTML for substantial architecture docs, tutorials, user guides, research, benchmarks and decision reports |

Apply these defaults to new work and substantive revisions. Keep existing
format contracts and explicit delivery requests. Avoid bulk conversions.

## Earn the first five seconds

Read the GitHub About description and the first prose paragraph of the
default-branch README **independently**. Can a new visitor tell what problem
this solves, why they care and how to use it? Keep strong openings. Prioritize
missing, outdated and implementation-first ones. Check the rest of the README
for stale commands, examples, links and support claims while you are there.

- **About** leads with a concrete outcome. Name the key capabilities and ways
  in (CLI, TUI, app, library, API, FFI). Keep it punchy enough for search.
  Include speed when measured. Give the workload and units or the comparator.
- **README** restates the benefit in more detail. Verify platforms and
  interfaces against what ships. Link measured speed to reproducible evidence
  with input size, machine, version and baseline. Omit unsupported claims.
  Save implementation history for later.
- **End the opening with proof.** Set up one useful example in the final
  sentence and put it immediately below. Show a real command and its output,
  an API call and its result, or an in-use GUI or TUI screenshot. Prefer a
  screenshot for visual CLIs such as directory trees. Give images useful alt
  text and keep commands copyable. Use clean, public fixtures.

Capture actual terminal output through libghostty with the Cobalt2 palette
and Berkeley Mono. Render the resulting styled cells locally. Verify the
font, glyphs, contrast and line wrapping at README width. Keep the capture
command and inputs reproducible. Never commit private paths, credentials or
font files with the image.

For a fleet review, track About and README separately by repository and
revision. Coordinate substantive rewrites with the project owner. Recheck
both published surfaces before marking them done.

## Author each fact once

Keep the GitHub entry point useful without leaving the repository. Link to
an existing published guide, such as a GitHub Pages site, after verifying
the destination. If there is no site, give a repository path and local
viewing instructions. Publishing is a separate decision.

When the same commands or explanations appear in two views, render them
from one maintained source at build time. Reuse Markdown or stable named
sections when practical. For an HTML-first report, generate the terminal
view on demand. For benchmarks, derive the initial table and interactive
charts from the same [structured data](../app-data-formats/SKILL.md).
Never require two hand-edited versions to stay in sync.

For a richer GitHub Pages companion, build `README.html` from the same
opening, examples and evidence as `README.md`. Link to the verified live
page from Markdown. Keep the static example usable before an interactive
demo loads. For public command-line demos, prefer running the real WASM
program against resettable sample data in the browser. Label recordings and
simulations clearly. Never expose the maintainer's shell or private files.

### Terminal input in browser demos

Show one cursor per editable terminal. Use Ghostty's block cursor. Set
`caret-color: transparent` on its editable mount and keyboard textarea.
Blink only while the document has focus and the terminal contains focus.
Keep the block steady on blur. Sync `term.options.cursorBlink` on mount,
terminal `focusin` and `focusout`, and window focus and blur. Remove listeners
when disposing a mount. Preserve focus outlines, selection and normal
carets in separate form fields. Hide the block in output-only displays.

Guard against Ghostty Web 0.4 focusing twice during `open()`. Respect
touch layouts, deep links and existing focus. In browser tests check both
computed caret colors, painted block changes on focus, blur and refocus,
and actual typing. Drive the blink callback directly where practical.

Anchor Ghostty's hidden textarea inside the terminal, usually with
`position: relative` on the mount. Otherwise a mouse press can focus it
at the document origin and scroll the terminal away mid-selection.
Test a real drag after scrolling down. Check that the page stays put
and the copied text matches the selection.

## Make the initial HTML useful

Put the conclusion, assumptions, commands, links, warnings and supporting
evidence in the document before JavaScript runs. Use headings, lists, code
blocks, real links and tables with headers. Give charts a readable table
or a summary with the decisive numbers. Describe what a diagram conveys.
Show initial results before offering filters or adjustable assumptions.

Use [writing-html](../writing-html/SKILL.md) for stable anchors, navigation,
keyboard use and browser checks. Prefer a self-contained file for reports
people download or open on another computer. Check it offline in isolation.

## HTML frontmatter

Use a single non-executable JSON data block in the head for document
frontmatter. Keep ordinary HTML title, language and description metadata.
Use existing project fields when specified. This example illustrates a
versioned record with a relative source and an RFC 3339 timestamp.

```html
<script type="application/json" id="frontmatter">
{"schema":1,"kind":"benchmark","status":"draft","tags":["allocator"],
 "created":"2026-12-17T13:49:00-05:00","sources":["results.jsonl"]}
</script>
```

Use a JSON serializer. Replace every literal `<` in its output with
`\u003c` before inserting it so content such as `</script>` cannot close
the block. Read its text with an HTML parser and parse as JSON without
executing page code. Check for duplicate blocks, malformed data and broken
references. Metadata in a shared document is public to its readers.

## Check the terminal view (advisory)

When available, use Pandoc to inspect what a reader or agent can recover.

```sh
pandoc -f html -t gfm-raw_html --columns=88 report.html
```

Read the result. Can someone recover the recommendation, caveats, steps,
links and decisive evidence? Compare expected IDs and values with the
source. A three-by-three results table filled by JavaScript can convert
successfully with only the header left. A useful check flags those nine
missing results and accepts the equivalent static table.

Report specific losses or an unverified conversion. Fix gaps in the
document when practical. Keep this check advisory. It adds no mandatory
dependency or blocking CI gate.
