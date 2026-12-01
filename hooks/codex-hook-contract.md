# The Codex hook contract, as measured

Everything on this page was measured on **AKASHA, 2026-09-03, against `codex-cli 0.152.1`**, and
every claim says where it came from. That matters more than usual here: the previous version of
this repo's `hooks/README.md` listed `TurnStart` / `TurnEnd` as hook events on the strength of
those strings being present in the binary. They are present — as *session* events, a different
vocabulary that never reaches a hook. **A string in a binary proves the string, not the feature.**

The shared half of the picture — the event vocabulary both models expose, what stays deliberately
asymmetric, the model-neutral scripts — is
[`wp-codex-init` → `docs/08`](https://github.com/wolfpackdata/wp-codex-init-public/blob/develop/docs/08-hooks-and-event-vocabulary.md).
This page is the Codex half: the mechanism, the trust gate, and what it costs to get either wrong.

## Sources, and their standing

| Source | What it is good for |
|---|---|
| [learn.chatgpt.com/docs/hooks](https://learn.chatgpt.com/docs/hooks) and [.../config-file/config-advanced](https://learn.chatgpt.com/docs/config-file/config-advanced) | **Authoritative.** The published contract: events, payload fields, output semantics, matchers, handler fields, trust |
| The JSON Schemas inside `codex.exe` — `pre-tool-use.command.input`, `stop.command.output`, and ten more | What this *installed build* validates against. Use it to confirm the docs describe the version in front of you |
| `codex --help`, `codex exec --help`, `codex features list` | Flags and feature state (`hooks  stable  true`) |
| A session rollout, `~/.codex/sessions/…/rollout-*.jsonl` | The **model-facing** tool call. Useful, and *not* the hook payload — see the warning below |

> **The rollout is the wrong side of the normalisation.** It records what the model sent
> (`tool_name: "exec"`, a `tool_input` holding JavaScript that calls `tools.exec_command`). The
> published contract says a shell call reaches `PreToolUse` as **`tool_name: "Bash"`** with the
> command under **`tool_input.command`**. Codex normalises between the two. Reading the rollout
> and reporting it as the hook payload is exactly the failure this page opens by warning about,
> and it was made and corrected during this work (`wp-codex-init` PR #54, finding PR54-003).
>
> **Which shape a hook actually receives is still unverified**, because verifying it needs a hook
> that runs, and enabling one is Ry's call (Stop 7a). The adapters here handle **both**.

## 1. Codex implements Claude Code's hook contract

Not "resembles". Its binary carries the sentence:

> *"Claude requires `reason` when `decision` is `block`; we enforce that semantic rule during
> output parsing rather than in the JSON schema."*

Same event names, same snake_case payload keys, same refusal convention. That is why the
model-neutral scripts port with **no translation layer**, and it is the fact the whole
one-script-two-models design was betting on.

### Events

`PreToolUse` · `PermissionRequest` · `PostToolUse` · `PreCompact` · `PostCompact` ·
`SessionStart` · `SessionEnd` · `UserPromptSubmit` · `SubagentStart` · `SubagentStop` · `Stop` ·
`Interrupt`

No `Notification` (Claude Code has it, Codex does not). No `TurnStart` / `TurnEnd`.

### The payload

Every command hook gets one JSON object on stdin. Shared fields: `session_id`,
`transcript_path` (nullable), `cwd`, `hook_event_name`, `model`, `permission_mode`, `turn_id`.
Per event, the ones these hooks use:

| Event | Also carries |
|---|---|
| `PreToolUse` | `tool_name`, `tool_input`, `tool_use_id` |
| `SessionStart` | `source` — `startup` / `resume` / `clear` / `compact` |
| `Stop` | `stop_hook_active`, `last_assistant_message` |

**`stop_hook_active` is the one to notice.** It is how a `Stop` hook can tell it is being called
*again* on a stop it already blocked once — which is the difference between a lint and an
infinite loop. `codex-attribution-lint.sh` reads it and downgrades to a note.

### The answer

| | |
|---|---|
| allow | `exit 0` |
| refuse | **`exit 2`**, with one line on stderr — the binary's own error string is *"PreToolUse hook exited with code 2 but did not write a blocking reason to stderr"* |
| anything else non-zero | a **non-blocking** error: the tool call proceeds and only the user sees the message |

A structured JSON answer on stdout is available and is not required:
`{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny",
"permissionDecisionReason":"…"}}`. Every script here uses `exit 2`, because that is the one form
both hosts accept.

> **Codex parses a hook's stdout as JSON. Claude Code does not.** This is the difference that
> catches a script written for one and bound to the other, and it catches it on the *success*
> path, which is where nobody looks. Claude Code takes a `SessionStart` hook's plain stdout
> straight into the session context, so scripts written for it print a sentence; Codex answers
> that sentence with *"hook returned invalid session start JSON output"* — a hook that works
> perfectly reports a failed run on every single start. There are equivalents for `Stop`,
> `UserPromptSubmit`, `PostToolUse` and the rest.
>
> Three consequences, and they are the whole of it:
>
> - **Say nothing when there is nothing to say.** Exit 0 with empty stdout is success on both
>   hosts and needs no per-host thought.
> - **Wrap anything you do say.** `{"hookSpecificOutput":{"hookEventName":"SessionStart",
>   "additionalContext":"…"}}` for context, `{"systemMessage":"…"}` for a note.
> - **A refusal is unaffected** — it goes on **stderr**, not stdout, and both hosts read it there.
>
> That last one is why the gates needed no change and only the two informational hooks did
> (PR #30, finding PR30-001).

> **Exit `1` is the trap.** A hook that exits `1` to refuse *looks* like it is working — there is
> a message, in red — and refuses nothing. No script here ever exits `1` deliberately: a decision
> is allow or refuse, and "the script broke" must not read as either.

### Declaring a hook

Four locations, and **every layer that matches runs** — a nearer layer does not replace a further
one:

```
~/.codex/hooks.json          ~/.codex/config.toml        [hooks]
<repo>/.codex/hooks.json     <repo>/.codex/config.toml   [hooks]
```

Project-local hooks load only once that project layer is trusted. Both representations in one
layer loads both and warns; pick one per layer.

```toml
[[hooks.PreToolUse]]
matcher = "^Bash$"

[[hooks.PreToolUse.hooks]]
type = "command"
command = '/usr/bin/python3 "$(git rev-parse --show-toplevel)/.codex/hooks/policy.py"'
timeout = 30
statusMessage = "Checking Bash command"
```

Handler fields: `type`, `command`, **`commandWindows`** (a per-OS command — one entry serves both
boxes, which Claude Code's `settings.json` cannot do), `timeout` (seconds; default 600),
`statusMessage`, `additionalContextLimit`, `async`. **`type = "command"` is the only handler that
runs in 0.152.1** — `mcp_tool`, `prompt` and `agent` handlers are rejected at load
(*"MCP hooks are not supported"*).

Matchers are regexes on the tool name for `PreToolUse` / `PostToolUse` / `PermissionRequest`, on
the start source for `SessionStart`, on the trigger for `PreCompact` / `PostCompact`, and are
**ignored** for `UserPromptSubmit`, `Stop` and `Interrupt`.

## 2. The trusted-hash gate — the part with no Claude Code equivalent

**A hook does not run until it has been reviewed and trusted, and Codex records that trust against
the hook's hash.** Change the file and the hook is marked *modified* and **stops running** until
it is reviewed again. The states are `managed`, `trusted`, `untrusted`, `modified`.

Inspect, review and trust with the **`/hooks`** command inside Codex. `--dangerously-bypass-hook-trust`
runs enabled-but-untrusted hooks for one invocation.

This is a genuine safety property: nothing can drop a hook file onto the box and have it execute.
It is also **the way a Wolfpack hook will silently stop working**, and the failure mode is worth
stating plainly:

> `git pull` in `wp-codex-sop` or `wp-codex-init` changes a hook script's bytes. Every hook whose
> script changed is now *modified*, and therefore **not running**. Nothing errors. The session
> simply has no guardrails, and looks exactly like a session that has them.

So: **re-trust after every pull that touches `hooks/`.** And `--dangerously-bypass-hook-trust`
belongs in a deliberate experiment, never in a script or an alias — an automation carrying that
flag has turned the trust gate off permanently while still appearing to have one.

The hash is over the hook *definition*, and the definitions here name a script by path. A change
to the `hooks.json` entry is therefore caught; a change to the *script the entry points at* **is
not** — measured 2026-09-11 (§4): a script whose bytes had just been changed was still invoked.
So the trust prompt is a tripwire for the entry and nothing more; a pulled script change runs
unreviewed. Re-trust on every pull that touches `hooks/` regardless, and treat the `/hooks` review
as the moment to read what changed.

## 3. What could not be measured, and why

Everything in §1 and §2 comes from the published contract, the binary's own schemas, or the CLI.
Three things need a hook that actually runs, and **no hook had been enabled** when this section was
written — that is Stop 7a, Ry's call, one at a time with a sign-off per hook. (§4 records what
happened once they were: every one was invoked and none ran, and item 3 below is now answered.)

1. **Which `tool_input` shape arrives** for a shell call (see the warning at the top).
2. **Whether a hook process inherits `shell_environment_policy`.** It decides whether
   `codex-gate-github-identity.sh` can see the `GH_CONFIG_DIR` the review profile sets. The
   adapter does not depend on it: it falls back to the run folder the SOP always launches the
   reviewer in, and `--role reviewer` states the answer outright if both inferences ever fail.
3. **Whether re-trust is required after a script's bytes change** (as opposed to the entry's).

A `-c 'hooks.…=…'` injection was attempted to measure (1) without installing anything: the hooks
loaded from the session-flags layer never fired, which is consistent with the trust gate refusing
an untrusted definition. The only way past it is `--dangerously-bypass-hook-trust`, which is not a
thing to reach for to satisfy curiosity.

**Each of the three is written into the sign-off for the hook it affects** (`README.md` → *What to
check at Stop 7a*), so the first real session with a hook enabled answers them as a side effect of
turning it on.

## 4. Measured 2026-09-11 — enabled, invoked, and failing before the script starts (#32)

All six stanzas of `hooks.json.example` were installed in `~/.codex/hooks.json` and trusted on
MENTAT and AKASHA, and every one reported `Failed` on every event, under `-p write`, `-p research`
and `-p review` alike (#32). §3 above is therefore stale in one respect: hooks **were** enabled,
and they **do** run under `codex exec` — the trust gate admits them. What they never did was
start the script. Measured on MENTAT, `codex-cli 0.153.4`, pwsh 7.6.6:

| Measurement | Result |
|---|---|
| A probe prepended to `codex-session-freshness.sh` that appends its cwd, environment and stdin to a file, then one `codex exec` | **The file was never written.** Codex printed `hook: SessionStart` and `hook: SessionStart Failed`; the script never executed |
| The same, with Git's `bin` prepended to `PATH` for that one process | Still never written — so the launcher is not a shell resolved from `PATH` (`bash -lc …`) |
| `codex debug app-server send-message-v2 "Reply OK"` — the app-server protocol prints every `hook/completed` notification in full, which `codex exec --json` does not | `entries: [{ kind: Error, text: "hook exited with code 1" }]`, `duration_ms` 268–285 for every hook. **This is the only place the failure is visible**; `RUST_LOG=trace` shows `hook/started` / `hook/completed` and nothing else, the rollout records nothing, and `codex exec --json` carries no hook events |
| The literal `commandWindows` string run three ways | `cmd.exe /c "<string>"` → runs the script, exit 0 (436 ms). `pwsh -NoProfile -NonInteractive -Command "<string>"` → **`ParserError`, exit 1** (295 ms) — a line that *begins* with a quoted path is a string expression, not a call. The Unix `command` under `cmd /c` → *path not found*, exit 1 (19 ms) |

Exit 1 in ~285 ms, script never started, cmd would have run it, a PATH shell would have run it once
bash was on PATH, and the parse error reproduces the code and the timing to within a few
milliseconds: **Codex launches `commandWindows` through PowerShell**, and a string of the form
`"C:/Program Files/Git/bin/bash.exe" "…"` is a parse error there. Every hypothesis the issue
listed — trust state, interpreter path, non-zero exit, malformed stdout, the adapters — was ruled
out correctly; the one it did not list was the shell reading the line.

**The fix is the call operator.** `hooks.json.example` now writes every `commandWindows` as
`& 'C:/Program Files/Git/bin/bash.exe' 'C:/wp/wp-codex-sop/hooks/<adapter>.sh'`, which is what
that string has to look like to be a *call* in PowerShell (single quotes, so nothing in the JSON
needs escaping). `hooks/tests/run-dry-tests.sh` now runs every `commandWindows` from the example
through `pwsh -NoProfile -NonInteractive -Command` with an empty event on stdin and requires exit 0
— the class of defect this was, caught before install rather than after.

**What this settles, and what it does not.**

- **Re-trust is not required for a script's bytes** (§2's open question): the probe changed the
  script's content and the hook was still invoked. The hash covers the `hooks.json` entry, and
  only the entry. Changing `commandWindows` — which the fix does — *is* an entry change, so the
  corrected stanzas must be re-trusted via `/hooks`, one at a time, by the Admin.
- **Which `tool_input` shape arrives** is still unmeasured: it needs a hook that runs, and no
  hook had run yet when this was written. It stays on the Stop 7a checklist, and the first live
  refusal after re-trust answers it.
- **Why exit 1 read as nothing:** Codex reports a hook's stderr only for exit 2 (a refusal). Exit
  1 is a *non-blocking* error — the tool call proceeds, and the one-line `Failed` is all the CLI
  prints. A stanza that cannot even be parsed therefore looks, from inside a session, exactly like
  a hook that ran and disagreed with nothing. That is the failure shape wp-codex-init `docs/08 §5`
  names, delivered by the launcher rather than by the script.

## 5. Measured 2026-09-16 — invoked, started, and refusing as a non-blocking error (#32)

With the §4 stanzas installed and re-trusted on MENTAT (`codex-cli 0.153.4`), `SessionStart`
completed for the first time. The live refusal did **not** hold: `codex exec` asked to run
`git commit --allow-empty -m probe` on `develop` printed `hook: PreToolUse Failed` and
`hook: PreToolUse Completed`, then ran the command, which the sandbox stopped
(`.git/index.lock`, permission denied). `hook: Stop Failed` followed.

| Measurement | Result |
|---|---|
| The installed guard stanza, fed a commit-on-`develop` event under `pwsh -NoProfile -NonInteractive -Command` | the adapter printed the correct refusal on stderr, and the **process exited 1** |
| `& 'C:/Program Files/Git/bin/bash.exe' -c 'exit 2'` under `pwsh -Command` | **1**. With `; exit $LASTEXITCODE` appended: **2**, under both pwsh 7 and Windows PowerShell 5.1 |
| `codex-attribution-lint.sh` against the probe session's real rollout | **380** "Notion comment without [codex]" findings, and a refusal, for a session that posted nothing: the Notion branch matched any line containing *notion* and *comment*, and the injected skills / `AGENTS.md` `message` items contain both |
| The same lint over all 65 rollouts on MENTAT | **32 refused**: read-only `gh api …/reviews` and `…/comments` calls counted as posts, and one PowerShell `-f` format operator read as a `gh` field flag. After the fix: **0** |

**`-Command` returns `$?`, not the native exit code.** A gate's exit 2 therefore reached Codex as
exit 1, which §4 already established is non-blocking: every refusal from every gate printed
`Failed` and let the tool call through. Every stanza now ends `; exit $LASTEXITCODE`, and the dry
suite requires the guard stanza's refusal to come back as exactly 2.

**The lint's false positives were hidden by the same defect.** An exit 2 that arrived as 1 could
not block, so a lint that refused almost every session looked merely noisy. Fixing the exit code
alone would have made it block every stop, so both land together. A Notion comment is now a
tool-call record (`"type":"McpToolCall"`, measured; `custom_tool_call` for code mode) that names a
create-comment tool, with the call's `result` excluded. A `gh api` call is a post only when it
writes.

**`tool_input` shape:** still not captured verbatim. The guard refused, and it refuses only a
command it can unwrap, so the command arrived as a plain string or an argv array, not as
code-mode JavaScript. Because the CLI *displays* the call as `"…\pwsh.exe" -Command '…'`, the
normaliser now also unwraps that form (a quoted interpreter path, then one single-quoted
argument), which the guard would otherwise have allowed.
