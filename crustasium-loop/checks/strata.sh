#!/usr/bin/env bash
# Check `ask-strata` against a stub `pi`: it writes the stub's answer to the result
# file, prints only that path and exits 0; a failing stub, a missing pi and an
# unreadable file exit 1 with the reason in the result file; the file's
# contents appear in the result only where the stub's answer or, when it fails,
# its stderr quotes them; and
# while it runs the calling session counts one subagent more in both gathers
# (crustasium-sessions and `crustasium-loop sessions`), none once it ends,
# including when it is killed (TERM, HUP, KILL). Not INT: a command started in
# the background by a non-interactive shell inherits INT ignored, which no trap
# can undo, so only a terminal's Ctrl-C reaches it.
#   strata.sh        (BINARY chooses the crustasium-loop, as in lib.sh)
# The calling session is a stub: a copy of bash named `claude`, which writes
# the session's state file with its own pid and runs `ask-strata` below it with
# CLAUDE_CODE_SESSION_ID set, as Claude Code's Bash tool does. No real
# pi, Claude or Strata is started: PATH is cut of any real pi. Works in a
# scratch directory under ${TMPDIR:-/tmp}, which it removes; changes nothing
# else.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
scratch nosuchserver
PATH=$(path_without pi)
trap 'kill $live $(cat "$run/claude.pid" 2>/dev/null) 2>/dev/null; rm -rf "$run"' EXIT

mkdir -p "$run/claude-bin" "$run/pi-bin"
cp "$(command -v bash)" "$run/claude-bin/claude"
ln -s "$repo/bin/ask-strata" "$run/bin/ask-strata"
ln -s "$repo/bin/crustasium-state" "$run/bin/crustasium-state"

canary=BLUE-HERON-42
echo "the canary is $canary" >"$run/data.txt"
session_id=11111111-2222-3333-4444-555555555555

# a stub pi: logs its arguments and the length of its stdin, then does
# $PI_MODE: partial (half an answer on stdout, then exit 1), answer (an answer
# that does not quote the file), quote (one that does), quote_err (the file's
# contents on stderr, exit 1), fail (a reason on stderr, exit 1), wait (answers
# once $PI_LOG.go exists) or hang (records its pid and sleeps)
cat >"$run/pi-bin/pi" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$PI_LOG"
wc -c </dev/stdin >>"$PI_LOG"
file=
for a in "$@"; do [[ $a == @* ]] && file=${a#@}; done
case $PI_MODE in
  answer) echo "the answer" ;;
  quote) echo "it says: $(cat "$file")" ;;
  quote_err) echo "stderr says: $(cat "$file")" >&2; exit 1 ;;
  partial) echo "PARTIAL-ANSWER"; echo "died" >&2; exit 1 ;;
  fail) echo "401: missing or wrong API key" >&2; exit 1 ;;
  wait) : >"$PI_LOG.started"; while [[ ! -f $PI_LOG.go ]]; do sleep 0.1; done; echo done ;;
  hang) echo $$ >"$PI_LOG.pid"; exec sleep 600 ;;
esac
STUB
chmod +x "$run/pi-bin/pi"

# ask-strata run by the stub session `claude`, which writes the session's state
# file, runs `ask-strata "$@"` with its stdout and status kept in $run/stdout and
# $run/status, and then, where KEEP is set, stays alive as a process
run_ask_strata() { # $1.. arguments for ask-strata; PI_PATH the directory that holds pi
  rm -f "$run/status" "$run/stdout"
  PI_PATH=${PI_PATH-$run/pi-bin} PI_LOG=$run/pi.log SESSION=$session_id RUN=$run \
    in_scratch "$run/claude-bin/claude" -c '
      echo $$ >"$RUN/claude.pid"
      printf "{\"session_id\":\"$SESSION\",\"pid\":$$,\"cwd\":\"/r\",\"state\":\"idle\",\"since\":1}\n" \
        >"$XDG_STATE_HOME/crustasium/$SESSION.json"
      PATH=$PI_PATH:$PATH CLAUDE_CODE_SESSION_ID=${NO_SESSION_ID-$SESSION} ask-strata "$@" >"$RUN/stdout" </dev/null 2>"$RUN/stderr"
      echo $? >"$RUN/status"
      [[ -n $KEEP ]] && exec sleep 600' claude "$@" </dev/null
}
result() { cat "$(cat "$run/stdout")"; }

