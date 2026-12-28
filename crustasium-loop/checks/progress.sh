#!/usr/bin/env bash
# Check the frame's progress overlay, which `install-host --tmux` and `update
# --tmux` (what the picker's :connect and :update run) report to: each step in
# turn, then the outcome, then the overlay closes; an update's hosts each have
# theirs, and an outcome stays while the next host's steps show; with an overlay
# nothing goes to the message line, and with none, no frame or a tmux without
# floating panes, the summary does; a failure's reason stays on show before it does; typing
# in the frame's right pane or its sidebar reaches the focused one while the
# overlay shows, after a click on the overlay too; two jobs have a line each in
# one overlay; a relay waiting on its login says so; and a job that dies says
# it stopped before it goes.
#   progress.sh (SIDEBAR and BINARY choose what runs, as in lib.sh)
# The install is a stub: a stub ssh prints a host's steps and summary, and the
# update's gather and working checkout are stubs. Changes
# nothing outside its temporary directory; its three tmux servers are its own.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
# Three servers, all under lib.sh's own TMUX_TMPDIR: -L frame is the frame,
# loading the repo's tmux/tmux-frame.conf under a HOME of its own, -L chkprogw
# the usual tmux, where a relay is opened, and -L chkprogo holds the terminal
# the frame's client runs in, whose screen is what is read
for s in frame chkprogw chkprogo; do claim_server $s; done
scratch chkprogw
trap 'kill $live 2>/dev/null; rm -rf "$run"' EXIT

# a stub ssh. A host named `waits` has no master until its relay has made one.
# The install's ssh, the one that runs `sh -c`, prints what $run/host/HOST does
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
op=
while [ "\${1#-}" != "\$1" ]; do
  case \$1 in -o) shift ;; -O) op=\$2; shift ;; esac
  shift
done
host=\$1
shift
if [ -n "\$op" ]; then [ "\$host" != waits ] || [ -e $run/master ]; exit; fi
case "\$*" in *"sh -c"*) exec sh $run/host/\$host ;; esac
STUB
cat >"$run/bin/ssh-tmux" <<STUB
#!/bin/sh
sleep 4
: >$run/master
sleep 30
STUB
chmod +x "$run/bin/ssh" "$run/bin/ssh-tmux"
mkdir -p "$run/host" "$run/home/.local/bin"
ln -s "$SIDEBAR" "$run/home/.local/bin/crustasium"
cat >"$run/host/three" <<'HOST'
echo "@step cloning"; sleep 2
echo "@step checking out 123abc"; sleep 2
echo "@step linking"; sleep 2
echo "installed 123abc"
HOST
cat >"$run/host/broken" <<'HOST'
echo "@step cloning"; sleep 2
echo "could not clone: nothing changed"
echo "not installed, clone failed"
exit 1
HOST
cat >"$run/host/slow" <<'HOST'
echo "@step fetching"; sleep 5
echo "up to date at 123abc"
HOST
# its first step comes late, so what shows once its relay has logged in is seen
{ echo 'sleep 2'; cat "$run/host/slow"; } >"$run/host/waits"
cat >"$run/host/hangs" <<HOST
echo \$\$ >$run/hangs.pid
echo "@step linking"; exec sleep 60
HOST

# the stub tmux records what is put on the message line, and while $run/nofloat
# exists asks the server for a command it has not, in place of `new-pane`, as a
# tmux without floating panes would
mv "$run/bin/tmux" "$run/bin/tmux.real"
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
[ "\$1" != display-message ] || echo "\$*" >>"$run/messages"
if [ -e "$run/nofloat" ]; then
  n=\$#
  while [ \$n -gt 0 ]; do
    a=\$1
    shift
    case \$a in "new-pane "*) a="no-floating-panes \${a#new-pane }" ;; esac
    set -- "\$@" "\$a"
    n=\$((n - 1))
  done
