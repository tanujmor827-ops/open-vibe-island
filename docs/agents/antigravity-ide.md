# Antigravity IDE

Status: **supported** (dedicated hook schema, separate config path).

Antigravity IDE is the editor build of Antigravity (`com.google.antigravity-ide`).
It runs the same agent and emits the same camelCase hook payload as
[Antigravity](antigravity.md), but reads its hooks from a separate
per-application directory.

## Hook file

`~/.gemini/antigravity-ide/hooks.json`

```json
{
  "open-island": {
    "SessionStart": [
      { "type": "command", "command": "…", "timeout": 10 }
    ],
    "PreToolUse": [
      {
        "matcher": "*",
        "hooks": [{ "type": "command", "command": "…", "timeout": 30 }]
      }
    ]
  }
}
```

The path comes from Antigravity's own `geminiDir` resolution:
`~/.gemini/<applicationName>` with `applicationName = "antigravity-ide"`. The
schema, container key (`open-island`), event shapes, and timeouts match the
Antigravity app exactly.

## Events

`SessionStart`, `PreInvocation`, `PostInvocation`, `PreToolUse`, `PostToolUse`,
and `Stop` — identical to Antigravity.

## Payload

Identical `AntigravityHookPayload`. The only difference is the source tag: the
hooks CLI passes `--source antigravityide`, and the bridge maps it to the
`Antigravity IDE` row (`AgentTool.antigravityIDE`) instead of `Antigravity`.

Transcripts live under `~/.gemini/antigravity-ide/…`.

## Install / uninstall

```bash
swift run OpenIslandSetup installAntigravityIDE     # merge the open-island container
swift run OpenIslandSetup statusAntigravityIDE
swift run OpenIslandSetup uninstallAntigravityIDE   # remove only the open-island container
```

Or use **Settings → Setup → Antigravity IDE** in the app.

## Gaps

- Same as Antigravity: no `PostCompact`, no output gating beyond
  `{"decision":"allow"}` for `PreToolUse`.
- Installing both Antigravity and Antigravity IDE is supported; each writes to
  its own file and shows its own Settings row.
