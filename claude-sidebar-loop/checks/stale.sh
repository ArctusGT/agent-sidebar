#!/usr/bin/env bash
# Check that a session idle past the stale cutoff leaves the sidebar and tops
# the picker. A running loop's rows leave out a session idle for `STALE_AFTER`
# (in the loop's frames.rs) or more with no subagents or shells running; the
# loop's `stale` file lists it, and the picker lists it first, as `stale`, with
# its host and age, oldest first, above the sessions and repos. A stale session
# with a subagent or a Bash shell running stays in the rows, and so does one
# whose repo holds a hotkey, numbered in its slot, and the picker lists it once,
# as stale; `pick N` for that hotkey shows it and starts no new session. A stale
# session that starts working returns to the rows at the next gather, and leaves
# the stale list. Choosing a stale item in the picker builds `jump` with its
# host, pane, relay and id, as choosing a session does (the jump itself is not
# run), and writes nothing to the session's state file.
#   stale.sh      (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Sessions: on this host idle 1 minute, 23 hours and 25 hours, and idle 26
# hours with a subagent, and 27 hours with a shell under its process, and
# 25 hours in a repo holding hotkey 1 (hotkey 2's repo has none), and 25 hours
# and 1 minute in the one repo holding hotkey 3; on
# remote-1 (a stub ssh reaching its own HOME) idle 30 hours. The loop runs in
# a throwaway tmux server, -L chkstale, and the picker's fzf is a stub that
# files what it is given, or chooses the item of the session named in
# STALE_CHOOSE, and the picker's tmux is a stub that logs the commands it is
# given, so nothing is typed or shown. remote-1 has no claude-sidebar
# here, so its repos are not listed and it is marked unreachable. Takes about
# 15 seconds.
# Changes nothing outside its temporary directory; kills only its own server
# and its own sleeps.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
claim_server chkstale
claim_server chkstalew
scratch chkstalew
trap 'tmux_on chkstale kill-server 2>/dev/null; tmux_on chkstalew kill-server 2>/dev/null; kill $live $shell_parent 2>/dev/null; rm -rf "$run"' EXIT

# the usual tmux, which the stub tmux reaches, holds one window and no session
tmux_on chkstalew -f /dev/null new-session -d -s work 'sleep 3600'

# remote-1 answers through its own HOME and state
mkdir -p "$run/host/.local/bin" "$run/host/state/claude-sessions"
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
exec env -u TMUX -u TMUX_PANE HOME=$run/host XDG_STATE_HOME=$run/host/state \
  PATH=$run/host/.local/bin:$run/bin:/usr/bin:/bin sh -c "\$last"
STUB
# a stub fzf files the picker's items, one per line, and cancels, or where
# STALE_CHOOSE names a session id, answers with an empty query and that
# session's item, as fzf does on Enter
cat >"$run/bin/fzf" <<STUB
#!/bin/sh
cat >"$run/items"
if [ -n "\$STALE_CHOOSE" ]; then
  echo
  grep -F "\$(printf '\037')\$STALE_CHOOSE\$(printf '\037')" "$run/items" | head -1
  exit 0
fi
exit 130
STUB
# the picker's tmux commands are logged, and reach the usual tmux as before,
# but `run-shell`, which would run the jump: that is logged and left unrun, so
# nothing here reaches a live frame
mv "$run/bin/tmux" "$run/bin/tmux.real"
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
echo "\$*" >>"$run/tmux.log"
[ "\$1" = run-shell ] && exit 0
exec "$run/bin/tmux.real" "\$@"
STUB
chmod +x "$run/bin/tmux"
chmod +x "$run/bin/ssh" "$run/bin/fzf"
ln -s "$repo/bin/claude-sessions" "$run/host/.local/bin/claude-sessions"
ln -s "$run/bin/tmux.real" "$run/host/.local/bin/tmux"
printf '[[host]]\nname = "remote-1"\nssh = "remote-1"\n' >"$run/hosts.toml"
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml

# a process with a Bash tool command under it, as Claude Code's: its child's
# arguments are `bash -c source <dir>/shell-snapshots/…`
bash -c 'bash -c "source /x/shell-snapshots/a 2>/dev/null; sleep 3600; true" & wait' &
shell_parent=$!
sleep 0.5

