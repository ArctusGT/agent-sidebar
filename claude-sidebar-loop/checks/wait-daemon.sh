#!/usr/bin/env bash
# Check that `claude-tmux-status wait` run without $TMUX_PANE, as a `claude
# daemon` runs a background job's hooks, marks @claude_wait on the window of
# the pane showing the job, unless that window is looked at, and sets nothing
# for a session no pane shows, which still rings the relay client.
#   wait-daemon.sh     (runs the repo's bin/claude-tmux-status and claude-sessions)
# A throwaway tmux server, -L chkwaitd, stands for the usual tmux. A client on
# a pty, run under script(1), is the relay (@relay_client); a control-mode
# client attached to one session is someone looking at it. Changes nothing
# outside its temporary directory; kills only its own server.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
source "$(dirname "$0")/lib.sh"
claim_server chkwaitd
scratch chkwaitd
cleanup() { tmux_on chkwaitd kill-server 2>/dev/null; kill $live $(jobs -p) 2>/dev/null; rm -rf "$run"; }
trap cleanup EXIT

unwatched=$(tmux_on chkwaitd new-session -d -P -F '#{pane_id}' -s unwatched -x 120 -y 40 'sleep 3600')
watched=$(tmux_on chkwaitd new-session -d -P -F '#{pane_id}' -s watched -x 120 -y 40 'sleep 3600')
relay_on=$(tmux_on chkwaitd new-session -d -P -F '#{pane_id}' -s relay -x 120 -y 40 'sleep 3600')
sleep 3600 | tmux_on chkwaitd -C attach -t watched >/dev/null &
sleep 3600 | script -qfc "env -u TMUX '$real_tmux' -L chkwaitd attach -t relay" "$run/relay.out" >/dev/null &
sleep 1
tmux_on chkwaitd set -g @relay_client "$(tmux_on chkwaitd list-clients -t relay -F '#{client_name}')"

# state files with no tmux_pane, so only the @claude_attach tag on each pane
# says which pane shows which session
sid() { printf '%08d-0000-4000-8000-000000000000' "$1"; }
for n in 1 2 3; do state "$(sid $n)" "" idle; done
tmux_on chkwaitd set -p -t "$unwatched" @claude_attach "$(sid 1)"
tmux_on chkwaitd set -p -t "$watched" @claude_attach "$(sid 2)"

# hook JSON on stdin, no TMUX_PANE, no SSH_CONNECTION
hook() { # $1 session number
  printf '{"session_id":"%s"}' "$(sid "$1")" |
    in_scratch env -u TMUX -u TMUX_PANE -u SSH_CONNECTION "$repo/bin/claude-tmux-status" wait
}
waiting() { tmux_on chkwaitd display -p -t "$1" '#{@claude_wait}'; }
bells() { tr -cd '\a' <"$run/relay.out" | wc -c | tr -d ' '; }

hook 1
check "an unwatched pane's window is marked" test "$(waiting "$unwatched")" = 1
hook 2
check "a watched pane's window is left alone" test -z "$(waiting "$watched")"
marks() { tmux_on chkwaitd list-windows -a -F '#{window_id}=#{@claude_wait}'; }
bells_before=$(bells) marks_before=$(marks)
hook 3
sleep 0.5
check "a session no pane shows marks nothing more" test "$(marks)" = "$marks_before"
check "a session no pane shows still rings the relay" test "$(bells)" -gt "$bells_before"
exit $fail
