#!/usr/bin/env bash
# Check the frame's M-w with the sidebar focused closes the window of the entry
# under its cursor, as the slice standalone/016 asks: after a prompt that only
# `y` answers, the whole window of an entry with a pane goes, on this host and
# on a host through a stub ssh, and nothing else; a window that is its tmux
# session's last goes too, and the client in the frame's right pane moves to
# another session, or, where there is no other session, is refused with a message
# before any prompt; a background entry is stopped with `claude stop` on its job
# id; a heading does nothing; from the right pane M-w asks about the window of a
# pane running Claude, on this host and through a relay, and closes any other pane
# as before.
#   close-entry.sh (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Five throwaway tmux servers: -L chkcef is the frame, loading the repo's
# tmux/tmux-frame.conf under a HOME of its own, with the real sidebar in its
# left pane; -L chkcew the usual tmux its right pane attaches to; -L chkceh a
# host's, which the stub ssh reaches; -L chkceo the terminal the frame's
# client runs in, and -L chkcex a stand-in for the usual tmux with one session
# only. M-w and the answer are typed with `send-keys -K` on that client, so
# the frame's own keys take them. A stub `claude` answers
# `claude agents --json` and records `stop`. Takes about a minute. Changes
# nothing outside its temporary directory; kills only its own servers and its
# own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in f w h o x; do claim_server chkce$s; done
scratch chkcew
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
if [ -n "\$TMUX" ]; then exec "$real_tmux" "\$@"; fi
if [ -n "\$CE_HOST" ]; then exec "$real_tmux" -L chkceh "\$@"; fi
if [ -n "\$CE_ONLY" ]; then exec "$real_tmux" -L chkcex "\$@"; fi
exec "$real_tmux" -L chkcew "\$@"
STUB
cat >"$run/bin/claude" <<STUB
#!/bin/sh
case "\$1" in
  agents) echo '[{"sessionId":"bbbbbbbb-0000-4000-8000-00000000000b","id":"job42"}]' ;;
  stop) echo "\$2" >>"$run/stopped" ;;
  *) exec sleep 3600 ;;
