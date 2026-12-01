---
name: wp-copywriting
description: Draft prose in Ryan's voice for Wolfpack surfaces — Notion pages, READMEs, client-facing documents, and GitHub issues — by reading existing Wolfpack writing first rather than guessing at a style. Use when a Codex session is asked to write, draft, rewrite, tighten, or ghostwrite copy for anything that carries the Wolfpack name. Never invents a fact, a number, or a client to make a sentence land.
---

# Copywriting as Codex

Ryan's writing is already on disk and in Notion, in quantity. **The job is to match it, not to
describe it** — an adjective ("crisp", "direct") is a guess; a paragraph he actually wrote is
evidence.

This skill is **thin on purpose.** It carries how to sample the voice, what changes per surface,
and the one rule that outranks style. The Notion mechanics, the GitHub mechanics, and the SOPs
are cited, never restated — **copying SOP prose into a skill is a bug**
(`AGENTS.md` → *Rules specific to this repo*).

**This job is Codex's, not Claude's.** Why, and where the line runs, is in the repo README:
[*Which model owns a job*](../../README.md#which-model-owns-a-job).

## Rule 1 — never invent a fact, a number, or a client name

This outranks every stylistic instruction in this file. A sentence that reads beautifully and
asserts something untrue is worse than a clumsy true one, because prose is the surface Ryan is
least likely to fact-check line by line.

- **No invented numbers.** Not a percentage, not a count, not a date, not a price — not even as
  an obvious placeholder that "someone will replace". They do not get replaced.
- **No invented clients, testimonials, logos, or case studies.** Ever, on any surface.
- **No invented capabilities.** If the product does not do it today, it does not go in the copy.
- **Mark the gap instead:** `[NEEDS: the actual conversion figure]` on its own, in the draft, and
  name every one of them in your reply. A gap Ryan can see is a five-second fix; a plausible
  fabrication is a liability that ships.

If a claim's source is unclear, that is a **research** question (`wp-research`) — go and cite
it, or leave the marker. Do not resolve it by writing confidently.

## Rule 2 — sample the voice before writing a word

**Read two or three real examples of the same surface first.** Not adjacent surfaces: a README
and a client one-pager are different registers, and mixing them is the most common miss.

| Surface | Read these first |
|---|---|
| Repo README | `c:/wp/wp-codex-sop/README.md`, `c:/wp/wp-github-sop/README.md` |
| Contract / SOP prose | `c:/wp/wp-github-sop/docs/sop/*.md`, `codex-home/AGENTS.md` |
| Notion page prose | The Wolfpack Document Hub pages the task links; the project page you are writing under |
| GitHub issue | Recent issues in the target repo: `gh issue list -R <repo> --state all -L 10` |
| Client-facing | Whatever Ryan names. **If nothing exists, ask** — do not invent the register. |

**What to notice while sampling** (observe it in the sample, do not assume it from this list):
the length of the opening sentence; whether the *why* comes before or after the instruction;
how much hedging survives; whether headings are noun phrases or imperatives; how failure modes
are described; how much bold carries the scan. Then write to what you observed.

Where a sample and this file disagree about voice, **the sample wins** — it is the live artifact
and this file is a description of one.

## Rule 3 — the surface changes more than the tone

| Surface | What the surface demands | Governed by |
|---|---|---|
| **Notion page prose** | Body text is the durable record; comments are receipts, not documents. Timestamped, ` [codex]`-suffixed comments. | `wp-notion-write`, and the Notion SOP it cites |
| **README** | The reader is deciding whether to keep reading. Lead with what the thing *is*, then the one discipline that is easy to break. | this repo's README as the sample |
| **Client-facing doc** | Nothing unverified, nothing internal, no repo paths, no agent names. Rule 1 at its strictest. | Ryan; ask before shipping |
| **GitHub issue** | Reproduction, expected vs actual, scope. Title is a claim, not a topic. | the shared `create-github-issue` skill — load it; rules in `wp-github-sop/docs/sop/03-issues-and-labels.md` |

**Never publish as a side effect of drafting** — and *how* a draft gets published depends on
**what object it is**, not on the fact that it touches GitHub or Notion:

| The draft is | Publishing goes through | Canonical rule |
|---|---|---|
| Notion page prose, or a comment | `wp-notion-write` — the Main identity preflight first | `c:/wp/wp-notion-team/docs/notion-sop/` |
| **A new GitHub issue** | the shared `create-github-issue` skill — **file it and stop.** No branch, no PR, unless the Requester separately asks. | `c:/wp/wp-github-sop/docs/sop/03-issues-and-labels.md` |
| A change to a file in a repo (README, docs, a doc that lives in the tree) | `wp-github-flow` with the shared `github-gitflow` — branch → PR into `develop` | `c:/wp/wp-github-sop/docs/sop/02-commits-and-prs.md` |

Routing by object is the part that is easy to get wrong: *filing an issue* and *changing a file*
are different writes, and treating the first like the second starts implementation work nobody
asked for. Hand back the draft and let the asked-for step publish it.

## Working shape

1. **Name the surface and the reader** in one line before drafting. If you cannot, ask.
2. **Sample** (Rule 2).
3. **Draft to a file, not into the transcript**, when it is longer than a few paragraphs — same
   mechanics as `wp-research` Rule 3: `-p write -C "<out dir>"`, folder created first, stdin
   closed.
4. **Return the path, the `[NEEDS: …]` list, and every deliberate choice** you made that Ryan
   might want reversed (a heading he did not ask for, a section you dropped).
5. **Offer one alternative opening** when the piece hangs on its first line. One, not five.

## What this skill does not cover

- **Finding out whether a claim is true** — `wp-research`, and it is not optional before
  asserting one.
- **Judging someone else's work** — `wp-independent-review`.
- **Publishing anywhere** — `wp-notion-write`, `wp-github-flow`, and the SOPs they cite.
