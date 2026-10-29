#!/usr/bin/env bash
# Replay hook events through bin/claude-session-state against a scratch
# XDG_STATE_HOME and print the state word after each, so a misreport seen on
# the sidebar becomes a sequence here.
#   replay-state.sh [FILE]     FILE of sequences, `-` for stdin
#                              (default: replay-state.txt beside this script)
# FILE lines, blank lines and `#` comments ignored:
#   session NAME               starts a sequence in a fresh state directory
#   EVENT ACTOR [WORD]         feeds the hook input of EVENT (a
#                              claude-session-state event) fired in ACTOR,
#                              `main` or a subagent's id, then prints the
#                              state word; with WORD, a different one is a
#                              FAIL and the exit status 1
# Works in a temporary directory under ${TMPDIR:-/tmp}, which it removes;
# changes nothing else.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# <= 1 )) || { usage >&2; exit 2; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
hook=$(dirname "$(dirname "$here")")/bin/claude-session-state
file=${1:-$here/replay-state.txt}
[[ $file == - ]] && file=/dev/stdin
work=$(mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX")
trap 'rm -rf "$work"' EXIT
export XDG_STATE_HOME=$work/state
exit_status=0
while read -r event actor expected; do
  [[ -z $event || $event == '#'* ]] && continue
  actor=${actor:-main}
  if [[ $event == session ]]; then
    sid=$actor
    rm -rf "$XDG_STATE_HOME"
    echo "$sid"
    continue
  fi
  jq -nc --arg s "$sid" --arg a "$actor" \
    '{session_id: $s, cwd: "/x"} + (if $a == "main" then {} else {agent_id: $a} end)' |
    "$hook" "$event"
  actual=$(jq -r .state "$XDG_STATE_HOME/claude-sessions/$sid.json" 2>/dev/null)
  if [[ -z $expected || $expected == "$actual" ]]; then
    printf '  %-10s %-6s %s\n' "$event" "$actor" "$actual"
  else
    printf '  %-10s %-6s %s  FAIL, wanted %s\n' "$event" "$actor" "$actual" "$expected"
    exit_status=1
  fi
done <"$file"
exit $exit_status
