# GitHub reporting — fingerprints, issue anatomy, attribution

Reference for `wp-independent-review`, graduated from the retired `github-review-reporter`
skill. **Topic 10 owns the rules** (`c:/wp/wp-github-sop/docs/sop/10-ai-review.md`) — when an
issue may be filed at all, its labels, its title prefix, what blocks a merge. This file carries
the mechanics.

## Submitting the review

The findings land as **one formal PR review**, built as a file in the run folder — never inline a
multi-line body on a command line:

```json
{
  "commit_id": "<the reviewed head sha — the same one in manifest.md>",
  "event": "REQUEST_CHANGES",
  "body": "[codex] ...counts by severity, run id, reviewed SHA, what was not covered...",
  "comments": [
    {
      "path": "scripts/Install-ReviewerToken.ps1",
      "line": 42,
      "side": "RIGHT",
      "body": "[codex] **P1** — <one-sentence claim>. <concrete failure scenario>."
    }
  ]
}
```

```bash
gh api -X POST "repos/<owner>/<repo>/pulls/<N>/reviews" --input review.json --jq '.id'
```

- The summary `body` carries, **in this order**: the `[codex]` prefix, counts by severity, the run
  id, the reviewed SHA, the mandatory *what was not covered* section, and the
  `produced by Codex · run <run-id>` line.
- **Inline `comments[]` must point at lines in the diff.** A finding about a line the PR does not
  touch has nowhere to hang — keep it in the summary body (or file it, if the gate below allows)
  rather than dropping the finding to make the API call succeed.
- **A re-review submits the same way**, with `commit_id` set to the new head and the body scoped to
  the P0/P1 verdicts it wrote — the verification pass ends in a verdict like any other review.

## The filing gate

- Findings land **on the PR**. An issue exists **only for a P0/P1 finding outside the reviewed
  PR's scope** — a real defect this PR is not the place to fix. In-scope findings are never
  issues.
- **Never file an issue — and never spend the `[Codex Review]` prefix — on a P3 or an
  unverified finding.** Those live in `findings.json` and the summary comment only.
- If permission to act on GitHub beyond posting the review is unclear, write local drafts
  under `.code-review-runs/<run-id>/drafts/` (one Markdown file per proposed issue, carrying
  the intended title, labels, and body) instead of posting, and say so in `claude-summary.md`.

## Fingerprint lifecycle

The finding `fingerprint` is the matching key — never the title, line number, or file path
alone. Derive it only from stable inputs (rule id + repo-root-normalized path + nearest
enclosing symbol; no line numbers, no timestamps), so it survives rebases and drive-by edits.

On each run, for each finding:

1. **Search open issues** for the literal marker `<!-- codex-fingerprint: <fingerprint> -->`.
2. **No match**, finding present and eligible under the gate above → file a new issue.
3. **Match, finding still present** → do not duplicate. No-op, or comment only when there is
   meaningful new evidence.
4. **Match, finding absent this run** → comment that it appears resolved in the reviewed
   version. **Never close it** — closing belongs to the Reporter (Ryan), no exceptions.
5. **Looks like a regression** → search closed issues too, and link the prior issue in
   `findings.json`.

Before filing, also search by component, error text, file path, and concept — issues that
predate the marker have no fingerprint to match, and a near-duplicate is worse than silence.

## Issue anatomy

| Element | Value |
|---|---|
| Title | `[Codex Review] <one-sentence claim>` — the prefix is reserved for the reviewer |
| Labels | `codex-review`, plus the normal classification (`bug` / `enhancement` / `documentation`), plus `critical` when the finding is a P0 |
| First body line | `<!-- codex-fingerprint: <fingerprint> -->` — hidden, so a later run dedups instead of re-filing |
| References | Plain `#N` / `Refs #N` only — never `Closes` / `Fixes` / `Resolves` |

Body shape (headings, in order):

```md
<!-- codex-fingerprint: <fingerprint> -->

## Summary
<one or two sentences: the observed problem>

## Severity
<P0/P1> — <brief rationale; the concrete failure scenario>

## Reviewed version
<version> · commit <sha>

## Affected area
<component, file, route, or workflow>

## Evidence
- <code observation, test result, log path, or reproduction detail>
- Verified by execution: <true|false>

## Why it matters
<impact on users, security, correctness, operations>

---
produced by Codex · run <run-id> · reviewed <version>
```

Describe the behavior and the evidence; do not over-prescribe the fix.

## Attribution

**Two markers, and both are required.** The **account** says *who posted* — the review, its
inline comments, every issue and every label change of the stage go out as **`main-wolfpack`**,
the AI Reviewer's own login, verified by the identity preflight before the first write. The
**text** says *which agent wrote* — the `[codex]` prefix on every comment and review body, and
the `produced by Codex · run <run-id>` footer on every issue body. An account names a credential;
the prefix names the agent, and neither substitutes for the other.

Never any wording that implies Claude produced the finding. Record every GitHub action taken —
the review submitted, with its `review_id` and verdict; issues created; comments added; a
creation skipped and why; any draft path — in `findings.json` and `claude-summary.md`, and the
identity fields in `manifest.md` (`references/workspace.md`).
