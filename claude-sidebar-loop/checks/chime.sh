#!/usr/bin/env bash
# Check that the loop plays a sound for a session the frame is not showing,
# through a stub player that only logs its arguments: the request sound
# (Ping) when a session starts waiting, local or on a remote host, and the
# done sound (Glass) when its turn closes. It plays nothing for the session
# the frame's right pane shows, for the states found when the loop starts,
# for a host that did not answer and then does, or with
# CLAUDE_SIDEBAR_CHIME=off.
#   chime.sh        (BINARY chooses the claude-sidebar-loop, as in lib.sh)
# Two throwaway tmux servers: -L chkchime is the frame (a right pane attached
# to the usual tmux, and the loop), -L chkchimeu the usual tmux, reached
# through a tmux wrapper on PATH whenever TMUX is unset. Sessions are state
# files under the check's own XDG_STATE_HOME; the remote host `far` is a stub
# ssh, and `afplay` a stub on PATH, never real audio. Takes about 30 s.
# Changes nothing outside its temporary directory; kills only its own two
# servers and its own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
frame_tmux() { tmux_on chkchime "$@"; }
usual_tmux() { tmux_on chkchimeu "$@"; }
claim_server chkchime
claim_server chkchimeu
scratch chkchimeu
cleanup() {
  frame_tmux ls >/dev/null 2>&1 && frame_tmux kill-server
  usual_tmux ls >/dev/null 2>&1 && usual_tmux kill-server
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
cache=$run/cache
mkdir "$cache"; mkfifo "$cache/kick"

# the stub player: its arguments, a line a run
printf '#!/bin/sh\necho "$*" >>"%s/played"\n' "$run" >"$run/bin/afplay"
chmod +x "$run/bin/afplay"
: >"$run/played"
# the stub ssh: `far` answers one session, from far.out, unless far.down is there
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
[ -e "$run/far.down" ] && exit 255
cat "$run/far.out"
STUB
chmod +x "$run/bin/ssh"
far() { # $1 state of the session far answers
  printf '{"session_id":"00000000-0000-4000-8000-0000000000f1","pid":1,"cwd":"/r/far","repo":"/r/far","tmux_pane":"%%71","entrypoint":"cli","state":"%s","since":%d,"subagents":0,"context":null}\n\036\n' \
    "$1" "$(date +%s)" >"$run/far.out.new"
  mv "$run/far.out.new" "$run/far.out"
}
far working
printf '[[host]]\nname = "far"\nssh = "far"\n' >"$run/hosts.toml"

# the usual tmux holds a, which its frame shows, and b
pane_a=$(usual_tmux new-session -d -P -F '#{pane_id}' -s work -x 120 -y 40 'sleep 3600')
pane_b=$(usual_tmux new-window -d -P -F '#{pane_id}' -t work: 'sleep 3600')
usual_tmux select-window -t "$pane_a"
sid_a=aaaaaaaa-0000-4000-8000-000000000001
sid_b=bbbbbbbb-0000-4000-8000-000000000002
state $sid_a "$pane_a" idle
state $sid_b "$pane_b" working

loop() { # $1.. extra environment of the loop
  echo "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' $* '$BINARY' '$cache'"
}
frame_tmux new-session -d -s frame -x 160 -y 50 "env -u TMUX -u TMUX_PANE $real_tmux -L chkchimeu attach -t work"
frame_tmux set -p @frame_main 1
side=$(frame_tmux split-window -hbf -l 44 -P -F '#{pane_id}' "$(loop)")

played() { wc -l <"$run/played" | tr -d ' '; }
# a change is made, and a kick has the loop gather it at once
kick() { echo >"$cache/kick"; }
wait_for() { # $1 what, $2 seconds, $3.. test
  local what=$1 secs=$2 t0=$EPOCHREALTIME; shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.05
  done
}
played_count() { [[ $(played) == "$1" ]]; }
last_played() { tail -1 "$run/played"; }
# the loop has gathered, and a few times past it, with the player run $1 times
stays_at() { kick; sleep 0.6; kick; sleep 1.4; [[ $(played) == "$1" ]]; }

wait_for "the first rows" 10 test -e "$cache/ready"
sleep 1.5
check "the states found as the loop starts play nothing" stays_at 0

state $sid_b "$pane_b" waiting; kick
wait_for "the request sound" 5 played_count 1
check "a session starting to wait plays the request sound, once" test "$(last_played)" = "/System/Library/Sounds/Ping.aiff"
check "and the player ran once" stays_at 1

state $sid_b "$pane_b" working; kick
check "its turn resuming plays nothing" stays_at 1
state $sid_b "$pane_b" idle; kick
wait_for "the done sound" 5 played_count 2
check "a turn closing plays the done sound" test "$(last_played)" = "/System/Library/Sounds/Glass.aiff"

state $sid_a "$pane_a" working; kick; sleep 0.6
state $sid_a "$pane_a" idle; kick; sleep 0.6
state $sid_a "$pane_a" waiting; kick
check "the session the frame shows plays nothing, turn closing or waiting" stays_at 2

far waiting; kick
wait_for "the request sound for far" 5 played_count 3
check "a remote host's session starting to wait plays the request sound here" test "$(last_played)" = "/System/Library/Sounds/Ping.aiff"
far working; kick; sleep 1.5
touch "$run/far.down"; kick; sleep 2.5
far idle
rm "$run/far.down"; kick
check "a host answering again plays nothing for what changed while it did not" stays_at 3

# off: the same change that played, with the setting
state $sid_b "$pane_b" working
frame_tmux respawn-pane -k -t "$side" "$(loop CLAUDE_SIDEBAR_CHIME=off)"
sleep 2
state $sid_b "$pane_b" waiting; kick
check "CLAUDE_SIDEBAR_CHIME=off plays nothing for a session starting to wait" stays_at 3
state $sid_b "$pane_b" working; kick; sleep 0.6
state $sid_b "$pane_b" idle; kick
check "and nothing for a turn closing" stays_at 3
exit $fail
