# AGENTS.md — wp-codex-sop

**You are working inside the repo that defines your own operating contract.** Edits here
change how Codex behaves in every other repo on this machine, so hold a higher bar than usual:
propose, show the diff, and let the Admin approve before publishing.

Codex reads this file automatically at the repo root. It is the **repo-level** contract.
The **global** contract — the one that binds Codex in *every* Wolfpack repo — lives at
`~/.codex/AGENTS.md`, published from this repo's own `codex-home/AGENTS.md`. Where the two
disagree, **this file wins** (it is nearer the work); where this file is silent, the global
contract still binds.

## Canonical repository
**`wolfpackdata/wp-codex-sop-public`** — always target this `owner/repo` for issues, PRs, and labels.
Resolve it from git (`gh repo view --json nameWithOwner`), never from the selected subfolder
name.

## GitHub workflow
This repo follows the Wolfpack GitHub SOP —
[`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public), authoritative
text in that repo's `docs/sop/`. **Read it before the first git or GitHub action of a
session**; nothing here overrides it. Risk-tiered changes — auth, data migration, security,
release tooling, CI/rulesets, or the SOP and skills other agents obey — and **every** release
PR take the **AI-review stage** before merge, with Codex as the AI Reviewer: see
`docs/sop/10-ai-review.md` and `docs/sop/runbooks/ai-review.md` in that repo, and
`docs/sop/09-roles-and-permissions.md` for what the AI Reviewer may and may not do (it
reviews; its approval never satisfies the `main` gate). Under `-p review` Codex is the AI
Reviewer (`main-wolfpack`); in every other profile it acts under the human's identity as an
AI Implementer.

## Notion workspace
Work that touches the Notion team space follows the Wolfpack Notion SOP —
[Wolfpack Notion SOP](https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8) (mirror:
`wolfpackdata/wp-notion-team-public` → `docs/notion-sop/`). **Read it before the first Notion write
of a session**, and before that write confirm via `self` that the identity is **Main**
(`main@wolfstrategyllc.com`, `39cd872b-594c-817a-8412-00023f0d7dc8`) — any other identity is
a hard stop. Codex and Claude both act as Main, so **Codex suffixes every Notion comment it
writes with ` [codex]`**; Claude's are unmarked. If the SOP link doesn't resolve, warn the
Requester it's dead, then search the Notion teamspace for the *Wolfpack Notion SOP* page
(Wolfpack Document Hub) to recover the current URL.

## Layout

| Path | What it is |
|---|---|
| `codex-home/AGENTS.md` | The **global** contract. Synced to `~/.codex/AGENTS.md` by `scripts/Sync-CodexAgents.ps1`. |
| `skills/<name>/SKILL.md` | Codex's skill library. Junctioned into `~/.codex/skills/` by `scripts/Link-CodexSkills.ps1`. |
| `hooks/` | Codex adapters over the model-neutral guardrails in `wp-codex-init` → `hooks/`. **Present, tested, and enabled nowhere** — turning one on is the Admin's, one at a time. |
| `scripts/` | Publish and link the above onto a machine. |

## Rules specific to this repo

- **Never edit `~/.codex/AGENTS.md` or `~/.codex/skills/*` directly.** Those are published
  copies and junctions. Edit here, then re-run the scripts. A change made on the machine side
  is lost at the next sync, and the two boxes silently diverge.
- **Skills stay thin.** A skill carries Codex-specific procedure and then *cites* the canonical
  SOP by path. **Copying SOP prose into a skill is a bug** — the copy rots, and being nearer the
  work it wins over the good one.
- **`codex-home/AGENTS.md` must stay under 32,768 bytes.** Codex truncates instruction files at
  `project_doc_max_bytes` with no warning; a contract whose tail vanished is worse than none.
  `Sync-CodexAgents.ps1` refuses to publish an oversized file — do not raise the limit to dodge
  the gate, move the detail into a skill.
- After changing anything here, run `scripts/Sync-CodexAgents.ps1` and
  `scripts/Link-CodexSkills.ps1`, then `wp-codex-init/scripts/Verify-CodexSetup.ps1`.

General hard stops beyond the sections above (execute only on the local machine, never write
outside the working directory, never merge to `main`) are in `codex-home/AGENTS.md` §2, which
already binds this session.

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
