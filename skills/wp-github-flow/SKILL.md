---
name: wp-github-flow
description: Codex-specific addendum to the Wolfpack GitHub SOP — load the shared github-gitflow skill first; this one carries only what differs when Codex is the one acting. Use together with github-gitflow whenever a Codex session touches git or GitHub.
---

# Git and GitHub as Codex — the delta

The rules live in the shared **`github-gitflow`** skill — junctioned from
`wp-github-sop/.claude/skills/`, the same directory Claude loads, so the two models can never
drift apart on them — and in the SOP repo it cites (local mirror
`c:/wp/wp-github-sop/docs/sop/`). **Load `github-gitflow` first.** Nothing it says is restated
here; this skill is only what changes when Codex is the one at the keyboard.

## Tooling

- Use the **`gh` CLI**. There is deliberately no GitHub MCP server configured: `gh` is already
  authenticated, the SOP is written in `gh` terms, and a second differently-authenticated path
  to the same operations is a provenance hazard.
- **Interactive git is unavailable in the sandbox** — no `git rebase -i`, no `git add -i`,
  nothing that opens an editor or prompts on stdin.

## The review profile

Review work runs under the **`review` profile** — quarantined, not read-only: the run folder
(`.code-review-runs/<run-id>/`) is the working directory and the only writable location, the
repository above it is readable and unwritable, and a blocked write **fails rather than asks**.
Inside that envelope `gh`'s credential comes from the reviewer's own `GH_CONFIG_DIR` — a
file-based token, because a sandboxed process cannot read the Windows credential manager.
Review procedure itself: the `wp-independent-review` skill.

## Role scoping — the shared skills speak to the AI Implementer

The shared `create-github-issue` and `github-gitflow` skills are written for a session acting
as the **AI Implementer**, and their prohibitions bind that role — in particular, "never use
the `[Codex Review]` title prefix or the `codex-review` label" forbids an *implementer* from
impersonating the reviewer. **When Codex acts as the AI Reviewer, its finding issues are
governed by `wp-independent-review` and its `references/github-reporting.md`** (SOP topic 10):
an out-of-scope P0/P1 finding *takes* the `[Codex Review]` prefix and the `codex-review`
label — that is the reviewer's reserved marker, not a violation of the shared skill. The two
rules never apply to the same issue: a requested issue follows `create-github-issue`; a review
finding follows topic 10.

## Identity and provenance — `[codex]`

**The AI Reviewer is the account `main-wolfpack`** — org member, team `ai-reviewers`,
permission **triage** (Admin ruling 2026-09-02; topics 09/10). It is the one non-human login on
the team, and only the `review` profile holds it; humans keep one account each, and under
`write` / `research` Codex posts as whoever launched it. So the account names the **credential**
and never the agent — **the text must say which agent wrote**:

- **`[codex]` prefix** on every comment, review body, and inline comment Codex posts.
- The review summary comment additionally carries **`produced by Codex · run <run-id>`**.
- Issues Codex files as the AI Reviewer take the **`[Codex Review]` title prefix** — reserved
  for the reviewer. Never add either marker to something Codex did not write, and never strip
  one from something it did.
