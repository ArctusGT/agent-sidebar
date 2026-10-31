#!/usr/bin/env bash
# Check `claude-sidebar push HOST`: to a host with nothing installed it puts the
# host side in ~/.local/bin, from the checkout's HEAD and not its working tree,
# naming a changed file as not pushed; a second push changes nothing; the stamp
# is the same on a host with a real xclip as on one without and moves with a
# host-side file, the commit beside it; the xclip stand-in lands only where the
# host has none, and one an earlier push left is removed once the host has
# one; a script that lost its exec bit is pushed again; a missing jq, bash 5, tmux or curl, and a missing claude, are
# named with the scripts still landing; a host installed with install.sh host is
# left as it was; `--tmux` writes the log and ends in a tmux message.
#   push.sh          (no arguments)
# The checkout is a scratch git repo holding copies of the host-side files, so
# a commit and a changed file there touch nothing real. A stub ssh runs each
# command on a host of its own: a HOME under the scratch directory and a PATH
# kept in a file there. Changes nothing outside its temporary directory, under
# ${TMPDIR:-/tmp}.
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }
[[ $1 == --help ]] && { usage; exit 0; }
(( $# == 0 )) || { usage >&2; exit 2; }
source "$(dirname "$0")/lib.sh"
run=$(mktemp -d "${TMPDIR:-/tmp}/chkpush.XXXXXX")
trap 'rm -rf "$run"' EXIT
export TMPDIR=$run GIT_AUTHOR_NAME=x GIT_AUTHOR_EMAIL=x@x GIT_COMMITTER_NAME=x GIT_COMMITTER_EMAIL=x@x

# a checkout of the host-side files as this checkout has them, in one commit
mkdir -p "$run/co/bin" "$run/bin"
cp "$repo/host-side" "$run/co/"
while read -r source _; do
  case $source in '' | '#'*) continue ;; esac
  cp -p "$repo/$source" "$run/co/$source"
done <"$repo/host-side"
git -C "$run/co" init -q
git -C "$run/co" add .
git -C "$run/co" commit -q -m first
sidebar=$run/co/bin/claude-sidebar

# a stub ssh: the host named is a HOME of its own, with the PATH in its `path`
# file (else the one that has no xclip), run through sh as ssh's remote would
base_path=$(path_without xclip)
cat >"$run/bin/ssh" <<STUB
#!/bin/sh
while [ "\${1#-}" != "\$1" ]; do
  case \$1 in -o) shift ;; esac
  shift
done
host=\$1
shift
dir=$run/hosts/\$host
mkdir -p "\$dir/home"
path=\$(cat "\$dir/path" 2>/dev/null || echo '$base_path')
exec env -u XDG_STATE_HOME HOME=\$dir/home PATH=\$path sh -c "\$*"
STUB
chmod +x "$run/bin/ssh"
export PATH=$run/bin:$PATH

push() { PATH=$run/bin:$PATH "$sidebar" push "$@"; } # HOST, its report in the caller's hands
home_of() { echo "$run/hosts/$1/home"; }
bin_of() { echo "$run/hosts/$1/home/.local/bin"; }
state_of() { echo "$run/hosts/$1/home/.local/state/claude-sidebar"; }
names="claude-session-state claude-sessions claude-sidebar claude-statusline claude-tmux-status"

# the host holds exactly what was pushed from $2 (a checkout's HEAD): the five
# scripts as files, identical to HEAD's, and xclip only if $3 is yes
has_pushed() { # $1 host, $2 checkout, $3 xclip yes or no
  local name want=$names bin
  bin=$(bin_of "$1")
  [[ $3 == yes ]] && want="$want xclip"
  [[ $(cd "$bin" && ls -A | tr '\n' ' ') == "$(printf '%s\n' $want | sort | tr '\n' ' ')" ]] || return 1
  for name in $names; do
    [[ -f $bin/$name && ! -L $bin/$name && -x $bin/$name ]] &&
      [[ $(git -C "$2" show "HEAD:bin/$name") == "$(cat "$bin/$name")" ]] || return 1
  done
  [[ $3 == no ]] || [[ $(git -C "$2" show HEAD:bin/xclip-from-workstation) == "$(cat "$bin/xclip")" ]]
}

push plain >"$run/plain.out" 2>&1
check "a host with nothing installed: exits 0 and ends in a summary" grep -qx 'plain: pushed' "$run/plain.out"
check "its ~/.local/bin holds the five scripts and the xclip stand-in, as files from HEAD" has_pushed plain "$run/co" yes
check "the report says the stand-in landed" grep -q 'xclip, the stand-in' "$run/plain.out"
check "the commit is recorded" test "$(cat "$(state_of plain)/commit")" = "$(git -C "$run/co" rev-parse HEAD)"
check "the stamp is recorded" test -s "$(state_of plain)/stamp"
check "the pushed claude-sessions runs on the host" test -z "$(HOME=$(home_of plain) XDG_STATE_HOME= "$(bin_of plain)/claude-sessions")"
# the five scripts, xclip, then the stamp and the commit
check "nothing but the files and the state is left behind" test "$(cd "$(home_of plain)" && find . -type f | wc -l | tr -d " ")" = 8

# a second push from the same commit writes nothing
second_push_changes_nothing() { # $1 host
  local home before
  home=$(home_of "$1")
  before=$(find "$home" | sort)
  touch "$run/stamp"
  sleep 1 # a filesystem with whole-second times would hide a write
  push "$1" >"$run/$1.second" 2>&1 || return 1
  grep -qx "$1: up to date" "$run/$1.second" &&
    [[ $(find "$home" | sort) == "$before" && -z $(find "$home" -newer "$run/stamp") ]]
}
check "a second push reports up to date and changes nothing" second_push_changes_nothing plain

