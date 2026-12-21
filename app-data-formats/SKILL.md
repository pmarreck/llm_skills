---
name: app-data-formats
description: Choose, implement or review persistent CLI and GUI configuration, portable preferences, local state, structured logs and event streams. Covers JSON, JSONL, NDJSON and the narrow PrintableBinary pb-json profile for string values.
metadata:
  tags: "app-data-formats, skill, settings, preferences, config, XDG, state, JSON, JSONL, logging, printable-binary"
---

# Application data formats

Use these defaults for new formats the application owns. Preserve external
contracts such as Cargo manifests, Nix lockfiles and existing wire formats.
Plan explicit, reversible migrations when changing a format in use.

## Protect existing readers

For repositories with any GitHub stars, preserve backward compatibility
through versioning when a change affects existing consumers. Apply the
same care when the count is unknown. Zero stars never authorizes breaking
an existing contract. Check the current count at migration time.

Give incompatible representations distinct versions or opt-in entry
points. Keep reading legacy inputs, including unversioned ones. Preserve
existing output for old clients and offer new output explicitly. Test
old fixtures against the new reader and old readers against compatibility
output. Keep originals recoverable and verify rollback. A version field
alone cannot make an incompatible change safe.

| Data | Default | When the PB JSON profile is selected |
| --- | --- | --- |
| Preferences, state or a structured snapshot | `.json` | `.pb.json` |
| Structured logs, events or append-only history | `.jsonl` | `.pb.jsonl` |
| Equivalent newline-delimited spellings to accept | `.ndjson` | `.pb.ndjson` |

## Settings and state

Keep portable preferences in `~/.config/<appname>/prefs.json` and local
state in `state.json` beside it. Sync preferences only. Portable ignore
globs belong with preferences. Machine paths and session data stay local.
Use [preferences and state](references/preferences-and-state.frontmatter.md) for XDG,
credential handling, migration and verification.

When supporting layered settings, resolve each key from built-in defaults,
global config, project config, environment and direct arguments in that
order. Later explicit values win. Preserve inherited values for omitted
keys. Treat false, zero and empty strings according to the schema. Offer
an inspection mode such as `--print-config` showing effective values and
their sources. Redact credentials in diagnostics and inspection output.

## Logs and history

Write one complete UTF-8 JSON record per line, terminated with LF. Use
a JSON serializer, including for messages with embedded line breaks.
Keep progress messages and human diagnostics out of machine-readable
stdout. Redact sensitive data before persistence or encoding.

Define the event schema, including how consumers identify an event and
interpret its time or sequence. Preserve existing schema versions and
field meanings. Exercise multiple records and a damaged record. Distinguish
a truncated last record from a clean end and report the record number.
Use JSONL as the source for [human-facing reports](../writing-documentation/SKILL.md)
when the underlying data records events or observations.

## PrintableBinary for JSON

Use plain JSON when its strings are easy to read or consumers expect it.
When escaping impairs editing or review and all readers support the
profile, use the **JSON-specific value profile** and its PB extension.
Use one declared format per file or stream. For example, a profile-aware
app can use `state.pb.json` for Windows paths while keeping `prefs.json`
plain. Never write two competing sources for the same settings.

- Use the existing `pb-json` codec or a compatible library with a proven
  JSON parser. Apply the profile after JSON unescaping to every string
  value, including array elements and root strings. Keep keys ordinary
  UTF-8 JSON. Reject duplicate decoded keys. Preserve number tokens,
  booleans and nulls.
- In untagged text replace only U+0000 through U+001F, double quote and
  backslash. Preserve readable URLs, globs, spaces and multilingual text.
  U+F000 quotes literal replacement glyphs and itself. Applying the
  general PrintableBinary alphabet throughout would change readable
  punctuation and break literal searches.
- Specify conversion direction explicitly. Never guess from a string's
  alphabet. Preserve validated whole-value binary or textual tags.
  Use `encode --literal-tags` when those prefixes are literal source text.
  Extract raw bytes only by explicit request. Encoding provides no secrecy.

Check `pb_json/FORMAT.md` at the selected codec revision for the wire
contract. Use a pinned dependency. From a configured shell the following
commands write to stdout or validate without changing the inputs.
In a source checkout the project's `./run` can stand in for `pb-json`.

```sh
pb-json encode config.json
pb-json validate config.pb.json
pb-json inspect config.pb.json
pb-json decode config.pb.json
printf '%s\n' '{"path":"C:\\tmp"}' '{"line":"a\nb"}' | pb-json encode --lines
```

Use `--lines` for a record stream on stdin. Filename suffixes select
framing only. Compare encoded fixtures with independently specified
values as well as testing round trips. For example, a newline maps to
`¶` and a literal paragraph sign maps to U+F000 followed by `¶`.
Cover malformed quoting, nested arrays, untouched keys and a large
integer such as `9007199254740993`. Check the original number token
before any conversion through floating point.
