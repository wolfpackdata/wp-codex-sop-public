#!/usr/bin/env bash
# codex-attribution-lint.sh — Stop: did everything this session posted carry the `[codex]` mark?
#
# ---------------------------------------------------------------------------------------------
# Why this hook exists on the Codex side only
# ---------------------------------------------------------------------------------------------
# Codex and Claude both act in Notion as **Main** and both act on GitHub through a human's or the
# reviewer's credential, so the platforms' own authorship fields cannot tell the two agents
# apart. Provenance is carried in the content instead: **Codex prefixes every GitHub post and
# suffixes every Notion comment with `[codex]`; Claude's are unmarked** (`AGENTS.md`,
# wp-codex-init `docs/03`, `docs/05 §4`).
#
# That makes the invariant asymmetric in a way the *mechanism* must not mirror: Codex's correct
# behaviour is an action, so it can be forgotten; Claude's correct behaviour is the absence of a
# marker, and absence cannot be forgotten. The same lint on the Claude side would have nothing to
# check and would always pass — worse than no hook, because a guardrail that has never once
# refused is indistinguishable from a broken one (wp-codex-init `docs/08 §6`).
#
# ---------------------------------------------------------------------------------------------
# It fails OPEN, and the identity gates fail closed. That difference is deliberate.
# ---------------------------------------------------------------------------------------------
# An identity gate that cannot tell must refuse: the mistake it prevents is unrepairable
# (`Created by` cannot be edited; a review posted under the wrong account cannot be un-posted).
# A missing `[codex]` marker is repairable — edit the comment — and this lint runs at Stop, where
# refusing means the session cannot finish. So when the transcript cannot be read, or a post's
# shape is not recognised, this hook says so on stdout and exits 0. The one thing it must never
# do is hold a session hostage to its own blind spot.
#
#   exit 0  nothing to say, or something to say that is not worth blocking. Anything said goes
#           out as `{"systemMessage": …}` JSON — **not prose.** Codex parses a Stop hook's stdout
#           and answers prose with "hook returned invalid stop hook JSON output", so a hook
#           written to Claude Code's habit of printing a sentence fails on every clean run
#           (PR #30, finding PR30-001). A clean stop prints nothing at all, which is valid on
#           both hosts.
#   exit 2  an unmarked post was found — Codex is asked to go back and fix it. `stop_hook_active`
#           suppresses this: a Stop hook that blocks the stop it was called for a second time is
#           a loop, and Codex sets that flag precisely so a lint can tell.
#
# **A body it cannot see is not a body it may accuse.** The SOP's own review submission is
# `gh api -X POST …/reviews --input review.json` — the `[codex]` prefix is inside the file, not on
# the command line, so searching the command finds nothing. Blocking there would fire on the
# reviewer's primary workflow, every time, for being compliant (PR #30, finding PR30-002). Those
# posts are counted as *unverifiable* and reported without blocking.
#
# Config:
#   WP_CODEX_ATTRIBUTION_MARK   default `[codex]`
#   WP_CODEX_ATTRIBUTION_WARN   1 = never exit 2, report only
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

MARK="${WP_CODEX_ATTRIBUTION_MARK:-[codex]}"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME/.codex}"

wp_codex_read_input

transcript="$(wp_codex_field transcript_path transcriptPath || printf '')"
session="$(wp_codex_field session_id sessionId || printf '')"
stop_active="$(wp_codex_extract "$WP_CODEX_INPUT" stop_hook_active | sed -n 1p)"

say() { wp_codex_say_system "wp-hooks: $1"; }

# The transcript is the only record of what the session posted. Locate it, or say why not.
if [ -n "$transcript" ]; then
  transcript="$(printf '%s' "$transcript" | sed -e 's|^file:///||' -e 's|\\|/|g')"
fi
if [ -z "$transcript" ] || [ ! -f "$transcript" ]; then
  found=""
  if [ -n "$session" ] && [ -d "$CODEX_HOME_DIR/sessions" ]; then
    found="$(find "$CODEX_HOME_DIR/sessions" -type f -name "rollout-*$session*.jsonl" 2>/dev/null | sed -n 1p)"
  fi
  transcript="$found"
