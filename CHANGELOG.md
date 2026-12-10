# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) · Versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- **The review contract for Codex's native GitHub review** (#62). `review/code-review-rules.md` is
  the canonical `## Code Review Rules` block: P0, P1 and P2 reported (P2 never blocks), severities as topic 10 defines them,
  a concrete failure scenario per finding, the risk tiers, and no secrets in findings. It is
  applied to this repo's `AGENTS.md` as its last section. `review/README.md` says how to apply
  it, and `review/tests/check-rules-copy.sh` checks that the `AGENTS.md` copy matches. This repo
  owns the block; copies elsewhere are generated, never edited. The Codex cloud environment
  setup script was split out and is not shipped yet (#74).

### Fixed
- **Schema patterns are checked case-sensitively** (#67). `Test-ReviewArtifacts.ps1` evaluated every
  `pattern` with PowerShell's case-insensitive `-notmatch`, so an uppercase sha satisfied
  `^[0-9a-f]{7,40}$`. It now uses `-cnotmatch`, as JSON Schema specifies, and `-SelfTest` gains an
  uppercase-sha fixture that must fail.
- **Reviews can say why a suite didn't run, and run it where it can** (#50). The elevated Windows
  sandbox runs as a separate account that reaches only machine-scope toolchains, so per-user
  Python, `uv`, and Store `pwsh` never resolved and reviews fell back to static checks while their
  manifests said "not installed". `wp-independent-review` now runs suites in `repo-copy/` (never
  the repo's own `.venv`), keeps `uv`'s cache in the run folder, and records *unreachable from the
  sandbox* separately from *not installed*; `wp-research` states that `-p write` is offline. The
  install rule and the envelope probe live in wp-codex-init (wolfpackdata/wp-codex-init-public#80).
- **Review suites can write to `repo-copy/` again** (#52). The sandbox's write SID depends on each
  command's `workdir`. A command run from inside `repo-copy/` got a new SID that `repo-copy/`
  never inherited, so `uv sync` couldn't create `.venv` and no suite ran. `wp-independent-review`
  now keeps every command's `workdir` at the run folder and reaches `repo-copy/` by argument
  (`uv --directory repo-copy`, `git -C repo-copy`).
- **Review suites no longer fail or hang on the host user's temp and home folders** (#54). The
  sandbox account can't use the inherited `TEMP`/`TMP` or `USERPROFILE`. pytest's `tmp_path`
  failed, and a home-folder write probe hung. `wp-independent-review` now points those three at
  folders inside the run folder for suite commands only. It also drops the old claim that
  `%TEMP%` is writable.
- **Review timestamps must name a moment that exists** (#43). The ISO-8601 `pattern` on
  `responded_at`, `re_review_requested_at` and `verified_at` checked digit shape only, so
  `2026-02-30T25:61+99:99` passed `Test-ReviewArtifacts.ps1`. The pattern now bounds month, day,
  hour, minute, second and offset (at most ±14:00), and a new `format: iso8601-instant` makes the
  validator reject calendar days that do not exist (30 February, 29 February in a common year).
  `-SelfTest` gains impossible-timestamp fixtures for all three fields, plus fixtures proving every
  documented form still passes. All 157 timestamps in the existing local run folders still validate.
- **Review timestamps have one year domain, 0001–9999** (#68). The schemas' timestamp `pattern`
  accepted year `0000`, which `Test-ReviewArtifacts.ps1` rejected; the pattern now requires
  0001–9999. The validator also rejected the first and last days of that range at offsets that push
  the UTC instant outside it (`0001-01-01T00:00+14:00`); it now checks the written date and the
  offset separately, so both sides accept exactly the same years. `-SelfTest` gains the boundary
  fixtures.

## [1.0.1] — 2026-09-16

Round report: [`reports/v1.0.1-report.md`](reports/v1.0.1-report.md) — the deep record of this
round (the issue, the PR, the AI-review run, the live-refusal evidence).

**Patch**, sized by the Admin on 2026-09-16 for the one-PR round that closes out #32 (PR #45).
Nothing a consumer of `v1.0.0` must change beyond what that version already required: the
installed `commandWindows` stanzas must be rewritten to the new form and re-trusted, and the
rewrite is the same one-time step v1.0.0 asked for.

### Fixed
- **Hook refusals now block** (#32). `pwsh -Command` exits 0 or 1 from `$?`, not with the native
  exit code, so a gate's refusal (exit 2) reached Codex as exit 1. Codex treats that as a
  non-blocking error: it printed `hook: PreToolUse Failed` and ran the command anyway (measured live
  on MENTAT). Every `commandWindows` in `hooks.json.example` now ends `; exit $LASTEXITCODE`.
  **Installed stanzas must be rewritten and re-trusted.**
- **Attribution lint false positives** (#32). Injected skills / `AGENTS.md` text was read as
  unmarked Notion comments, and read-only `gh api …/reviews` / `…/comments` calls as GitHub posts,
  so the lint would have refused 32 of 65 real sessions once refusals blocked. It now reads only
  tool-call records that name a Notion create-comment tool, and only `gh api` calls that write.
  It also now reads GitHub posts made through code-mode `exec` JavaScript, which it had never
  seen (PR #45, finding PR45-001).
- **The normaliser unwraps the CLI's display form** of a shell call, `"…\pwsh.exe" -Command '…'`,
  and any run of interpreter switches (`-NoProfile -Command`), which the branch guard would
  otherwise have allowed (#32).

## [1.0.0] — 2026-09-13

Round report: [`reports/v1.0.0-report.md`](reports/v1.0.0-report.md) — the deep record
of this round (issues, PRs, AI-review runs, verification evidence).

**Major**, sized by the Admin on 2026-09-12 for the 2026-09-11 fix round (#37, #35, #32). Three
things a consumer of `v0.1.0` must change: `Test-ReviewArtifacts.ps1` now **refuses Windows
PowerShell 5.1** and its response/verdict timestamps must carry an offset (#37); the Codex hook
adapters now expect **`wp-codex-init` v1.0.0** (#35, wp-codex-init #69); and every installed
`commandWindows` stanza written from the old `hooks.json.example` must be **rewritten and
re-trusted** (#32).

### Added
- **The Codex hook adapters — six of them, decided by none of them** (#29). `wp-codex-init` #52
  landed the model-neutral guardrail scripts; this is the Codex binding. `SessionStart`
  preflight and `SessionStart` freshness, `PreToolUse` branch guard, `PreToolUse` Notion identity
  gate, `PreToolUse` **GitHub identity gate** (ruling C-15.4, Codex side), and a `Stop`
  **attribution lint**. Four of the six are three lines: resolve the neutral script, read stdin,
  run it, exit with its verdict.
  **Nothing is enabled** — `hooks.json.example` is a `.example` because a file named `hooks.json`
  inside a checkout can be picked up as a hook source, and the install is Ry's, one hook at a
  time, with a sign-off per hook.
- **`hooks/codex-hook-contract.md` — the contract, measured** (#29), against `codex-cli 0.152.1`
  on AKASHA: the twelve events, the payload fields, `exit 2` + stderr as the refusal (identical
  to Claude Code, because Codex's hook system *implements* Claude Code's contract — its binary
  carries a comment about what "Claude requires"), the four declaration sites, the handler fields,
  and the **trusted-hash gate**. That gate is the part with no Claude Code equivalent and the part
  that will bite: a hook stops running when its definition changes, silently, so **`git pull` in
  this repo can disable every guardrail on the box** and a session without them looks exactly like
  a session with them. Re-trust with `/hooks` after every pull that touches `hooks/`.
  `--dangerously-bypass-hook-trust` is named, and named as something that belongs in an
  experiment and never in a script.
- **The normaliser, `hooks/lib/codex-hook-lib.sh`** (#29) — the only Codex-specific logic here,
  and the only piece that is not thin. Whether a shell call reaches a hook as `tool_name: "Bash"`
  with `tool_input.command` (the published contract) or as `tool_name: "exec"` with JavaScript
  calling `tools.exec_command` (what a rollout shows the *model* sending) is **unverified**, since
  seeing it requires an enabled hook. It handles **both** and claims neither: guessing wrong there
  does not raise an error, it produces a guard that reads *"no `command` key → nothing to check
  → allow"* and enforces nothing. A dry-test case pins that failure down as a fact rather than a
  worry.
- **`hooks/tests/run-dry-tests.sh` — 58 cases** (#29), every adapter driven by fixture stdin in
  **both** candidate payload shapes, plus a live pair that asks the real `gh` who you are as the
  human and as `main-wolfpack` through the reviewer's config directory (set per command with
  `env`, never exported). Task 15's criterion is that both wrong-identity cases refuse and both
  right ones pass; it is demonstrated here rather than asserted. Two things it asserts that an
  exit-code suite would miss, both being ways a hook *succeeds* wrongly: **stdout must be JSON or
  empty**, and **every role-sensitive case names what must be absent** (`env -u GH_CONFIG_DIR`) so
  the suite gives the same answer whichever profile launched it. The JSON check is a small awk
  validator rather than `python -c json.load`: a suite whose claim is that it needs nothing
  installed must not need a runtime the code under test does not, and Python is absent from a
  stock Git Bash exactly as `jq` is. It is a recursive-descent **parser** rather than a delimiter
  counter — the first version accepted `{"systemMessage" "oops"}` and three other payloads Codex
  rejects, which is the same succeeds-wrongly shape as the bug it was written to catch — and it
  carries nine self-tests, because a checker nobody has seen fail is not a checker.
- **Codex parses a hook's stdout as JSON; Claude Code does not** (#29) — written into
  `hooks/codex-hook-contract.md` as the difference that catches a script ported between the two,
  and catches it on the *success* path. A `SessionStart` hook that prints a sentence, which is
  correct for Claude Code, makes Codex report *"hook returned invalid session start JSON output"*
  on every start. Say nothing when there is nothing to say; wrap anything you do say; a refusal is
  unaffected because it goes on stderr. Found by the AI review of PR #30 (PR30-001), and the
  reason `codex-session-preflight.sh` exists at all rather than `hooks.json` naming the neutral
  preflight directly.
- **Two thin skills for Codex's two unwritten roles — `wp-research` and `wp-copywriting`**
  (#27). `codex-home/AGENTS.md` §1 names three standing roles; only the reviewer had a skill, so
  research and copywriting ran on whatever the base model happened to produce.
  - **`wp-research`** carries three rules: every claim marked `[read]` or `[inferred]` with a
    citation and a *reasoned* confidence level; a **"What I could not determine"** section that is
    never empty and never omitted, because silence reads as certainty; and output to a file with
    only a pointer returned, since a research dump is neither searchable nor citable in a
    transcript. It states which profile can actually write — `-p research` is read-only, so the
    file comes from `-p write -C "<out dir>"`, the same `-C` quarantine the review stage uses —
    and forbids committing a report as a side effect.
  - **`wp-copywriting`** puts one rule above every stylistic one: **never invent a fact, a number,
    or a client name**, mark the gap `[NEEDS: …]` instead and name every marker in the reply.
    Voice is sampled from real Wolfpack writing per surface rather than described in adjectives —
    where a sample and the skill disagree, the sample wins — and the four surfaces (Notion prose,
    README, client-facing, GitHub issue) are separated by what each *demands*, each pointing at
    the skill that governs publishing it. Drafting is never publishing.
  - Both are **thin**: Codex-specific procedure plus citations by path, per this repo's
    skills-stay-thin rule. Neither restates the GitHub or Notion SOP.
  - `Link-CodexSkills.ps1` needed no change — it discovers every `skills/*/SKILL.md`. Both were
    linked and a live `codex exec` run listed them by name before the merge; the launch examples
    are given in **PowerShell 5.1 first** (this machine's shell, where `< /dev/null` does not even
    parse) with the Git Bash form beside them.
- **The which-model-owns-what note** in `README.md` → *Which model owns a job* (#27). Codex's
  library is deliberately not a mirror of Claude's: implementing is Claude's; review, research and
  copywriting are Codex's; the three GitHub skills are one-copy junctions shared with Claude; and
  Notion is **shared policy with per-model skills** — one SOP, `wp-notion-write` for Codex and the
  `notion-create-*` skills for Claude, which is a distinction the first draft got wrong. It
  states the two consequences that are easy to lose — **a capability owned by one model gets no
  twin in the other's library** (the absent Claude research and copywriting skills are the design,
  not a gap), and owning a job means handing back the ones you do not own.

### Fixed
- **Every installed Codex hook reported `Failed` — `commandWindows` is a PowerShell line, and a
  quoted path is not a call there** (#32). Codex hands `commandWindows` to PowerShell, where
  `"C:/Program Files/Git/bin/bash.exe" "…"` parses as a string expression: `ParserError`, exit 1,
  the adapter never starts, and the CLI prints only `Failed` — while every adapter passed the dry
  suite, which fed them fixture stdin directly. Every stanza in `hooks/hooks.json.example` is now
  written with the call operator and single quotes (`& 'C:/Program Files/Git/bin/bash.exe' '…'`).
  `hooks/tests/run-dry-tests.sh` launches each stanza through `pwsh` (else `powershell.exe`; a
  Windows host with neither is a failure, not a skip) with an empty event, requires exit 0, and
  asserts the pre-fix form is refused. `hooks/codex-hook-contract.md` gains §4 with the
  measurements (codex-cli 0.153.4): `codex exec` does run trusted hooks, the error surfaces only
  through the app-server notification stream, and a script's bytes are **not** hashed — the
  definition is. **Breaking for an installed hook:** a stanza copied from the old example must be
  rewritten and re-trusted with `/hooks`; a live refusal after that re-trust is still unproven.
- **The Codex Notion identity gate told a blocked user to re-authorise Claude** (#35, release
  review PR33-004). `wp_codex_run_neutral` in `hooks/lib/codex-hook-lib.sh` now sets
  `WP_HOOK_HOST=codex` per call, never exported, and the neutral gate (wp-codex-init #68) names
  `codex mcp logout notion` + `codex mcp login notion` for that host instead of the Claude CLI's
  command. The pass-through property stands — the event and stderr are untouched; the neutral
  script simply knows who is asking. A dry-test case asserts the refusal names the Codex recovery
  and not Claude's. **Requires wp-codex-init v1.0.0** (its #69): against an older neutral script
  that case fails, by design.
- **`Test-ReviewArtifacts.ps1` failed its own example run on pwsh 7** (#37). `ConvertFrom-Json`
  coerced the ISO-8601 `responded_at`, `re_review_requested_at` and `verified_at` to `[datetime]`,
  so they validated as `unknown` rather than `string` — while Windows PowerShell 5.1 passed the
  same pack. Every JSON read now goes through one `Read-JsonDocument` helper using
  `-DateKind String`, and the script carries `#Requires -Version 7.5` so one edition decides the
  verdict (**breaking:** 5.1 now refuses the script outright). The three fields gain an
  ISO-8601-with-offset `pattern` in `claude-review-response.schema.json` and
  `codex-verdicts.schema.json`, because `type: string` alone accepts `"not-a-date"`. `-SelfTest`
  grows to nine cases: the example run validated with `-RequireResponse`, plus two
  malformed-timestamp mutations of it that must exit 1.
- **`Test-ReviewArtifacts.ps1` passed a `findings.json` whose aggregate contradicted its own
  records** (#34, release review PR33-001). A run folder declaring `review_result: "pass"` with
  `severity_counts` all zero **while `findings[]` held a P1** printed `Contract satisfied` and
  exited `0`. The rule existed — `Test-CrossFile` already recomputes `codex-verdicts.json`'s
  `open_p0_p1` — but it lived behind an early return that fires whenever `codex-verdicts.json` is
  absent, which is the normal state of every **first** pass, and the first pass is precisely when
  `severity_counts` and `review_result` are published. `schemas/README.md` calls `severity_counts`
  the field a consumer filters on to decide whether a merge is blocked, so a consumer trusting the
  *validated* aggregate could clear the review stage over an open P1.
  A new **`Test-FindingsAggregate`** now runs on every run folder, before the cross-file block: it
  recomputes P0–P3 from `findings[]`, requires exact equality with `severity_counts`, and requires
  `review_result` to agree with whether anything blocking is under it — in both directions, so a
  `fail` with no P0/P1 is caught as well as a `pass` with one.
- **The validator's property lookup was case-insensitive, so it certified aggregates a JSON
  consumer cannot read** (#34, review of the fix PR, PR36-001). PowerShell resolves
  `$obj.PSObject.Properties['P1']` to a property spelled `p1`, and a hashtable lookup is
  case-insensitive too — so a `findings.json` writing `severity_counts` as `p0`…`p3` satisfied
  `required`, satisfied `additionalProperties: false`, satisfied the new aggregate check, and
  exited `0`, while `jq`, Python, or any other case-sensitive reader asking for
  `severity_counts.P1` got nothing. `Get-NodeProperty` now compares with `-ceq` and the
  `additionalProperties` sweep with `-cnotcontains`. Every membership test in the script routes
  through those two, so `required`, `properties`, and `additionalProperties` all became exact at
  once, for every schema — JSON keys are case-sensitive and the validator now agrees.
- **`Test-ReviewArtifacts.ps1 -SelfTest`** (#34) — six fixtures, including the contradiction above
  and the lowercase-key case, each asserting the exit code it must get. A rule that says a
  malformed pack must **fail** cannot be demonstrated by any real run folder, because a real one is
  not supposed to contain the contradiction; the fixtures are written to a temp folder and removed
  on the way out.
  **Measured backward compatibility, stated exactly:** across the 19 finding-bearing packs
  (`schemas/example-run` plus 18 in `.code-review-runs/`) the new aggregate check reports `[ OK ]`
  on **all 19** — no false positives, and none from the case-sensitivity change either. Sixteen
  pass the **full** validator; three fail on **pre-existing completeness** errors that predate this
  change and are unaffected by it — `…-2214-pr19-10-verdicts` has no `claude-summary.md`, and
  `…-2257-pr21-contracts-rr` / `…-2303-pr21-contracts-rr2` each hold a `codex-verdicts.json` with
  no `claude-review-response.json` beside it.
- **The review skill contradicted itself about where a re-review runs** (#34, release review
  PR33-002). `skills/wp-independent-review/SKILL.md` stated the correct rule — *same run folder,
  no new run id* — and then, in the next paragraph, warned that `wp-github-sop`'s
  `runbooks/ai-review.md` §5a *"still launches a re-review in a new sibling folder"* and directed
  the reviewer to the expensive `re_review_verdicts[]` path instead. That stopped being true when
  `wp-github-sop` #92 aligned §5a on the same folder. A reviewer resolving the contradiction in
  favour of the louder warning would split one review across two evidence packs — the one state
  `Test-ReviewArtifacts.ps1` cannot cross-check. The stale block is gone, and
  `findings.json`'s `re_review_verdicts` is now labelled **legacy** in
  `schemas/findings.schema.json`, `schemas/codex-verdicts.schema.json`, and `schemas/README.md`:
  read it in an old pack, never write it in a new one.
- **`skills/wp-notion-write` copied rule A7 instead of citing it** (#34, release review PR33-003).
  Step 2b reproduced A7's workspace-wide trigger, its comment cadence, its rationale, and its
  Wolfpack Tasks exception in full — the thing this repo's `CLAUDE.md` and `AGENTS.md` both call a
  bug, because the copy rots and, being nearer the work, wins over the good one. It now states the
  rule and its one exception in a sentence, keeps the genuinely Codex-specific ` [codex]` suffix
  and its examples, and routes the detail to `wp-notion-team/docs/notion-sop/comments.md`.
- **`hooks/README.md` claimed `TurnStart` / `TurnEnd` were Codex hook events** (#29). They are not
  — they are *session* events whose names happen to appear in the binary, which is the ordinary
  failure of measuring by grep. The page now says where every claim came from and what standing
  that source has.

## [0.1.0] — 2026-09-03

Round report: [`reports/v0.1.0-report.md`](reports/v0.1.0-report.md) — the deep record
of this round (issues, PRs, AI-review runs, verification evidence).

### Added
- **`wp-independent-review` learns a re-review pass — verification, not review** (#11, refs #7).
  The skill defined one shape of run: a full review of a PR's diff. After the implementer wrote
  `claude-review-response.json` there was no defined next step, so checking the fixes meant a fresh
  full review — new run folder, whole diff re-swept, full setup cost — and an unconstrained second
  look tends to hunt for findings in code the first pass already cleared, which turns one round
  into many. Codex usage is the binding constraint, so the pass that verifies a fix has to cost a
  fraction of the pass that found it.
  - **Five constraints, and the section is worthless without all five:** *delta scope* (only the
    commits between the SHA pinned in `manifest.md` and the current head, each P0/P1 `fixed`
    disposition checked against that finding's original failure scenario); *P0/P1 only* — with the
    consequence stated, that **a first pass whose worst finding was a P2 needs no re-review at
    all**, because it already ended in `APPROVE`; *no re-sweep* (a new finding is legal only in the
    fix commits' own changed lines, and names the commit that introduced it); *same run folder, no
    new run id* (append `codex-verdicts.json` per #10's schema, never a second `findings.json`);
    and a *one-round cap* — a still-disputed disposition goes to the **Admin**, not to another
    model cycle.
  - The launch-commands section gains the re-review invocation: same `review` profile, same
    quarantine, stdin closed, `-C` into the **existing** run folder.
  - The pass ends the way a first pass ends — `Test-ReviewArtifacts.ps1` before finishing,
    `review_id` and `verdict` appended to `manifest.md`, and a verdict submitted on the same single
    question — so `APPROVE` here is what takes `needs-ai-review` off.
  - **First-pass behaviour is unchanged.** A run folder with no `claude-review-response.json` in it
    has nothing to verify, and the workspace tree now says the verdicts file is absent from a first
    pass and that this is normal.
  - **The folder rule yields to the GitHub SOP** (review PR22-001, two rounds). The first attempt
    had the skill cite `codex-verdicts.schema.json` and follow it over `wp-github-sop`'s
    `runbooks/ai-review.md` §5a. The reviewer showed that this relocates the conflict rather than
    removing it: topic 10 reserves *where the files live* — "this SOP names the files, says who
    writes and reads each, **and fixes where they live**; that project defines their fields" — and
    §5a's launch roots the reviewer's writable sandbox in a **new** folder, so a write to the prior
    sibling fails rather than asks. A reviewer obeying both documents had to violate one or stop.
    The skill now says only what it may say: the verdicts file belongs with the review it verifies
    and is what a re-review writes, but **where the run folder is put is the launcher's, and the
    SOP's**. Launched into a new folder, the reviewer takes the expensive path the same schema
    already names — this run's own `findings.json` carrying `re_review_verdicts[]` — with every
    other constraint unchanged. Nothing in this repo overrides the GitHub SOP, which is what
    `CLAUDE.md` already required. Aligning §5a — and `wp-github-sop`'s own `codex-review-response`
    skill §4, which carries the same new-folder shape — with the cheap same-folder path is
    `wp-github-sop`'s to do; it is stated as a discrepancy in the PR, not resolved here.
- **`codex-verdicts.json` — the handoff contract now covers the step *after* the fix** (#10).
  The contract stopped at the implementer's dispositions, so the reviewer checking whether a
  `fixed` actually fixed anything had no artifact: it produced either a free-form report nothing
  could validate, or a whole second run folder with a fresh `findings.json` — a full review's
  setup, and an invitation to re-sweep the diff. Codex usage is a binding constraint, so the
  record of a verification pass has to be as cheap as the pass.
  - `codex-verdicts.schema.json` — same run folder, same run id. One record per finding verified:
    the finding id, the disposition being checked, a verdict (`confirmed-fixed` / `not-fixed` /
    `partially-fixed`), the delta range examined, executed-vs-static, a rationale, and an optional
    `new_finding` block legal only for a defect the fix commits themselves introduced.
  - **The scope rule is encoded, not described:** `severity` is an enum of exactly `P0` and `P1`.
    A P2 or P3 is accepted or scheduled in writing without a model cycle, so a verdict on one is
    the cost this artifact exists to avoid.
  - Three shapes chosen against the obvious one, each for a stated reason: the **delta range sits
    on the record, not the file** (a fix pushed in two rounds moves the head between verdicts, and
    the earlier ones must show the older head rather than borrow the newer); there is **no
    `not-reached` verdict** (the validator requires one for every `fixed` P0/P1, so an unexamined
    finding is a failure rather than a value someone has to notice); and **`new_finding` requires
    `introduced_by`**, which is what keeps "only defects the fix caused" checkable instead of
    merely stated.
  - `Test-ReviewArtifacts.ps1` validates it **when present** — absence is the normal state of a
    run folder, and a first-pass review stays valid — plus the cross-file rules no single-file
    schema can state: every verdict names a real finding, at the severity `findings.json` gives
    it, against the disposition `claude-review-response.json` actually recorded; every `fixed`
    P0/P1 has a verdict; no verdict names a P2/P3; no duplicate verdicts; no `new_finding` id
    colliding with a real one; no disposition answering a finding nobody raised; **both** other
    files' `run_id` and `reviewed_sha` agreeing with the canonical `findings.json`; and
    `open_p0_p1` equalling the number of verdicts that are not `confirmed-fixed`.
  - **Severity for the completeness rule is read from `findings.json`, never from the
    disposition's copy of it** — otherwise a response that downrates a P1 to P2 excuses itself
    from the one check that makes a blocking fix verifiable. A copy that disagrees is reported
    in its own right.
  - `claude-review-response.json` gains optional **`re_review_requested_at`** (task 15, C-15.1).
    GitHub clears a review request the moment a review is submitted, so afterwards nothing on the
    PR distinguishes *"the reviewer never came back"* from *"nobody called the reviewer"*.
  - `schemas/example-run/` gains a valid verdicts file cross-referencing the existing example
    findings, and the contract's `schema_version` goes to **1.2** — a minor bump: nothing a valid
    1.1 run folder held becomes invalid.
- **`schemas/` — the Codex/Claude handoff contract now has a schema, and a script that runs it**
  (#6). `findings.json` and `claude-review-response.json` were named in three places and defined
  in none; the GitHub SOP's topic 10 explicitly defers their fields here. Seven real runs had
  therefore converged by hand and *not quite* agreed: `severity_counts` appeared as `P0..P3`, as
  `open_P0..open_P3`, and once as `original_P0/unresolved_P0/new_findings`, and one re-review put
  verdicts in `findings[]` with no title, severity, or failure scenario. Nothing broke, because a
  human read all seven — the failure this shape invites is the quiet one, where a responder
  filters `severity_counts.P1 > 0`, matches nothing, and reports a clean round over an open P1.
  - `findings.schema.json`, `claude-review-response.schema.json` — JSON Schema, drafted against
    what the runs actually produced.
  - `scripts/Test-ReviewArtifacts.ps1` — reads those schema files rather than restating their
    rules, because two copies of one contract drift and the copy nearer the work wins. It
    implements the subset they use, and names the offending field with a JSON pointer.
  - `schemas/example-run/` — a complete, valid worked example, which doubles as the validator's
    happy-path test. A validator that has only ever seen invalid input is as untested as one that
    has only ever seen valid input.
  - Two field renames against the seven historical runs (`reviewed_version` holding a sha becomes
    `reviewed_sha`; a disposition's `note` becomes `reason`). The validator detects both and
    prints the migration instead of a bare "missing required field", so nobody hunts for data
    that is present under an older name.

  The required/optional line is drawn by one question — *can a reader act on the record without
  this field?* A finding with no failure scenario is an opinion; a disposition with no reason is
  not a disposition; a `fixed` naming no commit cannot be checked; and `not_covered` is required
  and non-empty, because an unstated gap reads as a clean bill of health.
- `codex-home/AGENTS.md` — the global Codex contract: roles, hard stops, the Notion Main
  identity preflight, the `[codex]` attribution suffix, GitHub flow, and the Codex/Claude
  file-based handoff contract.
- `skills/wp-notion-write`, `skills/wp-independent-review`, `skills/wp-github-flow` — the
  first three Codex skills, thin by design and citing the canonical SOPs rather than copying
  them.
- `scripts/Sync-CodexAgents.ps1` — publishes the global contract with a hard size gate at
  `project_doc_max_bytes` (32,768) and a `-Check` drift mode.
- `scripts/Link-CodexSkills.ps1` — junctions `skills/*` into `~/.codex/skills`, idempotent,
  never clobbering a real directory.

### Changed
- **`AGENTS.md` now states the `~/.codex/AGENTS.md` precedence rule** (#20). The template
  preamble that names `~/.codex/AGENTS.md` as the global contract and settles which file wins
  was dropped when this repo kept its own “you are editing your own contract” preamble, so the
  contract was silent on precedence — and the one nearby sentence that touched it, the trailing
  pointer to `codex-home/AGENTS.md` §2, reads the other way. The rule is now stated in this
  repo’s own terms: the global contract is published from this repo’s `codex-home/AGENTS.md`;
  where the two disagree, this file wins; where this file is silent, the global contract still
  binds.
- **`AGENTS.md` / `CLAUDE.md` brought up to the current `new-repo-bootstrap` template** (#20).
  The `Canonical repository`, `GitHub workflow`, and `Notion workspace` sections now match the
  template verbatim, so both files carry the `main-wolfpack` AI-review identity line ("under
  `-p review` Codex is the AI Reviewer; in every other profile it acts under the human's
  identity as an AI Implementer") that the templates gained after these files were written.
  `AGENTS.md` gains a `Notion workspace` section it never had, and a `What this repo is`
  section identical, word for word, to `CLAUDE.md`'s — the two were meant to describe the same
  repo but only one of them said so. The "you are editing your own contract" preamble is
  reworded off a name and onto a role (**the Admin**), matching how the rest of the SOP refers
  to people.
- **`wp-independent-review/SKILL.md` pays for the new section by deleting what had gone stale or
  was said twice** (#11). It stood at 249 lines against a ~250 budget, so the re-review section had
  to be funded rather than appended.
  - The *"while the rollout is staged, this section wins"* paragraph is **gone, because the
    rollout finished**. It named four contracts still saying "one GitHub account per human and no
    machine user" — `codex-home/AGENTS.md §4.1` (#18), `skills/wp-github-flow/SKILL.md` (#16),
    `schemas/findings.schema.json` (#10), and `wp-github-sop`'s topics 09/10 and runbooks. All four
    now name `main-wolfpack`; `grep` over each returns nothing. One line survives, because the
    *principle* outlives the list: a contract that has not caught up is never a licence to post
    under a human's login.
  - The `review.json` body shape, the summary body's required ordering, and the inline-comments
    caveat move to `references/github-reporting.md` § *Submitting the review* — mechanics, in the
    file the skill already sends readers to for mechanics. The rules that decide something stay in
    `SKILL.md`: `commit_id` is not optional, and the three identity fields go in `manifest.md`.
  - Four passages that restated something already stated once — topic 10's *review passed* vs
    verdict argument, the permission ceiling, the doubled-provenance rationale (in
    `references/github-reporting.md` § *Attribution*), and the `repo-copy/` explanation (in
    `references/workspace.md`) — are compressed to their load-bearing sentence and a pointer. The
    label subsection likewise stops explaining the re-review now that a section owns it.
  - **Net: 249 lines in, 249 lines out** — a whole pass documented for no growth at all.
- **`manifest.md`'s identity block becomes one row per pass** (review PR22-002). A re-review shares
  the run folder, so a folder can hold two submissions — and the old template defined a single
  `review_id` / `verdict` pair. Appending a second pair produced two identically named fields with
  no ordering: a reader taking the first reports a blocked stage over an `APPROVE`, one taking the
  last reports the reverse. `references/workspace.md` now carries a **Pass / review_id / verdict**
  table, **the last row is the stage's verdict**, and a run with no re-review has one row.
  `schemas/README.md` says the same in one clause, so the two do not drift.
- **`findings.schema.json`'s `reviewer` field stops asserting there is no machine user** (#10).
  Its description was written against the 2026-08-31 settlement and still said "There is one
  GitHub account per human and no machine user, so the authenticated account cannot carry this" —
  which the Admin's ruling of 2026-09-02 reversed. It now names `main-wolfpack` and states the
  doubling the ruling actually established: the **account** says who posted, this field and the
  `[codex]` prefix say **which agent wrote**, and the run's authenticated login is recorded
  separately as `manifest.md`'s `reviewer_login`. `re_review_verdicts` also gains a pointer to
  `codex-verdicts.json` and the mapping between the two vocabularies, so the expensive path and
  the cheap one cannot be mistaken for duplicates of each other.
- **`codex-home/AGENTS.md` §4 (GitHub) rebuilt on the §3 pattern — a contract section instead of a
  bullet list** (#17). §3 (Notion) has had the shape since 2026-08-28: identity preflight,
  provenance marker, live link + local mirror + section pointers, then a compressed fail-safe list.
  §4 had only the last of those, written before the SOP had roles at all — four bare "Ryan"s, no
  identity check of any kind, and no AI-review stage, while topics 09/10 now define exactly what
  Codex is on GitHub. A contract that cannot say which account it should be under which profile
  cannot notice the one failure that matters most here, because posting under the wrong login
  looks like success.
  - **4.1 Identity preflight.** `gh api user --jq .login` before the first `gh` call that writes.
    Under `-p review` the answer must be **`main-wolfpack`**; under `write` / `research` it must be
    the human's — **`ryan-wolfpack`** on this box. **A mismatch is a hard stop in both
    directions**, which is the half that is easy to miss: a review profile answering a human login
    would file `[codex]` reviews under a person, and a `write` profile answering `main-wolfpack` is
    an implementer holding the reviewer's credential. `GH_CONFIG_DIR` is the per-process fix; the
    standing ban on `GH_TOKEN` / `GITHUB_TOKEN` is restated where it is needed.
  - **4.2 Provenance is content, always.** The `[codex]` prefix on every comment, review body, and
    inline comment; `produced by Codex · run <run-id> · reviewed <sha>` on the one summary comment;
    `[Codex Review]` and `codex-review` reserved to a review run. The account arriving did not
    retire the prefix — the account names the credential, the text names the agent.
  - **4.3 Pointers, not copies**, to the live SOP and the five mirror documents a Codex session
    actually opens — then **ten** fail-safe bullets, including the two the 2026-09-02 ruling added:
    exactly one PR-review verdict per review (`APPROVE` only with no open P0/P1, and the label
    comes off only then), and **never merge, never push** — the reviewer's account holds triage.
  - **Role vocabulary.** Hard stop 5 and all of §4 now name Admin / Maintainer / Contributor /
    Requester / Reporter; `grep -n "Ryan closes" codex-home/AGENTS.md` is empty. §6 states this
    machine's logins: `ryan-wolfpack` for the human, `main-wolfpack` for the review profile.
  - Verified the way `docs/04` verified §3 — a **cold `codex exec` recitation** with no repository
    read and no `gh` call, transcript in the PR. Size after the rewrite: **14,883 bytes**, against
    the 32,768-byte truncation gate `Sync-CodexAgents.ps1` enforces.
- **`skills/wp-github-flow`** no longer opens its identity section with "There is no machine user,
  and there will not be one" (#17, carried from the Phase 1 sweep as D-214). That was the settled
  position from 2026-08-31 until the org migration; it is now the account `main-wolfpack`, held
  only by the `review` profile, with the `[codex]` prefix unchanged.
- **`wp-independent-review` — the reviewer has an account of its own, and its review now carries a
  verdict** (#7, `Refs #7`). The Admin ruled on 2026-09-02 that the AI Reviewer is the GitHub
  account **`main-wolfpack`** (org member, team `ai-reviewers`, permission **triage**), reversing
  the 2026-08-31 "no machine user" settlement the skill was written against. Three things follow,
  and none of them were in the skill:
  - **An identity preflight.** `gh api user --jq .login` must print `main-wolfpack` **before the
    first write of any kind** — a file in the run folder included. Anything else records the login
    it actually got in `manifest.md` and stops the run there, because a review posted under an
    implementer's account is not an independent review and unwinding one costs more than never
    posting it.
  - **A precedence rule for the staged interval.** The ruling reaches the surrounding contracts
    one PR at a time, so `codex-home/AGENTS.md §4.1`, `wp-github-flow`, the `reviewer` field's
    description in `schemas/findings.schema.json`, and `wp-github-sop`'s topics 09/10 still say
    "no machine user" while this skill says `main-wolfpack`. The skill now states that its
    identity section wins for the review stage, and that a contract which has not caught up is
    never a licence to post under a human's login — otherwise a reviewer launched during the gap
    loads two contradictory instructions and either answer looks compliant.
  - **A verdict, submitted by the reviewer itself.** One formal PR review through
    `POST /repos/{owner}/{repo}/pulls/{n}/reviews` — `--input` a JSON file carrying `commit_id`,
    the inline `comments[]`, and the `[codex]` summary — with `event` **`APPROVE`** (no open
    P0/P1) or **`REQUEST_CHANGES`** (one remains). Those are the only two values: a `COMMENT`
    review tells the merge gate nothing, which is exactly what every review before this one did.
    A P2 or P3 never holds the verdict — topic 10's "every P2 filed or accepted in writing" is
    the *merge* condition, not a precondition of the reviewer's event.
    `commit_id` is required rather than optional so a push landing mid-review cannot silently
    re-attribute findings to code the reviewer never read.
  - **The label comes off only on `APPROVE`**, removed by the reviewer. After `REQUEST_CHANGES` it
    stays on and the implementer re-requests `main-wolfpack` — GitHub clears a review request the
    moment a review is submitted — so the scoped re-review ends in a verdict too. The Admin's
    written override in the PR is the only other way the label moves.

  Consequently **§Attribution is rewritten**: the flat "There is no machine user" is gone, and the
  provenance is doubled on purpose — the *account* says who posted, the `[codex]` prefix and the
  `produced by Codex · run <run-id>` line say which agent wrote. Both stay mandatory; an account
  names a credential, and what a reader wants is the agent. `manifest.md` gains `reviewer_login`,
  `review_id` and `verdict` (Multi-Model task 15, C-15.1) so the evidence pack alone answers who
  reviewed, what they concluded, and which GitHub object carries it. `repo-copy/` is described as
  the ephemeral working area it is — never retained, never in the evidence pack (topic 08) —
  instead of being drawn in the run-folder tree as though it were an artifact. Same rewrite in
  `references/github-reporting.md` and `references/workspace.md`.
- **`codex-home/AGENTS.md` §4.1 — the `[codex]` prefix on GitHub** (#7). There is one GitHub
  account per human and no machine user (`wp-codex-init` #23), so GitHub cannot show which agent
  wrote a comment and the text has to. Prefix on GitHub, where the start of a line is what gets
  scanned; suffix in Notion, where a trailing marker stays out of the way of prose. §5 now points
  at `schemas/` for the artifact shapes. 10,404 bytes against the 32,768 limit.

### Fixed
- **`wp-independent-review` had drifted out of agreement with the SOP stage it implements** (#7).
  The skill was written on 2026-08-28; topic 10 settled the AI-review stage afterwards and the
  skill was never brought forward. It contained no occurrence of `P0`, `P1`, `codex-review`,
  `needs-ai-review`, `codex-fingerprint`, or "PR review" — it still told Codex that GitHub actions
  were read-only and to "summarize locally and ask before filing anything", which stopped being
  true on 2026-08-30 when `gh` began authenticating inside the envelope. **The skill is what Codex
  actually loads**, so a review driven by the skill alone would have produced the wrong artifact;
  every well-formed review so far got its shape from a hand-written launching prompt instead.
  - Rewritten to **cite** topic 10 for the rubric, the destination, the labels and the
    fingerprint rather than restate them — this repo's own rule is that a skill copying SOP prose
    is a bug, because the copy rots and, being nearer the work, wins.
  - Adds what topic 10 leaves to Codex: the `[codex]` prefix, both launch forms (`codex exec` and
    an interactive session `-C`'d into the run folder), the `schemas/` reference, and removing
    `needs-ai-review` when the stage completes.
