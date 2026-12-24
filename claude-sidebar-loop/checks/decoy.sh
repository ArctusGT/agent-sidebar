#!/usr/bin/env bash
# Check that no check sends a command to the tmux server TMUX names: each
# check that sources lib.sh is run with TMUX and TMUX_PANE naming a throwaway
# decoy server, as though started from inside a live tmux, and the decoy's
# message log, sessions, windows and options must be as they were. A tmux
# that names no socket reaches the default one, which this does not watch;
# lib.sh's private TMUX_TMPDIR makes that one the check's own.
#   decoy.sh [check.sh...]   the checks to run, as named in this directory
#                            (default: every one that sources lib.sh)
#   DECOY_VERBOSE=1          show each check's own output (default: discarded)
# Takes as long as the checks it runs, a few minutes for all of them. Starts
# and kills only its own decoy servers, -L decoy<pid>, restarted for each check; changes
# nothing outside its temporary directory. Exits 1 if any decoy changed.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
here=$(cd "$(dirname "$0")" && pwd)
real_tmux=$(command -v tmux)
name=decoy$$
t() { env -u TMUX -u TMUX_PANE "$real_tmux" -L "$name" "$@"; }
out=$(mktemp -d "${TMPDIR:-/tmp}/decoy.XXXXXX")
trap 't kill-server 2>/dev/null; rm -rf "$out"' EXIT

# what the decoy holds, to compare before and after a check. The message log
# also records the commands asked here, so those are left out of it by name;
# any other command in it is the check's
snapshot() {
  t list-sessions -F '#{session_name}'
  t list-windows -a -F '#{window_id} #{window_name}'
  t list-clients
  t show-options -g
  t show-options -gs
  t show-messages | sed 's/^[^ ]* client-[0-9]* command: //' |
    grep -vxF -e 'show-messages' -e 'list-sessions -F "#{session_name}"' \
      -e 'list-windows -a -F "#{window_id} #{window_name}"' -e 'list-clients' \
      -e 'show-options -g' -e 'show-options -gs' -e 'set -g message-limit 1000' -e 'set -g automatic-rename off' \
      -e 'display -p "#{socket_path}"' -e 'display -p "#{pid}"'
}

if (( $# )); then checks=("$@"); else
  checks=()
  for f in "$here"/*.sh; do
    [[ ${f##*/} == "${0##*/}" ]] && continue
    grep -q 'lib\.sh' "$f" && checks+=("${f##*/}")
  done
fi

fail=0
for c in "${checks[@]}"; do
  t kill-server 2>/dev/null
  t -f /dev/null new-session -d -s decoy -x 80 -y 24 'sleep 3600'
  t set -g message-limit 1000
  t set -g automatic-rename off
  sock=$(t display -p '#{socket_path}')
  pid=$(t display -p '#{pid}')
  snapshot >"$out/before"
  TMUX="$sock,$pid,0" TMUX_PANE=%0 "$here/$c" >"$out/$c.out" 2>&1
  snapshot >"$out/after"
  if cmp -s "$out/before" "$out/after"; then
    echo "ok    $c sent the decoy nothing"
  else
    echo "FAIL  $c changed the decoy:"
    diff "$out/before" "$out/after" | head -10
    fail=1
  fi
  [[ -n $DECOY_VERBOSE ]] && cat "$out/$c.out"
done
t kill-server 2>/dev/null
exit $fail
