---
name: writing-documentation
description: Choose Markdown or HTML when writing or reviewing READMEs, guides, research, architecture, benchmarks or decision reports. Use for single-source publishing, HTML JSON frontmatter and advisory terminal readability checks. For application UI use writing-html.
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
