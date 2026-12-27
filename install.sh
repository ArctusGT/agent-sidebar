#!/usr/bin/env bash
# install.sh: put the Claude sessions sidebar in place for this host's role, as
# symlinks into the installed checkout, ~/.local/share/crustasium, at the paths
# the scripts call each other by, and on a workstation the loop built there as
# ~/.local/bin/crustasium-loop. Run from another checkout, `workstation`
# first installs that checkout's HEAD in the installed one, detached at that
# commit and fetched from the checkout's path, so nothing need be pushed; the
# installed checkout's origin is the working checkout's, where it has one, and
# an uncommitted edit is not installed. On a workstation nothing links into the
# checkout it ran from. Links that an earlier install made into another
# checkout are pointed at the installed one. The checkout `workstation` ran
# from is recorded in the installed one, in .git/crustasium-working-checkout,
# where `crustasium update` finds it again. A successful `workstation` removes
# the record of a failed update of this workstation. Run from the installed
# checkout, as `crustasium install-host` does on a remote, it installs what is
# checked out there. A host needs no checkout: `crustasium push` from a workstation
# puts on it what `host` links, as listed in `host-side`. Also points the
# checkout it ran from, and the installed one, at dev/githooks
# (core.hooksPath), which git never takes up from a pull: post-merge there
# removes an agent's worktree once merged.
#   install.sh host          a remote whose sessions a workstation's sidebar
#                            lists and opens: what `host-side` lists, each at
#                            the name it gives, xclip among them, a stand-in
#                            answering Claude Code's image paste from the
#                            workstation; a line there naming a command (the
#                            pi extension names pi) is linked only where that
#                            command is on the PATH or in ~/.local/bin
#   install.sh workstation   the host's part and the loop, plus ssh-tmux,
#                            ssh-tmux-clipboard, tmux-frame, tmux-mirror and
#                            tmux/tmux-frame.conf as ~/.tmux-frame.conf
# Needs jq, bash 5, tmux and curl (which the xclip stand-in runs) for both
# roles, and cargo 1.92, fzf 0.74 and perl for the workstation. Changes no
# link while one is missing, or while a target holds anything but its link
# into a checkout, or a checkout's core.hooksPath names somewhere else. The
# installed checkout is updated once the prerequisites are found, ahead of the
# links, and refused while it has uncommitted changes.
# Each command also gets its old name, kept for hosts that still call it, as a
# link to the same file, so a hook or key binding that still calls an old name
# runs the new command; the loop's old name links to the installed loop. The
# old state directories (claude-sessions and claude-sidebar) and the old
# config directory (claude-sidebar), where the new ones are absent, are moved into
# ${XDG_STATE_HOME:-~/.local/state}/crustasium and
# ${XDG_CONFIG_HOME:-~/.config}/crustasium; where a new one exists the old is
# left and the run says so. An old pi extension, agent-sidebar.ts, that links
# into a checkout is removed; any other file there is left.
# HOME chooses where things land, and XDG_STATE_HOME and XDG_CONFIG_HOME the
# state and config directories. GIT_CONFIG, if set, is where core.hooksPath is
# read and written. PATH is where the prerequisites are found, and where the
# command that a line of host-side names is looked for.
# Written for bash 3.2, macOS's own, so that it can name bash 5 as missing.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
repo=$(cd "$(dirname "$0")" && pwd -P)
bin=$HOME/.local/bin
share=$HOME/.local/share/crustasium

