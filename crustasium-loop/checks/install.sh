#!/usr/bin/env bash
# Check the repo's install.sh, each case under a HOME of its own: what each role
# puts in place, a second run, a taken target, a core.hooksPath set elsewhere
# and a missing prerequisite. A workstation installs a checkout of its own
# under that HOME, ~/.local/share/crustasium, from this repo's HEAD (or from a
# scratch clone of it, where the case edits the working checkout), so a
# workstation case builds the loop afresh.
# Prints one ok or FAIL line per case.
#   install.sh   (no arguments)
# Changes nothing outside its temporary directory, where each case's git
# config is too (GIT_CONFIG); keeps the real CARGO_HOME and
# RUSTUP_HOME, so cargo finds its toolchain under the scratch HOME. TMPDIR
# chooses where that directory goes.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
source "$(dirname "$0")/lib.sh"
installer=$repo/install.sh
run=$(mktemp -d "${TMPDIR:-/tmp}/chkinstall.XXXXXX")
trap 'rm -rf "$run"' EXIT
export CARGO_HOME=${CARGO_HOME:-$HOME/.cargo} RUSTUP_HOME=${RUSTUP_HOME:-$HOME/.rustup}

old_links="claude-session-state claude-sessions claude-sidebar claude-statusline claude-tmux-status"
host_links="crustasium-state crustasium-sessions crustasium crustasium-statusline crustasium-tmux-status ask-strata xclip $old_links"
workstation_links="$host_links ssh-tmux ssh-tmux-clipboard tmux-frame tmux-mirror"

# install.sh $2.. under HOME=$run/$1, its output in $run/$1.out; the git
# config it reads and writes is $run/$1.gitconfig, not this checkout's
install_in() { # $1 case
  local home=$run/$1; shift
  mkdir -p "$home"
  HOME=$home XDG_STATE_HOME= XDG_CONFIG_HOME= GIT_CONFIG=$home.gitconfig "$installer" "$@" >"$home.out" 2>&1
}

# whether the case's git config points hooks at dev/githooks
hooks_set() { # $1 case
  [[ $(git config --file "$run/$1.gitconfig" core.hooksPath) == dev/githooks ]]
}

# the checkout HOME=$run/$1's links go into: its installed one on a workstation,
# this checkout on a host
root_of() { # $1 case
  # physical, as install.sh names the checkout it runs from, where TMPDIR is behind a link
  if [[ -d $run/$1/.local/share/crustasium ]]; then (cd "$run/$1/.local/share/crustasium" && pwd -P); else echo "$repo"; fi
}

# the file in the checkout $2 that ~/.local/bin/$1 links to
source_of() { # $1 name, $2 checkout
  local repo=$2
  case $1 in
    xclip) echo "$repo/bin/xclip-from-workstation" ;;
    claude-session-state) echo "$repo/bin/crustasium-state" ;;
    claude-sessions) echo "$repo/bin/crustasium-sessions" ;;
    claude-sidebar) echo "$repo/bin/crustasium" ;;
    claude-statusline) echo "$repo/bin/crustasium-statusline" ;;
    claude-tmux-status) echo "$repo/bin/crustasium-tmux-status" ;;
    *) echo "$repo/bin/$1" ;;
  esac
}

# whether HOME=$run/$1's ~/.local/bin holds links named $2, each pointing at its
# file in this checkout, and nothing else but the file $3 when one is given
links_exactly() { # $1 case, $2 names, $3 an extra file's name, or nothing
  local bin=$run/$1/.local/bin name
  [[ $(cd "$bin" && ls | tr '\n' ' ') == "$(printf '%s\n' $2 $3 | sort | tr '\n' ' ')" ]] || return 1
  for name in $2; do
    [[ -L $bin/$name && $(readlink "$bin/$name") == "$(source_of "$name" "$(root_of "$1")")" ]] || return 1
  done
}

# whether HOME=$run/$1 has the loop, built from this checkout, and it runs
loop_installed() { # $1 case
  local loop=$run/$1/.local/bin/crustasium-loop
  [[ ! -L $loop ]] && cmp -s "$loop" "$(root_of "$1")/crustasium-loop/target/release/crustasium-loop" && "$loop" --help >/dev/null 2>&1
}

