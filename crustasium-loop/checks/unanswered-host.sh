#!/usr/bin/env bash
# Check that a host which does not answer holds up no other: with a running
# sidebar loop listing hosts `live` (answers at once), `late` (answers after
# 2 s) and `dead` (fails after 3 s, as a host past ConnectTimeout). The first
# rows come without waiting for them, with `late` and `dead` listed with no
# sessions and not marked down. Each then shows its sessions, or unreachable,
# once its poll ends. `live` stopping answering is marked unreachable, and
# listed again once it answers. A kick shows a local change in well under a
# second, and has `live` and `dead` poll again at once, without waiting out
# the interval after their poll ended. `ridden` (`login = false`) reads
# `not connected` with no ssh started to poll it while it has no master; once a
# master listens it is polled, with ssh's own connections ruled out, and
# listed, reads unreachable while that master does not answer, and once that
# master has gone reads `not connected` and is polled no more. The others are
# polled with a master made if there is none.
#   unanswered-host.sh
# Environment: BINARY, the crustasium-loop to run (default: this crate's
# release build, built if absent); SIDEBAR, as in lib.sh, is not used.
# A throwaway tmux server, -L chkpoll, runs the loop; ssh is a stub on PATH
# that logs the time each poll starts, and the options of each `ridden` poll
# and `live` poll. `ssh -G` names `ridden`'s master socket
# /tmp/crustasium-chkpoll-PID, which the check listens on and removes. Takes
# about 35 s. Changes nothing else outside its temporary directory; kills only
# its own server, sleep and listener.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
f() { tmux_on chkpoll "$@"; }
claim_server chkpoll
scratch chkpoll
master=/tmp/crustasium-chkpoll-$$
cleanup() { f ls >/dev/null 2>&1 && f kill-server; kill $live $listener 2>/dev/null; rm -rf "$run" "$master"; }
trap cleanup EXIT
cache=$run/cache
mkdir "$cache"; mkfifo "$cache/kick"

# the stub ssh: each poll's start is a line `seconds host` in ssh.log
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for a; do host=\$prev; prev=\$a; done
# -G, which connects to nothing: the path of the master's socket
case " \$* " in *" -G "*) echo "controlpath $master"; exit 0 ;; esac
case "\$host" in live|ridden) echo "\$*" >"$run/\$host.args" ;; esac
perl -MTime::HiRes=time -e 'printf "%.3f %s\n", time, shift' "\$host" >>"$run/ssh.log"
case "\$host" in
  live) [ -e "$run/live.down" ] && exit 255; cat "$run/live.out" ;;
  late) sleep 2; cat "$run/live.out" ;;
  dead) sleep 3; exit 255 ;;
  ridden) [ -S "$master" ] && [ ! -e "$run/ridden.down" ] || exit 255; cat "$run/live.out" ;;
esac
STUB
chmod +x "$run/bin/ssh"
printf '{"session_id":"00000000-0000-4000-8000-0000000000f1","pid":1,"cwd":"/r/remote1","repo":"/r/remote1","tmux_pane":"%%71","entrypoint":"cli","state":"idle","since":%d,"subagents":0}\n\036\n' "$(date +%s)" >"$run/live.out"
: >"$run/ssh.log"
for h in live late dead; do printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$h" "$h" >>"$run/hosts.toml"; done
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml

