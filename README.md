# wp-codex-sop

**Codex's operating contract on Wolfpack machines.** The global `AGENTS.md` that binds Codex in
every repo, its skill library, and (later) its hooks.

`~/.codex/AGENTS.md` is published from here; `~/.codex/skills/*` are directory junctions into
here. **Edit this repo, never `~/.codex`** — the same discipline that keeps the Claude skills in
lockstep across machines. `git pull` here is the whole sync mechanism.

**Sibling repo:** [`wolfpackdata/wp-codex-init-public`](https://github.com/wolfpackdata/wp-codex-init-public)
stands the system up on a machine. This repo *is* the system Codex reads while working.

---

## Layout

| Path | What it is |
|---|---|
| [`codex-home/AGENTS.md`](codex-home/AGENTS.md) | The **global** contract → `~/.codex/AGENTS.md` |
| `skills/<name>/SKILL.md` | The skill library → junctioned into `~/.codex/skills/` |
| [`hooks/`](hooks/README.md) | Codex adapters over the model-neutral guardrails in `wp-codex-init`. Enabled nowhere; the install is per box and per hook. |
| `scripts/` | Publish and link the above onto a machine |
| [`review/`](review/README.md) | The review contract for Codex's native GitHub review: the canonical `## Code Review Rules` block |

**This repo owns the `## Code Review Rules` block and the Codex cloud setup-script templates.**
Other repos receive generated copies (the block in their `AGENTS.md`) and never edit them where
they land. How to apply the block: [`review/README.md`](review/README.md). The setup script is
not shipped yet (#74).

## Publishing to a machine

```powershell
.\scripts\Sync-CodexAgents.ps1          # publish the global contract (with a size gate)
.\scripts\Sync-CodexAgents.ps1 -Check   # report drift; exits non-zero. Good in CI or a hook.
.\scripts\Link-CodexSkills.ps1          # junction skills/* into ~/.codex/skills
```

Run both after every `git pull`.

## Skills

| Skill | For |
|---|---|
| [`wp-notion-write`](skills/wp-notion-write/SKILL.md) | Any Notion write — identity preflight, `[codex]` suffix, status lifecycle |
| [`wp-independent-review`](skills/wp-independent-review/SKILL.md) | Reviewing Claude's or Ry's work, and the file-based handoff |
| [`wp-github-flow`](skills/wp-github-flow/SKILL.md) | Branches, commits, PRs, labels, releases |
| [`wp-research`](skills/wp-research/SKILL.md) | Investigating a question — citations, per-claim confidence, the gaps named |
| [`wp-copywriting`](skills/wp-copywriting/SKILL.md) | Drafting prose in Ry's voice, per surface, inventing nothing |

Three more are **shared with Claude** and junctioned straight out of `wp-github-sop/.claude/skills/`
rather than copied here: `github-gitflow`, `create-github-issue`, `new-repo-bootstrap`.

## Which model owns a job

Codex's skill library is deliberately **not** a mirror of Claude's. Two models with the same
library is two models arguing about the same job; the value is in the split. Every capability
here has one owner, and the other model hands it over rather than doing it badly in parallel.

| Job | Owner | Why it lands there |
|---|---|---|
| **Implementing** — writing the code and docs that ship, and driving the branch → PR → merge flow | **Claude** | It holds the session, the repo context, and the harness. Codex under any non-`review` profile is an *AI Implementer* under the human's identity, not a second implementer with its own agenda. |
| **Independent review** | **Codex** — [`wp-independent-review`](skills/wp-independent-review/SKILL.md) | The entire value is being the model that **did not write it**. An implementer signing off on itself proves nothing, so this can never move to Claude — and Claude has no counterpart skill on purpose. |
| **Research** | **Codex** — [`wp-research`](skills/wp-research/SKILL.md) | Same independence, applied earlier: a model with no stake in the answer, and a fresh context that is not already committed to the implementation it would be evaluating. |
| **Copywriting** | **Codex** — [`wp-copywriting`](skills/wp-copywriting/SKILL.md) | Prose is a second-opinion surface too. Claude drafts as it implements — inside the change, in the change's frame. Codex reads the existing Wolfpack writing cold and matches it. |
| **GitHub flow** — branching, commits, PRs, labels, releases | **Shared** — one skill, two homes | These are *rules*, not judgment. `github-gitflow`, `create-github-issue` and `new-repo-bootstrap` are the three skills `Link-CodexSkills.ps1` junctions straight out of `wp-github-sop/.claude/skills/`, so both models load the same file. A second copy would rot and, sitting nearer the work, win over the good one. |
| **Notion writes** | **Shared policy, per-model skills** | The *rules* are shared — the Wolfpack Notion SOP, one document — but the skills are not. Codex loads [`wp-notion-write`](skills/wp-notion-write/SKILL.md) from **this** repo; Claude has its own `notion-create-*` skills in `wp-notion-team`. Changing the contract means changing the SOP, not one skill and hoping. |

**Two consequences worth stating.**

**A capability owned by one model does not get a twin in the other's library.** There is no
Claude `research` skill and no Claude `copywriting` skill, and their absence is the design, not
a gap to be closed later. Adding one forks a judgment call into two places that then disagree.

**Owning a job means handing back the ones you do not own.** When Codex is asked to implement
what it just reviewed or researched, it says so and hands the work to Claude; when it disagrees
with Claude it says so plainly with evidence and lets Ry decide, rather than quietly overwriting
(`codex-home/AGENTS.md` §1). The split is only worth anything if it survives the moment it is
inconvenient.

## Two rules that are easy to break

**1. Skills stay thin.** A skill carries Codex-specific procedure and then *cites* the canonical
SOP by path — `c:/wp/wp-github-sop/docs/sop/`, `c:/wp/wp-notion-team/docs/notion-sop/`.

**Copying SOP prose into a skill is a bug.** The copy rots, and because a skill sits nearer the
work than the canonical document, the stale copy wins over the good one. This is the same
reasoning behind junctioning skills instead of copying them.

**2. `codex-home/AGENTS.md` must stay under 32,768 bytes.** Codex truncates instruction files at
`project_doc_max_bytes` **with no warning** — the tail simply never reaches the model, and a
contract whose last section vanished is worse than no contract.

`Sync-CodexAgents.ps1` refuses to publish an oversized file. **Do not raise the limit to get
past the gate** — move the detail into a skill. Current size: 14,883 bytes.

## Changing the contract

Edits here change Codex's behaviour in **every repo on the machine**. Hold a higher bar than
usual: branch, PR, show the diff, get Ry's approval, then publish and re-verify with
`wp-codex-init\scripts\Verify-CodexSetup.ps1`.

## Repo conventions

Wolfpack GitHub SOP, Release-train profile: `main` + `develop` (default). Work lands via
`prefix/issue-number-slug` → PR → squash-merge into `develop`. Issues are labeled
`fixed-on-develop` and stay open until Ry verifies them.
