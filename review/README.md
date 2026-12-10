# Review contract for Codex native GitHub review

Codex's native GitHub review reads house rules from the `## Code Review Rules` section of the
repo's `AGENTS.md`. This folder holds the canonical version of that block. **wp-codex-sop owns
it. Every copy elsewhere is generated from this file and never edited where it lands.**

| File | What it is |
|---|---|
| [`code-review-rules.md`](code-review-rules.md) | The `## Code Review Rules` block, copied verbatim into each repo's `AGENTS.md`. |
| [`tests/check-rules-copy.sh`](tests/check-rules-copy.sh) | Local check that this repo's `AGENTS.md` copy matches the block. |

Facts this rests on, measured in the spike (#61): the rules are read from the **PR head**, each
finding links the rule line it applies, a severity bar written in the block held ("report only P0 and P1" in the spike; the block now also reports P2, because topic 10 needs every P2 surfaced to be filed or accepted), and a review does not need
an environment to run. Without one it cannot run the repo's checks.

## Apply the rules block to a repo

1. Append `code-review-rules.md` unchanged as the **last** section of the repo's `AGENTS.md`. A
   section runs to the next `## ` heading, so anything after it would be read as a rule. A repo
   with no `AGENTS.md` gets one from wp-github-sop's `scripts/retrofit-repo.sh` first.
2. Check the copy is byte-identical (line endings aside):
   ```bash
   cmp <(sed -n '/^## Code Review Rules$/,$p' AGENTS.md | tr -d '\r') \
       <(gh api 'repos/wolfpackdata/wp-codex-sop-public/contents/review/code-review-rules.md?ref=develop' \
           --jq .content | base64 -d | tr -d '\r')
   ```
3. Open the PR. It edits `AGENTS.md`, so it is risk-tiered and labelled `needs-ai-review`. Its
   body links the wp-codex-sop PR the block came from (the block itself makes a change without
   that link a P1). Because rules are read from the PR head, this PR is the first one reviewed
   under them.

To change the rules: edit `code-review-rules.md` here, copy it into this repo's `AGENTS.md`,
run `bash review/tests/check-rules-copy.sh`, open a risk-tiered PR, then re-copy into each repo.

### The fan-out path

The block reaches other repos through the SOP fan-out, as a verbatim copy. **Today that is a
per-repo PR made by hand** with the steps above: wp-github-sop's `retrofit-repo.sh` creates an
`AGENTS.md` only where none exists and never inserts or refreshes a section, so it does not carry
this block yet. Teaching it to do so is wp-github-sop's work, not this repo's.

## The cloud environment setup script

Not shipped yet. A review does not need an environment, so the rules block works without one. A
setup script that lets Codex run a repo's own checks was piloted on 2026-12-09 and is only half
proven; the findings and the work left are in #74.
