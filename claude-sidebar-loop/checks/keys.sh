#!/usr/bin/env bash
# Check the keybindings file: with none, the frame's root bindings and the
# sidebar's fzf binds are today's; a file moving the entry jumps leaves
# M-1..M-9 unbound and binds the new keys; a bad line is logged by its number
# and the rest applies; a reload of the frame's config follows the file; a
# running sidebar's fzf takes the file's keys, and survives a bad one.
#   keys.sh       (SIDEBAR and BINARY choose what runs, as in lib.sh)
# A throwaway tmux server, -L chkkeys, loads the repo's tmux/tmux-frame.conf
# under a HOME of its own, whose ~/.local/bin/claude-sidebar is SIDEBAR, and
# whose ~/.config/claude-sidebar/keybindings the check writes. "Bound" is
# `list-keys -T root` of that server; the log is the one in its own TMPDIR.
# Changes nothing outside its temporary directory; kills only its own server.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
claim_server chkkeys
scratch chkkeys
cleanup() { tmux_on chkkeys kill-server 2>/dev/null; kill $live 2>/dev/null; rm -rf "$run"; }
trap cleanup EXIT
conf=$repo/tmux/tmux-frame.conf
keys_file=$run/home/.config/claude-sidebar/keybindings
log=$run/claude-sidebar.log
mkdir -p "$run/home/.local/bin" "${keys_file%/*}"
ln -s "$SIDEBAR" "$run/home/.local/bin/claude-sidebar"

# today's bindings the file covers, as the frame's conf bound them
read -r -d '' today <<'TODAY'
bind-key  -T root M-Space                   display-popup -E -h "85%" -w "90%" "\~/.local/bin/claude-sidebar slice-view"
bind-key  -T root M-0                       run-shell -b "\~/.local/bin/claude-sidebar pick 0"
bind-key  -T root M-1                       run-shell -b "\~/.local/bin/claude-sidebar pick 1"
bind-key  -T root M-2                       run-shell -b "\~/.local/bin/claude-sidebar pick 2"
bind-key  -T root M-3                       run-shell -b "\~/.local/bin/claude-sidebar pick 3"
bind-key  -T root M-4                       run-shell -b "\~/.local/bin/claude-sidebar pick 4"
bind-key  -T root M-5                       run-shell -b "\~/.local/bin/claude-sidebar pick 5"
bind-key  -T root M-6                       run-shell -b "\~/.local/bin/claude-sidebar pick 6"
bind-key  -T root M-7                       run-shell -b "\~/.local/bin/claude-sidebar pick 7"
bind-key  -T root M-8                       run-shell -b "\~/.local/bin/claude-sidebar pick 8"
bind-key  -T root M-9                       run-shell -b "\~/.local/bin/claude-sidebar pick 9"
bind-key  -T root M-s                       if-shell -F "#{@claude_sidebar}" "select-pane -t \"{right}\"" "select-pane -t \"{left}\""
bind-key  -T root M-w                       if-shell -F "#{pane_floating_flag}" kill-pane { if-shell -F "#{@frame_main}" { run-shell -b "\~/.local/bin/claude-sidebar close-pane" } }
bind-key  -T root C-M-Up                    if-shell -F "#{@claude_sidebar}" "send-keys Up" "send-keys C-M-Up"
bind-key  -T root C-M-Down                  if-shell -F "#{@claude_sidebar}" "send-keys Down" "send-keys C-M-Down"
bind-key  -T root C-M-Left                  if-shell -F "#{!:#{@claude_sidebar}}" "send-keys C-M-Left"
bind-key  -T root C-M-Right                 if-shell -F "#{@claude_sidebar}" "send-keys Enter" "send-keys C-M-Right"
TODAY

# the sidebar's fzf binds as the script spelt them, each key list, then its action, in the order of `key_actions`
read -r -d '' today_fzf <<'TODAY'
enter,left-click:execute-silent(SELF jump {1} {2} {3} {4})+clear-query
alt-n:execute-silent(SELF new {1} {3})
alt-o:execute(SELF pick-repo {1} {3})
esc,ctrl-c,ctrl-g,ctrl-q:clear-query
TODAY

