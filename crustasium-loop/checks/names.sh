#!/usr/bin/env bash
# Check that no tracked file names the project, a command, a state directory or
# the repository by a name it had before it became crustasium, except where the
# compatibility links and the directory move name them.
#   names.sh   (no arguments)
# Searches what git tracks, leaving out .agents/ (the shared kit) and
# .efforts/crustasium/ (the slices that describe the rename); the files allowed
# to name an old name are listed in `allowed` below. Changes nothing.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
# where an old name is the point, by line. install.sh: its comments, the table
# of former names, the loop's and pi extension's old paths, and the directory
# move. bin/crustasium: install-host's lookup of a checkout through old links.
# The checks that exercise the links, the move and the lookup: lines that make
# or read a link, a state or config path, or the old extension name
allowed='^install\.sh:[0-9]+:(#|    crustasium[a-z-]*\) echo claude-|old_(loop|pi)=|.*(claude-sidebar-loop|move_into ))'
allowed+='|^bin/crustasium:[0-9]+:for name in crustasium-sessions crustasium claude-sessions claude-sidebar; do$'
allowed+='|^crustasium-loop/checks/(install|connect)\.sh:[0-9]+:.*(old_links=|claude-sidebar-loop|\) echo "\$repo|\.local/(bin|state)|state/|config/|agent-sidebar\.ts|legacy|left ~)'
allowed+='|^crustasium-loop/checks/names\.sh:'
old='claude-sidebar|claude-sessions|claude-session-state|claude-statusline|claude-tmux-status|agent-sidebar'
stray=$(git -C "$repo" grep -n -E "$old" -- . ':!.agents' ':!.efforts/crustasium' | grep -v -E "$allowed")
check "no tracked line outside the allowed ones names an old name" test -z "$stray"
[[ -z $stray ]] || printf '%s\n' "$stray" >&2
check "no file names the old repository" test -z "$(git -C "$repo" grep -n -E 'ArctusGT/agent-sidebar|share/agent-sidebar' -- . ':!.agents' ':!.efforts/crustasium' ':!crustasium-loop/checks/names.sh')"
exit $fail
