# hooks/ — the Codex adapters

**Nothing here is enabled.** These scripts are inert until an entry in `~/.codex/hooks.json` names
them *and* that hook is trusted. Turning them on is Ry's, **one hook at a time, with a sign-off
per hook** — a guardrail nobody agreed to is a guardrail that gets ripped out at the first false
refusal.

- The **contract** — events, payload, exit codes, where a hook is declared, and the trusted-hash
  gate — is [`codex-hook-contract.md`](codex-hook-contract.md), all of it measured against
  `codex-cli 0.152.1`.
- The **rules these hooks enforce**, the shared event vocabulary, and why the attribution lint is
  Codex-only are [`wp-codex-init` → `docs/08`](https://github.com/wolfpackdata/wp-codex-init-public/blob/develop/docs/08-hooks-and-event-vocabulary.md).
- The **decisions** live in `wp-codex-init` → `hooks/`. Nothing in this directory decides
  anything, and that is the design, not an accident of how far it got.

## Layout

| Path | Event | |
|---|---|---|
| `codex-guard-branch.sh` | `PreToolUse` | normalise, then run the neutral branch guard |
| `codex-gate-notion-identity.sh` | `PreToolUse` | pass through to the neutral Notion identity gate |
| `codex-gate-github-identity.sh` | `PreToolUse` | decide the C-15.4 **role**, then run the neutral GitHub identity gate |
| `codex-session-preflight.sh` | `SessionStart` | run the neutral preflight and wrap its output as `additionalContext` — it prints prose, and Codex parses hook stdout as JSON |
| `codex-session-freshness.sh` | `SessionStart` | is `~/.codex/AGENTS.md` still the repo's? are the skills linked? Never refuses |
| `codex-attribution-lint.sh` | `Stop` | did every GitHub post and Notion comment this session made carry `[codex]`? |
| `lib/codex-hook-lib.sh` | — | the normaliser, and the only Codex-specific logic in the repo |
| `hooks.json.example` | — | the stanzas to copy into `~/.codex/hooks.json`, one at a time |
| `tests/run-dry-tests.sh` | — | every adapter against fixture stdin; installs nothing |

## How thin is thin

Four of the six adapters are three lines of work:

```bash
GUARD="$(wp_codex_require_neutral guard-branch.sh)" || exit "${WP_HOOK_DENY_EXIT:-2}"
wp_codex_read_input
wp_codex_run_neutral "$GUARD" "$(wp_codex_shell_event)"
```

`wp_codex_run_neutral` tells the neutral script one thing it cannot infer: `WP_HOOK_HOST=codex`,
set per call and never exported. The gates' *decisions* are host-neutral; the Notion gate's
wrong-identity *message* is not — it names the command that re-binds the connector to Main, and
on this host that is `codex mcp logout notion` + `codex mcp login notion`, not the Claude CLI's
(#35 / PR33-004; the wording lives in wp-codex-init, #68). Nothing is translated: the event and
the stderr still pass through verbatim.

Two are not, and both earn it:

- **`lib/codex-hook-lib.sh`** normalises the event. Whether a shell call reaches a hook as
  `tool_name: "Bash"` with `tool_input.command` (the published contract) or as `tool_name: "exec"`
  with JavaScript calling `tools.exec_command` (what a rollout shows the *model* sending) is
  **unverified** — Codex normalises between those layers and no hook has been enabled to watch it
  happen. The library handles both and claims neither. Guessing wrong here does not produce an
  error; it produces a guard that reads *"no `command` key → nothing to check → allow"* and
  silently enforces nothing.
- **`codex-gate-github-identity.sh`** decides which end of ruling C-15.4 the session is on, because
  no hook payload carries the profile name. See below.

## The one inference: which role a session is in

Ruling C-15.4 has two ends — under `-p review` the login must **be** `main-wolfpack`, under every
other profile it must **not**. Both ends are one script (`WP_HOOK_GH_ROLE` in the neutral gate);
this adapter only says which end. It asks four things, in order:

1. `WP_HOOK_GH_ROLE` already set — an explicit answer wins.
2. `--role implementer|reviewer` from the `hooks.json` entry.
3. `GH_CONFIG_DIR` visible to the hook and pointing at the reviewer's directory. The review
   profile sets that variable for the commands Codex runs; **whether a hook inherits
   `shell_environment_policy` is unverified**, so this signal either is exact or never fires.
4. The working directory is inside `.code-review-runs/`. Not a guess about names: the SOP
   *requires* the reviewer to be launched with `-C "<run folder>"`, and that folder is its only
   writable location.

Falling through gives `implementer`, which is the common case and the safe one. Getting it wrong
that way is a false refusal on a review run — visible and recoverable. Getting it wrong the other
way is a review silently posted under the wrong account, which is not.

## Fail closed, except once

The identity gates and the branch guard **refuse when they cannot tell**, including when the
neutral scripts cannot be found at all. The attribution lint **does not**: it runs at `Stop`,
where refusing means the session cannot finish, and the mistake it catches — a missing `[codex]`
marker — is repairable by editing the comment. An unreadable transcript makes it say so and exit
0. The difference is deliberate: a gate protects something unrepairable (`Created by` cannot be
edited; a review posted as the wrong account cannot be un-posted), a lint does not.

## Dry test

```bash
bash hooks/tests/run-dry-tests.sh    # 88 cases, ~25s, exits non-zero if any fail
```

Self-contained: a temporary state dir, throwaway git repositories, a synthetic transcript, and
`GH_CONFIG_DIR` set **per command with `env`** — never exported. Three cases are live and ask the
real `gh` who you are, once as the human and once through the reviewer's config directory, which
is what shows the C-15.4 gate refusing in **both** directions rather than only the one it was
written facing.

Two things it checks that an exit-code suite would not, both because a hook can *succeed* wrongly:

- **stdout is asserted**, not only the exit code. Codex parses it as JSON, so a hook that exits 0
  and prints a good sentence is recorded as a failed run on every turn. The JSON check is awk, not
  `python -c json.load` — a suite that claims to need nothing installed must not need a runtime
  the code under test does not (and Python is absent from a stock Git Bash, as `jq` is).
- **Every role-sensitive case names what must be absent** (`env -u GH_CONFIG_DIR`). The role is
  inferred; run the suite under `-p review`, where the profile sets that variable, and without it
  each implementer case quietly becomes a reviewer case and inverts.

It needs the neutral scripts. Point at them explicitly if the clone is not beside this one:

```bash
WP_HOOK_NEUTRAL_ROOT=/path/to/wp-codex-init/hooks bash hooks/tests/run-dry-tests.sh
```

**What it proves:** each adapter normalises correctly, each gate refuses the wrong cases and
passes the right ones, and — since #32 — every `commandWindows` in `hooks.json.example` launches
under PowerShell, which is how Codex runs it. **What it does not prove:** that Codex invokes them
as configured. That is only knowable after the install — which is the next section, and Ry's.

**Why the launch test exists (#32).** Every installed hook reported `Failed` on both boxes while
this suite passed, because Codex hands `commandWindows` to **PowerShell**, and a line that begins
with a quoted path — `"C:/Program Files/Git/bin/bash.exe" "…"` — is a string expression there,
not a call: `ParserError`, exit 1, the script never starts. The stanzas are now written with the
call operator, `& 'C:/Program Files/Git/bin/bash.exe' '…'`, and each ends `; exit $LASTEXITCODE`:
`pwsh -Command` exits 0 or 1 from `$?`, so without it a refusal (exit 2) reaches Codex as exit 1 — a
non-blocking error — and the tool call runs anyway. The suite requires the guard stanza's refusal to
come back as exactly 2. Measurements: [`codex-hook-contract.md` §4–5](codex-hook-contract.md).

## Enabling one — Stop 7a

Per hook, in this order. Nothing below is run by this repo.

```bash
# 1. see it refuse, before trusting anything
bash hooks/tests/run-dry-tests.sh

# 2. copy ONE stanza — not the file — into ~/.codex/hooks.json
#    (paths are absolute in hooks.json.example; adjust if your clones are elsewhere)
$EDITOR ~/.codex/hooks.json

# 3. in Codex, review and trust it
/hooks

# 4. start a new session and do the thing the hook is meant to refuse
```

**After every `git pull` that touches `hooks/`, re-run `/hooks` and re-trust.** A changed hook is
marked *modified* and stops running, with no error anywhere — a session with no guardrails looks
exactly like a session with them.

### What to check at Stop 7a

Each of these answers a question that could not be measured without an enabled hook. They are
listed against the hook that answers them, so turning it on settles it as a side effect:

| Enabling | Also confirm |
|---|---|
| `codex-guard-branch.sh` | that a `git commit` on `develop` is actually refused in a live session — which settles **which `tool_input` shape a hook receives**, since the normaliser covers both and only one path will have fired |
| `codex-gate-github-identity.sh` | that a **real review run** is *not* refused. If it is, add `--role reviewer` to that entry and the seam is closed by configuration rather than by inference |
| `codex-attribution-lint.sh` | that a session which posted a Notion comment gets a clean lint — the transcript's MCP-call shape is the one part of the lint no fixture can prove |
| any of them, after a pull | whether re-trust was required. If a script's bytes changing does **not** mark the hook *modified*, say so in `codex-hook-contract.md` §2 — the current text assumes the pessimistic answer |
