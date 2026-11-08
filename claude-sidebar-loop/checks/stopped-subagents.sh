#!/usr/bin/env bash
# Check that a subagent whose transcript ends in an interrupt stops counting
# in `subagents`, in both gathers (claude-sessions and `claude-sidebar-loop
# sessions`).
#   stopped-subagents.sh        (BINARY chooses the claude-sidebar-loop, as in lib.sh)
# One session holds two markers: a1, whose transcript's last entry is an
# interrupt, and a2, whose is not. Both gathers report 1. Then a1's
# transcript gains a later entry, and both report 2. Then a marker a3 with no
# transcript is added, and both report 3.
# Works in a scratch directory under ${TMPDIR:-/tmp}, which it removes;
# changes nothing else.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
scratch nosuchserver
trap 'kill $live 2>/dev/null; rm -rf "$run"' EXIT

sid=11111111-2222-3333-4444-555555555555
state "$sid" "%1" working
agents=$run/state/claude-sessions/$sid.agents
transcripts=$run/home/.claude/projects/-r-demo/$sid/subagents
mkdir -p "$agents" "$transcripts"
: >"$agents/a1"; : >"$agents/a2"
entry() { # $1 text of a user entry in session $sid
  printf '{"type":"user","message":{"role":"user","content":[{"type":"text","text":"%s"}]},"sessionId":"%s"}\n' "$1" "$sid"
}
{ entry working; entry "[Request interrupted by user for tool use]"; } >"$transcripts/agent-a1.jsonl"
{ entry working; entry "[Request interrupted by user]"; entry "more work"; } >"$transcripts/agent-a2.jsonl"

subagents() { # $@ a gather command; its subagents count for session $sid
  in_scratch "$@" </dev/null 2>/dev/null | jq -r --arg s "$sid" 'select(.session_id == $s) | .subagents'
}
both_report() { # $1 expected count, from each gather
  check "claude-sessions reports $1" test "$(subagents "$repo/bin/claude-sessions")" = "$1"
  check "claude-sidebar-loop sessions reports $1" test "$(subagents "$BINARY" sessions)" = "$1"
}
both_report 1
entry "resumed" >>"$transcripts/agent-a1.jsonl"
both_report 2
: >"$agents/a3"
both_report 3
exit $fail