# Each mode is listed in the stub's comment as `mode (what it does)`, and the grep below looks for that shape.
check "the stub's comment names every mode its case handles" bash -c '
  comment=$(awk "/^# a stub pi:/ {on=1} /^cat >/ {on=0} on" "$0")
  for mode in $(sed -n "/^case /,/^esac/ s/^ *\([a-z_]*\)) .*/\1/p" "$1/pi-bin/pi"); do
    grep -Eq "(^|[^a-z_])$mode \\(" <<<"$comment" || { echo "unlisted: $mode"; exit 1; }
  done' "$0" "$run"

PI_MODE=answer run_ask_strata "$run/data.txt" "what is the canary?"
check "an answer: exits 0" test "$(cat "$run/status")" = 0
check "an answer: the result file holds the stub's answer" test "$(result)" = "the answer"
check "an answer: stdout is the result path alone" test "$(wc -l <"$run/stdout" | tr -d ' ')" = 1 -a -f "$(cat "$run/stdout")"
check "an answer: the file's contents appear nowhere in what it printed or in the result" \
  bash -c '! grep -rq "$0" "$1/stdout" "$1/stderr" "$(dirname "$(cat "$1/stdout")")"' "$canary" "$run"
check "an answer: pi runs one-shot with the Strata provider and model, the question and the file" \
  test "$(sed -n 1,8p "$run/pi.log" | tr '\n' ' ')" = "-p --provider strata --model qwen4-35b-a3b-balanced -- what is the canary? @$run/data.txt "
check "an answer: pi's stdin is empty" test "$(tail -1 "$run/pi.log" | tr -d ' ')" = 0
result_dir=$(dirname "$(cat "$run/stdout")")
check "an answer: the result directory is private" test "$(stat -c %a "$result_dir" 2>/dev/null || stat -f %Lp "$result_dir")" = 700

PI_MODE=quote run_ask_strata "$run/data.txt" "quote it"
check "a quoting answer: the result holds the contents where the answer quotes them" test "$(result)" = "it says: the canary is $canary"

PI_MODE=fail run_ask_strata "$run/data.txt" "what is the canary?"
check "a failing pi: exits 1" test "$(cat "$run/status")" = 1
check "a failing pi: the result file holds the status and pi's reason" \
  bash -c 'grep -q "pi exited with status 1" "$0" && grep -q "missing or wrong API key" "$0"' "$(cat "$run/stdout")"

PI_MODE=partial run_ask_strata "$run/data.txt" "q"
check "a pi that fails after part of an answer: exits 1, the result holds the reason and none of the partial answer" \
  bash -c 'test "$(cat "$1/status")" = 1 && grep -q "^ask-strata: pi exited" "$0" && grep -q died "$0" && ! grep -q PARTIAL "$0"' "$(cat "$run/stdout")" "$run"

PI_MODE=quote_err run_ask_strata "$run/data.txt" "q"
check "a pi whose stderr quotes the file: the result holds it as is, under the reason line" \
  bash -c 'test "$(sed -n 1p "$0")" = "ask-strata: pi exited with status 1" && grep -q "^stderr says: the canary is $1" "$0"' "$(cat "$run/stdout")" "$canary"
check "a pi whose stderr quotes the file: stdout is the path alone" \
  bash -c 'test "$(wc -l <"$0/stdout" | tr -d " ")" = 1 && ! grep -q "$1" "$0/stdout"' "$run" "$canary"

