#!/usr/bin/env bash
# Check that two workstations' relays to one host, and the host's own frame,
# each keep to their own client there: `ssh-tmux` records each relay's client
# on the host, a gather lists the session on show in the relay of the
# workstation it runs on, a jump from a workstation moves only that
# workstation's relay client and only its frame's right pane, and so does
# tmux-mirror's drag lookup. The workstation's name is the same under every
# locale, in `ssh-tmux`, `claude-sidebar` and the loop's gather. A relay that
# has gone leaves nothing another client can be taken for.
#   workstations.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Three throwaway tmux servers: -L chkwsh stands for the host, holding three
# clients on ptys with the term a client inside tmux has (tmux-256color), the
# host's own frame's first, then the relays `ssh-tmux` opens for workstation
# `chkws` (CLAUDE_SIDEBAR_WORKSTATION) and for the one `uname -n` names; -L
# chkwsw is the usual tmux of both, its window tagged @ssh_tmux, and -L chkwsf
# its frame, whose right pane shows that window. A stub ssh runs the command
# line on the host with a tmux that reaches -L chkwsh, or, while $run/dry
# exists, only logs it to $run/ssh.log. Changes nothing outside its temporary
# directory; kills only its own servers.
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
printf '%s\\n' "\$last" >>"$run/ssh.log"
[ -e "$run/dry" ] && exit 0
exec env -u TMUX -u TMUX_PANE HOME=$run/host XDG_STATE_HOME=$run/host/state \\
  PATH=$run/host/bin:/usr/bin:/bin sh -c "\$last"
STUB
chmod +x "$run/bin/ssh"
printf '[[host]]\nname = "hostx"\nssh = "hostx"\n' >"$run/hosts.toml"
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml

# the option `uname -n` names, worked out here and not by the scripts
default_name=$(uname -n | cut -d. -f1)
default_tag=@relay_client_$(printf %s "$default_name" | LC_ALL=C tr -c 'A-Za-z0-9_' _)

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
  sleep 0.5
}
# `ssh-tmux hostx` as workstation $1, `default` for the one `uname -n` names, on
# a pty with the term of a client inside tmux
relay_from() { # $1 workstation, $2 the option it records
  local as="CLAUDE_SIDEBAR_WORKSTATION=$1"
  [[ $1 != default ]] || as=-uCLAUDE_SIDEBAR_WORKSTATION
  sleep 3600 | script -qfc "env -u TMUX -u TMUX_PANE $as TERM=tmux-256color PATH=$run/bin:$PATH HOME=$run/home '$repo/bin/ssh-tmux' hostx" /dev/null >/dev/null &
  for _ in $(seq 100); do [[ -n $(h show -gqv "$2") ]] && return; sleep 0.1; done
}
# the host's client the option $1 records, by its pid
client_of() { # $1 option
  h list-clients -f "#{==:#{client_pid},$(h show -gqv "$1")}" -F '#{client_name}'
}
session_of() { h list-clients -F '#{client_name} #{session_name}' | awk -v c="$1" '$1 == c {print $2}'; }

# the host's own frame first, then the relays, each `ssh-tmux` recording its own
host_client own
frame_client=$(h list-clients -t own -F '#{client_name}')
relay_from chkws @relay_client_chkws
relay_from default "$default_tag"
relay_chkws=$(client_of @relay_client_chkws)
relay_other=$(client_of "$default_tag")
check "ssh-tmux recorded a client for chkws" test -n "$relay_chkws"
check "ssh-tmux recorded a client under the name uname -n gives" test -n "$relay_other"
check "and they are two clients, neither the host's own frame" \
  test "$relay_chkws" != "$relay_other" -a "$relay_chkws" != "$frame_client" -a "$relay_other" != "$frame_client"
h switch-client -c "$relay_chkws" -t one
h switch-client -c "$relay_other" -t two

# the workstation's usual tmux: the relay window, and the frame showing it
w new-session -d -s work -x 120 -y 40 'sleep 3600'
w set -g status off
first_window=$(w display -p -t work: '#{window_id}')
relay_window=$(w new-window -d -P -F '#{window_id}' -t work: 'sleep 3600')
w set -w -t "$relay_window" @ssh_tmux hostx
f new-session -d -s frame -x 120 -y 40 "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkwsw attach -t work"
f set -p @frame_main 1
f set -g status off
frame_env=$(f display -p '#{socket_path}'),0,0
for _ in $(seq 50); do [[ -n $(w list-clients -F x) ]] && break; sleep 0.1; done
frame_shows() { w list-clients -F '#{window_id}'; }

