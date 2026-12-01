# codex-hook-lib.sh — the Codex side of the Wolfpack hook layer.
#
# Sourced, never executed. This file holds the ONE thing that is genuinely Codex-specific:
# turning a Codex hook event into the shape the model-neutral scripts already read. Every
# guardrail *decision* lives in wp-codex-init `hooks/`; nothing here decides anything.
#
# Why an adapter is needed at all, when the two hosts otherwise agree
# ------------------------------------------------------------------
# Measured on AKASHA 2026-09-03, codex-cli 0.152.1. The payload keys are identical —
# `session_id`, `cwd`, `hook_event_name`, `tool_name`, `tool_input`, `transcript_path` — and so
# is the refusal convention (`exit 2` + one line on stderr). What is NOT settled is the shape of
# `tool_input` for a shell call, and there are two candidates from two different layers:
#
#   the hook contract      tool_name "Bash"   tool_input {"command": "git commit -m x"}
#                          — the published reference: "Unified exec (`exec_command`) … Match as
#                            `Bash`", "`Bash` and `apply_patch` use `tool_input.command`"
#                            <https://learn.chatgpt.com/docs/hooks>
#
#   the model-facing call  tool_name "exec"   tool_input "const r = await tools.exec_command(
#                                                {\"cmd\":\"git commit -m x\", ...}); ..."
#                          — what a real session's rollout records, with `code_mode_host` on
#                            (stable and on by default)
#
# The published contract is authoritative for hooks; Codex normalises between the two before a
# hook sees anything. **Which one actually arrives could not be verified**, because verifying it
# requires a hook that runs, and enabling one is Ry's call — one at a time, with a sign-off
# (Stop 7a). See wp-codex-init `docs/08 §3`.
#
# So this file covers BOTH and asserts NEITHER. If the documented shape arrives, the normaliser
# is effectively a rename and costs a few milliseconds. If the code-mode shape ever arrives, the
# fallback is what keeps the guard from asking for `command`, being told there is none, and
# allowing the commit — **the guard answering "allow" because it could not see the write**, which
# is the failure shape wp-codex-init `docs/08 §5` names as the one to hunt for.
#
# Covering both costs one function. Guessing wrong costs a guardrail that silently does nothing.
#
# Portability floor is the same as the neutral layer: bash 3.2, and no `jq` (not on the PATH of
# a stock Git Bash). Everything here is awk, sed and bash builtins.

# --------------------------------------------------------------------------- neutral scripts

# wp_codex_neutral_root — print the directory holding the model-neutral scripts.
#
# Resolution order, first hit wins:
#   1. $WP_HOOK_NEUTRAL_ROOT           — set it when the clone is somewhere else
#   2. a sibling clone of wp-codex-init next to this repo
#   3. the documented AKASHA / STEV paths
wp_codex_neutral_root() {
  local here candidate
  if [ -n "${WP_HOOK_NEUTRAL_ROOT:-}" ]; then
    printf '%s' "$WP_HOOK_NEUTRAL_ROOT"; return 0
  fi
  here="$(cd "$WP_CODEX_HOOK_DIR/.." && pwd)"
  for candidate in \
    "$(dirname "$here")/wp-codex-init/hooks" \
    "c:/wp/wp-codex-init/hooks" \
    "/c/wp/wp-codex-init/hooks" \
    "$HOME/wp/wp-codex-init/hooks"
  do
    if [ -f "$candidate/lib/wp-hook-lib.sh" ]; then printf '%s' "$candidate"; return 0; fi
  done
  return 1
}

# wp_codex_require_neutral SCRIPT — print the path to one neutral script, or explain and
# return 1. Callers write `X="$(wp_codex_require_neutral y.sh)" || exit "${WP_HOOK_DENY_EXIT:-2}"`.
#
# It returns rather than exits **because it is called inside a command substitution**, and an
# `exit` there ends the subshell, not the hook: the caller would carry on with an empty path,
# run `bash ""`, and hand the host a 127 — which for a PreToolUse hook is a *non-blocking* error,
# so the tool call proceeds. A gate whose implementation has gone missing would have allowed the
# very thing it exists to refuse. The refusal exit code has to be raised by the script itself.
#
# The SessionStart adapter, which is not a gate, calls wp_codex_neutral_root directly and
# carries on without it.
wp_codex_require_neutral() {
  local root path
  if ! root="$(wp_codex_neutral_root)"; then
    printf 'wp-hooks: refused: the model-neutral hook scripts were not found. They live in wolfpackdata/wp-codex-init-public at hooks/; clone it beside this repo or set WP_HOOK_NEUTRAL_ROOT to its hooks/ directory. A gate that cannot find its implementation refuses rather than allowing.\n' >&2
    return 1
  fi
  path="$root/$1"
  if [ ! -f "$path" ]; then
    printf 'wp-hooks: refused: %s is missing from the model-neutral hooks at %s. A gate that cannot find its implementation refuses rather than allowing.\n' "$1" "$root" >&2
    return 1
  fi
  printf '%s' "$path"
}

