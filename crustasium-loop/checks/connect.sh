#!/usr/bin/env bash
# Check `crustasium install-host HOST` (what the picker's :connect runs)
# against stub hosts: the clone, the checkout it uses, what it refuses, and the
# settings it writes; that the host `:connect` adds has `login = false` and its
# relay opened before the install; that the host's script marks its steps,
# which the report leaves out; that an install gives up, saying authentication
# timed out, where ssh never finishes authenticating; and that an install with
# no master to ride fails at once and installs nothing. The stub
# ssh gives a host named `hang` no end of authenticating, answers `-O check`
# for a host holding a master file, and a stub ssh-tmux makes that file
# half a second after it runs.
#   connect.sh       (no arguments)
# The checkout is a scratch git repo holding copies of what a host installs, and
# the remote it is cloned from is a bare repo beside it, named to the script by
# git config in the environment (url.<bare>.insteadOf), so nothing reaches
# the network. A stub ssh runs each command on a host of its own, with a HOME
# under the scratch directory. Changes nothing outside its temporary directory,
# under ${TMPDIR:-/tmp}.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
run=$(mktemp -d "${TMPDIR:-/tmp}/chkconnect.XXXXXX")
trap 'rm -rf "$run"' EXIT
export TMPDIR=$run GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x

# a checkout with what a host installs, install.sh among it, in one commit, and
# a bare repo it was pushed to: the remote a host clones from
mkdir -p "$run/co/bin" "$run/bin"
cp "$repo/host-side" "$repo/host-settings.json" "$repo/install.sh" "$run/co/"
while read -r source _; do
  case $source in '' | '#'*) continue ;; esac
  mkdir -p "$run/co/$(dirname "$source")"
  cp -p "$repo/$source" "$run/co/$source"
done <"$repo/host-side"
git -C "$run/co" init -q -b main
git -C "$run/co" add .
git -C "$run/co" commit -q -m first
git clone -q --bare "$run/co" "$run/remote.git"
git -C "$run/co" remote add origin "$run/remote.git"
sidebar=$run/co/bin/crustasium
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.$run/remote.git.insteadOf GIT_CONFIG_VALUE_0=https://github.com/ArctusGT/crustasium

# a stub ssh: the host named is a HOME of its own, run through sh as ssh's remote would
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
echo "\$host master=\$([ -e "\$dir/master" ] && echo yes || echo no)" >>$run/ssh.log
[ "\$host" = hang ] && { echo \$\$ >$run/hang.pid; exec sleep 600; }
# ControlMaster=auto opens a master (a "gone" host opens none); a call with
# ProxyCommand=false, which can only ride one, fails as ssh does without it
case "\$all" in *ProxyCommand=false*) [ -e "\$dir/master" ] || { echo "ssh: no master" >&2; exit 255; } ;; esac
case "\$all" in *ControlMaster=auto*) [ "\$host" = gone ] || { mkdir -p "\$dir"; touch "\$dir/master"; } ;; esac
mkdir -p "\$dir/home"
path=\$PATH
# the old-only hosts are bare: the workstation's own ~/.local/bin is not on their PATH
case "\$host" in oldonly | both) path=/usr/bin:/bin ;; esac
exec env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME=\$dir/home PATH="\$path" sh -c "\$*"
STUB
chmod +x "$run/bin/ssh"
# the relay: it logs the host it was run for and, half a second on, opens the master
cat >"$run/bin/ssh-tmux" <<STUB
#!/bin/sh
echo "\$1 \$(dirname "\$(dirname "\${TMUX%%,*}")")" >>$run/relay.log
[ "\$1" = nomaster ] && exit
sleep 0.5
mkdir -p $run/hosts/\$1
touch $run/hosts/\$1/master
STUB
chmod +x "$run/bin/ssh-tmux"
export PATH=$run/bin:$PATH

