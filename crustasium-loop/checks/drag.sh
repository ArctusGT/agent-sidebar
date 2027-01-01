#!/usr/bin/env bash
# Check Option+Ctrl+drag, Option+drag and Ctrl+drag in the usual tmux, sent as
# a terminal's mouse bytes: with Option+Ctrl+drag, a float released over a
# split is tiled beside it, and a split released over a split swaps with it;
# released over a float, a split leaves both where they were. With the usual
# tmux in a frame's right pane, a drag released over a frame float or the
# sidebar makes no mirror, changes nothing and leaves the next click a click. A
# Ctrl+drag over the right pane floats a pane in the usual tmux and one over
# the sidebar floats a frame pane. In an ssh-tmux window the usual tmux sends
# each of the three drags on to the pane.
# Takes nothing.
#   drag.sh       (SIDEBAR and BINARY choose what runs, as in lib.sh)
# Runs in tmux servers of its own, -L chkdragu (the usual one, loading the
# repo's tmux/tmux-sidebar.conf), chkdragf (the frame, loading the repo's
# tmux/tmux-frame.conf) and chkdrago (the terminal their clients are on);
# changes nothing outside its temporary directory.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
for s in u f o; do claim_server chkdrag$s; done
scratch chkdragu
cleanup() {
  for s in o f u; do tmux_on chkdrag$s kill-server 2>/dev/null; done
  kill $live 2>/dev/null
  rm -rf "$run"
}
trap cleanup EXIT
u() { tmux_on chkdragu "$@"; }
f() { tmux_on chkdragf "$@"; }
o() { tmux_on chkdrago "$@"; }
mkdir -p "$run/home/.local/bin"
ln -s "$SIDEBAR" "$run/home/.local/bin/crustasium"
ln -s "$repo/bin/tmux-mirror" "$run/home/.local/bin/tmux-mirror"

# with the run's own HOME, so the hooks tmux-sidebar.conf sets run the repo's
# crustasium; a hook that fails leaves its error over the pane, which then
# takes the mouse
in_scratch "$real_tmux" -L chkdragu -f /dev/null new-session -d -s work -x 120 -y 40 'sleep 3600'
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
# the SGR button of a press or release: Option 8, Ctrl 16, both 24; a motion
# adds 32
opt=8 opt_ctrl=24
# button $1's motions from $2 $3 to $4 $5, along the row and then the column,
# each cell reported as a terminal does, borders included
walk() {
  local button=$(($1 + 32)) x=$2 y=$3
  while ((x != $4)); do
    ((x += $4 > x ? 1 : -1))
    mouse "$button" "$x" "$y" M
  done
  while ((y != $5)); do
    ((y += $5 > y ? 1 : -1))
    mouse "$button" "$x" "$y" M
  done
}
# Option+Ctrl+drag from terminal point $1 $2 released at $3 $4, once tmux has
# taken it
drag() {
  mouse "$opt_ctrl" "$1" "$2" M
  walk "$opt_ctrl" "$1" "$2" "$3" "$4"
  for _ in $(seq 40); do [[ -n $(drag_src) ]] && break; sleep 0.05; done
  mouse "$opt_ctrl" "$3" "$4" m
  for _ in $(seq 40); do [[ -z $(drag_src) ]] && break; sleep 0.05; done
}
# the same from pane $1 of the usual tmux to pane $2, with the terminal on it
drag_panes() { drag $(at "$1") $(at "$2"); }

# where pane $1 is: floating, left, top, width, height
place() { u display -p -t "$1" '#{pane_floating_flag} #{pane_left} #{pane_top} #{pane_width} #{pane_height}'; }
pid_of() { u display -p -t "$1" '#{pane_pid}'; }
float_pane() { u new-pane -d -P -F '#{pane_id}' -t work: -x 40 -y 10 -X 10 -Y 5 'sleep 3600'; }

left=$(u display -p -t work: '#{pane_id}')
right=$(u split-window -d -h -P -F '#{pane_id}' -t "$left" 'sleep 3600')
float=$(float_pane)

