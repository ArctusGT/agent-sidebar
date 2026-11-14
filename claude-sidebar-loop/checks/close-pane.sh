#!/usr/bin/env bash
# Check the frame's M-w closes the focused pane, as the slice standalone/007 asks,
# and asks before closing a pane running Claude.
#   close-pane.sh (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Changes nothing outside its temporary directory; kills only its own four
# tmux servers.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
# Four throwaway tmux servers: -L chkclosef is the frame, loading the repo's
# tmux/tmux-frame.conf under a HOME of its own, -L chkclosew the usual tmux
# its right pane attaches to, -L chkcloseh a host's tmux, which a stub ssh
# reaches and whose clients sit in windows of the usual tmux, and -L chkcloseo
# holds the terminal the frame's client runs in. M-w is pressed with
# `send-keys -K` on that client, so the frame's own key table takes it.
for s in f w h o; do claim_server chkclose$s; done
scratch chkclosew
# lib's stub tmux reaches the usual tmux where TMUX is unset; the stub ssh
# runs its command with CLOSE_HOST set, which reaches the host's tmux instead
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
if [ -n "\$TMUX" ]; then exec "$real_tmux" "\$@"; fi
if [ -n "\$CLOSE_HOST" ]; then exec "$real_tmux" -L chkcloseh "\$@"; fi
exec "$real_tmux" -L chkclosew "\$@"
STUB
cat >"$run/bin/ssh" <<'STUB'
#!/bin/sh
for last; do :; done
exec env -u TMUX -u TMUX_PANE CLOSE_HOST=1 sh -c "$last"
STUB
chmod +x "$run/bin/tmux" "$run/bin/ssh"
cleanup() {
  for s in f w h o; do tmux_on chkclose$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
conf=$repo/tmux/tmux-frame.conf
keys_file=$run/home/.config/claude-sidebar/keybindings
mkdir -p "$run/home/.local/bin" "${keys_file%/*}"
ln -s "$SIDEBAR" "$run/home/.local/bin/claude-sidebar"
ln -s "$repo/bin/tmux-mirror" "$run/home/.local/bin/tmux-mirror"

f() { tmux_on chkclosef "$@"; }
w() { tmux_on chkclosew "$@"; }
h() { tmux_on chkcloseh "$@"; }
elsewhere_attached() { [[ -n $(w list-clients -t elsewhere -F x) ]]; }
relay_attached() { [[ -n $(h list-clients -t host -F x) ]]; }
decoy_attached() { [[ -n $(h list-clients -t decoy -F x) ]]; }
# a command in the scratch environment, with no tmux of the caller's
scratch_env() { env -u TMUX -u TMUX_PANE -u XDG_CONFIG_HOME PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" "$@"; }
is() { [[ $1 == "$2" ]]; }
wait_for() { # $1 what, then a command
  local what=$1
  shift
  for _ in $(seq 100); do "$@" && return 0; sleep 0.05; done
  echo "FAIL  timed out waiting for $what"; fail=1; return 1
}
panes_of() { "$@" list-panes -a -F '#{pane_id}' | sort | tr '\n' ' '; }
count() { "$@" list-panes -a -F x | wc -l; }
floats() { f list-panes -F '#{pane_floating_flag}' | grep -c 1; }
# press $1, M-w by default, on the frame's client, and let its run-shell settle
press() {
  f send-keys -K -c "$client" "${1:-M-w}"
  sleep 0.7
}

# the usual tmux: the sessions the checks use, and a window for the host's relay
w new-session -d -s work -x 120 -y 40 'sleep 3600'
w set -g default-terminal tmux-256color
w set -g status off
solo=$(w new-session -d -P -F '#{pane_id}' -s solo -x 120 -y 40 'sleep 3600')
two_a=$(w display -p -t work: '#{pane_id}')
two_b=$(w split-window -P -F '#{pane_id}' -t "$two_a" 'sleep 3600')
w select-pane -t "$two_a"
# a window of its own beside the one the checks close, so closing its last pane leaves the session
w new-window -d -t work: 'sleep 3600'
# the host: a session of two panes
h new-session -d -s host -x 120 -y 40 'sleep 3600'
h set -g status off
host_a=$(h display -p -t host: '#{pane_id}')
host_b=$(h split-window -P -F '#{pane_id}' -t "$host_a" 'sleep 3600')
h select-pane -t "$host_a"
# another client of the host, on a session of its own and older than the relay's:
# the first a `list-clients` finds, which M-w must not take for the relay's
decoy_a=$(h new-session -d -P -F '#{pane_id}' -s decoy -x 120 -y 40 'sleep 3600')
decoy_b=$(h split-window -P -F '#{pane_id}' -t "$decoy_a" 'sleep 3600')
w new-window -d -t work: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkcloseh attach -t decoy"
wait_for "the decoy client" decoy_attached
# the relay window: a client of the host's tmux, inside the usual tmux, tagged
# as ssh-tmux tags it, and recorded on the host as @relay_client_chkws as ssh-tmux does
relay=$(w new-window -d -P -F '#{window_id}' -t work: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkcloseh attach -t host")
w set -w -t "$relay" @ssh_tmux fakehost
wait_for "the relay's client" relay_attached
h set -g @relay_client_chkws "$(h list-clients -t host -F '#{client_pid}')"

# the frame: its right pane a client of the usual tmux, its left the sidebar's place
start_frame() { # $1 the right pane's command, $2 the keybindings file's content, if any
  f kill-server 2>/dev/null
  tmux_on chkcloseo kill-server 2>/dev/null
  rm -f "$keys_file"
  [[ -z $2 ]] || printf '%s\n' "$2" >"$keys_file"
  scratch_env "$real_tmux" -L chkclosef -f "$conf" new-session -d -s frame -x 140 -y 40 "$1"
  f set -p @frame_main 1
  f split-window -hbf -l 44 'sleep 3600'
  f set -p @claude_sidebar 1
  # the frame's keys are bound by a run-shell the conf starts
  wait_for "the frame's keys" keys_bound
  tmux_on chkcloseo -f /dev/null new-session -d -s o -x 140 -y 40 \
    "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkclosef attach -t frame"
  wait_for "the frame's client" has_client
  client=$(f list-clients -F '#{client_name}' | head -1)
}
bound_key() { f list-keys -T root | grep -q " $1 "; }
not() { ! "$@"; }
keys_bound() { [[ -n $(f show -gqv @frame_keys) ]]; }
has_client() { [[ -n $(f list-clients -F x) ]]; }
right() { f list-panes -F '#{@frame_main} #{pane_id}' | awk '$1 == 1 {print $2}'; }
sidebar() { f list-panes -F '#{@claude_sidebar} #{pane_id}' | awk '$1 == 1 {print $2}'; }
attach_work="env -u TMUX -u TMUX_PANE '$real_tmux' -L chkclosew attach -t work"

start_frame "$attach_work"
check "M-w is bound in the frame" bound_key M-w

# a mirror float: the float shows two_b of the usual tmux, and has the focus
f new-pane -P -F '#{pane_id}' "'$run/home/.local/bin/tmux-mirror' show '$two_b'" >/dev/null
sleep 0.5
check "a float is up" is "$(floats)" 1
before=$(panes_of w)
press
check "float: M-w closes the float" is "$(floats)" 0
check "float: the mirrored pane keeps running" is "$(panes_of w)" "$before"
check "float: the frame's right pane and the sidebar remain" is "$(f list-panes -F x | wc -l)" 2

# the right pane, on a window of two panes: its active pane closes, the other remains
f select-pane -t "$(right)"
w select-window -t "$two_a"
check "right pane: the window holds two panes" is "$(w list-panes -t "$two_a" | wc -l)" 2
# another client of the usual tmux, on a session of two panes and used since the
# frame's: M-w must close the frame's client's pane, not this one's
w new-session -d -s elsewhere -x 120 -y 40 'sleep 3600'
w split-window -t elsewhere: 'sleep 3600'
tmux_on chkcloseo new-window -d -t o: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkclosew attach -t elsewhere"
wait_for "the other client" elsewhere_attached
tmux_on chkcloseo send-keys -t o:1 x
elsewhere_before=$(w list-panes -t elsewhere -F '#{pane_id}' | sort | tr '\n' ' ')
press
check "right pane: the active pane is closed" is "$(panes_of w | grep -c "$two_a")" 0
check "right pane: the other pane remains" is "$(panes_of w | grep -c "$two_b")" 1
check "right pane: another client's session keeps both its panes" is "$(w list-panes -t elsewhere -F '#{pane_id}' | sort | tr '\n' ' ')" "$elsewhere_before"

# the sidebar focused: nothing closes
f select-pane -t "$(sidebar)"
before=$(panes_of w)
before_frame=$(panes_of f)
press
check "sidebar: nothing closes in the usual tmux" is "$(panes_of w)" "$before"
check "sidebar: nothing closes in the frame" is "$(panes_of f)" "$before_frame"

# the last pane of a window that is not its session's last: the window goes, the frame stays
f select-pane -t "$(right)"
windows=$(w list-windows -t work -F x | wc -l)
press
check "last pane of a window: the window closes" is "$(w list-windows -t work -F x | wc -l)" $((windows - 1))
check "last pane of a window: the frame stays open" test "$(f list-panes -F x | wc -l)" -eq 2

# the last pane of a session's only window is left, and said so
w switch-client -c "$(w list-clients -F '#{client_name}' | head -1)" -t solo
sleep 0.3
press
check "only pane of the session: left" is "$(w list-panes -t solo -F '#{pane_id}')" "$solo"
check "only pane of the session: the frame stays open" test "$(f list-panes -F x | wc -l)" -eq 2

# a pane running Claude, beside another: asked about, and left on anything but yes
# (the close-entry check holds the yes).
# A copy of sleep named claude is what tmux reads as its command
cp "$(command -v sleep)" "$run/bin/claude"
agent=$(w new-session -d -P -F '#{pane_id}' -s agent -x 120 -y 40 "'$run/bin/claude' 3600")
w split-window -d -t "$agent" 'sleep 3600'
w switch-client -c "$(w list-clients -F '#{client_name}' | head -1)" -t agent
sleep 0.3
check "claude: the pane reads as claude" is "$(w display -p -t "$agent" '#{pane_current_command}')" claude
press
check "claude: it asks" grep -qF "(y/n)" <<<"$(tmux_on chkcloseo capture-pane -p -t o:)"
f send-keys -K -c "$client" n
sleep 0.5
check "claude: the pane running Claude is left" is "$(w list-panes -t agent -F x | wc -l)" 2

# through a relay: the pane closes on the host's tmux
w switch-client -c "$(w list-clients -F '#{client_name}' | head -1)" -t "$relay"
sleep 0.3
check "relay: the host's window holds two panes" is "$(h list-panes -t host: | wc -l)" 2
w_before=$(panes_of w)
press
check "relay: the host's active pane is closed" is "$(h list-panes -t host: -F '#{pane_id}')" "$host_b"
check "relay: the usual tmux closes nothing" is "$(panes_of w)" "$w_before"
check "relay: another client's session keeps both its panes" is "$(h list-panes -t decoy -F x | wc -l)" 2
press
check "relay: the host's last pane is left" is "$(h list-panes -t host: -F '#{pane_id}')" "$host_b"

# a keybindings file moving the action: M-w is unbound and reaches the right pane
start_frame "stty raw -echo; cat -v" "close-pane M-q"
check "moved: M-w is unbound" not bound_key M-w
check "moved: M-q is bound" bound_key M-q
f select-pane -t "$(right)"
press
check "moved: the right pane's program receives M-w" grep -qF "^[w" <(f capture-pane -p -t "$(right)")
exit $fail
