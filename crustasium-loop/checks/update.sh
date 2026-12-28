#!/usr/bin/env bash
# Check `crustasium update` (what the picker's :update runs) against stub
# hosts: `update HOST` brings a host to the workstation's commit through the
# install path `:connect` uses, and `update` alone this workstation and then
# every host that needs it. Also what the headings say of an update, the
# restart of a sidebar whose loop was rebuilt, and the picker's dispatch, Tab
# completion and items of `:update`, the items by typing into the picker, fzf and
# all, on a tmux server of the check's own.
#   update.sh        (no arguments)
# Environment: BINARY, the crustasium-loop the workstation runs (default: this
# crate's release build, built if absent).
# The working checkout is a scratch git repo holding copies of this one's
# files, and the workstation is installed from it by its own
# `install.sh workstation`, with a stub cargo whose build is BINARY. The remote
# hosts clone and fetch from a bare repo beside it, named by git config in the
# environment (url.<bare>.insteadOf), so nothing reaches the network. A stub
# ssh runs each command in a HOME of its own under the scratch directory.
# Changes nothing outside its temporary directory, under ${TMPDIR:-/tmp}.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
run=$(mktemp -d "${TMPDIR:-/tmp}/chkupdate.XXXXXX")
run=$(cd "$run" && pwd -P)
# each stub host has a TMUX_TMPDIR of its own, under lib.sh's for its short path
tmux_dirs=$TMUX_TMPDIR
cleanup() {
  local sock
  for sock in "$tmux_dirs"/tmux-*/* "$tmux_dirs"/*/tmux-*/*; do [[ -S $sock ]] && "$real_tmux" -S "$sock" kill-server 2>/dev/null; done
  rm -rf "$run"
}
trap cleanup EXIT
export TMPDIR=$run GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x
unset XDG_CONFIG_HOME XDG_STATE_HOME GIT_CONFIG
mkdir -p "$run/bin" "$run/home"

# the working checkout: this repo's files as they are now, in one commit, and
# the bare repo it was pushed to, which a host clones from
co=$run/co
mkdir "$co"
(cd "$repo" && git ls-files -co --exclude-standard -z -- . ':!.agents' ':!.claude' ':!.efforts' ':!docs' |
  xargs -0 tar -cf -) | tar -xf - -C "$co"
git -C "$co" init -q -b main
# the first commit's crustasium-sessions ignores --host, as one that predates it
cp "$co/bin/crustasium-sessions" "$run/sessions.real"
printf '#!/bin/sh\necho\n' >"$co/bin/crustasium-sessions"
git -C "$co" add .
git -C "$co" commit -q -m first
first=$(git -C "$co" rev-parse HEAD)
cp "$run/sessions.real" "$co/bin/crustasium-sessions"
git -C "$co" commit -q -am "facts"
git clone -q --bare "$co" "$run/remote.git"
git -C "$co" remote add origin "$run/remote.git"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.$run/remote.git.insteadOf GIT_CONFIG_VALUE_0=https://github.com/ArctusGT/crustasium

# a stub cargo: its build is a script that runs the loop under test, naming the
# crate's sources it was built from, so that a change to them is a rebuild. Run
# as a sidebar's loop, on a cache directory, it logs its pid and those sources.
# The stub logs the checkout it built
cat >"$run/bin/cargo" <<STUB
#!/bin/sh
[ "\$1" = --version ] && { echo "cargo 1.92.0"; exit; }
target= manifest=
while [ \$# -gt 0 ]; do
  case \$1 in --target-dir) target=\$2; shift ;; --manifest-path) manifest=\$2; shift ;; esac
  shift
done
echo "\$manifest" >>"$run/cargo.log"
built=\$(cat "\$(dirname "\$manifest")"/src/*.rs | cksum | cut -d' ' -f1)
mkdir -p "\$target/release"
cat >"\$target/release/crustasium-loop" <<LOOP
#!/bin/sh
[ -d "\\\$1" ] && echo "\\\$\\\$ \$built" >>"$run/loop.log"
exec "$BINARY" "\\\$@"
LOOP
chmod +x "\$target/release/crustasium-loop"
STUB
# a stub ssh: the host named is a HOME of its own. An install on a host holding
# a file `hold` waits until it is gone
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
op=
all=\$*
while [ "\${1#-}" != "\$1" ]; do
  case \$1 in -o) shift ;; -O) op=\$2; shift ;; esac
  shift
done
host=\$1
shift
dir=$run/hosts/\$host
if [ -n "\$op" ]; then [ -e "\$dir/master" ]; exit; fi
case "\$*" in *'commit=\$1'*)
  echo "\$host" >>$run/installs.log
  while [ -e "\$dir/hold" ]; do sleep 0.1; done ;;
esac
case "\$all" in *ControlMaster=auto*) mkdir -p "\$dir"; touch "\$dir/master" ;; esac
mkdir -p "$tmux_dirs/\$host"
export TMUX_TMPDIR="$tmux_dirs/\$host"
exec env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME="\$dir/home" PATH="$run/bin:\$PATH" sh -c "\$*"
STUB
chmod +x "$run/bin/cargo" "$run/bin/ssh"
export PATH=$run/bin:$PATH

# the workstation, installed from the working checkout
HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1 || { cat "$run/ws-install.out"; exit 1; }
share=$run/home/.local/share/crustasium
# the workstation's own command, on its PATH, as the picker's run-shell has it
ws() { env HOME="$run/home" PATH="$run/home/.local/bin:$PATH" CLAUDE_SIDEBAR_HOSTS="$run/hosts.toml" "$@"; }
update() { ws "$run/home/.local/bin/crustasium" update "$@"; }
# every host's heading as the sidebar draws it, one line each, less its colours
# and blank lines, a heading's lines joined by a space
headings() {
  ws crustasium-loop rows | perl -0ne 'chomp; @f = split /\t/, $_, -1;
    next unless $f[0] ne "" && $f[1] eq "" && $f[3] eq "" && $f[4] eq "";
    $f[7] =~ s/\e\[[0-9;]*m//g; $f[7] =~ s/\x{e2}\x{a0}\x{80}//g; $f[7] =~ s/\n\s*/ /g; $f[7] =~ s/\s+$//;
    print "$f[7]\n"'
}
heading() { headings | grep -E "^$1( |\$)"; } # $1 host
not_in() { ! grep -q "$1" <(heading "$2"); } # $1 text, $2 host