pid=$(pid_of "$float")
read -r _ rx ry rw rh <<<"$(place "$right")"
drag_panes "$float" "$right"
read -r floating x y w h <<<"$(place "$float")"
check "a float released over a split is tiled" test "$floating" = 0
check "beside that split, in its space" test "$x" -gt "$rx" -a "$y:$h" = "$ry:$rh" -a "$((x + w))" = "$((rx + rw))"
check "the split giving up the room" test "$(place "$right" | cut -d' ' -f4)" -lt "$rw"
check "and its program keeps running" test "$(pid_of "$float")" = "$pid"
check "with no drag left pending" test -z "$(drag_src)"

u kill-pane -t "$float"
was_left=$(place "$left") was_right=$(place "$right")
drag_panes "$left" "$right"
swapped() { [[ $(place "$left") == "$was_right" && $(place "$right") == "$was_left" ]]; }
check "a split released over a split swaps with it" swapped

float=$(float_pane)
was_left=$(place "$left") was_float=$(place "$float")
# onto the float, which `at` puts low in the pane and left of its middle
drag_panes "$right" "$float"
check "a split released over a float keeps its place, and so does the float" \
  test "$(place "$left"):$(place "$float")" = "$was_left:$was_float"
check "with no drag left pending" test -z "$(drag_src)"
# and a float over a float: nothing to tile beside
other=$(u new-pane -d -P -F '#{pane_id}' -t work: -x 40 -y 10 -X 60 -Y 20 'sleep 3600')
was_other=$(place "$other")
drag_panes "$float" "$other"
check "a float released over a float moves neither" test "$(place "$float"):$(place "$other")" = "$was_float:$was_other"

# button $1's drag from $2 $3 released at $4 $5, with no cells between
hop() {
  # a terminal reports each cell crossed: the first motion, one cell on, is
  # still in the pane pressed, and a Ctrl+drag starts its float there
  local first=$(($2 + 1)) motion=$(($1 + 32))
  mouse "$1" "$2" "$3" M
  mouse "$motion" "$first" "$3" M
  mouse "$motion" "$4" "$5" M
  mouse "$1" "$4" "$5" m
}
ctrl_drag() { hop 16 "$@"; }
# the floats of session $2's window, on server $1 (u or f)
floats() { "$1" list-panes -t "$2:" -f '#{pane_floating_flag}' -F '#{pane_id}'; }

# a window marked as ssh-tmux marks one, its program taking the mouse as the
# remote tmux's client does and keeping what it is sent
u new-window -t work: "stty raw -echo; printf '\\033[?1002h\\033[?1006h'; exec cat >'$run/sent'"
u set -w -t work: @ssh_tmux remote-1
takes_mouse() { [[ $(u display -p -t work: '#{mouse_any_flag}') == 1 ]]; }
for _ in $(seq 100); do takes_mouse && break; sleep 0.05; done
ctrl_drag 10 10 40 20
sent_on() { grep -q $'\e\\[<48;40;20M' "$run/sent"; }
for _ in $(seq 40); do sent_on && break; sleep 0.05; done
check "in an ssh-tmux window a Ctrl+drag is sent on to the pane" sent_on
ended() { grep -q $'\e\\[<16;40;20m' "$run/sent"; }
for _ in $(seq 40); do ended && break; sleep 0.05; done
check "and so is its release" ended
check "and opens no float there" test -z "$(floats u work)"
# as Option+Ctrl+drag is, and Option+drag
for button in "$opt_ctrl" "$opt"; do
  : >"$run/sent"
  hop "$button" 10 10 40 20
  both_sent() { grep -q $'\e\\[<'"$((button + 32));40;20M" "$run/sent" && grep -q $'\e\\[<'"$button;40;20m" "$run/sent"; }
  for _ in $(seq 40); do both_sent && break; sleep 0.05; done
  check "and a drag with button $button is sent on to the pane, release and all" both_sent
done
u kill-window -t work:

# the frame, as tmux-frame lays it out, with the terminal's client now on it:
# the sidebar's stand-in, the right pane with a client of the usual tmux, and a
# float. A second client of the usual tmux, on another session, attached last
o kill-server
u kill-pane -t "$float" \; kill-pane -t "$other"
env -u TMUX -u TMUX_PANE PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" \
  "$real_tmux" -L chkdragf -f "$repo/tmux/tmux-frame.conf" new-session -d -s frame -x 120 -y 40 \
  "env -u TMUX -u TMUX_PANE '$real_tmux' -L chkdragu attach -t work"
