# Freebuff

Status: **partially supported** — tool lifecycle only.

Freebuff (built on the Codebuff SDK) reads user hooks from
`~/.agents/hooks.json`. Only `PreToolUse` and `PostToolUse` are runnable from
a user hook today, so Open Island cannot observe session start, prompts, or
turn completion for Freebuff.

## Hook file

`~/.agents/hooks.json`

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "*",
        "hooks": [{ "type": "command", "command": "…", "timeout": 10 }]
      }
    ]
  }
}
```

- Root object contains a `hooks` record; event names map to arrays of groups.
- A group is `{ "matcher"?: string, "hooks": [handler, …] }`.
- A handler is `{ "type": "command", "command": string, "timeout"?: seconds }`
  with a maximum documented timeout of 60 s. Open Island uses 10 s.

> `~/.agents/` is a shared agent configuration directory. The installer merges
> into an existing `hooks.json` and only touches handlers whose command is the
> managed Open Island command.

## Events

Only `PreToolUse` and `PostToolUse` run. Open Island installs exactly those two
and does not pretend to support the rest.

## Payload

```json
{
  "hook_event_name": "PreToolUse",
  "tool_name": "…",
  "tool_input": { },
  "cwd": "/path/to/project",
  "tool_response": { }
}
```

There is **no `session_id`**. Open Island derives a stable session identifier
from the workspace path (FNV-1a hash of `cwd`), so every tool call in one
folder updates a single session row. If a future Freebuff version adds
`session_id`, the decoder prefers it automatically.

Freebuff parses hook stdout for decisions, so Open Island writes nothing to
stdout and only observes. The hook runs as fire-and-forget.

## Approval gate

Freebuff requires you to approve each hook in its own settings ("Turn on this
hook?") before it will run. Open Island cannot bypass that. After install,
open Freebuff's hook settings and approve the two Open Island handlers.

## Install / uninstall

```bash
swift run OpenIslandSetup installFreebuff     # merge managed groups into ~/.agents/hooks.json
swift run OpenIslandSetup statusFreebuff      # report whether managed hooks are present
swift run OpenIslandSetup uninstallFreebuff   # remove only Open Island handlers
```

Or use **Settings → Setup → Freebuff** in the app.

## Gaps

- No `SessionStart`/`Stop` hooks, so a Freebuff session appears when it first
  runs a tool. Process monitoring owns the row's lifetime.
- No `session_id`, so concurrent Freebuff windows working in the same folder
  collapse into one row.
- The approval gate means "installed" in Settings only means the handlers are
  on disk, not that Freebuff has approved them.