fi
if [ -z "$transcript" ] || [ ! -f "$transcript" ]; then
  say "attribution lint: no readable transcript for this session, so nothing could be checked. Confirm by hand that every GitHub post and Notion comment carries $MARK."
  exit 0
fi

# --------------------------------------------------------------- what counts as a post
#
# Only two record shapes are read, and deliberately not the whole file: a Codex rollout's first
# line embeds the base instructions and AGENTS.md, and those contain *example* `gh pr edit`
# command lines. A lint that grepped the file whole would refuse on the session's own contract.
#
#   CommandExecution / exec records  -> the argv or `cmd` of a shell command the session RAN
#   MCP tool-call records            -> a Notion comment's text
#
# `gh` writes that carry a body are the GitHub posts: a comment, a review, an issue or PR body.
# `gh pr edit --add-label` is a write but carries no prose, so there is nothing to attribute.

unmarked=0
unverifiable=0
report=""
notes=""

add() { unmarked=$((unmarked + 1)); report="$report
  - $1"; }
addnote() { unverifiable=$((unverifiable + 1)); notes="$notes
  - $1"; }

contains_mark() { case "$1" in *"$MARK"*) return 0 ;; *) return 1 ;; esac; }

# body_is_elsewhere CMD — true when the post's text comes from a file, so the command line
# cannot carry the marker and its absence proves nothing.
body_is_elsewhere() {
  case "$1" in
    *--input*|*--body-file*) return 0 ;;
    *) return 1 ;;
  esac
}

# gh_posts CMD — true when CMD is a body-bearing `gh` write, in either the flag or the api form.
#
# `gh` must be a word of its own: a bare substring test matched "high " inside a PowerShell
# script. And a `gh api` call is a post only when it WRITES — `gh api …/reviews --jq …` is the
# reviewer reading reviews, and counting it refused 32 of 65 real sessions on MENTAT (#32,
# 2026-09-16). `gh api` writes when the method says so, or when it is given fields or an input
# file without an explicit GET (gh switches the default method to POST for those).
#
# Each `;` / `|` / `&` segment is judged on its own, so a flag elsewhere in a multi-statement
# script (PowerShell's `-f` format operator, say) is not read as a field of the `gh` call.
gh_posts() {
  local seg
  while IFS= read -r seg; do
    gh_segment_posts "$seg" && return 0
  done <<WP_EOF
$(printf '%s' "$1" | tr ';|&' '\n\n\n')
WP_EOF
  return 1
}

gh_segment_posts() {
  local c="$1" wb='(^|[^[:alnum:]_.-])gh[[:space:]]'
  wp_codex_match "$c" "$wb" || return 1
  if wp_codex_match "$c" "${wb}+(pr|issue)[[:space:]]+(comment|review|create)([[:space:]]|\$)"; then
    return 0
  fi
  wp_codex_match "$c" "${wb}+api([[:space:]]|\$)" || return 1
  local writes=0
  if wp_codex_match "$c" '(-X[[:space:]]*|--method[[:space:]=]+)(POST|PATCH|PUT)'; then
    writes=1
  elif wp_codex_match "$c" '[[:space:]](-f|-F|--field|--raw-field|--input)([[:space:]=]|$)' \
    && ! wp_codex_match "$c" '(-X[[:space:]]*|--method[[:space:]=]+)GET'; then
    writes=1
  fi
  [ $writes -eq 1 ] || return 1
  case "$c" in
    *"body="*|*"--input"*|*"/reviews"*|*"/comments"*) return 0 ;;
  esac
  return 1
}

# gh_command_text LINE — every shell command a record ran, one per line. A CommandExecution
# record carries `command` at the top level; under code mode it is JavaScript inside the record's
# `input` string, where the scanner cannot see keys, so that string is decoded and scanned in a
# second pass — the same two passes notion_comment_text makes (PR45-001).
gh_command_text() {
  local found js
  found="$(wp_codex_extract "$1" command cmd)"
  if [ -z "$found" ]; then
    js="$(wp_codex_extract "$1" input | sed -n 1p)"
    [ -n "$js" ] && found="$(wp_codex_extract "$js" command cmd)"
  fi
  printf '%s' "$found"
}

