#!/usr/bin/env bash
# run-dry-tests.sh — exercise every Codex hook adapter against fixture stdin. Installs nothing.
#
# Each adapter is run exactly as Codex runs it — one JSON event on stdin — and the exit code is
# asserted: 0 allow, 2 refuse. Every refusal line is printed, because the message is half the
# deliverable.
#
# BOTH candidate shapes are exercised, because which one a hook receives is not settled (see
# `lib/codex-hook-lib.sh` and wp-codex-init `docs/08 §3`): the argv form that the published hook
# contract describes, and the code-mode form a real session's rollout shows the model sending
# (`tool_name: "exec"`, `tool_input` holding JavaScript that calls `tools.exec_command`). A suite
# that only exercised the shape the neutral scripts already understand would pass while the
# adapter did nothing, which is the exact failure this file exists to rule out.
#
# Self-contained and side-effect-free: a temporary state dir, throwaway git repositories, a
# synthetic transcript, and GH_CONFIG_DIR set per command with `env` — never exported.
#
# Exit 0 when every case behaves as expected, 1 otherwise.
set -uf

HOOKS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$HOOKS/.." && pwd)"

TMP="$(mktemp -d 2>/dev/null || mktemp -d -t wpcodexhooks)"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

export WP_HOOK_STATE_DIR="$TMP/state"
mkdir -p "$WP_HOOK_STATE_DIR/notion-identity" "$WP_HOOK_STATE_DIR/gh-login"

MAIN_ID="39cd872b-594c-817a-8412-00023f0d7dc8"
SESSION="codex-dry-test-session"
NOTION_STATE="$WP_HOOK_STATE_DIR/notion-identity/$SESSION"

pass=0
fail=0

expect() {
  local want="$1" name="$2"; shift 2
  local err rc want_rc=0
  err="$("$@" 2>&1 >/dev/null)"; rc=$?
  [ "$want" = "refuse" ] && want_rc=2
  if [ "$rc" -eq "$want_rc" ]; then
    pass=$((pass + 1)); printf 'PASS  %-60s want=%-6s rc=%s\n' "$name" "$want" "$rc"
  else
    fail=$((fail + 1)); printf 'FAIL  %-60s want=%-6s rc=%s\n' "$name" "$want" "$rc"
  fi
  [ -n "$err" ] && printf '      | %s\n' "$err"
  return 0
}

check() { # check NAME EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1)); printf 'PASS  %-60s %s\n' "$1" "$3"
  else
    fail=$((fail + 1)); printf 'FAIL  %-60s want=[%s] got=[%s]\n' "$1" "$2" "$3"
  fi
}

section() { printf '\n== %s ==\n' "$1"; }

jesc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# ev_exec COMMAND WORKDIR — the code-mode shape: tool_input is JavaScript, and the command is
# buried in a JSON object literal inside it. There is no `command` key anywhere.
ev_exec() {
  local inner js
  inner="$(printf '{"cmd":"%s","workdir":"%s","yield_time_ms":10000}' "$(jesc "$1")" "$(jesc "$2")")"
  js="$(printf 'const r = await tools.exec_command(%s); text(r.output);' "$inner")"
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"exec","tool_use_id":"call_1","permission_mode":"default","model":"gpt-5.6-sol","turn_id":"t1","transcript_path":null,"tool_input":"%s"}\n' \
    "$SESSION" "$(jesc "$2")" "$(jesc "$js")"
}

# ev_shell COMMAND WORKDIR — the shape Codex sends with code mode off: an argv array.
ev_shell() {
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"shell","tool_input":{"command":["powershell.exe","-Command","%s"],"workdir":"%s"}}\n' \
    "$SESSION" "$(jesc "$2")" "$(jesc "$1")" "$(jesc "$2")"
}

# The published contract's shape: tool_name Bash, tool_input.command a single string.
ev_bash() { # ev_bash COMMAND CWD
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PreToolUse","tool_name":"Bash","tool_use_id":"call_1","tool_input":{"command":"%s"}}\n' \
    "$SESSION" "$(jesc "$2")" "$(jesc "$1")"
}

ev_notion() { # ev_notion TOOL
  printf '{"session_id":"%s","cwd":"/c/wp","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"page_id":"abc"}}\n' \
    "$SESSION" "$1"
}

# --------------------------------------------------------------------------- the normaliser

section "normaliser (lib/codex-hook-lib.sh)"

WP_CODEX_HOOK_DIR="$HOOKS"
# shellcheck source=../lib/codex-hook-lib.sh
. "$HOOKS/lib/codex-hook-lib.sh"

WP_CODEX_INPUT="$(ev_exec 'git commit -m "docs: x"' '/c/wp/demo')"
check "code-mode JS: the command is recovered" 'git commit -m "docs: x"' "$(wp_codex_command_text)"
check "code-mode JS: workdir beats the session cwd" '/c/wp/demo' "$(wp_codex_workdir)"

WP_CODEX_INPUT="$(ev_shell 'git push origin develop' '/c/wp/demo')"
check "argv array: unwrapped past the interpreter" 'git push origin develop' "$(wp_codex_command_text)"

