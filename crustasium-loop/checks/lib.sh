# Sourced by the checks, which each run in a directory of their own; those of
# the sidebar run a sidebar script and a crustasium-loop binary in a
# throwaway tmux server.
#   SIDEBAR  the crustasium script (default: the repo's)
#   BINARY   the crustasium-loop binary (default: this crate, built
#            into its target/ if absent)
#   CHECKS_TMP  where the tmux sockets go, a short path (default /tmp)
# bash 5 (EPOCHREALTIME, mapfile).
# Nothing here touches the usual tmux, ~/.local or a live sidebar's cache;
# each run's directory, and the TMPDIR its sidebar caches in, is its own.
# Sourcing this leaves a check no way to reach the tmux it was started from or
# the usual one, whatever TMUX and PATH hold.

# started from inside a tmux, a check sends it no command; a TMUX the check
# sets itself names a server it started, which the stub tmux reaches
unset TMUX TMUX_PANE
# a tmux that names no socket and runs without the stub (a PATH without the
# scratch bin, `env -i`) reaches a default server the check owns. The directory
# is under /tmp rather than TMPDIR, to keep the socket's path under macOS's
# 104-byte limit. CHECKS_TMP names another short directory for it.
TMUX_TMPDIR=$(mktemp -d "${CHECKS_TMP:-/tmp}/tt.XXXXXX") || exit 1
export TMUX_TMPDIR
# a background watcher kills each server on it and removes it when the
# check's shell exits
( while kill -0 $$ 2>/dev/null; do sleep 1; done
  for sock in "$TMUX_TMPDIR"/tmux-*/*; do [ -S "$sock" ] && tmux -S "$sock" kill-server; done
  rm -rf "$TMUX_TMPDIR" ) </dev/null >/dev/null 2>&1 &

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
crate=$(dirname "$here")
repo=$(dirname "$crate")
SIDEBAR=$(realpath "${SIDEBAR:-$repo/bin/crustasium}")
if [[ -z $BINARY ]]; then
  BINARY=$crate/target/release/crustasium-loop
  [[ -x $BINARY ]] || cargo build --release --locked --quiet --manifest-path "$crate/Cargo.toml" || exit 1
fi
BINARY=$(realpath "$BINARY")
real_tmux=$(command -v tmux)
# the workstation these checks run as: names the option on a host that holds
# its relay client, @relay_client_chkws
export CLAUDE_SIDEBAR_WORKSTATION=chkws

# tmux on the server named $1, with TMUX and TMUX_PANE unset, so never the usual one
tmux_on() { env -u TMUX -u TMUX_PANE "$real_tmux" -L "$@"; }
# exits, leaving the server alone, if the server named $1 already runs
claim_server() { # $1 name
  tmux_on "$1" ls >/dev/null 2>&1 && { echo "tmux -L $1 already running; not touching it" >&2; exit 1; }
  return 0
}

# a directory for one run, with a `bin/` first on the PATH of everything the
# check runs, holding the binary and a `tmux` that reaches server $1 wherever
# TMUX is unset, as the usual tmux does for crustasium-sessions, and the server
# TMUX names where the check has set it. HOME and the state directory belong
# to the run
scratch() { # $1 server the stub tmux reaches when TMUX is unset
  run=$(mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX")
  mkdir -p "$run/bin" "$run/home" "$run/state/crustasium"
  ln -s "$BINARY" "$run/bin/crustasium-loop"
  cat >"$run/bin/tmux" <<STUB
#!/bin/sh
# the frame's tmux where the check set TMUX, else the check's own server
if [ -n "\$TMUX" ]; then exec "$real_tmux" "\$@"; fi
exec "$real_tmux" -L $1 "\$@"
STUB
  chmod +x "$run/bin/tmux"
  sleep 3600 &
  live=$!
}

# run a command as the sidebar runs: the scratch bin first on PATH, and its
# own TMPDIR (so its cache), HOME, state and config directory
in_scratch() {
  env -u XDG_CONFIG_HOME PATH="$run/bin:$PATH" TMPDIR="$run/" HOME="$run/home" XDG_STATE_HOME="$run/state" \
    CLAUDE_SIDEBAR_HOSTS="${CLAUDE_SIDEBAR_HOSTS:-/dev/null}" "$@"
}

# the state file of a session whose process is $live
state() { # $1 id, $2 pane, $3 state, $4 cwd
  printf '{"session_id":"%s","pid":%d,"cwd":"%s","tmux_pane":"%s","entrypoint":"cli","state":"%s","since":%d}\n' \
    "$1" "$live" "${4:-/r/$1}" "$2" "$3" "$(date +%s)" >"$run/state/crustasium/$1.json.new"
  mv "$run/state/crustasium/$1.json.new" "$run/state/crustasium/$1.json"
}

# PATH with each directory holding command $1 swapped for a copy of it without $1
path_without() { # $1 command
  local dir dirs cmd mirror path=
  IFS=: read -r -a dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    if [[ -e $dir/$1 ]]; then
      mirror=$(mktemp -d "$run/path.XXXXXX")
      for cmd in "$dir"/*; do [[ ${cmd##*/} == "$1" ]] || ln -s "$cmd" "$mirror/"; done
      dir=$mirror
    fi
    path+=${path:+:}$dir
  done
  echo "$path"
}

fail=0
check() { # $1 description, $2.. test
  local what=$1; shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; fail=1; fi
}