# whether HOME=$run/$1's Claude skills directory holds the wrap and strata
# skills as links to their files in this checkout
skills_linked() { # $1 case
  [[ $(readlink "$run/$1/.claude/skills/wrap/SKILL.md") == "$(root_of "$1")/skills/wrap/SKILL.md" &&
     $(readlink "$run/$1/.claude/skills/strata/SKILL.md") == "$(root_of "$1")/skills/strata/SKILL.md" ]]
}

# whether HOME=$run/$1's ~/.$2 links to tmux/$2 in its checkout
config_linked() { # $1 case, $2 file in tmux/
  [[ $(readlink "$run/$1/.$2") == "$(root_of "$1")/tmux/$2" ]]
}

install_in host host
check "host: exits 0" test $? -eq 0
check "host: links its scripts and xclip, nothing else" links_exactly host "$host_links"
check "host: links the wrap and strata skills into the Claude skills directory" skills_linked host
check "host: builds and installs no loop" test ! -e "$run/host/.local/bin/crustasium-loop"
check "host: links the usual tmux's config" config_linked host tmux-sidebar.conf

# a tmux server of the check's own, started with no config of its own, that
# sources the file the host case linked, as a tmux config in that HOME would
usual=chkinstall
claim_server $usual
tmux_on $usual -f /dev/null new-session -d -s usual 'sleep 3600'
load_usual_config() { tmux_on $usual source-file "$run/host/.tmux-sidebar.conf"; }
usual_state() { tmux_on $usual list-keys; tmux_on $usual show-hooks -g; tmux_on $usual show-options -g; tmux_on $usual show-options -s; }
# the root table's binding of key $1 holds $2
bound() { # $1 key, $2 text
  tmux_on $usual list-keys -T root "$1" 2>/dev/null | grep -qF -- "$2"
}
check "host: a tmux server sources it" load_usual_config
check "it binds Option+Ctrl+drag's start to @drag_src" bound C-M-MouseDrag1Pane @drag_src
check "it binds Option+Ctrl+drag's end to swap-pane" bound C-M-MouseDragEnd1Pane swap-pane
for pair in "Left left" "Up up" "Down down"; do
  read -r arrow side <<<"$pair"
  check "it binds Cmd+$arrow to the sidebar's edge" bound "C-M-$arrow" "crustasium edge $side"
done
check "it binds Cmd+Right to the next pane" bound C-M-Right 'select-pane -R'
pins=(! @ '#' '$' % ^ '&' '*' '(')
for n in {1..9}; do
  key=${pins[n-1]}
  check "it binds Alt+Shift+$n to pin $n, as M-$key" bound "M-$key" "crustasium pin-shown $n"
  check "it binds Alt+Shift+$n to pin $n, as M-S-$n" bound "M-S-$n" "crustasium pin-shown $n"
done
for hook in client-session-changed session-window-changed; do
  check "its $hook hook kicks the sidebar" grep -q "^$hook\[11\] .*crustasium kick" <(tmux_on $usual show-hooks -g)
done
once=$(usual_state)
load_usual_config
loads_again_unchanged() { load_usual_config && [[ $(usual_state) == "$once" ]]; }
check "loading it again leaves the same state" loads_again_unchanged
tmux_on $usual kill-server

check "host: leaves the frame's config out" test ! -e "$run/host/.tmux-frame.conf" -a ! -L "$run/host/.tmux-frame.conf"
check "host: points the checkout's hooks at dev/githooks" hooks_set host

install_in ws workstation
check "workstation: exits 0" test $? -eq 0
check "workstation: links the host's links and the frame's scripts, nothing else" links_exactly ws "$workstation_links" "crustasium-loop claude-sidebar-loop"
check "workstation: links the wrap and strata skills into the Claude skills directory" skills_linked ws
check "workstation: installs the loop" loop_installed ws
check "workstation: the loop's old name links to the loop" test "$(readlink "$run/ws/.local/bin/claude-sidebar-loop")" = "$run/ws/.local/bin/crustasium-loop"
check "workstation: links the frame's config" config_linked ws tmux-frame.conf
check "workstation: links the usual tmux's config" config_linked ws tmux-sidebar.conf
check "workstation: points the checkout's hooks at dev/githooks" hooks_set ws