esac
STUB
ln -s "$repo/bin/claude-sessions" "$run/bin/claude-sessions"
chmod +x "$run/bin/tmux" "$run/bin/claude"
cleanup() {
  for s in f w h o x; do tmux_on chkce$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
conf=$repo/tmux/tmux-frame.conf
mkdir -p "$run/home/.local/bin" "$run/home/.config"
ln -s "$SIDEBAR" "$run/home/.local/bin/claude-sidebar"
ln -s "$BINARY" "$run/home/.local/bin/claude-sidebar-loop"
cache=$run/claude-sidebar
# a repo holding hotkey 1 with no session: an empty slot, the first entry
mkdir -p "$run/state/claude-sidebar"
printf '1\t\t/r/nosession\n' >"$run/state/claude-sidebar/pins"
printf '[[host]]\nname = "far"\nssh = "far"\n' >"$run/hosts.toml"
CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml

f() { tmux_on chkcef "$@"; }
w() { tmux_on chkcew "$@"; }
h() { tmux_on chkceh "$@"; }
o() { tmux_on chkceo "$@"; }
x() { tmux_on chkcex "$@"; }
is() { [[ $1 == "$2" ]]; }
wait_for() { # $1 what, then a command
  local what=$1
  shift
  for _ in $(seq 150); do "$@" && return 0; sleep 0.1; done
  echo "FAIL  timed out waiting for $what"; fail=1; return 1
}
windows_of() { "$@" list-windows -a -F '#{session_name}:#{window_name}' | sort | tr '\n' ' '; }
# a copy of sleep named claude is what tmux reads as a pane's command
mkdir "$run/pane"
cp "$(command -v sleep)" "$run/pane/claude"
# macOS kills a copied system binary, whose signature no longer fits
command -v codesign >/dev/null && codesign -s - --force "$run/pane/claude" 2>/dev/null
# the usual tmux's sessions the checks use: each window is named for what it is
w new-session -d -s main -n main -x 120 -y 40 'sleep 3600'
# two Claude panes, in one window of three panes
two=$(w new-window -d -P -F '#{pane_id}' -t main: -n two "$run/pane/claude" 3600)
w split-window -d -t "$two" "$run/pane/claude" 3600
w split-window -d -t "$two" 'sleep 3600'
other=$(w new-window -d -P -F '#{pane_id}' -t main: -n other "$run/pane/claude" 3600)
# a session of one window, the frame's right pane shows
lone=$(w new-session -d -P -F '#{pane_id}' -s lone -n lone -x 120 -y 40 "$run/pane/claude" 3600)
h new-session -d -s hostmain -n hostmain -x 120 -y 40 'sleep 3600'
far=$(h new-window -d -P -F '#{pane_id}' -t hostmain: -n far "$run/pane/claude" 3600)
h split-window -d -t "$far" 'sleep 3600'
state 00000000-0000-4000-8000-0000000000a1 "$two" idle "$run/two"
state 00000000-0000-4000-8000-0000000000a2 "$other" idle "$run/other"
state 00000000-0000-4000-8000-0000000000a3 "$lone" idle "$run/lone"
state bbbbbbbb-0000-4000-8000-00000000000b "" idle "$run/bg"
state cccccccc-0000-4000-8000-00000000000c "" idle "$run/bg"
mkdir -p "$run/two" "$run/other" "$run/lone" "$run/bg"

# the host answers the sidebar's gather with one session, in far's window, and runs
# any other command it is handed on its own side
printf '{"session_id":"00000000-0000-4000-8000-0000000000f1","pid":1,"cwd":"/r/far","repo":"/r/far","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d,"name":"far one","subagents":0,"context":null}\n\036\n' "$far" "$(date +%s)" >"$run/far.out"
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
case "\$last" in *claude-sessions*) cat "$run/far.out"; exit 0 ;; esac
case "\$last" in *--yes*) [ -e "$run/ssh-fails" ] && exit 255 ;; esac
case "\$last" in *--yes*) [ -e "$run/ssh-fails7" ] && exit 7 ;; esac
case "\$last" in *relay_client*) [ -e "$run/ssh-fails-pane" ] && exit 255 ;; esac
exec env -u TMUX -u TMUX_PANE CE_HOST=1 sh -c "\$last"
STUB
chmod +x "$run/bin/ssh"

start="env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' CLAUDE_SIDEBAR_WORKSTATION=chkws '$SIDEBAR'"
attach="env -u TMUX -u TMUX_PANE '$real_tmux' -L chkcew attach -t main"
env -u TMUX -u TMUX_PANE -u XDG_CONFIG_HOME CLAUDE_SIDEBAR_WORKSTATION=chkws PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" \
  "$real_tmux" -L chkcef -f "$conf" new-session -d -s frame -x 160 -y 40 "$attach"
f set -p @frame_main 1
side=$(f split-window -hbf -l 44 -P -F '#{pane_id}' "$start")
f set -p -t "$side" @claude_sidebar 1
keys_bound() { [[ -n $(f show -gqv @frame_keys) ]]; }
wait_for "the frame's keys" keys_bound
o -f /dev/null new-session -d -s o -x 160 -y 40 "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkcef attach -t frame"
has_client() { [[ -n $(f list-clients -F x) ]]; }
wait_for "the frame's client" has_client
client=$(f list-clients -F '#{client_name}' | head -1)
wait_for "the rows" test -s "$cache/rows.0"
wait_for "every entry" grep -q "far one" "$cache/rows.0"