# #32: the CLI's display string — a double-quoted interpreter path, a single-quoted command.
PWSH_DISPLAY='"C:\Users\ryanp\AppData\Local\Microsoft\WindowsApps\pwsh.exe" -Command '
WP_CODEX_INPUT="$(ev_bash "${PWSH_DISPLAY}'git commit --allow-empty -m probe'" '/c/wp/demo')"
check "display string: quoted pwsh path and quoted command unwrapped" 'git commit --allow-empty -m probe' "$(wp_codex_command_text)"
WP_CODEX_INPUT="$(ev_bash "\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -NoProfile -Command 'git commit -m ''it''s'''" '/c/wp/demo')"
check "…a path with spaces, and PowerShell's '' escape undone" "git commit -m 'it's'" "$(wp_codex_command_text)"
WP_CODEX_INPUT="$(ev_bash "echo 'pwsh.exe -Command x'" '/c/wp/demo')"
check "…a quoted command with no interpreter prefix is left alone" "echo 'pwsh.exe -Command x'" "$(wp_codex_command_text)"

WP_CODEX_INPUT="$(ev_notion mcp__notion__notion-update-page)"
check "a tool with no command yields nothing" '' "$(wp_codex_command_text)"
check "…and the event passes through untouched" "$WP_CODEX_INPUT" "$(wp_codex_shell_event)"

# The trap the fallback exists for. IF a shell call ever reaches a hook in the code-mode shape —
# the published contract says it arrives as `Bash` with `tool_input.command`, and which one a hook
# actually sees is unverified until one is enabled — then handing it to the neutral gate unchanged
# produces an ALLOW, silently. This case pins that down as a fact rather than a worry.
NEUTRAL="$(wp_codex_neutral_root || printf '')"
if [ -n "$NEUTRAL" ]; then
  repo_dev="$TMP/repo-develop"; repo_feat="$TMP/repo-feature"
  git init -q "$repo_dev"; git -C "$repo_dev" symbolic-ref HEAD refs/heads/develop
  git init -q "$repo_feat"; git -C "$repo_feat" symbolic-ref HEAD refs/heads/feat/29-codex-hooks

  raw_rc=0
  printf '%s' "$(ev_exec 'git commit -m x' "$repo_dev")" | bash "$NEUTRAL/guard-branch.sh" >/dev/null 2>&1 || raw_rc=$?
  check "code-mode shape, UNADAPTED, reaches the neutral guard as allow" '0' "$raw_rc"
else
  printf 'SKIP  the model-neutral scripts were not found; adapter cases cannot run\n'
fi

# --------------------------------------------------------------------------- branch guard

if [ -n "$NEUTRAL" ]; then
section "branch guard adapter (codex-guard-branch.sh)"
GUARD="$HOOKS/codex-guard-branch.sh"

expect refuse "code-mode: git commit while the workdir is on develop" \
  bash "$GUARD" <<< "$(ev_exec 'git commit -m "docs: x"' "$repo_dev")"
expect allow  "code-mode: the same commit on a feature branch" \
  bash "$GUARD" <<< "$(ev_exec 'git commit -m "docs: x"' "$repo_feat")"
expect refuse "code-mode: git push with no refspec while on develop" \
  bash "$GUARD" <<< "$(ev_exec 'git push' "$repo_dev")"
expect refuse "argv array: git push origin develop from a feature branch" \
  bash "$GUARD" <<< "$(ev_shell 'git push origin develop' "$repo_feat")"
expect refuse "documented Bash shape: git commit on develop" \
  bash "$GUARD" <<< "$(ev_bash 'git commit --allow-empty -m probe' "$repo_dev")"
expect refuse "display string: pwsh-wrapped git commit on develop (#32)" \
  bash "$GUARD" <<< "$(ev_bash "${PWSH_DISPLAY}'git commit --allow-empty -m probe'" "$repo_dev")"
expect allow  "display string: the same commit on a feature branch" \
  bash "$GUARD" <<< "$(ev_bash "${PWSH_DISPLAY}'git commit --allow-empty -m probe'" "$repo_feat")"
expect allow  "code-mode: git status on develop" \
  bash "$GUARD" <<< "$(ev_exec 'git status --short' "$repo_dev")"
expect allow  "a Notion MCP call is not a shell command" \
  bash "$GUARD" <<< "$(ev_notion mcp__notion__notion-update-page)"
expect refuse "a gate whose implementation is missing refuses, never allows" \
  env WP_HOOK_NEUTRAL_ROOT="$TMP/nowhere" bash "$GUARD" <<< "$(ev_exec 'git commit -m x' "$repo_feat")"

# --------------------------------------------------------------------------- notion gate

section "Notion identity gate adapter (codex-gate-notion-identity.sh)"
NGATE="$HOOKS/codex-gate-notion-identity.sh"

