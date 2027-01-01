#!/usr/bin/env bash
# Check that no tracked file names the project, a command, a state directory or
# the repository by a name it had before it became crustasium, except where the
# compatibility links and the directory move name them.
#   names.sh   (no arguments)
# Searches what git tracks, leaving out .agents/ (the shared kit) and
# .efforts/crustasium/ (the slices that describe the rename); the lines allowed
# to name an old name are listed, by line, in `allowed` below. Changes nothing.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
repo=$(cd "$(dirname "$0")/../.." && pwd)
fail=0
check() { # $1 description, $2.. test
  local what=$1; shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; fail=1; fi
}
# where an old name is the point, by line. install.sh: its header comment (the
# comment lines before its first line of code), the table of former names, the
# loop's and the pi extension's old paths and their messages, and the directory
# move. bin/crustasium: install-host's lookup of a checkout through old links, and of
# a workstation by the loop's old name.
# The checks: the lines that make or read the old links, state and config paths
# and the old extension name, the stub host's old sidebar script and what it
# is asserted to run, and gather.rs's test tuple of the two names
allowed='^install\.sh:[0-9]+:(    crustasium[a-z-]*\) echo claude-|old_(loop|pi)=|pi_target=|  echo "install\.sh: ~/\.local/bin/claude-sidebar-loop links|move_into "\$(state|config)/crustasium"|.*\.claude-sidebar-loop\.new|    echo "linked ~/\.local/bin/claude-sidebar-loop")'
allowed+='|^bin/crustasium:[0-9]+:(  for name in crustasium-sessions crustasium claude-sessions claude-sidebar; do$|old_names=|if \[ -e "\$bin/crustasium-loop" \] \|\| \[ -e "\$bin/claude-sidebar-loop" \])'
allowed+='|^crustasium-loop/checks/(install|connect)\.sh:[0-9]+:.*(old_links="claude-|\) echo "\$repo/bin/crustasium|crustasium-loop claude-sidebar-loop"|\.local/bin/claude-sidebar-loop|\$legacy/bin/claude-|= claude-sidebar$|echo "claude-sidebar |= "claude-sidebar \$verb"|\.local/bin/claude-(sessions|sidebar)\b|\$(state|config)/claude-|left ~/\.(local/state|config)/claude-|agent-sidebar\.ts)'
allowed+='|^crustasium-loop/src/gather\.rs:[0-9]+:.*(\|\| cs=claude-sessions; |join\("claude-sessions"\)|\("claude-sessions", "old"\))'
allowed+='|^crustasium-loop/checks/names\.sh:'
old='claude-sidebar|claude-sessions|claude-session-state|claude-statusline|claude-tmux-status|agent-sidebar'
# install.sh's header ends at its first line that is not a comment
header=$(awk '!/^#/ {print NR - 1; exit}' "$repo/install.sh")
stray=$(git -C "$repo" grep -n -E "$old" -- . ':!.agents' ':!.efforts/crustasium' | grep -v -E "$allowed" |
  awk -F: -v header="$header" '!($1 == "install.sh" && $2 <= header)')
check "no tracked line outside the allowed ones names an old name" test -z "$stray"
[[ -z $stray ]] || printf '%s\n' "$stray" >&2
usual_conf_names_no_old_command() { # the usual tmux's config is present and holds no old name
  [[ -f $repo/tmux/tmux-sidebar.conf ]] && ! grep -qE "$old" "$repo/tmux/tmux-sidebar.conf"
}
check "the usual tmux's config names no old command" usual_conf_names_no_old_command
check "no file names the old repository" test -z "$(git -C "$repo" grep -n -E 'ArctusGT/agent-sidebar|share/agent-sidebar' -- . ':!.agents' ':!.efforts/crustasium' ':!crustasium-loop/checks/names.sh')"
exit $fail
