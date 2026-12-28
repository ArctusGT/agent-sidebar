#!/usr/bin/env bash
# Drive a throwaway sidebar end to end and check: no entry is numbered until a
# repo holds a hotkey; a kick gathers at once; `pick N` jumps to entry N,
# local and remote, with no tagged file, and with no sidebar running; a jump
# made during a slow gather keeps the cursor; an unreachable host shows
# within one ssh ConnectTimeout while the other hosts
# keep updating. @claude_wait on a session's window shows and clears its mark.
# `pin-shown N` gives a hotkey to the repo on show and takes it away again, and
# `pick N` on a hotkey with no session starts one. The sidebar's own keys: it
# shows no query line and no terminal cursor; j, k, the arrows and the wheel
# move its cursor, Enter and a click show the entry, Esc focuses the right
# pane, and other letters, and M-n, M-o and M-p, do nothing. A jump to a
# host's heading shows its relay window and asks the host for nothing.
#   e2e.sh        (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Two throwaway tmux servers: -L chke2e is the frame (a right pane attached
# to the usual tmux, and the sidebar), -L chke2eu the usual tmux, reached
# through a tmux wrapper on PATH whenever TMUX is unset. Local sessions are
# state files under its own XDG_STATE_HOME and HOME; hosts come from its own
# hosts file and a stub ssh: `fake` answers two sessions at once, `slow`
# answers after 2 s, `down` fails after 3 s, as a host past ConnectTimeout.
# TMPDIR is its own, so the sidebar's cache is too. Takes about a minute.
# Changes nothing outside its temporary directory; kills only its own two
# servers and its own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
f() { tmux_on chke2e "$@"; }
w() { tmux_on chke2eu "$@"; }
claim_server chke2e
claim_server chke2eu
scratch chke2eu
cleanup() {
  f ls >/dev/null 2>&1 && f kill-server
  w ls >/dev/null 2>&1 && w kill-server
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
cache=$run/crustasium
mkdir -p "$run/nosidebar"
cat >"$run/bin/ssh" <<EOF
#!/bin/sh
for a; do host=\$prev; prev=\$a; done
case "\$prev" in
  *crustasium-sessions*) ;;
  *) echo "\$host \$prev" >>"$run/ssh-jumps"; exit 0 ;;
esac
case "\$host" in
  fake) cat "$run/fake.out" ;;
  slow) sleep 2; exit 0 ;;
  down) sleep 3; exit 255 ;;
esac
EOF
chmod +x "$run/bin/ssh"
# counts the gathers by the one listing of every process each makes, as rows.0,
# written only when it changes, does not show them
printf '#!/bin/sh\n[ "$*" = "-A -o ppid= -o tty= -o args=" ] && echo >>"%s"\nexec %s "$@"\n' \
  "$run/gathers" "$(command -v ps)" >"$run/bin/ps"
chmod +x "$run/bin/ps"
: >"$run/gathers"
now=$(date +%s)
printf '{"session_id":"00000000-0000-4000-8000-0000000000f1","pid":1,"cwd":"/r/remote1","repo":"/r/remote1","tmux_pane":"%%71","entrypoint":"cli","state":"idle","since":%d,"name":"remote one","subagents":0,"context":null}\n{"session_id":"00000000-0000-4000-8000-0000000000f2","pid":1,"cwd":"/r/remote2","repo":"/r/remote2","tmux_pane":"%%72","entrypoint":"cli","state":"idle","since":%d,"name":"remote two","subagents":0,"context":null}\n\036%%71\n' "$now" "$now" >"$run/fake.out"
CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml
hosts() { # the hosts, by name, each name also its ssh destination
  : >"$run/hosts.toml"
  for h; do printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$h" "$h" >>"$run/hosts.toml"; done
}
hosts fake

