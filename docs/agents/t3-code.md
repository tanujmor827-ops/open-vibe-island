# T3 Code

Status: **supported via source tagging** — no hook file to install.

T3 Code (`com.t3tools.t3code`) is a host that runs the underlying agent CLIs
(Claude Code, Codex, …) with their own configurations. It does not expose a
user-level lifecycle hook file of its own. Open Island therefore does not
install anything for T3; it re-tags runs that T3 starts.

## How it works

T3 exports environment variables into the agent processes it spawns. The
OpenIslandHooks CLI checks them before forwarding a payload:

| Signal | Meaning |
|---|---|
| `T3CODE_HOME` | T3 home directory (`~/.t3`) |
| `T3CODE_CLI_PATH` | Path to the `t3` CLI |
| `T3CODE_DESKTOP_HOST_SCOPE` | Marks a T3 desktop-hosted run |
| `CODEX_INTERNAL_ORIGINATOR_OVERRIDE` containing `T3` | Codex run launched by T3 |

When any of these are present and the hook is on the Claude-compatible path,
the CLI overrides the reported source to `t3code`. The session then appears as
**T3 Code** instead of the provider it runs on. Codex runs keep their own
tool tag, because T3 does not currently provide an override that distinguishes
them cleanly.

This is a display attribution, not a second hook installation: the Claude
Code hooks still do the actual work.

## Setup

1. Install the Claude Code hooks (**Settings → Setup → Claude Code**, or
   `swift run OpenIslandSetup installClaude`).
2. Launch agents from T3 as usual. Runs T3 starts are reported as T3 Code.

There is no `installT3Code` write step. The setup command exists so scripts
can call it and get an explanation:

```bash
swift run OpenIslandSetup installT3Code     # prints the tagging explanation
swift run OpenIslandSetup statusT3Code      # reports "env-based tagging (no hook file)"
swift run OpenIslandSetup uninstallT3Code   # no-op
```

## Gaps

- If a future T3 build strips these environment variables, attribution falls
  back to the provider (Claude Code / Codex). There is no fallback heuristic
  based on process ancestry.
- T3 Code does not emit its own session id, so the session id is whatever the
  underlying provider reports.
- Only the Claude-compatible path is tagged. Codex runs launched by T3 keep
  the Codex tag.
