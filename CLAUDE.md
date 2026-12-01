# CLAUDE.md — wp-codex-sop

## Canonical repository
**`wolfpackdata/wp-codex-sop-public`** — always target this `owner/repo` for issues, PRs,
and labels. Resolve it from git (`gh repo view --json nameWithOwner`), never from the
selected subfolder name.

## GitHub workflow
This repo follows the Wolfpack GitHub SOP (the `github-gitflow` and `create-github-issue`
skills + the [`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public)
repo). Nothing here overrides it — see those for branching, commits, PRs, labels,
versioning, and releases. Risk-tiered changes — auth, data migration, security, release
tooling, CI/rulesets, or the SOP and skills other agents obey — and every release PR take
the **AI-review stage** (Codex as the AI Reviewer) before merge; see
`docs/sop/10-ai-review.md` in that repo. Under `-p review` Codex is the AI Reviewer
(`main-wolfpack`); in every other profile it acts under the human's identity as an AI
Implementer. Sessions that can't load the skills (e.g. the
mobile app) read the SOP from that repo's `docs/sop/`.

## Notion workspace
Work that touches the Notion team space follows the Wolfpack Notion SOP (the
`notion-create-project` / `-task` / `-product` / `-client` and `notion-link-task-github`
skills + the `wolfpackdata/wp-notion-team-public` repo's `docs/notion-sop/`). Nothing here
overrides it — the live Notion team space is authoritative for icons, templates, and schema.
Full SOP page (readable from any session, mobile included):
[Wolfpack Notion SOP](https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8). If that
link doesn't resolve, warn the Requester it's dead, then search the Notion teamspace for
the *Wolfpack Notion SOP* page (Wolfpack Document Hub) to recover the current URL.

## Repo specifics
**Round reports** live at `reports/vX.Y.Z-report.md` (root `reports/`, not `docs/`) — this
repo has no `docs/` tree. Per the fix-round runbook a round is version-complete only once
every PR is merged **and** that report is written, and the `CHANGELOG.md` version section
links it. **Version strings:** `VERSION` and `CHANGELOG.md` are the only two the project
carries — the `v0.1.0` in `scripts/Test-ReviewArtifacts.ps1` is an example run id, not a
version.

## What this repo is
The **permanent home of Codex's operating contract** on Wolfpack machines: the global
`AGENTS.md` that binds Codex in every repo, Codex's skill library, and (later) its hooks.
`~/.codex/skills/*` are directory junctions into this repo's `skills/`, and
`~/.codex/AGENTS.md` is synced from `codex-home/AGENTS.md` — the same
edit-the-repo-never-the-junction discipline the Claude skills already follow.

Sibling repo [`wolfpackdata/wp-codex-init-public`](https://github.com/wolfpackdata/wp-codex-init-public)
*stands the system up* on a machine; this repo *is* the system Codex reads while working.

**SOP bends for this repo:** skills here are deliberately **thin** — they carry Codex-specific
procedure and then cite the canonical SOP (`wp-github-sop/docs/sop/`,
`wp-notion-team/docs/notion-sop/`) by path rather than restating it. A skill that copies SOP
prose is a bug: the copy silently rots and, being nearer the work, wins over the good one.