# the usual tmux: two local panes, and fake's relay window
pane_a=$(w new-session -d -P -F '#{pane_id}' -s work -x 120 -y 40 'sleep 3600')
# its own window: @claude_wait is a window's, and entries of one window share it
pane_b=$(w new-window -d -P -F '#{pane_id}' -t work: 'sleep 3600')
relay_window=$(w new-window -d -P -F '#{window_id}' -t work: 'sleep 3600')
w set -w -t "$relay_window" @ssh_tmux fake
# a's repo is a directory that exists, for `start` to open a window in; `claude`
# is a stub that waits, on the PATH new windows of the usual tmux take
mkdir "$run/ra"
printf '#!/bin/sh\nexec sleep 3600\n' >"$run/bin/claude"
chmod +x "$run/bin/claude"
w set-environment -g PATH "$run/bin:$PATH"
state aaaaaaaa-0000-4000-8000-000000000001 "$pane_a" idle "$run/ra"
state bbbbbbbb-0000-4000-8000-000000000002 "$pane_b" idle
w select-pane -t "$pane_a"
# with no hotkeys, nothing is numbered
numbered() { perl -0ne 'chomp; @f = split /\t/, $_, -1; print "$f[4] " if $f[4] ne ""' "$@"; }
check "with no hotkeys no entry is numbered" test -z "$(in_scratch "$SIDEBAR" rows | numbered)"
# a's, b's, and fake's two repos hold 1 to 4
pins=$run/state/crustasium/pins
mkdir -p "${pins%/*}"
printf '1\t\t%s\n2\t\t/r/bbbbbbbb-0000-4000-8000-000000000002\n3\tfake\t/r/remote1\n4\tfake\t/r/remote2\n' "$run/ra" >"$pins"

start="env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$SIDEBAR'"
# the frame: its right pane a client of the usual tmux, on pane a
f new-session -d -s frame -x 160 -y 50 "env -u TMUX -u TMUX_PANE $real_tmux -L chke2eu attach -t work"
f set -p @frame_main 1
side=$(f split-window -hbf -l 44 -P -F '#{pane_id}' "$start")
main=$(f list-panes -F '#{pane_id} #{@frame_main}' | awk '$2 == 1 {print $1}')
frame_socket=$(f display -p '#{socket_path}')
client() { w list-clients -F '#{pane_id} #{window_id}' | head -1; }
# the sidebar's commands, as the frame's tmux hooks and keys run them
cmd() { in_scratch env TMUX="$frame_socket,0,0" "$SIDEBAR" "$@"; }
# the sidebar's pane as drawn, and the item its pointer is on, from 1: the
# item of rows.0 whose lines hold the screen line the pointer is on
screen() { f capture-pane -p -t "$side"; }
cursor() {
  local row
  row=$(screen | grep -n '^>' | head -1 | cut -d: -f1)
  [[ -n $row ]] || return 0
  perl -0ne 'BEGIN { $r = shift } chomp; @f = split /\t/, $_, 8; $line += 1 + ($f[7] =~ tr/\n//);
    if ($r <= $line) { print $i + 1; exit } $i++' "$row" "$cache/rows.0"
}
# the screen line, from 1, an item's first line is drawn on
line_of() { perl -0ne 'BEGIN { $n = shift } chomp; @f = split /\t/, $_, 8; if ($i++ == $n - 1) { print $line + 1; exit }
  $line += 1 + ($f[7] =~ tr/\n//)' "$1" "$cache/rows.0"; }
# input to the sidebar: keys by name, or bytes as a terminal sends them
key() { f send-keys -t "$side" "$@"; }
bytes() { f send-keys -l -t "$side" "$1"; }
cursor_is() { [[ $(cursor) == "$1" ]]; }
# the gathers begun so far
gathers() { wc -l <"$run/gathers" | tr -d ' '; }
wait_rows() { # $1 perl regex rows.0 must match, $2 seconds; prints the time it took
  local t0=$EPOCHREALTIME
  while ! perl -0777 -ne "exit !(/$1/)" "$cache/rows.0" 2>/dev/null; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > $2 * 1000000 )) && { echo timeout; return 1; }
    sleep 0.02
  done
  echo "$(( (${EPOCHREALTIME/./} - ${t0/./}) / 1000 )) ms"
}

# wait_for WHAT SECONDS COMMAND...: until COMMAND succeeds; past the time, the
# case fails
wait_for() {
  local what=$1 secs=$2 t0=$EPOCHREALTIME
  shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.02
  done
}
# a gather begun since $m was read, and given 200 ms to end
gathered() { (( $(gathers) > m )) && sleep 0.2; }