# a question starting with -: pi gets it as a message, after --
PI_MODE=answer run_ask_strata "$run/data.txt" "--provider=anthropic"
check "a question starting with '-': reaches pi as the question after '--', exit 0" \
  test "$(cat "$run/status"):$(sed -n 1,8p "$run/pi.log" | tr '\n' ' ')" = \
    "0:-p --provider strata --model qwen4-35b-a3b-balanced -- --provider=anthropic @$run/data.txt "

# the caller's environment cannot change the provider or model
STRATA_PROVIDER=anthropic STRATA_MODEL=other PI_MODE=answer run_ask_strata "$run/data.txt" "q"
check "STRATA_PROVIDER and STRATA_MODEL set: pi's arguments are unchanged" \
  test "$(sed -n 1,8p "$run/pi.log" | tr '\n' ' ')" = "-p --provider strata --model qwen4-35b-a3b-balanced -- q @$run/data.txt "

# a - past the first character is just text
PI_MODE=answer run_ask_strata "$run/data.txt" "is x-ray -v a flag?"
check "a question with a '-' inside: reaches pi unchanged, exit 0" \
  test "$(cat "$run/status"):$(sed -n 7p "$run/pi.log")" = "0:is x-ray -v a flag?"

PI_PATH=/nonexistent PI_MODE=answer run_ask_strata "$run/data.txt" "q"
check "no pi on the PATH: exits 1" test "$(cat "$run/status")" = 1
check "no pi on the PATH: the result file says so" grep -q "pi is not on the PATH" "$(cat "$run/stdout")"

PI_MODE=answer run_ask_strata "$run/nosuchfile" "q"
check "an unreadable file: exits 1, reason in the result file" \
  bash -c 'test "$(cat "$0/status")" = 1 && grep -q "not a readable file" "$(cat "$0/stdout")"' "$run"

in_scratch "$repo/bin/ask-strata" --help </dev/null >"$run/help" 2>&1
check "--help names the arguments, the result file and the exit statuses" \
  bash -c 'grep -q "PATH  *a file" "$0" && grep -q "QUESTION" "$0" && grep -q "answer.txt" "$0" &&
    grep -q "^  0  pi answered" "$0" && grep -q "^  1  no answer" "$0" && grep -q "^  2  usage" "$0"' "$run/help"
# the provider and model are read from the assignments in ask-strata, not copied here
provider=$(sed -n 's/^provider=//p' "$repo/bin/ask-strata")
model=$(sed -n 's/^model=//p' "$repo/bin/ask-strata")
# `ask-strata` and the `strata.XXXXXX` path contain the provider's name, so
# they are stripped before the match.
help_omits_provider_model_and_version() {
  ! sed -e "s/ask-strata//g; s/strata\.XXXXXX//g" "$run/help" | grep -Fiq -e "$provider" -e "$model" &&
    ! grep -Eq "[0-9]+\.[0-9]+\.[0-9]+" "$run/help"
}
check "--help names no provider, model or pi version" help_omits_provider_model_and_version
check "--help lists the signal exit statuses and the environment it reads" \
  bash -c 'grep -q "^ *129, 130, 143  ended by" "$0" && grep -q "^Environment: CLAUDE_CODE_SESSION_ID" "$0"' "$run/help"
in_scratch "$repo/bin/ask-strata" onlyone </dev/null >/dev/null 2>&1
check "one argument: exits 2" test $? = 2

# the skill runs ask-strata and names no command `strata`
check "the skill names ask-strata" grep -q 'ask-strata PATH' "$repo/skills/strata/SKILL.md"
check "the skill names no strata command" bash -c '! grep -Eq "(^|[^-a-z])strata (PATH|--help)" "$0"' "$repo/skills/strata/SKILL.md"

