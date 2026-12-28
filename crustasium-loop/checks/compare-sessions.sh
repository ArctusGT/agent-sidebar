#!/usr/bin/env bash
# Run crustasium-sessions and `crustasium-loop sessions` over identical
# copies of one state directory and Claude Code's session records, and report
# whether their output and the files they leave behind are byte for byte the
# same.
#   compare-sessions.sh        (BINARY chooses the crustasium-loop, as in lib.sh)
# The reference is the repo's crustasium-sessions. The state holds: a session with
# no record (dead), one whose record's pid is dead, a spare (record spare:
# true, live pid), a background job whose state file holds a dead daemon pid
# but whose record's pid is live, a tagged pane naming the job, an interactive
# client recorded in that pane (left out: the pane shows another session), a
# pane tagged with no live session, an untagged Claude pane titled with a
# session's name, a desktop app session, context percentages written 1e2,
# 42.50 and 0.1e1, a state file with an unknown field, and a non-JSON state
# file, and a session whose live pid has two Bash tool shells under it
# (`shells`). Two cases rank the panes showing one session: a job shown in
# two after /clear (%fx4, tagged with its old id and titled with its name,
# then %fx5, tagged with it), which takes the tagged %fx5; and a session
# recorded in %fx7 that %fx6, listed before it, is tagged with, which keeps
# its recorded %fx7. Its panes are in an active window or not (`active`).
# A session that has moved since it started, fx-moved: its record's cwd is one
# repo ($work/started), its state file's another ($work/moved). Both gathers
# must give `repo` of the record's cwd where there are records, and of the
# state's cwd where there are none (checked against the fixture, not only
# against each other); `cwd` stays the state's. With no records a session is
# live by its state file's pid, and with them by its record's.
# Panes whose foreground process is `sudo` (a stub `ps` gives each one's
# argument list): one running claude as another account with its directory,
# one with `-u` and no directory, one with no glyph in its title, one running
# `sleep`, one in a directory with a space, and two running `tail -f` and
# `cat` on a path ending in claude, one `tail -f exec claude`, and one with no
# command at all. Both gathers list the one with a directory,
# the `-u` one and the one with a space, as `claude-agent` sessions, and not
# the others.
# Every state file is one crustasium-state wrote, with a main-agent and a
# subagent wait standing. Runs every case twice: with the records, and with no
# records (pids from the state files: live, dead, none). The panes are a file
# read through a stub tmux first on PATH, so they cannot change between runs.
# Works in a temporary directory under ${TMPDIR:-/tmp}, which it removes;
# changes nothing else, and kills only
# the `sleep` it starts for a live pid and the process group it starts for
# the one with shells.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
reference=$repo/bin/crustasium-sessions binary=$BINARY
work=$(mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX")
src_state=$work/src-state src_records=$work/src-records panes_file=$work/src-panes
mkdir -p "$src_state" "$src_records"
: >"$panes_file"
trap 'kill $live 2>/dev/null; kill -- -$shells_pid 2>/dev/null; rm -rf "$work"' EXIT
sleep 600 & live=$!
true & dead=$!; wait $dead
# a live pid with two children that look as Claude Code's Bash tool shells
# do, in a process group of its own so the trap takes them all
shell_cmd='bash -c "source /x/shell-snapshots/snapshot-bash-1.sh 2>/dev/null; sleep 600; :"'
set -m
bash -c "$shell_cmd & $shell_cmd & wait" & shells_pid=$!
set +m
shells_started() {
  (( $(ps -A -o ppid= -o args= | awk -v p="$shells_pid" '$1 == p && $3 == "-c" && $4 == "source"' | wc -l) == 2 ))
}
for _ in {1..50}; do
  shells_started && break
  sleep 0.1
done
shells_started || { echo "the fixture's two shells did not start" >&2; exit 1; }

mkdir -p "$work/bin" "$work/started/.git" "$work/moved/.git"
{ echo '#!/bin/sh'; echo "cat '$work/panes'"; } >"$work/bin/tmux"; chmod +x "$work/bin/tmux"
{ echo '#!/bin/sh'; echo "exec '$binary' sessions"; } >"$work/new"; chmod +x "$work/new"
# the sudo on each tty, from the file $work/sudo-args: `ps -t TTY` gives that
# one's argument list, and `ps -A` with a tty column the real processes and then
# a line for each; any other ps is the real one
cat >"$work/bin/ps" <<'STUB'
#!/bin/sh
fixtures=$(dirname "$0")/../sudo-args
case "$1 $*" in
  -t*) sed -n "s|^${2}	||p" "$fixtures" ;;
  *tty=*) /bin/ps "$@"; awk -F'\t' '{ print "1 " $1 " " $2 }' "$fixtures" ;;
  *) exec /bin/ps "$@" ;;