wait_rows 'remote two' 10 >/dev/null || { echo "FAIL  timed out waiting for the first rows"; fail=1; }
sleep 1.5
items=$(perl -0ne 'chomp; @f = split /\t/, $_, -1; $f[6] =~ s/\e\[[0-9;]*m//g; ($t) = $f[6] =~ /(\S.*)/; print "[$f[0]|$f[1]|$f[2]|$f[4]|$f[5]] $t\n"' "$cache/rows.0")
echo "rows.0:"; echo "$items" | sed 's/^/  /'
check "four numbered entries, in number order" test "$(echo "$items" | awk -F'|' '$4 != "" {printf "%s ", $4}')" = "1 2 3 4 "
check "the hotkey area is first, a host's own repos' entries under its heading" \
  test "$(perl -0ne 'chomp; @f = split /\t/, $_, -1; print $f[4] eq "" ? "h" : "n"' "$cache/rows.0")" = nnnnhh
check "a remote repo's label is its host, in the host's colour" \
  grep -aqF $'\e[36mfake\e[39m:remote1' "$cache/rows.0"
check "the right pane's entry on show" grep -q "^\[|$pane_a||1|1\]" <<<"$items"
wait_for "the cursor on item 1" 3 cursor_is 1
check "the cursor follows it to item 1" test "$(cursor)" = 1
check "no tagged file in the cache" test ! -e "$cache/tagged"

# a shell beside pane a, in its window and with the focus, keeps a's entry on
# show, as pin-shown takes the entry on show
shell=$(w split-window -P -F '#{pane_id}' -t "$pane_a" 'sleep 3600')
m=$(gathers)
cmd kick
wait_for "a gather with the shell focused" 3 gathered
check "a shell beside pane a keeps a's entry on show" \
  perl -0ne 'BEGIN { $p = shift } chomp; @f = split /\t/, $_, -1; $on = $f[1] if $f[5] eq "1";
    END { exit !($on eq $p) }' \
  "$pane_a" "$cache/rows.0"
w kill-pane -t "$shell"
w select-pane -t "$pane_a"

# @claude_wait on pane b's window shows the mark on b's entry only, and unset
# clears it, each within a gather (a second) or two
item_of() { # $1 session id: that session's item
  perl -0777 -ne 'for (split /\0/) { print if /^[^\t]*\t[^\t]*\t[^\t]*\t'"$1"'\t/ }' "$cache/rows.0"
}
a_before=$(item_of aaaaaaaa-0000-4000-8000-000000000001)
b_before=$(item_of bbbbbbbb-0000-4000-8000-000000000002)
w set -w -t "$pane_b" @claude_wait 1
took=$(wait_rows '\xe2\x97\x8f' 3)
echo "      @claude_wait set to mark: $took"
check "setting @claude_wait shows the mark within two gathers" test "${took% ms}" -lt 2500 2>/dev/null
check "the mark is on b's entry" grep -q $'\xe2\x97\x8f' <<<"$(item_of bbbbbbbb-0000-4000-8000-000000000002)"
check "a's entry is byte-identical" test "$(item_of aaaaaaaa-0000-4000-8000-000000000001)" = "$a_before"
w set -wu -t "$pane_b" @claude_wait
took=$(wait_rows '\A(?![\s\S]*\xe2\x97\x8f)' 3)
echo "      @claude_wait unset to clear: $took"
check "unsetting it clears the mark within two gathers" test "${took% ms}" -lt 2500 2>/dev/null
check "b's entry is byte-identical to before" test "$(item_of bbbbbbbb-0000-4000-8000-000000000002)" = "$b_before"

# a kick, just after a gather: the change shows at once, not at the next second
m=$(gathers); wait_for "a gather" 8 gathered
state aaaaaaaa-0000-4000-8000-000000000001 "$pane_a" working "$run/ra"
cmd kick
took=$(wait_rows 'working' 2)
echo "      kick to rows: $took"
check "a kick gathers at once (under 500 ms)" test "${took% ms}" -lt 500 2>/dev/null

# pick N: local, then remote
cmd pick 2
sleep 0.5
check "pick 2 moves the right pane's client to pane b" test "$(client | cut -d' ' -f1)" = "$pane_b"
wait_for "the cursor on item 2" 3 cursor_is 2
check "and the cursor to its item, 2" test "$(cursor)" = 2

