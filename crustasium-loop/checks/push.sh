#!/usr/bin/env bash
# Check `crustasium push HOST` against stub hosts: what lands in ~/.local/bin,
# the state files and ~/.claude/settings.json, and what the report says.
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
cp "$repo/host-side" "$repo/host-settings.json" "$run/co/"
while read -r source _; do
  case $source in '' | '#'*) continue ;; esac
  mkdir -p "$run/co/$(dirname "$source")"
  cp -p "$repo/$source" "$run/co/$source"
done <"$repo/host-side"
git -C "$run/co" init -q
git -C "$run/co" add .
git -C "$run/co" commit -q -m first
sidebar=$run/co/bin/crustasium

# a stub ssh: the host named is a HOME of its own, with the PATH in its `path`
# file (else the one that has no xclip), run through sh as ssh's remote would
# neither a real xclip nor pi, which the stub hosts then add as the case needs
base_path=$(PATH=$(path_without xclip) path_without pi)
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
exec env -u XDG_STATE_HOME HOME=\$dir/home PATH="\$path" sh -c "\$*"
STUB
chmod +x "$run/bin/ssh"
export PATH=$run/bin:$PATH

push() { PATH=$run/bin:$PATH "$sidebar" push "$@"; } # HOST, its report in the caller's hands
home_of() { echo "$run/hosts/$1/home"; }
bin_of() { echo "$run/hosts/$1/home/.local/bin"; }
state_of() { echo "$run/hosts/$1/home/.local/state/crustasium"; }
# the tree of host $1, then the target of its file $2 under HOME (empty unless a link) and that file's bytes
snapshot() { (cd "$run/hosts/$1" && find . | sort; readlink "home/$2"; cat "home/$2"); }
names="crustasium-state crustasium-sessions crustasium crustasium-statusline crustasium-tmux-status ask-strata"

# the host holds exactly what was pushed from $2 (a checkout's HEAD): the six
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
check "its ~/.local/bin holds the six scripts and the xclip stand-in, as files from HEAD" has_pushed plain "$run/co" yes
check "the report says the stand-in landed" grep -q 'xclip, the stand-in' "$run/plain.out"
check "the commit is recorded" test "$(cat "$(state_of plain)/commit")" = "$(git -C "$run/co" rev-parse HEAD)"
check "the stamp is recorded" test -s "$(state_of plain)/stamp"
check "the pushed crustasium-sessions runs on the host" test -z "$(HOME=$(home_of plain) XDG_STATE_HOME= "$(bin_of plain)/crustasium-sessions")"
skill_of() { echo "$(home_of "$1")/.claude/skills/wrap/SKILL.md"; } # HOST
check "the wrap skill is in the host's Claude skills directory, as HEAD has it" test "$(cat "$(skill_of plain)")" = "$(git -C "$run/co" show HEAD:skills/wrap/SKILL.md)"
check "the report says it was pushed" grep -qx 'plain: pushed ~/.claude/skills/wrap/SKILL.md' "$run/plain.out"
check "the strata skill is in the host's Claude skills directory, as HEAD has it" test "$(cat "$(home_of plain)/.claude/skills/strata/SKILL.md")" = "$(git -C "$run/co" show HEAD:skills/strata/SKILL.md)"
check "the usual tmux's config is at ~/.tmux-sidebar.conf, as HEAD has it" test "$(cat "$(home_of plain)/.tmux-sidebar.conf" 2>/dev/null)" = "$(git -C "$run/co" show HEAD:tmux/tmux-sidebar.conf 2>/dev/null || echo missing)"
check "the report says the usual tmux's config was pushed" grep -qx 'plain: pushed ~/.tmux-sidebar.conf' "$run/plain.out"
# the six scripts, xclip, the usual tmux's config, the two skills, settings.json,
# then the stamp and the commit
check "nothing but the files and the state is left behind" test "$(cd "$(home_of plain)" && find . -type f | wc -l | tr -d " ")" = 13