elapsed_ms() { echo $(( (${EPOCHREALTIME/./} - ${1/./}) / 1000 )); } # $1 EPOCHREALTIME at the start
not_running() { ! kill -0 "$1" 2>/dev/null; } # $1 pid
not_shown() { ! grep -qF -- "$1" "$2"; }   # $1 text, $2 file
install_host() { "$sidebar" install-host "$@"; } # HOST [COMMIT]; the report goes to stdout
home_of() { echo "$run/hosts/$1/home"; }
clone_of() { echo "$(home_of "$1")/.local/share/crustasium"; }
head_of() { git -C "$1" rev-parse HEAD; }
here=$(head_of "$run/co")
# every file host-side lists for host $1 is a link into checkout $2, a line
# naming a command only where the host has it, as install.sh reads it
links_into() {
  local source name only_with home target
  home=$(home_of "$1")
  while read -r source name only_with; do
    case $source in '' | '#'*) continue ;; esac
    [[ -z $only_with ]] || PATH=$home/.local/bin:$PATH command -v "$only_with" >/dev/null || continue
    case $name in '~/'*) target=$home/${name#\~/} ;; *) target=$home/.local/bin/$name ;; esac
    [[ $(readlink "$target") == "$2/$source" ]] || return 1
  done <"$run/co/host-side"
}
settings_of() { echo "$(home_of "$1")/.claude/settings.json"; }

# no checkout on the host: one is cloned, at the commit, and linked into
install_host fresh >"$run/fresh.out" 2>&1
check "a host with no checkout: ends in the installed summary" grep -qx "fresh: installed ${here:0:9}" "$run/fresh.out"
check "it cloned to ~/.local/share/crustasium" test -d "$(clone_of fresh)/.git"
check "the clone is at the workstation's commit, detached" test "$(head_of "$(clone_of fresh)")" = "$here" -a -z "$(git -C "$(clone_of fresh)" branch --show-current)"
check "the host side links into the clone" links_into fresh "$(cd "$(clone_of fresh)" && pwd -P)"
check "it cloned from the public repository" test "$(git -C "$(clone_of fresh)" config remote.origin.url)" = https://github.com/ArctusGT/crustasium
check "a host with no settings gets host-settings.json" cmp -s "$run/co/host-settings.json" "$(settings_of fresh)"
check "no half-made clone is left behind" test -z "$(ls -A "$(home_of fresh)" | grep '^\.crustasium\.new\.')"

# the steps the progress overlay is told: a `@step` line ahead of each, which the
# report does not hold
check "the report holds no step line" not_shown '@step' "$run/fresh.out"
eval "$(sed -n '/^install_host_script() {/,/^}/p' "$sidebar")"
install_sh_failed=4
# the step lines of the host's script, run on host $1 at this commit
steps_of() {
  mkdir -p "$(home_of "$1")"
  install_host_script >"$run/host-script"
  env -u XDG_STATE_HOME -u XDG_CONFIG_HOME HOME="$(home_of "$1")" sh "$run/host-script" "$here" 2>&1 | grep '^@step '
}
check "the host's script names the steps of a fresh install" test "$(steps_of stepped)" = "@step cloning
@step checking out ${here:0:9}
@step linking"
check "and of one into a checkout it has" test "$(steps_of stepped)" = "@step fetching
@step checking out ${here:0:9}
@step linking"

# a second run at the same commit changes nothing
install_host fresh >"$run/fresh2.out" 2>&1
check "a second run reports up to date" grep -qx "fresh: up to date at ${here:0:9}" "$run/fresh2.out"

# settings.json gone from a host already at the commit: written again, so not "up to date"
rm "$(settings_of fresh)"
install_host fresh >"$run/fresh-nosettings.out" 2>&1
check "settings.json written at an installed commit: the report says so" grep -qx 'fresh: wrote settings.json' "$run/fresh-nosettings.out"
check "and the summary is not up to date" grep -qx "fresh: installed ${here:0:9}" "$run/fresh-nosettings.out"

# the workstation moves on and pushes: the host's checkout follows
echo '# two' >>"$run/co/bin/crustasium-tmux-status"
git -C "$run/co" commit -q -am second
git -C "$run/co" push -q origin main
second=$(head_of "$run/co")
install_host fresh >"$run/fresh3.out" 2>&1
check "a new commit on the remote is fetched and checked out" test "$(head_of "$(clone_of fresh)")" = "$second"
check "the report ends in the installed summary" grep -qx "fresh: installed ${second:0:9}" "$run/fresh3.out"

# a host whose scripts link into a checkout of its own: that one is used
mkdir -p "$run/hosts/own/home/work"
git clone -q "$run/remote.git" "$run/hosts/own/home/work/crustasium"
env -u XDG_CONFIG_HOME -u XDG_STATE_HOME HOME=$(home_of own) "$run/hosts/own/home/work/crustasium/install.sh" host >"$run/own-install.out" 2>&1
own=$(cd "$run/hosts/own/home/work/crustasium" && pwd -P)
check "install.sh host linked the host's own checkout for the next case" links_into own "$own"
git -C "$own" checkout -q --detach "$here"
install_host own >"$run/own.out" 2>&1
check "a host with its own checkout: it is moved to the workstation's commit" test "$(head_of "$own")" = "$second"
check "no second clone is made" test ! -e "$(clone_of own)"
check "the links are still into it" links_into own "$own"
check "the report ends in the installed summary" grep -qx "own: installed ${second:0:9}" "$run/own.out"