# jump to fake's heading (no pane, no id): its relay window, and no ssh.
# No remote jump has made the log yet
touch "$run/ssh-jumps"
jumps=$(wc -l <"$run/ssh-jumps")
cmd jump fake '' fake ''
sleep 1
check "a jump to a host's heading moves the client to its relay window" test "$(client | cut -d' ' -f2)" = "$relay_window"
check "and asks the host for nothing" test "$(wc -l <"$run/ssh-jumps")" -eq "$jumps"
# back to pane b, so pick 3 below has the client to move
cmd pick 2
wait_for "the client back on pane b" 3 eval '[[ $(client | cut -d" " -f1) == "$pane_b" ]]'

cmd pick 3
sleep 1
check "pick 3 moves the client to fake's relay window" test "$(client | cut -d' ' -f2)" = "$relay_window"
check "and asks fake to show its pane %71" grep -q "pane='%71'" "$run/ssh-jumps"
wait_for "the cursor on item 3" 3 cursor_is 3
check "and the cursor to item 3" test "$(cursor)" = 3
check "still no tagged file" test ! -e "$cache/tagged"

# the sidebar's own keys, with fake's %71 on show and the cursor on its item, 3
check "the sidebar has no terminal cursor" test "$(f display -p -t "$side" '#{cursor_flag}')" = 0
has_word() { [[ -n $2 && $1 == *"$2"* ]]; }
# the last word of the first item's second line, which does not move with the
# Clawd's frame, is on the screen's second line: the first item starts at
# the top
second_word=$(perl -0ne 'chomp; @f = split /\t/, $_, 8; $l = (split /\n/, $f[7])[1]; $l =~ s/\e\[[0-9;]*m//g; print $1 if $l =~ /(\S+)\s*$/; exit' "$cache/rows.0")
second_line=$(screen | sed -n 2p)
check "and no query line: the first item starts at the top" has_word "$second_line" "$second_word"
client_on() { [[ $(client | cut -d' ' -f1) == "$1" ]]; }
client_in() { [[ $(client | cut -d' ' -f2) == "$1" ]]; }
main_active() { [[ $(f display -p -t "$main" '#{pane_active}') == 1 ]]; }
claudes() { w list-panes -a -F '#{pane_start_command}' | grep -c '^claude'; }
windows=$(claudes)
jumps=$(wc -l <"$run/ssh-jumps")
client_before=$(client)
key x q z a M-n M-o M-p
sleep 0.5
check "letters, and M-n, M-o and M-p, change nothing in the sidebar" \
  test "$(cursor):$(claudes):$(wc -l <"$run/ssh-jumps"):$(client)" = "3:$windows:$jumps:$client_before"
key k
wait_for "the cursor on item 2" 3 cursor_is 2
key Down
wait_for "the cursor on item 3" 3 cursor_is 3
key j
wait_for "the cursor on item 4" 3 cursor_is 4
key Up
wait_for "the cursor on item 3" 3 cursor_is 3
check "j, k and the arrows move the cursor an item" cursor_is 3
bytes $'\e[<64;3;3M'
wait_for "the wheel up to item 2" 3 cursor_is 2
bytes $'\e[<65;3;3M'
wait_for "the wheel down to item 3" 3 cursor_is 3
check "the wheel moves the cursor" cursor_is 3
key k
wait_for "the cursor on item 2" 3 cursor_is 2
sleep 2.5
check "a cursor moved by hand stays while the session on show does" cursor_is 2
key Enter
wait_for "the client on pane b" 4 client_on "$pane_b"
check "Enter shows the entry under the cursor" test "$(client | cut -d' ' -f1)" = "$pane_b"
check "and the cursor follows it, staying on 2" cursor_is 2
bytes $'\e[<0;5;'"$(line_of 1)"M
wait_for "the client on pane a" 4 client_on "$pane_a"
check "a click on an entry shows it" test "$(client | cut -d' ' -f1)" = "$pane_a"
wait_for "the cursor on item 1" 3 cursor_is 1
bytes $'\e[<0;5;'"$(line_of 3)"M
wait_for "the client on fake's relay window" 4 client_in "$relay_window"
check "a click shows a remote entry through its relay" test "$(client | cut -d' ' -f2)" = "$relay_window"
f select-pane -t "$side"
check "the sidebar has the focus" test "$(f display -p -t "$side" '#{pane_active}')" = 1
key Escape
wait_for "the focus on the right pane" 3 main_active
check "Esc puts the focus on the right pane" test "$(f display -p -t "$main" '#{pane_active}')" = 1

