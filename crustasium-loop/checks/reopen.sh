#!/usr/bin/env bash
# Check that a starting sidebar reopens the relays that were open before, as
# after a reboot: with relays to `login = false` hosts `remote-1` and `rpi-1`
# opened by hand and then every tmux server and master connection gone, the
# sidebar opens them again in their relay sessions, in the hosts file's order,
# rpi-1's only once remote-1's has connected, and the client stays on its own
# session; `iot-1`, whose relay was never opened, is not logged in to, and
# restarting the sidebar while those relays are up opens none. Then a
# login refused, and one never answered within CLAUDE_SIDEBAR_AUTH_TIMEOUT, are
# each given up on: that relay closes, the next opens, the host stays kept and
# is not asked again; a relay opened by hand goes on trying, and a reopened one
# reconnects after a dropped connection until a login is refused. A host not
# reached at first is tried again: one that answers within the bound connects,
# one that never does is given up on at it; and a connected relay whose
# reconnect is never approved closes after the bound, its host still kept.
# Last, a relay ended by detaching is not reopened at the next start, and one
# whose window was closed by hand is.
#   reopen.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Two throwaway tmux servers: -L chkreopf the frame, its right pane attaching
# to -L chkreopw, the usual tmux, or starting it, as tmux-frame's does, and
# its left pane the sidebar. ssh and ssh-tmux-clipboard are stubs; a stub ssh
# logs each login and answers it as the host's file says.
# Changes nothing outside its temporary directory; kills only its own servers,
# stubs and sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in f w; do claim_server chkreop$s; done
scratch chkreopw
f() { tmux_on chkreopf "$@"; }
w() { tmux_on chkreopw "$@"; }
# both servers gone, and the relays and their stubs with them: a relay left
# waiting on a stub outlives its server, where a reboot leaves nothing running
halt() {
  f kill-server 2>/dev/null
  w kill-server 2>/dev/null
  pkill -9 -f "$run/bin/ssh"
}
cleanup() {
  halt
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT

# a host is a directory: `master` while its master connection is up; `answer`,
# how it takes a login (`refuse`d, `ok` at once, else once `approve` is there);
# `attached`, made as a relay attaches; `end`, the status its attach is to end
# with; `down`, how many more logins fail to reach it
cat >"$run/bin/ssh" <<STUB
#!/usr/bin/env bash
op= tty= query=
while [[ \$1 == -* ]]; do
  case \$1 in -o | -R) shift ;; -O) op=\$2; shift ;; -t) tty=1 ;; -G) query=1 ;; esac
  shift
done
h=$run/hosts/\$1
[[ -z \$query ]] || { echo "controlpath $run/no-socket"; exit; }
[[ -z \$op ]] || { [[ -e \$h/master ]]; exit; }
if [[ -z \$tty ]]; then
  echo "\$1" >>$run/logins
  down=\$(cat "\$h/down" 2>/dev/null)
  if (( down > 0 )); then
    echo \$((down - 1)) >"\$h/down"
    echo "ssh: connect to host \$1: Network is unreachable" >&2
    exit 255
  fi
  [[ \$(cat "\$h/answer" 2>/dev/null) != refuse ]] || { echo "Permission denied (publickey)." >&2; exit 255; }
  [[ \$(cat "\$h/answer" 2>/dev/null) == ok ]] || until [[ -e \$h/approve ]]; do sleep 0.05; done
  touch "\$h/master"
  echo "\$h/clipboard.sock"
  exit
fi
touch "\$h/attached"
until [[ -e \$h/end ]]; do sleep 0.05; done
status=\$(cat "\$h/end")
rm "\$h/end"
exit "\$status"
STUB
printf '#!/bin/sh\nexec sleep 600\n' >"$run/bin/ssh-tmux-clipboard"
chmod +x "$run/bin/ssh" "$run/bin/ssh-tmux-clipboard"
ln -s "$repo/bin/ssh-tmux" "$run/bin/ssh-tmux"

hosts=(remote-1 rpi-1 iot-1)
for h in "${hosts[@]}"; do
  mkdir -p "$run/hosts/$h"
  printf '[[host]]\nname = "%s"\nssh = "%s"\nlogin = false\n\n' "$h" "$h" >>"$run/hosts.toml"
done
export CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml
: >"$run/logins"

