# Antigravity

Status: **supported** (dedicated hook schema).

Antigravity is Google's agentic IDE/app pairing. Its hooks are not
Claude-compatible: payload fields are camelCase, the session identifier is
`conversationId`, and tool details arrive in a `toolCall` object. Open Island
uses a dedicated `AntigravityHookPayload` decoder.

## Hook file

`~/.gemini/config/hooks.json` (global). Workspace hooks may also live in
`.agents/hooks.json`; Open Island only manages the global file.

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

- The root object is keyed by a hook-container name. Open Island owns the
  `open-island` key and leaves every other container untouched.
- `PreToolUse` and `PostToolUse` are arrays of groups
  `{ "matcher": string, "hooks": [handler, …] }`.
- `SessionStart`, `PreInvocation`, `PostInvocation`, and `Stop` are flat arrays
  of handlers `{ "type": "command", "command": string, "timeout"?: seconds }`.
- Antigravity's default handler timeout is 30 s; Open Island uses 30 s for
  `PreToolUse` and 10 s elsewhere.

## Events

Antigravity 1.x exposes `SessionStart`, `PreInvocation`, `PostInvocation`,
`PreToolUse`, `PostToolUse`, and `Stop`. Open Island installs all of them.

## Payload

```json
{
  "hookEventName": "PreToolUse",
  "conversationId": "…",
  "cwd": "/path/to/project",
  "workspacePaths": ["/path/to/project"],
  "transcriptPath": "…",
  "lastUserInput": "…",
  "toolCall": { "id": "…", "name": "…", "args": { } },
  "stepIdx": 1
}
```

Event-specific fields:

| Event | Extra fields |
|---|---|
| `SessionStart` | `transcriptPath`, `artifactDirectoryPath`, `modelName` |
| `PreInvocation` | `invocationNum`, `initialNumSteps`, `lastUserInput` |
| `PostInvocation` | `invocationNum`, `initialNumSteps` |
| `PreToolUse` | `toolCall`, `stepIdx` |
| `PostToolUse` | `toolCall`, `stepIdx`, `error` |
| `Stop` | `executionNum`, `terminationReason`, `fullyIdle`, `continuationActive` |

`conversationId` becomes the Open Island session id. The hooks CLI adds
`hook_source: "antigravity"` so the bridge tags the session as Antigravity (the
IDE writes `hook_source: "antigravityide"`).

## Directive responses

Antigravity parses stdout. Open Island observes and does not gate tools:

- `PreToolUse` → `{"decision":"allow"}` so Antigravity's own permission flow
  stays in charge.
- Every other event → `{}`.

## Install / uninstall

```bash
swift run OpenIslandSetup installAntigravity     # merge the open-island container
swift run OpenIslandSetup statusAntigravity
swift run OpenIslandSetup uninstallAntigravity   # remove only the open-island container
```

Or use **Settings → Setup → Antigravity** in the app.

## Gaps

- Antigravity has no documented `PostCompact`, so compaction events are not
  surfaced for either Antigravity surface.
- The transcript directory `~/.gemini/antigravity/brain/<conversation>/` is
  used for context display only; Open Island does not parse it for metadata.