# a pane resized while the rows stay as they are is drawn again within a
# gather, the pointer's item, the last in the list, kept on screen: the
# sidebar is shrunk by splitting a pane under it
# no Clawd moving, or its ticks would draw the pane anyway
state aaaaaaaa-0000-4000-8000-000000000001 "$pane_a" idle "$run/ra"
state bbbbbbbb-0000-4000-8000-000000000002 "$pane_b" idle
sleep 2.5
for _ in $(seq 7); do key j; done
wait_for "the cursor on the last item" 3 cursor_is 6
pointer_shown() { screen | grep -q '^>'; }
under=$(f split-window -v -d -P -F '#{pane_id}' -t "$side" -l 45 'sleep 3600')
wait_for "the pointer in the shrunk pane" 3 pointer_shown
check "a resized pane is drawn at its new size" pointer_shown
f kill-pane -t "$under"

# with no sidebar running: pick gathers once for itself
env TMUX="$frame_socket,0,0" PATH="$run/bin:$PATH" TMPDIR="$run/nosidebar/" HOME="$run/home" \
  XDG_STATE_HOME="$run/state" CLAUDE_SIDEBAR_HOSTS="$run/hosts.toml" "$SIDEBAR" pick 1
sleep 0.5
check "pick 1 with no sidebar moves the client to pane a" test "$(client | cut -d' ' -f1)" = "$pane_a"

# a jump during a slow gather: the gather began with pane a on show and
# ends after the jump to pane b; `pick` puts the cursor on b's item at once,
# and the gather that saw a on show does not take it back
hosts fake slow
m=$(gathers); wait_for "a gather" 8 gathered  # a gather done
sleep 1.5                                                     # the next one under way, held by slow
w switch-client -t "$pane_a"; w select-pane -t "$pane_a"
cmd kick
sleep 3                                                       # rows show pane a, cursor on 1
before=$(cursor)
check "the cursor was on a's item, 1, before the jump" test "$before" = 1
m=$(gathers); wait_for "a gather" 8 gathered
sleep 2                                                       # mid-gather again
cmd pick 2
sleep 0.3
positions=""
for _ in $(seq 40); do positions+="$(cursor) "; sleep 0.1; done
echo "      cursor before $before, then every 100 ms: $positions"
check "a jump during a gather puts the cursor on its entry at once, and it stays" \
  test -z "$(tr ' ' '\n' <<<"$positions" | grep -vx 2 | grep .)"