fi
exec "$run/bin/tmux.real" "\$@"
STUB
chmod +x "$run/bin/tmux"
: >"$run/messages"
# the gather an update makes: the hosts in $run/behind are marked behind
rm "$run/bin/crustasium-loop"
cat >"$run/bin/crustasium-loop" <<STUB
#!/bin/sh
[ "\$1" = standings ] || exec "$BINARY" "\$@"
for h in \$(cat "$run/behind"); do printf '%s\\037%s\\0371\\037behind\\0370\\n' "\$h" "\$h"; done
STUB
chmod +x "$run/bin/crustasium-loop"
printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' broken broken three three >"$run/hosts.toml"
# a copy of the script in an installed checkout of its own, whose working
# checkout has a stub install.sh, so that an update has a workstation to update
mkdir -p "$run/share/bin" "$run/work"
cp "$SIDEBAR" "$run/share/bin/crustasium"
printf '#!/bin/sh\nsleep 2\necho "install.sh: nothing to change"\n' >"$run/work/install.sh"
chmod +x "$run/work/install.sh"
for d in share work; do
  git -C "$run/$d" init -q
  git -C "$run/$d" add -A
  git -C "$run/$d" -c user.name=x -c user.email=x@x commit -q -m x
done
echo "$run/work" >"$run/share/.git/crustasium-working-checkout"
installed=$(git -C "$run/work" rev-parse --short=9 HEAD)

f() { tmux_on frame "$@"; }
o() { tmux_on chkprogo "$@"; }
# the rows the overlay is on; the message line, below, repeats a summary
screen() { o capture-pane -p -t o: -S 0 -E 6; }
shows() { screen | grep -qF -- "$1"; }
not() { ! "$@"; }
is() { [[ $1 == "$2" ]]; }
floats() { f list-panes -t frame: -F '#{pane_floating_flag}' | grep -c 1; }
no_float() { [[ $(floats) == 0 ]]; }
active() { f display -p -t frame: '#{@frame_main}'; }
now_ms() { local t=${EPOCHREALTIME/./}; echo $((t / 1000)); }
wait_for() { # $1 what, $2 seconds, then a command
  local what=$1 secs=$2 t0
  shift 2
  t0=$(now_ms)
  until "$@"; do
    (($(now_ms) - t0 > secs * 1000)) && {
      echo "FAIL  timed out waiting for $what"; fail=1
      screen | sed 's/^/    | /'
      return 1
    }
    sleep 0.2
  done
  echo "ok    $what"
}
# run `install-host --tmux $@` from the frame's tmux, as the picker's :connect does
connect() { f run-shell -b "'$SIDEBAR' install-host --tmux $*"; }
# run `update --tmux` from the frame's tmux, as the picker's :update does
update() { f run-shell -b "env CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$run/share/bin/crustasium' update --tmux"; }
log_has() { grep -qxF -- "$1" "$run/crustasium.log"; }
no_message() { [[ ! -s $run/messages ]]; }

# the frame: its right pane and its left, which stands for the sidebar, each
# write what is typed to a file, and a client of it runs in a terminal of the
# third server
in_scratch "$real_tmux" -L chkprogw new-session -d -s work -x 140 -y 40 'sleep 3600'
in_scratch "$real_tmux" -L frame -f "$repo/tmux/tmux-frame.conf" new-session -d -s frame -x 140 -y 40 "cat >'$run/typed'"
f set -p @frame_main 1
f split-window -hbf -l 44 "cat >'$run/side'"
f set -p @claude_sidebar 1
f select-pane -t '{right}'
o -f /dev/null new-session -d -s o -x 140 -y 40 "env -u TMUX -u TMUX_PANE '$real_tmux' -L frame attach -t frame"
has_client() { [[ -n $(f list-clients -F x) ]]; }
wait_for "the frame's client" 5 has_client