# notion_comment_text LINE — the text of the comment a tool-call record posted, one per line.
# The record's `result` is cut off first: it is what Notion answered, and its `content` array is
# not the comment. Under code mode the call is JavaScript inside the record's `input` string, where
# the scanner cannot see keys, so that string is decoded and scanned in a second pass.
notion_comment_text() {
  local rec="${1%%\"result\":*}" found js
  found="$(wp_codex_extract "$rec" markdown content)"
  if [ -z "$found" ]; then
    js="$(wp_codex_extract "$rec" input | sed -n 1p)"
    [ -n "$js" ] && found="$(wp_codex_extract "$js" markdown content)"
  fi
  printf '%s' "$found"
}

while IFS= read -r line; do
  case "$line" in
    *CommandExecution*|*exec_command*|*custom_tool_call*)
      while IFS= read -r c; do
        [ -n "$c" ] || continue
        gh_posts "$c" || continue
        if contains_mark "$c"; then continue; fi
        if body_is_elsewhere "$c"; then
          addnote "GitHub post whose body came from a file, so the marker could not be checked: $(printf '%s' "$c" | cut -c1-140)"
          continue
        fi
        add "GitHub post without $MARK: $(printf '%s' "$c" | cut -c1-140)"
      done <<WP_EOF
$(gh_command_text "$line")
WP_EOF
      ;;
  esac

  # A Notion comment is a TOOL CALL that names a create-comment tool — never merely a line that
  # mentions Notion and comments. Codex injects its skills and AGENTS.md as `message` items, and
  # those are full of both words: matching on the words alone reported 380 "unmarked comments"
  # for a session that posted nothing, and refused its stop (#32, MENTAT 2026-09-16).
  #   "type":"McpToolCall"       the direct MCP call, as a rollout records it (measured)
  #   "type":"custom_tool_call"  code mode: JavaScript calling tools.<notion comment tool>(…)
  #   "type":"mcp_tool_call…     the older begin/end event shape
  case "$line" in
    *'"type":"McpToolCall"'*|*'"type":"custom_tool_call"'*|*'"type":"mcp_tool_call'*) ;;
    *) continue ;;
  esac
  case "$line" in
    *notion*)
      case "$line" in
        *create-comment*|*create_comment*|*createComment*) ;;
        *) continue ;;
      esac
      while IFS= read -r t; do
        [ -n "$t" ] || continue
        if ! contains_mark "$t"; then
          add "Notion comment without $MARK: $(printf '%s' "$t" | cut -c1-140)"
        fi
      done <<WP_EOF
$(notion_comment_text "$line")
WP_EOF
      ;;
  esac
done < "$transcript"

if [ $unmarked -eq 0 ]; then
  # A clean stop says nothing. Silence is the one output both hosts accept unconditionally, and a
  # lint that congratulates itself on every turn is noise the operator learns to scroll past.
  if [ $unverifiable -gt 0 ]; then
    say "attribution lint: no unmarked post found. $unverifiable post(s) sent their body from a file (--input / --body-file), so the marker could not be checked from the transcript. Not a finding — just what this lint cannot see:$notes"
  fi
  exit 0
fi

msg="attribution lint: $unmarked post(s) this session made are missing the $MARK marker. Codex's writes must be distinguishable from Claude's; both act as Main in Notion and under a human credential on GitHub, so the marker is the only thing that says which agent wrote it. Go back and edit them:$report"

if [ "${WP_CODEX_ATTRIBUTION_WARN:-0}" = "1" ] || [ "$stop_active" = "true" ]; then
  say "$msg"
  exit 0
fi

printf 'wp-hooks: %s\n' "$msg" >&2
exit "${WP_HOOK_DENY_EXIT:-2}"