# the installed checkout of HOME=$run/$1: a git checkout detached at $2's HEAD
# whose origin is $2's, with nothing uncommitted
installed_at_head() { # $1 case, $2 checkout it was installed from
  local share=$run/$1/.local/share/crustasium
  [[ $(git -C "$share" rev-parse HEAD) == "$(git -C "$2" rev-parse HEAD)" ]] &&
    ! git -C "$share" symbolic-ref -q HEAD >/dev/null &&
    [[ $(git -C "$share" remote get-url origin 2>/dev/null) == "$(git -C "$2" remote get-url origin 2>/dev/null)" ]] &&
    [[ -z $(git -C "$share" status --porcelain) ]]
}
check "workstation: installs this checkout's HEAD in ~/.local/share/crustasium, detached, with its origin" installed_at_head ws "$repo"
check "workstation: no link points into the checkout it ran from" test -z "$(find "$run/ws" -type l -lname "$repo/*" -print)"

# a working checkout of its own, which a workstation installs from: links an
# earlier install made into it are moved to the installed checkout, an edit
# made there afterwards reaches nothing the links reach, and a rerun installs
# the commit, not the edit
work=$run/work
git clone -q "$repo" "$work" 2>/dev/null
install_in_work() { # $1 case, $2.. arguments
  local home=$run/$1; shift
  mkdir -p "$home"
  HOME=$home XDG_STATE_HOME= XDG_CONFIG_HOME= GIT_CONFIG=$home.gitconfig "$work/install.sh" "$@" >"$home.out" 2>&1
}
moves_links_out_of_working_checkout() { # $1 case
  local home=$run/$1 bin=$run/$1/.local/bin name
  mkdir -p "$bin" "$home/.claude/skills/wrap"
  for name in $host_links; do ln -s "$(source_of "$name" "$work")" "$bin/$name"; done
  ln -s "$work/skills/wrap/SKILL.md" "$home/.claude/skills/wrap/SKILL.md"
  ln -s "$work/tmux/tmux-frame.conf" "$home/.tmux-frame.conf"
  ln -s "$work/tmux/tmux-sidebar.conf" "$home/.tmux-sidebar.conf"
  install_in_work "$1" workstation &&
    links_exactly "$1" "$workstation_links" "crustasium-loop claude-sidebar-loop" &&
    skills_linked "$1" && config_linked "$1" tmux-frame.conf && config_linked "$1" tmux-sidebar.conf && loop_installed "$1" &&
    installed_at_head "$1" "$work" &&
    [[ -z $(find "$home" -type l -lname "$work/*" -print) ]]
}
check "workstation: links an earlier install made into a working checkout are moved to the installed one" moves_links_out_of_working_checkout moved-links

edit_in_working_checkout_reaches_nothing() { # $1 case, which moves_links_out_of_working_checkout ran
  local home=$run/$1 head
  head=$(git -C "$work" rev-parse HEAD)
  echo '# edited' >>"$work/bin/crustasium"
  cmp -s "$home/.local/bin/crustasium" <(git -C "$work" show "$head:bin/crustasium") &&
    install_in_work "$1" workstation &&
    cmp -s "$home/.local/bin/crustasium" <(git -C "$work" show "$head:bin/crustasium")
}
check "workstation: editing a tracked file in the working checkout changes nothing the links reach, a rerun included" edit_in_working_checkout_reaches_nothing moved-links
git -C "$work" checkout -q -- bin/crustasium 2>/dev/null

# the old pi extension, linked into the working checkout, is removed by the
# install that moves the links out of it
removes_old_extension_in_working_checkout() { # $1 case
  local dir=$run/$1/.pi/agent/extensions
  mkdir -p "$dir"
  ln -s "$work/pi/agent-sidebar.ts" "$dir/agent-sidebar.ts"
  install_in_work "$1" workstation && [[ ! -e $dir/agent-sidebar.ts && ! -L $dir/agent-sidebar.ts ]]
}
check "workstation: the old pi extension linked into a working checkout is removed" removes_old_extension_in_working_checkout pi-hop

# a commit only the working checkout has is installed without a push, and the
# installed checkout keeps the working one's origin
installs_unpushed_commit() { # $1 case
  local home=$run/$1 new
  git -C "$work" -c user.name=chk -c user.email=chk@example.invalid commit -q --allow-empty -m unpushed
  new=$(git -C "$work" rev-parse HEAD)
  install_in_work "$1" workstation &&
    [[ $(git -C "$home/.local/share/crustasium" rev-parse HEAD) == "$new" ]] &&
    installed_at_head "$1" "$work"
}
check "workstation: a commit that is not pushed is installed, at the working checkout's origin" installs_unpushed_commit moved-links

# run from the installed checkout itself, install.sh installs what is checked
# out there: the commit stays, and a second run changes nothing
runs_from_installed_checkout() { # $1 case
  local home=$run/$1 share=$run/$1/.local/share/crustasium before
  before=$(git -C "$share" rev-parse HEAD)
  HOME=$home XDG_STATE_HOME= XDG_CONFIG_HOME= GIT_CONFIG=$home.gitconfig "$share/install.sh" workstation >"$home.out" 2>&1 &&
    grep -q 'nothing to change' "$home.out" &&
    [[ $(git -C "$share" rev-parse HEAD) == "$before" ]]
}
check "workstation: run from the installed checkout, it keeps that commit and changes nothing" runs_from_installed_checkout moved-links

# an installed checkout with an uncommitted edit is named and left as it is
refuses_dirty_installed_checkout() { # $1 case
  local home=$run/$1 share=$run/$1/.local/share/crustasium
  echo edit >>"$share/README.md"
  ! install_in_work "$1" workstation &&
    grep -q 'has uncommitted changes' "$home.out" && [[ -n $(git -C "$share" status --porcelain) ]]
  local status=$?
  git -C "$share" checkout -q -- README.md 2>/dev/null
  return $status
}
check "workstation: an installed checkout with uncommitted changes is named and left alone" refuses_dirty_installed_checkout moved-links

# whether a second run under HOME=$run/$1 says nothing changed, and nothing
# under it was created, removed or written, but for the crate's whole target
# directory, where cargo touches files on every build
second_run_changes_nothing() { # $1 case, $2 role
  local home=$run/$1 before
  before=$(find "$home" | sort)
  touch "$run/stamp"
  sleep 1 # a filesystem with whole-second times would hide a write
  install_in "$1" "$2" || return 1
  grep -q 'nothing to change' "$home.out" &&
    [[ $(find "$home" | sort) == "$before" &&
       -z $(find "$home" -path '*/crustasium-loop/target' -prune -o -newer "$run/stamp" -print) ]]
}
check "host: a second run reports no change and changes nothing" second_run_changes_nothing host host
check "workstation: a second run reports no change and changes nothing" second_run_changes_nothing ws workstation