esac
STUB
chmod +x "$work/bin/ps"
launch='sudo --set-home --user=agent -- bash -c cd "$1" && shift && exec /usr/local/bin/claude "$@" bash'
{ printf 'ttyfx8\t%s /home/agent/platform-infra\n' "$launch"
  printf 'ttyfx9\t/usr/bin/sudo -u agent -- claude\n'
  printf 'ttyfxa\t%s /home/agent/x\n' "$launch"
  printf 'ttyfxb\tsudo --user=agent -- sleep 600\n'
  printf 'ttyfxc\t%s %s/x y\n' "$launch" "$work"
  printf 'ttyfxd\tsudo -u agent -- tail -f /var/log/claude\n'
  printf 'ttyfxe\tsudo -u agent -- cat /home/agent/claude\n'
  printf 'ttyfxf\tsudo -u agent -- tail -f exec claude\n'
  printf 'ttyfxg\tsudo -u agent -- \n'; } >"$work/sudo-args"

fixture_state() { # $1 dir, $2 sid, $3 pid ("" for none), $4 pane ("" for none), $5 used_pct literal, $6 entrypoint
  # the state file is the one crustasium-state writes (a main-agent and a
  # subagent wait standing, so `waits` and `turn` are in it), with the fields
  # that name this host's processes set to the fixture's
  local hook=$repo/bin/crustasium-state hook_input
  hook_input=$(jq -nc --arg s "$2" '{session_id: $s, cwd: "/x"}')
  XDG_STATE_HOME=$(dirname "$1") "$hook" start <<<"$hook_input"
  XDG_STATE_HOME=$(dirname "$1") "$hook" prompt <<<"$hook_input"
  XDG_STATE_HOME=$(dirname "$1") "$hook" wait <<<"$hook_input"
  XDG_STATE_HOME=$(dirname "$1") "$hook" wait <<<"$(jq -c '. + {agent_id: "a1"}' <<<"$hook_input")"
  jq -c --arg p "$3" --arg pane "$4" --arg e "${6:-cli}" \
    '. + {pid: (if $p == "" then null else ($p | tonumber) end),
      tmux_pane: (if $pane == "" then null else $pane end), entrypoint: $e, since: 1}' \
    "$1/$2.json" >"$1/$2.json.new" && mv "$1/$2.json.new" "$1/$2.json"
  printf '{"name":"ctx-%s","used_pct":%s}\n' "$2" "${5:-1}" >"$1/$2.context.json"
  mkdir -p "$1/$2.agents"; : >"$1/$2.agents/a1"; : >"$1/$2.agents/a2"
}
record() { # $1 dir, $2 sid, $3 pid, $4 kind, $5 name, $6 spare, $7 jobId
  jq -nc --arg s "$2" --argjson p "$3" --arg k "$4" --arg n "$5" --argjson sp "$6" --arg j "$7" \
    '{sessionId: $s, pid: $p, kind: $k, name: $n, spare: $sp, jobId: (if $j == "" then null else $j end)}' >"$1/$3.json"
}

build() { # $1 fixture root, $2 with|without records
  local root=$1 st=$1/state/crustasium rec=$1/.claude/sessions
  mkdir -p "$st" "$rec"
  cp -R "$src_state/." "$st/"
  fixture_state "$st" fx-dead-norecord "$live" ""
  fixture_state "$st" fx-dead-recordpid "$live" ""
  fixture_state "$st" fx-spare "$live" ""
  fixture_state "$st" fx-job "$dead" "%fx1" 1e2
  fixture_state "$st" fx-nopid "" ""
  fixture_state "$st" fx-dead-pid "$dead" ""
  fixture_state "$st" fx-client "$live" "%fx1" 42.50
  fixture_state "$st" fx-titled "$live" "%fx9" 0.1e1
  fixture_state "$st" fx-desktop "$live" "" 7 claude-desktop
  fixture_state "$st" fx-shells "$shells_pid" ""
  fixture_state "$st" fx-cleared "$live" ""
  fixture_state "$st" fx-recorded "$live" "%fx7"
  fixture_state "$st" fx-moved "$live" ""
  jq -c --arg c "$work/moved" '.cwd = $c' "$st/fx-moved.json" >"$st/fx-moved.json.new" && mv "$st/fx-moved.json.new" "$st/fx-moved.json"
  jq -c '. + {extra: [1, 2.50]}' "$st/fx-titled.json" >"$st/fx-titled.json.new" && mv "$st/fx-titled.json.new" "$st/fx-titled.json"
  echo 'not json' >"$st/zz-broken.json"
  if [[ $2 == with ]]; then
    cp -R "$src_records/." "$rec/"
    record "$rec" fx-dead-recordpid "$dead" interactive named false ""
    record "$rec" fx-spare "$live" bg "" true ""
    jq -nc --arg s fx-job --argjson p "$live" \
      '{sessionId: $s, pid: $p, kind: "bg", name: "jobfx", spare: null, jobId: "jobfx"}' >"$rec/fx-job-$live.json"
    for sid in fx-client fx-titled fx-desktop; do
      record "$rec" "$sid" "$live" interactive "" null ""
      mv "$rec/$live.json" "$rec/$sid-$live.json"
    done
    record "$rec" fx-shells "$shells_pid" interactive "" null ""
    record "$rec" fx-recorded "$live" interactive "" null ""
    mv "$rec/$live.json" "$rec/fx-recorded-$live.json"
    jq -nc --arg s fx-moved --argjson p "$live" --arg c "$work/started" \
      '{sessionId: $s, pid: $p, kind: "interactive", cwd: $c}' >"$rec/fx-moved-$live.json"
    jq -nc --arg s fx-cleared --argjson p "$live" \
      '{sessionId: $s, pid: $p, kind: "bg", name: null, spare: null, jobId: "clearfx"}' >"$rec/fx-cleared-$live.json"
  fi
}