rm -f "$NOTION_STATE"
expect refuse "update-page, identity never verified" bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-update-page)"
expect refuse "create-comment, identity never verified" bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-create-comment)"
expect allow  "fetch (a read), unverified"          bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-fetch)"
printf 'ryan@wolfstrategyllc.com\n' > "$NOTION_STATE"
expect refuse "update-page, session bound to ryan@"  bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-update-page)"
# #35 (PR33-004): that refusal must name CODEX's re-authorisation, not the Claude CLI's -- a
# Codex user sent to `claude mcp login` stays bound to the wrong identity. Both directions:
# the Codex command present and the Claude one absent, because a message naming both would
# pass a one-sided check while still misdirecting.
ryan_err="$(bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-update-page)" 2>&1 >/dev/null)"
if printf '%s' "$ryan_err" | grep -qF 'codex mcp logout notion' && ! printf '%s' "$ryan_err" | grep -qF 'claude mcp login'; then
  recovery_named="codex"
else
  recovery_named="$(printf '%s' "$ryan_err" | grep -oE 'Re-authorise with [^,]*' | head -1)"
fi
check "…and the refusal names the Codex recovery, not Claude's" "codex" "$recovery_named"
printf '%s\n' "$MAIN_ID" > "$NOTION_STATE"
expect allow  "update-page, session verified as Main" bash "$NGATE" <<< "$(ev_notion mcp__notion__notion-update-page)"

# --------------------------------------------------------------------------- github gate

section "GitHub identity gate adapter (codex-gate-github-identity.sh) — C-15.4, both signs"
GGATE="$HOOKS/codex-gate-github-identity.sh"

run_dir="$TMP/repo/.code-review-runs/v0.1.0-20260903-2000"
mkdir -p "$run_dir"
work_dir="/c/wp/wp-codex-sop"

# The role is INFERRED, so every case has to pin the inputs the inference reads — including the
# ones that must be ABSENT. `CLEAN` removes them, so a case that means "implementer" says so by
# construction instead of being lucky about the profile the suite was launched from. Run this
# file under `-p review`, where the profile sets GH_CONFIG_DIR, and without it every implementer
# fixture quietly becomes a reviewer fixture and inverts (PR #30, finding PR30-003).
CLEAN="env -u GH_CONFIG_DIR -u WP_HOOK_GH_ROLE -u WP_HOOK_GH_PROBE_CONFIG_DIR"

# implementer: inferred, because nothing says otherwise
expect refuse "implementer (inferred): authenticated as main-wolfpack" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr review 54 -R wolfpackdata/wp-codex-init-public --approve' "$work_dir")"
expect refuse "implementer (inferred): authenticated as a third account" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo somebody-else' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr comment 54 -R wolfpackdata/wp-codex-init-public --body hi' "$work_dir")"
expect allow  "implementer (inferred): authenticated as the human" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo ryan-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr comment 54 -R wolfpackdata/wp-codex-init-public --body hi' "$work_dir")"

# reviewer: inferred from the run folder the SOP always launches the reviewer in
expect allow  "reviewer (inferred from the run folder): main-wolfpack" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh api -X POST repos/o/r/pulls/54/reviews --input review.json' "$run_dir")"
expect refuse "reviewer (inferred from the run folder): the human's login" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo ryan-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh api -X POST repos/o/r/pulls/54/reviews --input review.json' "$run_dir")"

# reviewer: stated outright, which is the escape hatch if the inference is ever wrong
expect allow  "reviewer (--role reviewer): main-wolfpack" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" --role reviewer <<< "$(ev_exec 'gh pr review 54 -R o/r --approve' "$work_dir")"
expect refuse "reviewer (--role reviewer): the human's login" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo ryan-wolfpack' \
      bash "$GGATE" --role reviewer <<< "$(ev_exec 'gh pr review 54 -R o/r --approve' "$work_dir")"

# reviewer: inferred from GH_CONFIG_DIR, the signal that only fires if hooks inherit the
# review profile's shell_environment_policy — unverified, so it is asserted here rather than
# relied on in production.
expect allow  "reviewer (inferred from GH_CONFIG_DIR): main-wolfpack" \
  env GH_CONFIG_DIR="$HOME/.codex/gh-reviewer" WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr review 54 -R o/r --approve' "$work_dir")"

# … and the same signal read the wrong way round, which is exactly what an implementer case that
# forgets to unset it becomes. Both directions asserted, so the trap has a test and not a comment.
expect allow  "an inherited GH_CONFIG_DIR turns an implementer case into a reviewer one" \
  env GH_CONFIG_DIR="$HOME/.codex/gh-reviewer" WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr comment 54 -R o/r --body hi' "$work_dir")"
expect refuse "… and CLEAN is what makes it an implementer case again" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr comment 54 -R o/r --body hi' "$work_dir")"

expect allow  "reads are not gated in either role" \
  $CLEAN WP_HOOK_SELFTEST=1 WP_HOOK_GH_LOGIN_CMD='echo main-wolfpack' \
      bash "$GGATE" <<< "$(ev_exec 'gh pr view 54 -R o/r --json state' "$work_dir")"
expect refuse "a gate whose implementation is missing refuses, never allows" \
  $CLEAN WP_HOOK_NEUTRAL_ROOT="$TMP/nowhere" bash "$GGATE" <<< "$(ev_exec 'gh pr review 54 -R o/r --approve' "$work_dir")"