# a host installed before the rename: its scripts in ~/.local/bin carry the old
# names and link to files its checkout no longer has, so only an old name leads
# to the checkout, which is used, not cloned again
mkdir -p "$run/hosts/legacy/home/work" "$run/hosts/legacy/home/.local/bin"
git clone -q "$run/remote.git" "$run/hosts/legacy/home/work/crustasium"
legacy=$(cd "$run/hosts/legacy/home/work/crustasium" && pwd -P)
ln -s "$legacy/bin/claude-sessions" "$run/hosts/legacy/home/.local/bin/claude-sessions"
ln -s "$legacy/bin/claude-sidebar" "$run/hosts/legacy/home/.local/bin/claude-sidebar"
install_host legacy >"$run/legacy.out" 2>&1
check "a host with only old names linked: its checkout is found and used, not cloned again" test ! -e "$(clone_of legacy)"
check "its links are now the new ones, into the checkout" links_into legacy "$legacy"
check "and its old names link to the new files" test "$(readlink "$(home_of legacy)/.local/bin/claude-sessions")" = "$legacy/bin/crustasium-sessions"
check "the report ends in the installed summary" grep -qx "legacy: installed ${second:0:9}" "$run/legacy.out"

# a host with only the old command names in ~/.local/bin: the sidebar's commands
# the workstation runs there still reach it (the loop's own listing of its
# sessions is checked in gather.rs's tests). Its old sidebar script lists repos as
# the checkout's script does and echoes the arguments of any other verb, since
# the real script's verbs need a pane and a Claude Code the stub host lacks
mkdir -p "$run/hosts/oldonly/home/.local/bin" "$run/hosts/oldonly/home/work/proj/.git"
ln -s "$repo/bin/crustasium-sessions" "$run/hosts/oldonly/home/.local/bin/claude-sessions"
cat >"$run/hosts/oldonly/home/.local/bin/claude-sidebar" <<OLD
#!/bin/sh
[ "\$1" = repos ] && exec "$repo/bin/crustasium" repos
echo "claude-sidebar \$*"
OLD
chmod +x "$run/hosts/oldonly/home/.local/bin/claude-sidebar"
# host_ssh and the stand-ins it puts before the command, as the script defines them
eval "$(sed -n '/^old_names=/p; /^host_ssh() {/,/^}/p' "$sidebar")"
ssh_opts=()
check "a host with only the old names: the name host_ssh resolves is the old one" test "$(host_ssh oldonly 'echo "$sb"' </dev/null)" = claude-sidebar
# a host with both names runs the sidebar by the new one
mkdir -p "$run/hosts/both/home/.local/bin"
printf '#!/bin/sh\n' | tee "$run/hosts/both/home/.local/bin/claude-sidebar" >"$run/hosts/both/home/.local/bin/crustasium"
chmod +x "$run/hosts/both/home/.local/bin/claude-sidebar" "$run/hosts/both/home/.local/bin/crustasium"
check "a host with both names: the name host_ssh resolves is the new one" test "$(host_ssh both 'echo "$sb"' </dev/null)" = crustasium
for verb in "start /x/proj" "attach 7f74bdbc" "close-entry --pane %5 7f74bdbc"; do
  check "a host with only the old names: $verb reaches the old script" test "$(host_ssh oldonly "\$sb $verb" </dev/null)" = "claude-sidebar $verb"
done
check "a host with only the old names: repos, run by the new name, still lists its repos" grep -qx '~/work/proj' <(host_ssh oldonly '$sb' repos </dev/null 2>&1)