# each target and the file in this checkout it links to, side by side
targets=() sources=() old_targets=()
link() { targets+=("$1"); sources+=("$2"); }
# the old name of a command, if it has one
old_name_of() {
  case $1 in
    crustasium) echo claude-sidebar ;;
    crustasium-sessions) echo claude-sessions ;;
    crustasium-state) echo claude-session-state ;;
    crustasium-statusline) echo claude-statusline ;;
    crustasium-tmux-status) echo claude-tmux-status ;;
  esac
}
link_old_name() { # $1 command name, $2 its source
  local old
  old=$(old_name_of "$1")
  [[ -n $old ]] || return 0
  link "$bin/$old" "$2"
  old_targets+=("$bin/$old")
}
# what the workstation adds for the frame; a host's part is the list in
# host-side, read below
scripts=()
needs=(jq bash:5.0 tmux curl)
(( $# == 1 )) || { usage >&2; exit 2; }
case $1 in
  --help) usage; exit 0 ;;
  host) ;;
  workstation)
    scripts+=(ssh-tmux ssh-tmux-clipboard tmux-frame tmux-mirror)
    needs+=(cargo:1.92 fzf:0.74 perl)
    link "$HOME/.tmux-frame.conf" "$repo/tmux/tmux-frame.conf" ;;
  *) usage >&2; exit 2 ;;
esac
role=$1
while read -r source name only_with; do
  case $source in '' | '#'*) continue ;; esac
  # a third word is a command the file is of no use without; not named `needs`,
  # which is the list of prerequisites below; where it is looked for is in host-side
  if [[ -n $only_with ]] && ! PATH=$bin:$PATH command -v "$only_with" >/dev/null; then continue; fi
  # a name written `~/PATH` is PATH under HOME, the rest are in ~/.local/bin
  case $name in
    '~/'*) link "$HOME/${name#\~/}" "$repo/$source" ;;
    *) link "$bin/$name" "$repo/$source"; link_old_name "$name" "$repo/$source" ;;
  esac
done <"$repo/host-side"
for name in "${scripts[@]}"; do link "$bin/$name" "$repo/bin/$name"; done
old_loop=$bin/claude-sidebar-loop
old_pi=$HOME/.pi/agent/extensions/agent-sidebar.ts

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

hooks=$(git -C "$repo" config --get core.hooksPath)
hooks_foreign() { # whether this checkout's hooks are set to somewhere else
  [[ -n $hooks && $hooks != dev/githooks && $hooks != "$repo/dev/githooks" ]]
}

# a workstation run from a checkout other than the installed one installs this
# checkout's HEAD there, and carries on from the installed checkout's own
# install.sh. The installed checkout is made on first use, takes the commit by
# fetching it from this checkout's path, and keeps this checkout's origin, where
# it has one, so that a later fetch from there still works. Never returns: it
# exits the run, after the installed checkout's install.sh has done its work
hop_to_share() {
  local commit dirty origin
  if hooks_foreign; then
    echo "install.sh: this checkout's core.hooksPath is $hooks, not dev/githooks" >&2
    echo "install.sh: changed nothing; move those aside and run it again" >&2
    exit 1
  fi
  commit=$(git -C "$repo" rev-parse --verify -q 'HEAD^{commit}') ||
    { echo "install.sh: $repo has no commit to install" >&2; exit 1; }
  if [[ -e $share || -L $share ]]; then
    [[ -e $share/.git ]] || { echo "install.sh: $(shown "$share") is no git checkout; changed nothing" >&2; exit 1; }
    dirty=$(git --no-optional-locks -C "$share" status --porcelain)
    if [[ -n $dirty ]]; then
      echo "install.sh: $(shown "$share") has uncommitted changes; changed nothing" >&2
      printf '%s\n' "$dirty" >&2
      exit 1
    fi
  else
    origin=$(git -C "$repo" remote get-url origin 2>/dev/null)
    mkdir -p "$share" && git -C "$share" init -q || exit 1
    [[ -z $origin ]] || git -C "$share" remote add origin "$origin" || exit 1
  fi
  # a rerun at the same commit writes nothing in the installed checkout
  if [[ $(git -C "$share" rev-parse HEAD 2>/dev/null) != "$commit" ]]; then
    git -C "$share" fetch -q "$repo" "$commit" &&
      git -C "$share" checkout -q --detach "$commit" || { echo "install.sh: could not check out ${commit:0:9} in $(shown "$share")" >&2; exit 1; }
    echo "checkout $(shown "$share") at ${commit:0:9}"
  fi
  # where `crustasium update` finds this checkout again
  if [[ $(cat "$share/.git/crustasium-working-checkout" 2>/dev/null) != "$repo" ]]; then
    printf '%s\n' "$repo" >"$share/.git/crustasium-working-checkout" || exit 1
  fi
  "$share/install.sh" workstation || exit $?
  if [[ -z $hooks ]]; then
    git -C "$repo" config core.hooksPath dev/githooks || exit 1
    echo "set this checkout's core.hooksPath to dev/githooks"
  fi
  exit 0
}
[[ $role == workstation && ! $repo -ef $share ]] && hop_to_share