# a strata already on the host (another program's, as on linux-ws) stays as it was
mkdir -p "$(bin_of other)"
ln -s /usr/bin/true "$(bin_of other)/strata"
push other >"$run/other.out" 2>&1
check "a host with its own strata: ask-strata lands as a file from HEAD" test "$(cat "$(bin_of other)/ask-strata")" = "$(git -C "$run/co" show HEAD:bin/ask-strata)"
check "its strata is still the link it was" test "$(readlink "$(bin_of other)/strata")" = /usr/bin/true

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
echo '# edited' >>"$run/co/bin/crustasium-statusline"
push edited >"$run/edited.out" 2>&1
check "an uncommitted change is named as not pushed" grep -q 'not pushed.*bin/crustasium-statusline' "$run/edited.out"
check "the host has the file as HEAD has it, not as the working tree has it" has_pushed edited "$run/co" yes
git -C "$run/co" checkout -q bin/crustasium-statusline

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
echo '# two' >>"$run/co/bin/crustasium-tmux-status"
git -C "$run/co" commit -q -am second
push plain >"$run/plain2.out" 2>&1
check "a changed host-side file at a new commit is pushed" grep -qx 'plain: pushed crustasium-tmux-status' "$run/plain2.out"
check "the stamp changed" test "$(cat "$(state_of plain)/stamp")" != "$before_stamp"
check "the commit moved with it" test "$(cat "$(state_of plain)/commit")" = "$(git -C "$run/co" rev-parse HEAD)"

# a changed skill is pushed, and moves the stamp as a script does
before_stamp=$(cat "$(state_of plain)/stamp")
echo 'Changed.' >>"$run/co/skills/wrap/SKILL.md"
git -C "$run/co" commit -q -am third
push plain >"$run/plain3.out" 2>&1
check "a changed skill at a new commit is pushed" grep -qx 'plain: pushed ~/.claude/skills/wrap/SKILL.md' "$run/plain3.out"
check "the host has the changed skill" test "$(cat "$(skill_of plain)")" = "$(git -C "$run/co" show HEAD:skills/wrap/SKILL.md)"
check "the stamp changed with the skill" test "$(cat "$(state_of plain)/stamp")" != "$before_stamp"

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
chmod -x "$(bin_of plain)/crustasium-sessions"
push plain >/dev/null 2>&1
check "a script that lost its exec bit is pushed again" test -x "$(bin_of plain)/crustasium-sessions"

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
check "install.sh host linked its scripts for the next case" test -L "$run/hosts/linked/home/.local/bin/crustasium-sessions"
before=$(snapshot linked .local/bin/crustasium-sessions)
push linked >"$run/linked.out" 2>&1
check "a host with links is left untouched, and the report says so" grep -qx 'linked: left untouched' "$run/linked.out"
check "its links are as they were and nothing was created" test "$(snapshot linked .local/bin/crustasium-sessions)" = "$before"

# --tmux: the report to the log, the summary to tmux's message line
printf '#!/bin/sh\necho "$@" >>"%s/messages"\n' "$run" >"$run/bin/tmux"
chmod +x "$run/bin/tmux"
"$sidebar" push --tmux tmuxhost
check "--tmux: the message line gets the summary" grep -qxF 'display-message tmuxhost: pushed' "$run/messages"
check "--tmux: the log gets the whole report" grep -q 'tmuxhost: pushed crustasium-sessions' "$run/crustasium.log"

# a copy of the script outside any checkout names that, not git's error
mkdir -p "$run/loose/bin"
cp "$sidebar" "$run/loose/bin/"
check "push from outside a checkout names that and exits 1" grep -q 'no checkout of crustasium' <("$run/loose/bin/crustasium" push somehost 2>&1)
check "push with no host prints usage and exits 2" test "$("$sidebar" push 2>/dev/null; echo $?)" = 2
check "push --help says it puts what host-side lists" grep -q 'each file `host-side` lists' <("$sidebar" push --help)
# settings.json: written where the host has none. Its hooks, run as Claude Code
# runs them on the host, record a new session in the host's state files
settings_of() { echo "$(home_of "$1")/.claude/settings.json"; }
check "a host with none gets the sidebar's settings.json" cmp -s "$run/co/host-settings.json" "$(settings_of plain)"
check "the report says it was written" grep -qx 'plain: pushed settings.json' "$run/plain.out"
fire() { # $1 host, $2 hook event: each command the host's settings.json holds for it
  local home=$(home_of "$1") cmd
  jq -r --arg e "$2" '.hooks[$e][].hooks[].command' "$(settings_of "$1")" |
    while IFS= read -r cmd; do
      echo '{"session_id":"s1","cwd":"/x"}' |
        env -u XDG_STATE_HOME HOME="$home" PATH="$(bin_of "$1"):$base_path" sh -c "$cmd"
    done
}
session_state() { jq -r .state "$(home_of "$1")/.local/state/crustasium/s1.json" 2>/dev/null; }
fire plain SessionStart
check "SessionStart through the pushed settings: a session is recorded, idle" test "$(session_state plain)" = idle
fire plain UserPromptSubmit
check "UserPromptSubmit through them: working" test "$(session_state plain)" = working
fire plain Stop
check "Stop through them: idle again" test "$(session_state plain)" = idle
check "every command in it is a script the push puts on the host" test -z "$(jq -r '.. | .command? // empty' "$run/co/host-settings.json" | awk '{sub(/^~\/.local\/bin\//, ""); print $1}' | sort -u | while read -r n; do grep -q " $n\$" "$run/co/host-side" || echo "$n"; done)"