# The live pair: no stubs. The real `gh` answers as the human here, and as main-wolfpack through
# the reviewer's config directory — which is the one permitted use of that variable, set per
# command with `env` and never exported.
live_human="$(gh api user --jq .login 2>/dev/null || true)"
live_reviewer="$(env GH_CONFIG_DIR="$HOME/.codex/gh-reviewer" gh api user --jq .login 2>/dev/null || true)"
if [ "$live_human" = "ryan-wolfpack" ] && [ "$live_reviewer" = "main-wolfpack" ]; then
  expect allow  "LIVE implementer: the real gh, as the human" \
    $CLEAN bash "$GGATE" <<< "$(ev_exec 'gh pr comment 54 -R wolfpackdata/wp-codex-init-public --body hi' "$work_dir")"
  expect allow  "LIVE reviewer: the real gh through the reviewer's config dir" \
    $CLEAN bash "$GGATE" --role reviewer <<< "$(ev_exec 'gh pr review 54 -R o/r --approve' "$work_dir")"
  expect refuse "LIVE implementer: the reviewer's credential named inline" \
    $CLEAN bash "$GGATE" <<< "$(ev_exec "GH_CONFIG_DIR=$HOME/.codex/gh-reviewer gh pr review 54 -R o/r --approve" "$work_dir")"
else
  printf 'SKIP  %-60s (human=%s reviewer=%s)\n' "the live both-directions pair" "${live_human:-none}" "${live_reviewer:-none}"
fi
fi  # NEUTRAL

# --------------------------------------------------------------------------- session freshness

section "SessionStart freshness (codex-session-freshness.sh)"

ev_session_start() {
  printf '{"session_id":"%s","cwd":"/c/wp","hook_event_name":"SessionStart","source":"startup","transcript_path":null}\n' "$SESSION"
}

# **stdout is asserted, not just the exit code.** Codex parses a hook's stdout as JSON and answers
# prose with "hook returned invalid session start JSON output", so a hook can exit 0, print a
# perfectly good sentence, and be recorded as a failed run on every session — which is what an
# exit-code-only suite would call a pass (PR #30, finding PR30-001).
#
# The check is awk, not `python -c 'json.load(…)'`. This suite's whole claim is that it needs
# nothing installed — `jq` is not on a stock Git Bash's PATH and neither is Python (measured in
# the AI-review sandbox, PR #30 finding PR30-004, where the first version of this assertion
# failed three cases for a missing interpreter rather than for anything about the hooks). A test
# that needs a runtime the code under test does not need is a test that fails on the one machine
# nobody has configured.
#
# It is a **parser**, not a delimiter counter. The first version of this helper tracked depth and
# string state only, and accepted `{"systemMessage" "oops"}`, `{"systemMessage": nope}`,
# `{"systemMessage":"oops",}` and `{"systemMessage":]` — every one of which Codex rejects (PR #30,
# verification pass 2). An assertion that is looser than the thing it asserts is worse than no
# assertion: it reports a pass for output that fails on every invocation, which is the same
# succeeds-wrongly shape as the bug it was written to catch.
#
# Recursive descent over the JSON grammar: a top-level object, whose members are string keys with
# a colon and a value; values are string, number, object, array, `true`, `false`, `null`; commas
# separate and never trail; strings honour `\"` `\\` `\/` `\b` `\f` `\n` `\r` `\t` `\uXXXX` and
# reject a raw control character. Then nothing but whitespace to the end.
#
# awk supports recursion, and every function's scratch variables are declared as extra parameters
# so a recursive call cannot clobber its caller's.
json_wellformed() {
  printf '%s' "$1" | awk '
    function ws() { while (i <= n && substr(b, i, 1) ~ /[ \t\r\n]/) i++ }

    function pstring(   c, e) {
      if (substr(b, i, 1) != "\"") return 0
      i++
      while (i <= n) {
        c = substr(b, i, 1)
        if (c == "\\") {
          e = substr(b, i + 1, 1)
          if (e == "") return 0
          if (index("\"\\/bfnrt", e) > 0) { i += 2; continue }
          if (e == "u") {
            if (substr(b, i + 2, 4) !~ /^[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]$/) return 0
            i += 6; continue
          }
          return 0
        }
        if (c == "\"") { i++; return 1 }
        if (c ~ /[[:cntrl:]]/) return 0
        i++
      }
      return 0
    }

    function pnumber(   s) {
      s = i
      if (substr(b, i, 1) == "-") i++
      if (substr(b, i, 1) !~ /[0-9]/) return 0
      while (i <= n && substr(b, i, 1) ~ /[0-9]/) i++
      if (substr(b, i, 1) == ".") {
        i++
        if (substr(b, i, 1) !~ /[0-9]/) return 0
        while (i <= n && substr(b, i, 1) ~ /[0-9]/) i++
      }
      if (substr(b, i, 1) == "e" || substr(b, i, 1) == "E") {
        i++
        if (substr(b, i, 1) == "+" || substr(b, i, 1) == "-") i++
        if (substr(b, i, 1) !~ /[0-9]/) return 0
        while (i <= n && substr(b, i, 1) ~ /[0-9]/) i++
      }
      return (i > s)
    }

    function plit(w,   l) { l = length(w); if (substr(b, i, l) == w) { i += l; return 1 } return 0 }

    function pvalue(   c) {
      ws()
      c = substr(b, i, 1)
      if (c == "\"") return pstring()
      if (c == "{")  return pobject()
      if (c == "[")  return parray()
      if (c == "t")  return plit("true")
      if (c == "f")  return plit("false")
      if (c == "n")  return plit("null")
      return pnumber()
    }

    function pobject(   c) {
      i++
      ws()
      if (substr(b, i, 1) == "}") { i++; return 1 }
      while (1) {
        ws()
        if (!pstring()) return 0
        ws()
        if (substr(b, i, 1) != ":") return 0
        i++
        if (!pvalue()) return 0
        ws()
        c = substr(b, i, 1)
        if (c == ",") { i++; continue }
        if (c == "}") { i++; return 1 }
        return 0
      }
    }

    function parray(   c) {
      i++
      ws()
      if (substr(b, i, 1) == "]") { i++; return 1 }
      while (1) {
        if (!pvalue()) return 0
        ws()
        c = substr(b, i, 1)
        if (c == ",") { i++; continue }
        if (c == "]") { i++; return 1 }
        return 0
      }
    }

    { b = (NR == 1 ? $0 : b "\n" $0) }
    END {
      n = length(b); i = 1
      ws()
      if (substr(b, i, 1) != "{") exit 1
      if (!pobject()) exit 1
      ws()
      exit (i > n) ? 0 : 1
    }'
}