# prints the checkout of this project that file $1 is in: the repository
# nearest above it, when that repository holds install.sh and host-side. Prints
# nothing, and returns 1 when the file is in another project's repository
checkout_of() {
  local dir
  dir=$(dirname "$1")
  while [[ $dir != / && $dir != . ]]; do
    if [[ -e $dir/.git ]]; then
      [[ -f $dir/install.sh && -f $dir/host-side ]] && echo "$dir"
      return
    fi
    dir=$(dirname "$dir")
  done
  return 1
}

# a target holding anything but the link this would make is the host's own;
# todo holds the indices of the targets to link: those absent, and this
# checkout's own old links, which are re-pointed
taken=0 todo=()
is_old() { # $1 a target; whether it is a command's old name
  local old
  for old in ${old_targets[@]+"${old_targets[@]}"}; do [[ $old == "$1" ]] && return 0; done
  return 1
}
# whether path $1 is in a checkout an earlier install may have linked into: on
# a workstation any checkout of this project, on a host only this one
is_ours() {
  if [[ $role == workstation ]]; then [[ -n $(checkout_of "$1") ]]; else [[ $1 == "$repo"/* ]]; fi
}
for i in "${!targets[@]}"; do
  target=${targets[i]}
  if [[ -L $target ]]; then
    now=$(readlink "$target")
    [[ $now == "${sources[i]}" ]] && continue
    if is_ours "$now" && { is_old "$target" || [[ $role == workstation && $now == */"${sources[i]#"$repo"/}" ]]; }; then
      # an earlier install's link: to the file an old name was, now renamed, or
      # on a workstation to this file in another checkout, a working copy
      todo+=("$i")
    else
      echo "install.sh: $(shown "$target") links to $now, not this checkout" >&2; taken=1
    fi
  elif [[ -e $target ]]; then
    echo "install.sh: $(shown "$target") is a file of its own" >&2; taken=1
  else
    todo+=("$i")
  fi
done
# the loop is copied in place, over a real file such as cargo install left,
# but never through a link
if [[ $role == workstation && -L $bin/crustasium-loop ]]; then
  echo "install.sh: ~/.local/bin/crustasium-loop links to $(readlink "$bin/crustasium-loop"), where the loop is copied" >&2
  taken=1
fi
# the loop's old name is the copy an earlier install made, or a link to the new one
if [[ $role == workstation && -L $old_loop && $(readlink "$old_loop") != "$bin/crustasium-loop" ]]; then
  echo "install.sh: ~/.local/bin/claude-sidebar-loop links to $(readlink "$old_loop"), not to the loop" >&2
  taken=1
fi
# hooks set elsewhere are the host's own too
if hooks_foreign; then
  echo "install.sh: this checkout's core.hooksPath is $hooks, not dev/githooks" >&2
  taken=1
fi
(( taken )) && { echo "install.sh: no link changed; move those aside and run it again" >&2; exit 1; }

changed=0

