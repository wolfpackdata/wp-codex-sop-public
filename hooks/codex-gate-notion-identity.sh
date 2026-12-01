#!/usr/bin/env bash
# codex-gate-notion-identity.sh — Codex adapter for the model-neutral Notion identity gate.
#
# PreToolUse on the Notion MCP tools. This adapter passes the event through **unchanged**, and
# that is the whole point of measuring before writing: the neutral gate reads only `tool_name`
# and `session_id`, both of which Codex spells exactly as Claude Code does, and it matches the
# tool by `*notion*` rather than by a host-specific prefix. There is nothing to translate.
#
# The one thing it tells the neutral gate is which host it is (`WP_HOOK_HOST=codex`, set by
# wp_codex_run_neutral): the wrong-identity denial names the re-authorisation command, and that
# is `codex mcp logout notion` + `codex mcp login notion` on this host, not the Claude CLI's
# (#35, PR33-004; the text itself lives in wp-codex-init, #68). Still nothing is translated —
# stderr comes from the neutral script, verbatim.
#
# It exists anyway, rather than pointing `hooks.json` straight at the neutral script, for two
# reasons that are worth one file:
#   * it resolves where the neutral scripts live, so `hooks.json` carries one path shape for all
#     four gates instead of two;
#   * a missing neutral script REFUSES here instead of being a `hooks.json` entry that names a
#     path Codex cannot execute — which Codex reports once and then leaves the session ungated.
#
#   allow  exit 0
#   refuse exit 2 + one line on stderr
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

GATE="$(wp_codex_require_neutral gate-notion-identity.sh)" || exit "${WP_HOOK_DENY_EXIT:-2}"
wp_codex_read_input
wp_codex_run_neutral "$GATE" "$WP_CODEX_INPUT"