frame_right=$(f display -p '#{pane_id}')
f set -p -t "$frame_right" @frame_main 1
sidebar=$(f split-window -hbf -l 44 -P -F '#{pane_id}' 'sleep 3600')
frame_float=$(f new-pane -d -P -F '#{pane_id}' -x 30 -y 8 -X 80 -Y 3 'sleep 3600')
o -f /dev/null new-session -d -s term -x 120 -y 40 "env -u TMUX TERM=tmux-256color '$real_tmux' -L chkdragf attach -t frame"
o set -g status off
# until the usual tmux's window has the right pane's size, which the frame
# config's hooks settle after its client attaches
settled() {
  [[ -n $(f list-clients -F x) ]] &&
    [[ $(f display -p -t "$frame_right" '#{pane_width} #{pane_height}') == "$(u display -p -t work: '#{window_width} #{window_height}')" ]]
}
for _ in $(seq 100); do settled && break; sleep 0.05; done
check "the usual tmux fills the frame's right pane" settled
u new-session -d -s elsewhere -x 99 -y 40 'sleep 3600'
sleep 3600 | script -qfc "env -u TMUX TERM=tmux-256color '$real_tmux' -L chkdragu attach -t elsewhere" /dev/null >/dev/null &
for _ in $(seq 100); do [[ $(u list-clients -F x | wc -l) -eq 2 ]] && break; sleep 0.05; done

# a point of the terminal inside pane $1 of the frame
on_frame() { f display -p -t "$1" '#{e|+:#{pane_left},3} #{e|+:#{pane_top},3}'; }
# a point of the terminal inside split $1 of the usual tmux, in the right pane
on_work() {
  local x y off
  read -r x y <<<"$(at "$1")"
  off=$(f display -p -t "$frame_right" '#{pane_left}')
  echo "$((x + off)) $y"
}
float_runs() { f display -p -t "$frame_float" '#{pane_pid} #{pane_start_command} [#{@mirror}]'; }
layout() { u list-panes -t work: -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}'; }
work_active() { u display -p -t work: '#{pane_id}'; }
click() { # $1 split of the usual tmux
  local x y
  read -r x y <<<"$(on_work "$1")"
  mouse 0 "$x" "$y" M
  mouse 0 "$x" "$y" m
}
clicks() {
  click "$1"
  for _ in $(seq 40); do [[ $(work_active) == "$1" ]] && return 0; sleep 0.05; done
  return 1
}

# Option+Ctrl+drag from a split released at terminal point $2 $3, which $1 names
drag_out() {
  local over=$1 ran was
  ran=$(float_runs) was=$(layout)
  # from the right split: the release `end-drag` sends lands on the top-left
  # cell of the frame's right pane, which is the left split
  drag $(on_work "$right") "$2" "$3"
  check "a drag released over $over clears @drag_src" test -z "$(drag_src)"
  sleep 0.3
  check "the float runs what it ran and mirrors nothing" test "$(float_runs)" = "$ran"
  check "the usual tmux's panes stay where they were" test "$(layout)" = "$was"
  check "and the next click is a click" clicks "$left"
}
# a float of the usual tmux low on the left, clear of the frame float
low_float() { u new-pane -d -P -F '#{pane_id}' -t work: -x 30 -y 10 -X 2 -Y 20 'sleep 3600'; }

float=$(low_float)
pid=$(pid_of "$float")
read -r _ rx _ rw _ <<<"$(place "$right")"
drag $(on_work "$float") $(on_work "$right")
read -r floating x _ w _ <<<"$(place "$float")"
check "over the right pane, a float dragged across its border onto a split is tiled there" \
  test "$floating" = 0 -a "$x" -gt "$rx" -a "$((x + w))" = "$((rx + rw))" -a "$(pid_of "$float")" = "$pid"
u kill-pane -t "$float"
# the splits as they were, for the clicks below
u resize-pane -t "$right" -x "$rw"