now=$(date +%s)
hour=3600
session() { # $1 state dir, $2 id, $3 hours idle (or seconds with an s suffix), $4 state, $5 pid, $6 name, $7 tmux pane, $8 cwd
  local idle=$3 pid=${5:-$live}
  [[ $idle == *s ]] && idle=${idle%s} || idle=$((idle * hour))
  printf '{"session_id":"%s","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"%s","since":%d}\n' \
    "$2" "$pid" "${8:-/r/$2}" "$7" "${4:-idle}" "$((now - idle))" >"$1/$2.json.new"
  mv "$1/$2.json.new" "$1/$2.json"
  [[ -z $6 ]] || printf '{"name":"%s"}\n' "$6" >"$1/$2.context.json"
}
here=$run/state/claude-sessions
there=$run/host/state/claude-sessions
session "$here" s-fresh 60s idle "" fresh-one
session "$here" s-23h 23 idle "" twenty-three
session "$here" s-25h 25 idle "" twenty-five
session "$here" s-agent 26 idle "" has-subagent
mkdir "$here/s-agent.agents"; : >"$here/s-agent.agents/a1"
session "$here" s-shell 27 idle "$shell_parent" has-shell
session "$there" s-mgmt 30 idle "" thirty-mgmt

# hotkey 1 holds the repo of a session idle 25 hours, in a pane on the check's
# tmux server; hotkey 2 holds a repo with no session
slot_pane=$(tmux_on chkstalew display -p -t work '#{pane_id}')
session "$here" s-slot 25 idle "" slotted "$slot_pane"
# hotkey 3's repo holds a stale session in a pane, which the loop gathers
# first, and a fresh one with none
mix_pane=$(tmux_on chkstalew new-window -d -P -F '#{pane_id}' -t work 'sleep 3600')
session "$here" s-mix-old 25 idle "" mixed-old "$mix_pane" /r/mixed
session "$here" s-mix-new 60s idle "" mixed-new "" /r/mixed
mkdir -p "$run/state/claude-sidebar"
printf '1\t\t/r/s-slot\n2\t\t/r/nobody\n3\t\t/r/mixed\n' >"$run/state/claude-sidebar/pins"

# the loop, drawing in a tmux server's pane, its cache a directory it makes ready
cache=$run/claude-sidebar
mkdir -p "$cache"
mkfifo "$cache/kick"
: >"$cache/jumped"
tmux_on chkstale -f /dev/null new-session -d -x 80 -y 40 \
  "env -u TMUX -u TMUX_PANE -u XDG_CONFIG_HOME PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$BINARY' '$cache' 2>'$run/loop.log'"

wait_for() { # $1 what, $2 seconds, then a command
  local what=$1 secs=$2 t0=$EPOCHREALTIME
  shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.1
  done
}
not() { ! "$@"; }
kick() { echo >"$cache/kick"; }
# the session ids of the rows, and of the stale list
in_rows() { tr '\0' '\n' 2>/dev/null <"$cache/rows.0" | cut -f4 | grep -qx -- "$1"; }
in_stale() { cut -f4 "$cache/stale" 2>/dev/null | grep -qx -- "$1"; }
# the heading and rows of the sidebar hold the host's name
heading_shown() { tr '\0' '\n' 2>/dev/null <"$cache/rows.0" | grep -qF -- "$1"; }
# a row's entry number, by session id
row_number() { tr '\0' '\n' 2>/dev/null <"$cache/rows.0" | awk -F'\t' -v id="$1" '$4 == id {print $5}'; }
slot_placeholder() { perl -0ne '@f = split /\t/, $_, -1; $found = 1 if $f[4] eq "2" && $f[3] eq "" && /no session/; END { exit !$found }' "$cache/rows.0"; }
settled() { in_rows s-fresh && in_stale s-mgmt; }
kick
wait_for "the first gathers, with remote-1's" 20 settled || { cat "$run/loop.log"; exit 1; }

check "a session idle 1 minute is in the sidebar" in_rows s-fresh
check "a session idle 23 hours is in the sidebar" in_rows s-23h
check "a session idle 25 hours is not in the sidebar" not in_rows s-25h
check "a session idle 25 hours is in the stale list" in_stale s-25h
check "remote-1's 30 hour session is not in the sidebar" not in_rows s-mgmt
check "remote-1's heading stays in the sidebar" heading_shown remote-1
check "a session idle 26 hours with a subagent running stays in the sidebar" in_rows s-agent
check "a session idle 27 hours with a shell running stays in the sidebar" in_rows s-shell
check "no session in the sidebar is in the stale list" not bash -c "cut -f4 '$cache/stale' | grep -qxE 's-(fresh|23h|agent|shell)'"