# three steps, each in turn, then the outcome, then closed
connect three
wait_for "three steps: the first shows" 5 shows "three: cloning"
check "the overlay is at the top right, over the right pane" is "$(f list-panes -t frame: -F '#{?pane_floating_flag,#{pane_left} #{pane_top},}' | tr -d '\n')" "81 1"
check "and did not take the focus" is "$(active)" 1
wait_for "three steps: the second shows" 5 shows "three: checking out 123abc"
check "and replaces the first" not shows "three: cloning"
wait_for "three steps: the third shows" 5 shows "three: linking"
check "and replaces the second" not shows "three: checking out"
wait_for "the outcome shows" 5 shows "three: installed 123abc"
done_at=$(now_ms)
check "and replaces the last step" not shows "three: linking"
wait_for "the overlay closes" 9 no_float
shown=$(($(now_ms) - done_at))
check "after showing the outcome a few seconds (${shown}ms)" test "$shown" -ge 2500 -a "$shown" -lt 8000
check "nothing of it is left on screen" not shows "three:"
check "and no job is left recorded" test -z "$(ls "$run/state/crustasium/jobs")"

# a failure's reason stays on show before the overlay closes
connect broken
wait_for "a failed install: its step shows" 5 shows "broken: cloning"
wait_for "its reason shows" 5 shows "broken: failed: clone failed"
sleep 3
check "and is still on show 3s on" shows "broken: failed: clone failed"
wait_for "then the overlay closes" 6 no_float

# typing while the overlay shows, before and after a click on it
: >"$run/typed"
connect slow
wait_for "typing: the overlay is up" 5 shows "slow: fetching"
typed_is() { [[ $(cat "$run/typed") == "$1" ]]; }
o send-keys -t o: -l 'first'; o send-keys -t o: Enter
wait_for "what is typed reaches the right pane" 3 typed_is first
check "with the overlay still up" shows "slow: fetching"
# a left click, then a wheel tick up, as SGR mouse reports over the overlay
o send-keys -t o: -H 1b 5b 3c 30 3b 31 31 30 3b 32 4d 1b 5b 3c 30 3b 31 31 30 3b 32 6d
sleep 0.5
o send-keys -t o: -H 1b 5b 3c 36 34 3b 31 31 30 3b 32 4d
sleep 0.5
check "a click on the overlay leaves the focus on the right pane" is "$(active)" 1
check "a wheel over it puts it in no copy-mode" is "$(f list-panes -t frame: -F '#{?pane_floating_flag,#{pane_in_mode},}' | tr -d '\n')" 0
o send-keys -t o: -l 'second'; o send-keys -t o: Enter
wait_for "and what is typed after still reaches it" 3 typed_is $'first\nsecond'
# the same with the sidebar focused
side_is() { [[ $(cat "$run/side") == "$1" ]]; }
on_sidebar() { f display -p -t frame: '#{@claude_sidebar}'; }
f select-pane -t '{left}'
o send-keys -t o: -l 'third'; o send-keys -t o: Enter
wait_for "sidebar focused: what is typed reaches it" 3 side_is third
check "with the overlay still up" shows "slow: "
o send-keys -t o: -H 1b 5b 3c 30 3b 31 31 30 3b 32 4d 1b 5b 3c 30 3b 31 31 30 3b 32 6d
sleep 0.5
check "a click on the overlay returns the focus to the sidebar" is "$(on_sidebar)" 1
o send-keys -t o: -l 'fourth'; o send-keys -t o: Enter
wait_for "and what is typed after still reaches the sidebar" 3 side_is $'third\nfourth'
f select-pane -t '{right}'
wait_for "the overlay closes" 14 no_float

# two jobs at once: one overlay, a line each
connect slow
connect broken
row_of() { screen | grep -nF -- "$1" | cut -d: -f1; }
apart() {
  local slow broken
  slow=$(row_of "slow: ") broken=$(row_of "broken: ")
  [[ -n $slow && -n $broken && $slow != "$broken" ]]
}
wait_for "two jobs: each has a line of its own" 5 apart
check "in one overlay" is "$(floats)" 1
wait_for "which closes when both are done" 14 no_float

# a relay that has not logged in: the job says it is waiting on the Maintainer
connect --relay waits waits
wait_for "a relay with no master: the overlay says the login is waited on" 4 shows "waits: waiting on you: approve the ssh login"
wait_for "once logged in it says connecting" 8 shows "waits: connecting"
check "and no longer asks for the login" not shows "waiting on you"
wait_for "and it goes on to the host's steps" 8 shows "waits: fetching"
wait_for "the overlay closes" 14 no_float

