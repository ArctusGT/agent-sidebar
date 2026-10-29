#!/usr/bin/env bash
# Check that `claude-tmux-status wait` run without $TMUX_PANE, as a `claude
# daemon` runs a background job's hooks, marks @claude_wait on the window of
# the pane showing the job, unless that window is looked at (a hook that came
# over ssh marks it regardless). It sets nothing for a session no pane shows,
# and rings no bell on the pane or a client.
#   wait-daemon.sh     (runs the repo's bin/claude-tmux-status and claude-sessions)
# A throwaway tmux server, -L chkwaitd, stands for the usual tmux. A client on
# a pty, run under script(1), is a client that would hear a bell; a
# control-mode client attached to one session is someone looking at it. Changes nothing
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
# a pane's bell is a byte written to its tty, which cat reads from here
tmux_on chkwaitd pipe-pane -t "$unwatched" -O 'cat >"'"$run"'/unwatched.out"'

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
pane_bells() { tr -cd '\a' <"$run/unwatched.out" 2>/dev/null | wc -c | tr -d ' '; }
bells() { tr -cd '\a' <"$run/relay.out" | wc -c | tr -d ' '; }

# positive control: a bell written to the pane's tty and to the client's reaches both captures
printf '\a' >"$(tmux_on chkwaitd display -p -t "$unwatched" '#{pane_tty}')"
printf '\a' >"$(tmux_on chkwaitd list-clients -t relay -F '#{client_tty}')"
sleep 0.5
check "the captures hear a bell" test "$(pane_bells)" -ge 1 -a "$(bells)" -ge 1
pane_bells_before=$(pane_bells)
hook 1
sleep 0.5
check "an unwatched pane rings no bell" test "$(pane_bells)" -eq "$pane_bells_before"
check "an unwatched pane's window is marked" test "$(waiting "$unwatched")" = 1
hook 2
check "a watched pane's window is left alone" test -z "$(waiting "$watched")"
marks() { tmux_on chkwaitd list-windows -a -F '#{window_id}=#{@claude_wait}'; }
bells_before=$(bells) marks_before=$(marks)
hook 3
sleep 0.5
check "a session no pane shows marks nothing more" test "$(marks)" = "$marks_before"
check "a session no pane shows rings no relay" test "$(bells)" -eq "$bells_before"
# over ssh an attached, active window can still be one the workstation does not show
printf '{"session_id":"%s"}' "$(sid 2)" |
  in_scratch env -u TMUX -u TMUX_PANE SSH_CONNECTION="1 2 3 4" "$repo/bin/claude-tmux-status" wait
check "a watched pane's window is marked when the hook came over ssh" test "$(waiting "$watched")" = 1
exit $fail
