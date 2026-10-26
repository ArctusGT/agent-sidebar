#!/usr/bin/env bash
# Check `claude-sidebar slice-view`, the frame's M-Space, against a sidebar's rows
# written by hand: it opens the view on the repo of the session on show, on
# its host over ssh where that is another, and says so where no session is on
# show and where the one on show is in no repo.
# Prints one ok or FAIL line per case.
#   slice-view.sh   (SIDEBAR chooses the script, as in lib.sh)
# Runs the script under a scratch TMPDIR and HOME, whose
# ~/.local/bin/slice-view prints the project it is given, with an `ssh` on
# PATH that runs its command line in sh under a HOME standing in for the
# host's; touches no tmux and reaches no host.
[[ $1 == --help ]] && { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }
# lib.sh builds the loop where BINARY is unset; this check runs no gather
BINARY=${BINARY:-/bin/true}
source "$(dirname "$0")/lib.sh"
run=$(mktemp -d "${TMPDIR:-/tmp}/chkview.XXXXXX")
trap 'rm -rf "$run"' EXIT
mkdir -p "$run/claude-sidebar" "$run/home/.local/bin"
printf '#!/bin/sh\necho "view on $1"\n' >"$run/home/.local/bin/slice-view"
chmod +x "$run/home/.local/bin/slice-view"

# the host: its own HOME, whose slice-view prints the project it is given, or,
# where a file `lacking` is beside it, fails as the view does on a missing tool
mkdir -p "$run/host/.local/bin" "$run/bin"
cat >"$run/host/.local/bin/slice-view" <<'VIEW'
#!/bin/sh
[ -e "$HOME/lacking" ] && { echo "slice-view: needs fzf 0.74 or later, found 0.58" >&2; exit 1; }
echo "view on $1 at the host"
VIEW
chmod +x "$run/host/.local/bin/slice-view"
# ssh's options are dropped but for -t, which a view in the float needs; what
# it prints starts with the host and whether -t was given. The host's PATH is
# the stub's, less the workstation's ~/.local/bin, so only the command line
# can put the host's first
cat >"$run/bin/ssh" <<SSH
#!/usr/bin/env bash
tty=
while [[ \$1 == -* ]]; do
  case \$1 in -t) tty='with a tty' ;; -o) shift ;; esac
  shift
done
printf '%s%s: ' "\$1" "\${tty:+ \$tty}"
shift
HOME=$run/host PATH=/usr/bin:/bin sh -c "\$*"
SSH
chmod +x "$run/bin/ssh"

# the sidebar's rows, one item per argument, each of tab fields: ssh host,
# pane, relay, session id, entry number, on show, repo, display
rows() { printf '%s\0' "$@" >"$run/claude-sidebar/rows.0"; }
item() { local IFS=$'\t'; echo "$*"; }

# what the float shows, its key read from nothing
float() { TMPDIR=$run HOME=$run/home PATH=$run/bin:$PATH "$SIDEBAR" slice-view </dev/null 2>&1; }
says() { [[ $(float) == "$1"* ]]; }

rows "$(item '' %1 '' a 1 '' '~/one' one)" "$(item '' %2 '' b 2 1 '~/two repo' two)"
check "opens the view on the repo of the session on show" says "view on $run/home/two repo"

rows "$(item '' %1 '' a 1 '' '~/one' one)"
check "with no session on show, says so" says "slice-view: no agent session on show"

rows "$(item '' '' '' '' '' '' '' local)" "$(item remote-1 %5 remote-1 c 1 1 '~/r s' r)"
check "with a session of another host on show, opens the view there on its repo" \
  says "remote-1 with a tty: view on $run/host/r s at the host"

touch "$run/host/lacking"
check "on a host lacking one of the view's tools, shows the view's message" \
  says "remote-1 with a tty: slice-view: needs fzf 0.74 or later, found 0.58"
rm "$run/host/lacking"

rows "$(item '' '' '' '' '' '' '' local)" "$(item remote-1 %5 remote-1 c 1 1 '' r)"
check "with a session of another host in no repo on show, says so" \
  says "slice-view: the agent session on show is in no repo"

rows "$(item '' %1 '' a 1 1 '' a)"
check "with a session in no repo on show, says so" says "slice-view: the agent session on show is in no repo"

exit ${fail:-0}