# the frame's server, as the sidebar's environment has it
frame_tmux() {
  env -u TMUX -u TMUX_PANE -u XDG_CONFIG_HOME PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" \
    "$real_tmux" -L chkkeys "$@"
}
# a new frame server loading the conf, once the file holds $1 (none if empty)
start_frame() {
  tmux_on chkkeys kill-server 2>/dev/null
  rm -f "$log" "$keys_file"
  [[ -z $1 ]] || printf '%s\n' "$1" >"$keys_file"
  frame_tmux -f "$conf" new-session -d -s frame -x 100 -y 30 'sleep 3600'
  settled
}
# the keys applied: @frame_keys set, which the apply does last
settled() {
  for _ in $(seq 100); do
    [[ -n $(tmux_on chkkeys show -gqv @frame_keys) ]] && return 0
    sleep 0.05
  done
  return 1
}
# every M- or C-M- key of the root table but the mouse's. list-keys quotes a
# key tmux would read as something else (`M-#`, `M-$`), which is taken off
bound() { tmux_on chkkeys list-keys -T root | grep -E ' "?(C-M|M)-[^ ]+ ' | grep -v Mouse | sed -E 's/^(bind-key +-T root) "([^ ]+)"/\1 \2/'; }
# the lines of `bound` that are not a hotkey's
bound_but_pin_shown() { bound | grep -v 'pin-shown'; }
is() { [[ $1 == "$2" ]]; }
fzf_binds() { in_scratch "$SIDEBAR" keys fzf; }
has() { grep -q -- "$2" <<<"$1"; }
logged() { cat "$log" 2>/dev/null; }

start_frame ""
check "no file: the frame binds today's keys" is "$(bound_but_pin_shown)" "$today"
check "no file: nothing is logged" is "$(logged)" ""
# the table's rows, from the script itself: what each consumer binds by default
table() { awk '/^key_actions=/ {f = 1; next} f && /^TABLE/ {exit} f && !/^key_actions/' "$SIDEBAR" | awk -F'\t' -v c="$1" '$2 == c {print $3}' | tr '\n' ' '; }
check "no file: the frame binds each key of the table, and no other" \
  is "$(tmux_on chkkeys show -gqv @frame_keys | tr ' ' '\n' | sort | tr '\n' ' ')" "$(table frame | tr -s ', ' '\n' | sort | tr '\n' ' ')"
# each of a hotkey's three names, the US shifted character among them, runs pin-shown
chars=') ! @ # $ % ^ & * ('
b=$(bound)
for i in $(seq 0 9); do
  c=$(cut -d' ' -f"$((i + 1))" <<<"$chars")
  for k in "M-$c" "M-S-$i" "M-S-$c"; do
    check "no file: pressing $k runs pin-shown $i" is "$(awk -v k="$k" '$4 == k {print $(NF-1), $NF}' <<<"$b")" "pin-shown $i\""
  done
done
check "no file: the sidebar binds each key of the table" \
  is "$(fzf_binds | cut -d: -f1 | tr -s ', ' '\n' | sort | tr '\n' ' ')" "$(table fzf | tr -s ', ' '\n' | sort | tr '\n' ' ')"

start_frame "# the entry jumps, one key row up, and the close-pane action out of their way
jump-1 M-q
jump-2 M-w
jump-3 M-e
jump-4 M-r
jump-5 M-t
jump-6 M-y
jump-7 M-u
jump-8 M-i
jump-9 M-o
close-pane M-p"
b=$(bound)
check "moved jumps: M-1..M-9 are unbound" is "$(grep -cE ' M-[1-9] ' <<<"$b")" 0
check "moved jumps: M-q jumps to 1 and M-o to 9" has "$b" 'M-q .*pick 1"$'
check "moved jumps: M-o jumps to 9" has "$b" 'M-o .*pick 9"$'
check "moved jumps: M-s is still bound" has "$b" ' M-s '
check "moved jumps: nothing is logged" is "$(logged)" ""

start_frame "# line 1
jump-1 M-q
bogus M-z
jump-3 M-q
jump-2
sidebar-toggle M-zz
jump-4 M-4 extra
cursor-up C-M-Up
cursor-down C-M-Down,M-x"
b=$(bound)
check "bad lines: the good one applies" has "$b" 'M-q .*pick 1"$'
check "bad lines: the rest keep their defaults" has "$b" 'M-3 .*pick 3"$'
check "bad lines: an unknown action is logged by line" has "$(logged)" 'keybindings:3: .*bogus'
check "bad lines: a key given twice is logged by line" has "$(logged)" 'keybindings:4: .*M-q'
check "bad lines: a missing key is logged by line" has "$(logged)" 'keybindings:5: '
check "bad lines: an invalid key is logged by line" has "$(logged)" 'keybindings:6: .*M-zz'
check "bad lines: an extra word is logged by line" has "$(logged)" 'keybindings:7: '
check "two keys: a frame action with two keys binds the first" has "$b" 'C-M-Down .*send-keys Down'
check "two keys: and the second" has "$b" ' M-x .*send-keys Down'
check "bad lines: the good lines are not logged" is "$(grep -cE 'keybindings:(2|8|9):' <<<"$(logged)")" 0
check "bad lines: the invalid key leaves its action on its default" has "$b" 'M-s .*select-pane'