# the subagent count of session $session_id, in each gather
count() { # $1.. a gather command
  in_scratch "$@" </dev/null 2>/dev/null | jq -r --arg s "$session_id" 'select(.session_id == $s) | .subagents'
}
counts_are() { # $1 expected count, from each gather
  [[ $(count "$repo/bin/crustasium-sessions") == "$1" && $(count "$BINARY" sessions) == "$1" ]]
}
markers() { ls "$run/state/crustasium/$session_id.agents" 2>/dev/null | wc -l | tr -d ' '; }
# waits up to ten seconds for file $1
appears() { local i; for i in $(seq 100); do [[ -e $1 ]] && return 0; sleep 0.1; done; return 1; }
# stops the stub session, so the next run starts from none
reset() {
  kill "$(cat "$run/claude.pid")" 2>/dev/null
  rm -rf "$run/state/crustasium/$session_id"* "$run"/pi.log.*
}

KEEP=1 PI_MODE=wait run_ask_strata "$run/data.txt" "q" &
appears "$run/pi.log.started" || echo "the stub pi never started" >&2
check "while pi runs: both gathers count one subagent" counts_are 1
touch "$run/pi.log.go"
appears "$run/status" || echo "ask-strata never ended" >&2
check "after it ends: the run exited 0 with its answer" test "$(cat "$run/status"):$(result)" = "0:done"
check "after it ends: both gathers count none" counts_are 0
check "after it ends: no marker file remains" test "$(markers)" = 0
reset

# the pid of the ask-strata that runs pi $1: pi's parent
ask_strata_of() { ps -o ppid= -p "$1" | tr -d ' '; }
# whether, once ask-strata ended on signal $2, pi $1 is stopped, no subagent is
# counted, no marker remains and the result file says which signal
ended_cleanly() { # $1 pi's pid, $2 the signal
  sleep 0.3
  ! kill -0 "$1" 2>/dev/null && counts_are 0 && [[ $(markers) == 0 ]] &&
    grep -q "^ask-strata: killed by $2" "$(cat "$run/stdout")"
}
# $1 the signal sent to ask-strata while its stub pi hangs
killed_with() {
  KEEP=1 PI_MODE=hang run_ask_strata "$run/data.txt" "q" &
  appears "$run/pi.log.pid" || { echo "the stub pi never started" >&2; return 1; }
  counts_are 1 || { echo "no subagent counted while it ran" >&2; return 1; }
  local pi_pid
  pi_pid=$(cat "$run/pi.log.pid")
  kill -"$1" "$(ask_strata_of "$pi_pid")"
  appears "$run/status" || { echo "ask-strata outlived the signal" >&2; return 1; }
  ended_cleanly "$pi_pid" "$1"
}
for sig in TERM HUP; do
  check "killed with $sig: pi is stopped, the count is none, the marker is gone and the result says why" killed_with "$sig"
  reset
done

# no CLAUDE_CODE_SESSION_ID: it runs and answers, and raises no marker
NO_SESSION_ID=1 PI_MODE=answer run_ask_strata "$run/data.txt" "q"
check "no CLAUDE_CODE_SESSION_ID: it runs and answers, with no marker" \
  test "$(cat "$run/status"):$(result):$(markers)" = "0:the answer:0"
reset

# kill -9 cannot be trapped, and leaves pi running: the marker stays, holding
# pi's pid, so both gathers count it until pi ends and then drop it
killed_hard() {
  KEEP=1 PI_MODE=hang run_ask_strata "$run/data.txt" "q" &
  appears "$run/pi.log.pid" || { echo "the stub pi never started" >&2; return 1; }
  counts_are 1 || { echo "no subagent counted while it ran" >&2; return 1; }
  local pi_pid
  pi_pid=$(cat "$run/pi.log.pid")
  kill -KILL "$(ask_strata_of "$pi_pid")"
  sleep 0.3
  counts_are 1 || { echo "the run went uncounted while pi still ran" >&2; return 1; }
  kill "$pi_pid"
  sleep 0.3
  counts_are 0 && [[ $(markers) == 0 ]]
}
check "killed with KILL: both gathers count one while pi runs, then none, and drop the marker" killed_hard
reset
exit $fail
