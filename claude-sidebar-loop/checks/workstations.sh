#!/usr/bin/env bash
# Check that two workstations' relays to one host, and the host's own frame,
# each keep to their own client there: a gather lists the session on show in the
# relay of the workstation it runs on, and a jump from a workstation moves only
# that workstation's relay client, not another workstation's or the host's own.
#   workstations.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Three throwaway tmux servers: -L chkwsh stands for the host, holding three
# clients on ptys with the term a client inside tmux has (tmux-256color), the
# host's own frame's first, then the relays of workstations `chkws` and `other`;
# -L chkwsw is the usual tmux of `chkws`, its window tagged @ssh_tmux, and -L
# chkwsf its frame, whose right pane shows that window. A stub ssh runs the
# command line on the host with a tmux that reaches -L chkwsh. Changes nothing
# outside its temporary directory; kills only its own servers.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in h w f; do claim_server chkws$s; done
scratch chkwsw
cleanup() {
  for s in h w f; do tmux_on chkws$s kill-server 2>/dev/null; done
  kill $live $(jobs -p) 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
h() { tmux_on chkwsh "$@"; }
w() { tmux_on chkwsw "$@"; }
f() { tmux_on chkwsf "$@"; }

# the host: its tmux is the one on its PATH, and its HOME and state its own
mkdir -p "$run/host/bin" "$run/host/state/claude-sessions"
cat >"$run/host/bin/tmux" <<STUB
#!/bin/sh
exec "$real_tmux" -L chkwsh "\$@"
STUB
ln -s "$repo/bin/claude-sessions" "$run/host/bin/claude-sessions"
ln -s "$SIDEBAR" "$run/host/bin/claude-sidebar"
chmod +x "$run/host/bin/tmux"
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for last; do :; done
exec env -u TMUX -u TMUX_PANE HOME=$run/host XDG_STATE_HOME=$run/host/state \
  PATH=$run/host/bin:/usr/bin:/bin sh -c "\$last"
STUB
chmod +x "$run/bin/ssh"
printf '[[host]]\nname = "hostx"\nssh = "hostx"\n' >"$run/hosts.toml"
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml

# the host's sessions: `own` for its own frame, `one` and `two` each with a
# Claude session, recorded as the hooks do
h new-session -d -s own -x 120 -y 40 'sleep 3600'
pane_one=$(h new-session -d -P -F '#{pane_id}' -s one -x 120 -y 40 'sleep 3600')
pane_two=$(h new-session -d -P -F '#{pane_id}' -s two -x 120 -y 40 'sleep 3600')
h set -g status off
host_state() { # $1 id, $2 pane, $3 cwd
  printf '{"session_id":"%s","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d}\n' \
    "$1" "$live" "$3" "$2" "$(date +%s)" >"$run/host/state/claude-sessions/$1.json"
}
host_state aaaaaaaa-0000-4000-8000-000000000001 "$pane_one" /r/one
host_state bbbbbbbb-0000-4000-8000-000000000002 "$pane_two" /r/two

# a client of the host's session $1, on a pty, with the term of one inside tmux
host_client() { # $1 session
  sleep 3600 | script -qfc "env -u TMUX TERM=tmux-256color '$real_tmux' -L chkwsh attach -t $1" /dev/null >/dev/null &
  for _ in $(seq 100); do
    [[ -n $(h list-clients -t "$1" -F x) ]] && return
    sleep 0.05
  done
}
# the host's own frame first, then workstation chkws's relay and other's
host_client own
frame_client=$(h list-clients -t own -F '#{client_name}')
host_client one
relay_chkws=$(h list-clients -t one -F '#{client_name}')
host_client two
relay_other=$(h list-clients -t two -F '#{client_name}')
h set -g @relay_client_chkws "$(h list-clients -t one -F '#{client_pid}')"
h set -g @relay_client_other "$(h list-clients -t two -F '#{client_pid}')"
session_of() { h list-clients -F '#{client_name} #{session_name}' | awk -v c="$1" '$1 == c {print $2}'; }

# the workstation's usual tmux: the relay window, and the frame showing it
w new-session -d -s work -x 120 -y 40 'sleep 3600'
w set -g status off
relay_window=$(w new-window -P -F '#{window_id}' -t work: 'sleep 3600')
w set -w -t "$relay_window" @ssh_tmux hostx
f new-session -d -s frame -x 120 -y 40 "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkwsw attach -t work"
f set -p @frame_main 1
f set -g status off
frame_env=$(f display -p '#{socket_path}'),0,0

# the repo of the entry on show in a gather run by workstation $1
shown_repo() { # $1 workstation
  for _ in $(seq 20); do [[ -n $(w list-clients -F x) ]] && break; sleep 0.1; done
  in_scratch env TMUX="$frame_env" CLAUDE_SIDEBAR_WORKSTATION="$1" "$BINARY" rows >"$run/rows.out" 2>/dev/null
  perl -0ne '@f = split /\t/, $_, -1; print "$f[6]\n" if $f[5] eq "1"' "$run/rows.out" | head -1
}
check "chkws's gather shows the session its relay client is on (not the frame's)" test "$(shown_repo chkws)" = /r/one
check "other's gather shows the session its own relay client is on" test "$(shown_repo other)" = /r/two

# a jump from workstation $1 to pane $2 of the host, which moves the host's
# client in the background: waits for client $4 to be on session $3
jump_from() { # $1 workstation, $2 pane, $3 the session it is in, $4 the client
  in_scratch env -u TMUX CLAUDE_SIDEBAR_WORKSTATION="$1" "$SIDEBAR" jump hostx "$2" relay '' >/dev/null 2>&1
  for _ in $(seq 40); do [[ $(session_of "$4") == "$3" ]] && return 0; sleep 0.1; done
  return 1
}
frame_before=$(session_of "$frame_client")
check "a jump from chkws to two's pane moves chkws's relay client" jump_from chkws "$pane_two" two "$relay_chkws"
check "and leaves the host's own frame where it was" test "$(session_of "$frame_client")" = "$frame_before"
check "and leaves other's relay client where it was" test "$(session_of "$relay_other")" = two
check "a jump from other to one's pane moves other's relay client" jump_from other "$pane_one" one "$relay_other"
check "and leaves chkws's relay client and the host's own frame" \
  test "$(session_of "$relay_chkws"):$(session_of "$frame_client")" = "two:$frame_before"

# chkws's relay goes, and another client attaches: the recorded pid names
# nothing now, so a jump from chkws leaves the newcomer where it was. (A pty
# name is not reused on demand, so the newcomer is not on the relay's old pty;
# that the record is a pid, which no stranger shares, is what stands for it)
h detach-client -t "$relay_chkws"
for _ in $(seq 40); do [[ -z $(session_of "$relay_chkws") ]] && break; sleep 0.1; done
host_client own
stranger=$(h list-clients -t own -F '#{client_name}' | grep -vx "$frame_client")
in_scratch env -u TMUX CLAUDE_SIDEBAR_WORKSTATION=chkws "$SIDEBAR" jump hostx "$pane_two" relay '' >/dev/null 2>&1
sleep 2
check "with chkws's relay gone, a jump from chkws moves no other client" test "$(session_of "$stranger")" = own
exit "$fail"
