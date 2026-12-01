#!/usr/bin/env bash
# codex-session-freshness.sh — SessionStart: is the contract this session is about to obey the
# one that is in the repo?
#
# `~/.codex/AGENTS.md` is a **copy**, published from `codex-home/AGENTS.md` by
# `scripts/Sync-CodexAgents.ps1`, and `~/.codex/skills/*` are junctions into `skills/`. A copy
# drifts silently: `git pull` updates the repo and leaves the machine on last week's contract,
# with no error anywhere. Codex adds a SessionStart hook's `additionalContext` to the session, so
# the one moment that can catch it is now — before the session has acted on the stale text.
#
# This is Codex-only and PowerShell-bound, which is why it lives here rather than in the neutral
# layer: the sync script is PowerShell, and Claude Code has no equivalent published copy.
#
# **It never refuses.** A preflight that can block a session start is a preflight that gets
# removed the first morning it is wrong, and drift is a warning, not a violation:
#
#   always exit 0, with the report as SessionStart `additionalContext` JSON — never as prose.
#   Codex parses hook stdout; prose there is "hook returned invalid session start JSON output".
#
# Config:
#   WP_CODEX_SOP_ROOT        this repo's root (default: two levels up from this script)
#   WP_CODEX_PREFLIGHT_DEEP  1 = also run scripts/Verify-CodexSetup.ps1 in wp-codex-init.
#                            Off by default: that script talks to `codex mcp list` and to
#                            GitHub, which is seconds, not milliseconds, and SessionStart is
#                            on the critical path of every single session.
set -uf

WP_CODEX_HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/codex-hook-lib.sh
. "$WP_CODEX_HOOK_DIR/lib/codex-hook-lib.sh"

REPO_ROOT="${WP_CODEX_SOP_ROOT:-$(cd "$WP_CODEX_HOOK_DIR/.." && pwd)}"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME/.codex}"

wp_codex_read_input

OUT=""
add() { if [ -z "$OUT" ]; then OUT="$1"; else OUT="$OUT
$1"; fi; }
note() { add "- $1"; }
# quote TEXT — indent TEXT into the report. Takes an argument rather than reading a pipe: a
# `... | quote` would run the loop in a subshell, where `add` appends to a copy of $OUT that is
# discarded on the next line. The report would simply be missing the detail, silently.
quote() {
  local l
  while IFS= read -r l; do add "    $l"; done <<WP_EOF
$1
WP_EOF
}

drift=0
add "Wolfpack Codex contract check ($(basename "$REPO_ROOT")):"

# --------------------------------------------------------------- 1. the global AGENTS.md copy

PS_EXE=""
for candidate in \
  "/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe" \
  "$(command -v powershell.exe 2>/dev/null || true)" \
  "$(command -v pwsh 2>/dev/null || true)"
do
  if [ -n "$candidate" ] && [ -x "$candidate" ]; then PS_EXE="$candidate"; break; fi
done

SYNC="$REPO_ROOT/scripts/Sync-CodexAgents.ps1"
if [ -z "$PS_EXE" ]; then
  note "AGENTS.md: not checked — no PowerShell on this box. Run \`pwsh $SYNC -Check\` by hand."
elif [ ! -f "$SYNC" ]; then
  note "AGENTS.md: not checked — $SYNC is missing."
else
  # -Check writes nothing and exits non-zero on drift.
  if sync_out="$("$PS_EXE" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$SYNC" -Check 2>&1)"; then
    note "AGENTS.md: in sync with the repo."
  else
    drift=1
    note "AGENTS.md: **DRIFTED** from codex-home/AGENTS.md. This session is reading a stale contract. Fix it before acting on it: \`pwsh $SYNC\`"
    quote "$(printf '%s\n' "$sync_out" | sed -n '1,6p')"
  fi
fi

# --------------------------------------------------------------- 2. the skill junctions

missing=""
if [ -d "$REPO_ROOT/skills" ]; then
  for d in "$REPO_ROOT"/skills/*/; do
    [ -f "$d/SKILL.md" ] || continue
    name="$(basename "$d")"
    if [ ! -f "$CODEX_HOME_DIR/skills/$name/SKILL.md" ]; then
      missing="$missing $name"
    fi
  done
fi
if [ -n "$missing" ]; then
  drift=1
  note "skills: not linked into $CODEX_HOME_DIR/skills —$missing. Codex cannot discover a skill it has no junction to: \`pwsh $REPO_ROOT/scripts/Link-CodexSkills.ps1\`"
else
  note "skills: every skill in this repo is linked into $CODEX_HOME_DIR/skills."
fi

# --------------------------------------------------------------- 3. the deep check, opt-in

if [ "${WP_CODEX_PREFLIGHT_DEEP:-0}" = "1" ]; then
  if root="$(wp_codex_neutral_root)"; then
    VERIFY="$(cd "$root/.." && pwd)/scripts/Verify-CodexSetup.ps1"
    if [ -n "$PS_EXE" ] && [ -f "$VERIFY" ]; then
      if verify_out="$("$PS_EXE" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$VERIFY" -SkipIdentity 2>&1)"; then
        note "setup: Verify-CodexSetup.ps1 green."
      else
        drift=1
        note "setup: Verify-CodexSetup.ps1 reported problems — run it yourself for the detail."
        quote "$(printf '%s\n' "$verify_out" | sed -n '1,10p')"
      fi
    fi
  fi
fi

if [ $drift -eq 0 ]; then
  note "Nothing has drifted. Proceed."
else
  note "One or more of the above are stale. Prefer the repo over the machine copy where they disagree, and re-sync before writing anything that depends on the contract."
fi

wp_codex_say_session_start "$OUT"
exit 0