# whether workstation under HOME=$run/$1, with ~/.local/bin/$3 already taken
# by what $2 makes there, names it, exits non-zero and links nothing else (the
# installed checkout is made before the links are looked at)
refuses_taken_target() { # $1 case, $2 command that makes the taken target at its argument, $3 its name
  local home=$run/$1
  mkdir -p "$home/.local/bin"
  "$2" "$home/.local/bin/$3"
  ! install_in "$1" workstation &&
    grep -qF "~/.local/bin/$3" "$home.out" &&
    [[ $(cd "$home" && find . -path ./.local/share -prune -o -print | sort | tr '\n' ' ') == ". ./.local ./.local/bin ./.local/bin/$3 " ]] &&
    grep -q 'no link changed' "$home.out"
}
real_file() { echo mine >"$1"; }
foreign_link() { ln -s /usr/bin/true "$1"; }
check "a real file at one target is named, exit non-zero, nothing else created" refuses_taken_target real real_file crustasium-statusline
check "a symlink elsewhere at one target is named, exit non-zero, nothing else created" refuses_taken_target foreign foreign_link crustasium-statusline
check "a symlink where the loop is copied is named, exit non-zero, nothing else created" refuses_taken_target loop-link foreign_link crustasium-loop

# whether workstation under HOME=$run/$1, with the checkout's core.hooksPath
# already naming another directory, names it, exits non-zero, leaves HOME
# empty and the setting as it was
refuses_foreign_hooks() { # $1 case
  git config --file "$run/$1.gitconfig" core.hooksPath .husky
  ! install_in "$1" workstation &&
    grep -q 'core.hooksPath is .husky' "$run/$1.out" && [[ -z $(ls -A "$run/$1") ]] &&
    [[ $(git config --file "$run/$1.gitconfig" core.hooksPath) == .husky ]]
}
# a host's link into another checkout is the host's own: named, left
refuses_host_link_into_other_checkout() { # $1 case
  local home=$run/$1 bin=$run/$1/.local/bin
  mkdir -p "$bin"
  ln -s "$work/bin/crustasium-state" "$bin/crustasium-state"
  ! install_in "$1" host &&
    grep -qF "~/.local/bin/crustasium-state" "$home.out" &&
    [[ $(readlink "$bin/crustasium-state") == "$work/bin/crustasium-state" ]]
}
check "host: a link into another checkout is named and left" refuses_host_link_into_other_checkout host-other-link