# the frame as `tmux-frame` makes it: the right pane on the usual tmux, which
# it starts where none runs, as after a reboot, and the sidebar to its left.
# The right pane is slowed a second, so the sidebar is up well before the usual
# tmux has a client
start() {
  in_scratch "$real_tmux" -L chkreopf -f /dev/null new-session -d -s frame -x 140 -y 40 \
    "sleep 1; env -u TMUX tmux attach 2>/dev/null || env -u TMUX tmux new" \; \
    set -p @frame_main 1 \; \
    split-window -hbf -l 44 "'$SIDEBAR'" \; \
    set -p @claude_sidebar 1
}
# a reboot: both servers and every master connection gone, and no host approving
reboot() {
  halt
  rm -f "$run"/hosts/*/{master,approve,answer,end,down}
  : >"$run/logins"
  start
}
# the Maintainer showing host $1's heading, which opens its relay
open_by_hand() { in_scratch "$SIDEBAR" jump "$1" '' "$1"; }
answers() { echo "$2" >"$run/hosts/$1/answer"; }
approve() { touch "$run/hosts/$1/approve"; }

logins() { tr '\n' ' ' <"$run/logins"; }
logins_are() { [[ $(logins) == "$1" ]]; }
kept() { [[ -e $run/state/crustasium/relays/$1 ]]; }
# the sessions of the windows tagged as relays, one `session host` a line
relays() { w list-windows -a -F '#{session_name} #{@ssh_tmux}' 2>/dev/null | awk 'NF == 2' | sort; }
relays_are() { [[ $(relays | tr '\n' ,) == "$1" ]]; }
client_session() { w list-clients -F '#{session_name}' 2>/dev/null; }
has_client() { [[ -n $(client_session) ]]; }
wait_for() { # $1 what, $2 seconds, then a command
  local what=$1 secs=$2 t0=$EPOCHREALTIME
  shift 2
  until "$@"; do
    (( ${EPOCHREALTIME/./} - ${t0/./} > secs * 1000000 )) && {
      echo "FAIL  timed out waiting for $what (logins: $(logins); relays: $(relays | tr '\n' ,))"; fail=1; return 1
    }
    sleep 0.05
  done
}

# --- nothing kept: nothing is opened
start
wait_for "the usual tmux's client" 5 has_client
sleep 1
check "with no relay ever opened, the sidebar's start logs in to no host" logins_are ""

# --- relays opened by hand are kept once they have connected
for h in remote-1 rpi-1; do
  answers $h ok
  open_by_hand $h
  wait_for "$h kept" 5 kept $h
done
open_by_hand iot-1
wait_for "iot-1's login" 5 logins_are "remote-1 rpi-1 iot-1 "
check "a relay still waiting on its login is not kept" eval '! kept iot-1'
w kill-window -t "$(w list-windows -a -F '#{window_id} #{@ssh_tmux}' | awk '$2 == "iot-1" {print $1}')"

# --- after a reboot: one at a time, in the hosts file's order
reboot
wait_for "the first login" 10 logins_are "remote-1 "
sleep 1.5
check "the second relay waits while the first has not connected" logins_are "remote-1 "
check "and only the first is open" relays_are "remote-1 remote-1,"
approve remote-1
wait_for "the second login" 5 logins_are "remote-1 rpi-1 "
check "the second relay opens once the first has connected" logins_are "remote-1 rpi-1 "
approve rpi-1
sleep 1
check "each relay is in its host's session, and no relay never opened is" relays_are "remote-1 remote-1,rpi-1 rpi-1,"
check "the host never kept is not logged in to" logins_are "remote-1 rpi-1 "
check "the client is on no relay's session" eval '[[ -n $(client_session) && " remote-1 rpi-1 " != *" $(client_session) "* ]]'

# --- a sidebar restarted while the relays are up opens none
windows() { w list-windows -a -F '#{window_id}' | sort | tr '\n' ' '; }
sidebar_pane() { f list-panes -F '#{@claude_sidebar} #{pane_id}' | awk '$1 == 1 {print $2}'; }
before=$(windows)
# tmux takes a new pane's PATH from the client that asks for it, so that
# client is run as the sidebar is
in_scratch "$real_tmux" -L chkreopf respawn-pane -k -t "$(sidebar_pane)" "'$SIDEBAR'"
sleep 2
check "restarting the sidebar while the relays are up opens no window" test "$(windows)" = "$before"
check "and logs in to no host again" logins_are "remote-1 rpi-1 "

# --- a login refused, and one never answered, are given up on
answers iot-1 ok
open_by_hand iot-1
wait_for "iot-1 kept" 5 kept iot-1
export CLAUDE_SIDEBAR_AUTH_TIMEOUT=2
halt
rm -f "$run"/hosts/*/{master,approve,answer,end}
: >"$run/logins"
answers remote-1 refuse
answers iot-1 ok
start
wait_for "the three logins" 10 logins_are "remote-1 rpi-1 iot-1 "
check "the next relay still opens after a refused login and an unanswered one" logins_are "remote-1 rpi-1 iot-1 "
wait_for "only iot-1's relay" 5 relays_are "iot-1 iot-1,"
check "the relays given up on close" relays_are "iot-1 iot-1,"
sleep 4
check "a host given up on is not asked again" logins_are "remote-1 rpi-1 iot-1 "
check "and stays kept for the next start" eval 'kept remote-1 && kept rpi-1'

# a relay opened by hand goes on trying
answers rpi-1 refuse
open_by_hand rpi-1
rpi() { w list-windows -a -F '#{window_id} #{@ssh_tmux}' | awk '$2 == "rpi-1" {print $1}'; }
says() { w capture-pane -p -t "$(rpi)" 2>/dev/null | grep -qF -- "$1"; }
wait_for "its refusal" 5 says "reconnecting in 30s"
check "a relay opened by hand keeps trying after a refused login" says "reconnecting in 30s"

# a reopened relay reconnects after a dropped connection, until a login is refused
logins_of() { grep -cx "$1" "$run/logins"; }
logged_in() { [[ $(logins_of "$1") == "$2" ]]; }
rm "$run/hosts/iot-1/attached"
echo 255 >"$run/hosts/iot-1/end"
wait_for "iot-1's second login" 8 logged_in iot-1 2
check "a reopened relay reconnects after a dropped connection" logged_in iot-1 2
wait_for "iot-1 attached again" 5 test -e "$run/hosts/iot-1/attached"
answers iot-1 refuse
echo 255 >"$run/hosts/iot-1/end"
gone() { [[ -z $(relays | awk '$2 == "iot-1"') ]]; }
wait_for "iot-1's relay to close" 8 gone
check "and closes once that login is refused, asked once" logged_in iot-1 3

# --- a host not reached is tried again, up to the bound from its relay's start
export CLAUDE_SIDEBAR_AUTH_TIMEOUT=10
halt
rm -f "$run"/hosts/*/{master,approve,answer,end,down}
: >"$run/logins"
for h in "${hosts[@]}"; do answers $h ok; done
echo 2 >"$run/hosts/remote-1/down"
echo 1000 >"$run/hosts/rpi-1/down"
start
wait_for "iot-1's login" 30 eval '[[ $(logins) == *"iot-1 " ]]'
check "a host reached on a later try connects, and the next relay opens after it" \
  eval '[[ $(logins) == "remote-1 remote-1 remote-1 rpi-1 "* ]]'
wait_for "only the relays that connected" 5 relays_are "iot-1 iot-1,remote-1 remote-1,"
check "a host not reached within the bound is given up on, and the next opens" \
  eval '[[ $(logins) =~ ^"remote-1 remote-1 remote-1 "("rpi-1 "){2,}"iot-1 "$ ]]'
check "and stays kept for the next start" kept rpi-1

# remote-1, connected and by now past the bound since its start, drops and its
# reconnect is never approved
rm "$run/hosts/remote-1/answer"
echo 255 >"$run/hosts/remote-1/end"
wait_for "remote-1's reconnect login" 8 logged_in remote-1 4
sleep 5
check "a reconnect's login has the whole bound" relays_are "iot-1 iot-1,remote-1 remote-1,"
wait_for "remote-1's relay to close" 10 relays_are "iot-1 iot-1,"
check "a connected relay whose reconnect is never approved closes" relays_are "iot-1 iot-1,"
check "and its host stays kept" kept remote-1

# --- detaching takes a host off the kept list; closing its window does not
approve_all() { for h in "${hosts[@]}"; do approve "$h"; done; }
window_of() { w list-windows -a -F '#{window_id} #{@ssh_tmux}' | awk -v h="$1" '$2 == h {print $1}'; }
not_kept() { ! kept "$1"; }
export -n CLAUDE_SIDEBAR_AUTH_TIMEOUT
reboot
approve_all
wait_for "all three relays" 10 relays_are "iot-1 iot-1,remote-1 remote-1,rpi-1 rpi-1,"
wait_for "rpi-1 attached" 5 test -e "$run/hosts/rpi-1/attached"
echo 0 >"$run/hosts/rpi-1/end"
wait_for "rpi-1 no longer kept" 5 not_kept rpi-1
check "a relay ended by detaching is taken off the kept list" not_kept rpi-1
w kill-window -t "$(window_of remote-1)"
sleep 1
check "a relay whose window is closed by hand stays kept" kept remote-1
reboot
approve_all
wait_for "the two still kept" 10 logins_are "remote-1 iot-1 "
sleep 2
check "a host whose relay was ended by detaching is not opened on start" logins_are "remote-1 iot-1 "

exit $fail
