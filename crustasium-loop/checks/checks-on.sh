#!/usr/bin/env bash
# Check `dev/checks-on` against a stub ssh that runs its command on this host:
# the working tree as it stands reaches the copy, uncommitted and new files
# with it and ignored files not; a passing, a failing and a once-failing stub
# check are each reported as such, with the exit status to match; --against
# keeps back a line the commit fails too; the calling session counts one
# subagent more during a run and none after it, however it ends; no process or
# directory of a run is left, after TERM, INT and KILL too, a daemonised
# process included; with no master connection it says to open the relay and
# runs no other ssh; and AGENTS.md says how the suite is run.
#   checks-on.sh   (no arguments)
# The repository checked is a stub one in a scratch directory, with stub checks
# and a stub cargo; no tmux server is started and no host is reached. Works in
# that directory, under ${TMPDIR:-/tmp}, and in the runs' own /tmp/cr.*, and
# removes both.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
repo=$(cd "$(dirname "$0")/../.." && pwd)
fail=0
check() { # $1 description, $2.. test
  local what=$1; shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; fail=1; fi
}

scratch=$(mktemp -d "${TMPDIR:-/tmp}/chkon.XXXXXX") || exit 1
# what the stub checks record, for this script to look for
export SEEN=$scratch/seen
trap 'kill $(cat "$SEEN"/pids 2>/dev/null) 2>/dev/null; rm -rf "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/home" "$scratch/state/crustasium" "$scratch/tmp" "$SEEN"

# -O check succeeds where $SEEN/no-master is absent. Anything else runs its last
# argument apart from this process, on the same input and output, so that
# killing this one ends neither, as with a real ssh
cat >"$scratch/bin/ssh" <<'STUB'
#!/usr/bin/env bash
echo "$*" | head -1 >>"$SEEN/ssh"
if [[ " $* " == *" -O check "* ]]; then [[ ! -e $SEEN/no-master ]]; exit; fi
for last; do :; done
# a connection that goes silent after the first bytes of the upload
if [[ -e $SEEN/stall ]]; then
  exec 3<&0
  exec < <(head -c 100 <&3; echo "$BASHPID" >>"$SEEN/pids"; exec sleep 60 2>/dev/null)
fi
exec perl -MPOSIX -e 'if (my $p = fork) { waitpid $p, 0; exit($? >> 8) } POSIX::setsid(); exec "bash", "-c", $ARGV[0]' "$last"
STUB
chmod +x "$scratch/bin/ssh"
# records the directory a run makes on the host
cat >"$scratch/bin/mktemp" <<STUB
#!/usr/bin/env bash
made=\$($(command -v mktemp) "\$@") || exit
[[ \$made != /tmp/cr.* ]] || echo "\$made" >"\$SEEN/made"
echo "\$made"
STUB
chmod +x "$scratch/bin/mktemp"
for tool in cargo tmux mise; do printf '#!/bin/sh\nexit 0\n' >"$scratch/bin/$tool"; chmod +x "$scratch/bin/$tool"; done

export HOME=$scratch/home XDG_STATE_HOME=$scratch/state TMPDIR=$scratch/tmp PATH=$scratch/bin:$PATH
export GIT_AUTHOR_NAME=check GIT_AUTHOR_EMAIL=check@example.invalid
export GIT_COMMITTER_NAME=check GIT_COMMITTER_EMAIL=check@example.invalid
unset XDG_CONFIG_HOME CARGO_HOME
session=11111111-2222-3333-4444-555555555555
export CLAUDE_CODE_SESSION_ID=$session

# the repository that is checked
fixture=$scratch/fix
checks=$fixture/crustasium-loop/checks
mkdir -p "$fixture/dev" "$checks"
# the bound on the upload cut to seconds
sed 's/^upload_seconds=.*/upload_seconds=3/' "$repo/dev/checks-on" >"$fixture/dev/checks-on"
chmod +x "$fixture/dev/checks-on"
ln -s "$repo/bin" "$fixture/bin"
echo ignored.txt >"$fixture/.gitignore"
echo committed >"$fixture/data"
stub() { # $1 name; stdin its body
  { echo '#!/usr/bin/env bash'; cat; } >"$checks/$1"
  chmod +x "$checks/$1"
}
stub pass.sh <<'STUB'
echo "ok    passes"
STUB
stub fail.sh <<'STUB'
echo "FAIL  in both trees"
exit 1
STUB
stub once.sh <<'STUB'
[[ -e $SEEN/once ]] && { echo "ok    second time"; exit 0; }
: >"$SEEN/once"
echo "FAIL  the first time"
exit 1
STUB
# committed, so both trees have it: its exit status is recorded in neither
stub unfinished.sh <<'STUB'
mkdir -p ../logs/unfinished.sh.exit ../logs/again/unfinished.sh.exit ../logs/against/unfinished.sh.exit
STUB
git -C "$fixture" init -q -b main
git -C "$fixture" add -A
git -C "$fixture" commit -qm base
# from here on uncommitted: a changed file, a new one, an ignored one, checks
echo changed >"$fixture/data"
echo new >"$fixture/new"
echo secret >"$fixture/ignored.txt"
stub copy.sh <<'STUB'
st=0
[[ $(cat data) == changed ]] && echo "ok    changed" || { echo "FAIL  the change is missing"; st=1; }
[[ -e new ]] && echo "ok    new" || { echo "FAIL  the new file is missing"; st=1; }
[[ ! -e ignored.txt ]] && echo "ok    ignored" || { echo "FAIL  an ignored file was copied"; st=1; }
pwd >"$SEEN/tree"
exit $st
STUB
# passes, printing lines that read like a failure's
stub noisy.sh <<'STUB'
echo "FAIL  as a case name"
echo "error: as expected"
echo "outputs DIFFER"
STUB
# kills the process running it, the first time, so no exit status is recorded
stub die.sh <<'STUB'
[[ -e $SEEN/died ]] && { echo "ok    second time"; exit 0; }
: >"$SEEN/died"
kill -KILL $(ps -o ppid= -p $PPID)
STUB
# nowhere for its exit status to be written, either time
stub noexit.sh <<'STUB'
mkdir -p ../logs/noexit.sh.exit ../logs/again/noexit.sh.exit
STUB
for n in 1 2 3 4 5 6; do
  stub "slow$n.sh" <<'STUB'