json_ok() { # json_ok NAME TEXT [REQUIRED_KEY] — empty is valid (say nothing), else it must parse
  if [ -z "$2" ]; then
    pass=$((pass + 1)); printf 'PASS  %-60s (empty: valid on both hosts)\n' "$1"; return 0
  fi
  if ! json_wellformed "$2"; then
    fail=$((fail + 1)); printf 'FAIL  %-60s NOT JSON: %s\n' "$1" "$(printf '%s' "$2" | cut -c1-80)"
    return 0
  fi
  if [ -n "${3:-}" ]; then
    case "$2" in
      *"\"$3\""*) ;;
      *) fail=$((fail + 1)); printf 'FAIL  %-60s JSON, but no "%s" key\n' "$1" "$3"; return 0 ;;
    esac
  fi
  pass=$((pass + 1)); printf 'PASS  %-60s valid JSON\n' "$1"
}

# The validator gets its own cases, and they are not decoration: a checker nobody has seen fail
# is not a checker, and the four malformed payloads below are the ones its first version accepted
# (PR #30, verification pass 2). Each is something Codex rejects.
json_rejects() {
  if json_wellformed "$2"; then
    fail=$((fail + 1)); printf 'FAIL  %-60s accepted: %s\n' "$1" "$2"
  else
    pass=$((pass + 1)); printf 'PASS  %-60s rejected\n' "$1"
  fi
}
json_accepts() {
  if json_wellformed "$2"; then
    pass=$((pass + 1)); printf 'PASS  %-60s accepted\n' "$1"
  else
    fail=$((fail + 1)); printf 'FAIL  %-60s rejected valid JSON: %s\n' "$1" "$2"
  fi
}

json_rejects "the JSON check rejects prose"            "Wolfpack hooks are active in this session."
json_rejects "…a missing colon"                        '{"systemMessage" "oops"}'
json_rejects "…a bare word where a value belongs"      '{"systemMessage": nope}'
json_rejects "…a trailing comma"                       '{"systemMessage":"oops",}'
json_rejects "…mismatched delimiters"                  '{"systemMessage":]'
json_rejects "…trailing text after the object"         '{"systemMessage":"ok"} and then some'
json_rejects "…an unterminated string"                 '{"systemMessage":"ok}'
json_accepts "the JSON check accepts escapes and braces in a string" \
  '{"systemMessage":"a \"quoted\" word, a } brace, a \\ slash"}'
json_accepts "…nesting, arrays, numbers and literals" \
  '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"x"},"n":[1,-2.5e3,true,false,null]}'

fresh_out="$(ev_session_start | bash "$HOOKS/codex-session-freshness.sh")"
fresh_rc=$?
check "never refuses a session start" '0' "$fresh_rc"
json_ok "freshness stdout is JSON, not prose" "$fresh_out" additionalContext
case "$fresh_out" in
  *AGENTS.md*) pass=$((pass + 1)); printf 'PASS  %-60s reports on the published contract\n' "says something about AGENTS.md" ;;
  *) fail=$((fail + 1)); printf 'FAIL  %-60s\n' "says something about AGENTS.md" ;;
esac
printf '%s\n' "$fresh_out" | sed 's/^/      | /'

if [ -n "$NEUTRAL" ]; then
  pre_out="$(ev_session_start | bash "$HOOKS/codex-session-preflight.sh")"
  pre_rc=$?
  check "preflight adapter never refuses" '0' "$pre_rc"
  json_ok "preflight stdout is JSON, not the neutral script's prose" "$pre_out" additionalContext
  case "$pre_out" in
    *"$SESSION"*) pass=$((pass + 1)); printf 'PASS  %-60s carries the session id through\n' "preflight wraps rather than swallows" ;;
    *) fail=$((fail + 1)); printf 'FAIL  %-60s\n' "preflight wraps rather than swallows" ;;
  esac
