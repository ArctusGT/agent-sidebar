#!/usr/bin/env bash
# Check Option+drag in the usual tmux, sent as a terminal's mouse bytes: a
# float released over a split is tiled beside it, and a split released over
# a split swaps with it; released over a float, a split leaves both where they
# were.
# Takes nothing.
#   drag.sh
# Runs in tmux servers of its own, -L chkdragu (the usual one, loading the
# repo's tmux/tmux-sidebar.conf) and chkdrago (the terminal its client is on);
# changes nothing outside its temporary directory.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in u o; do claim_server chkdrag$s; done
scratch chkdragu
cleanup() {
  for s in o u; do tmux_on chkdrag$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
u() { tmux_on chkdragu "$@"; }
o() { tmux_on chkdrago "$@"; }

u -f /dev/null new-session -d -s work -x 120 -y 40 'sleep 3600'
u set -g status off
u set -g mouse on
u source-file "$repo/tmux/tmux-sidebar.conf"
o -f /dev/null new-session -d -s term -x 120 -y 40 "env -u TMUX TERM=tmux-256color '$real_tmux' -L chkdragu attach -t work"
o set -g status off
for _ in $(seq 100); do [[ -n $(u list-clients -F x) ]] && break; sleep 0.05; done

# a mouse event, as the terminal sends it (SGR): button, column, row, M or m
mouse() { o send-keys -t term: -H $(printf '\033[<%d;%d;%d%s' "$@" | od -An -tx1); }
drag_src() { u show -wqv -t work: @drag_src; }
# a point in pane $1, low enough that no float of these checks covers a split
at() { u display -p -t "$1" '#{e|+:#{pane_left},3} #{e|+:#{pane_top},#{e|-:#{pane_height},2}}'; }
# Option+drag from pane $1 released over pane $2, once tmux has taken it
drag() {
  local x y tx ty
  read -r x y <<<"$(at "$1")"
  read -r tx ty <<<"$(at "$2")"
  mouse 8 "$x" "$y" M
  mouse 40 "$((x + 1))" "$y" M
  for _ in $(seq 40); do [[ -n $(drag_src) ]] && break; sleep 0.05; done
  mouse 40 "$tx" "$ty" M
  mouse 8 "$tx" "$ty" m
  for _ in $(seq 40); do [[ -z $(drag_src) ]] && break; sleep 0.05; done
}

# where pane $1 is: floating, left, top, width, height
place() { u display -p -t "$1" '#{pane_floating_flag} #{pane_left} #{pane_top} #{pane_width} #{pane_height}'; }
pid_of() { u display -p -t "$1" '#{pane_pid}'; }
float_pane() { u new-pane -d -P -F '#{pane_id}' -t work: -x 40 -y 10 -X 10 -Y 5 'sleep 3600'; }

left=$(u display -p -t work: '#{pane_id}')
right=$(u split-window -d -h -P -F '#{pane_id}' -t "$left" 'sleep 3600')
float=$(float_pane)

pid=$(pid_of "$float")
read -r _ rx ry rw rh <<<"$(place "$right")"
drag "$float" "$right"
read -r floating x y w h <<<"$(place "$float")"
check "a float released over a split is tiled" test "$floating" = 0
check "beside that split, in its space" test "$x" -gt "$rx" -a "$y:$h" = "$ry:$rh" -a "$((x + w))" = "$((rx + rw))"
check "the split giving up the room" test "$(place "$right" | cut -d' ' -f4)" -lt "$rw"
check "and its program keeps running" test "$(pid_of "$float")" = "$pid"
check "with no drag left pending" test -z "$(drag_src)"

u kill-pane -t "$float"
was_left=$(place "$left") was_right=$(place "$right")
drag "$left" "$right"
swapped() { [[ $(place "$left") == "$was_right" && $(place "$right") == "$was_left" ]]; }
check "a split released over a split swaps with it" swapped

float=$(float_pane)
was_left=$(place "$left") was_float=$(place "$float")
# onto the float, which `at` puts low in the pane and left of its middle
drag "$right" "$float"
check "a split released over a float keeps its place, and so does the float" \
  test "$(place "$left"):$(place "$float")" = "$was_left:$was_float"
check "with no drag left pending" test -z "$(drag_src)"
# and a float over a float: nothing to tile beside
other=$(u new-pane -d -P -F '#{pane_id}' -t work: -x 40 -y 10 -X 60 -Y 20 'sleep 3600')
was_other=$(place "$other")
drag "$float" "$other"
check "a float released over a float moves neither" test "$(place "$float"):$(place "$other")" = "$was_float:$was_other"
exit $fail
