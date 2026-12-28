#!/usr/bin/env bash
# Check what a sidebar with nothing new to show costs. A running loop polls
# `same`, which answers the same each time, and three hosts that fail, with
# stubs on its PATH that log each program it starts. Over 10 s it gathers no
# more than 12 times, though a poll ends some four times a second.
# A gather starts at most three programs, and git, which reads the
# workstation's HEAD on its own, starts at most twice. No file in the cache is
# written between gathers, no rows.N but rows.0 is there, and one removed is
# written again. A changed
# answer shows without waiting for the next gather a second brings: `same`
# holds its changed answer until just after a gather.
#   programs.sh
# Environment: BINARY, the crustasium-loop to run (default: this crate's
# release build, built if absent); SIDEBAR is not used.
# A throwaway tmux server, -L chkprog, runs the loop. Takes about 20 s.
# Changes nothing outside its temporary directory; kills only its own server
# and its own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
f() { tmux_on chkprog "$@"; }
claim_server chkprog
scratch chkprog
cleanup() { f ls >/dev/null 2>&1 && f kill-server; kill $live 2>/dev/null; rm -rf "$run"; }
trap cleanup EXIT
cache=$run/cache
mkdir "$cache"; mkfifo "$cache/kick"
log=$run/programs.log
: >"$log"

# the workstation's checkout, which the loop's HEAD is read from
ws=$run/ws
mkdir -p "$ws/bin" "$run/home/.local/bin"
cp "$repo/bin/crustasium-sessions" "$ws/bin/"
export GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x
git -C "$ws" init -q
git -C "$ws" add .
git -C "$ws" commit -q -m c
ln -s "$ws/bin/crustasium-sessions" "$run/home/.local/bin/crustasium-sessions"

# a session of this host and one of `same`, each long enough idle that its age
# does not change while the check runs
since=$(($(date +%s) - 7200))
printf '{"session_id":"aaaaaaaa-0000-4000-8000-000000000001","pid":%d,"cwd":"/r/local","entrypoint":"cli","state":"idle","since":%d}\n' \
  "$live" "$since" >"$run/state/crustasium/a.json"
answer() { # $1 the name of `same`'s session
  printf '{"session_id":"00000000-0000-4000-8000-0000000000f1","pid":1,"cwd":"/r/far","repo":"/r/far","tmux_pane":"%%71","entrypoint":"cli","state":"idle","since":%d,"name":"%s","subagents":0}\n\036\n\036{"host":{"commit":"%s","missing":[]}}\n' \
    "$since" "$1" "$(git -C "$ws" rev-parse HEAD)"
}
answer first-name >"$run/same.out"

# each program the loop starts: `time name arguments`, then what it asked for
logged() { # $1 name, $2 the command to hand on to
  printf '#!/usr/bin/env bash\necho "$EPOCHREALTIME %s ${*//$'"'"'\\n'"'"'/ }" >>"%s"\n%s\n' "$1" "$log" "$2" >"$run/bin/$1"
  chmod +x "$run/bin/$1"
}
for name in ps git uname stty; do logged $name "exec $(command -v $name) \"\$@\""; done
logged tmux "[[ -n \$TMUX ]] && exec $real_tmux \"\$@\"; exec $real_tmux -L chkprog \"\$@\""
# `same` holds a changed answer, $run/change, until 200 ms after the next
# gather begins, and says in $run/changed when it gave it
logged ssh "for a; do host=\$prev; prev=\$a; done
[[ \$host == same ]] || exit 255
if [[ -e $run/change ]]; then
  n=\$(grep -c ' tmux list-panes -s' $log)
  while (( \$(grep -c ' tmux list-panes -s' $log) == n )); do sleep 0.02; done
  sleep 0.2
  mv $run/change $run/same.out
  echo \"\$EPOCHREALTIME\" >$run/changed
fi
cat $run/same.out"
for h in same fail1 fail2 fail3; do printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$h" "$h" >>"$run/hosts.toml"; done

wait_for() { # $1 what, $2 seconds, $3.. test
  local what=$1 end=$((SECONDS + $2)); shift 2
  until "$@"; do
    (( SECONDS > end )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.05
  done
}
rows_show() { grep -aq "$1" "$cache/rows.0" 2>/dev/null; }

f new-session -d -s loop -x 100 -y 40 "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' CLAUDE_SIDEBAR_CHIME=off '$BINARY' '$cache'"
f set -p -t "$(f split-window -d -P -F '#{pane_id}' -t loop 'sleep 3600')" @frame_main 1
wait_for "the first rows" 10 rows_show first-name
sleep 3

# 10 s with nothing changing
# each file of the cache, its inode and its modification time; GNU stat first,
# BSD after
files() {
  { find "$cache" -type f -exec stat -c '%n %i %.9Y' {} + 2>/dev/null ||
    find "$cache" -type f -exec stat -f '%N %i %Fm' {} +; } | sort
}
before=$(files)
t0=$EPOCHREALTIME
sleep 10
t1=$EPOCHREALTIME
after=$(files)
awk -v a="$t0" -v b="$t1" '$1 >= a && $1 < b' "$log" >"$run/window"
gathers=$(grep -c ' tmux list-panes -s' "$run/window")
echo "      $gathers gathers in 10 s, $(grep -c ' ssh ' "$run/window") polls"
check "the loop gathers, and no more than 12 times in 10 s" test "$gathers" -ge 7 -a "$gathers" -le 12

# what a gather starts, in the same 10 s: the programs logged from one gather's
# first to the next's, but the polls' ssh and the reads of HEAD, which run on
# their own
most=$(awk '/ tmux list-panes -s/ { if (seen) print n; seen = 1; n = 0 }
  !/ ssh / && !/ git .*rev-parse/ { n++ }' "$run/window" | sort -n | tail -1)
echo "      most programs a gather started: $most"
check "a gather starts at most three programs" test "${most:-99}" -le 3
reads=$(grep -c ' git ' "$run/window")
echo "      git started $reads times in 10 s"
check "git starts at most twice in 10 s" test "$reads" -le 2

check "no file in the cache is written between gathers" test "${before:-no file listed}" = "$after"
check "no rows file but rows.0 exists" test "$(cd "$cache" && echo rows.*)" = rows.0
rm "$cache/rows.0"
wait_for "rows.0 written again" 3 rows_show first-name
check "a rows.0 gone from the cache is written again" rows_show first-name

# a changed answer, given just after a gather, the next a second off
for name in second-name third-name; do
  answer $name >"$run/change.new"
  rm -f "$run/changed"
  mv "$run/change.new" "$run/change"
  wait_for "the changed answer" 10 rows_show $name
  took=$(awk -v a="$(cat "$run/changed")" -v b="$EPOCHREALTIME" 'BEGIN { printf "%d", (b - a) * 1000 }')
  echo "      changed answer to rows: $took ms"
  check "a changed answer shows without waiting for the next gather (under 500 ms): $name" test "$took" -lt 500
done
exit $fail
