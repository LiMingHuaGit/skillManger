# Notch notes and shelf

Use `skill-manager-notes`, not `notch-notes` (a different application).
Requires Python 3 and the Skill Manager app with command support. The CLI starts the app when necessary; all operations go through the live app so editor changes are not overwritten by offline file writes. Use `--no-launch` to require an already-running app.

Read `skill-manager-notes --help` if command syntax is uncertain. Add `--json` for structured responses, and check exit status plus `ok`. Never edit the app's archive or UserDefaults directly.

Before modifying an existing note, list/search, then get it by UUID. Prefer UUIDs over indexes or `active`, since selection and tab ordering can change. Use append to add content; use update only when replacing the full text is intended. Delete only the user-requested note. The last note cannot be deleted.

```sh
skill-manager-notes list --json
skill-manager-notes search '会议' --json
skill-manager-notes get '<uuid>' --json
skill-manager-notes add --file /absolute/path/note.md --select --json
skill-manager-notes append '<uuid>' --text '- [ ] 跟进发布' --json
skill-manager-notes update '<uuid>' --file /absolute/path/revised.md --json
skill-manager-notes delete '<uuid>' --json
skill-manager-notes shelf list --json
skill-manager-notes shelf add /absolute/path/report.pdf --json
skill-manager-notes shelf remove '<shelf-uuid>' --json
skill-manager-notes panel open --json
```

For complex text prefer UTF-8 `--file` or `--stdin` to avoid shell interpolation. Append inserts a newline unless the note already ends in one; `--no-newline` concatenates directly. Add preserves the current selection unless `--select` is supplied.

Shelf operations retain file references. Remove/clear only removes references, never the original file. Do not move or delete originals to remove a shelf entry.

After mutations, inspect the returned UUID/content and re-read if verification is needed. If the connection fails after a request was sent, read state before retrying to avoid duplicate additions/appends. Stop if the app cannot be launched or its command service is unavailable; report the concrete error.