head_of() { git -C "$1" rev-parse HEAD; }
home_of() { echo "$run/hosts/$1/home"; }
clone_of() { echo "$(home_of "$1")/.local/share/crustasium"; }
# a commit on the working checkout, pushed to the remote and installed on the
# workstation: it is now at a later commit than the hosts
advance() {
  echo "# $1" >>"$co/bin/crustasium-tmux-status"
  git -C "$co" commit -q -am "$1"
  git -C "$co" push -q origin main
  HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1
}
# a host named $1, installed by the install path at the workstation's commit
add_host() { # $1 name
  printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$1" "$1" >>"$run/hosts.toml"
  ws "$run/home/.local/bin/crustasium" install-host "$1" >"$run/$1.add.out" 2>&1
}

add_host behind
add_host current
advance second
git -C "$(clone_of current)" fetch -q origin
git -C "$(clone_of current)" checkout -q --detach "$(head_of "$share")"
check "a host behind shows behind" test "$(heading behind)" = "behind  behind"

update behind >"$run/behind.out" 2>&1
check "update HOST leaves a host behind at the workstation's commit" test "$(head_of "$(clone_of behind)")" = "$(head_of "$share")"
check "its report ends in the installed summary" test "$(tail -1 "$run/behind.out")" = "behind: installed $(head_of "$share" | cut -c1-9)"
check "its heading has no mark" test "$(heading behind)" = behind
check "an unknown host is refused by name" test "$(update nope 2>&1)" = "no host headed nope"

# a refused update: the heading says so, with the reason, until the host matches
add_host dirty
advance third
echo '# edited' >>"$(clone_of dirty)/bin/crustasium-statusline"
before=$(head_of "$(clone_of dirty)")
# the heading with its wrapped lines joined, less the spaces the wrap takes out
squeezed() { heading "$1" | tr -d ' '; } # $1 host
update dirty >"$run/dirty.out" 2>&1
check "a checkout with uncommitted changes: the host is left as it was" test "$(head_of "$(clone_of dirty)")" = "$before"
check "its heading shows behind and update failed" grep -q '^dirty  behind  update failed ' <(heading dirty)
check "and the reason" grep -qF "$(echo "uncommitted changes in $(clone_of dirty)" | tr -d ' ')" <(squeezed dirty)
check "it shows update failed again at the next gather" grep -q '^dirty  behind  update failed ' <(heading dirty)
git -C "$(clone_of dirty)" checkout -q bin/crustasium-statusline
# a commit not on the remote
echo '# unpushed' >>"$co/bin/crustasium-tmux-status"
git -C "$co" commit -q -am unpushed
HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1
update dirty >"$run/unpushed.out" 2>&1
check "a commit the remote lacks: the next update's reason takes the last one's place" grep -q 'isnotontheremote' <(squeezed dirty)
check "and the old reason is gone" not_in 'uncommitted' dirty
git -C "$co" push -q origin main
update dirty >"$run/fixed.out" 2>&1
check "once an update goes through, the heading has no mark" test "$(heading dirty)" = dirty
# a failure is dropped once a gather shows the host matching
echo '# edited' >>"$(clone_of current)/bin/crustasium-statusline"
advance fourth
update current >/dev/null 2>&1
check "current: update failed" grep -q 'update failed' <(heading current)
git -C "$(clone_of current)" checkout -q bin/crustasium-statusline
git -C "$(clone_of current)" fetch -q origin
git -C "$(clone_of current)" checkout -q --detach "$(head_of "$share")"
check "updated by hand, the next gather drops the failure" test "$(heading current)" = current
check "and it does not come back when the host falls behind" eval 'advance fifth && test "$(heading current)" = "current  behind"'

