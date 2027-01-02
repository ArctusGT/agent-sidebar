#!/usr/bin/env bash
# Check that a starting sidebar reopens the relays that were open before, as
# after a reboot: with relays to `login = false` hosts `remote-1` and `rpi-1`
# opened by hand and then every tmux server and master connection gone, the
# sidebar opens them again in their relay sessions, in the hosts file's order,
# rpi-1's only once remote-1's has connected, and the client stays on its own
# session; `iot-1`, whose relay was never opened, is not logged in to.
#   reopen.sh     (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Two throwaway tmux servers: -L chkreopf the frame, its right pane attaching
# to -L chkreopw, the usual tmux, or starting it, as tmux-frame's does, and
# its left pane the sidebar. ssh and ssh-tmux-clipboard are stubs; a stub ssh
# logs each login and answers it as the host's file says. Takes about 15 s.
# Changes nothing outside its temporary directory; kills only its own servers
# and sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in f w; do claim_server chkreop$s; done
scratch chkreopw
f() { tmux_on chkreopf "$@"; }
w() { tmux_on chkreopw "$@"; }
cleanup() {
  f kill-server 2>/dev/null
  w kill-server 2>/dev/null
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT

# a host is a directory: `master` while its master connection is up; `answer`,
# how it takes a login (`ok` at once, else once `approve` is there); `end`, the
# status its attach is to end with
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
  [[ \$(cat "\$h/answer" 2>/dev/null) == ok ]] || until [[ -e \$h/approve ]]; do sleep 0.05; done
  touch "\$h/master"
  echo "\$h/clipboard.sock"
  exit
fi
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
  f kill-server 2>/dev/null
  w kill-server 2>/dev/null
  rm -f "$run"/hosts/*/{master,approve,answer,end}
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

exit $fail
