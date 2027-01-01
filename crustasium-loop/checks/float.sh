#!/usr/bin/env bash
# Check M-f in the usual tmux, sent as a terminal sends it: a split floats and
# its neighbour takes the width, a float is tiled back, with a pane marked
# elsewhere too.
# Takes nothing.
#   float.sh      (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Runs in tmux servers of its own, -L chkfloatu (the usual one, loading the
# repo's tmux/tmux-sidebar.conf) and chkfloato (the terminal its client is
# on); changes nothing outside its temporary directory.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in u o; do claim_server chkfloat$s; done
scratch chkfloatu
cleanup() {
  for s in o u; do tmux_on chkfloat$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
u() { tmux_on chkfloatu "$@"; }
o() { tmux_on chkfloato "$@"; }

u -f /dev/null new-session -d -s work -x 120 -y 40 'sleep 3600'
u set -g status off
u source-file "$repo/tmux/tmux-sidebar.conf"
o -f /dev/null new-session -d -s term -x 120 -y 40 "env -u TMUX TERM=tmux-256color '$real_tmux' -L chkfloatu attach -t work"
o set -g status off
for _ in $(seq 100); do [[ -n $(u list-clients -F x) ]] && break; sleep 0.05; done

of() { u display -p -t "$1" "$2"; }
floating() { [[ $(of "$1" '#{pane_floating_flag}') == "$2" ]]; }
# M-f typed at the terminal, then until pane $1's floating flag is $2
press() {
  o send-keys -t term: M-f
  for _ in $(seq 40); do floating "$1" "$2" && return 0; sleep 0.05; done
  return 1
}
# the window's tiled panes, each with its width
splits() { u list-panes -t work: -f '#{!:#{pane_floating_flag}}' -F '#{pane_id}:#{pane_width}'; }

left=$(of work: '#{pane_id}')
right=$(u split-window -h -P -F '#{pane_id}' -t "$left" 'sleep 3600')
pid=$(of "$right" '#{pane_pid}')

check "M-f on a split floats it" press "$right" 1
check "leaving one split at full width" test "$(splits)" = "$left:120"
check "with the same pid" test "$(of "$right" '#{pane_pid}')" = "$pid"
check "M-f on that float tiles it" press "$right" 0
check "leaving two splits" test "$(splits | wc -l)" -eq 2
check "the pane keeping its pid" test "$(of "$right" '#{pane_pid}')" = "$pid"

# a pane marked in another window, which join-pane alone would take as its source
other=$(u new-window -d -t work: -P -F '#{pane_id}' 'sleep 3600')
u select-pane -m -t "$other"
press "$right" 1
check "M-f tiles a float while another pane is marked" press "$right" 0
check "and leaves the marked pane in its window" test "$(of "$other" '#{window_index} #{pane_marked}')" = "1 1"

exit $fail
