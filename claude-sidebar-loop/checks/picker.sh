#!/usr/bin/env bash
# Check the frame's M-Space, the picker of `claude-sidebar picker`: it opens in a
# float listing every host's sessions and repos, each marked with its host;
# a pick shows a session (through a host's relay) or starts one in a repo; a
# typed directory is made and started in; `! COMMAND` runs in the cursor
# item's directory on its host; a host that does not answer is marked and
# opens nothing; and the keybindings file has no `slice-view`.
#   picker.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Four throwaway tmux servers: -L chkpickf is the frame, loading the repo's
# tmux/tmux-frame.conf under a HOME of its own, -L chkpickw the usual tmux its
# right pane attaches to, -L chkpickh a host's tmux, which a stub ssh reaches
# (a window of the usual tmux holds the relay, a client of it), and -L chkpicko
# the terminal the frame's client runs in, which the check types into and reads.
# A stub `claude` records its session as the hooks do and stays; the hosts are
# `remote-1` (the stub ssh) and this one, each under its own HOME. Takes about
# half a minute. Changes nothing outside its temporary directory; kills only
# its own servers and sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in f w h o; do claim_server chkpick$s; done
scratch chkpickw
cleanup() {
  for s in f w h o; do tmux_on chkpick$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
f() { tmux_on chkpickf "$@"; }
w() { tmux_on chkpickw "$@"; }
h() { tmux_on chkpickh "$@"; }
o() { tmux_on chkpicko "$@"; }

# the stub tmux reaches the host's server where CLOSE_HOST is set, as lib's
# reaches the usual one where TMUX is unset
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
if [ -n "\$TMUX" ]; then exec "$real_tmux" "\$@"; fi
if [ -n "\$CLOSE_HOST" ]; then exec "$real_tmux" -L chkpickh "\$@"; fi
exec "$real_tmux" -L chkpickw "\$@"
STUB
# remote-1 answers through its own HOME, state and tmux; with $run/mgmt-down it
# fails after ssh's ConnectTimeout, as a host that does not answer
mkdir -p "$run/host/.local/bin" "$run/host/state/claude-sessions"
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
if [ -e "$run/mgmt-down" ]; then sleep 3; exit 255; fi
exec env -u TMUX -u TMUX_PANE CLOSE_HOST=1 HOME=$run/host XDG_STATE_HOME=$run/host/state \
  PATH=$run/host/.local/bin:$run/bin:/usr/bin:/bin sh -c "\$last"
STUB
# a session as the hooks record it, then stays as the process of its pane
cat >"$run/bin/claude" <<'STUB'
#!/bin/sh
dir=$XDG_STATE_HOME/claude-sessions
printf '{"session_id":"cccccccc-0000-4000-8000-%012d","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d}\n' \
  $$ $$ "$PWD" "$TMUX_PANE" "$(date +%s)" >"$dir/new-$$.json"
exec sleep 3600
STUB
chmod +x "$run/bin/tmux" "$run/bin/ssh" "$run/bin/claude"
ln -s "$run/bin/claude" "$run/host/.local/bin/claude"
ln -s "$SIDEBAR" "$run/host/.local/bin/claude-sidebar"
ln -s "$repo/bin/claude-sessions" "$run/host/.local/bin/claude-sessions"
mkdir -p "$run/home/.local/bin"
ln -s "$SIDEBAR" "$run/home/.local/bin/claude-sidebar"
printf '[[host]]\nname = "remote-1"\nssh = "remote-1"\n' >"$run/hosts.toml"
keys_file=$run/home/.config/claude-sidebar/keybindings
conf=$repo/tmux/tmux-frame.conf

# repos on each host: this one's ~/Play/alpha, remote-1's ~/work/gamma
for d in "$run/home/Play/alpha" "$run/host/work/gamma"; do
  mkdir -p "$d"
  git -C "$d" init -q
done
# a session in each, its pane a window of the usual tmux and of the host's
env_for() { # $1 home, $2 path, then the command
  local home=$1 path=$2
  shift 2
  env -u TMUX -u TMUX_PANE -u XDG_CONFIG_HOME PATH="$path" TMPDIR="$run/" HOME="$home" XDG_STATE_HOME="$home/state" \
    CLAUDE_SIDEBAR_HOSTS="$run/hosts.toml" "$@"
}
mkdir -p "$run/home/state/claude-sessions"
rmdir "$run/state/claude-sessions" "$run/state" 2>/dev/null
env_for "$run/home" "$run/bin:$PATH" "$real_tmux" -L chkpickw new-session -d -s work -x 140 -y 40 -c "$run/home/Play/alpha" 'sleep 3600'
w set -g default-terminal tmux-256color
w set -g status off
env_for "$run/host" "$run/host/.local/bin:$run/bin:$PATH" "$real_tmux" -L chkpickh new-session -d -s host -x 140 -y 40 -c "$run/host/work/gamma" 'sleep 3600'
h set -g status off
here_pane=$(w new-window -d -P -F '#{pane_id}' -t work: -c "$run/home/Play/alpha" 'sleep 3600')
# the session's pane is a window of its own, so the relay's client moves to it
host_pane=$(h new-window -d -P -F '#{pane_id}' -t host: -c "$run/host/work/gamma" 'sleep 3600')
session_file() { # $1 state dir, $2 id, $3 pane, $4 cwd
  printf '{"session_id":"%s","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d}\n' \
    "$2" "$live" "$4" "$3" "$(date +%s)" >"$1/$2.json"
}
session_file "$run/home/state/claude-sessions" aaaaaaaa-0000-4000-8000-000000000001 "$here_pane" "$run/home/Play/alpha"
session_file "$run/host/state/claude-sessions" bbbbbbbb-0000-4000-8000-000000000002 "$host_pane" "$run/host/work/gamma"
# the host's relay: a window of the usual tmux holding a client of the host's tmux,
# tagged as ssh-tmux tags it and recorded on the host as ssh-tmux does
relay=$(w new-window -d -P -F '#{window_id}' -t work: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkpickh attach -t host")
w set -w -t "$relay" @ssh_tmux remote-1
for _ in $(seq 100); do [[ -n $(h list-clients -t host -F x) ]] && break; sleep 0.05; done
h set -g @relay_client "$(h list-clients -t host -F '#{client_name}')"

is() { [[ $1 == "$2" ]]; }
wait_for() { # $1 what, $2 seconds, then a command
  local what=$1 secs=$2 t0=$EPOCHREALTIME
  shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && {
      echo "FAIL  timed out waiting for $what"; fail=1
      [[ -z $PICKER_DEBUG ]] || o capture-pane -p -t o: | sed 's/^/    | /'
      return 1
    }
    sleep 0.05
  done
}
not() { ! "$@"; }

# the frame: its right pane a client of the usual tmux, its left the sidebar's place
env_for "$run/home" "$run/bin:$PATH" "$real_tmux" -L chkpickf -f "$conf" new-session -d -s frame -x 140 -y 40 \
  "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkpickw attach -t work"
f set -p @frame_main 1
f split-window -hbf -l 44 'sleep 3600'
f set -p @claude_sidebar 1
f select-pane -t '{right}'
keys_bound() { [[ -n $(f show -gqv @frame_keys) ]]; }
wait_for "the frame's keys" 5 keys_bound
o -f /dev/null new-session -d -s o -x 140 -y 40 "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkpickf attach -t frame"
has_client() { [[ -n $(f list-clients -F x) ]]; }
wait_for "the frame's client" 5 has_client
client=$(f list-clients -F '#{client_name}' | head -1)
w_client() { w list-clients -F '#{client_tty}' | head -1; }

screen() { o capture-pane -p -t o:; }
shows() { screen | grep -qF -- "$1"; }
picker_up() { shows 'start or show>'; }
typed() { o send-keys -t o: -l "$1"; }
key() { o send-keys -t o: "$@"; }
# M-Space on the frame's client, as the frame's own key table takes it
open() { f send-keys -K -c "$client" M-Space; wait_for "the picker" 5 picker_up; }
close_picker() { key Escape; wait_for "the picker to close" 3 not picker_up; }
# let the picker's gather settle: its items are all in once the repos are listed
loaded() { shows 'repo' && shows 'session'; }
# the sessions the usual tmux and the host hold, to see that nothing opened
panes() { w list-panes -a -F '#{pane_id}' | sort | tr '\n' ' '; h list-panes -a -F '#{pane_id}' | sort | tr '\n' ' '; }
# the rows the sidebar would list now: each repo that leads an entry, per host
group_size() { # $1 ssh host, $2 repo: the entries the sidebar lists under that repo of that host
  env_for "$run/home" "$run/bin:$PATH" claude-sidebar-loop rows | perl -0ne 'BEGIN { ($h, $r) = splice @ARGV, 0, 2 }
    chomp; @f = split /\t/, $_, -1; next if $f[1] eq "" && $f[3] eq "";
    $repo = $f[6] if $f[7] !~ /^  \e\[2m/; $n++ if $f[0] eq $h && $repo eq $r;
    END { print $n + 0 }' "$1" "$2"
}

# --- the keybindings file
m_space() { f list-keys -T root | grep ' M-Space '; }
check "the frame binds M-Space to the picker" grep -q 'claude-sidebar picker' <(m_space)
check "the frame's M-Space opens no slice-view" not grep -q slice-view <(m_space)
check "the keybindings file names no slice-view action" not grep -q '^slice-view' <(sed -n '/^key_actions=/,/^TABLE/p' "$SIDEBAR")
check "claude-sidebar slice-view is not a command" not "$SIDEBAR" slice-view 2>/dev/null

# --- the listing, from the right pane and from the sidebar
open
wait_for "the items" 10 loaded
check "right pane: this host's repo is listed, marked local" shows 'local  repo     ~/Play/alpha'
check "right pane: this host's home is listed" shows 'local  repo     ~'
check "right pane: this host's session is listed" shows 'local  session  aaaaaaaa'
check "right pane: remote-1's repo is listed, marked remote-1" shows 'remote-1  repo     ~/work/gamma'
check "right pane: remote-1's session is listed" shows 'remote-1  session  bbbbbbbb'
close_picker
w select-window -t "$relay"
f select-pane -t "$(f list-panes -F '#{@claude_sidebar} #{pane_id}' | awk '$1 == 1 {print $2}')"
open
wait_for "the items" 10 loaded
check "sidebar focused, a relay window shown: the picker lists both hosts" shows 'remote-1  repo'
close_picker
w select-window -t "$here_pane"
f select-pane -t '{right}'

# --- Esc opens nothing
before=$(panes)
open
wait_for "the items" 10 loaded
close_picker
sleep 0.5
check "Esc opens nothing" is "$(panes)" "$before"

# --- a remote-1 session, shown through the relay
open
wait_for "the items" 10 loaded
typed bbbbbbbb
sleep 0.4
key Enter
client_on() { [[ $(h list-clients -t host -F '#{pane_id}') == "$host_pane" ]]; }
wait_for "the host's client on the session's pane" 8 client_on
check "remote-1 session: the right pane shows the relay's window" is "$(w list-clients -F '#{window_id}' | head -1)" "$relay"
check "remote-1 session: the host's client is on that session's pane" is "$(h list-clients -F '#{pane_id}' | head -1)" "$host_pane"
w select-window -t "$here_pane"

# --- a repo of each host: a session starts there and is listed under it
sessions_before=$(w list-panes -a -F x | wc -l)
alpha_before=$(group_size '' '~/Play/alpha')
open
wait_for "the items" 10 loaded
typed 'local  repo     ~/Play/alpha'
sleep 0.4
key Enter
more_panes() { [[ $("$1" list-panes -a -F x | wc -l) -gt $2 ]]; }
wait_for "a new session on this host" 8 more_panes w "$sessions_before"
sleep 1
check "local repo: the new session is listed under that repo" is "$(group_size '' '~/Play/alpha')" $((alpha_before + 1))
host_before=$(h list-panes -a -F x | wc -l)
gamma_before=$(group_size remote-1 '~/work/gamma')
open
wait_for "the items" 10 loaded
typed 'remote-1  repo     ~/work/gamma'
sleep 0.4
key Enter
wait_for "a new session on remote-1" 8 more_panes h "$host_before"
sleep 1
check "remote-1 repo: the new session is listed under that repo" is "$(group_size remote-1 '~/work/gamma')" $((gamma_before + 1))

# --- a directory that does not exist, on each host
open
wait_for "the items" 10 loaded
typed '~/Play/fresh/deeper'
sleep 0.4
key Enter
wait_for "the directory on this host" 8 test -d "$run/home/Play/fresh/deeper"
sleep 1
check "new directory, this host: made" test -d "$run/home/Play/fresh/deeper"
check "new directory, this host: a session is listed in it" is "$(group_size '' '~/Play/fresh/deeper')" 1
open
wait_for "the items" 10 loaded
typed 'remote-1:~/work/fresh/deeper'
sleep 0.4
key Enter
wait_for "the directory on remote-1" 8 test -d "$run/host/work/fresh/deeper"
sleep 1
check "new directory, remote-1: made on the host" test -d "$run/host/work/fresh/deeper"
check "new directory, remote-1: a session is listed in it" is "$(group_size remote-1 '~/work/fresh/deeper')" 1

# --- text that is neither an item nor a path starts nothing
before=$(panes)
open
wait_for "the items" 10 loaded
typed 'zzzz-nothing'
sleep 0.4
key Enter
sleep 1
check "a word that is no path opens nothing" is "$(panes)" "$before"
check "a word that is no path closes the picker" not picker_up

# --- ! COMMAND, in the directory of the item under the cursor, in the float;
# the command outlasts a look at the screen, and the float closes when it exits
# the cursor starts on the first item, so it is moved down to the one whose line
# is $1, found on the screen
for_item() { # $1 the item's line, $2 where pwd must say
  local at downs
  open
  wait_for "the items" 10 loaded
  at=$(screen | grep -nE '^.*(local|remote-1)  (session|repo|unreachable)' | grep -nF -- "$1" | head -1 | cut -d: -f1)
  for ((downs = 1; downs < at; downs++)); do key Down; done
  typed '! pwd; sleep 3'
  sleep 0.3
  key Enter
  wait_for "pwd's answer in the float" 5 shows "$2" || { close_picker; return 1; }
  wait_for "the float to close when the command exits" 6 not shows "$2"
  sleep 0.5
}
check "! pwd on this host's repo shows its directory" for_item 'local  repo     ~/Play/alpha' "$run/home/Play/alpha"
check "! pwd on remote-1's repo shows its directory" for_item 'remote-1  repo     ~/work/gamma' "$run/host/work/gamma"

# --- remote-1 does not answer
touch "$run/mgmt-down"
t0=$EPOCHREALTIME
f send-keys -K -c "$client" M-Space
wait_for "the picker" 8 picker_up
wait_for "remote-1 marked" 8 shows 'remote-1  unreachable'
elapsed=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
echo "    picker with remote-1 down opened in $elapsed ms"
check "remote-1 down: the picker opens within ssh's ConnectTimeout, with a margin" test "$elapsed" -lt 5000
check "remote-1 down: this host's items are listed" shows 'local  repo     ~/Play/alpha'
check "remote-1 down: remote-1 is marked unreachable" shows 'remote-1  unreachable'
before=$(panes)
typed 'remote-1  unreachable'
sleep 0.4
key Enter
check "remote-1 down: picking it says so in tmux's message line" wait_for "the message" 3 shows 'remote-1 is unreachable: nothing opened'
sleep 1
check "remote-1 down: picking it opens nothing" is "$(panes)" "$before"
check "remote-1 down: picking it closes the picker" not picker_up
open
typed 'remote-1:~/work/never'
sleep 0.4
key Enter
check "remote-1 down: typing for it says so in tmux's message line" wait_for "the message" 3 shows 'remote-1 is unreachable: nothing opened'
sleep 1
check "remote-1 down: typing for it opens nothing" is "$(panes)" "$before"
check "remote-1 down: typing for it makes no directory" not test -e "$run/host/work/never"
rm -f "$run/mgmt-down"
exit $fail