# the item of rows.0 whose session id is $1, from 1
item_of() {
  perl -0ne 'BEGIN { $k = shift } chomp; @f = split /\t/, $_, -1; $i++; if ($f[3] eq $k) { print $i; exit }' "$1" "$cache/rows.0"
}
heading_item() { perl -0ne 'chomp; @f = split /\t/, $_, -1; $i++; if ($f[1] eq "" && $f[3] eq "") { print $i; exit }' "$cache/rows.0"; }
# the item of rows.0 numbered $1: with no session, a hotkey's empty slot
numbered_item() { perl -0ne 'BEGIN { $k = shift } chomp; @f = split /\t/, $_, -1; $i++; if ($f[4] eq $k) { print $i; exit }' "$1" "$cache/rows.0"; }
# puts the sidebar's cursor on item $1, through its fifo
cursor_on() { echo "pos $1" 1<>"$cache/kick"; sleep 0.4; }
# M-w, on the frame's client, with the sidebar focused, until the prompt is up or 5 s have passed
press() { f select-pane -t "$side"; f send-keys -K -c "$client" "$1"; for _ in $(seq 50); do prompt_up && break; sleep 0.1; done; }
# M-w as above, where no prompt is to come: a pause for one to show
press_nothing() { f select-pane -t "$side"; f send-keys -K -c "$client" "$1"; sleep 1.5; }
# the prompt of the frame's client, as drawn, empty where none is up
prompt() { o capture-pane -p -t o: | grep -F "(y/n)" | head -1; }
prompt_up() { [[ -n $(prompt) ]]; }
no_prompt() { [[ -z $(prompt) ]]; }
window_gone() { [[ -z $(${2:-w} list-windows -a -F '#{window_name}' | grep -x "$1") ]]; }
session_gone() { ! w has-session -t "=$1" 2>/dev/null; }
pane_gone() { [[ -z $(w list-panes -a -F '#{pane_id}' | grep -x -e "$1") ]]; }
stopped() { cat "$run/stopped" 2>/dev/null; }
right_session() { w list-clients -F '#{session_name}' | head -1; }

before=$(windows_of w)
before_host=$(windows_of h)

# a window of three panes, two running Claude: asked, naming the window, and
# nothing closes until yes
cursor_on "$(item_of 00000000-0000-4000-8000-0000000000a1)"
press M-w
check "prompt: it is up" prompt_up
check "prompt: it names the tmux session and window" grep -qF "main:" <<<"$(prompt)"
check "prompt: it names the window's name" grep -qF "(two)" <<<"$(prompt)"
check "prompt: it counts the Claude sessions" grep -qF "ending 2 Claude" <<<"$(prompt)"
check "prompt: nothing closed yet" is "$(windows_of w)" "$before"
f send-keys -K -c "$client" n
sleep 0.5
check "no: the prompt is gone" no_prompt
check "no: nothing is closed" is "$(windows_of w)" "$before"
press M-w
f send-keys -K -c "$client" x
sleep 0.5
check "another key: nothing is closed" is "$(windows_of w)" "$before"
press M-w
f send-keys -K -c "$client" Escape
sleep 0.5
check "Escape: nothing is closed" is "$(windows_of w)" "$before"
press M-w
f send-keys -K -c "$client" y
wait_for "the window to close" window_gone two
check "yes: the window is closed" is "$(w list-windows -a -F '#{window_name}' | grep -c '^two$')" 0
check "yes: its three panes are gone" is "$(w list-panes -a -F '#{pane_id}' | grep -c -e "$two")" 0
check "yes: no other window is closed" is "$(windows_of w)" "$(sed 's/main:two //' <<<"$before")"
# a yes reaching a pane since gone, as a stale row's would: tmux names no window
# for it, and an empty target is the current window, which must stay
before=$(windows_of w)
gone_out=$(eval "$start close-entry --yes '' '${two%% *}' '' ''")
check "gone pane: a yes closes nothing" is "$(windows_of w)" "$before"
check "gone pane: it says the pane is gone" grep -qF "is gone: nothing closed" <<<"$gone_out"

# a window of a session of its own, the last of it, which the frame's right
# pane shows: closed, and the client moves to another session
w switch-client -c "$(w list-clients -F '#{client_name}' | head -1)" -t lone
sleep 0.3
check "last window: the right pane shows lone" is "$(right_session)" lone
cursor_on "$(item_of 00000000-0000-4000-8000-0000000000a3)"
press M-w
check "last window: it asks" prompt_up
f send-keys -K -c "$client" y
wait_for "the session to end" session_gone lone
check "last window: the session is gone" is "$(w list-sessions -F '#{session_name}' | grep -c '^lone$')" 0
check "last window: the client remains, on another session" is "$(right_session)" main
check "last window: the frame stays open" test "$(f list-panes -F x | wc -l)" -eq 2

