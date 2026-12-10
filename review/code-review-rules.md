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
