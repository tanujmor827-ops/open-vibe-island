# MiniMax Code

Status: **supported** (Claude-compatible hook file).

MiniMax Code uses the Claude Code hook JSON shape in a dedicated
`~/.minimax/hooks.json`, plus a top-level `enabled` switch.

## Hook file

`~/.minimax/hooks.json` (user scope; the project file is
`.minimax/hooks.json` and is not managed by Open Island).

```json
{
  "enabled": true,
  "hooks": {
    "PreToolUse": [
      { "matcher": "*", "hooks": [{ "type": "command", "command": "…", "timeout": 10 }] }
    ]
  }
}
```

- `enabled` must be `true` for MiniMax to run any hooks. Open Island sets it on
  install and leaves it in place on uninstall, because other hook groups may
  still rely on it.
- MiniMax documents a per-hook timeout of 1–10 seconds. Every managed handler
  uses `timeout: 10` except `SessionEnd`, which uses `3` to match the
  fire-once nature of session teardown.
- MiniMax asks for the file to be mode `600`. The installer sets those
  permissions after writing.
- Like Claude Code, MiniMax also accepts Xcode-style direct handler objects in
  the event array; Open Island writes groups with `hooks: [...]` for
  consistency with its own uninstall matcher.

## Events

MiniMax defines `SessionStart`, `SessionEnd`, `UserPromptSubmit`,
`PreToolUse`, `PermissionRequest`, `PostToolUse`, `SubagentStart`,
`SubagentStop`, `Stop`, `PreCompact`, and `PostCompact`. Open Island installs
all of them. `PostCompact` is also supported by the shared Claude decoder, so
no event is silently dropped.

## Payload

The stdin envelope is Claude-compatible: `hook_event_name`, `session_id`,
`cwd`, `tool_name`, `tool_input`, `tool_response`, `prompt`,
`last_assistant_message`. Open Island decodes it with `ClaudeHookPayload`, so
`--source minimax` reuses the Claude path.

## Install / uninstall

```bash
swift run OpenIslandSetup installMinimax     # merge managed groups into ~/.minimax/hooks.json
swift run OpenIslandSetup statusMinimax      # report whether managed hooks are present
swift run OpenIslandSetup uninstallMinimax   # remove only Open Island handlers
```

Or use **Settings → Setup → MiniMax Code** in the app.

## Gaps

- MiniMax's own docs do not describe a stable schema beyond the Claude
  compatibility layer, so a future change to that shape would be a breaking
  change for every Claude-compatible integrator, not only Open Island.
- `enabled: false` in the user file disables the hooks regardless of the
  managed entries; the status row reports "not installed" in that case.