# a background entry: asked, and a yes stops its job
cursor_on "$(item_of bbbbbbbb-0000-4000-8000-00000000000b)"
press M-w
check "background: it asks" prompt_up
check "background: it names the session" grep -qF "bbbbbbbb-0000-4000-8000-00000000000b" <<<"$(prompt)"
f send-keys -K -c "$client" n
sleep 0.5
check "background, no: nothing is stopped" is "$(stopped)" ""
press M-w
f send-keys -K -c "$client" y
wait_for "claude stop" test -s "$run/stopped"
check "background, yes: claude stop runs on its job id" is "$(stopped)" job42

# (A message lasts under a second, so seeing it in the wait is the check.)
# a background entry the daemon has no job for: refused before any prompt
cursor_on "$(item_of cccccccc-0000-4000-8000-00000000000c)"
f select-pane -t "$side"
f send-keys -K -c "$client" M-w
nojob() { o capture-pane -p -t o: | grep -qF "no background job for cccccccc-0000-4000-8000-00000000000c on this host: not stopped"; }
wait_for "the frame's message" nojob && echo "ok    " "no job: the frame says so"
check "no job: no prompt" no_prompt

# a host's entry: asked, naming the host, and the window closes on the host
host_before=$(windows_of h)
cursor_on "$(item_of 00000000-0000-4000-8000-0000000000f1)"
: >"$run/ssh-fails"
press M-w
said_far() { o capture-pane -p -t o: | grep -qF "close: far did not answer"; }
f send-keys -K -c "$client" y
wait_for "the frame's message" said_far && echo "ok    " "host down at the yes: the frame says it did not answer"
check "host down at the yes: nothing closed there" is "$(windows_of h)" "$host_before"
rm "$run/ssh-fails"
# a host failing some other way, with nothing said: the status is reported
: >"$run/ssh-fails7"
press M-w
failed_far() { o capture-pane -p -t o: | grep -qF "close: failed on far (status 7)"; }
f send-keys -K -c "$client" y
wait_for "the frame's message" failed_far && echo "ok    host failing otherwise at the yes: the frame gives the status"
rm "$run/ssh-fails7"
press M-w
check "host: it asks, naming the host" grep -qF "on far" <<<"$(prompt)"
check "host: it counts the Claude sessions there" grep -qF "ending 1 Claude" <<<"$(prompt)"
f send-keys -K -c "$client" y
wait_for "the host's window to close" window_gone far h
check "host: its window is closed" is "$(windows_of h)" "$(sed 's/hostmain:far //' <<<"$host_before")"

# a heading, and a hotkey's slot with no session: nothing is asked
cursor_on "$(heading_item)"
press_nothing M-w
check "heading: nothing is asked" no_prompt
check "empty slot: the slot is listed" test -n "$(numbered_item 1)"
cursor_on "$(numbered_item 1)"
press_nothing M-w
check "empty slot: nothing is asked" no_prompt

# an only session: refused before any prompt, saying so, and nothing closes
tmux_on chkcex new-session -d -s only -n only -x 120 -y 40 'sleep 3600'
only=$(tmux_on chkcex display -p -t only: '#{pane_id}')
only_describe() { in_scratch env CE_ONLY=1 "$SIDEBAR" close-entry --describe "" "$only" "" id; }
only_describe >/dev/null
check "only session: describe refuses with status 3" is $? 3
in_scratch env CE_ONLY=1 TMUX="$(f display -p '#{socket_path}'),0,0" "$SIDEBAR" close-entry "" "$only" "" id
said() { o capture-pane -p -t o: | grep -qF "only session on this host: not closed"; }
wait_for "the frame's message" said && echo "ok    " "only session: the frame says so"
check "only session: no prompt" no_prompt
check "only session: nothing closes" is "$(windows_of x)" "only:only "