# a job whose process dies says it stopped, for as long as any outcome
connect hangs
wait_for "a job killed: its step shows first" 5 shows "hangs: linking"
job=$(ls "$run/state/crustasium/jobs")
kill -9 "${job%.*}"
wait_for "it says it stopped before it finished" 4 shows "hangs: stopped before it finished"
stopped_at=$(now_ms)
check "in place of its step" not shows "hangs: linking"
wait_for "then the overlay closes" 9 no_float
shown=$(($(now_ms) - stopped_at))
check "after showing that a few seconds (${shown}ms)" test "$shown" -ge 2500 -a "$shown" -lt 8000
check "and the job is no longer recorded" test -z "$(ls "$run/state/crustasium/jobs")"
kill "$(cat "$run/hangs.pid")" 2>/dev/null

# an update of this workstation and two hosts, the first of which fails
check "no install has put its summary on the message line" no_message
echo "broken three" >"$run/behind"
: >"$run/crustasium.log"
update
wait_for "update: this workstation's step shows" 5 shows "local: building and linking"
wait_for "update: its outcome shows" 5 shows "local: installed $installed"
wait_for "update: the first host's step shows" 5 shows "broken: cloning"
check "and this workstation's outcome is still on show" shows "local: installed $installed"
wait_for "update: its failure shows, with the reason" 5 shows "broken: failed: clone failed"
failed_at=$(now_ms)
wait_for "update: the next host's first step shows" 3 shows "three: cloning"
check "and the failure is still on show" shows "broken: failed: clone failed"
wait_for "update: the second step shows" 5 shows "three: checking out 123abc"
check "and the failure is still on show" shows "broken: failed: clone failed"
broken_gone() { ! shows "broken: "; }
wait_for "the failure leaves" 8 broken_gone
shown=$(($(now_ms) - failed_at))
check "after its few seconds (${shown}ms)" test "$shown" -ge 2500 -a "$shown" -lt 8000
check "with the second host still under way" shows "three: "
wait_for "update: the second host's outcome shows" 5 shows "three: installed 123abc"
done_at=$(now_ms)
wait_for "then the overlay closes" 9 no_float
shown=$(($(now_ms) - done_at))
check "after showing that a few seconds (${shown}ms)" test "$shown" -ge 2500 -a "$shown" -lt 8000
check "the update put no summary on the message line" no_message
check "the log holds this workstation's report" log_has "local: installed $installed"
check "and the failed host's" log_has "broken: not installed, clone failed"
check "and the other's" log_has "three: installed 123abc"

# where no host needs an update, the overlay says so
: >"$run/behind"
update
wait_for "no host to update: the overlay says so" 8 shows "no host to update"
check "and no host has a line" not shows "three:"
wait_for "the overlay closes" 14 no_float
check "nothing on the message line" no_message

# a tmux without floating panes: the summary is on the message line
: >"$run/nofloat"
connect three
wait_for "no floating panes: an install's summary is on the message line" 12 grep -qxF "display-message three: installed 123abc" "$run/messages"
: >"$run/messages"
echo three >"$run/behind"
update
wait_for "no floating panes: an update's summary is on the message line" 12 grep -qxF "display-message three: installed 123abc" "$run/messages"
check "and this workstation's" grep -qxF "display-message local: installed $installed" "$run/messages"
check "and no overlay opened" no_float
rm "$run/nofloat"

# no frame running: the same
f kill-server
: >"$run/messages"
in_scratch "$SIDEBAR" install-host --tmux three >/dev/null 2>&1
check "no frame: an install's summary is on the message line" grep -qxF "display-message three: installed 123abc" "$run/messages"
: >"$run/messages"
CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml in_scratch "$run/share/bin/crustasium" update --tmux >/dev/null 2>&1
check "no frame: an update's summary is on the message line" grep -qxF "display-message three: installed 123abc" "$run/messages"
exit $fail
