#!/usr/bin/env bash
# Check that a host's heading says how it stands: against stub hosts that each
# run the real `crustasium-sessions --host` through the loop's own ssh command,
# a host at the workstation's commit shows no mark, one behind, ahead or
# diverged (or at a commit the workstation never fetched) shows that word, one
# whose scripts link into no checkout shows "not a checkout", and one lacking
# jq shows "missing jq", and one whose script predates `--host` shows
# "unknown". Also that the facts ride the call that asks for the sessions: each
# ssh call carries both, so a gather makes no further call.
#   host-health.sh
# Environment: BINARY, the crustasium-loop to run (default: this crate's
# release build, built if absent); SIDEBAR is not used.
# A throwaway tmux server, -L chkhealth, runs the loop; the stub ssh runs each
# command in sh with a HOME of its own under the scratch directory, where the
# workstation's checkout and the hosts' are git repos. Takes about 20 s.
# Changes nothing outside its temporary directory; kills only its own server
# and its own sleep.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
f() { tmux_on chkhealth "$@"; }
claim_server chkhealth
scratch chkhealth
cleanup() { f ls >/dev/null 2>&1 && f kill-server; kill $live 2>/dev/null; rm -rf "$run"; }
trap cleanup EXIT
export GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x
cache=$run/cache
mkdir "$cache"; mkfifo "$cache/kick"

# the workstation's checkout: c1, then c2 (its HEAD) on main, c3 above c2 on
# `above`, and `side` off c1. Its crustasium-sessions is the working copy's
ws=$run/ws
mkdir -p "$ws/bin"
cp "$repo/bin/crustasium-sessions" "$ws/bin/"
git -C "$ws" init -q -b main
for n in 1 2; do echo $n >"$ws/file"; git -C "$ws" add .; git -C "$ws" commit -q -m c$n; done
c1=$(git -C "$ws" rev-parse HEAD~1)
c2=$(git -C "$ws" rev-parse HEAD)
git -C "$ws" checkout -q -b above; echo 3 >"$ws/file"; git -C "$ws" commit -qam c3
git -C "$ws" checkout -q -b side "$c1"; echo s >"$ws/file"; git -C "$ws" commit -qam side
git -C "$ws" checkout -q main
mkdir -p "$run/home/.local/bin"
ln -s "$ws/bin/crustasium-sessions" "$run/home/.local/bin/crustasium-sessions"

# a host named $1 whose checkout, a clone of the workstation's, is at $2; with
# no $2, its scripts are plain files, as `crustasium push` leaves them
host() { # $1 name, $2 commit or empty
  local home=$run/hosts/$1
  mkdir -p "$home/.local/bin"
  if [[ -n $2 ]]; then
    git clone -q "$ws" "$home/co"
    git -C "$home/co" checkout -q --detach "$2"
    ln -s "$home/co/bin/crustasium-sessions" "$home/.local/bin/crustasium-sessions"
  else
    cp "$ws/bin/crustasium-sessions" "$home/.local/bin/"
  fi
  printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$1" "$1" >>"$run/hosts.toml"
}
host current "$c2"
host behind "$c1"
host ahead "$(git -C "$ws" rev-parse above)"
host diverged "$(git -C "$ws" rev-parse side)"
# a commit made in the host's own clone, which the workstation has never had
host lost "$c2"
git -C "$run/hosts/lost/co" commit -q --allow-empty -m only-here
host pushed ""
# a host whose script predates --host answers with its sessions and no facts
host old ""
printf '#!/bin/sh\necho\n' >"$run/hosts/old/.local/bin/crustasium-sessions"
host nojq "$c2"
path_without jq >"$run/hosts/nojq/path"
: >"$run/ssh.log"

# the stub ssh: the command, the last argument, run in sh as that host's HOME
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
for a; do host=\$prev; cmd=\$a; prev=\$a; done
case "\$cmd" in *crustasium-sessions*--host*) kind=with-facts ;; *) kind=bare ;; esac
echo "\$host \$kind" >>"$run/ssh.log"
path=\$PATH; [ -e "$run/hosts/\$host/path" ] && path=\$(cat "$run/hosts/\$host/path")
exec env -u XDG_STATE_HOME HOME="$run/hosts/\$host" PATH="\$path" sh -c "\$cmd"
STUB
chmod +x "$run/bin/ssh"

# host $1's heading in rows.0, less its colours and its blank second line
heading() {
  perl -0ne 'BEGIN { $h = shift } for (split /\0/) { @f = split /\t/, $_, -1;
    if ($f[0] eq $h && $f[2] eq $h) { $f[7] =~ s/\e\[[0-9;]*m//g; $f[7] =~ s/\n.*//s; print $f[7]; exit } }' "$1" "$cache/rows.0" 2>/dev/null
}
settled() { # every host polled at least twice, so each answer is in
  local h
  for h in current behind ahead diverged lost pushed old nojq; do
    (( $(grep -c "^$h " "$run/ssh.log") >= 2 )) || return 1
  done
}
wait_for() { # $1 what, $2 seconds, $3.. test
  local what=$1 end=$((SECONDS + $2)); shift 2
  until "$@"; do
    (( SECONDS > end )) && { echo "FAIL  timed out waiting for $what"; fail=1; return 1; }
    sleep 0.1
  done
}

f new-session -d -s loop -x 100 -y 40 "env PATH='$run/bin:$PATH' TMPDIR='$run/' HOME='$run/home' XDG_STATE_HOME='$run/state' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$BINARY' '$cache'"
wait_for "the first rows" 10 test -e "$cache/rows.0"
wait_for "every host polled twice" 20 settled
sleep 0.5

check "a host at the workstation's commit shows no mark" test "$(heading current)" = current
check "a host behind shows behind" test "$(heading behind)" = "behind  behind"
check "a host ahead shows ahead" test "$(heading ahead)" = "ahead  ahead"
check "a host that has diverged shows diverged" test "$(heading diverged)" = "diverged  diverged"
check "a host at a commit the workstation has not fetched shows diverged" test "$(heading lost)" = "lost  diverged"
check "a host with no checkout shows not a checkout" test "$(heading pushed)" = "pushed  not a checkout"
check "a host that answers without its facts shows unknown" test "$(heading old)" = "old  unknown"
check "a host lacking jq shows jq as missing" test "$(heading nojq)" = "nojq  missing jq"
# the workstation fetches the commit it lacked: the host now stands ahead
lost_is_ahead() { [[ $(heading lost) == "lost  ahead" ]]; }
git -C "$ws" fetch -q "$run/hosts/lost/co" HEAD
wait_for "lost to stand ahead once fetched" 15 lost_is_ahead
check "a host's commit, once the workstation fetches it, shows where it stands" lost_is_ahead
check "the facts ride the sessions call: every ssh call asks for both" test -z "$(grep -v ' with-facts$' "$run/ssh.log")"
exit $fail
