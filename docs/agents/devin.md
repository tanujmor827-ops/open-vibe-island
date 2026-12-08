# Devin

Status: **supported** (Claude-compatible hook file).

Devin is a Windsurf-derived desktop agent. Its user hooks live in the same
JSON shape Claude Code uses, so Open Island reuses the Claude hook decoder
instead of maintaining a second payload model.

## Hook file

`~/.config/devin/config.json`

```json
{
  "version": 1,
  "hooks": {
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "…", "timeout": 10 }] }
    ]
  }
}
```

- Root object: `version` (integer `1`) and `hooks`.
- `hooks` maps event name → array of groups.
- A group is `{ "matcher"?: string, "hooks": [handler, …] }`.
- A handler is `{ "type": "command", "command": string, "timeout"?: seconds }`.
- Observed timeouts in Devin's own defaults: 3 s for `SessionEnd`, 10 s for
  lifecycle events.

## Events

Devin runs `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`,
`PermissionRequest`, `SessionEnd`, and `Stop`. Open Island installs all of
them; each one is low-noise except `PreToolUse`/`PostToolUse`, which are
per-tool by nature.

## Payload

Devin's stdin payload is byte-compatible with Claude Code: `hook_event_name`,
`session_id`, `cwd`, `tool_name`, `tool_input`, `tool_response`,
`transcript_path`. Open Island decodes it with `ClaudeHookPayload`, so
`--source devin` behaves exactly like `--source claude` for parsing.

## Install / uninstall

```bash
swift run OpenIslandSetup installDevin     # merge managed groups into ~/.config/devin/config.json
swift run OpenIslandSetup statusDevin      # report whether managed hooks are present
swift run OpenIslandSetup uninstallDevin   # remove only Open Island handlers
```

Or use **Settings → Setup → Devin** in the app.

Install merges into the existing file: user-authored hook groups and unrelated
keys are preserved. Uninstall removes only handlers whose command matches the
managed Open Island/legacy Vibe Island command; it never rewrites the rest of
the file.

## Gaps

- Devin does not publish a versioned hook schema. The merge logic is defensive:
  if the file is not a JSON object, install fails with an error rather than
  overwriting it.
- Jump-back relies on the `cwd` and terminal environment inherited by the hook
  process; Devin does not send terminal identifiers itself.