# a host with a settings.json of its own, a link too, keeps it and is told how to replace it
echo '{"own": 1}' >"$run/dot.json"
for kind in file link; do
  mkdir -p "$run/hosts/own$kind/home/.claude"
  if [[ $kind == file ]]; then cp "$run/dot.json" "$(settings_of own$kind)"; else ln -s "$run/dot.json" "$(settings_of own$kind)"; fi
  push own$kind >"$run/own$kind.out" 2>&1
  check "own $kind: the settings.json is as it was" test "$(cat "$(settings_of own$kind)")" = '{"own": 1}'
  check "own $kind: the report says so and names --settings" grep -q "own$kind: settings.json: it differs from host-settings.json at HEAD, left as it is; push --settings" "$run/own$kind.out"
  check "own $kind: the summary says it was kept" grep -qx "own$kind: pushed, differing settings.json kept" "$run/own$kind.out"
  check "own $kind: the scripts landed" has_pushed own$kind "$run/co" yes
done
check "own link: it is still the link" test -L "$(settings_of ownlink)"

# --settings replaces it, the first backup being the host's own and never lost
push --settings ownfile >"$run/s1.out" 2>&1
check "--settings: the host has the sidebar's file" cmp -s "$run/co/host-settings.json" "$(settings_of ownfile)"
check "--settings: the host's own is the backup" test "$(cat "$(settings_of ownfile).bak")" = '{"own": 1}'
check "--settings: the report names the backup" grep -q "kept the host settings.json as .claude/settings.json.bak" "$run/s1.out"
echo '{"own": 2}' >"$(settings_of ownfile)"
push --settings ownfile >"$run/s2.out" 2>&1
check "a second --settings: the sidebar's file again" cmp -s "$run/co/host-settings.json" "$(settings_of ownfile)"
check "a second --settings: the host's original is still the .bak" test "$(cat "$(settings_of ownfile).bak")" = '{"own": 1}'
check "a second --settings: what it displaced is kept too" grep -q '"own": 2' "$(settings_of ownfile)".bak.*
push --settings ownfile >"$run/s3.out" 2>&1
check "--settings on the sidebar's own file changes nothing" grep -qx 'ownfile: up to date' "$run/s3.out"
push --settings ownlink >/dev/null 2>&1
check "--settings on a link: the link is kept as the backup" test -L "$(settings_of ownlink).bak"
check "--settings on a link: the host has the sidebar's file in its place" cmp -s "$run/co/host-settings.json" "$(settings_of ownlink)"
check "--settings on a link: its target is untouched" test "$(cat "$run/dot.json")" = '{"own": 1}'
"$sidebar" push --settings --tmux flagorder >/dev/null 2>&1
check "--settings and --tmux parse in either order" grep -q 'flagorder: pushed settings.json' "$run/crustasium.log"
check "push --help names --settings" grep -q -- '--settings' <("$sidebar" push --help)

# a session started before a push that changes the scripts goes on recording:
# the hooks run the script at its fixed path each time, and a push replaces it
# whole, so a hook firing during the push runs the old script or the new, never a half
fire plain SessionStart
fire plain UserPromptSubmit
{ for i in $(seq 40); do fire plain PostToolUse || echo failed; done; } >"$run/during.out" 2>&1 &
firing=$!
echo '# three' >>"$run/co/bin/crustasium-state"
git -C "$run/co" commit -q -am third
push plain >"$run/plain3.out" 2>&1
wait $firing
check "the push replaced crustasium-state while the session's hooks were firing" grep -qx 'plain: pushed crustasium-state' "$run/plain3.out"
check "no hook failed during the push" test ! -s "$run/during.out"
fire plain Stop
check "the session started before the push still records its state after it" test "$(session_state plain)" = idle
fire plain UserPromptSubmit
check "and is working on its next prompt" test "$(session_state plain)" = working
check "the script it ran is the one the push put there" test "$(tail -1 "$(bin_of plain)/crustasium-state")" = '# three'