# --------------------------------------------------------------------------- reading the event

wp_codex_read_input() { WP_CODEX_INPUT="$(cat)"; }

# A single quote, built from its octal code so that neither this file nor the awk program below
# ever has to contain one. \047 is portable to every printf these scripts can meet.
WP_CODEX_SQ="$(printf '\047')"

# wp_codex_extract TEXT KEY [KEY...] — print every value bound to one of KEYS in TEXT, one per
# line. A value may be a quoted string or an array of quoted strings (joined with spaces, which
# is how a `["powershell.exe","-Command","git commit"]` argv reads back as a command line).
#
# A scanner rather than a regex, for the same reason the neutral library uses one: the values
# here are arbitrary shell and JavaScript text full of quotes, braces and colons, and a regex
# over that reports whatever the text happens to look like. Keys are recognised only OUTSIDE
# strings, so `cmd` appearing inside a command's own text cannot be mistaken for a key — which
# is what makes it safe to run this over the raw event first and over the decoded `tool_input`
# second without the two passes contaminating each other.
#
# Both quote characters are accepted, because the JavaScript Codex generates is not obliged to
# use JSON's. The single quote reaches awk through -v rather than being written literally, so
# this program never needs a quote-escaping dance inside a shell single-quoted string.
wp_codex_extract() {
  local text="$1"; shift
  printf '%s' "$text" | awk -v keys="$*" -v SQ="$WP_CODEX_SQ" '
    function isident(c) { return (c ~ /[A-Za-z0-9_$]/) }

    function readstr(   q, s, ch, e) {
      q = substr(buf, i, 1); i++; s = ""
      while (i <= n) {
        ch = substr(buf, i, 1)
        if (ch == "\\") {
          e = substr(buf, i + 1, 1)
          if      (e == "n") s = s "\n"
          else if (e == "t") s = s "\t"
          else if (e == "r") s = s "\r"
          else if (e == "u") { s = s substr(buf, i, 6); i += 4 }
          else s = s e
          i += 2; continue
        }
        if (ch == q) { i++; break }
        s = s ch; i++
      }
      return s
    }

    function emitval(   c, v, first) {
      while (i <= n && substr(buf, i, 1) ~ /[ \t\r\n]/) i++
      c = substr(buf, i, 1)
      if (c == "\"" || c == SQ) { print readstr(); return }
      if (c == "[") {
        i++; v = ""; first = 1
        while (i <= n) {
          while (i <= n && substr(buf, i, 1) ~ /[ \t\r\n,]/) i++
          c = substr(buf, i, 1)
          if (c == "]" || c == "") { i++; break }
          if (c == "\"" || c == SQ) {
            if (first) { v = readstr(); first = 0 } else { v = v " " readstr() }
            continue
          }
          i++
        }
        if (v != "") print v
        return
      }
      # A bare literal: true, false, null, a number. `stop_hook_active` is one of these, and a
      # scanner that only understood quoted values would report it as absent — which would have
      # made the Stop lint block a second time on the very stop it had already blocked once.
      v = ""
      while (i <= n && substr(buf, i, 1) !~ /[,}\]\r\n \t]/) { v = v substr(buf, i, 1); i++ }
      if (v != "") print v
    }

    BEGIN { nk = split(keys, K, " "); for (j = 1; j <= nk; j++) want[K[j]] = 1 }
    { buf = (NR == 1 ? $0 : buf "\n" $0) }
    END {
      n = length(buf); i = 1
      while (i <= n) {
        c = substr(buf, i, 1)
        if (c == "\"" || c == SQ) {
          s = readstr()
          j = i; while (j <= n && substr(buf, j, 1) ~ /[ \t\r\n]/) j++
          if (substr(buf, j, 1) == ":" && (s in want)) { i = j + 1; emitval() }
          continue
        }
        if (isident(c)) {
          s = ""
          while (i <= n && isident(substr(buf, i, 1))) { s = s substr(buf, i, 1); i++ }
          j = i; while (j <= n && substr(buf, j, 1) ~ /[ \t\r\n]/) j++
          if (substr(buf, j, 1) == ":" && (s in want)) { i = j + 1; emitval() }
          continue
        }
        i++
      }
    }'
}