# swapping two keys: a default another line takes is not bound twice
start_frame "jump-1 M-2
jump-2 M-1"
b=$(bound)
check "swapped jumps: M-1 jumps to 2" has "$b" 'M-1 .*pick 2"$'
check "swapped jumps: M-2 jumps to 1" has "$b" 'M-2 .*pick 1"$'
check "swapped jumps: nothing is logged" is "$(logged)" ""

# a default another line takes goes to that line, and is logged
start_frame "jump-1 M-2"
b=$(bound)
check "taken default: M-2 jumps to 1" has "$b" 'M-2 .*pick 1"$'
check "taken default: jump-2 is unbound, and logged by the taking line" has "$(logged)" 'keybindings:1: .*jump-2'
check "taken default: M-3 is still bound" has "$b" 'M-3 .*pick 3"$'

# source the conf again, and wait for the keys it applies: @frame_keys changing
reload() {
  local before
  before=$(tmux_on chkkeys show -gqv @frame_keys)
  frame_tmux source-file "$conf"
  for _ in $(seq 100); do
    [[ $(tmux_on chkkeys show -gqv @frame_keys) != "$before" ]] && return 0
    sleep 0.05
  done
  return 1
}

# a reload of the config follows the file, and drops what it bound before
start_frame "jump-1 M-q"
printf 'jump-1 M-w\n' >"$keys_file"
reload
b=$(bound)
check "reload: the new key jumps" has "$b" 'M-w .*pick 1"$'
check "reload: the old key is unbound" is "$(grep -c ' M-q ' <<<"$b")" 0
check "reload: the default of the moved action is unbound" is "$(grep -cE ' M-1 .*pick 1' <<<"$b")" 0
rm -f "$keys_file"
reload
check "reload with the file gone: today's keys again" is "$(bound_but_pin_shown)" "$today"

# the sidebar's fzf binds
rm -f "$keys_file"
check "no file: the sidebar's fzf binds are today's" is "$(fzf_binds)" "${today_fzf//SELF/$SIDEBAR}"
printf 'new-session alt-x\njump enter,left-click\nclear-query esc\npick-repo nope-key\njump\nbogus alt-z\npick-repo load\n' >"$keys_file"
rm -f "$log"
out=$(fzf_binds)
check "a file: new-session moves" has "$out" '^alt-x:execute-silent('
check "a file: alt-n is unbound" is "$(grep -c '^alt-n' <<<"$out")" 0
check "a file: clear-query takes Esc alone" has "$out" '^esc:clear-query$'
check "a file: an invalid fzf key leaves its action on its default" has "$out" '^alt-o:execute('
check "a file: an invalid fzf key is logged by line" has "$(logged)" 'keybindings:4: .*nope-key'
check "a file: a missing fzf key is logged by line" has "$(logged)" 'keybindings:5: '
check "a file: an fzf event is not a key, and is logged by line" has "$(logged)" 'keybindings:7: .*load'
check "a file: an fzf event is not bound" is "$(grep -c '^load:' <<<"$out")" 0
check "a file: an unknown action is left to the frame's log" is "$(grep -c bogus <<<"$(logged)")" 0

# a running sidebar: the file's keys reach its fzf, and a bad line does not stop it
start_frame ""
printf 'new-session alt-x\npick-repo nope-key\n' >"$keys_file"
pane=$(tmux_on chkkeys new-session -d -P -F '#{pane_id}' -s side -x 44 -y 30 \
  "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS=/dev/null '$SIDEBAR'")
sleep 2
args=$(pgrep -f "fzf --read0" | while read -r p; do ps -o command= -p "$p"; done | grep "$run/")
check "sidebar: fzf takes the moved key" has "$args" 'alt-x:execute'
check "sidebar: fzf still lives with an invalid key in the file" has "$args" 'alt-o:execute'
exit $fail