# a commit the remote lacks leaves the host as it was
echo '# three' >>"$run/co/bin/crustasium-tmux-status"
git -C "$run/co" commit -q -am third
# host $1's tree, its checkout $2's HEAD and status, and a digest of every file's bytes
snapshot() { (cd "$run/hosts/$1" && find . -not -path '*/.git/*' | sort; find . -type f -not -path '*/.git/*' -exec cksum {} + | sort; git -C "$2" rev-parse HEAD; git -C "$2" status --porcelain); }
before=$(snapshot own "$own")
install_host own >"$run/unpushed.out" 2>&1
check "a commit the remote lacks: the summary says to push first" grep -qx "own: not installed, commit $(git -C "$run/co" rev-parse HEAD | cut -c1-9) is not on the remote: push it first" "$run/unpushed.out"
check "the host's checkout is still at its commit and nothing was added" test "$(snapshot own "$own")" = "$before"
install_host newhost >"$run/unpushed-fresh.out" 2>&1
check "the same for a host that would have been cloned: push first" grep -q 'newhost: not installed, commit .* is not on the remote: push it first' "$run/unpushed-fresh.out"
check "and it has no clone, nor a half-made one" test ! -e "$(home_of newhost)/.local/share"
git -C "$run/co" reset -q --hard "$second"

# uncommitted changes to the host's checkout: left as they are, and named
echo '# edited' >>"$own/bin/crustasium-statusline"
before=$(snapshot own "$own")
install_host own "$here" >"$run/dirty.out" 2>&1
check "a checkout with uncommitted changes: the report names the file" grep -q 'own: .*M bin/crustasium-statusline' "$run/dirty.out"
check "the summary says why nothing was installed" grep -q 'own: not installed, uncommitted changes in ' "$run/dirty.out"
check "the checkout is as it was, edit and commit" test "$(snapshot own "$own")" = "$before" -a "$(tail -1 "$own/bin/crustasium-statusline")" = '# edited'
git -C "$own" checkout -q bin/crustasium-statusline

# an untracked file counts too, and is named
echo x >"$own/notes.txt"
before=$(snapshot own "$own")
install_host own "$here" >"$run/untracked.out" 2>&1
check "an untracked file: the report names it" grep -q 'own: .*?? notes.txt' "$run/untracked.out"
check "and nothing was installed" test "$(snapshot own "$own")" = "$before"
rm "$own/notes.txt"

# a settings.json of the host's own, file or link, is kept and the report says it differs
echo '{"own": 1}' >"$run/dot.json"
for kind in file link; do
  mkdir -p "$run/hosts/keep$kind/home/.claude"
  if [[ $kind == file ]]; then cp "$run/dot.json" "$(settings_of keep$kind)"; else ln -s "$run/dot.json" "$(settings_of keep$kind)"; fi
  install_host keep$kind >"$run/keep$kind.out" 2>&1
  check "own $kind: the settings.json is as it was" test "$(cat "$(settings_of keep$kind)")" = '{"own": 1}'
  check "own $kind: the report says it differs" grep -q "keep$kind: settings.json: it differs from host-settings.json at ${second:0:9}, left as it is" "$run/keep$kind.out"
  check "own $kind: the summary says it was kept" grep -qx "keep$kind: installed ${second:0:9}, differing settings.json kept" "$run/keep$kind.out"
  check "own $kind: the host side is installed all the same" links_into keep$kind "$(cd "$(clone_of keep$kind)" && pwd -P)"
done
check "own link: it is still the link" test -L "$(settings_of keeplink)"

# install.sh refusing (a script of the host's own in the way): the summary says the checkout moved, and is the last line
mkdir -p "$run/hosts/blocked/home/.local/bin"
echo own >"$run/hosts/blocked/home/.local/bin/crustasium-sessions"
check "install.sh host failing: the last line says the checkout is where it is" test "$(install_host blocked 2>&1 | tail -1)" = "blocked: checkout is at ${second:0:9}, install.sh host failed (1)"
check "and the host's own script is as it was" test "$(cat "$run/hosts/blocked/home/.local/bin/crustasium-sessions")" = own
# settings.json that cannot be written (~/.claude read-only, its skill directories in place): installed
mkdir -p "$run/hosts/nosettings/home/.claude/skills/wrap" "$run/hosts/nosettings/home/.claude/skills/strata"
chmod 555 "$run/hosts/nosettings/home/.claude"
check "settings.json not writable: the summary says installed, not written" test "$(install_host nosettings 2>&1 | tail -1)" = "nosettings: installed ${second:0:9}, settings.json not written"
check "and the host side is installed" links_into nosettings "$(cd "$(clone_of nosettings)" && pwd -P)"
chmod 755 "$run/hosts/nosettings/home/.claude"

