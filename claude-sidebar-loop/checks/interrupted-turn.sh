#!/usr/bin/env bash
# Check that a session whose own transcript ends in an interrupt has its turn
# closed in both gathers (claude-sessions and `claude-sidebar-loop sessions`).
#   interrupted-turn.sh        (SIDEBAR and BINARY choose the sidebar and the
#                               claude-sidebar-loop, as in lib.sh)
# Each case is a session whose state file has its turn open, and reports
# `state turn`:
#   interrupted      transcript ends in an interrupt, then the metadata Claude
#                    Code appends after one: idle false
#   waiting          the same, with a wait standing: waiting false
#   prompted         an interrupt, then a later prompt: working true
#   no transcript    none found: working true
# Works in a scratch directory under ${TMPDIR:-/tmp}, which it removes;
# changes nothing else.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
scratch nosuchserver
trap 'kill $live 2>/dev/null; rm -rf "$run"' EXIT

projects=$run/home/.claude/projects/-r-demo
mkdir -p "$projects"

session() { # $1 id, $2 waits as a JSON array, $3 state the hooks derived: its turn open
  state "$1" "%1" "$3"
  local file=$run/state/claude-sessions/$1.json
  jq -c --argjson waits "$2" '. + {turn: true, waits: $waits}' "$file" >"$file.new" && mv "$file.new" "$file"
}
entry() { # $1 session id, $2 text of a user entry
  printf '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"%s"}]},"sessionId":"%s"}\n' "$2" "$1"
}
metadata() { # $1 session id: what Claude Code appends after a turn's last entry
  printf '{"type":"last-prompt","lastPrompt":"go","sessionId":"%s"}\n{"type":"cost-state","sessionId":"%s"}\n' "$1" "$1"
}

reported() { # $1 session id, $2.. a gather command: its `state turn`
  local sid=$1; shift
  in_scratch "$@" </dev/null 2>/dev/null | jq -r --arg s "$sid" 'select(.session_id == $s) | "\(.state) \(.turn)"'
}
both_report() { # $1 session id, $2 expected `state turn`
  check "claude-sessions reports $2" test "$(reported "$1" "$repo/bin/claude-sessions")" = "$2"
  check "claude-sidebar-loop sessions reports $2" test "$(reported "$1" "$BINARY" sessions)" = "$2"
}

interrupted=aaaaaaaa-0000-0000-0000-000000000001
session $interrupted '[]' working
{ entry $interrupted "go"; entry $interrupted "[Request interrupted by user for tool use]"; metadata $interrupted; } >"$projects/$interrupted.jsonl"
echo "interrupted"; both_report $interrupted "idle false"

waiting=aaaaaaaa-0000-0000-0000-000000000002
session $waiting '["main"]' waiting
{ entry $waiting "go"; entry $waiting "[Request interrupted by user]"; metadata $waiting; } >"$projects/$waiting.jsonl"
echo "waiting"; both_report $waiting "waiting false"

prompted=aaaaaaaa-0000-0000-0000-000000000003
session $prompted '[]' working
{ entry $prompted "[Request interrupted by user]"; metadata $prompted; entry $prompted "again"; metadata $prompted; } >"$projects/$prompted.jsonl"
echo "prompted"; both_report $prompted "working true"

bare=aaaaaaaa-0000-0000-0000-000000000004
session $bare '[]' working
echo "no transcript"; both_report $bare "working true"
exit $fail
