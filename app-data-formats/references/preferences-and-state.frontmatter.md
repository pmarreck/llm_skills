---json
{"skill":"app-data-formats","description":"Application preferences and state","tags":["app-data-formats","reference","config","preferences","state","settings","XDG","JSON","printable-binary"]}
---

# Application preferences and state

For CLI and GUI applications, separate portable preferences and local state
in UTF-8 JSON. Put both under `~/.config/<appname>/`. When the app honors XDG paths, an
absolute `$XDG_CONFIG_HOME` selects the parent directory. These filenames apply
to new settings and to migrations of existing mixed settings files.
[XDG Base Directory Specification](https://specifications.freedesktop.org/basedir/latest/#variables)

| File | Examples | Git sync |
| --- | --- | --- |
| `prefs.json` | Colors, fonts, theme and portable ignore rules | Normally source-controlled. Keep filesystem locations, keys, tokens, cookies and machine-specific values out, including their encoded forms. |
| `state.json` | Window geometry, current playlist, configured repositories, machine-specific paths, login state, cookies and persistent keys | Local to each machine. Normally Git-ignored in the config repo. Preserve an existing OS credential store or other dedicated secret store when the app has one. |

Use separate models and save paths. Moving a window, resuming playback, or
changing the last-opened repository should update state without rewriting
preferences. If a field is specific to a device, session or filesystem, put it
in state even when a user can change it through a settings screen.

Portable ignore lists can contain relative paths and globs such as `build/`
and `**/.git/**`. Keep them in `prefs.json` when the patterns have the same
meaning across supported OSes. Store ignore entries tied to an actual machine
path, drive, home or mount in `state.json`.

Use plain JSON by default. For a profile-aware file follow
[PrintableBinary for JSON](../SKILL.md#printablebinary-for-json).
Apply the same sync and privacy rules to `prefs.pb.json` and
`state.pb.json`. Preserve existing field-level encoding contracts until
an explicit migration. Test literal Windows paths such as `C:\new\tracks`.

When migrating a mixed JSON or TOML file, classify its fields before writing
either destination. Preserve the original recoverably until both outputs have
been verified and keep unclassified values local pending review. Check that a
state-only save leaves preferences unchanged and that copying preferences to
another machine does not copy state. In a synced config repo, verify the state
file is ignored and absent from the index. Git ignore rules apply to untracked
files. [Git ignore behavior](https://git-scm.com/docs/gitignore)