fi

# --------------------------------------------------------------------------- attribution lint

section "Stop attribution lint (codex-attribution-lint.sh)"
LINT="$HOOKS/codex-attribution-lint.sh"

# A synthetic rollout in the shape Codex writes: one JSON object per line. The first line is the
# session meta, and it deliberately embeds an AGENTS.md excerpt containing an EXAMPLE `gh pr
# comment` — a lint that grepped the file whole would refuse on the session's own contract.
mk_transcript() { # mk_transcript FILE GH_BODY NOTION_BODY
  {
    printf '{"type":"session_meta","payload":{"base_instructions":{"text":"Post findings with %s"}}}\n' \
      "$(jesc 'gh pr comment <N> --body \"…\"')"
    printf '{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["powershell.exe","-Command","%s"]}}}\n' "$(jesc "$2")"
    printf '{"type":"response_item","payload":{"type":"mcp_tool_call_begin","invocation":{"server":"notion","tool":"notion-create-comment","arguments":{"page_id":"abc","markdown":"%s"}}}}\n' "$(jesc "$3")"
  } > "$1"
}

ev_stop() { # ev_stop TRANSCRIPT ACTIVE
  printf '{"session_id":"%s","cwd":"/c/wp","hook_event_name":"Stop","stop_hook_active":%s,"last_assistant_message":"done","transcript_path":"%s"}\n' \
    "$SESSION" "$2" "$(jesc "$1")"
}

clean="$TMP/rollout-clean.jsonl"
dirty="$TMP/rollout-dirty.jsonl"
mk_transcript "$clean" 'gh pr comment 54 -R o/r --body "[codex] P2 — the matcher is wide on purpose."' 'Reviewed the PR. [codex]'
mk_transcript "$dirty" 'gh pr comment 54 -R o/r --body "P2 — the matcher is wide on purpose."'          'Reviewed the PR.'

expect allow  "every post carries [codex]"                bash "$LINT" <<< "$(ev_stop "$clean" false)"
json_ok "a clean stop prints nothing at all" "$(bash "$LINT" <<< "$(ev_stop "$clean" false)")"
expect refuse "an unmarked GitHub post and Notion comment" bash "$LINT" <<< "$(ev_stop "$dirty" false)"
expect allow  "…but never twice: stop_hook_active suppresses the block" \
  bash "$LINT" <<< "$(ev_stop "$dirty" true)"
expect allow  "…and WP_CODEX_ATTRIBUTION_WARN downgrades it to a note" \
  env WP_CODEX_ATTRIBUTION_WARN=1 bash "$LINT" <<< "$(ev_stop "$dirty" false)"
expect allow  "no readable transcript: says so, does not block the session" \
  bash "$LINT" <<< "$(ev_stop "$TMP/does-not-exist.jsonl" false)"

# #32: the record shapes a real rollout carries (measured MENTAT 2026-09-16, codex-cli 0.153.4).
# A direct MCP call is an `item_completed` event with item type McpToolCall; under code mode the
# call is JavaScript inside a `custom_tool_call`.
mk_real() { # mk_real FILE NOTION_BODY
  {
    printf '{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"McpToolCall","id":"exec-1","server":"notion","tool":"notion-create-comment","arguments":{"page_id":"abc","markdown":"%s"},"status":"completed","result":{"content":[{"type":"text","text":"ok"}]}}}}\n' "$(jesc "$2")"
  } > "$1"
}
real_clean="$TMP/rollout-real-clean.jsonl"; real_dirty="$TMP/rollout-real-dirty.jsonl"
mk_real "$real_clean" 'Reviewed the PR. [codex]'
mk_real "$real_dirty" 'Reviewed the PR.'
expect allow  "McpToolCall record: a marked Notion comment" bash "$LINT" <<< "$(ev_stop "$real_clean" false)"
expect refuse "McpToolCall record: an unmarked Notion comment" bash "$LINT" <<< "$(ev_stop "$real_dirty" false)"

codemode="$TMP/rollout-codemode-notion.jsonl"
printf '{"type":"response_item","payload":{"type":"custom_tool_call","status":"completed","call_id":"c1","name":"exec","input":"%s"}}\n' \
  "$(jesc 'const r = await tools.mcp__notion__notion_create_comment({page_id:"abc", markdown:"Done."}); text(r);')" > "$codemode"
expect refuse "code mode: an unmarked Notion comment in exec JavaScript" bash "$LINT" <<< "$(ev_stop "$codemode" false)"

# PR45-001: a GitHub post made through code mode is a shell command inside exec JavaScript.
mk_codemode_gh() { # mk_codemode_gh FILE BODY
  local js
  js="const r = await tools.exec_command({cmd: \"gh pr comment 45 -R o/r --body \\\"$2\\\"\", workdir: \"C:/wp\"}); text(r.output);"
  printf '{"type":"response_item","payload":{"type":"custom_tool_call","status":"completed","call_id":"c2","name":"exec","input":"%s"}}\n' \
    "$(jesc "$js")" > "$1"
}
cm_gh_dirty="$TMP/rollout-codemode-gh-dirty.jsonl"; cm_gh_clean="$TMP/rollout-codemode-gh-clean.jsonl"
mk_codemode_gh "$cm_gh_dirty" 'unmarked attribution'
mk_codemode_gh "$cm_gh_clean" '[codex] marked attribution'
expect refuse "code mode: an unmarked gh pr comment in exec JavaScript (PR45-001)" bash "$LINT" <<< "$(ev_stop "$cm_gh_dirty" false)"
expect allow  "code mode: the same comment carrying [codex]" bash "$LINT" <<< "$(ev_stop "$cm_gh_clean" false)"

