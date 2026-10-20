#!/usr/bin/env bash
# Check the repo's install.sh for each role, with HOME a directory of its own
# per case: what each role puts in place, prints one ok or FAIL line per case.
#   install.sh   (no arguments)
# Builds the loop into the crate's target/, as the installer does. Changes
# nothing outside its temporary directory; keeps the real CARGO_HOME and
# RUSTUP_HOME, so cargo finds its toolchain under the scratch HOME.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
source "$(dirname "$0")/lib.sh"
installer=$repo/install.sh
run=$(mktemp -d "${TMPDIR:-/tmp}/chkinstall.XXXXXX")
trap 'rm -rf "$run"' EXIT
export CARGO_HOME=${CARGO_HOME:-$HOME/.cargo} RUSTUP_HOME=${RUSTUP_HOME:-$HOME/.rustup}

hook_side="claude-session-state claude-sessions claude-sidebar claude-statusline claude-tmux-status"
all_scripts="claude-session-state claude-sessions claude-sidebar claude-statusline claude-tmux-status ssh-tmux tmux-frame tmux-mirror"

# install.sh $2.. under HOME=$run/$1, its output in $run/$1.out
install_in() { # $1 case
  local home=$run/$1; shift
  mkdir -p "$home"
  HOME=$home "$installer" "$@" >"$home.out" 2>&1
}

# whether HOME=$run/$1's ~/.local/bin holds links named $2 (and the loop), each
# pointing at this checkout's bin/
links_exactly() { # $1 case, $2 names
  local bin=$run/$1/.local/bin name
  [[ $(cd "$bin" && ls | tr '\n' ' ') == "$(printf '%s\n' $2 claude-sidebar-loop | sort | tr '\n' ' ')" ]] || return 1
  for name in $2; do
    [[ -L $bin/$name && $(readlink "$bin/$name") == "$repo/bin/$name" ]] || return 1
  done
}

# whether HOME=$run/$1 has the loop, built from this checkout, and it runs
loop_installed() { # $1 case
  local loop=$run/$1/.local/bin/claude-sidebar-loop
  [[ ! -L $loop ]] && cmp -s "$loop" "$crate/target/release/claude-sidebar-loop" && "$loop" --help >/dev/null 2>&1
}

frame_config_linked() { # $1 case
  [[ $(readlink "$run/$1/.tmux-frame.conf") == "$repo/tmux/tmux-frame.conf" ]]
}

install_in host host
check "host: exits 0" test $? -eq 0
check "host: links the four hook-side scripts and claude-sidebar, nothing else" links_exactly host "$hook_side"
check "host: installs the loop" loop_installed host
check "host: leaves the frame's config out" test ! -e "$run/host/.tmux-frame.conf" -a ! -L "$run/host/.tmux-frame.conf"

install_in ws workstation
check "workstation: exits 0" test $? -eq 0
check "workstation: links all eight scripts" links_exactly ws "$all_scripts"
check "workstation: installs the loop" loop_installed ws
check "workstation: links the frame's config" frame_config_linked ws

exit $fail