# a copy an earlier push wrote, left behind when host-settings.json changes, is
# not told from a host's own: the report says it differs and names --settings
echo '{"hooks": {}}' >"$(settings_of ownfile)"
push ownfile >"$run/stale-settings.out" 2>&1
check "a stale copy of the sidebar's settings.json is kept, and reported as differing" grep -q "ownfile: settings.json: it differs from host-settings.json at HEAD, left as it is; push --settings" "$run/stale-settings.out"
check "and is as it was" test "$(cat "$(settings_of ownfile)")" = '{"hooks": {}}'
# the pi extension goes only where pi is on the host's PATH, beside another
# tool's extension, which is left as it was
ext=.pi/agent/extensions
mkdir -p "$run/stubpi" "$run/hosts/withpi/home/$ext"
printf '#!/bin/sh\nexit 0\n' >"$run/stubpi/pi"
chmod +x "$run/stubpi/pi"
echo "$run/stubpi:$base_path" >"$run/hosts/withpi/path"
echo 'export default function () {}' >"$run/hosts/withpi/home/$ext/herdr-agent-state.ts"
push withpi >"$run/withpi.out" 2>&1
check "a host with pi: the extension is pushed, as HEAD has it" test "$(cat "$(home_of withpi)/$ext/crustasium.ts")" = "$(git -C "$run/co" show HEAD:pi/crustasium.ts)"
check "its report says so" grep -qx "withpi: pushed ~/$ext/crustasium.ts" "$run/withpi.out"
check "another tool's extension there is as it was" test "$(cat "$(home_of withpi)/$ext/herdr-agent-state.ts")" = 'export default function () {}'
check "and nothing else is in the directory" test "$(ls "$(home_of withpi)/$ext" | tr '\n' ' ')" = 'crustasium.ts herdr-agent-state.ts '
# a host whose pi extension is a link is left untouched, with pi found or not
for case in linkedext-nopi linkedext-pi; do
  mkdir -p "$run/hosts/$case/home/$ext" "$run/hosts/$case/home/dot"
  echo 'own' >"$run/hosts/$case/home/dot/ext.ts"
  ln -s "$run/hosts/$case/home/dot/ext.ts" "$run/hosts/$case/home/$ext/crustasium.ts"
done
echo "$run/stubpi:$base_path" >"$run/hosts/linkedext-pi/path"
# whether push to $1 reported it left untouched and its snapshot, taken of its
# file $2, is still $before
unchanged_by_push() { # $1 host, $2 file under HOME
  grep -qx "$1: left untouched" "$run/$1.out" &&
    [[ $(snapshot "$1" "$2") == "$before" ]]
}
for case in linkedext-nopi linkedext-pi; do
  before=$(snapshot "$case" "$ext/crustasium.ts")
  push $case >"$run/$case.out" 2>&1
  check "$case: the report says the host is left untouched" grep -qx "$case: left untouched" "$run/$case.out"
  check "$case: push ran and none of its files changed" unchanged_by_push "$case" "$ext/crustasium.ts"
done
# a host whose usual tmux config is a link of its own is left untouched
mkdir -p "$run/hosts/ownconf/home/dot"
echo 'own' >"$run/hosts/ownconf/home/dot/tmux-sidebar.conf"
ln -s "$run/hosts/ownconf/home/dot/tmux-sidebar.conf" "$run/hosts/ownconf/home/.tmux-sidebar.conf"
before=$(snapshot ownconf .tmux-sidebar.conf)
push ownconf >"$run/ownconf.out" 2>&1
check "a host whose ~/.tmux-sidebar.conf is a link: left untouched, none of its files changed" unchanged_by_push ownconf .tmux-sidebar.conf
check "a host without pi has no ~/.pi at all" test ! -e "$(home_of plain)/.pi"
check "the stamp is the same with and without pi" test "$(cat "$(state_of withpi)/stamp")" = "$(cat "$(state_of plain)/stamp")"
second_push_changes_nothing withpi >/dev/null 2>&1 && echo "ok    a second push to the host with pi changes nothing" || { echo "FAIL  a second push to the host with pi changes nothing"; fail=1; }
exit $fail