# The false positive that refused the MENTAT probe's stop: injected skills / AGENTS.md text is a
# `message` item full of "notion" and "comment", and a `content` array of text. None of it is a post.
injected="$TMP/rollout-injected-instructions.jsonl"
{
  printf '{"type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"%s"}]}}\n' \
    "$(jesc 'Leave a Notion comment with notion-create-comment; every comment carries [codex].')"
  printf '{"type":"response_item","payload":{"type":"message","role":"user","content":"Use the notion skill to comment on the task"}}\n'
  printf '{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"McpToolCall","server":"notion","tool":"notion-fetch","arguments":{"id":"abc"},"result":{"content":"a page with comments"}}}}\n'
} > "$injected"
expect allow  "injected instructions mentioning Notion comments are not posts (#32)" \
  bash "$LINT" <<< "$(ev_stop "$injected" false)"
json_ok "…and the stop is silent" "$(bash "$LINT" <<< "$(ev_stop "$injected" false)")"

# #32: reading is not posting. The reviewer reads reviews and comments constantly, and each of
# these refused a real session's stop before the lint learned to tell a GET from a write.
for readonly_cmd in \
  "gh api 'repos/o/r/pulls/41/reviews?per_page=100' --jq '.[] | {id,state,body}'" \
  "gh api repos/o/r/issues/7/comments --paginate" \
  "gh api -X GET repos/o/r/pulls/5/comments -f per_page=100" \
  "\$required = @('review_run','high '); gh pr view 5 --json reviews" \
  "\$s = '{0}' -f \$x; gh api repos/o/r/pulls/70/reviews/1 | ConvertFrom-Json"
do
  ro="$TMP/rollout-readonly.jsonl"
  mk_transcript "$ro" "$readonly_cmd" 'Reviewed. [codex]'
  expect allow "read-only: $(printf '%s' "$readonly_cmd" | cut -c1-44)" bash "$LINT" <<< "$(ev_stop "$ro" false)"
done
wr="$TMP/rollout-write-method.jsonl"
mk_transcript "$wr" 'gh api --method PATCH repos/o/r/issues/comments/9 -f body=fixed' 'Reviewed. [codex]'
expect refuse "an explicit PATCH with an unmarked body is still a post" bash "$LINT" <<< "$(ev_stop "$wr" false)"

# the false positive this lint is most likely to have: the example command in the contract
grep_only="$TMP/rollout-contract-only.jsonl"
printf '{"type":"session_meta","payload":{"base_instructions":{"text":"Always run %s"}}}\n' \
  "$(jesc 'gh pr comment <N> -R $REPO --body \"…\"')" > "$grep_only"
expect allow  "an example gh command inside AGENTS.md is not a post" \
  bash "$LINT" <<< "$(ev_stop "$grep_only" false)"

# The false positive that would have fired on the reviewer's own primary workflow: the SOP submits
# a review as `gh api -X POST …/reviews --input review.json`, so the [codex] prefix is inside the
# file and the command line carries no marker at all. Its absence there proves nothing, and a lint
# that blocks on it accuses a compliant review, every single time (PR #30, finding PR30-002).
filebody="$TMP/rollout-file-body.jsonl"
mk_transcript "$filebody" 'gh api -X POST repos/o/r/pulls/30/reviews --input review.json' 'Reviewed. [codex]'
expect allow  "a review submitted from a file is not accused of being unmarked" \
  bash "$LINT" <<< "$(ev_stop "$filebody" false)"
json_ok "…and it says what it could not see, as JSON" \
  "$(bash "$LINT" <<< "$(ev_stop "$filebody" false)")" systemMessage

# …but a body ON the command line with no marker is still a finding: the exemption is for what
# the lint cannot see, not for the whole `gh api` family.
apibody="$TMP/rollout-api-inline.jsonl"
mk_transcript "$apibody" 'gh api repos/o/r/issues/1/comments -f body=hello' 'Reviewed. [codex]'
expect refuse "an inline gh api body with no marker is still refused" \
  bash "$LINT" <<< "$(ev_stop "$apibody" false)"

# --------------------------------------------------------------------------- the stanzas themselves

