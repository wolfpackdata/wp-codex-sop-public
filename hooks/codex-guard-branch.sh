#!/usr/bin/env bash
# codex-guard-branch.sh — Codex adapter for the model-neutral branch guard.
#
# PreToolUse. Normalise the event, hand it to wp-codex-init `hooks/guard-branch.sh`, exit with
# that script's verdict. **No decision is taken here** — if this file ever grows an opinion about
# branches, the two models have started to drift and the drift will be invisible.
#
#   allow  exit 0
#   refuse exit 2 + one line on stderr  (Codex blocks a PreToolUse hook on 2, same as Claude Code)
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

GUARD="$(wp_codex_require_neutral guard-branch.sh)" || exit "${WP_HOOK_DENY_EXIT:-2}"
wp_codex_read_input
wp_codex_run_neutral "$GUARD" "$(wp_codex_shell_event)"