# wp_codex_match TEXT ERE — bash's own regex match.
#
# NOT `printf … | grep -q`: on MSYS, `grep -q` stops reading as soon as it matches and the write
# end of the pipe takes the signal, which reports `Aborted` and can return the wrong answer
# (measured on AKASHA 2026-09-03, wp-codex-init `docs/08 §9`). A guardrail that can answer
# wrongly under a shell quirk is worse than no guardrail, because the wrong answer is "allow".
#
# The pattern must be unquoted inside [[ ]]: bash 3.2 treats a quoted pattern as a literal.
wp_codex_match() {
  local text="$1" re="$2"
  [[ "$text" =~ $re ]]
}

wp_codex_field() {
  local v
  v="$(wp_codex_extract "$WP_CODEX_INPUT" "$@" | sed -n 1p)"
  [ -n "$v" ] || return 1
  printf '%s' "$v"
}

# wp_codex_command_text — every shell command this tool call would run, one per line.
#
# Two passes, in this order:
#   1. the event itself, for a `command` / `cmd` key — the Claude-Code shape, and Codex's own
#      shape when code mode is off (`["powershell.exe","-Command","…"]`).
#   2. failing that, the decoded `tool_input`, which under code mode is JavaScript text. The
#      scanner is run over that text for the same keys.
#
# An empty answer means "this tool call runs no shell command", which is the honest reading for
# an MCP call or a file read — the neutral gates allow those anyway.
wp_codex_command_text() {
  local found ti line out=""
  found="$(wp_codex_extract "$WP_CODEX_INPUT" command cmd)"
  if [ -z "$found" ]; then
    ti="$(wp_codex_extract "$WP_CODEX_INPUT" tool_input toolInput | sed -n 1p)"
    if [ -n "$ti" ]; then
      found="$(wp_codex_extract "$ti" command cmd)"
    fi
  fi
  [ -n "$found" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [ -z "$out" ]; then out="$(wp_codex_unwrap_shell "$line")"
    else out="$out
$(wp_codex_unwrap_shell "$line")"; fi
  done <<WP_EOF
$found
WP_EOF
  printf '%s' "$out"
}

# wp_codex_unwrap_shell LINE — strip an interpreter prefix from a command line.
#
# Codex spawns the shell as an argv array: ["powershell.exe","-Command","git push origin
# develop"] on Windows, ["bash","-lc","…"] elsewhere. Joined back into one line, the FIRST word
# is `powershell.exe` — so the neutral parser looks for `git`, does not find it in the leading
# position, and lands on its "I could not parse this" safety net. That refuses, which is the
# right answer for the wrong reason: it would refuse a harmless `git status` in exactly the same
# way, and a guard that refuses everything gets switched off within a day.
#
# Only the exact interpreter-plus-switch shape is stripped, and only at the very start. Anything
# else is left alone, so a command that merely *mentions* powershell is untouched.
#
# The same call can also arrive as ONE display string — `"C:\…\pwsh.exe" -Command 'git commit
# -m probe'`, which is how the CLI prints it (#32, MENTAT 2026-09-16). There the interpreter path
# is double-quoted (it may contain spaces) and the command is single-quoted, PowerShell style.
# Left as is, the neutral guard finds no `git` at the start and ALLOWS it, so both are
# unwrapped: the quoted path as a prefix, then — only once a prefix was actually stripped — one
# whole-line single-quoted argument, with PowerShell's `''` escape undone.
wp_codex_unwrap_shell() {
  local line="$1" re stripped=0
  re='^("[^"]*(powershell|pwsh|bash|cmd)(\.exe)?"|[^[:space:]"]*(powershell(\.exe)?|pwsh(\.exe)?|bash(\.exe)?|sh|zsh|cmd(\.exe)?))([[:space:]]+(-Command|-command|-c|-lc|-NoProfile|-NonInteractive|/c|/C))+[[:space:]]+'
  while wp_codex_match "$line" "$re"; do
    # The delimiter is # rather than | because the pattern itself is an alternation.
    line="$(printf '%s' "$line" | sed -E "s#$re##")"
    stripped=1
  done
  if [ "$stripped" -eq 1 ] && wp_codex_match "$line" "^${WP_CODEX_SQ}([^${WP_CODEX_SQ}]|${WP_CODEX_SQ}${WP_CODEX_SQ})*${WP_CODEX_SQ}\$"; then
    line="${line#"$WP_CODEX_SQ"}"
    line="${line%"$WP_CODEX_SQ"}"
    line="${line//"$WP_CODEX_SQ$WP_CODEX_SQ"/$WP_CODEX_SQ}"
  fi
  printf '%s' "$line"
}

# wp_codex_workdir — the directory the command will actually run in.
#
# `exec_command` takes its own `workdir`, and it is not always the session cwd. The branch guard
# resolves a branch from a directory, so handing it the session cwd when the command runs
# somewhere else asks the wrong repository which branch it is on.
wp_codex_workdir() {
  local w
  w="$(wp_codex_extract "$WP_CODEX_INPUT" workdir working_dir | sed -n 1p)"
  [ -n "$w" ] || w="$(wp_codex_field cwd workingDirectory || true)"
  [ -n "$w" ] || return 1
  printf '%s' "$w" | sed -e 's|^file:///||' -e 's|\\|/|g'
}

# --------------------------------------------------------------------------- writing the event

wp_codex_json_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\r/\\r/g' -e 's/\t/\\t/g' \
    | awk 'NR > 1 { printf "\\n" } { printf "%s", $0 }'
}