# a command as workstation $1 (`default`: the one `uname -n` names), in the frame
as_frame() { # $1 workstation, then the command
  local as=CLAUDE_SIDEBAR_WORKSTATION=$1
  [[ $1 != default ]] || as=-uCLAUDE_SIDEBAR_WORKSTATION
  shift
  in_scratch env "$as" TMUX="$frame_env" "$@"
}

# the repo of the entry on show in a gather run by workstation $1
shown_repo() { # $1 workstation
  as_frame "$1" "$BINARY" rows >"$run/rows.out" 2>/dev/null
  perl -0ne '@f = split /\t/, $_, -1; print "$f[6]\n" if $f[5] eq "1"' "$run/rows.out" | head -1
}
w select-window -t "$relay_window"
check "chkws's gather shows the session its relay client is on (not the frame's)" test "$(shown_repo chkws)" = /r/one
check "the gather of the workstation uname -n names shows its own relay client's" test "$(shown_repo default)" = /r/two

# a jump from workstation $1 to pane $2 of the host, from inside the frame, which
# moves the frame's right pane to the relay window at once and the host's
# client in the background: waits for client $4 to be on session $3
jump_from() { # $1 workstation, $2 pane, $3 the session it is in, $4 the client
  as_frame "$1" "$SIDEBAR" jump hostx "$2" relay '' >/dev/null 2>&1
  for _ in $(seq 40); do [[ $(session_of "$4") == "$3" ]] && return 0; sleep 0.1; done
  return 1
}
w select-window -t "$first_window"
frame_before=$(session_of "$frame_client")
check "a jump from chkws to two's pane moves chkws's relay client" jump_from chkws "$pane_two" two "$relay_chkws"
check "and the frame's right pane now shows the relay window" test "$(frame_shows)" = "$relay_window"
check "and leaves the host's own frame where it was" test "$(session_of "$frame_client")" = "$frame_before"
check "and leaves the other relay client where it was" test "$(session_of "$relay_other")" = two
w select-window -t "$first_window"
check "a jump from the other workstation to one's pane moves its relay client" jump_from default "$pane_one" one "$relay_other"
check "and the frame's right pane now shows the relay window" test "$(frame_shows)" = "$relay_window"
check "and leaves chkws's relay client and the host's own frame" \
  test "$(session_of "$relay_chkws"):$(session_of "$frame_client")" = "two:$frame_before"

# tmux-mirror's drag lookup, run as the workstation `uname -n` names (whose relay
# is on `one` now), takes the drag source of its own relay client's window, and
# leaves chkws's relay's window (`two`) its own
h set -w -t one: @drag_src %mine
h set -w -t two: @drag_src %chk
as_frame default "$repo/bin/tmux-mirror" drop %0 0 >/dev/null 2>&1
check "tmux-mirror takes the drag source from the relay's window" test -z "$(h display -p -t one: '#{@drag_src}')"
check "and leaves the other relay's window its own" test "$(h display -p -t two: '#{@drag_src}')" = %chk

# the name is the same in every locale, however it is spelt: the tag each of
# ssh-tmux, the jump and the gather names for `café` is caf__, as the loop's
# unit test says it is. The stub ssh only logs
touch "$run/dry"
tag_logged() { # $1 locale, then the command
  local loc=$1
  shift
  : >"$run/ssh.log"
  LC_ALL=$loc "$@" >/dev/null 2>&1 </dev/null
  sleep 0.5
  grep -q '@relay_client_caf__[ )]' "$run/ssh.log"
}
for loc in C C.UTF-8; do
  check "ssh-tmux names café's relay option caf__ ($loc)" tag_logged $loc \
    in_scratch env -u TMUX -u TMUX_PANE CLAUDE_SIDEBAR_WORKSTATION=café "$repo/bin/ssh-tmux" hostx
  check "a jump names it caf__ ($loc)" tag_logged $loc \
    as_frame café "$SIDEBAR" jump hostx %1 relay ''
  check "the gather names it caf__ ($loc)" tag_logged $loc as_frame café "$BINARY" rows
done
rm "$run/dry"

# chkws's relay goes, and another client attaches: the recorded pid names
# nothing now, so a jump from chkws leaves the newcomer where it was. (A pty
# name is not reused on demand, so the newcomer is not on the relay's old pty;
# that the record is a pid, which no stranger shares, is what stands for it)
h detach-client -t "$relay_chkws"
for _ in $(seq 40); do [[ -z $(session_of "$relay_chkws") ]] && break; sleep 0.1; done
host_client own
stranger=$(h list-clients -t own -F '#{client_name}' | grep -vx "$frame_client")
as_frame chkws "$SIDEBAR" jump hostx "$pane_two" relay '' >/dev/null 2>&1
sleep 2
check "with chkws's relay gone, a jump from chkws moves no other client" test "$(session_of "$stranger")" = own
exit "$fail"
