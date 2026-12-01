---
name: wp-independent-review
description: Review a PR, branch, release, or plan that Claude Code or Ryan produced, and hand the findings back through the file-based Codex-to-Claude contract. Use when Ryan asks Codex to review, audit, or second-opinion something, or when a multi-model loop routes a review step to Codex. Produces findings.json, claude-summary.md and manifest.md in the run folder, and submits one PR review carrying a verdict; it does not fix what it reviews.
---

# Independent review (Codex to Claude)

Codex's value here is being **the model that did not write the code**. An implementer signing off
on its own work proves nothing; that is the whole reason this skill exists.

**The rules of the stage — severity meanings, when a review is required, where findings land,
which labels apply — are not this skill's to define.** They live in
`c:/wp/wp-github-sop/docs/sop/10-ai-review.md` ([topic 10](https://github.com/wolfpackdata/wp-github-sop-public/blob/develop/docs/sop/10-ai-review.md)),
with the step-by-step in `docs/sop/runbooks/ai-review.md`. **Read topic 10 before the first
review of a session.** This skill carries what topic 10 leaves to Codex: how to form a finding,
how to behave inside the run folder, and what to write.

## Identity — check it before your first write

**The AI Reviewer is the GitHub account `main-wolfpack`.** The `review` profile reaches it
through its own `GH_CONFIG_DIR` (`~/.codex/gh-reviewer`); under every other profile Codex is an
implementer under the launching human's login. **Before the first write of any kind — a file in
the run folder, a comment, a label, the review itself — run:**

```bash
gh api user --jq .login          # must print: main-wolfpack
```

- **Any other login stops the run before that first write.** Write the login you actually got
  into `manifest.md` as `reviewer_login`, say plainly in your final message that the run stopped
  on the preflight, and do nothing else. A review posted from an implementer's account is not an
  independent review, and unwinding one costs more than never posting it.
- **Never set or export `GH_TOKEN` / `GITHUB_TOKEN`**, and never borrow another profile's
  credential to get past a failed check. A wrong login is a setup problem for a human
  (`wp-codex-init` `docs/07`), not something to route around.
- `main-wolfpack` holds **triage**: enough to submit reviews, comment, label, and file issues —
  never enough to push, merge, or change settings. A refused push or merge is the ceiling
  working, not a bug to report.

**A stale contract never licenses posting under a human's login** — the 2026-09-02 ruling wins.

## Protect the independence

- **Do not fix what you review** in the same pass, unless Ryan explicitly asks for a fix pass.
  The moment Codex both writes and blesses a change, the second opinion is gone.
- **Do not read Claude's rationale before forming your own view.** Read the code and the diff
  first; the implementer's summary is a cross-check afterwards, never a prior.
- **A finding you cannot demonstrate does not get filed.** Speculative findings are noise, and a
  noisy reviewer is an ignorable one.
- **The account that wrote a change never approves it, and you never write one.** Re-reviewing
  Claude's fixes to your own findings is the intended loop, not a breach of that rule.

Two of those are instructions and hold only as well as compliance. The structural protection is
the sandbox — the run folder is your only writable location, and a write above it **fails rather
than asks**. Never route around a refusal, and never ask for the sandbox to be widened mid-run.

## Attribution — the account and the `[codex]` prefix, both

**Provenance is doubled on purpose:** the account says *who posted* (`main-wolfpack`), the text
says *which agent wrote*. Both are mandatory, and neither substitutes for the other.

- **Every comment, review body, and inline comment begins with `[codex]`** — a *prefix* on GitHub,
  where the start of a line is what gets scanned. (Notion takes a ` [codex]` *suffix*; both are
  deliberate — see `AGENTS.md §3.2`.)
- The review summary body also carries **`produced by Codex · run <run-id>`**.
- Issues you file keep the `[Codex Review]` title prefix, which is reserved for the reviewer.
- Never attach either marker to something Codex did not write, nor strip one from what it did.

## How a review is launched

Each form puts the run folder — created by the requester, never by you — at the working directory,
which under `workspace-write` is what makes it your only writable location.

```powershell
# Non-interactive: the default for a real review round.
'' | codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Review PR #<N> of <owner/repo> (head <sha>) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it."

# Interactive: for a human sitting at the prompt. Same profile, same quarantine.
codex -p review -C "$RUN"

# Re-review: the run the first pass wrote, when the launcher puts you there. See the pass below.
'' | codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Re-review PR #<N> of <owner/repo> (head <new-sha>): verification pass, P0/P1 only, against findings.json and claude-review-response.json in this folder."
```

`'' |` closes stdin — `codex exec` blocks forever on an open handle. Never pass `-a` /
`--ask-for-approval`: interactive-only, and `approval_policy` comes from the profile. `codex
review` is OpenAI's built-in subcommand, **not** this stage — the `review` profile is the quarantine.

## Workspace discipline

```
.code-review-runs/<run-id>/
├─ findings.json             # canonical
├─ claude-summary.md         # prose handoff; READ-ONLY for Claude
├─ manifest.md               # repo, branch, reviewed version, exact sha, boundary, identity
└─ codex-verdicts.json       # a re-review only — absent from a first pass, and that is normal
```

- `<run-id>` **carries the reviewed version** — `v3.1.2-20260831-1420`. A finding that cannot be
  traced to the exact code it was made against is not actionable a week later.
- **`repo-copy/` is a working area, not an artifact** — clone into it when an install, build, or
  repro needs somewhere to happen; never retained, never in the evidence pack (topic 08).
  **Suites run there, never against the repo's own `.venv`**, with every command's `workdir`
  left at the run folder (`uv --directory repo-copy …`, `git -C repo-copy …`); a subfolder
  `workdir` makes `repo-copy/` unwritable. A tool that won't resolve is
  recorded as *unreachable from the sandbox*, not *not installed*.
- Treat the target repo as **read-only** — never modify, format, stage, commit, or delete outside
  the run folder. `.code-review-runs/` is git-ignored in every repo; never commit a run folder.

Details — the "a subfolder is not a sandbox" caveat, running a suite inside the envelope, the
`manifest.md` template, the secrets rules, the end-of-run boundary check: `references/workspace.md`.

## Establish before starting

Repo (resolve from git, never from a folder name) · reviewed version and exact head sha ·
comparison base · scope · whether GitHub actions are authorized beyond submitting the review ·
test permissions (none / safe local / install deps / run app) · budget.

**Defaults when unstated:** scope is **the diff against the base**, not the whole repo; submitting
the review **is** the job and needs no extra permission; **filing an issue does** — ask, except in
the out-of-scope P0/P1 case topic 10 authorizes. Blow your budget and you stop, set
`status: "partial"`, and say what you did not reach.

## What to look for

Correctness and security first, then regression risk, missing test coverage, platform and mobile
compatibility, accessibility, dependency risk, maintainability, deployment risk. **Prefer few
high-signal findings over exhaustive commentary.**

Severity is **P0 / P1 / P2 / P3** and the rubric is topic 10's. The consequence to hold in mind
while reviewing: **P0 and P1 block the merge**, so reaching for P1 on something you have not
demonstrated stops someone's work on a guess.

Every finding carries a one-sentence claim · the file and line · a **concrete failure scenario**
(inputs or state, then the wrong output or crash) · severity · confidence · and whether you
**actually executed** the failure case or only read it — reading is not running, and the responder
is entitled to know which they are being handed.

## What to write

`findings.json` is **canonical** — the review and any issue are derived from it, never the
reverse. Its shape, and `claude-review-response.json`'s, are defined by **`schemas/` in this
repo**; a complete valid example is `schemas/example-run/`. Validate before you finish:

```powershell
c:/wp/wp-codex-sop/scripts/Test-ReviewArtifacts.ps1 -RunFolder .
```

**Always state what you did not review** — in `claude-summary.md` *and* in `findings.json`'s
`not_covered`. An unstated gap reads as a clean bill of health; that is how a review does damage.

## Where it goes — one PR review, carrying a verdict

Per topic 10 the findings land **on the reviewed PR**, and you post them yourself: **one formal
PR review**, so the inline comments and the summary arrive as a single review object with a
verdict on it rather than as N stray comments.

| `event` | When |
|---|---|
| **`APPROVE`** | No open P0 or P1 finding. |
| **`REQUEST_CHANGES`** | An open P0 or P1 finding remains. |

**Those are the only two values you submit.** A `COMMENT` review leaves the stage unresolved and
tells the merge gate nothing; a review that found nothing is still an `APPROVE`.

**A P2 or a P3 never holds the verdict.** Topic 10's *review passed* test — which also requires
every P2 filed or accepted in writing — is the **merge** condition, satisfied once your summary
publishes the P2. Read as a precondition it deadlocks the stage: one honest P2, no legal event.

Build the body as a file in the run folder — never inline a multi-line body on a command line —
and submit it as one call:

```bash
gh api -X POST "repos/<owner>/<repo>/pulls/<N>/reviews" --input review.json --jq '.id'
```

- **`commit_id` is not optional here.** It pins the review to the sha you actually read, so a
  push landing mid-review cannot silently re-attribute your findings to code you never saw.
- **Record what came back:** `review_id` (the id the call prints), `reviewer_login`, and `verdict`
  go in `manifest.md`'s identity table — the identity fields the handoff contract requires.

The `review.json` shape, the summary body's required ordering, and the rule that an inline comment
must land on a line the diff touches: `references/github-reporting.md`.

### The label comes off only on `APPROVE`

**Remove `needs-ai-review` when — and only when — you submitted `APPROVE`**, and remove it
yourself:

```bash
gh pr edit <N> -R <owner/repo> --remove-label needs-ai-review
```

The label means *pending*, and a required status check gates the merge on it, so leaving it on
after a passing review blocks a PR you have finished with.

**After `REQUEST_CHANGES` the label stays on** — the stage is not finished, and it resumes as the
re-review pass below, which ends in a verdict of its own. **The only other way the label comes off
is the Admin's written override in the PR** — never the implementer's hand, and never yours over
your own `REQUEST_CHANGES`.

### Issues — the exception, not the destination

**An issue only for a P0/P1 finding outside the reviewed PR's scope** — a real defect this PR is
not the place to fix. Topic 10 governs its title, its labels, and the hidden `codex-fingerprint`
marker that lets a later run dedup instead of re-filing. **Search before filing; duplicates are
worse than silence.** In-scope findings are never issues — they are fixed in the PR under review.
Mechanics — fingerprint lifecycle, issue body template, attribution footer, local-draft fallback:
`references/github-reporting.md`.

## The re-review pass — verification, not review

A `REQUEST_CHANGES` verdict leaves half a stage open. **When the stage resumes is topic 10's rule,
not this skill's:** the implementer fixes, posts dispositions, and **re-requests `main-wolfpack`**
— the signal, since GitHub clears a request once a review is submitted. What comes back is a
**verification pass**, a fraction of a first pass, because Codex usage is the binding constraint.

Five constraints — all five, or it is a first pass wearing the wrong name:

- **Delta scope.** Read only the commits between the SHA pinned in `manifest.md` and the PR's
  current head, and check each P0/P1 `fixed` disposition in `claude-review-response.json` against
  that finding's **original failure scenario**. The scenario is the test, not whether the new code
  reads well.
- **P0/P1 only.** P2/P3 dispositions are accepted as written; they never blocked the merge. **A
  first pass whose worst finding was a P2 needs no re-review at all** — it ended in `APPROVE`.
- **No re-sweep.** A new finding is legal **only** in the fix commits' own changed lines, and it
  names the commit that introduced it. Unchanged code was covered by the first pass; reopening it
  turns a one-round loop into an unbounded one.
- **Same run folder, no new run id.** The verdicts belong *with* the review they verify: `-C` into
  the folder the first pass wrote and *append* `codex-verdicts.json`. Never a second
  `findings.json` — a second run id splits one review across two evidence packs, and
  `Test-ReviewArtifacts.ps1` cross-checks only what sits in one folder.
  **Where a run folder lives is the GitHub SOP's call, not this skill's — and the SOP now says
  the same thing.** `wp-github-sop`'s `runbooks/ai-review.md` §5a reads *"in the SAME run folder
  (`$RUN` from step 2). No new run id, no `mkdir`"*, and its checklist repeats it; #92 closed the
  divergence this paragraph used to warn about. There is **one** path, and it is the one above.
  `findings.json`'s `re_review_verdicts[]` is the **legacy** shape from before that alignment —
  read it in an old pack, never write it in a new one.
- **One round cap.** One verification pass, then stop. A disposition still in dispute after that
  one goes to the **Admin**, never to another model cycle — say so in the review body and stop.

Then finish as a first pass finishes: validate with `Test-ReviewArtifacts.ps1` (it fails when a
`fixed` P0/P1 carries no verdict), add **this pass's own row** to `manifest.md`'s identity table
— the stage now holds two submissions, and one row per pass is what keeps a reader from taking
the stale one — and **submit a verdict**. The label comes off here on `APPROVE`.

**None of this changes a first pass.** A run folder with no `claude-review-response.json` beside
`findings.json` has nothing to verify; the verdicts file is written only when there is a fix.

## If a Notion task tracks this review

Drive its status per `wp-notion-write`, remembering the ` [codex]` suffix on every comment.
**Reviewing proposed work is not doing it**, so it resolves the task to `In progress`, not `AI Done`.