# while an update runs, the heading says updating
: >"$run/hosts/behind/hold"
update behind >"$run/held.out" 2>&1 &
updating=$!
for _ in $(seq 100); do grep -q 'behind  behind  updating' <(heading behind) && break; sleep 0.1; done
check "while an update runs, the heading says updating" test "$(heading behind)" = "behind  behind  updating"
rm "$run/hosts/behind/hold"
wait $updating
check "and once it has, no mark" test "$(heading behind)" = behind

# push's copies are never overwritten or removed: the update fails, saying why
printf '[[host]]\nname = "pushed"\nssh = "pushed"\n\n' >>"$run/hosts.toml"
ws "$run/home/.local/bin/crustasium" push pushed >"$run/push.out" 2>&1
files() { (cd "$(home_of pushed)" && find . -path ./.local/share/crustasium -prune -o -type f -exec cksum {} + | sort); }
before=$(files)
check "a pushed host shows not a checkout" test "$(heading pushed)" = "pushed  not a checkout"
update pushed >"$run/pushed.out" 2>&1
check "update on it fails, naming a file in the way" grep -q 'isafileofitsown' <(squeezed pushed)
check "and it is still shown as not a checkout" grep -q '^pushed  not a checkout  update failed ' <(heading pushed)
check "and none of its files changed" test "$(files)" = "$before"

# --tmux: the summary to tmux's message line, the report to the log
# no frame runs, so what asks for the frame's server fails
printf '#!/bin/sh\n[ "$1" != -L ] || exit 1\necho "$@" >>"%s/messages"\n' "$run" >"$run/bin/tmux"
chmod +x "$run/bin/tmux"
update --tmux behind
check "--tmux: the message line gets the summary" grep -q '^display-message behind: up to date at ' "$run/messages"
check "--tmux: the log gets the report" grep -q '^behind: checkout ' "$run/crustasium.log"
update behind >"$run/plain.out" 2>&1
check "--tmux: and it is the report update prints without it" cmp -s "$run/plain.out" "$run/crustasium.log"
# a host behind, as one that matches has its failure dropped by the gather
advance tmux-mark
echo x >"$(clone_of behind)/stray"
update --tmux behind
tmux_status=$?
check "--tmux: a refused update is reported" grep -q '^display-message behind: not installed, uncommitted changes in ' "$run/messages"
# run-shell shows "returned 1" over the summary where its command fails
check "--tmux: and exits 0" test $tmux_status = 0
check "--tmux: the heading says behind and update failed" grep -q '^behind  behind  update failed ' <(heading behind)
rm "$(clone_of behind)/stray"
update behind >"$run/behind.out" 2>&1
rm "$run/bin/tmux"

# :update alone: every host marked behind, unknown or not a checkout, one at a
# time; one that matches, is ahead or has diverged is left alone
rm "$run/hosts.toml"
rm -rf "$run/hosts" "$run/home/.local/state/crustasium/update"
add_host behind
add_host old
git -C "$(clone_of old)" checkout -q --detach "$first"
advance sixth
add_host current
add_host ahead
git -C "$(clone_of ahead)" commit -q --allow-empty -m only-here
printf '[[host]]\nname = "pushed"\nssh = "pushed"\n\n' >>"$run/hosts.toml"
ws "$run/home/.local/bin/crustasium" push pushed >"$run/push.out" 2>&1
git -C "$share" fetch -q "$(clone_of ahead)" HEAD
headings >"$run/headings"
check "the hosts stand as set up" test "$(tr '\n' ';' <"$run/headings")" = "behind  behind;old  unknown;current;ahead  ahead;pushed  not a checkout;"
ahead_at=$(head_of "$(clone_of ahead)")
: >"$run/installs.log"
: >"$run/hosts/behind/hold"
update >"$run/all.out" 2>&1 &
updating=$!
for _ in $(seq 100); do [[ -s $run/installs.log ]] && break; sleep 0.1; done
sleep 0.5
check "one at a time: the next waits for the first" test "$(tr '\n' ' ' <"$run/installs.log")" = 'behind '
rm "$run/hosts/behind/hold"
wait $updating
check "update alone installs on each behind, unknown or not a checkout host, in turn" test "$(tr '\n' ' ' <"$run/installs.log")" = 'behind old pushed '
check "the behind host is at the workstation's commit" test "$(head_of "$(clone_of behind)")" = "$(head_of "$share")"
check "the unknown host is at the workstation's commit" test "$(head_of "$(clone_of old)")" = "$(head_of "$share")"
check "the host ahead is left where it was" test "$(head_of "$(clone_of ahead)")" = "$ahead_at"
check "a failure does not stop the next, and shows" grep -q 'update failed' <(heading pushed)
: >"$run/installs.log"
cp "$run/hosts.toml" "$run/hosts.all"
printf '[[host]]\nname = "behind2"\nssh = "current"\n' >"$run/hosts.toml"
update >"$run/none.out" 2>&1
check "with no host to update, it says so and installs nowhere" test "$(tail -1 "$run/none.out")" = "no host to update" -a ! -s "$run/installs.log"
cp "$run/hosts.all" "$run/hosts.toml"