check "a core.hooksPath set elsewhere is named, exit non-zero, nothing changed" refuses_foreign_hooks hooks

# an old-name link into a git repo that has an install.sh but is not this
# project (no host-side) is another program's, so it is named and left, not
# pointed at the installed checkout
refuses_link_into_unrelated_checkout() { # $1 case
  local home=$run/$1 other=$run/unrelated
  mkdir -p "$other/bin" "$home/.local/bin"
  git -C "$other" init -q
  : >"$other/install.sh"
  ln -s "$other/bin/claude-sidebar" "$home/.local/bin/claude-sidebar"
  ! install_in "$1" workstation &&
    grep -qF "~/.local/bin/claude-sidebar" "$home.out" &&
    [[ $(readlink "$home/.local/bin/claude-sidebar") == "$other/bin/claude-sidebar" ]]
}
check "an old-name link into an unrelated checkout holding an install.sh is named and left" refuses_link_into_unrelated_checkout unrelated

# whether HOME=$run/$1 holds exactly the entries $2, sorted and space-ended,
# leaving out the installed checkout and the directories above it
home_entries_are() { # $1 case, $2 entries
  [[ $(cd "$run/$1" && find . -path ./.local/share -prune -o -print | grep -vxE './.local(/share)?' | sort | tr '\n' ' ') == "$2" ]]
}

# a ~/.tmux-sidebar.conf linking into a directory that is no checkout, as a
# dotfiles package makes it, is the host's own: named with its target, nothing
# linked
refuses_own_usual_config() { # $1 case, $2 role
  local home=$run/$1
  mkdir -p "$home" "$run/dotfiles"
  echo mine >"$run/dotfiles/.tmux-sidebar.conf"
  ln -s "$run/dotfiles/.tmux-sidebar.conf" "$home/.tmux-sidebar.conf"
  ! install_in "$1" "$2" &&
    grep -qF "~/.tmux-sidebar.conf links to $run/dotfiles/.tmux-sidebar.conf" "$home.out" &&
    grep -q 'no link changed' "$home.out" &&
    home_entries_are "$1" ". ./.tmux-sidebar.conf " &&
    [[ $(readlink "$home/.tmux-sidebar.conf") == "$run/dotfiles/.tmux-sidebar.conf" ]]
}
check "host: a usual tmux config linking elsewhere is named with its target, nothing changed" refuses_own_usual_config own-usual-host host
check "workstation: a usual tmux config linking elsewhere is named with its target, nothing changed" refuses_own_usual_config own-usual-ws workstation