sleep 1
STUB
done
# a writer whose reader has gone is ended by SIGPIPE, 141, not left to fail
stub pipe.sh <<'STUB'
yes 2>/dev/null | head -1 >/dev/null
[[ ${PIPESTATUS[0]} == 141 ]] || { echo "FAIL  SIGPIPE is ignored"; exit 1; }
STUB
# a process that leaves the check's group and session, as a tmux server does
stub daemon.sh <<'STUB'
pwd >"$SEEN/tree"
perl -MPOSIX -e 'fork && exit; POSIX::setsid(); exec "bash", "-c", "echo \$\$ >>\"\$SEEN/pids\"; while :; do sleep 0.2; done"' >/dev/null 2>&1
while [[ ! -s $SEEN/pids ]]; do sleep 0.1; done
echo "ok    started"
STUB
stub hang.sh <<'STUB'
./crustasium-loop/checks/daemon.sh
echo $$ >>"$SEEN/pids"
: >"$SEEN/hanging"
while :; do sleep 0.2; done
STUB

# the local side runs under /bin/bash, which on a Mac is 3.2
on() { /bin/bash "$fixture/dev/checks-on" "$@"; }
reset() { rm -rf "$SEEN"; mkdir -p "$SEEN"; }
# the calling session, live as long as this script
printf '{"session_id":"%s","pid":%d,"cwd":"/r","state":"idle","since":1}\n' "$session" $$ \
  >"$scratch/state/crustasium/$session.json"
subagents() { "$repo/bin/crustasium-sessions" | jq -r --arg s "$session" 'select(.session_id == $s) | .subagents'; }
# whether nothing a run recorded is left: its directory on the host, its
# processes and the subagent marker
nothing_left() {
  local tree pid dir
  tree=$(cat "$SEEN/tree") || return 1
  dir=${tree%/*}
  [[ $dir == */cr.* && ! -e $dir ]] || { echo "left: $dir" >&2; return 1; }
  for pid in $(cat "$SEEN/pids" 2>/dev/null); do
    ! kill -0 "$pid" 2>/dev/null || { echo "running: $pid" >&2; return 1; }
  done
  [[ $(subagents) == 0 ]]
}
# whether the session holds no subagent marker. Read before any count, which
# removes a marker whose run is gone
no_marker() { [[ -z $(ls -A "$scratch/state/crustasium/$session.agents" 2>/dev/null) ]]; }
# wait up to $1 seconds for the test $2..
within() {
  local tries=$(($1 * 10)); shift
  while ((tries-- > 0)); do "$@" 2>/dev/null && return 0; sleep 0.1; done
  return 1
}

reset
out=$(on remote-1 copy.sh 2>&1); status=$?
check "an uncommitted change and a new file reach the copy, an ignored file does not" \
  test "$status" = 0 -a "$(grep -c '^ok    copy.sh$' <<<"$out")" = 1
((status == 0)) || echo "$out"
check "after a run the session's marker is removed" no_marker
check "after a run nothing of it is left" nothing_left

reset
out=$(on remote-1 pass.sh fail.sh once.sh 2>&1); status=$?
check "a passing check is reported ok" grep -qx 'ok    pass.sh' <<<"$out"
check "a failing check is reported with its line" grep -qxF '        FAIL  in both trees' <<<"$out"
check "a failing check is reported FAIL" grep -qx 'FAIL  fail.sh' <<<"$out"
check "a once-failing check is reported flaky" grep -qx 'flaky once.sh' <<<"$out"
check "a failure exits 1" test "$status" = 1
logs=$(sed -n 's/^logs: //p' <<<"$out")
check "each check's log is kept on this host" grep -q '^ok    passes' "$logs/pass.sh.log"
check "after a failed run the session's marker is removed" no_marker
reset
out=$(on remote-1 once.sh 2>&1); status=$?
check "a run whose only failure is once exits 0" test "$status" = 0

