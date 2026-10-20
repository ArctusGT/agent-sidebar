#!/usr/bin/env bash
# install.sh: put the Claude sessions sidebar in place for this host's role, as
# symlinks into this checkout at the paths the scripts call each other by, and
# the loop built from this checkout as ~/.local/bin/claude-sidebar-loop. A pull
# updates the scripts; running it again rebuilds the loop.
#   install.sh host          a remote whose sessions a workstation's sidebar
#                            lists and opens: claude-sessions,
#                            claude-session-state, claude-statusline,
#                            claude-tmux-status, claude-sidebar and the loop
#   install.sh workstation   everything: every script in bin/, the loop, and
#                            tmux/tmux-frame.conf as ~/.tmux-frame.conf
# HOME chooses where things land.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
repo=$(cd "$(dirname "$0")" && pwd -P)
bin=$HOME/.local/bin

# each target and the file in this checkout it links to, side by side
targets=() sources=()
link() { targets+=("$1"); sources+=("$2"); }
case $1 in
  host)
    for name in claude-sessions claude-session-state claude-statusline claude-tmux-status claude-sidebar; do
      link "$bin/$name" "$repo/bin/$name"
    done ;;
  workstation)
    for script in "$repo"/bin/*; do link "$bin/${script##*/}" "$script"; done
    link "$HOME/.tmux-frame.conf" "$repo/tmux/tmux-frame.conf" ;;
  *) usage >&2; exit 2 ;;
esac

shown() { echo "~${1#"$HOME"}"; } # $1 a path under HOME, as ~/...

# a target holding anything but the link this would make is the host's own
taken=0
for i in "${!targets[@]}"; do
  if [[ -L ${targets[i]} ]]; then
    [[ $(readlink "${targets[i]}") == "${sources[i]}" ]] && continue
    echo "install.sh: $(shown "${targets[i]}") links to $(readlink "${targets[i]}"), not this checkout" >&2
  elif [[ -e ${targets[i]} ]]; then
    echo "install.sh: $(shown "${targets[i]}") is a file of its own" >&2
  else
    continue
  fi
  taken=1
done
(( taken )) && { echo "install.sh: changed nothing; move those aside and run it again" >&2; exit 1; }

crate=$repo/claude-sidebar-loop
cargo build --quiet --locked --release --manifest-path "$crate/Cargo.toml" --target-dir "$crate/target" || exit 1
changed=0
mkdir -p "$bin"
built=$crate/target/release/claude-sidebar-loop
# cargo install would replace the loop on every run, built or not; a copy made
# only when the build differs leaves a second run changing nothing. A new file
# renamed into place, so a running loop keeps its own
if ! cmp -s "$built" "$bin/claude-sidebar-loop"; then
  cp "$built" "$bin/.claude-sidebar-loop.new"
  mv -f "$bin/.claude-sidebar-loop.new" "$bin/claude-sidebar-loop"
  echo "installed ~/.local/bin/claude-sidebar-loop"
  changed=1
fi

for i in "${!targets[@]}"; do
  [[ -L ${targets[i]} ]] && continue
  ln -s "${sources[i]}" "${targets[i]}"
  echo "linked $(shown "${targets[i]}")"
  changed=1
done
(( changed )) || echo "install.sh: nothing to change"
