#!/usr/bin/env bash
# Check the frame's M-Space picker (`crustasium picker`) against stub hosts.
# It opens in a float listing every host's sessions and repos, each marked with
# its host; a pick shows a session (through a host's relay) or starts one in a
# repo; a typed directory is made and started in; `! COMMAND` runs in the
# cursor item's directory on its host; a host that does not answer is marked and
# opens nothing; and the keybindings file has no `slice-view`. The float is up
# with this host's repos and every host's sessions at once, remote-1's repos
# follow as its scan returns, and fzf's spinner turns until the last has. `:connect`
# lists the ssh config's hosts the hosts file lacks as it is typed (an Include
# followed, wildcards left out), filters them by what follows, brings the sessions
# back when it is deleted, completes on Tab, and Enter appends the pick, or the
# alias named, to the hosts file, a symlink, leaving its comments, and runs
# `push` to it (the stub ssh reaches remote-1's HOME, whose links it leaves);
# `:nope` and Esc change nothing; M-w and M-Space close the picker.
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
# hangs for the ConnectTimeout the command line gives it, and for 30 s with
# none, then fails, as a host that does not answer; with $run/mgmt-slow it
# answers after 2 s
mkdir -p "$run/host/.local/bin" "$run/host/state/crustasium"
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
timeout=
while [ "\${1#-}" != "\$1" ]; do
  case \$1 in -o) case \$2 in ConnectTimeout=*) timeout=\${2#*=} ;; esac; shift ;; esac
  shift
done
if [ -e "$run/mgmt-down" ]; then sleep \${timeout:-30}; exit 255; fi
if [ -e "$run/mgmt-slow" ]; then sleep 2; fi
exec env -u TMUX -u TMUX_PANE CLOSE_HOST=1 HOME=$run/host XDG_STATE_HOME=$run/host/state \
  PATH=$run/host/.local/bin:$run/bin:/usr/bin:/bin sh -c "\$last"
STUB
# a session as the hooks record it, then stays as the process of its pane
cat >"$run/bin/claude" <<'STUB'
#!/bin/sh
dir=$XDG_STATE_HOME/crustasium
printf '{"session_id":"cccccccc-0000-4000-8000-%012d","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d}\n' \
  $$ $$ "$PWD" "$TMUX_PANE" "$(date +%s)" >"$dir/new-$$.json"
exec sleep 3600
STUB
chmod +x "$run/bin/tmux" "$run/bin/ssh" "$run/bin/claude"
ln -s "$run/bin/claude" "$run/host/.local/bin/claude"
ln -s "$SIDEBAR" "$run/host/.local/bin/crustasium"
ln -s "$repo/bin/crustasium-sessions" "$run/host/.local/bin/crustasium-sessions"
mkdir -p "$run/home/.local/bin"
ln -s "$SIDEBAR" "$run/home/.local/bin/crustasium"
printf '[[host]]\nname = "remote-1"\nssh = "remote-1"\n' >"$run/hosts.toml"
keys_file=$run/home/.config/crustasium/keybindings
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
mkdir -p "$run/home/state/crustasium"
rmdir "$run/state/crustasium" "$run/state" 2>/dev/null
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
# a session that records no directory, so is in no repo
none_pane=$(w new-window -d -P -F '#{pane_id}' -t work: 'sleep 3600')
session_file "$run/home/state/crustasium" dddddddd-0000-4000-8000-000000000004 "$none_pane" ""
# a session waiting on the Maintainer, for the yellow mark
sed -i 's/"state":"idle"/"state":"waiting"/' "$run/home/state/crustasium/dddddddd-0000-4000-8000-000000000004.json"
# hotkeys, which the rows list above the hosts: one repo with a session on each
# host, and one with none
mkdir -p "$run/home/state/crustasium"
printf '1\t\t~/Play/alpha\n2\tremote-1\t~/work/gamma\n3\t\t~/Play/ghost\n' >"$run/home/state/crustasium/pins"
session_file "$run/home/state/crustasium" aaaaaaaa-0000-4000-8000-000000000001 "$here_pane" "$run/home/Play/alpha"
session_file "$run/host/state/crustasium" bbbbbbbb-0000-4000-8000-000000000002 "$host_pane" "$run/host/work/gamma"
# the host's relay: a window of the usual tmux holding a client of the host's tmux,
# tagged as ssh-tmux tags it and recorded on the host as ssh-tmux does
relay=$(w new-window -d -P -F '#{window_id}' -t work: "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkpickh attach -t host")
w set -w -t "$relay" @ssh_tmux remote-1
for _ in $(seq 100); do [[ -n $(h list-clients -t host -F x) ]] && break; sleep 0.05; done
h set -g @relay_client_chkws "$(h list-clients -t host -F '#{client_pid}')"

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

# the terminal's screen; the float's lines are those inside its border, which
# stands well clear of the frame's divider
screen() { o capture-pane -p -t o:; }
float_text() { screen | grep -E '^ {1,20}[x│]'; }
shows() { float_text | grep -qF -- "$1"; }
shows_re() { float_text | grep -qE -- "$1"; }
message_shows() { screen | grep -qF -- "$1"; }
picker_up() { shows 'start or show>'; }
# the float's lines are all there once fzf counts its items, `N/N`
loaded() { shows_re ' [0-9]+/[0-9]+ '; }
# fzf's spinner turns in the info line's first cell while its input is open: a
# glyph there (`_` in this terminal's capture, braille in others), blank once it
# stops. Any non-blank counts. The checks below hold it to both sides: it must
# be seen on while a scan is out, before anything waits for it to be off
spinning() { float_text | grep -E '[0-9]+/[0-9]+ ' | head -1 | grep -qE '^ *[x│][^ ]'; }
# the cursor, which starts on the first item, moved down to the item whose line
# holds $1, found on the float; fails loudly where no line does
cursor_to() {
  local at downs
  at=$(float_text | grep -E '(local|remote-1) +(session|repo|unreachable)' | grep -nF -- "$1" | head -1 | cut -d: -f1)
  [[ -n $at ]] || { echo "FAIL  no item line holds '$1'"; fail=1; return 1; }
  for ((downs = 1; downs < at; downs++)); do key Down; done
}
# typed into the float, and waited for there
typed() { o send-keys -t o: -l "$1"; wait_for "'$1' typed" 3 shows "show> $1"; }
key() { o send-keys -t o: "$@"; }
# the rows a running sidebar's loop would have cached, which the picker reads
mkdir -p "$run/crustasium"
refresh_rows() {
  env_for "$run/home" "$run/bin:$PATH" crustasium-loop rows >"$run/crustasium/rows.new" &&
    mv "$run/crustasium/rows.new" "$run/crustasium/rows.0"
}
# M-Space on the frame's client, as the frame's own key table takes it
press() { f send-keys -K -c "$client" M-Space & } # backgrounded: tmux 3.8 holds send-keys -K until the popup it opens closes
open() { refresh_rows; press; wait_for "the picker" 5 picker_up; wait_for "the items" 10 loaded; wait_for "the scans" 10 not spinning; }
close_picker() { key Escape; wait_for "the picker to close" 3 not picker_up; }
float_gone() { [[ -z $(float_text) ]]; }
# whether the sidebar lists $3 entries under repo $2 of ssh host $1
group_is() { [[ $(group_size "$1" "$2") == "$3" ]]; }
# the panes the usual tmux and the host hold, to see that nothing opened
panes() { w list-panes -a -F '#{pane_id}' | sort | tr '\n' ' '; h list-panes -a -F '#{pane_id}' | sort | tr '\n' ' '; }
more_panes() { [[ $("$1" list-panes -a -F x | wc -l) -gt $2 ]]; }
# the entries the sidebar lists under repo $2 of ssh host $1
group_size() {
  env_for "$run/home" "$run/bin:$PATH" crustasium-loop rows | perl -0ne 'BEGIN { ($h, $r) = splice @ARGV, 0, 2 }
    chomp; @f = split /\t/, $_, -1; next if $f[1] eq "" && $f[3] eq "";
    $repo = $f[6] if $f[7] !~ /^  \e\[2m/; $n++ if $f[0] eq $h && $repo eq $r;
    END { print $n + 0 }' "$1" "$2"
}

# --- the keybindings file
m_space() { f list-keys -T root | grep ' M-Space '; }
table() { sed -n '/^key_actions=/,/^TABLE/p' "$SIDEBAR"; }
check "the frame binds M-Space to the picker" grep -q 'crustasium picker' <(m_space)
check "the keybindings file names the picker action, on M-Space" grep -qP '^picker\tframe\tM-Space\t' <(table)
check "the frame's M-Space opens no slice-view" not grep -q slice-view <(m_space)
check "the keybindings file names no slice-view action" not grep -q '^slice-view' <(table)
not_a_command() { local out; out=$("$SIDEBAR" slice-view 2>&1); [[ $? == 2 && $out == 'crustasium ['* ]]; }
check "crustasium slice-view is refused with the usage, status 2" not_a_command

# --- the listing, from the right pane and from the sidebar
open
check "right pane: this host's repo is listed, marked local" shows 'local   repo     ~/Play/alpha'
check "right pane: this host's home is listed" shows 'local   repo     ~'
check "right pane: this host's session is listed" shows 'local   session  aaaaaaaa'
check "right pane: remote-1's repo is listed, marked remote-1" shows 'remote-1  repo     ~/work/gamma'
check "right pane: remote-1's session is listed" shows 'remote-1  session  bbbbbbbb'
check "hotkeyed repos: a repo's session is listed once, under its host" is "$(float_text | grep -c 'session  aaaaaaaa')" 1
# the column of $2 on the float's line holding $1
column_of() { float_text | grep -F -- "$1" | head -1 | awk -v s="$2" '{ print index($0, s) }'; }
check "the kinds start in one column, whatever the heading" is "$(column_of 'bbbbbbbb' session)" "$(column_of 'repo     ~/Play/alpha' repo)"
check "hotkeyed repos: a placeholder is no host, no item" not shows 'ghost'
# an item's line as the terminal draws it, with its colours: the one holding $1.
# The terminal here is not UTF-8, so a mark reads as `_`; only its colour is seen
item_sgr() { o capture-pane -e -p -t o: | grep -F -- "$1"; }
check "the heading of this host is in the sidebar's blue" grep -qF $'\e[34mlocal' <(item_sgr 'session  dddddddd')
check "the heading of remote-1 is in the sidebar's second colour, cyan" grep -qF $'\e[36mremote-1' <(item_sgr 'repo     ~/work/gamma')
check "a session waiting on the Maintainer has a yellow mark" grep -qF $'\e[33m_' <(item_sgr 'session  dddddddd')
check "a repo with a session has a mark with no dim" not grep -qF $'\e[2m' <(item_sgr 'repo     ~/work/gamma')
check "a repo with none has a dim mark" grep -qF $'\e[2m_' <(item_sgr 'repo     ~' | grep -v gamma)
close_picker
w select-window -t "$relay"
f select-pane -t "$(f list-panes -F '#{@claude_sidebar} #{pane_id}' | awk '$1 == 1 {print $2}')"
open
check "sidebar focused, a relay window shown: the picker lists both hosts" shows 'remote-1  repo'
close_picker
w select-window -t "$here_pane"
f select-pane -t '{right}'

# --- Esc opens nothing
before=$(panes)
open
close_picker
sleep 0.5
check "Esc opens nothing" is "$(panes)" "$before"

# --- the frame's M-w and M-Space close the picker too, as the popup has the keys
for k in M-w M-Space; do
  open
  key "$k"
  wait_for "$k to close the picker" 3 not picker_up
  check "$k closes the picker and opens nothing" is "$(panes)" "$before"
done

# --- fuzzy first: a path that matches an item picks the item, and makes nothing.
# `~/Play/al` fuzzy-matches the first item that has it, the session aaaaaaaa in
# ~/Play/alpha, which is the one picked
w select-window -t "$relay"
open
typed '~/Play/al'
key Enter
here_window=$(w display -p -t "$here_pane" '#{window_id}')
client_on_here() { [[ $(w list-clients -F '#{window_id}' | head -1) == "$here_window" ]]; }
wait_for "the matching item picked" 5 client_on_here
check "a path that matches an item picks it (session aaaaaaaa, in ~/Play/alpha), starting nothing" is "$(panes)" "$before"
check "a path that matches an item makes no directory" not test -e "$run/home/Play/al"

# --- a remote-1 session, shown through the relay
open
typed bbbbbbbb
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
typed 'local   repo     ~/Play/alpha'
key Enter
wait_for "a new session on this host" 8 more_panes w "$sessions_before"
wait_for "the new session listed under its repo" 8 group_is '' '~/Play/alpha' $((alpha_before + 1))
check "local repo: the new session is listed under that repo" group_is '' '~/Play/alpha' $((alpha_before + 1))
host_before=$(h list-panes -a -F x | wc -l)
gamma_before=$(group_size remote-1 '~/work/gamma')
open
typed 'remote-1  repo     ~/work/gamma'
key Enter
wait_for "a new session on remote-1" 8 more_panes h "$host_before"
wait_for "the new session listed under its repo" 8 group_is remote-1 '~/work/gamma' $((gamma_before + 1))
check "remote-1 repo: the new session is listed under that repo" group_is remote-1 '~/work/gamma' $((gamma_before + 1))

# --- a directory that does not exist, on each host
open
typed '~/Play/fresh/deeper'
key Enter
wait_for "the directory on this host" 8 test -d "$run/home/Play/fresh/deeper"
wait_for "a session listed in it" 8 group_is '' '~/Play/fresh/deeper' 1
check "new directory, this host: made" test -d "$run/home/Play/fresh/deeper"
check "new directory, this host: a session is listed in it" group_is '' '~/Play/fresh/deeper' 1
open
typed 'remote-1:~/work/fresh/deeper'
key Enter
wait_for "the directory on remote-1" 8 test -d "$run/host/work/fresh/deeper"
wait_for "a session listed in it" 8 group_is remote-1 '~/work/fresh/deeper' 1
check "new directory, remote-1: made on the host" test -d "$run/host/work/fresh/deeper"
check "new directory, remote-1: a session is listed in it" group_is remote-1 '~/work/fresh/deeper' 1

# --- text that is neither an item nor a path starts nothing
before=$(panes)
open
typed 'zzzz-nothing'
key Enter
wait_for "the message" 3 message_shows 'not a path'
check "a word that is no path opens nothing" is "$(panes)" "$before"
wait_for "the message to clear" 3 not message_shows "not a path"
# `~zzq` is no home-relative path start() would expand
open
typed '~zzq'
key Enter
wait_for "the message" 3 message_shows 'not a path'
check "~zzq is no path: nothing opens" is "$(panes)" "$before"
check "~zzq is no path: no directory of that name is made" not test -e "$run/home/~zzq"

# --- ! COMMAND, in the directory of the item under the cursor, in the float;
# the command outlasts a look at the screen, and the float closes when it exits.
# The cursor starts on the first item, so it is moved down to the one whose
# line is $1, found on the float
for_item() { # $1 the item's line, $2 where pwd must say
  open
  cursor_to "$1" || { close_picker; return 1; }
  typed '! pwd; sleep 3'
  key Enter
  wait_for "pwd's answer in the float" 5 shows "$2" || { close_picker; return 1; }
  wait_for "the float to close when the command exits" 6 float_gone
}
check "! pwd on this host's repo shows its directory" for_item 'local   repo     ~/Play/alpha' "$run/home/Play/alpha"
check "! pwd on remote-1's repo shows its directory" for_item 'remote-1  repo     ~/work/gamma' "$run/host/work/gamma"
check "! pwd on a session in no repo shows the home directory" for_item 'local   session  dddddddd' "$run/home"

# --- remote-1 answers slowly: this host's items are there at once, remote-1's repos
# follow, and Esc while its scan is out closes the float without waiting for it
refresh_rows
touch "$run/mgmt-slow"
press
wait_for "this host's repos" 8 shows 'local   repo     ~/Play/alpha'
check "remote-1 slow: its repos are not listed yet" not shows 'remote-1  repo'
check "remote-1 slow: the spinner is on" spinning
wait_for "remote-1's repos" 8 shows 'remote-1  repo     ~/work/gamma'
check "remote-1 slow: its repos are listed once the scan returns" shows 'remote-1  repo     ~/work/gamma'
wait_for "the spinner to stop" 3 not spinning
check "remote-1 slow: the spinner is off once the scan is in" not spinning
close_picker
# HEADING:PATH typed while remote-1's scan is out, and it has no session to list
# either, finds the host from the rows
mkdir "$run/aside"
mv "$run/host/state/crustasium/"*.json "$run/aside"
refresh_rows
press
wait_for "this host's repos" 8 shows 'local   repo     ~/Play/alpha'
check "remote-1 slow: its scan is still out as the directory is typed" spinning
check "remote-1 slow: no item of remote-1 is listed to find the host by" not shows_re 'remote-1  (session|repo)'
typed 'remote-1:~/work/pending'
key Enter
wait_for "the directory on remote-1" 10 test -d "$run/host/work/pending"
check "remote-1 slow: HEADING:PATH typed while its scan is out starts a session there" test -d "$run/host/work/pending"
wait_for "the session listed in it" 10 group_is remote-1 '~/work/pending' 1
mv "$run/aside/"*.json "$run/host/state/crustasium"
refresh_rows
press
wait_for "this host's repos" 8 shows 'local   repo     ~/Play/alpha'
t0=$EPOCHREALTIME
key Escape
wait_for "the picker to close" 3 not picker_up
elapsed=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
echo "    Esc with remote-1's scan out closed the float in $elapsed ms"
check "remote-1 slow: Esc closes the float without waiting for the scan" test "$elapsed" -lt 1000
rm -f "$run/mgmt-slow"

# --- remote-1 does not answer: the rows still say it does, as a sidebar's would for a
# moment after it stops; the picker's own ssh gives up within ConnectTimeout.
# The picker is up with this host's repos and every host's sessions before that
# (the Down keys and the command typed meanwhile are kept, and the command
# runs on the item the cursor was left on), spinning until remote-1 is given up on
refresh_rows
touch "$run/mgmt-down"
t0=$EPOCHREALTIME
press
wait_for "this host's repos" 8 shows 'local   repo     ~/Play/alpha'
elapsed=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
echo "    picker with remote-1 gone quiet listed this host's repos in $elapsed ms"
check "remote-1 gone quiet: this host's repos are listed within half a second" test "$elapsed" -lt 500
check "remote-1 gone quiet: remote-1's session is listed" shows 'remote-1  session  bbbbbbbb'
check "remote-1 gone quiet: no item for remote-1's repos yet" not shows_re 'remote-1  (repo|unreachable)'
check "remote-1 gone quiet: the spinner is on while the scan is out" spinning
# the rest of this block depends on where the cursor is, so a miss stops the check here
cursor_to 'remote-1  session  bbbbbbbb' || { close_picker; exit 1; }
typed '! pwd; sleep 3'
wait_for "remote-1 marked" 8 shows 'remote-1  unreachable'
elapsed=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
echo "    picker with remote-1 gone quiet marked it in $elapsed ms"
check "remote-1 gone quiet: it is marked within ssh's ConnectTimeout, with a margin" test "$elapsed" -lt 5000
check "remote-1 gone quiet: the spinner is off once the scan is in" not spinning
check "remote-1 gone quiet: the query is as typed" shows 'show> ! pwd; sleep 3'
check "remote-1 gone quiet: its heading keeps its colour, cyan" grep -qF $'\e[36mremote-1' <(item_sgr unreachable)
check "remote-1 gone quiet: its item is grey" grep -qF $'\e[2m' <(o capture-pane -e -p -t o: | grep unreachable)
rm -f "$run/mgmt-down"
key Enter
wait_for "pwd's answer in the float" 5 shows "$run/host/work/gamma" || close_picker
check "remote-1 gone quiet: the cursor stayed on the item it was left on (remote-1's session)" shows "$run/host/work/gamma"
wait_for "the float to close when the command exits" 6 float_gone
touch "$run/mgmt-down"
# the rows say it is down: no ssh to wait on
refresh_rows
t0=$EPOCHREALTIME
press
wait_for "the picker" 8 picker_up
wait_for "remote-1 marked" 8 shows 'remote-1  unreachable'
elapsed=$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 ))
echo "    picker with remote-1 marked down opened in $elapsed ms"
check "remote-1 down: the picker opens at once" test "$elapsed" -lt 2000
check "remote-1 down: this host's items are listed" shows 'local   repo     ~/Play/alpha'
check "remote-1 down: remote-1 is marked unreachable in the picker" shows 'remote-1  unreachable'
before=$(panes)
typed 'remote-1  unreachable'
key Enter
wait_for "the message of picking it" 3 message_shows 'remote-1 is unreachable: nothing opened'
check "remote-1 down: picking it opens nothing" is "$(panes)" "$before"
check "remote-1 down: picking it closes the picker" not picker_up
press
wait_for "the picker" 8 picker_up
typed 'remote-1:~/work/never'
key Enter
wait_for "the message of typing for it" 3 message_shows 'remote-1 is unreachable: nothing opened'
check "remote-1 down: typing for it opens nothing" is "$(panes)" "$before"
check "remote-1 down: typing for it makes no directory" not test -e "$run/host/work/never"
rm -f "$run/mgmt-down"

