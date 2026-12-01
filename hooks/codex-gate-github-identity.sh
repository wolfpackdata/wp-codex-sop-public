#!/usr/bin/env bash
# codex-gate-github-identity.sh — Codex adapter for the C-15.4 GitHub identity gate.
#
# PreToolUse. The rule (ruling C-15.4, Ry 2026-09-02) has two ends:
#
#   under `-p review`          `gh api user --jq .login` MUST be main-wolfpack
#   under every other profile  it must NOT be
#
# Both ends are the same script — wp-codex-init `hooks/gate-github-identity.sh`, selected with
# `WP_HOOK_GH_ROLE`. This adapter's only job is to say **which end this session is on**, and
# then normalise the event so the gate can see the command at all.
#
# ---------------------------------------------------------------------------------------------
# How the role is decided, and the one seam that is not yet verified
# ---------------------------------------------------------------------------------------------
# A Codex hook event carries no profile name. There is no `profile` field in any of the twelve
# hook input schemas (measured against codex-cli 0.152.1). So the role is inferred, from four
# signals in decreasing order of directness:
#
#   1. WP_HOOK_GH_ROLE already set        — an explicit answer always wins.
#   2. --role <implementer|reviewer>      — passed by the `hooks.json` entry, for a box that
#                                           wants to state it rather than infer it.
#   3. GH_CONFIG_DIR visible to this hook and pointing at the reviewer's config directory.
#      Under `-p review` the profile sets that variable for the commands Codex runs
#      (`~/.codex/review.config.toml`, `[shell_environment_policy.set]`). **Whether a hook
#      process inherits `shell_environment_policy` is NOT verified** — it could not be measured
#      without enabling a hook, which is Ry's call, one hook at a time (Stop 7a). If it does,
#      this signal is exact; if it does not, it simply never fires and signal 4 answers.
#   4. The working directory is inside a `.code-review-runs/` folder. This is not a heuristic
#      about names: the SOP *requires* the reviewer to be launched with `-C "<run folder>"`
#      (`wp-github-sop` → `docs/sop/runbooks/ai-review.md` §2), and that folder is the
#      reviewer's only writable location. An ordinary session is never rooted there.
#
# Falling through all four gives `implementer`, which is the common case and the safe one: it
# demands the human's own login and refuses the reviewer's. The cost of getting it wrong in that
# direction is a false refusal on a review run, which is visible and recoverable; the cost of
# the other direction is a review silently posted under the wrong account, which is not.
#
# What Stop 7a's sign-off should check for this hook specifically: run one real review with the
# hook enabled and confirm it does **not** refuse. If it does, add `--role reviewer` to the
# review-profile entry in `hooks.json` and the seam is closed by configuration.
#
#   allow  exit 0
#   refuse exit 2 + one line on stderr
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

REVIEWER_GH_DIR="${WP_CODEX_REVIEWER_GH_DIR:-$HOME/.codex/gh-reviewer}"
REVIEWER_DIR_RE='[.]codex[/\]+gh-reviewer'
RUN_FOLDER_RE='[.]code-review-runs[/\]'

role=""
while [ $# -gt 0 ]; do
  case "$1" in
    --role) role="${2-}"; shift 2 || break ;;
    --role=*) role="${1#--role=}"; shift ;;
    *) shift ;;
  esac
done

# 1. an explicit answer in the environment wins over anything inferred
[ -n "${WP_HOOK_GH_ROLE:-}" ] && role="$WP_HOOK_GH_ROLE"

GATE="$(wp_codex_require_neutral gate-github-identity.sh)" || exit "${WP_HOOK_DENY_EXIT:-2}"
wp_codex_read_input

if [ -z "$role" ]; then
  # 3. the reviewer's config directory, if this hook can see it at all
  if [ -n "${GH_CONFIG_DIR:-}" ] && wp_codex_match "$GH_CONFIG_DIR" "$REVIEWER_DIR_RE"; then
    role="reviewer"
  fi
fi

if [ -z "$role" ]; then
  # 4. the run folder the SOP always launches the reviewer in
  cwd="$(wp_codex_workdir || printf '')"
  if [ -n "$cwd" ] && wp_codex_match "$cwd" "$RUN_FOLDER_RE"; then
    role="reviewer"
  fi
fi

[ -n "$role" ] || role="implementer"

export WP_HOOK_GH_ROLE="$role"
if [ "$role" = "reviewer" ] && [ -z "${GH_CONFIG_DIR:-}" ]; then
  # Tell the gate to ask GitHub through the reviewer's config directory. The gate sets it for
  # that one `gh` invocation with `env`; nothing here exports GH_CONFIG_DIR, because an export
  # would hand the reviewer's credential to everything else the hook and its children run.
  export WP_HOOK_GH_PROBE_CONFIG_DIR="$REVIEWER_GH_DIR"
fi

wp_codex_run_neutral "$GATE" "$(wp_codex_shell_event)"
