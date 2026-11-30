#!/usr/bin/env bash
# Check that a host which does not answer holds up no other: with a running
# sidebar loop listing hosts `live` (answers at once), `late` (answers after
# 2 s) and `dead` (fails after 3 s, as a host past ConnectTimeout), the first
# rows come without waiting for them, with `late` and `dead` listed with no sessions
# and not marked down; each then shows its sessions, or unreachable, once its
# poll ends; `live` stopping answering is marked unreachable within a poll and
# listed again once it answers; a kick shows a local change in well under a
# second, and has `live` and `dead` poll again at once rather than a second
# after their poll ended.
#   unanswered-host.sh        (SIDEBAR and BINARY choose what runs, as in lib.sh)
# A throwaway tmux server, -L chkpoll, runs the loop; ssh is a stub on PATH
# that logs the time each poll starts. Takes about 30 s. Changes nothing
# outside its temporary directory; kills only its own server and its own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
f() { tmux_on chkpoll "$@"; }
claim_server chkpoll
scratch chkpoll
cleanup() { f ls >/dev/null 2>&1 && f kill-server; kill $live 2>/dev/null; rm -rf "$run"; }
trap cleanup EXIT
cache=$run/cache
mkdir "$cache"; mkfifo "$cache/kick"

# the stub ssh: each poll's start is a line `seconds host` in ssh.log
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for a; do host=\$prev; prev=\$a; done
perl -MTime::HiRes=time -e 'printf "%.3f %s\n", time, shift' "\$host" >>"$run/ssh.log"
case "\$host" in
  live) [ -e "$run/live.down" ] && exit 255; cat "$run/live.out" ;;
  late) sleep 2; cat "$run/live.out" ;;
  dead) sleep 3; exit 255 ;;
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

t0=$(now)
f new-session -d -s loop -x 100 -y 40 "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$BINARY' '$cache'"
wait_for "the first rows" 10 test -e "$cache/rows.0"
first=$(ms_since "$t0")
echo "      loop started to first rows: $first ms"
# the loop takes about 0.8 s to start with no host listed; waiting on late would add 2 s, dead 3 s
check "the first rows do not wait on the hosts not answering (under 1500 ms)" test "$first" -lt 1500
check "a host not yet answered is listed with no sessions, and not marked down" listed_bare late
check "and so is a host that will not answer" listed_bare dead

wait_for "live's session listed" 3 listed_up live
check "a host that answers has its sessions listed" listed_up live
wait_for "late's session listed" 4 listed_up late
check "a host answering late has them listed once it has" listed_up late
wait_for "dead marked down" 5 down dead
check "a host that does not answer is marked down within its timeout" down dead

# live stops answering: marked down within a poll (a second between, and the poll)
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
  aaaaaaaa-0000-4000-8000-000000000001 "$live" "$(date +%s)" >"$run/state/claude-sessions/a.json.new"
mv "$run/state/claude-sessions/a.json.new" "$run/state/claude-sessions/a.json"
sleep 0.15
t0=$(now)
echo >"$cache/kick"
wait_for "the local change" 3 has_working
took=$(ms_since "$t0")
echo "      kick to a local change shown, dead polling: $took ms"
check "a kick's gather shows a change well under a second with a host down (under 500 ms)" test "$took" -lt 500

# a kick has a poll start again at once: live's poll takes no time, so the next
# starts a second (the wait) after it, or on the kick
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

# and has the poll of dead, under way, start again as soon as it ends, 3 s
# after it began, rather than a second after that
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