check "a session idle 25 hours in a slot's repo is in the sidebar, numbered 1" test "$(row_number s-slot)" = 1
check "and in the stale list" in_stale s-slot
check "a slot with a fresh and a stale session shows the fresh one in the slot, numbered 3" test "$(row_number s-mix-new)" = 3
check "and the stale one follows it, unnumbered" test -z "$(row_number s-mix-old)" && in_rows s-mix-old
check "a slot whose repo has no session reads no session" slot_placeholder

# the picker, with the loop's cache as the running sidebar's
picked() { rm -f "$run/items"; in_scratch "$SIDEBAR" picker >"$run/picker.out" 2>&1; }
picked
# an item's shown field (the seventh), colours stripped
shown_lines() { LC_ALL=C cut -d$'\x1f' -f7 "$run/items" | LC_ALL=C sed $'s/\e\\[[0-9;]*m//g'; }
first_kinds=$(shown_lines | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^(stale|session|repo|unreachable)$/) { print $i; break } }' | uniq | tr '\n' ' ')
check "the picker lists its stale sessions first, then sessions, then repos" test "$first_kinds" = "stale session repo unreachable "
stale_lines=$(shown_lines | grep -E '  stale  ')
check "the picker lists four stale sessions, the slots' included" test "$(wc -l <<<"$stale_lines" | tr -d ' ')" = 4
check "the slot's stale session is listed once in all" test "$(grep -cF -- $'\x1fs-slot\x1f' "$run/items")" = 1
check "and as stale" grep -qE 'stale +25h +. +slotted' <<<"$stale_lines"
check "the oldest, remote-1's 30 hours, is first, with its host and age" \
  grep -qE '^.* remote-1 +stale +30h +thirty-mgmt' <<<"$(head -1 <<<"$stale_lines")"
check "the 25 hour sessions follow, with their host and age" \
  grep -qE 'local +stale +25h +(twenty-five|slotted|mixed-old)' <<<"$(sed -n 2p <<<"$stale_lines")"
check "and the other 25 hour sessions after it" \
  test "$(sed -n '3,4p' <<<"$stale_lines" | grep -cE 'local +stale +25h +(twenty-five|slotted|mixed-old)')" = 2
check "the sessions kept in the sidebar are not in the stale section" not grep -qE 'stale.*(fresh-one|twenty-three|has-subagent|has-shell)' <<<"$stale_lines"
# choosing one acts as choosing a session: the item carries its host, relay, pane and id
stale_item=$(grep -F -- $'\x1fs-25h\x1f' "$run/items" | head -1)
check "a stale item carries the session's id and its directory, as a session's does" \
  test "$(LC_ALL=C cut -d$'\x1f' -f4,5 <<<"$stale_item" | tr '\037' ' ')" = "s-25h /r/s-25h"

# choosing a stale item is as choosing a session: the picker builds `jump` with
# its host, pane, relay session and id. `run-shell` is left unrun, so the jump
# itself is not seen here; the picker's own part is, and it writes nothing to
# the session's state file
since_before=$(cksum <"$here/s-25h.json")
: >"$run/tmux.log"
STALE_CHOOSE=s-25h in_scratch "$SIDEBAR" picker >"$run/picker.out" 2>&1
check "choosing the stale local session runs jump with its id" grep -qE "jump '' '' '' s-25h" "$run/tmux.log"
: >"$run/tmux.log"
STALE_CHOOSE=s-mgmt in_scratch "$SIDEBAR" picker >"$run/picker.out" 2>&1
check "choosing remote-1's stale session runs jump with its host, relay and id" grep -qE "jump remote-1 '' remote-1 s-mgmt" "$run/tmux.log"
check "the picker writes nothing to the stale session's state file" test "$(cksum <"$here/s-25h.json")" = "$since_before"
check "and it is still in the stale list" in_stale s-25h

# pick 1 shows the slot's stale session, which has a pane, and starts nothing
: >"$run/tmux.log"
in_scratch "$SIDEBAR" pick 1 >"$run/pick.out" 2>&1
check "pick 1 switches to the slot's stale session's pane" grep -qE "switch-client.* -t $slot_pane" "$run/tmux.log"
check "and starts no new session" not grep -qE 'new-(window|session)' "$run/tmux.log"

# a stale session that starts working returns to the sidebar at the next gather
session "$here" s-25h 25 working "" twenty-five
kick
wait_for "s-25h in the sidebar once working" 10 in_rows s-25h
check "a stale session that starts working returns to the sidebar" in_rows s-25h
check "and leaves the stale list" not in_stale s-25h
exit $fail
