---
name: wp-research
description: Investigate a question for Ryan and report with a citation and a confidence level on every claim, plus an explicit list of what could not be determined. Use when a Codex session is asked to research, investigate, compare options, read docs or source to answer a question, or give a second opinion on a technical choice. Writes the report to a file and returns a pointer; it does not implement what it recommends.
---

# Research as Codex

Codex is Ryan's **second opinion, not his second pair of hands** (`~/.codex/AGENTS.md` §1).
Research is where that pays: a model with no stake in the answer reads the sources and says
plainly what it found — and what it did not.

This skill is **thin on purpose.** It carries the three rules that make a research report usable
and the mechanics of running one on this machine. Everything else — the GitHub SOP, the Notion
SOP, how to write the prose — lives elsewhere and is cited, never restated. **Copying SOP prose
into a skill is a bug** (`AGENTS.md` → *Rules specific to this repo*).

**This job is Codex's, not Claude's.** Why, and where the line runs, is in the repo README:
[*Which model owns a job*](../../README.md#which-model-owns-a-job). Read it before assuming a
request is yours.

## Rule 1 — every claim carries a citation and a confidence level

Two facts travel with each claim: **where it came from** and **how sure you are**. A report
without both is an opinion wearing a report's clothes.

**Mark the provenance of every claim, and never blur the two:**

| Marker | Means |
|---|---|
| `[read]` | You opened the source and it says this. Cite it: `file:line`, a URL, or a command and its output. |
| `[inferred]` | You concluded this from what you read. Say from what, in the same sentence. |

**State a confidence level — High / Medium / Low — and the reason for it**, not just the word.
"Medium — one source, and it is a 2024 blog post" is useful; a bare "Medium" is not.

**A claim you cannot cite is not a finding.** It is a hypothesis: label it as one and move it
into Rule 2's section. Speculation reported as fact is what makes a researcher ignorable — the
same reasoning that governs findings in `wp-independent-review`.

## Rule 2 — "What I could not determine" is a required section

**Silence reads as certainty.** A report that omits its gaps is read as a report that has none,
and that is the failure mode that costs Ryan a decision.

The section is **never empty and never omitted**. For each gap, say what you tried:

```
## What I could not determine

- Whether <X> holds on macOS — no STEV access from this box, and the docs do not say.
  Tried: the vendor docs, the changelog, `--help`. Someone must run <exact command> on STEV.
- The real cost of <Y> — the pricing page gives per-seat only; volume terms are on request.
```

If everything genuinely resolved, say so **with what you checked**, so the reader can tell a
thorough sweep from an incurious one.

Pair it with an **Open questions** list when the gaps are decisions rather than facts — a
question for Ryan is not a gap in the research, it is the research working.

## Rule 3 — output to a file, return a pointer

**A research dump does not belong in a chat transcript.** It is long, it is referenced later,
and a transcript is neither searchable nor citable. Write the report; return the path plus a
summary of at most a few lines.

**The profile decides whether you can write at all** (`wp-codex-init` `docs/07`, and the
profile files in `~/.codex/`):

| Profile | Sandbox | Use it for |
|---|---|---|
| `-p research` | **read-only** — you cannot create the file yourself | Reading and reporting to stdout; the **caller** redirects into a file. |
| `-p write -C "<out dir>"` | workspace-write, rooted at `-C`, **no network** | Producing the file yourself. The out dir is then your **only** writable location. |

**Neither profile installs anything.** `-p write` is offline by design (`wp-codex-init` docs/07), so
`uv sync`, `pip install`, and `dbt deps` fail under it. Research that needs to *run* a suite is
review-shaped work — it belongs under `-p review` in a `repo-copy/`.

The `-C` quarantine is the same mechanism the review stage uses — pointing the working directory
at the output folder makes everything above it readable and unwritable
(`wp-github-sop/docs/sop/runbooks/ai-review.md` §2). Create the folder first; `-C` cannot.

**This machine's shell is Windows PowerShell 5.1** (`~/.codex/AGENTS.md` §6), and the CLI lives
at a hash-versioned path that is not on `PATH` — resolve it, never hardcode it:

```powershell
$codex = & c:\wp\wp-codex-init\scripts\Resolve-CodexCli.ps1 -Quiet
$out   = "scratch/research/{0}-<slug>" -f (Get-Date -Format 'yyyyMMdd-HHmm')  # scratch/ is git-ignored here
New-Item -ItemType Directory -Path $out -Force | Out-Null
'' | & $codex exec -p write -C $out "Use the wp-research skill. <question>. The repository root is three levels above your working directory: read it, never write it. Write report.md here."
```

The equivalent in Git Bash, which is also on this box:

```bash
OUT="scratch/research/$(date +%Y%m%d-%H%M)-<slug>"
mkdir -p "$OUT"
codex exec -p write -C "$OUT" "Use the wp-research skill. <question>. The repository root is
three levels above your working directory: read it, never write it. Write report.md here." < /dev/null
```

- **Close stdin, and use the form your shell actually supports.** `codex exec` blocks forever on
  an open stdin (`~/.codex/AGENTS.md` §6); `< /dev/null` is the Bash form, and PowerShell 5.1
  **cannot parse it at all** — `<` is a reserved operator there — so piping an empty string is the
  PowerShell close (`wp-codex-init` `docs/06-troubleshooting.md`).
- **Never commit a research report as a side effect.** Write to a git-ignored path (`scratch/`
  here) or outside the repo; if Ryan wants it in the tree, that is a PR of its own under the
  GitHub SOP, like any other change.
- **Research never edits what it researches.** If the investigation turns up a fix, report the
  fix — filing or implementing it is a separate, asked-for job.

## Shape of the report

Lead with the answer. Ryan reads the top and stops when he has what he needs.

1. **Answer** — one paragraph. The recommendation, and the one reason it wins.
2. **Evidence** — the claims, each `[read]` / `[inferred]`, cited, with confidence.
3. **Options considered and rejected** — with the reason each lost. A comparison with one
   survivor and no corpses is not a comparison.
4. **What I could not determine** (Rule 2) and **Open questions**.
5. **Sources** — every file, URL, and command, so the sweep is reproducible.

## What this skill does not cover

- **Writing the prose well** — `wp-copywriting`.
- **Reviewing a PR** — `wp-independent-review`; a review is a verdict on a diff, not a report.
- **Anything that touches GitHub or Notion** — `wp-github-flow` and `wp-notion-write` first,
  and their identity preflights are not optional.
