# The handoff contract

Codex and Claude Code do not share a session, a context window, or a memory. **Files are the
API between them**, and these schemas are that API's type signature.

| File | Written by | Read by | Schema |
|---|---|---|---|
| `findings.json` | AI Reviewer (Codex) | AI Implementer (Claude) | [`findings.schema.json`](findings.schema.json) |
| `claude-summary.md` | AI Reviewer | AI Implementer | none — it is prose for a human |
| `claude-review-response.json` | AI Implementer | Admin / Maintainer | [`claude-review-response.schema.json`](claude-review-response.schema.json) |
| `codex-verdicts.json` | AI Reviewer | Admin / Maintainer | [`codex-verdicts.schema.json`](codex-verdicts.schema.json) — **written only when there is a fix to verify** |
| `manifest.md` | AI Reviewer | Admin / Maintainer | none — its template lives with the skill that writes it, [`wp-independent-review/references/workspace.md`](../skills/wp-independent-review/references/workspace.md) |

They all live in `.code-review-runs/<run-id>/` inside the reviewed repo, which is git-ignored in
every repo. `findings.json` is **canonical**: the PR summary comment, the inline comments, and any
filed issue are derived from it, never the reverse.

**Who reviewed, and what they concluded, is `manifest.md`'s** — `reviewer_login` (which must be
`main-wolfpack`), `review_id`, and `verdict` (`APPROVE` / `REQUEST_CHANGES`), written at two
different moments and specified in
[`references/workspace.md` § Manifest format](../skills/wp-independent-review/references/workspace.md).
Because a re-review shares this folder, they are recorded **one row per pass**, in order, and the
last row is the stage's verdict. **No JSON file here restates them.** They describe the *submission*, not the findings, and one
fact recorded in two files is one fact that can disagree with itself.

Validate a run folder with:

```powershell
.\scripts\Test-ReviewArtifacts.ps1 -RunFolder <path>
```

## Why this exists

Topic 10 of the GitHub SOP names these files and explicitly defers their fields here:

> The schemas are not this topic's to define — they belong to `wolfpackdata/wp-codex-sop-public`.

Until now nothing defined them, so every run was shaped by whatever its launching prompt happened
to say. Seven real runs in `wp-codex-init/.code-review-runs/` produced **four different spellings
of the same field**:

```
P0, P1, P2, P3
open_P0, open_P1, open_P2, open_P3
original_P0 … unresolved_P0 … new_findings
```

Nothing broke, because a human read all seven. The failure this shape invites is the quiet one: a
responder filters `severity_counts.P1 > 0` to decide whether the merge is blocked, matches
nothing, and reports a clean round over an open P1. **An interface only one side has read is not
an interface.**

## What is decided here, and what is not

**Here:** field names, types, and which fields a record cannot omit.

