#!/usr/bin/env bash
# codex-session-preflight.sh — Codex adapter for the model-neutral SessionStart preflight.
#
# The neutral `session-preflight.sh` publishes the session id, prunes stale state, and prints
# what the session still owes before it may write. **It prints that as prose**, because Claude
# Code takes a SessionStart hook's plain stdout straight into the session context.
#
# Codex does not. It parses a hook's stdout as JSON and answers prose with "hook returned invalid
# session start JSON output" (PR #30, finding PR30-001, raised against the sibling freshness
# hook; the same trap catches this one, which is why the fix is an adapter rather than one
# script's output line). So the neutral script's stdout is wrapped as `additionalContext`, which
# is where Codex puts text meant for the model.
#
# Everything else is the neutral script's: this adapter takes no decision and can only pass its
# exit code along. The preflight never refuses.
#
#   always exit 0
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

# Not a gate, so a missing neutral script is a notice rather than a refusal: blocking a session
# start over it would be the preflight doing the one thing it must never do.
if ! PREFLIGHT="$(wp_codex_require_neutral session-preflight.sh 2>/dev/null)"; then
  wp_codex_say_session_start "Wolfpack hooks: the model-neutral scripts were not found, so no session preflight ran. Clone wolfpackdata/wp-codex-init-public beside this repo, or set WP_HOOK_NEUTRAL_ROOT."
  exit 0
fi

wp_codex_read_input
out="$(printf '%s' "$WP_CODEX_INPUT" | bash "$PREFLIGHT" 2>/dev/null || true)"
wp_codex_say_session_start "$out"
exit 0
