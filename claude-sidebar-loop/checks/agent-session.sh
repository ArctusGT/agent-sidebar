#!/usr/bin/env bash
# Check that a session another account runs, as `claude-agent DIR` starts it,
# is listed from outside it: in `claude-sessions`, `claude-sidebar-loop
# sessions` and `claude-sidebar rows`, with the title's name, DIR as its repo
# and the account's name; idle under a ✳ title and working under ◐ or ◑; with
# no glyph, or with `sudo` running anything but claude, not listed. Then that
# a directory under another account's home starts through `claude-agent`, and
# is refused with a status of 3 where none is on the PATH.
#   agent-session.sh        (SIDEBAR and BINARY choose what runs, as in lib.sh)
# A throwaway tmux server, -L chkagent, holds panes whose process is a copy of
# bash named `sudo` (a copy of a system `sleep` is killed on a Mac), waiting on
# its stdin, with the argument list `claude-agent` gives sudo as its argv[0]:
# tmux and ps see what they see of the real one. The title is set with
# `select-pane -T`. Changes nothing outside its temporary directory; kills only
# its own server and sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
claim_server chkagent
scratch chkagent
trap 'tmux_on chkagent kill-server 2>/dev/null; kill $live 2>/dev/null; rm -rf "$run"' EXIT
t() { tmux_on chkagent "$@"; }

# HOME is $run/home, so $run/other is another account's
mkdir -p "$run/fake"
cp "$(command -v bash)" "$run/fake/sudo"
launch='--set-home --user=agent -- bash -c cd "$1" && shift && exec /usr/local/bin/claude "$@" bash'
# a pane running a fake sudo with argument list $2 under title $3; prints its id
pane() { # $1 label, $2 argument list, $3 title
  local id
  id=$(t new-session -d -s "$1" -P -F '#{pane_id}' \
    "exec bash -c \"exec -a 'sudo $2' '$run/fake/sudo' < <(exec sleep 3600)\"")
  t select-pane -t "$id" -T "$3"
  echo "$id"
}
t new-session -d -s base
idle=$(pane idle "$launch $run/other/platform-infra" "✳ fix the build")
none=$(pane none "$launch $run/other/noglyph" "fix the build")
other=$(pane other "--set-home --user=agent -- bash -c cd /x && exec /bin/ls bash $run/other/ls" "✳ not claude")
for _ in {1..50}; do
  [[ $(t display -p -t "$idle" '#{pane_current_command}') == sudo ]] && break
  sleep 0.1
done
check "tmux takes the fake process for sudo" test "$(t display -p -t "$idle" '#{pane_current_command}')" = sudo

# `pane account repo state name` of each session on a sudo pane, by its gather
listed() { # $1.. a gather command
  in_scratch "$@" </dev/null 2>/dev/null |
    jq -r 'select(.account) | "\(.tmux_pane) \(.account) \(.repo) \(.state) \(.name)"' | sort
}
both() { # $1 description, $2 expected lines
  check "claude-sessions: $1" test "$(listed "$repo/bin/claude-sessions")" = "$2"
  check "claude-sidebar-loop sessions: $1" test "$(listed "$BINARY" sessions)" = "$2"
}
want="$idle agent $run/other/platform-infra idle fix the build"
both "idle under ✳, the glyph taken off the name; no glyph and a sudo not running claude left out" "$want"

for glyph in ◐ ◑; do
  t select-pane -t "$idle" -T "$glyph fix the build"
  both "working under $glyph" "${want/ idle / working }"
done

# the fields only the session knows are null, not guessed
absent=$(in_scratch "$BINARY" sessions </dev/null | jq -c 'select(.account) | [.since, .subagents, .shells, .context, .cwd]')
check "what only the session knows is null" test "$absent" = "[null,null,null,null,null]"

# the rows the sidebar draws: the name, the directory's last part, the account
# and the state, on one entry
rows=$(in_scratch "$SIDEBAR" rows </dev/null 2>/dev/null | tr '\0' '\n' | sed $'s/\x1b\\[[0-9;]*m//g')
for text in "fix the build" platform-infra "@agent" working; do
  check "claude-sidebar rows holds '$text'" grep -qF -- "$text" <<<"$rows"
done
check "claude-sidebar rows lists the pane to jump to" grep -q "^	$idle	" <<<"$rows"

# starting: another account's directory goes through claude-agent, where it is
# on the PATH, else is refused
cat >"$run/bin/claude-agent" <<'STUB'
#!/bin/sh
exec sleep 3600
STUB
chmod +x "$run/bin/claude-agent"
started=$(in_scratch "$SIDEBAR" start "$run/other/platform-infra")
check "start in another account's home runs claude-agent" test "$(t display -p -t "$started" '#{pane_start_command}')" = "claude-agent $run/other/platform-infra"
rm "$run/bin/claude-agent"
# the scratch bin stays first, so start's tmux is the check's stub, as in_scratch leaves it
in_scratch env PATH="$run/bin:$(path_without claude-agent)" "$SIDEBAR" start "$run/other/platform-infra" >/dev/null 2>&1
check "with no claude-agent on the PATH start fails with status 3" test $? -eq 3
# the account's own home, and a directory under it, start claude
for own in "$run/home" "$run/home/work"; do
  mkdir -p "$own"
  started=$(in_scratch env PATH="$run/bin:$(path_without claude-agent)" "$SIDEBAR" start "$own")
  check "start in ${own#"$run"/} runs claude" test "$(t display -p -t "$started" '#{pane_start_command}')" = claude
done
exit $fail