# wp_codex_shell_event — the normalised event a neutral shell gate reads, on stdout.
#
# `tool_name` is rewritten to `Bash` on purpose. The neutral gates inspect a fixed list of shell
# tool names and wave everything else through. If the hook payload already says `Bash`, as the
# published contract has it, the rewrite is a no-op; if it says `exec` — or whatever Codex renames
# the shell tool to next — the rewrite is what keeps the event from being allowed without being
# looked at. Doing it here rather than widening the list there keeps the host-specific fact on the
# host-specific side, and makes a future rename one line in this file instead of a silent no-op.
#
# When no command can be extracted the original event is passed through untouched, so the
# neutral gate's own filter decides. That is the allow path for MCP calls, file reads and
# anything else that is not a shell command.
wp_codex_shell_event() {
  local cmd cwd session
  cmd="$(wp_codex_command_text)"
  if [ -z "$cmd" ]; then printf '%s' "$WP_CODEX_INPUT"; return 0; fi
  cwd="$(wp_codex_workdir || printf '')"
  session="$(wp_codex_field session_id sessionId || printf '')"
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s"}}\n' \
    "$(wp_codex_json_escape "$session")" \
    "$(wp_codex_json_escape "$cwd")" \
    "$(wp_codex_json_escape "$cmd")"
}

# --------------------------------------------------------------------------- answering the host

# Codex PARSES a hook's stdout as JSON. Prose there is not ignored, it is an error: the binary
# carries "hook returned invalid session start JSON output" and "hook returned invalid stop hook
# JSON output" for exactly this. Claude Code takes a SessionStart hook's plain stdout straight
# into the session context, so a script written for it prints prose — and that same script, bound
# to Codex, reports a failure on every clean run (PR #30, finding PR30-001).
#
# These two helpers are the whole difference. Say nothing at all when there is nothing to say:
# exit 0 with empty stdout is success on both hosts.

# wp_codex_say_session_start TEXT — SessionStart informational output, as context.
wp_codex_say_session_start() {
  [ -n "${1:-}" ] || return 0
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}
'     "$(wp_codex_json_escape "$1")"
}

# wp_codex_say_system TEXT — informational output on any event that accepts `systemMessage`
# (SessionStart, PreCompact, PostCompact, UserPromptSubmit, SubagentStop, Stop).
wp_codex_say_system() {
  [ -n "${1:-}" ] || return 0
  printf '{"systemMessage":"%s"}
' "$(wp_codex_json_escape "$1")"
}

# wp_codex_run_neutral SCRIPT EVENT — run a neutral gate on EVENT and exit with its verdict.
#
# WP_HOOK_HOST=codex is the one fact the neutral layer cannot infer and this adapter always
# knows. The gates' DECISIONS are host-neutral; one of their MESSAGES is not: the Notion gate's
# wrong-identity denial names the command that re-binds the connector to Main, and that command
# is `codex mcp logout notion` + `codex mcp login notion` here, not the Claude CLI's — a Codex
# user sent to `claude mcp login` stays bound to the wrong identity and is refused again on the
# next write (#35, PR33-004; wp-codex-init #68). Set per call, never exported, so nothing else in
# the session inherits it. The pass-through property holds: the event is untouched, and stderr
# still comes from the neutral script.
wp_codex_run_neutral() {
  local script="$1" event="$2" rc
  printf '%s' "$event" | WP_HOOK_HOST=codex bash "$script"
  rc=$?
  exit $rc
}
