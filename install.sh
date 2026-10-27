#!/usr/bin/env bash
# install.sh: put the Claude sessions sidebar in place for this host's role, as
# symlinks into this checkout at the paths the scripts call each other by, and
# the loop built from this checkout as ~/.local/bin/claude-sidebar-loop. A pull
# updates the scripts; running it again rebuilds the loop. Also points this
# checkout's git at dev/githooks (core.hooksPath), which git never takes up
# from a pull: post-merge there removes an agent's worktree once merged.
#   install.sh host          a remote whose sessions a workstation's sidebar
#                            lists and opens: claude-sessions,
#                            claude-session-state, claude-statusline,
#                            claude-tmux-status, claude-sidebar and the loop,
#                            ~/.local/bin/xclip, a stand-in answering
#                            Claude Code's image paste from the workstation,
#                            and the kit's .agents/bin/slice-view, which the
#                            frame's M-Space opens, here or over ssh
#   install.sh workstation   the host's part, plus ssh-tmux,
#                            ssh-tmux-clipboard, tmux-frame, tmux-mirror and
#                            tmux/tmux-frame.conf as ~/.tmux-frame.conf
# Needs jq, bash 5, tmux, cargo 1.92 and curl (which the xclip stand-in runs)
# for both roles, and fzf 0.74 and perl for the workstation. slice-view checks
# its own tools when it runs, so a host lacking them still installs. Changes
# nothing while one is missing, or while
# a target holds anything but its link into this checkout, or the checkout's
# core.hooksPath names somewhere else.
# HOME chooses where things land.
# Written for bash 3.2, macOS's own, so that it can name bash 5 as missing.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
repo=$(cd "$(dirname "$0")" && pwd -P)
bin=$HOME/.local/bin

# each target and the file in this checkout it links to, side by side
targets=() sources=()
link() { targets+=("$1"); sources+=("$2"); }
# a host's part, then what the workstation adds for the frame
scripts=(claude-sessions claude-session-state claude-statusline claude-tmux-status claude-sidebar)
needs=(jq bash:5.0 tmux cargo:1.92 curl)
(( $# == 1 )) || { usage >&2; exit 2; }
case $1 in
  --help) usage; exit 0 ;;
  host) ;;
  workstation)
    scripts+=(ssh-tmux ssh-tmux-clipboard tmux-frame tmux-mirror)
    needs+=(fzf:0.74 perl)
    link "$HOME/.tmux-frame.conf" "$repo/tmux/tmux-frame.conf" ;;
  *) usage >&2; exit 2 ;;
esac
role=$1
for name in "${scripts[@]}"; do link "$bin/$name" "$repo/bin/$name"; done
link "$bin/xclip" "$repo/bin/xclip-from-workstation"
link "$bin/slice-view" "$repo/.agents/bin/slice-view"

version_of() { # $1 a command; the first major.minor its --version prints
  "$1" --version 2>/dev/null | awk 'match($0, /[0-9]+\.[0-9]+/) {print substr($0, RSTART, RLENGTH); exit}'
}
at_least() { # $1 have, $2 least, each major.minor
  local have_major have_minor least_major least_minor
  IFS=. read -r have_major have_minor <<<"$1"
  IFS=. read -r least_major least_minor <<<"$2"
  (( have_major > least_major || (have_major == least_major && have_minor >= least_minor) ))
}

# each of needs, CMD or CMD:LEAST, that is not on PATH or whose --version
# reports a major.minor below LEAST
missing=()
for need in "${needs[@]}"; do
  IFS=: read -r cmd least <<<"$need"
  if ! command -v "$cmd" >/dev/null; then
    missing+=("$cmd")
  elif [[ $least ]]; then
    have=$(version_of "$cmd")
    at_least "${have:-0.0}" "$least" || missing+=("$cmd $least or later (found ${have:-no version})")
  fi
done
if (( ${#missing[@]} )); then
  for need in "${missing[@]}"; do echo "install.sh: $role needs $need" >&2; done
  echo "install.sh: changed nothing" >&2
  exit 1
fi

shown() { echo "~${1#"$HOME"}"; } # $1 a path under HOME, as ~/...

# a target holding anything but the link this would make is the host's own;
# todo holds the indices of the targets still absent
taken=0 todo=()
for i in "${!targets[@]}"; do
  target=${targets[i]}
  if [[ -L $target ]]; then
    now=$(readlink "$target")
    [[ $now == "${sources[i]}" ]] ||
      { echo "install.sh: $(shown "$target") links to $now, not this checkout" >&2; taken=1; }
  elif [[ -e $target ]]; then
    echo "install.sh: $(shown "$target") is a file of its own" >&2; taken=1
  else
    todo+=("$i")
  fi
done
# the loop is copied in place, over a real file such as cargo install left,
# but never through a link
if [[ -L $bin/claude-sidebar-loop ]]; then
  echo "install.sh: ~/.local/bin/claude-sidebar-loop links to $(readlink "$bin/claude-sidebar-loop"), where the loop is copied" >&2
  taken=1
fi
# hooks set elsewhere are the host's own too
hooks=$(git -C "$repo" config --get core.hooksPath)
if [[ -n $hooks && $hooks != dev/githooks && $hooks != "$repo/dev/githooks" ]]; then
  echo "install.sh: this checkout's core.hooksPath is $hooks, not dev/githooks" >&2
  taken=1
fi
(( taken )) && { echo "install.sh: changed nothing; move those aside and run it again" >&2; exit 1; }

crate=$repo/claude-sidebar-loop
cargo build --quiet --locked --release --manifest-path "$crate/Cargo.toml" --target-dir "$crate/target" || exit 1
changed=0
mkdir -p "$bin"
built=$crate/target/release/claude-sidebar-loop
# cargo install would replace the loop on every run, built or not; a copy made
# only when the build differs leaves a second run changing nothing. The copy is
# renamed into place, so a running loop keeps the file it started from
if ! cmp -s "$built" "$bin/claude-sidebar-loop"; then
  cp "$built" "$bin/.claude-sidebar-loop.new" &&
    mv -f "$bin/.claude-sidebar-loop.new" "$bin/claude-sidebar-loop" || exit 1
  echo "installed ~/.local/bin/claude-sidebar-loop"
  changed=1
fi

for i in "${todo[@]}"; do
  ln -s "${sources[i]}" "${targets[i]}" || exit 1
  echo "linked $(shown "${targets[i]}")"
  changed=1
done
if [[ -z $hooks ]]; then
  git -C "$repo" config core.hooksPath dev/githooks || exit 1
  echo "set this checkout's core.hooksPath to dev/githooks"
  changed=1
fi
(( changed )) || echo "install.sh: nothing to change"
