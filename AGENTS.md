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
| `review/` | The review contract for Codex's native GitHub review: the canonical `## Code Review Rules` block. How to apply it: `review/README.md`. The Codex cloud environment setup script will live here too; it is not shipped yet (#74). |

## Rules specific to this repo

- **This repo owns the `## Code Review Rules` block and the Codex cloud setup-script templates**
  (`review/`; the setup script is not shipped yet, #74). Every copy elsewhere, including the
  last section of this file, is generated from those files and never edited where it lands.
  Change `review/`, then re-copy, and run `bash review/tests/check-rules-copy.sh`, which checks
  this file's copy.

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

## Code Review Rules

<!-- Canonical: wolfpackdata/wp-codex-sop-public review/code-review-rules.md. Generated copy: never edit it where it lands. -->

The Wolfpack review contract (wp-github-sop `docs/sop/10-ai-review.md`), for every PR in this repo.

**Bar: report P0, P1 and P2.** Post nothing lower. Start each finding with its severity, e.g. `[P1]`.
- **P0, blocks release:** an exploitable security hole, data loss, a crash on a core path, or a broken build.
- **P1, fix this cycle:** a real defect the PR introduces or leaves in what it touches, that someone will hit.
- **P2, schedule it:** a real defect that is not urgent. It never blocks; it is filed as an issue or accepted in the PR.
- P0 and P1 block the merge. A finding you cannot show is a guess: drop it.

**Every finding carries** the claim in one sentence, `file:line`, a **concrete failure scenario** (the
inputs or state, then the wrong output or the crash), and whether you ran that case or reasoned it from
the code. No failure scenario, no finding.

**Judge the PR against its issue.** Read the issue it delivers (`Delivers: #N`, or the `N` in a
`prefix/N-slug` branch). An acceptance criterion the PR claims but does not meet is P1.

**Risk tiers get a line-by-line read:** auth, data migration, security, release tooling, CI workflows,
rulesets and repository configuration, and the instructions agents obey (`docs/sop/`, `docs/notion-sop/`,
`skills/`, `.claude/skills/`, `CLAUDE.md`, `AGENTS.md`). There, an instruction that contradicts another
rule, or lets an agent skip a required step, is P1.

**Docs promise only what is guaranteed.** A doc, comment or PR body that claims behaviour the code or the
vendor's documentation does not guarantee is P1 when someone would act on it.

**Validate by meaning, not shape.** A check that gates anything and accepts an impossible value because
it matches a pattern (a date that does not exist, an id that resolves to nothing) is P1.

**Secrets.** A credential, token or key in the diff, a log, a command line or a URL is P0. Never quote
it: give `file:line` and write `[redacted]`.

**This section.** Outside wolfpackdata/wp-codex-sop-public, a PR that changes this section is P1 unless its
body links the wp-codex-sop change it copies.

**Say what you could not verify.** Run the checks this file names where the environment allows. In the
summary, list any check you could not run, and why.
