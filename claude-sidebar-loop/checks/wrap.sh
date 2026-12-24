#!/usr/bin/env bash
# Check the picker's `:wrap`: on an idle session, local or on a host, shown and
# sent the cleanup skill's slash command and Enter; on a stale session (whose
# pane the stale file gives, or which it resolves through the host's
# claude-sidebar attach) the same; on a working or waiting session shown and
# sent nothing, with a message; on a repo or an unreachable host shown
# nothing, sent nothing, and a message. The picker's fzf is a stub that answers
# `:wrap` and the item whose line holds WRAP_CHOOSE, and its tmux logs what it
# is given and leaves `run-shell` (the jump) unrun, so what is shown is read
# from the log; the keys sent are read from the panes, which run
# `read line; echo GOT:$line`.
#   wrap.sh      (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Two throwaway tmux servers, -L chkwrapw (the usual tmux) and -L chkwraph
# (remote-1's, reached by a stub ssh that gives remote-1 its own HOME and PATH, and
# fails for `down`). Takes about 15 seconds. Changes nothing outside its
# temporary directory; kills only its own servers and sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
claim_server chkwrapw
claim_server chkwraph
scratch chkwrapw
trap 'tmux_on chkwrapw kill-server 2>/dev/null; tmux_on chkwraph kill-server 2>/dev/null; kill $live 2>/dev/null; rm -rf "$run"' EXIT
w() { tmux_on chkwrapw "$@"; }
h() { tmux_on chkwraph "$@"; }

mkdir -p "$run/host/.local/bin" "$run/host/state/claude-sessions" "$run/home/proj" "$run/host/work/gamma"
git -C "$run/home/proj" init -q
git -C "$run/host/work/gamma" init -q
w -f /dev/null new-session -d -s work -x 100 -y 30 'sleep 3600'
h -f /dev/null new-session -d -s host -x 100 -y 30 'sleep 3600'
# a pane that reads one line, as a Claude prompt takes one, and shows it
reader='sh -c "read line; echo GOT:\$line; sleep 3600"'
local_idle=$(w new-window -d -P -F '#{pane_id}' -t work: "$reader")
local_work=$(w new-window -d -P -F '#{pane_id}' -t work: "$reader")
local_wait=$(w new-window -d -P -F '#{pane_id}' -t work: "$reader")
local_unk=$(w new-window -d -P -F '#{pane_id}' -t work: "$reader")
host_idle=$(h new-window -d -P -F '#{pane_id}' -t host: "$reader")
host_work=$(h new-window -d -P -F '#{pane_id}' -t host: "$reader")
host_stale=$(h new-window -d -P -F '#{pane_id}' -t host: "$reader")
host_attach=$(h new-window -d -P -F '#{pane_id}' -t host: "$reader")
session() { # $1 state dir, $2 id, $3 pane, $4 state, $5 cwd
  printf '{"session_id":"%s","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"%s","since":%d}\n' \
    "$2" "$live" "$5" "$3" "$4" "$(date +%s)" >"$1/$2.json"
}
here=$run/state/claude-sessions
there=$run/host/state/claude-sessions
mkdir -p "$here"
session "$here" s-local-idle "$local_idle" idle "$run/home/proj"
session "$here" s-local-work "$local_work" working "$run/home/proj"
session "$here" s-local-wait "$local_wait" waiting "$run/home/proj"
session "$here" s-local-unk "$local_unk" idle "$run/home/proj"
session "$there" s-host-idle "$host_idle" idle "$run/host/work/gamma"
session "$there" s-host-work "$host_work" working "$run/host/work/gamma"
session "$there" s-stale "$host_stale" idle "$run/host/work/gamma"
session "$there" s-attach "$host_attach" idle "$run/host/work/gamma"

# the stub ssh: remote-1 runs as its own HOME and PATH, whose tmux is its server's
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
for arg; do case \$arg in down) exit 255 ;; esac; done
exec env -u TMUX -u TMUX_PANE HOME=$run/host XDG_STATE_HOME=$run/host/state \
  PATH=$run/host/.local/bin:$run/bin:/usr/bin:/bin sh -c "\$last"