# --tmux: the report to the log, the summary to tmux's message line
# no frame runs, so what asks for the frame's server fails
printf '#!/bin/sh\n[ "$1" != -L ] || exit 1\necho "$@" >>"%s/messages"\n' "$run" >"$run/bin/tmux"
chmod +x "$run/bin/tmux"
"$sidebar" install-host --tmux tmuxhost
check "--tmux: the message line gets the summary" grep -qxF "display-message tmuxhost: installed ${second:0:9}" "$run/messages"
check "--tmux: the log gets the whole report" grep -q 'tmuxhost: cloned ' "$run/crustasium.log"
check "a commit given by name is installed" test "$("$sidebar" install-host named "$here" | tail -1)" = "named: installed ${here:0:9}"
check "a name that is no commit installs nothing" test "$("$sidebar" install-host bad nope 2>&1 | tail -1)" = "bad: not installed, nope is no commit in $(cd "$run/co" && pwd)"
check "no host prints usage and exits 2" test "$("$sidebar" install-host 2>/dev/null; echo $?)" = 2
check "install-host --help says what it changes" grep -q "install.sh" <("$sidebar" install-host --help)

# an ssh that never finishes authenticating: the install ends within the bound,
# overridden here to 2s, and says so
export CLAUDE_SIDEBAR_AUTH_TIMEOUT=2
start=$EPOCHREALTIME
install_host hang >"$run/hang.out" 2>&1
elapsed=$(elapsed_ms "$start")
check "ssh that never authenticates: the report says authentication timed out" grep -qx 'hang: not installed, authentication timed out after 2s' "$run/hang.out"
check "it ends within the bound, with a margin, not at the real one" test "$elapsed" -ge 1500 -a "$elapsed" -lt 6000
check "and nothing is left of it on the host" test ! -e "$(home_of hang)/.local"
check "the hung ssh is killed, not left running" not_running "$(cat "$run/hang.pid")"
install_host --tmux hang >/dev/null 2>&1
check "--tmux: the log's last line, the summary, is the timeout" test "$(tail -1 "$run/crustasium.log")" = 'hang: not installed, authentication timed out after 2s'

# `:connect` on a host: the table has login = false, and the relay is opened,
# and has opened its master, before the install's first ssh. Run as the picker
# runs it, tmux's run-shell being the one thing stubbed
self=$sidebar
# the relay is a window of this check's own tmux server (lib.sh's), so the tmux
# stub is removed
rm "$run/bin/tmux"
: >"$run/ssh.log"
add_host() { # $1 hosts file, $2 alias
  (tmux() { [[ $1 == run-shell ]] && printf '%s\n' "$3" >"$run/run-shell"; return 0; }
    source <(sed -n '/^picker_add_host/,/^}/p' "$sidebar"); picker_add_host "$1" "$2")
}
add_host "$run/conf/hosts.toml" relayed
check ":connect writes the host with login = false" grep -qx 'login = false' "$run/conf/hosts.toml"
check ":connect runs install-host with the relay session named for the host" grep -q 'install-host --tmux --relay relayed relayed' "$run/run-shell"
sh -c "$(cat "$run/run-shell")" >/dev/null 2>&1
check "the relay was opened for the host" test "$(cut -d" " -f1 "$run/relay.log")" = relayed
check "the relay ran in the check's own tmux, not the usual one" test "$(cut -d" " -f2 "$run/relay.log")" = "$(cd "$TMUX_TMPDIR" && pwd -P)"
check "every ssh of the install came after the master was up" test "$(sort -u "$run/ssh.log")" = 'relayed master=yes'
check "the install went through" grep -qx "relayed: installed ${second:0:9}" "$run/crustasium.log"
# the master closes after authentication: the install fails at once with an ssh
# error, where ssh would log in by itself with no bound on the wait
start=$EPOCHREALTIME
install_host gone >"$run/gone.out" 2>&1
elapsed=$(elapsed_ms "$start")
check "the master gone after authentication: the install fails with an ssh error" grep -qx 'gone: not installed, ssh failed (255)' "$run/gone.out"
check "it fails at once, without waiting on a login" test "$elapsed" -lt 1500
check "and installs nothing" test ! -e "$(home_of gone)/.local"
# a relay that opens no master: the bound passes, nothing is installed
: >"$run/ssh.log"
start=$EPOCHREALTIME
install_host --relay nomaster nomaster >"$run/nomaster.out" 2>&1
elapsed=$(elapsed_ms "$start")
check "a relay that opens no master: authentication timed out, nothing installed" grep -q 'nomaster: not installed, authentication timed out: its relay opened no connection in 2s' "$run/nomaster.out"
check "it waited out the bound, no more" test "$elapsed" -ge 1500 -a "$elapsed" -lt 6000
check "and no ssh reached the host" test ! -s "$run/ssh.log"
exit $fail
