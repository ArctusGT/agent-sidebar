#!/usr/bin/env bash
# Check `crustasium update` (what the picker's :update runs) against stub
# hosts: `update HOST` brings a host to the workstation's commit through the
# install path `:connect` uses. Also the picker's dispatch and Tab completion
# of `:update`.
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
trap 'rm -rf "$run"' EXIT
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

# a stub cargo: its build is the loop under test. It logs the checkout it built
cat >"$run/bin/cargo" <<STUB
#!/bin/sh
[ "\$1" = --version ] && { echo "cargo 1.92.0"; exit; }
target= manifest=
while [ \$# -gt 0 ]; do
  case \$1 in --target-dir) target=\$2; shift ;; --manifest-path) manifest=\$2; shift ;; esac
  shift
done
echo "\$manifest" >>"$run/cargo.log"
mkdir -p "\$target/release" && cp "$BINARY" "\$target/release/crustasium-loop"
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
printf '#!/bin/sh\necho "$@" >>"%s/messages"\n' "$run" >"$run/bin/tmux"
chmod +x "$run/bin/tmux"
update --tmux behind
check "--tmux: the message line gets the summary" grep -q '^display-message behind: up to date at ' "$run/messages"
check "--tmux: the log gets the report" grep -q '^behind: checkout ' "$run/crustasium.log"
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

# the picker: :update HOST runs `update --tmux HOST`, and Tab completes the
# command and the names of the hosts file
picker_command() { # $1 the text after `:`; prints what tmux was asked to do
  (tmux() { echo "$1 ${*: -1}"; }
    self=crustasium
    eval "$(sed -n '/^hosts_file() {/,/^}/p; /^hosts_listed() {/,/^}/p; /^trim() {/,/^}/p; /^picker_update() {/,/^}/p; /^picker_command() {/,/^}/p' "$co/bin/crustasium")"
    CLAUDE_SIDEBAR_HOSTS=$run/hosts.toml picker_command "$1" '')
}
check ":update HOST runs update on it" test "$(picker_command 'update behind')" = "run-shell crustasium update --tmux behind "
check ":update alone updates them all" test "$(picker_command update)" = "run-shell crustasium update --tmux "
check ":update of no host of the hosts file says so" test "$(picker_command 'update nope')" = "display-message no host headed nope"
tab() { FZF_QUERY=$1 ws "$run/home/.local/bin/crustasium" picker-fzf tab; }
check "Tab completes :up to :update and its space" test "$(tab ':up')" = 'change-query(:update )'
check "Tab completes :con to :connect still" test "$(tab ':con')" = 'change-query(:connect )'
check "Tab leaves a bare : alone, two commands starting with it" test -z "$(tab ':')"
check "Tab completes a host name" test "$(tab ':update be')" = 'change-query(:update behind)'
check "Tab completes a name matched inside the text" test "$(tab ':update rren')" = 'change-query(:update current)'
check "Tab with no name matching changes nothing" test -z "$(tab ':update zzz')"
((!fail)) || cat "$run/headings"
exit $fail