# whether host under HOME=$run/$1, with the checkout's core.hooksPath
# naming dev/githooks by its absolute path, installs and leaves the setting.
# Run as host: a workstation also runs the installed checkout's install.sh,
# which reads the same git config file (GIT_CONFIG) and finds there the working
# checkout's absolute path, not its own
accepts_absolute_hooks() { # $1 case
  git config --file "$run/$1.gitconfig" core.hooksPath "$repo/dev/githooks"
  install_in "$1" host &&
    [[ $(git config --file "$run/$1.gitconfig" core.hooksPath) == "$repo/dev/githooks" ]]
}
check "a core.hooksPath naming dev/githooks by its absolute path is accepted" accepts_absolute_hooks absolute-hooks

# whether host under HOME=$run/$1, with ~/.local/bin/strata already a link to
# another program (as on linux-ws), links ask-strata and leaves strata as it was
leaves_other_strata() { # $1 case
  local bin=$run/$1/.local/bin
  mkdir -p "$bin"
  ln -s /usr/bin/true "$bin/strata"
  install_in "$1" host &&
    [[ $(readlink "$bin/ask-strata") == "$repo/bin/ask-strata" && $(readlink "$bin/strata") == /usr/bin/true ]]
}
check "a strata link to another program is left alone, ask-strata is linked beside it" leaves_other_strata other-strata

# whether a second argument is refused with usage, exit 2, and HOME left empty
refuses_extra_argument() { # $1 case
  install_in "$1" host extra
  [[ $? == 2 ]] && grep -q 'install.sh host' "$run/$1.out" && [[ -z $(ls -A "$run/$1") ]]
}
check "a second argument prints usage, exits 2 and changes nothing" refuses_extra_argument extra

no_jq=$(path_without jq)
lacks_jq() ( PATH=$no_jq; ! command -v jq >/dev/null )

# whether $2 under HOME=$run/$1, with PATH lacking jq, names jq, exits
# non-zero and leaves HOME empty
names_missing_jq() { # $1 case, $2 role
  local home=$run/$1
  ( PATH=$no_jq; ! install_in "$1" "$2" ) &&
    grep -qw jq "$home.out" && [[ -z $(ls -A "$home") ]]
}
check "the PATH made for the next cases lacks jq" lacks_jq
check "host: with PATH lacking jq, names jq and links nothing" names_missing_jq nojq-host host
check "workstation: with PATH lacking jq, names jq and links nothing" names_missing_jq nojq-ws workstation

# whether host under HOME=$run/nocargo, with PATH lacking cargo, installs
no_cargo=$(path_without cargo)
installs_without_cargo() {
  ( PATH=$no_cargo; ! command -v cargo >/dev/null && install_in nocargo host )
}
check "host: with PATH lacking cargo, installs: it builds nothing" installs_without_cargo

# the pi extension: linked where pi is on the PATH, beside an extension another
# tool put there, which stays as it was; none where pi is not
no_pi=$(path_without pi)
mkdir -p "$run/stubpi"
printf '#!/bin/sh\nexit 0\n' >"$run/stubpi/pi"
chmod +x "$run/stubpi/pi"
extension_dir() { echo "$run/$1/.pi/agent/extensions"; } # $1 case

# install_in $1 host with pi off the PATH, which fails if pi is still found
install_without_pi() { # $1 case
  ( PATH=$no_pi; ! command -v pi >/dev/null && install_in "$1" host )
}

# whether host under HOME=$run/$1, with pi on the PATH and another tool's
# extension already in pi's extensions directory, links ours there and leaves
# the other one's bytes as they were
links_beside_another() { # $1 case
  local dir
  dir=$(extension_dir "$1")
  mkdir -p "$dir"
  echo 'export default function () {}' >"$dir/herdr-agent-state.ts"
  ( PATH=$run/stubpi:$no_pi; install_in "$1" host ) &&
    [[ $(readlink "$dir/crustasium.ts") == "$repo/pi/crustasium.ts" ]] &&
    [[ $(cat "$dir/herdr-agent-state.ts") == 'export default function () {}' ]] &&
    [[ $(ls "$dir" | tr '\n' ' ') == 'crustasium.ts herdr-agent-state.ts ' ]]
}
check "pi on the PATH: the extension is linked beside another tool's, which is unchanged" links_beside_another pi-host