# $1 an old directory, $2 the new directory it is merged into: copy $1's files
# into $2 and remove $1, never over a name $2 already holds. On a clash $1 is
# left as it is, the clash is named, and the function returns 1: a clash is
# not a failure. A copy that fails ends the run, as every write here does
merge_dir() {
  local old=$1 new=$2 name
  while IFS= read -r name; do
    if [[ -e $new/$name || -L $new/$name ]]; then
      echo "left $(shown "$old") in place: $(shown "$new") already holds $name"
      return 1
    fi
  done < <(ls -A "$old")
  cp -R "$old"/. "$new"/ && rm -rf "$old" || exit 1
}

# $1 the new directory, $2.. the old ones. Each old one that exists is moved
# into the new, or merged into it when an earlier one has already moved in; where
# the new directory existed when the run began, the old one is left and named.
# Done before anything is linked, so no hook runs the new commands over a
# directory that is not there yet
move_into() {
  local new=$1 old existed=0; shift
  [[ -e $new ]] && existed=1
  for old in "$@"; do
    [[ -d $old ]] || continue
    if (( existed )); then
      echo "left $(shown "$old") in place: $(shown "$new") exists"
      continue
    fi
    if [[ -d $new ]]; then
      merge_dir "$old" "$new" || continue
    else
      mkdir -p "$(dirname "$new")" && mv "$old" "$new" || exit 1
    fi
    echo "moved $(shown "$old") to $(shown "$new")"
    changed=1
  done
}
state=${XDG_STATE_HOME:-$HOME/.local/state}
config=${XDG_CONFIG_HOME:-$HOME/.config}
move_into "$state/crustasium" "$state/claude-sessions" "$state/claude-sidebar"
move_into "$config/crustasium" "$config/claude-sidebar"

mkdir -p "$bin"
if [[ $role == workstation ]]; then
  crate=$repo/crustasium-loop
  cargo build --quiet --locked --release --manifest-path "$crate/Cargo.toml" --target-dir "$crate/target" || exit 1
  built=$crate/target/release/crustasium-loop
  # cargo install would replace the loop on every run, built or not; a copy made
  # only when the build differs leaves a second run changing nothing. The copy is
  # renamed into place, so a running loop keeps the file it started from
  if ! cmp -s "$built" "$bin/crustasium-loop"; then
    cp "$built" "$bin/.crustasium-loop.new" &&
      mv -f "$bin/.crustasium-loop.new" "$bin/crustasium-loop" || exit 1
    echo "installed ~/.local/bin/crustasium-loop"
    changed=1
  fi
  # the loop's old name, for a caller that still uses it: a link to the loop
  if [[ ! -L $old_loop ]]; then
    ln -s "$bin/crustasium-loop" "$bin/.claude-sidebar-loop.new" &&
      mv -f "$bin/.claude-sidebar-loop.new" "$old_loop" || exit 1
    echo "linked ~/.local/bin/claude-sidebar-loop"
    changed=1
  fi
fi
# an old pi extension is removed where it links into a checkout of this project
# on a workstation, or into this checkout on a host
pi_target=$(readlink "$old_pi" 2>/dev/null)
if [[ -n $pi_target ]] && is_ours "$pi_target"; then
  rm -f "$old_pi" || exit 1
  echo "removed $(shown "$old_pi"): the extension is crustasium.ts now"
  changed=1
fi

for i in ${todo[@]+"${todo[@]}"}; do
  mkdir -p "$(dirname "${targets[i]}")" || exit 1
  [[ -L ${targets[i]} ]] && rm -f "${targets[i]}"
  ln -s "${sources[i]}" "${targets[i]}" || exit 1
  echo "linked $(shown "${targets[i]}")"
  changed=1
done
if [[ -z $hooks ]]; then
  git -C "$repo" config core.hooksPath dev/githooks || exit 1
  echo "set this checkout's core.hooksPath to dev/githooks"
  changed=1
fi
# an install that succeeds ends this workstation's failed `crustasium update`,
# as its heading shows it
failed=$state/crustasium/update/local
[[ $role != workstation || $(head -n 1 "$failed" 2>/dev/null) != failed ]] || rm -f "$failed"
(( changed )) || echo "install.sh: nothing to change"
