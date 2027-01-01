#!/usr/bin/env bash
# Check the frame's `mirror` key: pressed in the right pane, the sidebar or a
# float, it opens one float whose @mirror names the active pane of the window
# the right pane shows, not that of another client of the usual tmux; the
# float shows that pane, takes focus and closes on M-w, the pane carrying on.
# Takes nothing.
#   mirror.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Runs in tmux servers of its own, -L chkmiru (the usual one) and chkmirf (the
# frame, loading the repo's tmux/tmux-frame.conf); changes nothing outside its
# temporary directory.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in u f; do claim_server chkmir$s; done
scratch chkmiru
cleanup() {
  for s in f u; do tmux_on chkmir$s kill-server 2>/dev/null; done
  kill $live $(jobs -p) 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
u() { tmux_on chkmiru "$@"; }
f() { tmux_on chkmirf "$@"; }
mkdir -p "$run/home/.local/bin"
ln -s "$SIDEBAR" "$run/home/.local/bin/crustasium"
ln -s "$repo/bin/tmux-mirror" "$run/home/.local/bin/tmux-mirror"

# a client of server $1's session $2, on a pty of its own
client() { # $1 server, $2 session
  local before
  before=$(tmux_on "$1" list-clients -F x | wc -l)
  sleep 3600 | script -qfc "env -u TMUX TERM=tmux-256color '$real_tmux' -L $1 attach -t $2" /dev/null >/dev/null &
  for _ in $(seq 100); do [[ $(tmux_on "$1" list-clients -F x | wc -l) -gt $before ]] && return; sleep 0.1; done
}

# the usual tmux: `work`, whose window has two panes, the second active
u -f /dev/null new-session -d -s work -x 120 -y 40 'sleep 3600'
u set -g status off
active=$(u split-window -d -P -F '#{pane_id}' -t work: 'printf "in the mirrored pane\n"; sleep 3600')
u select-pane -t "$active"
u new-session -d -s other -x 120 -y 40 'sleep 3600'

# the frame, as tmux-frame lays it out: the sidebar's stand-in, then the right
# pane with a client of `work`, and a client of its own to press keys in
env -u TMUX -u TMUX_PANE PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" \
  "$real_tmux" -L chkmirf -f "$repo/tmux/tmux-frame.conf" new-session -d -s frame -x 120 -y 40 \
  "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkmiru attach -t work"
right=$(f display -p '#{pane_id}')
f set -p -t "$right" @frame_main 1
sidebar=$(f split-window -hbf -l 20 -P -F '#{pane_id}' 'sleep 3600')
f set -p -t "$sidebar" @claude_sidebar 1
f select-pane -t "$right"
client chkmirf frame
frame_client=$(f list-clients -F '#{client_name}')
for _ in $(seq 100); do [[ -n $(f show -gqv @frame_keys) && -n $(u list-clients -F x) ]] && break; sleep 0.05; done
# a second client of the usual tmux, on another session, attached last
client chkmiru other

press() { f send-keys -K -c "$frame_client" "$1"; }
# the frame's floats, each as `pane @mirror`
floats() { f list-panes -F '#{?pane_floating_flag,#{pane_id} #{@mirror},}' | grep .; }
mirrors() { floats | cut -d' ' -f2-; }
until_is() { # $1 command, $2 its wanted output
  for _ in $(seq 60); do [[ $($1) == "$2" ]] && return 0; sleep 0.1; done
  return 1
}
close_floats() {
  local p
  for p in $(floats | cut -d' ' -f1); do f kill-pane -t "$p"; done
}

press M-F
check "M-S-f in the right pane opens one float mirroring its active pane" until_is mirrors "$active"
float=$(floats | cut -d' ' -f1)
shows() { [[ -n $float ]] && f capture-pane -p -t "$float" | grep -o 'in the mirrored pane'; }
check "the float shows that pane" until_is shows 'in the mirrored pane'
check "the float has focus" test "$(f display -p '#{pane_id}')" = "$float"
both="$active"$'\n'"$active"
press M-S-f
check "pressed in a float, it mirrors the right pane's active pane" until_is mirrors "$both"
press M-w
check "M-w closes the float" until_is mirrors "$active"
press M-w
check "and the other" until_is mirrors ""
check "the mirrored pane carries on" test "$(u display -p -t "$active" '#{pane_id}')" = "$active"

f select-pane -t "$sidebar"
press M-S-F
check "pressed in the sidebar, it mirrors the right pane's active pane" until_is mirrors "$active"
exit $fail