# --- a `login = false` host with no master connection: not connected, and
# nothing opens on it
cp "$run/hosts.toml" "$run/hosts.listed"
printf '\n[[host]]\nname = "rpi-1"\nssh = "rpi-1"\nlogin = false\n' >>"$run/hosts.toml"
refresh_rows
press
wait_for "the picker" 8 picker_up
wait_for "rpi-1 marked" 8 shows 'rpi-1     not connected'
check "no master: rpi-1 is marked not connected in the picker" shows 'rpi-1     not connected'
before=$(panes)
typed 'rpi-1 not connected'
key Enter
wait_for "the message of picking it" 3 message_shows 'rpi-1 is not connected: nothing opened'
check "no master: picking it opens nothing" is "$(panes)" "$before"
press
wait_for "the picker" 8 picker_up
typed 'rpi-1:~/work/never'
key Enter
wait_for "the message of typing for it" 3 message_shows 'rpi-1 is not connected: nothing opened'
check "no master: typing for it opens nothing" is "$(panes)" "$before"
cp "$run/hosts.listed" "$run/hosts.toml"

# --- `:` commands. The hosts file is a symlink, as dotfiles' is, holding
# comments and a table with no newline at its end; the ssh config has an
# Include, wildcards, and a host the hosts file already has
mkdir -p "$run/dotfiles" "$run/home/.ssh/conf.d"
printf '# the hosts\n[[host]]\nname = "remote-1"  # kept\nssh = "remote-1"' >"$run/dotfiles/hosts.toml"
ln -sf "$run/dotfiles/hosts.toml" "$run/hosts.toml"
cp "$run/dotfiles/hosts.toml" "$run/hosts.before"
printf 'Include conf.d/*.conf\nHost *\n  User x\nHost remote-1 direct\n  HostName 1.2.3.4\n' >"$run/home/.ssh/config"
printf 'Host build.lab\nHost *.corp w?ld !neg\nHost "quoted" "two words"\nHost crlfhost\r\n' >"$run/home/.ssh/conf.d/lab.conf"
hosts_unchanged() { cmp -s "$run/dotfiles/hosts.toml" "$run/hosts.before"; }
# a line of the float holding just alias $1 (`direct` is also in the header's words)
alias_shown() { float_text | grep -qE -- "[x│][_ ] +$1 +[x│]\$"; }
aliases_up() { alias_shown direct; }
# the picker's query, read from the prompt line
query_is() { float_text | grep -qE -- "show> $1 *[x│]\$"; }
# more typed after what the picker's query holds
typed_more() { o send-keys -t o: -l "$2"; wait_for "'$1$2' typed" 3 query_is "$1$2"; }
open
typed ':connect'
wait_for "the aliases, with no Enter" 5 aliases_up
wait_for "every alias" 5 alias_shown crlfhost
check ":connect lists a host of the ssh config" shows 'direct'
check ":connect lists a host of an Included file" shows 'build.lab'
check ":connect leaves out a host the hosts file has" not shows 'remote-1'
check ":connect leaves out the sessions and repos" not shows 'session'
check ":connect leaves out an alias in quotes" not shows 'quoted'
check ":connect lists an alias from a line ending in CRLF" shows 'crlfhost'
check ":connect leaves out wildcard patterns" not shows '*.corp'
check ":connect leaves out a negated pattern" not shows 'neg'
# text after it filters, in any case
o send-keys -t o: -l ' BUILD'
wait_for "the filtered aliases" 5 not alias_shown direct
check "text after :connect filters the aliases" shows 'build.lab'
check "text after :connect leaves out the others" not shows 'crlfhost'
# deleting back past :connect brings the sessions and repos back
for _ in $(seq 14); do key BSpace; done
wait_for "the sessions back" 5 shows 'remote-1'
check "leaving :connect brings the sessions back" shows 'session'
check "leaving :connect brings the repos back" shows 'repo'
check "leaving :connect takes the aliases away" not shows 'build.lab'
typed 'gamma'
wait_for "the filter" 3 not shows 'alpha'
check "the sessions and repos filter again after :connect" shows 'gamma'
key Escape
wait_for "the float to close" 3 float_gone
check "Esc adds nothing" hosts_unchanged
open
typed ':connect'
wait_for "the aliases" 5 aliases_up
key Escape
wait_for "the float to close" 3 float_gone
check "Esc on the aliases adds nothing" hosts_unchanged
open
typed ':nope'
key Enter
wait_for "the message" 3 message_shows 'unknown command :nope'
check ":nope adds nothing" hosts_unchanged
wait_for "the message to clear" 3 not message_shows 'unknown command'
# Tab completes the command, an alias, and a shared prefix; and does nothing
# where nothing matches
open
typed ':con'
key Tab
wait_for "the command completed" 5 aliases_up
check "Tab completes :con to :connect and its space" query_is ':connect '
typed_more ':connect ' zzz
key Tab
sleep 0.5
check "Tab with no alias matching changes nothing" query_is ':connect zzz'
for _ in 1 2 3; do key BSpace; done
typed_more ':connect ' build
key Tab
wait_for "the alias completed" 5 query_is ':connect build.lab'
check "Tab completes a unique partial alias" query_is ':connect build.lab'
key Escape
wait_for "the float to close" 3 float_gone
# several matches complete to what they share
printf 'Host shared-aa\nHost shared-ab\nHost pre-two pre\nHost zzz2ab zzz2abc\nHost lone-cnc\n' >>"$run/home/.ssh/conf.d/lab.conf"
open
typed ':connect sh'
key Tab
wait_for "the shared prefix" 5 query_is ':connect shared-a'
check "Tab completes several aliases to their shared prefix" query_is ':connect shared-a'
# one alias matching inside, in any case, is completed to
for _ in $(seq 8); do key BSpace; done
typed_more ':connect ' cnc
key Tab
wait_for "the alias completed" 5 query_is ':connect lone-cnc'
check "Tab completes a unique alias matched inside the text" query_is ':connect lone-cnc'
for _ in $(seq 8); do key BSpace; done
typed_more ':connect ' LONE-C
key Tab
wait_for "the alias completed" 5 query_is ':connect lone-cnc'
check "Tab completes a unique alias matched in another case" query_is ':connect lone-cnc'
for _ in $(seq 8); do key BSpace; done
# aliases matching inside, whose shared prefix is not the typed text, are left
typed_more ':connect ' 2ab
key Tab
sleep 0.5
check "Tab does not replace text with a prefix that does not extend it" query_is ':connect 2ab'
key Escape
wait_for "the float to close" 3 float_gone
# Enter on the alias under the cursor adds it
open
typed ':connect'
wait_for "the aliases" 5 aliases_up
typed_more ':connect' ' build'
wait_for "the filtered aliases" 5 not alias_shown crlfhost
key Enter
wait_for "the host appended" 5 grep -q 'ssh = "build.lab"' "$run/dotfiles/hosts.toml"
check "the pick is appended with a name without a dot" grep -qxF 'name = "build-lab"' "$run/dotfiles/hosts.toml"
check "the hosts file is still a symlink" test -L "$run/hosts.toml"
wait_for "the push's report in the log" 8 grep -qs 'build.lab: left untouched' "$run/crustasium.log"
check ":connect pushes to the host it adds, and reports in the log" grep -qs 'build.lab: left untouched' "$run/crustasium.log"
check "the existing tables and comments are as they were" cmp -s <(head -c "$(stat -c %s "$run/hosts.before")" "$run/dotfiles/hosts.toml") "$run/hosts.before"
check "the pick is the file's second [[host]] table" is "$(grep -cx '\[\[host\]\]' "$run/dotfiles/hosts.toml")" 2
check "the loop's next gather lists the host's heading" grep -qa 'build-lab' <(env_for "$run/home" "$run/bin:$PATH" crustasium-loop rows)
open
typed ':connect'
wait_for "the aliases" 5 aliases_up
check ":connect no longer lists the host added" not shows 'build.lab'
# the alias of a line ending in CRLF is picked as the line wrote it
typed_more ':connect' ' crlf'
wait_for "the filtered aliases" 5 not alias_shown direct
key Enter
wait_for "the host appended" 5 grep -q 'name = "crlfhost"' "$run/dotfiles/hosts.toml"
check "an alias from a CRLF line is appended without the carriage return" grep -qxF 'ssh = "crlfhost"' "$run/dotfiles/hosts.toml"
# an exact alias is added wherever the cursor is: the list holds pre-two first,
# under the cursor, and pre
open
typed ':connect pre'
wait_for "the filtered aliases" 5 shows 'pre-two'
check "the cursor is on another alias than the one typed" shows_re '[x│]_ +pre-two'
key Enter
wait_for "the host appended" 5 grep -q 'ssh = "pre"' "$run/dotfiles/hosts.toml"
check "an exact alias is added whatever the cursor is on" grep -qxF 'ssh = "pre"' "$run/dotfiles/hosts.toml"
check "an exact alias does not add the item under the cursor" not grep -q 'pre-two' "$run/dotfiles/hosts.toml"
# an absolute path that matches nothing is still a directory to start in
open
typed "$run/abs/x"
key Enter
wait_for "the directory" 8 test -d "$run/abs/x"
check "an absolute path matching no item starts a session in it" test -d "$run/abs/x"
# a hosts file that cannot be written: a dangling symlink, whose directory is absent
ln -sf "$run/nodir/hosts.toml" "$run/hosts.toml"
open
typed ':connect'
wait_for "the aliases" 5 aliases_up
key Enter
wait_for "the message" 3 message_shows 'could not write'
check "an unwritable hosts file: nothing is claimed added" not message_shows 'added'
check "an unwritable hosts file: nothing is made" not test -e "$run/nodir"
ln -sf "$run/dotfiles/hosts.toml" "$run/hosts.toml"
# the function alone, on a hosts file whose directory is absent, and on an alias
# a control character or a quote would break
add_host() { # $1 file, $2 alias
  (tmux() { :; }; source <(sed -n '/^picker_add_host/,/^}/p' "$SIDEBAR"); picker_add_host "$1" "$2")
}
add_host "$run/fresh/conf/hosts.toml" direct
check "a missing hosts file and directory: made, with one table" is "$(grep -cx '\[\[host\]\]' "$run/fresh/conf/hosts.toml")" 1
add_host "$run/fresh/conf/hosts.toml" $'bad\rhost'
add_host "$run/fresh/conf/hosts.toml" 'bad"host'
check "an alias with a control character or a quote adds nothing" is "$(grep -cx '\[\[host\]\]' "$run/fresh/conf/hosts.toml")" 1
exit $fail
