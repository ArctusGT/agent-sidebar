#!/usr/bin/env bash
# clipboard.sh: check that ssh-tmux-clipboard answers from the Wayland clipboard
# of the workstation it runs on: 200 with the PNG when the clipboard holds an
# image, 404 when it holds text, and 404 with the listener still serving when
# no Wayland session is named. The last case runs the listener in a pane of a
# throwaway tmux server (own -L name) whose panes lack WAYLAND_DISPLAY, with a
# control client that has it.
# Needs a Wayland session, wl-copy/wl-paste, tmux and curl. Replaces the clipboard
# for its run and puts back its first type afterwards: wl-copy offers one type
# per call, so a clipboard with several types keeps only the first.
#   WAYLAND_DISPLAY  the session to use (default: the one in XDG_RUNTIME_DIR)
#   TMPDIR           where its scratch directory is made (default /tmp)
# Prints one PASS or FAIL line per case; exits 1 on any FAIL, and 0 with a
# SKIP line where there is no Wayland session or a tool is missing.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
listener=$(dirname "$(dirname "$here")")/bin/ssh-tmux-clipboard
for c in wl-copy wl-paste curl tmux; do command -v $c >/dev/null || { echo "SKIP: no $c"; exit 0; }; done
if [[ -z $WAYLAND_DISPLAY ]]; then
  sock=$(ls "$XDG_RUNTIME_DIR"/wayland-? 2>/dev/null | head -1)
  [[ -n $sock ]] || { echo "SKIP: no Wayland session"; exit 0; }
  export WAYLAND_DISPLAY=${sock##*/}
fi

run=$(mktemp -d "${TMPDIR:-/tmp}/clip.XXXXXX")
tm=clipcheck$$
fails=0
# wait up to 5 seconds for a command to succeed, else FAIL $2 and leave
wait_for() { # $1 test command (eval'd), $2 what
  local i
  for ((i = 0; i < 50; i++)); do eval "$1" && return 0; sleep 0.1; done
  fail "$2 never came up"; exit 1
}
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; fails=1; }

# keep what is on the clipboard: its first type's bytes
saved_type=$(wl-paste --list-types 2>/dev/null | head -1)
[[ -n $saved_type ]] && wl-paste --no-newline --type "$saved_type" >"$run/saved" 2>/dev/null
cleanup() {
  env -u TMUX tmux -L $tm kill-server 2>/dev/null
  kill $control_client $fifo_holder $listener_pid 2>/dev/null
  if [[ -n $saved_type ]]; then copy --type "$saved_type" <"$run/saved"; else copy --clear; fi
  rm -rf "$run"
}
trap cleanup EXIT

# wl-copy stays behind to serve the clipboard, and would hold the caller's
# stdout and stderr open, so a pipe reading them never ends
copy() { wl-copy "$@" >/dev/null 2>&1; }

# a 1x1 PNG
printf '\x89PNG\r\n\x1a\n\0\0\0\rIHDR\0\0\0\1\0\0\0\1\x08\6\0\0\0\x1f\x15\xc4\x89\0\0\0\rIDATx\x9cc\xf8\xff\xff?\0\5\xfe\2\xfe\xa7\x9a\xa0\xa0\0\0\0\0IEND\xaeB`\x82' >"$run/img.png"

# status and body of one request to listener socket $1
ask() { curl -s --max-time 5 --unix-socket "$1" -o "$run/body" -w '%{http_code}' http://clipboard/; }

env -u TMUX "$listener" "$run/sock" 2>/dev/null &
listener_pid=$!
wait_for "[[ -S $run/sock ]]" listener

copy --type image/png <"$run/img.png"
if [[ $(ask "$run/sock") == 200 ]] && cmp -s "$run/body" "$run/img.png"; then pass "image on the clipboard: 200 and its bytes"; else fail "image on the clipboard"; fi

printf 'just text' | copy
if [[ $(ask "$run/sock") == 404 ]]; then pass "text on the clipboard: 404"; else fail "text on the clipboard"; fi

copy --type image/png <"$run/img.png"
kill $listener_pid; wait $listener_pid 2>/dev/null
env -u TMUX -u WAYLAND_DISPLAY "$listener" "$run/sock2" 2>/dev/null &
listener_pid=$!
wait_for "[[ -S $run/sock2 ]]" listener
if [[ $(ask "$run/sock2") == 404 ]] && kill -0 $listener_pid 2>/dev/null; then pass "no WAYLAND_DISPLAY: 404, listener still up"; else fail "no WAYLAND_DISPLAY"; fi
kill $listener_pid

# a pane without WAYLAND_DISPLAY, in a server whose client has it
# tmuxc starts the throwaway server without WAYLAND_DISPLAY, so its panes lack it
tmuxc() { env -u TMUX -u WAYLAND_DISPLAY tmux -L $tm "$@"; }
tmuxc -f /dev/null new-session -d -s c 'sleep 600'
mkfifo "$run/in"
# the sleep holds the fifo open for writing, so the control client's stdin never hits EOF
sleep 3600 >"$run/in" &
fifo_holder=$!
env -u TMUX WAYLAND_DISPLAY=$WAYLAND_DISPLAY tmux -L $tm -C attach -t c <"$run/in" >/dev/null 2>&1 &
control_client=$!
wait_for '[[ -n $(tmuxc list-clients 2>/dev/null) ]]' "tmux client"
tmuxc new-window -d "env -u WAYLAND_DISPLAY '$listener' '$run/sock3' 2>/dev/null"
wait_for "[[ -S $run/sock3 ]]" listener
if [[ $(ask "$run/sock3") == 200 ]] && cmp -s "$run/body" "$run/img.png"; then pass "pane without WAYLAND_DISPLAY: session found from the tmux client"; else fail "pane without WAYLAND_DISPLAY"; fi
exit $fails