now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
ms_since() { perl -e 'printf "%d", (shift() - shift()) * 1000' "$(now)" "$1"; }
# host $1's heading line in rows.0, less its colours
heading() {
  perl -0ne 'BEGIN { $h = shift } for (split /\0/) { @f = split /\t/, $_, -1;
    if ($f[0] eq $h && $f[2] eq $h) { $f[7] =~ s/\e\[[0-9;]*m//g; print $f[7]; exit } }' "$1" "$cache/rows.0" 2>/dev/null
}
# how many sessions the rows list under host $1: its entries with a session id
sessions_of() {
  perl -0ne 'BEGIN { $h = shift } for (split /\0/) { @f = split /\t/, $_, -1; $n++ if $f[0] eq $h && $f[3] ne "" }
    END { print $n + 0 }' "$1" "$cache/rows.0" 2>/dev/null
}
listed_up() { [[ $(sessions_of "$1") == 1 && $(heading "$1") != *unreachable* ]]; }
down() { [[ $(heading "$1") == *unreachable* ]]; }
unconnected() { [[ $(heading "$1") == *'not connected'* && $(heading "$1") != *unreachable* ]]; }
listed_bare() { [[ -n $(heading "$1") && $(heading "$1") != *unreachable* && $(sessions_of "$1") == 0 ]]; }
wait_for() { # $1 what, $2 seconds, $3.. test
  local what=$1 secs=$2 t0; t0=$(now); shift 2
  until "$@"; do
    (( $(ms_since "$t0") > secs * 1000 )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.02
  done
}
polls_of() { grep -c " $1\$" "$run/ssh.log"; }
polled_past() { [[ $(polls_of "$1") -gt $2 ]]; } # host $1 has begun more than $2 polls
start_of() { grep " $1\$" "$run/ssh.log" | sed -n "${2}p" | cut -d' ' -f1; } # host $1's poll $2, from 1
has_working() { grep -aq working "$cache/rows.0"; }
has_idle() { ! has_working; }

t0=$(now)
f new-session -d -s loop -x 100 -y 40 "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$BINARY' '$cache'"
wait_for "the first rows" 10 test -e "$cache/rows.0"
first=$(ms_since "$t0")
echo "      loop started to first rows: $first ms"
# waiting on late would add 2 s, and on dead 3 s
check "the first rows do not wait on the hosts not answering (under 1900 ms)" test "$first" -lt 1900
check "a host not yet answered is listed with no sessions, and not marked down" listed_bare late
check "and so is a host that will not answer" listed_bare dead

wait_for "live's session listed" 3 listed_up live
check "a host that answers has its sessions listed" listed_up live
wait_for "late's session listed" 4 listed_up late
check "a host answering late has them listed once it has" listed_up late
wait_for "dead marked down" 5 down dead
check "a host that does not answer is marked down within its timeout" down dead

# ridden, which may not be logged in to: reached only through a master
printf '[[host]]\nname = "ridden"\nssh = "ridden"\nlogin = false\n' >>"$run/hosts.toml"
wait_for "ridden marked not connected" 4 unconnected ridden
check "a host with no login and no master reads not connected" unconnected ridden
sleep 2.5 # two intervals of its poll
check "and no ssh is started to poll it" test "$(polls_of ridden)" = 0
perl -MIO::Socket::UNIX -e 'my $s = IO::Socket::UNIX->new(Listen => 64, Local => shift) or die; 1 while $s->accept' "$master" &
listener=$!
wait_for "ridden's session listed" 4 listed_up ridden
check "once its master is open it is polled and listed" listed_up ridden
check "its poll rules out a connection of ssh's own" grep -q 'ControlMaster=no -o ProxyCommand=false' "$run/ridden.args"
: >"$run/ridden.down"
wait_for "ridden marked unreachable" 4 down ridden
check "with its master open and no answer it reads unreachable" down ridden
rm "$run/ridden.down"
wait_for "ridden's session listed again" 4 listed_up ridden
# the listener gone, its socket stays, as a master killed leaves it
kill $listener
wait $listener 2>/dev/null
wait_for "ridden marked not connected again" 4 unconnected ridden
n=$(polls_of ridden)
sleep 2.5
check "with its master gone it reads not connected, and is not polled" test "$(polls_of ridden)" = "$n"
check "a host that may be logged in to has a master made" grep -q 'ControlMaster=auto' "$run/live.args"

# live stops answering: marked down within one interval (1 s) and one poll
: >"$run/live.down"
t0=$(now)
wait_for "live marked down" 4 down live
echo "      live stops answering to unreachable: $(ms_since "$t0") ms"
check "a host that stops answering is marked down within a poll and a second" test "$(ms_since "$t0")" -lt 2500
rm "$run/live.down"
wait_for "live listed again" 4 listed_up live
check "and is no longer once it answers" listed_up live

# a kick: a local change shows at once, with dead's poll under way
printf '{"session_id":"%s","pid":%d,"cwd":"/r/local","tmux_pane":"%%1","entrypoint":"cli","state":"working","since":%d}\n' \
  aaaaaaaa-0000-4000-8000-000000000001 "$live" "$(date +%s)" >"$run/state/crustasium/a.json.new"
mv "$run/state/crustasium/a.json.new" "$run/state/crustasium/a.json"
# Only dead is listed. Its answer lands about 3 s after its poll starts, so it
# cannot land within 300 ms of all five kicks, and the gathers on their own
# come a second apart. Five kicks at different offsets into that second each
# show the change at once; a gather coming by itself would pass one of them
# by luck, not all.
printf '[[host]]\nname = "dead"\nssh = "dead"\n' >"$run/hosts.toml"
sleep 1.2
slowest=0
for offset in 0.13 0.31 0.47 0.67 0.83; do
  sleep "$offset"
  if has_working; then state=idle; mark=has_idle; else state=working; mark=has_working; fi
  printf '{"session_id":"%s","pid":%d,"cwd":"/r/local","tmux_pane":"%%1","entrypoint":"cli","state":"%s","since":%d}\n' \
    aaaaaaaa-0000-4000-8000-000000000001 "$live" "$state" "$(date +%s)" >"$run/state/crustasium/a.json.new"
  mv "$run/state/crustasium/a.json.new" "$run/state/crustasium/a.json"
  t0=$(now)
  echo >"$cache/kick"
  wait_for "the local change" 3 $mark
  took=$(ms_since "$t0")
  (( took > slowest )) && slowest=$took
done
echo "      slowest of five kicks to a local change shown, dead polling: $slowest ms"
check "a kick's gather shows a change well under a second with a host down (each under 300 ms)" test "$slowest" -lt 300
for h in live late dead; do printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$h" "$h" >>"$run/hosts.toml.new"; done
mv "$run/hosts.toml.new" "$run/hosts.toml"

# a kick has live's poll start again at once. live answers without delay, so
# without a kick its next poll would start a second after the last ended
n=$(polls_of live)
wait_for "a poll of live to begin" 3 polled_past live "$n"
n=$(polls_of live)
sleep 0.2
t0=$(now)
echo >"$cache/kick"
wait_for "live to poll again" 3 polled_past live "$n"
took=$(ms_since "$t0")
echo "      kick to live's next poll starting: $took ms"
check "a kick has a host poll again at once, not a second after its poll ended (under 400 ms)" test "$took" -lt 400

# and has dead's poll, under way, start again as soon as it ends: 3 s after
# it began, with a kick during it
n=$(polls_of dead)
wait_for "a poll of dead to begin" 5 polled_past dead "$n"
n=$(polls_of dead)
began=$(start_of dead "$n")
sleep 1
echo >"$cache/kick"
wait_for "dead to poll again" 6 polled_past dead "$n"
gap=$(perl -e 'printf "%d", (shift() - shift()) * 1000' "$(start_of dead $((n + 1)))" "$began")
echo "      dead's poll started to the next, with a kick during it: $gap ms"
check "a kick during a poll has the next begin as it ends (under 3400 ms)" test "$gap" -lt 3400
exit $fail