# from the right pane, on a pane running Claude: asked about its window, as an
# entry's is; the right pane's session is main, and the pane the active one
right=$(f list-panes -F '#{@frame_main} #{pane_id}' | awk '$1 == 1 {print $2}')
press_right() { f select-pane -t "$right"; f send-keys -K -c "$client" "$1"; for _ in $(seq 50); do prompt_up && break; sleep 0.1; done; }
rcp=$(w new-window -d -P -F "#{pane_id}" -t main: -n rc "$run/pane/claude" 3600)
w split-window -d -t main:rc 'sleep 3600'
w select-pane -t "$rcp"
w select-window -t main:rc
rc_before=$(windows_of w)
press_right M-w
check "right pane, Claude: it asks" prompt_up
check "right pane, Claude: it names the window" grep -qF "(rc)" <<<"$(prompt)"
check "right pane, Claude: it counts the Claude sessions" grep -qF "ending 1 Claude" <<<"$(prompt)"
check "right pane, Claude: nothing closed yet" is "$(windows_of w)" "$rc_before"
f send-keys -K -c "$client" n
sleep 0.5
check "right pane, Claude, no: nothing is closed" is "$(windows_of w)" "$rc_before"
press_right M-w
f send-keys -K -c "$client" y
wait_for "the window to close" window_gone rc
check "right pane, Claude, yes: its whole window is closed" is "$(windows_of w)" "$(sed 's/main:rc //' <<<"$rc_before")"

# the same on a host the right pane shows through a relay: a window of the usual
# tmux holding a client of the host's, tagged as ssh-tmux tags it and recorded on
# the host as the relay's client
h new-session -d -s rel -n relw -x 120 -y 40 "$run/pane/claude" 3600
h split-window -d -t rel:relw 'sleep 3600'
h select-pane -t "$(h display -p -t rel:relw '#{pane_id}')"
h new-window -d -t rel: -n relkeep 'sleep 3600'
h select-window -t rel:relw
relay=$(w new-window -P -F '#{window_id}' -t main: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkceh attach -t rel")
w set -w -t "$relay" @ssh_tmux far
relay_attached() { [[ -n $(h list-clients -t rel -F x) ]]; }
wait_for "the relay's client" relay_attached
h set -g @relay_client_chkws "$(h list-clients -t rel -F '#{client_pid}')"
w select-window -t "$relay"
: >"$run/ssh-fails-pane"
f select-pane -t "$right"
f send-keys -K -c "$client" M-w
said_far_pane() { o capture-pane -p -t o: | grep -qF "close: far did not answer"; }
wait_for "the frame's message" said_far_pane && echo "ok    relay, host down: the frame says it did not answer"
check "relay, host down: no prompt" no_prompt
rm "$run/ssh-fails-pane"
press_right M-w
check "relay, Claude: it asks, naming the host" grep -qF "on far" <<<"$(prompt)"
check "relay, Claude: it names the host's window" grep -qF "rel:" <<<"$(prompt)"
f send-keys -K -c "$client" n
sleep 0.5
check "relay, Claude, no: the host's windows stay" is "$(windows_of h | grep -o 'rel:[a-z]* ' | wc -l | tr -d ' ')" 2
press_right M-w
f send-keys -K -c "$client" y
wait_for "the host's window to close" window_gone relw h
check "relay, Claude, yes: the host's window is closed and its other stays" is "$(windows_of h | grep -o 'rel:[a-z]* ')" "rel:relkeep "
w kill-window -t "$relay"
w select-window -t main:main

# from the right pane M-w closes a pane as before: main's window of the
# remaining panes, a shell
extra=$(w split-window -d -P -F '#{pane_id}' -t main:main 'sleep 3600')
w select-window -t main:main
w select-pane -t "$extra"
f select-pane -t "$(f list-panes -F '#{@frame_main} #{pane_id}' | awk '$1 == 1 {print $2}')"
f send-keys -K -c "$client" M-w
wait_for "the pane to close" pane_gone "$extra"
check "right pane: M-w closes the active pane" is "$(w list-panes -a -F '#{pane_id}' | grep -c -e "$extra")" 0
check "right pane: no prompt" no_prompt
exit $fail
