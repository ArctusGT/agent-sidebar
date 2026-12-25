#!/usr/bin/env bash
# Check that a pi session is listed as a Claude session is, by agent-sidebar's
# pi extension: the extension, driven by pi's events, writes the state file;
# `claude-sessions`, `claude-sidebar-loop sessions` and `claude-sidebar rows`
# list it with its pane and label `[pi-strata]`, beside a Claude session
# labelled `[claude]`. Then that its state goes working, waiting, working and
# idle with pi's events (agent_start, ui_prompt_start, ui_prompt_end,
# agent_settled), that a changed model provider changes the label, that a
# session whose pid is gone leaves the listing and its file is removed, and that
# a pi run outside the TUI or outside tmux writes no file.
#   pi-session.sh        (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Needs node, which runs the extension through pi-driver.mjs: no pi, and no
# model provider, is started. A throwaway tmux server, -L chkpi, holds the
# panes. Changes nothing outside its temporary directory; kills only its own
# server and processes.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
command -v node >/dev/null || { echo "pi-session.sh: needs node" >&2; exit 1; }
claim_server chkpi
scratch chkpi
trap 'tmux_on chkpi kill-server 2>/dev/null; kill $live $pid 2>/dev/null; rm -rf "$run"' EXIT
t() { tmux_on chkpi "$@"; }
extension=$repo/pi/agent-sidebar.ts
driver=$here/pi-driver.mjs
pid=

t new-session -d -s base 'sleep 3600'
new_pane() { t new-window -d -P -F '#{pane_id}' -t base 'sleep 3600'; }
pi_pane=$(new_pane)
claude_pane=$(new_pane)
state claude-1 "$claude_pane" idle /r/claude-repo
# Claude Code keeps records, which name the Claude session and not the pi one:
# liveness by the records must not take the pi session for ended
mkdir -p "$run/home/.claude/sessions"
echo "{\"sessionId\":\"claude-1\",\"pid\":$live,\"cwd\":\"/r/claude-repo\"}" >"$run/home/.claude/sessions/$live.json"

# the extension under node, pi's events fed to it by line; PI_ENV holds extra
# environment words. Its pid is the one the extension records
start_pi() { # $1 pane, $2 session id, $3 provider
  coproc DRV { in_scratch env ${PI_ENV:-} TMUX_PANE="$1" PI_CWD=/r/pi-repo node "$driver" "$extension" "$2" "$3"; }
  read -r -t 20 -u "${DRV[0]}" pid
}
event() { # $1 event line
  echo "$1" >&"${DRV[1]}"
  read -r -t 10 -u "${DRV[0]}" _
}
# `session_id state agent provider tmux_pane` of each session, sorted by session id
listing_of() { # $1.. a gather command
  in_scratch "$@" </dev/null 2>/dev/null |
    jq -r '"\(.session_id) \(.state) \(.agent // "-") \(.provider // "-") \(.tmux_pane)"' | sort
}
both_listings() { # $1 description, $2 expected lines
  check "claude-sessions: $1" test "$(listing_of "$repo/bin/claude-sessions")" = "$2"
  check "claude-sidebar-loop sessions: $1" test "$(listing_of "$BINARY" sessions)" = "$2"
}
claude_line="claude-1 idle - - $claude_pane"

start_pi "$pi_pane" pi-1 strata
event session_start
both_listings "a pi session at start is idle, next to the Claude one" "$claude_line
pi-1 idle pi strata $pi_pane"
event agent_start
both_listings "working from agent_start" "$claude_line
pi-1 working pi strata $pi_pane"
event ui_prompt_start
both_listings "waiting while a prompt is shown" "$claude_line
pi-1 waiting pi strata $pi_pane"
event ui_prompt_end
both_listings "working again once the prompt is answered" "$claude_line
pi-1 working pi strata $pi_pane"
event agent_end
both_listings "agent_end is not the idle signal" "$claude_line
pi-1 working pi strata $pi_pane"
event agent_settled
both_listings "idle once pi settles" "$claude_line
pi-1 idle pi strata $pi_pane"

# the file is the Claude hooks' shape, with the pi fields beside it
check "the state file holds a pid, a cwd, a pane and an age" test \
  "$(jq -c '[.pid == '"$pid"', .cwd, .tmux_pane == "'"$pi_pane"'", (.since | type), .turn, .waits]' "$run/state/claude-sessions/pi-1.json")" \
  = '[true,"/r/pi-repo",true,"number",false,[]]'

# the rows: a label on each, the pi session's pane to jump to
rows=$(in_scratch "$SIDEBAR" rows </dev/null 2>/dev/null | tr '\0' '\n' | sed $'s/\x1b\\[[0-9;]*m//g')
check "claude-sidebar rows labels the pi session [pi-strata]" grep -q 'pi-repo .*\[pi-strata\]' <<<"$rows"
check "claude-sidebar rows labels the Claude session [claude]" grep -q 'claude-repo .*\[claude\]' <<<"$rows"
check "claude-sidebar rows lists the pi session's pane to jump to" grep -q "^	$pi_pane	" <<<"$rows"

# a model of another provider changes the label
event "model_select local"
check "a changed provider is the label" test "$(listing_of "$BINARY" sessions | grep -c ' pi local ')" = 1
check "claude-sidebar rows says [pi-local]" grep -q '\[pi-local\]' < <(in_scratch "$SIDEBAR" rows </dev/null 2>/dev/null | tr '\0' '\n')

# the session ends: pi's shutdown removes the file
event session_shutdown
check "session_shutdown removes the state file" test ! -e "$run/state/claude-sessions/pi-1.json"
both_listings "an ended session is not listed" "$claude_line"
kill "$pid" 2>/dev/null; { wait "$DRV_PID"; } 2>/dev/null

# a process killed without a shutdown: its pid is gone, and the listing
# removes the file
start_pi "$pi_pane" pi-2 strata
event session_start
check "a second pi session is listed" test "$(listing_of "$BINARY" sessions | grep -c '^pi-2 ')" = 1
kill -9 "$pid"; { wait "$DRV_PID"; } 2>/dev/null
check "its file is still there before anything reads it" test -e "$run/state/claude-sessions/pi-2.json"
both_listings "a pi session whose pid is gone is not listed" "$claude_line"
check "and its file is removed" test ! -e "$run/state/claude-sessions/pi-2.json"
check "the Claude session's file is not" test -e "$run/state/claude-sessions/claude-1.json"

# not sessions: a pi run outside the TUI, or outside tmux
PI_ENV='PI_MODE=print' start_pi "$pi_pane" pi-3 strata
event session_start
event agent_start
check "a pi -p run writes no state file" test ! -e "$run/state/claude-sessions/pi-3.json"
kill "$pid"; { wait "$DRV_PID"; } 2>/dev/null
coproc DRV { in_scratch env -u TMUX_PANE node "$driver" "$extension" pi-4 strata; }
read -r -t 20 -u "${DRV[0]}" pid
event session_start
check "a pi run outside tmux writes no state file" test ! -e "$run/state/claude-sessions/pi-4.json"
kill "$pid"; { wait "$DRV_PID"; } 2>/dev/null
exit $fail