STUB
cat >"$run/host/.local/bin/tmux" <<STUB
#!/bin/sh
echo "\$*" >>"$run/host-tmux.log"
exec "$real_tmux" -L chkwraph "\$@"
STUB
cat >"$run/bin/fzf" <<STUB
#!/bin/sh
cat >"$run/items"
echo ':wrap'
item=\$(grep -F -- "\$WRAP_CHOOSE" "$run/items" | head -1)
# WRAP_NOSTATE drops the state field, as a row would that had none
if [ -n "\$WRAP_NOSTATE" ]; then item=\$(echo "\$item" | cut -d\$(printf '\037') -f1-7); fi
echo "\$item"
exit 0
STUB
mv "$run/bin/tmux" "$run/bin/tmux.real"
cat >"$run/bin/tmux" <<STUB
#!/bin/sh
echo "\$*" >>"$run/tmux.log"
[ "\$1" = run-shell ] && exit 0
exec "$run/bin/tmux.real" "\$@"
STUB
chmod +x "$run/bin/ssh" "$run/bin/fzf" "$run/bin/tmux" "$run/host/.local/bin/tmux"
ln -s "$repo/bin/claude-sessions" "$run/host/.local/bin/claude-sessions"
ln -s "$SIDEBAR" "$run/host/.local/bin/claude-sidebar"
printf '[[host]]\nname = "remote-1"\nssh = "remote-1"\n\n[[host]]\nname = "down"\nssh = "down"\n' >"$run/hosts.toml"
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml
mkdir -p "$run/claude-sidebar"
# the loop's stale file: host, relay, pane, id, repo, name, heading, colour,
# age, unseen. The first has its pane, the second none
printf 'remote-1\tremote-1\t%s\ts-stale\t~/work/gamma\tstale-one\tremote-1\t36\t30h\t\nremote-1\tremote-1\t\ts-attach\t~/work/gamma\tattach-one\tremote-1\t36\t29h\t\n' \
  "$host_stale" >"$run/claude-sidebar/stale"
in_scratch "$BINARY" rows >"$run/claude-sidebar/rows.new" && mv "$run/claude-sidebar/rows.new" "$run/claude-sidebar/rows.0"

not() { ! "$@"; }
wait_for() { # $1 what, $2 seconds, then a command
  local what=$1 secs=$2 t0=$EPOCHREALTIME
  shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.1
  done
}
# whether pane $2 of server $1 (w or h) read /wrap and Enter, or read nothing
got() { "$1" capture-pane -p -t "$2" | grep -qx 'GOT:/wrap'; }
untouched() { ! "$1" capture-pane -p -t "$2" | grep -q GOT; }
# run the picker choosing the item whose line holds $1
wrap_on() { : >"$run/tmux.log"; : >"$run/host-tmux.log"; WRAP_CHOOSE=$1 in_scratch "$SIDEBAR" picker >"$run/picker.out" 2>&1; }
logged() { grep -qE -- "$1" "$run/tmux.log"; }
sent_nothing() { ! logged 'send-keys' && ! grep -q send-keys "$run/host-tmux.log"; }
shown_nothing() { ! logged 'run-shell'; }
said() { logged "display-message .*$1"; }

check "--help names :wrap under the picker" grep -q ':wrap' <("$SIDEBAR" --help)

wrap_on $'\x1fs-local-idle\x1f'
wait_for "the idle local session's prompt to read /wrap" 5 got w "$local_idle"
check "an idle local session is sent /wrap and Enter" got w "$local_idle"
check "and shown, as a choice would show it" logged "run-shell .*jump '' $local_idle '' s-local-idle"

wrap_on $'\x1fs-host-idle\x1f'
wait_for "the idle remote-1 session's prompt to read /wrap" 5 got h "$host_idle"
check "an idle session on remote-1 is sent /wrap and Enter, by that host's tmux" got h "$host_idle"
check "and shown through its relay" logged "run-shell .*jump remote-1 $host_idle remote-1 s-host-idle"

wrap_on $'\x1fs-stale\x1f'
wait_for "the stale session's prompt to read /wrap" 5 got h "$host_stale"
check "a stale session is sent /wrap and Enter" got h "$host_stale"
check "and shown" logged "run-shell .*jump remote-1 $host_stale remote-1 s-stale"

wrap_on $'\x1fs-attach\x1f'
wait_for "the stale session found by attach to read /wrap" 5 got h "$host_attach"
check "a stale session with no pane in the file is sent /wrap in the pane attach finds" got h "$host_attach"

for each in "s-local-work:$local_work:w:working" "s-local-wait:$local_wait:w:waiting" "s-host-work:$host_work:h:working"; do
  IFS=: read -r id pane srv word <<<"$each"
  wrap_on $'\x1f'"$id"$'\x1f'
  sleep 0.5
  check "a $word session ($id) is sent nothing" sent_nothing
  check "and its pane shows nothing typed" untouched "$srv" "$pane"
  check "and shown" logged "run-shell .*jump .*$id"
  check "and a message says it is $word" said "$word"
done

# an item whose state is not known is treated as not idle
WRAP_NOSTATE=1 wrap_on $'\x1fs-local-unk\x1f'
sleep 0.5
check "a session whose state is unknown is sent nothing" sent_nothing
check "and its pane shows nothing typed" untouched w "$local_unk"
check "and a message says the state is unknown" said 'unknown'

wrap_on 'repo     ~/work/gamma'
check "a repo item is sent nothing" sent_nothing
check "and opens nothing" shown_nothing
check "and a message says it is not a session" said 'not a session'
wrap_on 'unreachable'
check "an unreachable host is sent nothing" sent_nothing
check "and opens nothing" shown_nothing
check "and a message says it is unreachable" said 'unreachable'
exit $fail