# whether host under HOME=$run/$1, with pi only in ~/.local/bin, links the extension
links_with_pi_in_local_bin() { # $1 case
  mkdir -p "$run/$1/.local/bin"
  cp "$run/stubpi/pi" "$run/$1/.local/bin/pi"
  install_without_pi "$1" &&
    [[ $(readlink "$(extension_dir "$1")/crustasium.ts") == "$repo/pi/crustasium.ts" ]]
}
check "pi only in ~/.local/bin: the extension is linked" links_with_pi_in_local_bin pi-local-bin

# whether host under HOME=$run/$1, with no pi on the PATH, puts nothing in pi's directory
no_extension_without_pi() { # $1 case
  install_without_pi "$1" &&
    [[ ! -e $run/$1/.pi ]]
}
check "no pi on the PATH: nothing goes under ~/.pi" no_extension_without_pi no-pi-host

# each old command name runs the new command: a stub host's old names, called
# as a hook calls them, answer --help with the new command's own text
old_names_run_the_new() { # $1 case
  local bin=$run/$1/.local/bin old new
  for old in $old_links; do
    new=$(basename "$(source_of "$old" "$repo")")
    [[ $("$bin/$old" --help 2>&1) == "$("$bin/$new" --help 2>&1)" && -n $("$bin/$old" --help 2>&1) ]] || return 1
  done
}
check "host: each old command name runs the new command" old_names_run_the_new host

# an earlier install's links, to files this checkout no longer has under those
# names, are made to point at the new files
repoints_old_links() { # $1 case
  local bin=$run/$1/.local/bin name
  mkdir -p "$bin"
  for name in $old_links; do ln -s "$repo/bin/$name" "$bin/$name"; done
  install_in "$1" host && links_exactly "$1" "$host_links"
}
check "links an earlier install made to the old files are pointed at the new ones" repoints_old_links old-links

# the state and config directories of an earlier install, in a stub host: the
# recorded session, which a pane of the check's own tmux server (the default
# one under lib.sh's TMUX_TMPDIR, removed when the check ends) runs in, is
# listed by the old command name after the move, and the old directories are
# gone
tmux -f /dev/null new-session -d -s base 'sleep 3600'
pane=$(tmux list-panes -a -F '#{pane_id}' | head -1)
listed_by() { # $1 home, $2 command
  env -u TMUX HOME=$1 XDG_STATE_HOME= XDG_CONFIG_HOME= "$2" 2>/dev/null | jq -r .session_id 2>/dev/null
}
moves_old_directories() { # $1 case
  local home=$run/$1 state=$run/$1/.local/state config=$run/$1/.config
  mkdir -p "$state/claude-sessions" "$state/claude-sidebar" "$config/claude-sidebar"
  printf '{"session_id":"aaaaaaaa-0000-0000-0000-000000000001","pid":%d,"cwd":"/r/x","tmux_pane":"%s","entrypoint":"cli","state":"idle","since":%d}\n' \
    $$ "$pane" "$(date +%s)" >"$state/claude-sessions/aaaaaaaa-0000-0000-0000-000000000001.json"
  echo pins >"$state/claude-sidebar/pins"
  echo keys >"$config/claude-sidebar/keybindings"
  install_in "$1" host &&
    [[ ! -e $state/claude-sessions && ! -e $state/claude-sidebar && ! -e $config/claude-sidebar ]] &&
    [[ $(cat "$state/crustasium/pins") == pins && $(cat "$config/crustasium/keybindings") == keys ]] &&
    [[ $(listed_by "$home" "$home/.local/bin/claude-sessions") == aaaaaaaa-0000-0000-0000-000000000001 &&
       $(listed_by "$home" "$home/.local/bin/crustasium-sessions") == aaaaaaaa-0000-0000-0000-000000000001 ]]
}
check "old state and config directories are moved into the new ones, the recorded sessions still listed" moves_old_directories moved