# an unreachable host: shown within one ConnectTimeout (3 s) of its first
# gather, while the other hosts and this one keep updating
hosts fake down
m=$(gathers); wait_for "a gather" 8 gathered
cmd kick
took=$(wait_rows 'unreachable' 6)
echo "      kick to unreachable shown: $took"
check "unreachable within one ConnectTimeout (under 3.5 s)" test "${took% ms}" -lt 3500 2>/dev/null
state bbbbbbbb-0000-4000-8000-000000000002 "$pane_b" waiting
took=$(wait_rows 'waiting' 9)
echo "      local change shown: $took"
check "this host still updates, within two gathers of 3 s and a second" test "${took% ms}" -lt 8000 2>/dev/null
sed 's/remote two/remote 2b/' "$run/fake.out" >"$run/fake.out.new" && mv "$run/fake.out.new" "$run/fake.out"
took=$(wait_rows 'remote 2b' 9)
echo "      fake's change shown: $took"
check "the other host still updates" test "${took% ms}" -lt 8000 2>/dev/null
# pin-shown: b is on show and holds 2; the same number again takes it away,
# and the other hotkeys stay
numbers_are() { [[ $(in_scratch "$SIDEBAR" rows | numbered) == "$1 " ]]; }
cmd pin-shown 2
wait_for "2 taken away" 6 numbers_are "1 3 4"
check "pin-shown 2 on the repo holding 2 removes it, and 1, 3, 4 stay" numbers_are "1 3 4"
# 0 goes to b's repo, last in the area, and M-0 reaches it
cmd pin-shown 0
wait_for "0 given" 6 numbers_are "1 3 4 0"
check "pin-shown 0 lists 0 last in the area" numbers_are "1 3 4 0"
cmd pick 1
sleep 0.5
cmd pick 0
sleep 0.5
check "pick 0 moves the client to pane b" test "$(client | cut -d' ' -f1)" = "$pane_b"
# a's session ends: its repo stays in its slot with no pane, and pick 1 opens
# a window running claude there
rm "$run/state/crustasium/aaaaaaaa-0000-4000-8000-000000000001.json"
slot_empty() { in_scratch "$SIDEBAR" rows | perl -0ne 'chomp; @f = split /\t/, $_, -1; $hit = 1 if $f[4] eq "1" && $f[1] eq "" && $f[3] eq ""; END { exit($hit ? 0 : 1) }'; }
cmd kick
wait_for "a's slot empty" 6 slot_empty
check "a repo whose sessions ended stays in its slot with no pane" slot_empty
windows=$(w list-panes -a -F '#{pane_start_command}' | grep -c '^claude')
cmd pick 1
started() { [[ $(w list-panes -a -F '#{pane_start_command}' | grep -c '^claude') -gt $windows ]]; }
started_none() { [[ $(w list-panes -a -F '#{pane_start_command}' | grep -c '^claude') -eq $windows && $(wc -l <"$run/ssh-jumps") -eq $jumps ]]; }
wait_for "claude started in a's repo" 6 started
check "pick 1 on it starts claude there" started
# the second display line of the item numbered $1, less its colours
note_of() { in_scratch "$SIDEBAR" rows | perl -0ne 'BEGIN { $n = shift } chomp; @f = split /\t/, $_, -1;
  if ($f[4] eq $n) { $f[7] =~ s/\e\[[0-9;]*m//g; print +(split /\n/, $f[7])[1] =~ s/^\s+//r; exit }' "$1"; }
cmd pin-shown 0
wait_for "0 taken away" 6 numbers_are "1 3 4"
# the window pick 1 opened is on show; b, whose repo 2 goes to, takes its place
w switch-client -t "$pane_b"; w select-pane -t "$pane_b"
cmd kick
b_on_show() { perl -0ne 'BEGIN { $p = shift } chomp; @f = split /\t/, $_, -1; $hit = 1 if $f[1] eq $p && $f[5] eq "1"; END { exit($hit ? 0 : 1) }' "$pane_b" "$cache/rows.0"; }
wait_for "b on show" 6 b_on_show
cmd pin-shown 2
wait_for "2 given" 6 numbers_are "1 2 3 4"
# a slot on an unreachable host says so, and one on a host the hosts file does
# not list does too, and M-N there starts no window and opens no ssh
printf '6\tdown\t/r/d\n7\tghost\t/r/g\n' >>"$pins"
cmd kick
wait_for "the slots of 6 and 7" 6 numbers_are "1 2 3 4 6 7"
check "a slot on an unreachable host reads unreachable" test "$(note_of 6)" = unreachable
check "a slot on an unlisted host reads unknown host" test "$(note_of 7)" = "unknown host"
windows=$(w list-panes -a -F '#{pane_start_command}' | grep -c '^claude')
jumps=$(wc -l <"$run/ssh-jumps")
cmd pick 7
sleep 1
check "M-7 on the unlisted host starts nothing" started_none
# its number is released: M-Shift-7 on the repo on show takes it as usual
cmd pick 2
wait_for "b on show" 9 b_on_show
cmd pin-shown 7
no_ghost() { ! grep -q ghost "$pins"; }
wait_for "7 off the unlisted host" 6 no_ghost
check "M-Shift-7 on another repo takes it from the unlisted host" \
  test "$(grep -c "^7	" "$pins"):$(grep -c ghost "$pins")" = 1:0
echo "log:"; sed 's/^/  /' "$run/crustasium.log" 2>/dev/null
exit $fail
