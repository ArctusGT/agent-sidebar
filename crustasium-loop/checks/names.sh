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
# where the old names are the point: the links and the move (install.sh), the
# lookup of a host's checkout by an old link (the install-host script), and
# the cases that exercise both
allowed='^(install\.sh|bin/crustasium|crustasium-loop/checks/(install|connect|names)\.sh):'
old='claude-sidebar|claude-sessions|claude-session-state|claude-statusline|claude-tmux-status|agent-sidebar'
stray=$(git -C "$repo" grep -n -E "$old" -- . ':!.agents' ':!.efforts/crustasium' | grep -v -E "$allowed")
check "no tracked file outside the allowed ones names an old name" test -z "$stray"
[[ -z $stray ]] || printf '%s\n' "$stray" >&2
# the allowed files name them only where a link or the move needs it: the
# repository's old URL and the old checkout directory are in none
check "no file names the old repository" test -z "$(git -C "$repo" grep -n -E 'ArctusGT/agent-sidebar|share/agent-sidebar' -- . ':!.agents' ':!.efforts/crustasium' ':!crustasium-loop/checks/names.sh')"
exit $fail
