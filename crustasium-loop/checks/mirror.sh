#!/usr/bin/env bash
# Check the frame's `mirror` key: pressed in the right pane, the sidebar or a
# float, it opens one float whose @mirror names the active pane of the window
# the right pane shows, not that of another client of the usual tmux; the
# float shows that pane, takes focus and closes on M-w, the pane carrying on.
# From an ssh-tmux window, @mirror names the pane this workstation's relay
# client shows on the host, and the host; with no relay client recorded, no
# float opens and the frame says so.
# Takes nothing.
#   mirror.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Runs in tmux servers of its own, -L chkmiru (the usual one), chkmirf (the
# frame, loading the repo's tmux/tmux-frame.conf) and chkmirh (a host), with a
# stub ssh; changes nothing outside its temporary directory.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in u f h; do claim_server chkmir$s; done
scratch chkmiru
cleanup() {
  for s in f u h; do tmux_on chkmir$s kill-server 2>/dev/null; done
  kill $live $(jobs -p) 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
u() { tmux_on chkmiru "$@"; }
f() { tmux_on chkmirf "$@"; }
h() { tmux_on chkmirh "$@"; }
# the host: its tmux is the one on its PATH, and its HOME its own
mkdir -p "$run/host/bin"
cat >"$run/host/bin/tmux" <<STUB
#!/bin/sh
exec "$real_tmux" -L chkmirh "\$@"
STUB
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
exec env -u TMUX -u TMUX_PANE HOME=$run/host PATH=$run/host/bin:/usr/bin:/bin sh -c "\$last"
STUB
chmod +x "$run/host/bin/tmux" "$run/bin/ssh"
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
# the @mirror of any pane that is not a float, whose wheel it would take
strays() { f list-panes -F '#{?pane_floating_flag,,#{@mirror}}' | grep .; }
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
check "and marks no other pane" test -z "$(strays)"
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
check "and marks no other pane" test -z "$(strays)"
close_floats

# the host: a relay client of this workstation's on session `one`, and another
# client, attached after it, on `two`
h -f /dev/null new-session -d -s one -x 120 -y 40 'sleep 3600'
h set -g status off
host_pane=$(h split-window -P -F '#{pane_id}' -t one: 'printf "on the host\\n"; sleep 3600')
h new-session -d -s two -x 120 -y 40 'sleep 3600'
client chkmirh one
relay_pid=$(h list-clients -F '#{client_pid}')
client chkmirh two
relay_window=$(u new-window -P -F '#{window_id}' -t work: 'sleep 3600')
u set -w -t "$relay_window" @ssh_tmux hostx

press M-F
said() { f show-messages | grep -q ' message: no relay client on hostx' && echo said; }
check "with no relay client recorded, the frame says so" until_is said said
check "and opens no float" test -z "$(floats)"

h set -g @relay_client_chkws "$relay_pid"
press M-F
check "from an ssh-tmux window, @mirror names the host's pane and the host" until_is mirrors "$host_pane hostx"
float=$(floats | cut -d' ' -f1)
shows_host() { [[ -n $float ]] && f capture-pane -p -t "$float" | grep -o 'on the host'; }
check "and the float shows that pane" until_is shows_host 'on the host'
exit $fail