# a host that is itself a workstation: its installed checkout moves and reruns
# `install.sh workstation`; its working checkout is left alone

# a host named $1 with a working checkout of its own at the commit installed
add_clone_host() { # $1 name
  printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' "$1" "$1" >>"$run/hosts.toml"
  mkdir -p "$(home_of "$1")"
  git clone -q "$run/remote.git" "$(home_of "$1")/work"
}
on_host() { env HOME="$(home_of "$1")" "${@:2}"; } # $1 host, then the command
# what a working checkout holds: its commit, branch and changes
state_of() { git -C "$1" rev-parse HEAD; git -C "$1" branch --show-current; git -C "$1" status --porcelain; }
links_into_clone() { [[ $(readlink "$(home_of "$1")/.local/bin/crustasium") == "$(clone_of "$1")/bin/crustasium" ]]; } # $1 host
built() { grep -qxF -- "$(clone_of "$1")/crustasium-loop/Cargo.toml" "$run/cargo.log"; } # $1 host

add_clone_host linux-ws
on_host linux-ws "$(home_of linux-ws)/work/install.sh" workstation >"$run/linux-ws.add.out" 2>&1
# one installed before workstations had a checkout of their own: its links are
# into its working checkout
add_clone_host old-ws
on_host old-ws "$(home_of old-ws)/work/install.sh" host >"$run/old-ws.add.out" 2>&1
printf 'an earlier loop\n' >"$(home_of old-ws)/.local/bin/crustasium-loop"
advance seventh
for h in linux-ws old-ws; do
  state_of "$(home_of $h)/work" >"$run/$h.work"
  : >"$run/cargo.log"
  update $h >"$run/$h.out" 2>&1
  check "$h: the installed checkout is at the workstation's commit" test "$(head_of "$(clone_of $h)")" = "$(head_of "$share")"
  check "$h: install.sh workstation reran there, building its loop" built $h
  check "$h: its links are into the installed checkout" links_into_clone $h
  check "$h: its working checkout is as it was" cmp -s "$run/$h.work" <(state_of "$(home_of $h)/work")
  check "$h: the report ends in the installed summary" test "$(tail -1 "$run/$h.out")" = "$h: installed $(head_of "$share" | cut -c1-9)"
done