status=0
for mode in with without; do
  cp "$panes_file" "$work/panes"
  printf '%%fx1\tfx-job\tclaude\t1\t1\t\tjobfx\n' >>"$work/panes"
  printf '%%fx2\tgone-session\tclaude\t\t0\t\t✳ nothing\n' >>"$work/panes"
  printf '%%fx3\t\tclaude\t\t1\t\t◐ ctx-fx-titled\n' >>"$work/panes"
  printf '%%fx4\tfx-cleared-old\tclaude\t\t0\t\t✳ ctx-fx-cleared\n' >>"$work/panes"
  printf '%%fx5\tfx-cleared\tclaude\t\t1\t\t✳ ctx-fx-cleared\n' >>"$work/panes"
  printf '%%fx6\tfx-recorded\tclaude\t\t1\t\t✳ ctx-fx-recorded\n' >>"$work/panes"
  printf '%%fx7\t\tclaude\t\t1\t\t✳ ctx-fx-recorded\n' >>"$work/panes"
  printf '%%fx8\t\tsudo\t\t0\t/dev/ttyfx8\t✳ agent one\n' >>"$work/panes"
  printf '%%fx9a\t\tsudo\t\t1\t/dev/ttyfx9\t◐ agent two\n' >>"$work/panes"
  printf '%%fxa\t\tsudo\t\t1\t/dev/ttyfxa\tno glyph\n' >>"$work/panes"
  printf '%%fxb\t\tsudo\t\t1\t/dev/ttyfxb\t✳ not claude\n' >>"$work/panes"
  printf '%%fxc\t\tsudo\t\t1\t/dev/ttyfxc\t◑ in my home\n' >>"$work/panes"
  printf '%%fxd\t\tsudo\t\t1\t/dev/ttyfxd\t✳ tailing\n' >>"$work/panes"
  printf '%%fxe\t\tsudo\t\t1\t/dev/ttyfxe\t✳ catting\n' >>"$work/panes"
  printf '%%fxf\t\tsudo\t\t1\t/dev/ttyfxf\t✳ exec claude\n' >>"$work/panes"
  printf '%%fxg\t\tsudo\t\t1\t/dev/ttyfxg\t✳ nothing run\n' >>"$work/panes"
  for which in old new; do
    build "$work/$mode-$which" "$mode"
    script=$reference; [[ $which == new ]] && script=$work/new
    HOME=$work/$mode-$which XDG_STATE_HOME=$work/$mode-$which/state PATH=$work/bin:$PATH \
      "$script" </dev/null >"$work/$mode-$which.out" 2>"$work/$mode-$which.err"
    (cd "$work/$mode-$which/state" && find . | sort) >"$work/$mode-$which.tree"
  done
  for part in out err tree; do
    if cmp -s "$work/$mode-old.$part" "$work/$mode-new.$part"; then
      echo "$mode records, $part: identical ($(wc -l <"$work/$mode-old.$part" | tr -d ' ') lines)"
    else
      echo "$mode records, $part: DIFFER"; diff "$work/$mode-old.$part" "$work/$mode-new.$part"; status=1
    fi
  done
  # the repo of each moved session, in both gathers, against the fixture
  want_moved=$work/started; [[ $mode == without ]] && want_moved=$work/moved
  for which in old new; do
    got=$(jq -r 'select(.session_id == "fx-moved") | .repo' "$work/$mode-$which.out")
    cwd=$(jq -r 'select(.session_id == "fx-moved") | .cwd' "$work/$mode-$which.out")
    if [[ $got == "$want_moved" && $cwd == "$work/moved" ]]; then
      echo "$mode records, $which: fx-moved repo $got, cwd $cwd: as wanted"
    else
      echo "$mode records, $which: fx-moved repo '$got' (want $want_moved), cwd '$cwd' (want $work/moved): WRONG"; status=1
    fi
  done
  echo "$mode records, fixture files left (crustasium-sessions):"
  grep 'fx-\|zz-' "$work/$mode-old.tree" | sed 's/^/  /'
  echo "$mode records, sessions printed (crustasium-sessions):"
  jq -r '"  \(.session_id) \(.tmux_pane) subagents=\(.subagents) shells=\(.shells) name=\(.name) used_pct=\(.context.used_pct) unseen=\(.unseen) active=\(.active)"' "$work/$mode-old.out"
done
exit $status