# two old state directories holding a file of the same name: the second is left
# in place, named, and nothing of the first is overwritten
leaves_clashing_directory() { # $1 case
  local state=$run/$1/.local/state
  mkdir -p "$state/claude-sessions" "$state/claude-sidebar"
  echo first >"$state/claude-sessions/pins"
  echo second >"$state/claude-sidebar/pins"
  echo other >"$state/claude-sidebar/other"
  install_in "$1" host &&
    [[ $(cat "$state/crustasium/pins") == first && ! -e $state/crustasium/other ]] &&
    [[ $(cat "$state/claude-sidebar/pins") == second && -e $state/claude-sidebar/other ]] &&
    grep -q 'left ~/.local/state/claude-sidebar in place' "$run/$1.out"
}
check "a second old state directory that clashes with the first is left, not merged over it" leaves_clashing_directory clash

# where the new directories exist as well, the old are left, and the run says so
leaves_old_directories_beside_new() { # $1 case
  local state=$run/$1/.local/state config=$run/$1/.config
  mkdir -p "$state/claude-sessions" "$state/crustasium" "$config/claude-sidebar" "$config/crustasium"
  echo old >"$state/claude-sessions/x.json"
  install_in "$1" host &&
    [[ $(cat "$state/claude-sessions/x.json") == old && -d $config/claude-sidebar && ! -e $state/crustasium/x.json ]] &&
    grep -q 'left ~/.local/state/claude-sessions in place' "$run/$1.out" &&
    grep -q 'left ~/.config/claude-sidebar in place' "$run/$1.out"
}
check "old directories beside new ones are left in place, and named" leaves_old_directories_beside_new both-directories

# the old pi extension, a link into this checkout, is replaced by the new one;
# a link elsewhere and a file of its own at that name stay, and so does
# another tool's extension
replaces_old_extension() { # $1 case
  local dir
  dir=$(extension_dir "$1")
  mkdir -p "$dir"
  ln -s "$repo/pi/agent-sidebar.ts" "$dir/agent-sidebar.ts"
  echo 'export default function () {}' >"$dir/herdr-agent-state.ts"
  ( PATH=$run/stubpi:$no_pi; install_in "$1" host ) &&
    [[ ! -e $dir/agent-sidebar.ts && ! -L $dir/agent-sidebar.ts ]] &&
    [[ $(readlink "$dir/crustasium.ts") == "$repo/pi/crustasium.ts" ]] &&
    [[ $(cat "$dir/herdr-agent-state.ts") == 'export default function () {}' ]]
}
check "an old pi extension linking into this checkout is replaced by crustasium.ts" replaces_old_extension pi-old

# whether host under HOME=$run/$1, with the old extension name already taken by
# what $2 makes there, still has it as it was ($3 tests it) beside the new link
leaves_other_old_extension() { # $1 case, $2 command making the file at its argument, $3 test of the file
  local dir
  dir=$(extension_dir "$1")
  mkdir -p "$dir"
  "$2" "$dir/agent-sidebar.ts"
  ( PATH=$run/stubpi:$no_pi; install_in "$1" host ) &&
    "$3" "$dir/agent-sidebar.ts" &&
    [[ $(readlink "$dir/crustasium.ts") == "$repo/pi/crustasium.ts" ]]
}
own_extension() { echo mine >"$1"; }
is_own_extension() { [[ ! -L $1 && $(cat "$1") == mine ]]; }
is_foreign_link() { [[ $(readlink "$1") == /usr/bin/true ]]; }
check "a file of its own at the old extension name is left alone" leaves_other_old_extension pi-own-file own_extension is_own_extension
check "a link elsewhere at the old extension name is left alone" leaves_other_old_extension pi-other-link foreign_link is_foreign_link
# on a workstation, the old name linked to any file of a working checkout is removed
removes_other_file_in_working_checkout() { # $1 case
  local dir=$run/$1/.pi/agent/extensions
  mkdir -p "$dir"
  ln -s "$work/pi/crustasium.ts" "$dir/agent-sidebar.ts"
  install_in_work "$1" workstation && [[ ! -e $dir/agent-sidebar.ts && ! -L $dir/agent-sidebar.ts ]]
}
check "workstation: the old pi extension name linked to any file of a working checkout is removed" removes_other_file_in_working_checkout pi-hop-other

exit $fail
