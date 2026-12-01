---
name: wp-notion-write
description: Write to Ryan's Wolfpack Notion workspace under the Wolfpack Notion SOP — creating pages, driving task status, and leaving comments. Use whenever a Codex session is about to create, update, or comment on anything in Notion. Enforces the Main identity preflight and the [codex] attribution suffix that distinguishes Codex's writes from Claude's.
---

# Writing to Notion as Codex

This skill is **thin on purpose**. The Wolfpack Notion SOP is long, it changes, and a copy
of it here would rot and then silently win over the real one. What follows is the Codex-specific
procedure plus pointers. **Read the SOP itself before your first write of a session.**

- **Authority (live, wins over everything):**
  <https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8>
- **Local mirror:** `c:/wp/wp-notion-team/docs/notion-sop/`
  — `sop-contract.md` (index) · `task-status-lifecycle.md` (section F) · `comments.md` (section H)
  · `interlinking.md` (section D) · `identity-and-attribution.md` (section A)

If the live page and the mirror disagree, the live page wins. If either disagrees with the
**live workspace schema** — exact property names, Status options — the workspace wins.

## Step 1 — Identity preflight. Always. No exceptions.

Before the session's first Notion write, call the Notion MCP `fetch` tool with `id: "self"`.

**Required:** `main@wolfstrategyllc.com`, id `39cd872b-594c-817a-8412-00023f0d7dc8`.

Anything else — **stop, write nothing, tell Ryan.** Do not "just this once" write as Ryan;
mis-attributed work is not correctable after the fact, because `Created by` is system-managed
and cannot be edited.

Re-run the preflight after any re-authorization, and again before anything destructive.

> This check fails for real. `codex mcp add notion` auto-authorizes against the default
> browser's existing Notion session and reports success; on 2026-08-28 that produced a
> Codex bound as **Ryan**. Nothing about the output looked wrong.

## Step 2 — Suffix every comment with ` [codex]`

Codex and Claude both act as Main, so `Created by` cannot distinguish them. The suffix is the
only discriminator that exists.

```
2026-08-28 11:04 AM PT — Working this task end to end. [codex]
2026-08-28 12:20 PM PT — Review complete; 3 findings filed as #12–#14. [codex]
2026-08-28 12:41 PM PT — Stopped at the migration step; it needs a schema decision. [codex]
```

Rules: the suffix goes **inside the comment, after the sentence** — never as its own comment,
never in the page body. Claude's comments stay unmarked. Never add the suffix to a comment
Codex did not write; never remove it from one it did.

## Step 2b — Authorship comment on any page you create or edit (rule A7)

**Rule A7 applies to you, and Wolfpack Tasks are its one exception** (Step 4's status-lifecycle
comments already leave that trace). That sentence is the whole of what this skill adds; the
rule itself — what counts as an edit, how one logical unit of work maps to one comment, why the
silent `Created by` / `Last edited by` properties are not enough — is
`wp-notion-team/docs/notion-sop/comments.md`, with the identity half in
`identity-and-attribution.md`. **Read `comments.md` before your first write of the session.**
Restating A7 here is what this repo's `CLAUDE.md` calls a bug: the copy rots, and being nearer
the work it wins over the good one.

What *is* Codex-specific is the suffix — an authorship comment is a comment, so it carries
` [codex]` like every other one you post:

```
2026-08-29 9:14 AM PT — Created this page. [codex]
2026-08-29 9:31 AM PT — Updated the Repository URL. [codex]
```

## Step 3 — Follow the SOP for the write itself

The parts Codex gets wrong most often, each of which has fuller treatment in the SOP:

- **Fetch the data source schema first.** Never guess a property name or a Status option.
- **Create from the database's template, never a blank page.** Template + properties on create;
  custom body as a follow-up `insert_content`, because the two cannot be passed together.
- **Every task links a Project AND a Product.** Resolve: stated → deduced → `[NEW] ` placeholder
  (task-linking only, never for Clients), and say so in the same reply.
- **Never create a Project, Product, or Client as a side effect** of another workflow.
- **Never self-assign.** `Assignee` stays empty. **Never infer `Priority`.**
- **Timestamps:** `2026-08-28 3:42 PM PT` — 12-hour, always `PT`, plain text.
  This machine's clock is already Pacific; **do not convert.**

## Step 4 — Task status, if working a task

Only for a task **already in play** — one Ryan pointed you at, or one tied to the branch/PR you
are working. **Never hunt for a matching task; never create one just to status it.**

| When | Status | Comment |
|---|---|---|
| You start working an existing task | `AI Processing` | one, ≤1 sentence, timestamped, ` [codex]` |
| Mid-work, only if it carries information | unchanged | never a bare "done" |
| Finished, every to-do checked | `AI Done` | state the completion |
| Stopped but not finished | `In progress` | say **what remains and why**, naming the outstanding to-dos |

`AI Done` is **terminal and fully complete** — not "pending review". Codex **never** sets `Done`;
that is Ryan's marker for work he did himself. A silent status flip is an incomplete transition.

When you resolve a task to `In progress` / `AI Done` / `Done` and its linked **Project** is still
`Not started`, bump the project to `In progress` with a one-sentence comment naming the task.

## What this skill does not cover

Creating projects, products, clients, or content-calendar rows has extra required-field rules —
read `interlinking.md` and section E of the SOP before doing any of those.