splits() { u list-panes -t work: -f '#{!:#{pane_floating_flag}}' -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}'; }
float=$(low_float)
was=$(splits)
read -r _ x y _ <<<"$(place "$float")"
read -r px py <<<"$(on_work "$float")"
mouse "$opt" "$px" "$py" M
walk "$opt" "$px" "$py" "$((px + 30))" "$((py + 5))"
mouse "$opt" "$((px + 30))" "$((py + 5))" m
moved() { [[ $(place "$float" | cut -d' ' -f1-3) == "1 $((x + 30)) $((y + 5))" ]]; }
for _ in $(seq 40); do moved && break; sleep 0.05; done
check "an Option+drag from inside a float moves it as far as the pointer goes" moved
check "and leaves every split in place" test "$(splits)" = "$was"
u kill-pane -t "$float"

# the column between the sidebar and the right pane, as the terminal counts it
# from 1
border="$(f display -p -t "$frame_right" '#{pane_left}') 20"
drag_out "a frame float" $(on_frame "$frame_float")
drag_out "the sidebar" $(on_frame "$sidebar")
drag_out "the sidebar's border" $border

# Option+drag from inside a float released at terminal point $2 $3, which $1
# names: the float has followed the pointer across the right pane, and the
# release moves nothing more
option_out() {
  local over=$1 ran was was_frame px py held
  float=$(low_float)
  ran=$(float_runs) was=$(splits) was_frame=$(f list-panes -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}')
  read -r px py <<<"$(on_work "$float")"
  mouse "$opt" "$px" "$py" M
  walk "$opt" "$px" "$py" "$2" "$3"
  sleep 0.3
  held=$(place "$float")
  mouse "$opt" "$2" "$3" m
  # for `end-drag`, which the frame runs in the background
  sleep 0.3
  check "an Option+drag released over $over leaves the float where it was dragged" test "$(place "$float")" = "$held"
  check "and the splits and the frame as they were" \
    test "$(splits)$(f list-panes -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}')" = "$was$was_frame"
  check "and the frame float running what it ran" test "$(float_runs)" = "$ran"
  check "and the next click is a click" clicks "$left"
  check "which moves no float" test "$(place "$float")" = "$held"
  u kill-pane -t "$float"
}
option_out "a frame float" $(on_frame "$frame_float")
option_out "the sidebar" $(on_frame "$sidebar")
option_out "the sidebar's border" $border

frame_panes() { f list-panes -F '#{pane_id}'; }
was_frame=$(frame_panes)
read -r x y <<<"$(on_work "$right")"
ctrl_drag "$x" "$y" "$((x + 30))" "$((y - 12))"
for _ in $(seq 40); do [[ -n $(floats u work) ]] && break; sleep 0.05; done
float=$(floats u work)
check "a Ctrl+drag over the right pane floats one pane in the usual tmux" test "$(wc -w <<<"$float")" = 1
# the pane is 29 by 11 inside its border, which the drag spans at 31 by 13
read -r _ _ _ w h <<<"$(place "$float")"
check "of the size dragged" test "$w $h" = "29 11"
check "and no pane in the frame" test "$(frame_panes)" = "$was_frame"
u kill-pane -t "$float"

kill_floats() { floats u work | while read -r pane; do u kill-pane -t "$pane"; done; }
# released outside the right pane, the usual tmux still sees the drag end
ctrl_out() { # $1 what is at terminal point $2 $3
  local x y was
  was=$(frame_panes)
  read -r x y <<<"$(on_work "$right")"
  ctrl_drag "$x" "$y" "$2" "$3"
  # for `end-drag`, which the frame runs in the background
  sleep 0.3
  check "after a Ctrl+drag released over $1 the next click is a click" clicks "$left"
  # asserted once the click shows the frame has handled the release
  check "and the frame's panes are as they were" test "$(frame_panes)" = "$was"
  kill_floats
}
ctrl_out "a frame float" $(on_frame "$frame_float")
ctrl_out "the sidebar" $(on_frame "$sidebar")
ctrl_out "the sidebar's border" $border

# over the sidebar the frame keeps the gesture
was=$(layout) was_frame=$(frame_panes)
read -r x y <<<"$(on_frame "$sidebar")"
ctrl_drag "$x" "$y" "$((x + 30))" "$((y + 12))"
new_frame_floats() { floats f frame | grep -vx "$frame_float"; }
for _ in $(seq 40); do [[ -n $(new_frame_floats) ]] && break; sleep 0.05; done
check "a Ctrl+drag over the sidebar floats one pane in the frame" test "$(new_frame_floats | wc -l)" = 1
check "and none in the usual tmux" test "$(layout)" = "$was"
exit $fail
