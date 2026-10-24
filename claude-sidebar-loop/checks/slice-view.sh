#!/usr/bin/env bash
# Check `claude-sidebar slice-view`, the frame's M-v, against a sidebar's rows
# written by hand: it opens the view on the repo of the session on show, and
# says so where no session is on show, where the one on show is on another
# host and where it is in no repo.
# Prints one ok or FAIL line per case.
#   slice-view.sh   (SIDEBAR chooses the script, as in lib.sh)
# Runs the script under a scratch TMPDIR and HOME, whose
# ~/.local/bin/slice-view prints the project it is given; touches no tmux.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
# lib.sh builds the loop where BINARY is unset; this check runs no gather
BINARY=${BINARY:-/bin/true}
source "$(dirname "$0")/lib.sh"
run=$(mktemp -d "${TMPDIR:-/tmp}/chkview.XXXXXX")
trap 'rm -rf "$run"' EXIT
mkdir -p "$run/claude-sidebar" "$run/home/.local/bin"
printf '#!/bin/sh\necho "view on $1"\n' >"$run/home/.local/bin/slice-view"
chmod +x "$run/home/.local/bin/slice-view"

# the sidebar's rows, one item per argument, each of tab fields: ssh host,
# pane, relay, session id, entry number, on show, repo, display
rows() { printf '%s\0' "$@" >"$run/claude-sidebar/rows.0"; }
item() { local IFS=$'\t'; echo "$*"; }

# what the float shows, its key read from nothing
float() { TMPDIR=$run HOME=$run/home "$SIDEBAR" slice-view </dev/null 2>&1; }
says() { [[ $(float) == "$1"* ]]; }

rows "$(item '' %1 '' a 1 '' '~/one' one)" "$(item '' %2 '' b 2 1 '~/two repo' two)"
check "opens the view on the repo of the session on show" says "view on $run/home/two repo"

rows "$(item '' %1 '' a 1 '' '~/one' one)"
check "with no session on show, says so" says "slice-view: no agent session on show"

rows "$(item '' '' '' '' '' '' '' local)" "$(item remote-1 %5 remote-1 c 1 1 '~/r' r)"
check "with a session of another host on show, names the host" \
  says "slice-view: the agent session on show is on remote-1, and slice-view reads only this host"

rows "$(item '' %1 '' a 1 1 '' a)"
check "with a session in no repo on show, says so" says "slice-view: the agent session on show is in no repo"

exit ${fail:-0}