# a working tree change is not pushed, and is named
echo '# edited' >>"$run/co/bin/claude-statusline"
push edited >"$run/edited.out" 2>&1
check "an uncommitted change is named as not pushed" grep -q 'not pushed.*bin/claude-statusline' "$run/edited.out"
check "the host has the file as HEAD has it, not as the working tree has it" has_pushed edited "$run/co" yes
git -C "$run/co" checkout -q bin/claude-statusline

# a real xclip on the host's PATH: the stand-in stays off, and the stamp is the same
mkdir -p "$run/realx"
printf '#!/bin/sh\nexit 1\n' >"$run/realx/xclip"
chmod +x "$run/realx/xclip"
mkdir -p "$run/hosts/withx"
echo "$run/realx:$base_path" >"$run/hosts/withx/path"
push withx >"$run/withx.out" 2>&1
check "a host with xclip: no stand-in lands" has_pushed withx "$run/co" no
check "its report says it has one" grep -q 'withx: xclip: the host has .*realx/xclip' "$run/withx.out"
check "the stamp is the same with and without a real xclip" test "$(cat "$(state_of withx)/stamp")" = "$(cat "$(state_of plain)/stamp")"

# a second commit changing a host-side file moves the stamp and the commit
before_stamp=$(cat "$(state_of plain)/stamp")
echo '# two' >>"$run/co/bin/claude-tmux-status"
git -C "$run/co" commit -q -am second
push plain >"$run/plain2.out" 2>&1
check "a changed host-side file at a new commit is pushed" grep -qx 'plain: pushed claude-tmux-status' "$run/plain2.out"
check "the stamp changed" test "$(cat "$(state_of plain)/stamp")" != "$before_stamp"
check "the commit moved with it" test "$(cat "$(state_of plain)/commit")" = "$(git -C "$run/co" rev-parse HEAD)"

# a stand-in left by an earlier push is removed once the host has a real xclip
mkdir -p "$run/hosts/stale"
push stale >/dev/null 2>&1
check "the first push to the host left the stand-in" test -f "$(bin_of stale)/xclip"
echo "$run/realx:$base_path" >"$run/hosts/stale/path"
push stale >"$run/stale.out" 2>&1
check "a stand-in an earlier push left is removed where the host now has xclip" test ! -e "$(bin_of stale)/xclip"
check "the report says it removed the stand-in" grep -q 'removed the stand-in' "$run/stale.out"
check "the host's own script files are all still there" has_pushed stale "$run/co" no
# a script that lost its exec bit is replaced, though its content is the same
chmod -x "$(bin_of plain)/claude-sessions"
push plain >/dev/null 2>&1
check "a script that lost its exec bit is pushed again" test -x "$(bin_of plain)/claude-sessions"

# a prerequisite the host lacks is named, and the scripts land
mkdir -p "$run/hosts/nojq"
(PATH=$base_path path_without jq) >"$run/hosts/nojq/path"
push nojq >"$run/nojq.out" 2>&1
check "a host without jq: the summary names jq" grep -qx 'nojq: pushed, missing jq' "$run/nojq.out"
check "the scripts landed all the same" has_pushed nojq "$run/co" yes

mkdir -p "$run/hosts/noclaude"
(PATH=$base_path path_without claude) >"$run/hosts/noclaude/path"
push noclaude >"$run/noclaude.out" 2>&1
check "a host with no claude on its PATH is named" grep -qx 'noclaude: pushed, no claude on PATH' "$run/noclaude.out"

# a host installed with install.sh host from its own checkout keeps its links,
# and nothing else is written
mkdir -p "$run/hosts/linked/home"
HOME=$run/hosts/linked/home GIT_CONFIG=$run/linked.gitconfig "$repo/install.sh" host >"$run/install.out" 2>&1
check "install.sh host linked its scripts for the next case" test -L "$run/hosts/linked/home/.local/bin/claude-sessions"
before=$(cd "$run/hosts/linked" && find . | sort; readlink "$run/hosts/linked/home/.local/bin/claude-sessions")
push linked >"$run/linked.out" 2>&1
check "a host with links is left untouched, and the report says so" grep -qx 'linked: left untouched' "$run/linked.out"
check "its links are as they were and nothing was created" test "$(cd "$run/hosts/linked" && find . | sort; readlink "$run/hosts/linked/home/.local/bin/claude-sessions")" = "$before"

# --tmux: the report to the log, the summary to tmux's message line
printf '#!/bin/sh\necho "$@" >>"%s/messages"\n' "$run" >"$run/bin/tmux"
chmod +x "$run/bin/tmux"
"$sidebar" push --tmux tmuxhost
check "--tmux: the message line gets the summary" grep -qxF 'display-message tmuxhost: pushed' "$run/messages"
check "--tmux: the log gets the whole report" grep -q 'tmuxhost: pushed claude-sessions' "$run/claude-sidebar.log"

# a copy of the script outside any checkout names that, not git's error
mkdir -p "$run/loose/bin"
cp "$sidebar" "$run/loose/bin/"
check "push from outside a checkout names that and exits 1" grep -q 'no checkout of agent-sidebar' <("$run/loose/bin/claude-sidebar" push somehost 2>&1)
check "push with no host prints usage and exits 2" test "$("$sidebar" push 2>/dev/null; echo $?)" = 2
check "push --help lists the files it puts on a host" grep -q 'claude-tmux-status, claude-sidebar and' <("$sidebar" push --help)
exit $fail