# #32: every hook reported `Failed` on both boxes while every adapter passed this suite, and the
# cause was the LAUNCHER, not the scripts -- Codex hands `commandWindows` to PowerShell, and a line
# that begins with a quoted path is a string expression there, not a call (`ParserError`, exit 1,
# the script never starts). This suite could not see that because it runs the adapters directly.
# So it now runs every `commandWindows` in hooks.json.example the way Codex does -- through
# `pwsh -NoProfile -NonInteractive -Command` -- with an empty event on stdin, and requires exit 0.
# An empty event is an allow for every gate and a no-op for the informational hooks, so the only
# thing that can fail here is the launch. Windows only: the strings are Windows strings.
#
# Which PowerShell: `pwsh` (7) when it is on PATH, else the built-in `powershell.exe` (5.1) --
# both parse the line identically (measured: the corrected stanza exits 0 under both, the old
# form exits 1 under both), and 5.1 is on every Windows box, so on Windows this section can
# never be skipped (PR40-001). Off Windows there is no cygpath and nothing to launch.
ps_launcher=""
if command -v cygpath >/dev/null 2>&1; then
  for cand in pwsh powershell.exe powershell; do
    if command -v "$cand" >/dev/null 2>&1; then ps_launcher="$cand"; break; fi
  done
fi
if [ -n "$ps_launcher" ]; then
  section "hooks.json.example: every commandWindows launches under PowerShell (#32) — via $ps_launcher"
  repo_win="$(cygpath -m "$REPO_ROOT")"
  n=0
  while IFS= read -r stanza; do
    n=$((n + 1))
    # The example hard-codes the canonical clone path; run it against THIS clone.
    stanza="${stanza//C:\/wp\/wp-codex-sop/$repo_win}"
    name="$(printf '%s' "$stanza" | sed -E 's/.*\/([^\/]+\.sh).*/\1/')"
    launch_err="$(printf '{}' | "$ps_launcher" -NoProfile -NonInteractive -Command "$stanza" 2>&1 >/dev/null)"; rc=$?
    if [ "$rc" -eq 0 ]; then
      pass=$((pass + 1)); printf 'PASS  %-60s rc=0\n' "$ps_launcher launches $name"
    else
      fail=$((fail + 1)); printf 'FAIL  %-60s rc=%s\n' "$ps_launcher launches $name" "$rc"
      [ -n "$launch_err" ] && printf '      | %s\n' "$(printf '%s' "$launch_err" | head -3 | tr '\n' ' ')"
    fi
  done < <(grep -o '"commandWindows": *"[^"]*"' "$HOOKS/hooks.json.example" | sed -E 's/^"commandWindows": *"//; s/"$//')
  check "six commandWindows stanzas were found and launched" "6" "$n"
  # #32, second half: launching is not enough — a REFUSAL must survive the launcher. `-Command`
  # exits 0/1 from `$?`, so without `; exit $LASTEXITCODE` a gate's exit 2 arrives as 1, which
  # Codex treats as a non-blocking error and runs the tool call anyway (measured live, MENTAT
  # 2026-09-16). The branch guard's stanza, fed a commit on develop, must come back as exactly 2.
  if [ -n "$NEUTRAL" ]; then
    guard_stanza="$(grep -o '"commandWindows": *"[^"]*codex-guard-branch[^"]*"' "$HOOKS/hooks.json.example" \
      | sed -E 's/^"commandWindows": *"//; s/"$//')"
    guard_stanza="${guard_stanza//C:\/wp\/wp-codex-sop/$repo_win}"
    ev_bash 'git commit -m probe' "$(cygpath -m "$repo_dev")" \
      | "$ps_launcher" -NoProfile -NonInteractive -Command "$guard_stanza" >/dev/null 2>&1; refuse_rc=$?
    check "a guard refusal comes back through $ps_launcher as exit 2" "2" "$refuse_rc"
    printf '{}' | "$ps_launcher" -NoProfile -NonInteractive -Command \
      "& 'C:/Program Files/Git/bin/bash.exe' -c 'exit 2'" >/dev/null 2>&1; bare_rc=$?
    check "…and without '; exit \$LASTEXITCODE' it would not (the #32 defect)" "1" "$bare_rc"
  fi
  # The shape that shipped, so this test is shown to tell the two apart: a line that begins with a
  # quoted path must FAIL to launch under PowerShell (the #32 defect), not merely look different.
  old_form='"C:/Program Files/Git/bin/bash.exe" "'"$repo_win"'/hooks/codex-session-freshness.sh"'
  printf '{}' | "$ps_launcher" -NoProfile -NonInteractive -Command "$old_form" >/dev/null 2>&1; old_rc=$?
  if [ "$old_rc" -eq 0 ]; then
    fail=$((fail + 1)); printf 'FAIL  %-60s rc=0\n' "the pre-#32 quoted-path form no longer fails under $ps_launcher"
  else
    pass=$((pass + 1)); printf 'PASS  %-60s rc=%s\n' "the pre-#32 quoted-path form is refused by $ps_launcher" "$old_rc"
  fi
elif command -v cygpath >/dev/null 2>&1; then
  # Windows without any PowerShell is not a configuration that exists; treat it as a failure
  # rather than a skip, because a skip here is exactly what let #32 hide.
  fail=$((fail + 1)); printf '\nFAIL  %-60s\n' "hooks.json.example launch test: Windows host but no pwsh or powershell.exe on PATH"
else
  printf '\nSKIP  hooks.json.example launch test: not a Windows host (cygpath absent), nothing to launch\n'
fi

printf '\n%s\n' "-----------------------------------------------------------------"
printf 'passed: %s   failed: %s\n' "$pass" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
