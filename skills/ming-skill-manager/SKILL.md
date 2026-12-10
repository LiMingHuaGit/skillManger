---
name: ming-skill-manager
description: Manage local Agent Skill provenance (SOURCE.md records, library audits, unknown-source discovery), and read/write Skill Manager notch notes, manage its temporary file shelf, or control the notch panel. Use for Skill 来源管理/审计 or Skill Manager 灵动岛笔记与暂存文件.
---

# Skill Manager

One skill for provenance maintenance and the app's local workspace. Choose only the workflow needed for the user's request:

- **Create/import a skill, record or audit sources, identify third-party/unknown skills, or backfill SOURCE.md**: read [source-management.md](references/source-management.md), then use the bundled `scripts/manage_sources.py`. Source management works independently of the app and CLI.
- **Read/search/write notch notes, manage shelf references, or open/close the panel**: read [notch-notes.md](references/notch-notes.md), then use `skill-manager-notes`. Requires Python 3; the CLI starts the app if needed. This is distinct from the other app's `notch-notes` command.
- **Both**: perform the requested provenance work first, then add its findings to a note only if the user requested that output.

Resolve bundled scripts relative to this SKILL.md's directory. On cc-switch-managed machines maintain source at `~/.cc-switch/skills/<name>/`; deployed copies under `~/.codex/skills` may be replaced. Preserve existing source records and unrelated edits. Report confirmed vs inferred provenance separately. Do not interpret an unrelated use of another skill as a request to audit it.

Quick discovery:

```sh
python3 scripts/manage_sources.py --help
skill-manager-notes --help
```

Do not write directly to the app's archive/UserDefaults, and never write tokens or access-bearing URLs into provenance records. For local provenance writes, report the file path. For note mutations, report the returned note UUID. Verify the real result before claiming success.