# fail.sh now also fails a line the commit does not have
stub fail.sh <<'STUB'
echo "FAIL  in both trees"
echo "FAIL  only the checkout's"
exit 1
STUB
reset
out=$(on remote-1 --against HEAD fail.sh 2>&1); status=$?
check "with --against the checkout's own line is reported" grep -qF "FAIL  only the checkout's" <<<"$out"
check "with --against a line both trees fail is not" test "$(grep -c 'in both trees' <<<"$out")" = 0
check "with --against an own line exits 1" test "$status" = 1
git -C "$fixture" show HEAD:crustasium-loop/checks/fail.sh >"$checks/fail.sh"
reset
out=$(on remote-1 --against HEAD fail.sh 2>&1); status=$?
check "with --against only the commit's failures exits 0" test "$status" = 0
check "and says the check is known" grep -q '^known fail.sh' <<<"$out"
check "and counts it known in the summary" grep -qx '3 run, 0 failed, 0 flaky, 1 known' <<<"$out"

reset
out=$(on remote-1 noisy.sh 2>&1); status=$?
check "a check that exits 0 passes, whatever it prints" \
  test "$status" = 0 -a "$(grep -c '^ok    noisy.sh$' <<<"$out")" = 1

reset
out=$(on remote-1 die.sh slow1.sh slow2.sh slow3.sh slow4.sh slow5.sh slow6.sh 2>&1); status=$?
check "a check with no exit status recorded is not ok" \
  test "$(grep -c '^ok    die.sh$' <<<"$out")" = 0
check "and its line says it did not finish" grep -q '^        did not finish' <<<"$out"
check "and the checks after it are still run beside each other" \
  test "$(grep -c '^ok    slow' <<<"$out")" = 6

reset
out=$(on remote-1 noexit.sh 2>&1); status=$?
check "a check that never records an exit status fails the run" \
  test "$status" = 1 -a "$(grep -c '^FAIL  noexit.sh$' <<<"$out")" = 1

reset
out=$(on remote-1 --against HEAD unfinished.sh 2>&1); status=$?
check "a commit's unfinished run takes nothing from the checkout's" \
  test "$status" = 1 -a "$(grep -c '^FAIL  unfinished.sh$' <<<"$out")" = 1

reset
out=$(on remote-1 pipe.sh 2>&1); status=$?
check "a check runs with SIGPIPE as usual" grep -qx 'ok    pipe.sh' <<<"$out"

reset
on remote-1 daemon.sh 2>&1 | true
check "a run whose output is closed leaves nothing" within 20 nothing_left

reset
: >"$SEEN/stall"
on remote-1 pass.sh >/dev/null 2>&1 &
pid=$!
within 10 test -s "$SEEN/made"
made=$(cat "$SEEN/made")
check "an upload that goes silent is given up, its directory removed" \
  within 15 test -n "$made" -a ! -e "$made"
wait "$pid" 2>/dev/null
status=$?
check "and the run is reported unfinished" test "$status" = 4
kill $(cat "$SEEN/pids") 2>/dev/null

reset
on remote-1 daemon.sh >/dev/null 2>&1
check "after a run a daemonised process of it is gone" nothing_left

# a run that hangs, ended by signal $1
interrupted() { # $1 signal
  local pid during status
  reset
  # INT is ignored in a background command unless reset before bash starts
  perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' /bin/bash "$fixture/dev/checks-on" remote-1 hang.sh >/dev/null 2>&1 &
  pid=$!
  within 60 test -e "$SEEN/hanging"
  during=$(subagents)
  check "during a run the session counts one subagent ($1)" test "$during" = 1
  kill "-$1" "$pid"
  wait "$pid" 2>/dev/null
  status=$?
  check "$1 ends the command nonzero" test "$status" != 0
  # nothing runs on KILL to clear the marker, so there the count says it
  [[ $1 == KILL ]] || check "after $1 the session's marker is removed" no_marker
  check "after $1 nothing of the run is left" within 20 nothing_left
}
interrupted TERM
interrupted INT
interrupted KILL

reset
: >"$SEEN/no-master"
out=$(on remote-1 pass.sh 2>&1); status=$?
check "with no master connection it exits nonzero" test "$status" != 0
check "and says to open the host's relay" grep -q "open the host's relay" <<<"$out"
check "and runs no ssh but -O check" test "$(wc -l <"$SEEN/ssh" | tr -d ' ')" = 1 -a "$(grep -c -- '-O check' "$SEEN/ssh")" = 1

section=$(awk '/^## /{p = 0} /^## The checks$/{p = 1} p' "$repo/AGENTS.md" | tr '\n' ' ')
check "AGENTS.md has Agents on the Mac run the suite with dev/checks-on" \
  grep -q 'On the Mac.*dev/checks-on linux-ws' <<<"$section"
check "AGENTS.md has decoy.sh and e2e.sh never run locally" \
  grep -q 'never.*decoy\.sh.*e2e\.sh' <<<"$section"
exit $fail