**Not here — [topic 10](https://github.com/wolfpackdata/wp-github-sop-public/blob/develop/docs/sop/10-ai-review.md)
owns these, and this schema only encodes their vocabulary:** what P0–P3 *mean*, that P0/P1 block a
merge, that findings land as a PR review, that only an out-of-scope P0/P1 becomes an issue, the
`codex-review` label, and the hidden fingerprint marker. A schema that restated them would be a
second copy of the SOP, and the copy nearer the work wins when they drift.

## The third leg: `codex-verdicts.json`

The contract used to stop at the implementer's dispositions. The step after that — the reviewer
checking whether a `fixed` actually fixed anything — had no artifact, so it either produced a
free-form report nothing could validate, or a **whole second run folder with a fresh
`findings.json`**, which costs a full review's setup and invites a full re-sweep. Codex usage is a
binding constraint, so the artifact that records a verification pass has to be as cheap as the
pass itself.

`codex-verdicts.json` therefore lives in the **same run folder, under the same run id**. One
record per finding verified:

```json
{
  "id": "PR214-001",
  "severity": "P1",
  "disposition_checked": "fixed",
  "verdict": "confirmed-fixed",
  "delta": { "base_sha": "4f2a91c…", "head_sha": "b70e3a1" },
  "verified_by_execution": true,
  "evidence": ["…"],
  "rationale": "…"
}
```

Four decisions are worth stating, because each one is a place the obvious shape would have been
worse:

- **P0/P1 only, and the schema says so** — `severity` is an enum of exactly `P0` and `P1`. A P2 or
  P3 is accepted or scheduled *in writing*, with no model cycle spent on it, so a verdict on one
  is the cost this file exists to avoid. `Test-ReviewArtifacts.ps1` re-checks the severity against
  `findings.json`, because a file can misreport its own.
- **The delta range is per verdict, not per file.** A fix pushed in two rounds moves the head
  between verdicts, and the ones written before the second push have to show the older head rather
  than borrow the newer one. Repeating two shas is the cheaper error.
- **There is no `not-reached` verdict.** The retired inline `re_review_verdicts` needed one
  because a re-deriving run could stop early. This file cannot: the validator requires a verdict
  for **every** `fixed` P0/P1 disposition, so an unexamined finding is a validation failure rather
  than a value a reader has to notice.
- **`new_finding` requires `introduced_by`.** The block is legal *only* for a defect the fix
  commits themselves caused. Naming the commit is what makes that rule checkable instead of merely
  stated — and it is the guard against the cheap pass quietly becoming a re-sweep.

**Against `findings.json`'s `re_review_verdicts`:** they are not two live options. `re_review_verdicts`
is **legacy** — it records a re-review that re-derived its findings in a run folder of its own, which
is what the SOP prescribed until `wp-github-sop` #92 settled the scoped pass on the *same* folder.
Since then this file is the only artifact a re-review writes; read the inline form in an old pack,
never write it in a new one. The vocabularies map — `resolved` / `unresolved` / `partially_resolved`
onto `confirmed-fixed` / `not-fixed` / `partially-fixed` — and differ in wording on purpose: the
retired inline form judged *the finding*, this one judges *the claim made about it*.

`claude-review-response.json` gained one field for the same round trip: **`re_review_requested_at`**.
GitHub clears a review request the moment a review is submitted, so once the second pass lands
nothing on the PR records that it was ever asked for — and *"the reviewer never came back"* and
*"nobody called the reviewer"* look identical afterwards. It is optional, because a response with
no blocking fix to verify never asks.

### What only the script can check

A JSON Schema validates one file. These rules need the folder, so they live in
`Test-ReviewArtifacts.ps1` and run **only when `codex-verdicts.json` exists** — its absence is the
normal state of a run folder, and a first-pass review stays valid:

- every verdict names a finding that is really in `findings.json`, at the severity `findings.json`
  gives it, against the disposition `claude-review-response.json` really recorded;
- **every `fixed` P0/P1 disposition has a verdict** — a blocking fix nobody checked is the gap the
  file exists to close. **Severity for that rule is read from `findings.json`, never from the
  disposition's copy of it**, and a copy that disagrees is itself reported: otherwise a response
  that downrates a P1 to P2 excuses itself from the one check that makes a blocking fix
  verifiable;
- no verdict names a P2 or P3; no finding has two verdicts; a `new_finding` id does not collide
  with a real one; no disposition answers a finding that was never raised;
- **both** other files' `run_id` and `reviewed_sha` agree with `findings.json` — measured against
  the canonical file, not against each other. A response copied in from a different run is the
  case that otherwise slips past: its dispositions look answerable, and the verdicts then verify
  claims about code nobody in this folder reviewed;
- `open_p0_p1`, when present, equals the number of verdicts that are not `confirmed-fixed`. It is
  the field a consumer filters on to decide whether a merge is blocked, so a `0` sitting above a
  `not-fixed` verdict is precisely the quiet failure this contract was written to prevent.

A verdicts file with no `claude-review-response.json` beside it fails outright: there are no
dispositions in that folder for it to be verifying.

## The required/optional line

One question decides it: **can a reader act on the record without this field?**

- A finding without a **failure scenario** is an opinion. Required, with a length floor — "could
  be unsafe" is not a scenario.
- A finding without a **file** and a **severity** cannot be routed. Required.
- A disposition without a **reason** is not a disposition. Required for all three of
  `fixed` / `rejected` / `deferred`, not just rejections: a fix with no reason hides whether the
  finding was understood or merely silenced.
- `fixed` additionally requires a **commit or PR** — a fix naming neither cannot be checked and is
  indistinguishable from a claim. `deferred` requires an **issue**, because deferring without
  filing is dropping.
- **`not_covered` is required and cannot be empty.** It is the field most easily omitted and the
  one a reader most needs. An unstated gap reads as a clean bill of health, and that is how a
  review does real damage. *"Nothing — the full diff was reviewed"* is a legitimate entry; saying
  nothing is not.
- `verified_by_execution` is optional but load-bearing when present: reading code is not running
  it, and the difference decides how much the responder should trust the finding. **On a verdict
  it is required**, because the record exists to settle whether a blocking defect is gone, and
  "I read the fix" and "I ran the failure case" are different answers to that. Claiming execution
  additionally requires **`evidence`** — an execution with nothing to show is a claim.
- A verdict without a **`rationale`** is not a verdict, including a `confirmed-fixed` one: an
  unexplained pass is indistinguishable from a pass granted because the diff looked plausible.
- A verdict against a **`rejected` or `deferred`** disposition requires `disposition_upheld`. The
  fixed / not-fixed axis cannot carry it — "not fixed" is true by construction of a rejection and
  says nothing about whether the rejection was right.

Everything else is optional, because a review that stops to fill in a field it has nothing to say
about is a review spending its budget on ceremony.

## Two field renames against the historical runs

The seven runs predate this contract and fail it on exactly two names. `Test-ReviewArtifacts.ps1`
detects both and prints the migration rather than a bare "missing required field", so nobody goes
hunting for data that is present under an older name:

| Was | Is | Why |
|---|---|---|
| `reviewed_version` holding a 40-char sha | `reviewed_sha` | `reviewed_version` now means the human version string (`v3.1.2`). One field cannot be both, and the sha is the one that must never be ambiguous — it is the canonical source snapshot, since no copy of the source is retained. |
| `note` on a disposition | `reason` | The SOP's word. "Note" invites an aside; "reason" asks for the argument. |

`severity_counts` is keyed **`P0`–`P3`, always** — they already mean *open* findings, so
`open_P0` said the same thing in a spelling a consumer would miss.

## Versioning

`schema_version` is `MAJOR.MINOR`. A **minor** bump adds optional fields; a **major** bump renames
or removes one, or tightens a rule an existing valid file would now fail. It is one line for the
whole contract, carried by `findings.json` and `codex-verdicts.json` — the files a consumer parses
first.

Current: **1.2**.

| Version | What changed |
|---|---|
| **1.2** | Adds `codex-verdicts.json` and `claude-review-response.json`'s optional `re_review_requested_at`. Minor: nothing a valid 1.1 run folder contained becomes invalid, and a run folder with no verdicts file still passes. |
| 1.1 | The shape PR #8 fixed: `reviewed_sha` split out of `reviewed_version`, `note` renamed `reason`, `severity_counts` keyed `P0`–`P3`. |
| 1.0 | What the first seven runs converged on by hand. |