# update alone first brings this workstation's installed checkout to the
# working checkout's commit, then the hosts to it
rm -rf "$run/hosts" "$run/hosts.toml" "$run/home/.local/state/crustasium/update"
add_host behind
add_host current
echo '# eighth' >>"$co/bin/crustasium-tmux-status"
git -C "$co" commit -q -am eighth
git -C "$co" push -q origin main
: >"$run/cargo.log"
update >"$run/local.out" 2>&1
check "update alone moves the installed checkout to the working checkout's commit" test "$(head_of "$share")" = "$(head_of "$co")"
check "and builds the loop there" grep -qxF -- "$share/crustasium-loop/Cargo.toml" "$run/cargo.log"
check "and reports it" grep -qx "local: installed $(head_of "$co" | cut -c1-9)" "$run/local.out"
check "a host that matched before is then behind, and is updated" test "$(head_of "$(clone_of behind)")" = "$(head_of "$co")"
# a local update that is refused shows under the local heading, until the next
local_heading() {
  ws crustasium-loop rows | perl -0ne 'chomp; @f = split /\t/, $_, -1;
    next unless $f[0] eq "" && $f[1] eq "" && $f[2] eq "" && $f[3] eq "" && $f[4] eq "" && $f[7] =~ /local/;
    $f[7] =~ s/\e\[[0-9;]*m//g; $f[7] =~ s/\x{e2}\x{a0}\x{80}//g; $f[7] =~ s/\n\s*/ /g; $f[7] =~ s/\s+$//; print "$f[7]\n"' | tr -d ' '
}
echo x >"$share/notes.txt"
update >"$run/local-dirty.out" 2>&1
check "a refused local update shows under the local heading, with why" grep -q '^localupdatefailed.*hasuncommittedchanges' <(local_heading)
rm "$share/notes.txt"
update >"$run/local-fixed.out" 2>&1
check "and the next one that goes through clears it" test "$(local_heading)" = local
echo x >"$share/notes.txt"
update >"$run/local-dirty.out" 2>&1
rm "$share/notes.txt"
HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1
check "so does an install.sh workstation that succeeds" test "$(local_heading)" = local

# install.sh failing after the checkout has moved leaves the host's commit
# matching and its install unfinished: the failure stays until the next update
rm -rf "$run/hosts" "$run/hosts.toml" "$run/home/.local/state/crustasium/update"
add_host blocked
# a file of the host's own where install.sh would link one
in_the_way=$(home_of blocked)/.local/bin/crustasium-state
rm "$in_the_way" && echo own >"$in_the_way"
advance ninth
update blocked >"$run/blocked.out" 2>&1
check "install.sh failing: the host's checkout has moved" test "$(head_of "$(clone_of blocked)")" = "$(head_of "$share")"
check "the gather then sees its commit matching, and it still says update failed" grep -q '^blocked  update failed ' <(heading blocked)
check "and why" grep -q 'isafileofitsown' <(squeezed blocked)
check "and again at the next gather" grep -q '^blocked  update failed ' <(heading blocked)
: >"$run/installs.log"
update >"$run/blocked-all.out" 2>&1
check "a bare update takes in a host left unfinished" test "$(cat "$run/installs.log")" = blocked
# an update that fails before install.sh, or is killed, loses nothing
touch "$(clone_of blocked)/stray"
update blocked >"$run/blocked-early.out" 2>&1
check "a later failure before install.sh: the heading shows its reason" grep -q 'uncommittedchanges' <(squeezed blocked)
check "and keeps saying update failed, the commit matching" grep -q '^blocked  update failed ' <(heading blocked)
check "and again at the next gather" grep -q '^blocked  update failed ' <(heading blocked)
rm "$(clone_of blocked)/stray"
: >"$run/hosts/blocked/hold"
update blocked >"$run/blocked-killed.out" 2>&1 &
killed=$!
state_file=$run/home/.local/state/crustasium/update/hosts/blocked
for _ in $(seq 100); do grep -q '^updating ' "$state_file" 2>/dev/null && break; sleep 0.1; done
read -r _ pid <"$state_file"
kill -9 "$pid"
wait $killed
rm "$run/hosts/blocked/hold"
# what the killed run had started goes on without it: wait for that to end
for _ in $(seq 100); do pgrep -f "$run/home/.local/bin/crustasium update blocked" >/dev/null || break; sleep 0.1; done
check "an update killed part way: the heading still says update failed" grep -q '^blocked  update failed ' <(heading blocked)
rm "$in_the_way"
: >"$run/installs.log"
update >"$run/blocked-fixed.out" 2>&1
check "a bare update still takes it in" test "$(cat "$run/installs.log")" = blocked
check "and once its install goes through, the heading has no mark" test "$(heading blocked)" = blocked
# install-host, which :connect runs, ends it as well
rm "$in_the_way" && echo own >"$in_the_way"
advance ninth-again
update blocked >"$run/blocked.out" 2>&1
rm "$in_the_way"
ws "$run/home/.local/bin/crustasium" install-host blocked >"$run/blocked-installed.out" 2>&1
check "a successful install-host ends the failure too" test "$(heading blocked)" = blocked

# a second update of a host whose update is running is refused
: >"$run/installs.log"
: >"$run/hosts/blocked/hold"
update blocked >"$run/first.out" 2>&1 &
first_run=$!
for _ in $(seq 100); do [[ -s $run/installs.log ]] && break; sleep 0.1; done
# one that is not refused waits on the hold as the first does, so end it there
update blocked >"$run/second.out" 2>&1 &
second_run=$!
for _ in $(seq 100); do kill -0 $second_run 2>/dev/null || break; sleep 0.1; done
! kill -0 $second_run 2>/dev/null || rm "$run/hosts/blocked/hold"
wait $second_run
second_status=$?
check "a second update of the same host fails, saying one is running" test "$second_status $(cat "$run/second.out")" = "1 blocked: not updated, an update of it is already running"
check "and leaves the heading saying updating" grep -q 'updating' <(heading blocked)
rm -f "$run/hosts/blocked/hold"
wait $first_run
check "and only the first installed" test "$(cat "$run/installs.log")" = blocked
check "which ends with no mark" test "$(heading blocked)" = blocked

# a host the hosts file names local shares nothing with this workstation
add_host local
advance ninth-local
echo x >"$(clone_of local)/stray"
update local >"$run/named-local.out" 2>&1
check "a host named local shows its own failure" grep -q 'update failed' <(heading local)
check "and this workstation's heading does not" test "$(local_heading)" = local
rm "$(clone_of local)/stray"
update local >"$run/named-local.out" 2>&1

# with no working checkout recorded, this workstation is said to be passed over
record=$share/.git/crustasium-working-checkout
mv "$record" "$run/record"
: >"$run/installs.log"
update >"$run/unrecorded.out" 2>&1
check "with none recorded, a bare update says so" grep -qx 'local: no working checkout recorded, run install.sh workstation' "$run/unrecorded.out"
check "and goes on to the hosts" test -s "$run/installs.log"
mv "$run/record" "$record"

# a gather that fails is reported as one, not as nothing to update
mkdir "$run/broken"
printf '#!/bin/sh\n[ "$1" = standings ] && exit 1\nexec "%s" "$@"\n' "$BINARY" >"$run/broken/crustasium-loop"
chmod +x "$run/broken/crustasium-loop"
ws env PATH="$run/broken:$PATH" "$run/home/.local/bin/crustasium" update >"$run/broken.out" 2>&1
broken=$?
check "a failed gather fails the update" test $broken != 0
check "and is reported as one" test "$(tail -1 "$run/broken.out")" = "hosts not updated: the gather failed"

# a refused local update ends in a summary of its own, for tmux's message line
echo x >>"$share/README.md"
update >"$run/refused.out" 2>&1
check "a refused local update's summary says why" grep -qx 'local: not installed, ~/.local/share/crustasium has uncommitted changes; changed nothing' "$run/refused.out"
check "and it is the last line of the local report" test "$(sed -n '/^local: not installed/{n;p;}' "$run/refused.out")" = "no host to update"
git -C "$share" checkout -q README.md

# a rebuilt loop: the running sidebar is restarted, its neighbours left alone
# the frame of the host at HOME $1, on its own tmux server: a sidebar beside a
# pane, a second window and a second session
on_frame() { env -u TMUX TMUX_TMPDIR="$1" "$real_tmux" -L frame "${@:2}"; } # $1 TMUX_TMPDIR, then tmux's arguments
start_frame() { # $1 TMUX_TMPDIR, $2 HOME, $3 hosts file
  local sidebar="env HOME='$2' PATH='$2/.local/bin:$PATH' TMPDIR='$2/' CLAUDE_SIDEBAR_HOSTS='$3' '$2/.local/bin/crustasium'"
  mkdir -p "$1"
  on_frame "$1" -f /dev/null new-session -d -s frame -x 120 -y 40 'sleep 3600'
  on_frame "$1" set -p -t "$(on_frame "$1" split-window -dhP -F '#{pane_id}' -t frame "$sidebar")" @claude_sidebar 1
  on_frame "$1" new-window -d -t frame: 'sleep 3600'
  on_frame "$1" new-session -d -s other 'sleep 3600'
}
# less the progress overlay, which an update opens and closes of itself
panes() { on_frame "$1" list-panes -a -f '#{!=:#{pane_floating_flag},1}' -F '#{pane_id} #{pane_pid} #{@claude_sidebar}' | sort; } # $1 TMUX_TMPDIR
neighbours() { panes "$1" | awk '$3 != 1'; }
sidebar_pid() { panes "$1" | awk '$3 == 1 {print $2}'; }
# the sources of the loop running in the sidebar's pane, from the last loop
# logged that descends from the pane's process
sidebar_loop() { # $1 TMUX_TMPDIR
  local pane pid built at found=
  pane=$(sidebar_pid "$1")
  [[ -e $run/loop.log ]] || return 0
  while read -r pid built; do
    at=$pid
    while [[ -n $at && $at -gt 1 ]]; do
      [[ $at == "$pane" ]] && { found=$built; break; }
      at=$(ps -o ppid= -p "$at" | tr -d ' ')
    done
  done <"$run/loop.log"
  echo "$found"
}
sources_of() { cat "$1"/crustasium-loop/src/*.rs | cksum | cut -d' ' -f1; } # $1 checkout
runs() { [[ $(sidebar_loop "$1") == "$(sources_of "$2")" ]]; } # $1 TMUX_TMPDIR, $2 checkout
until_true() { for _ in $(seq 100); do "$@" && return 0; sleep 0.1; done; return 1; }
change_loop() { # $1 what: a commit on the working checkout that changes the loop's sources, pushed
  echo "// $1" >>"$co/crustasium-loop/src/main.rs"
  git -C "$co" commit -q -am "$1"
  git -C "$co" push -q origin main
}

add_host behind
printf '[[host]]\nname = "kept"\nssh = "blocked"\n\n' >>"$run/hosts.toml"
rm -f "$in_the_way" && echo own >"$in_the_way"
start_frame "$tmux_dirs" "$run/home" "$run/hosts.toml"
check "the sidebar runs the loop installed" until_true runs "$tmux_dirs" "$share"
neighbours "$tmux_dirs" >"$run/neighbours"
before=$(sidebar_pid "$tmux_dirs")
change_loop tenth
# as the picker runs it: a job of the frame's server
: >"$run/crustasium.log"
on_frame "$tmux_dirs" run-shell -b "env HOME='$run/home' PATH='$run/home/.local/bin:$PATH' TMPDIR='$run/' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' '$run/home/.local/bin/crustasium' update --tmux; touch '$run/done'"
for _ in $(seq 600); do [[ -e $run/done ]] && break; sleep 0.1; done
check "after a rebuild, the sidebar's pane runs the rebuilt loop" until_true runs "$tmux_dirs" "$share"
check "its pane was run again" test "$(sidebar_pid "$tmux_dirs")" != "$before"
check "its neighbours are untouched" cmp -s "$run/neighbours" <(neighbours "$tmux_dirs")
check "the update went on to the hosts after the restart" test "$(head_of "$(clone_of behind)")" = "$(head_of "$share")"
check "a host's failure and its reason outlive the restart" grep -q 'isafileofitsown' <(squeezed kept)
# no rebuild, no restart
before=$(sidebar_pid "$tmux_dirs")
advance eleventh
update >"$run/norebuild.out" 2>&1
check "an update that rebuilds no loop leaves the sidebar running" test "$(sidebar_pid "$tmux_dirs")" = "$before"

# the same on a workstation host
add_clone_host remote-ws
on_host remote-ws "$(home_of remote-ws)/work/install.sh" workstation >"$run/remote-ws.add.out" 2>&1
host_tmux=$tmux_dirs/remote-ws
start_frame "$host_tmux" "$(home_of remote-ws)" /dev/null
check "a workstation host's sidebar runs its loop" until_true runs "$host_tmux" "$(clone_of remote-ws)"
neighbours "$host_tmux" >"$run/neighbours"
before=$(sidebar_pid "$host_tmux")
local_before=$(sidebar_pid "$tmux_dirs")
change_loop twelfth
HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1
update remote-ws >"$run/remote-ws.out" 2>&1
check "update on it: its sidebar's pane runs the rebuilt loop" until_true runs "$host_tmux" "$(clone_of remote-ws)"
check "and was run again" test "$(sidebar_pid "$host_tmux")" != "$before"
check "its neighbours are untouched" cmp -s "$run/neighbours" <(neighbours "$host_tmux")
check "the workstation's own sidebar is not restarted for it" test "$(sidebar_pid "$tmux_dirs")" = "$local_before"
on_frame "$host_tmux" kill-server
change_loop thirteenth
HOME=$run/home "$co/install.sh" workstation >"$run/ws-install.out" 2>&1
update remote-ws >"$run/remote-ws.out" 2>&1
check "with no tmux server there, the update still succeeds" test "$(tail -1 "$run/remote-ws.out")" = "remote-ws: installed $(head_of "$share" | cut -c1-9)"

printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' behind behind current current >"$run/hosts.toml"

# the picker: :update HOST runs `update --tmux HOST`, and Tab completes the
# command and the names of the hosts file
picker_command() { # $1 the text after `:`, $2 the chosen item; prints what tmux was asked to do
  (tmux() { echo "$1 ${*: -1}"; }
    self=crustasium
    PATH=$run/home/.local/bin:$PATH
    eval "$(sed -n '/^host_names() /p; /^trim() {/,/^}/p; /^picker_update() {/,/^}/p; /^picker_command() {/,/^}/p' "$co/bin/crustasium")"
    CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml picker_command "$1" "$2")
}
check ":update HOST runs update on it" test "$(picker_command 'update behind')" = "run-shell crustasium update --tmux behind "
check ":update alone updates them all" test "$(picker_command update)" = "run-shell crustasium update --tmux "
check ":update of no host of the hosts file says so" test "$(picker_command 'update nope')" = "display-message no host headed nope"
# items a reload that had not finished can leave under the cursor
item() { printf '%s\x1f%s\x1f\x1f\x1f\x1f\x1f%s' "$1" "$2" "$3"; } # $1 first field, $2 the text it was listed for, $3 shown
session=$'\x1f\x1fx\x1f\x1f~\x1flocal\x1fsession'
check "a session left on screen is not taken for a host" test "$(picker_command update "$session")" = "run-shell crustasium update --tmux "
check "nor is an alias of :connect" test "$(picker_command update "$(item '' '' current)")" = "run-shell crustasium update --tmux "
check "text and a session left on screen update nothing" test "$(picker_command 'update beh' "$session")" = "display-message no host headed beh"
check "text and the entry for every host left on screen update nothing" test "$(picker_command 'update beh' "$(item update-all '' 'every marked host')")" = "display-message no host headed beh"
check "text and a host listed for other text update nothing" test "$(picker_command 'update beh' "$(item update '' current)")" = "display-message no host headed beh"
check "a host listed for text since deleted runs the bare update" test "$(picker_command update "$(item update beh behind)")" = "run-shell crustasium update --tmux "
tab() { FZF_QUERY=$1 ws "$run/home/.local/bin/crustasium" picker-fzf tab; }
check "Tab completes :up to :update and its space" test "$(tab ':up')" = 'change-query(:update )'
check "Tab completes :con to :connect still" test "$(tab ':con')" = 'change-query(:connect )'
check "Tab leaves a bare : alone, two commands starting with it" test -z "$(tab ':')"
check "Tab completes a host name" test "$(tab ':update be')" = 'change-query(:update behind)'
check "Tab completes a name matched inside the text" test "$(tab ':update rren')" = 'change-query(:update current)'
check "Tab with no name matching changes nothing" test -z "$(tab ':update zzz')"
# the picker itself, fzf and all, in a pane of a tmux server of its own, with a
# stub tmux first on its PATH that records what the picker asks of tmux
printf '[[host]]\nname = "%s"\nssh = "%s"\n\n' behind-2 behind-2 behind behind current current >"$run/hosts.toml"
mkdir -p "$run/pick/crustasium" "$run/pickbin"
printf '#!/bin/sh\necho "$*" >>"%s"\n' "$run/asked" >"$run/pickbin/tmux"
chmod +x "$run/pickbin/tmux"
ws env TMPDIR="$run/pick" crustasium-loop rows >"$run/pick/crustasium/rows.0"
picker_tmux() { env -u TMUX "$real_tmux" -L chkupdpick "$@"; }
screen() { picker_tmux capture-pane -p -t pick: 2>/dev/null; }
# the items on screen: the lines under fzf's header, less the cursor's mark
items() { screen | sed -n '/enter: show or start/,$p' | sed -e 1d -e 's/^[> ]*//' -e 's/ *$//' | grep . | tr '\n' ';'; }
items_are() { [[ $(items) == "$1" ]]; }
typed() { picker_tmux send-keys -t pick: -l "$1"; }
key() { picker_tmux send-keys -t pick: "$@"; }
shows() { screen | grep -qF -- "$1"; }
open_picker() {
  picker_tmux kill-server 2>/dev/null
  : >"$run/asked"
  picker_tmux -f /dev/null new-session -d -s pick -x 140 -y 40 "env HOME='$run/home' \
    PATH='$run/pickbin:$run/home/.local/bin:$PATH' TMPDIR='$run/pick' CLAUDE_SIDEBAR_HOSTS='$run/hosts.toml' \
    FZF_DEFAULT_OPTS='--no-unicode --no-scrollbar' '$run/home/.local/bin/crustasium' picker"
  until_true shows ' repo '
}
all_hosts='every marked host;behind-2;behind;current;'

open_picker
typed ':update '
until_true items_are "$all_hosts"
check ":update lists the entry for every marked host, then the hosts, and nothing else" test "$(items)" = "$all_hosts"
# type $1, wait for the items $2, send the keys after them, then Enter
enter_on() { # $1 query, $2 items, $3.. keys before Enter
  open_picker
  typed "$1"
  until_true items_are "$2"
  (($# < 3)) || key "${@:3}"
  key Enter
  until_true test -s "$run/asked"
}
runs_update() { [[ $(cat "$run/asked") == "run-shell -b $run/home/.local/bin/crustasium update --tmux $1" ]]; } # $1 the host and a space, or nothing
enter_on ':update rren' 'current;'
check ":update and part of a name, then Enter, updates that host alone" runs_update 'current '
enter_on ':update beh' 'behind-2;behind;' Down
check "and the one chosen where several hold the text" runs_update 'behind '
enter_on ':update ' "$all_hosts" Down Down Down
check "Enter on a host moved to updates it" runs_update 'current '
enter_on ':update behind' 'behind-2;behind;'
check "a name typed in full wins over a longer one under the cursor" runs_update 'behind '
enter_on ':update zzz' ''
check "text no host holds updates nothing, and says so" test "$(cat "$run/asked")" = "display-message no host headed zzz"
enter_on ':update' "$all_hosts"
check ":update and Enter runs the bare update" runs_update ''
# the cursor moved down among the sessions and repos before the command is typed
open_picker
# every host's repos are in, so there are items to move down through
until_true shows ' 4/4 '
key Down Down
typed ':update'
until_true items_are "$all_hosts"
key Enter
until_true test -s "$run/asked"
check "and so it does with the cursor moved down before :update was typed" runs_update ''
# the sessions and repos come back, and `:connect`'s aliases take the hosts' place
mkdir -p "$run/home/.ssh"
printf 'Host direct\n' >"$run/home/.ssh/config"
erase() { local n; for ((n = 0; n < $1; n++)); do key BSpace; done; } # $1 characters of the query
open_picker
until_true shows ' 4/4 '
sessions_and_repos=$(items)
typed ':update'
until_true items_are "$all_hosts"
erase 7
until_true items_are "$sessions_and_repos"
check "clearing :update brings the sessions and repos back" test "$(items)" = "$sessions_and_repos"
typed ':update'
until_true items_are "$all_hosts"
erase 6
typed 'connect'
until_true items_are 'direct;'
check "changing :update to :connect shows the aliases" test "$(items)" = 'direct;'
open_picker
typed ':update rre'
key Tab
until_true items_are 'current;'
check "Tab completes a host name in the picker, and lists that host" shows 'start or show> :update current'
picker_tmux kill-server 2>/dev/null
((!fail)) || cat "$run/headings"
exit $fail
