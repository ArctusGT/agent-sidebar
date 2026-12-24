# agent-sidebar

For whoever builds, checks or runs the Claude sessions sidebar: a tmux frame
listing every Claude session on this host and on each remote host it reaches.

## Build and check

On the workstation, from the repo root:

    cargo test --locked --manifest-path claude-sidebar-loop/Cargo.toml
    claude-sidebar-loop/checks/replay-state.sh
    claude-sidebar-loop/checks/compare-sessions.sh
    claude-sidebar-loop/checks/e2e.sh

`cargo test` should end in `test result: ok`, `replay-state.sh` prints each
sequence's state words and exits 0 with no `FAIL`, `compare-sessions.sh` prints
`identical` or `DIFFER` for each output it compares, and `e2e.sh` one `ok` or
`FAIL` line per case, among the timings it prints. The checks build the binary into
`claude-sidebar-loop/target/` when it is missing.

`claude-sidebar-loop/checks/` holds the scripts that check the sidebar and the
binary (`--help` says what each does): `attach.sh` drives `attach`, `push.sh` drives `push` to stub hosts,
`respawn.sh`, `keys.sh`, `close-pane.sh`, `close-entry.sh` and `e2e.sh` drive a sidebar or its
keys, `picker.sh` drives the frame's `M-Space` picker against stub hosts,
`stale.sh` checks that a session idle past the stale cutoff leaves the sidebar
and is listed first in the picker, and that choosing it shows it. It also checks
that a repo holding a hotkey keeps its stale session in its slot, where `pick N`
shows it,
`wait-daemon.sh` drives the `claude-tmux-status` hook for a daemon job,
`unanswered-host.sh` drives a loop against three stub hosts, one answering at once, one
after 2 s and one failing after 3 s,
`workstations.sh` drives jumps and a gather from two workstations against one host,
`replay-state.sh` replays hook events through `claude-session-state` and prints
the state word after each (`replay-state.txt` holds the sequences it checks),
`compare-sessions.sh` and `compare-rows.py` compare the binary with
`claude-sessions` and with an earlier revision, `stopped-subagents.sh` checks
that both gathers leave out a subagent whose transcript ends in an interrupt,
`interrupted-turn.sh` that both close the turn of a session whose own transcript
ends in one, `agent-session.sh` checks that both gathers list a session another
account runs (see below), and that a directory under another account's home
starts through `claude-agent`, `profile.sh` measures
processor (CPU) use, and `install.sh` runs the repo's installer for each role
under a scratch HOME, and `decoy.sh` runs the others that source `lib.sh` with
`TMUX` naming a decoy server and checks that none sends it a command. Each runs in a directory
of its own, and in tmux servers of its own where it needs one, so none touches
the usual tmux, the tmux it was started from or a running sidebar's cache.
`SIDEBAR` and `BINARY` choose the script
and binary the sidebar's checks run, by default this repo's
`bin/claude-sidebar` and the crate's release build; `install.sh` always runs
the repo's installer and its build.

## Run the sidebar

On the workstation, outside tmux:

    tmux-frame

A frame opens: a tmux of its own with no bar, the sidebar on the left and the
usual tmux on the right, bar and windows as always. The frame binds no
prefix, so every tmux key reaches the right pane, and `prefix f` there
switches only that pane. Detaching the right pane closes the frame.

## Install on a host

On the workstation, from a clone of this repo:

    ./install.sh workstation

Each script lands in `~/.local/bin` as a symlink into the clone, and the
frame's config as `~/.tmux-frame.conf`, so a pull updates them. The binary is
built from the clone and copied to `~/.local/bin/claude-sidebar-loop`; run
`install.sh` again after a pull to rebuild it. `workstation` installs the host
side below and adds `ssh-tmux`, `ssh-tmux-clipboard`, which `ssh-tmux` runs,
`tmux-frame` and `tmux-mirror`.

`install.sh` names any prerequisite that is missing (`--help` lists them per
role), or a target already holding a file or a link elsewhere, and then
changes nothing. A second run prints `nothing to change`.

A remote host needs no clone and no build. From the workstation:

    claude-sidebar push HOST

puts the host side on HOST (an ssh destination, as the hosts file names
them) from the clone's last commit, never its working tree, and `:connect` in
the picker runs it for the host it adds. The host side is what `host-side`
lists, which `install.sh host` links from a clone on the host itself and `push`
copies as files: `claude-sessions`, the three scripts the hooks and status line
call (`claude-session-state`, `claude-statusline`, `claude-tmux-status`),
`claude-sidebar`, which the workstation runs there as
`claude-sidebar attach` to open a background session, `claude-sidebar repos` to
list the host's git repos and `claude-sidebar start` to start a new session in
one of them or in `~`, and `xclip`, a stand-in for Claude Code's image paste
(below), which `push` leaves off a host with a real one, and removes where an
earlier push left it. It also holds the `wrap` skill, at
`~/.claude/skills/wrap/SKILL.md`, which the picker's `:wrap` types into a
session so its agent reports what is left before it is closed.
`claude-sidebar push --help` says the rest: the state a host keeps, and its
`~/.claude/settings.json`. A host where any of the five scripts, or the skill,
is a link, as its own `install.sh host` makes them, is left untouched.

## What a host's configuration wires in

The configuration itself stays with the host's own tmux and Claude Code
configuration (dotfiles, for the Maintainer's hosts).

**Claude Code** (`~/.claude/settings.json`): the hooks that record each
session's state and mark a finished turn or a question, and the status line,
each a command under `~/.local/bin/` (`claude-session-state --help` says what
each event does). They are listed in `host-settings.json`; `push --help` says
when it becomes the host's `settings.json`. A host with settings of its own gets
those hooks added by hand.

**The usual tmux**, the one the frame's right pane attaches to:

- hooks running `claude-sidebar kick` on `client-session-changed` and
  `session-window-changed`, so a running sidebar rebuilds at once
- `@claude_wait` unset on `after-select-window` and
  `client-session-changed`
- `Cmd+Left`, `Cmd+Up` and `Cmd+Down` (sent as `C-M-arrow`) at a window's edge
  running `claude-sidebar edge SIDE #{client_tty} #{pane_id} #{@ssh_tmux}`
- `M-MouseDrag1Pane` keeping the drag's start pane in its window's
  `@drag_src`, which `tmux-mirror drop` takes for the mirror float; on a
  remote host's tmux too, to mirror its panes
- `detach-on-destroy off`, so closing a session's last window does not end
  the frame or an `ssh-tmux` relay

**The terminal** sends Option as Alt (Ghostty: `macos-option-as-alt = true`)
and `Cmd+arrow` as `Ctrl+Option+arrow`, since tmux has no `Cmd` modifier.

**The hosts** come from `~/.config/claude-sidebar/hosts.toml` (under
`$XDG_CONFIG_HOME` where it is set), a table per remote host in the order the
sidebar lists them. `name` is the host's heading and the name of the tmux
session relaying it, so it holds no `.` or `:`; `ssh` is a `Host` alias from
`~/.ssh/config`, which keeps the user and the real hostname, so this file names
neither. With no file the sidebar lists the workstation alone.

    [[host]]
    name = "remote-1"
    ssh = "remote-1"
    login = false

`login = false` keeps the sidebar's polls from logging in to a host: they ride
only the master connection its `ssh-tmux` relay opens, and the host shows
unreachable while no relay is connected. It is for a host whose key asks for
approval at each signature (Secretive with Touch ID), where a poll would raise
a prompt nobody sees and wait on it.

`:connect` in the `M-Space` picker adds one: as soon as it is typed the picker
lists the `Host` aliases of `~/.ssh/config` (and the files it `Include`s,
wildcards left out) that the file lacks, filtered by what follows it, Tab
completes it, and Enter appends the one picked, or the one named, as a table,
its `name` the alias with `.` and `:` made `-` (and a number after it where
another host, or `local`, has the name). The loop rereads the file at each
gather. The new host runs the hook side once `:connect` has pushed it there
(its summary, such as `iot-1: pushed, missing jq`, shows in tmux's message
line, and the whole report is in `${TMPDIR:-/tmp}/claude-sidebar.log`).

A relay's client on its host is recorded there, by pid, as
`@relay_client_<workstation>` (the workstation being `CLAUDE_SIDEBAR_WORKSTATION`,
else `uname -n` up to its first `.`, each byte but a letter, digit or `_` made
`_`), and the jumps, the gather and the hook side find the host's client by it.
Several workstations can therefore relay to one host, and a host can run a frame
of its own, each moving and reading only its own client. A relay the
sidebar did not open, such as a sesh entry running `ssh-tmux`, is used where its
`ssh-tmux` destination is the host's `ssh`.

Update the workstations' `ssh-tmux` and each host's hook side together: a relay
opened by an older `ssh-tmux` records the old `@relay_client` option, which the
new readers do not look for, so its jumps, closes, gathers and waits find no
client until it reconnects through the new `ssh-tmux`.

## Pasting an image into a remote Claude Code

Ctrl+V in Claude Code on Linux looks for an image with `xclip` or `wl-paste`,
which a remote host without a display lacks. Inside an `ssh-tmux` relay the
host's `xclip` (`bin/xclip-from-workstation`) answers instead, with the image on
the workstation's clipboard: `ssh-tmux` runs `ssh-tmux-clipboard`, which serves
that image as PNG on a unix socket, and forwards the socket to the host's
`~/.cache/ssh-tmux/clipboard.sock` on each connection, so a reconnect binds it
again. Where the clipboard holds no image, or no relay is connected, the
stand-in exits 1 as a missing `xclip` does, so Claude Code goes on to
`wl-paste`, and a plain `ssh` to the host is unchanged. It answers only the two
calls Claude Code makes; text paste never touches the host's clipboard.

The listener reads the clipboard with `wl-paste --type image/png` on Linux
(Wayland), and on macOS with `pngpaste -` where installed, else `osascript`.
`ssh-tmux-clipboard --help` says how it finds the Wayland session under tmux;
with none it answers 404. `claude-sidebar-loop/checks/clipboard.sh` checks the
Wayland side against the live clipboard, so it needs a Wayland session.

`install.sh` requires `curl` on every host, which the stand-in runs, and the
stand-in shadows a real `xclip` in `~/.local/bin`: every call but the two above
fails. sshd does not remove the socket of a dropped connection unless
`StreamLocalBindUnlink yes` is set, so `ssh-tmux` removes it over ssh before
each connection and the sshd line is not needed.

## The sidebar

The sidebar lists every Claude session on the workstation and on each host
its hosts file lists, under one heading per host, but for a session idle past
the stale cutoff with nothing running, which leaves the sidebar for the top of
the `M-Space` picker. A repo holding a hotkey also keeps it in its slot, behind
any session of that repo that is not stale. Each entry
shows Clawd, Claude Code's mascot, beside its number, repo, name, then state,
time in that state, a magenta `●` where its window carries `@claude_wait` (a
turn ended or a question came while nobody looked; the sidebar is what
shows it), the first six characters of its session id, dimmed (for a session
another account runs, `@` and the account instead; see below), running subagents (`+N`) and, once its turn is over, the Bash
tool commands still running under it (`$N`, a dev server or test run it
started in the background). Clawd is orange and runs while the session
works, yellow while it waits on you, looking about, stamping and
waving every few seconds, and squatting too while its subagents work, and grey
while it is idle, squatting over and over while its subagents still work, or
checking his watch over and over while only shells (`$N`) still run in the
background, and asleep, a `z` rising as he breathes, once it has idled over
an hour with nothing running. He
wears a bandana in the session's own colours, the same on every refresh. The
entry ends in a line across the sidebar showing its context use: filled up to
the share used, green over its first quarter, then yellow, orange and red,
with the percentage at its end, and all grey before the session reports any.
At or past `CLAUDE_CTX_WARN` percent (default 50) the filled part and
percentage turn red, the cue to hand off and clear. A session that is not
the one the frame's right pane shows plays a sound on the workstation when it
starts waiting (Ping) or its turn closes (Glass), through `afplay`, or on Linux
`pw-play` or `paplay` (freedesktop's `message-new-instant` and `complete`);
several changes in one gather play one sound, the request one where any is a
wait. Only a change between two gathers plays, so a sidebar starting, or a host
answering again, is silent, and a remote host never plays. Each workstation
decides for itself; `CLAUDE_SIDEBAR_CHIME=off` turns it off. A host whose poll
has failed shows `unreachable` beside its heading; one that has not answered since
the sidebar started is listed with no sessions. The list comes from the same
session files and process table read in-process on the workstation, rebuilt
every second and at once when a tmux client changes session or window, and from
`claude-sessions` on each remote host. Each remote host is polled on its own,
one poll at a time over one shared ssh connection, each starting a second after
the last ended, or at once on a kick, and a rebuild reads the latest answer
kept for each, so a host that does not answer holds up no other.

### A session another account runs

`claude-agent DIR` runs Claude Code as the local account `agent`, through
`sudo`. That account runs none of the hooks, and the sidebar reads nothing it
writes, so its session is found from outside: a pane whose foreground process is
`sudo` running claude is an entry, with its state from the glyph in the pane's
title (`✳` idle, `◐` or `◑` working), its name the title, its repo the `DIR`
`claude-agent` was given, and `@agent`, the account, in its status line where
another entry shows its session id (`root` where `sudo` names no `--user`). A
pane with no glyph in its title is left out. The title is shown as text and
used as nothing else.

The entry cannot show what only the session knows: its age in the state,
context use, subagents and shells are absent, not guessed, its id is one the
sidebar made up from the pane, and nothing in it goes waiting or carries the
unseen `●`. A jump, `M-w` and the frame's up and down treat it as any pane.

Starting a session in a directory under another account's home (a sibling of
`$HOME`) runs `claude-agent DIR` where that is on the PATH, and else is refused
with a message in tmux's line. The directory is not made if missing, since this
account cannot make anything there. The picker and a hotkey start through
`start`, so both do.

These are the default keys, and the file below rebinds the ones it names.

| key | does |
|---|---|
| click, or `Enter` in the sidebar | show that session in the right pane |
| `Up`, `Down`, `k`, `j` or the wheel in the sidebar | move its cursor an entry |
| `Esc` in the sidebar | move into the right pane |
| `M-1` … `M-9`, `M-0` | the same for the entry numbered 1 to 9, and 0, the tenth; for a number held by a repo with no session, start one there, unless its host is no longer listed (see below) |
| `M-Shift-1` … `M-Shift-9`, `M-Shift-0` | give that number to the repo of the session on show, so `M-N` comes back to it, taking it from any repo that held it; for the number that repo holds already, take it away |
| `M-s` | move into the sidebar, and back out |
| `M-w` | close the pane with focus: a float of the frame, or in the right pane the usual tmux's active pane, on its host where the window is an `ssh-tmux` relay (nothing, where the host has no relay client recorded for this workstation), or for a pane running Claude the same prompt as for an entry, for its window; in the sidebar, the entry under the cursor: asks to confirm, then closes its window, or stops a background session |
| `Cmd+Left` in a window's leftmost pane | move into the sidebar |
| `Cmd+Up`, `Cmd+Down` in the sidebar | move its cursor |
| `Cmd+Right` in the sidebar | as `Enter` |
| `Cmd+Down` in a window's lowest pane, `Cmd+Up` in its top one | show the next or previous numbered entry, in number order; nothing past either end, or from a window with no numbered entry, and a number with no session starts one there, as `M-N` does, unless its host is no longer listed |

`M-` is Option. The keys the usual tmux holds (the edge keys at a window's
edge) are its own, wired in as above. The rest are the frame's and the
sidebar's; the keybindings file can change the frame's. `M-Shift-N` is the
frame's too, bound under each name a terminal gives it: `M-!`, `M-S-1` and
`M-S-!` for `1`, and likewise for 2 to 9 and `0` (`M-)`).

### The keybindings file

`~/.config/claude-sidebar/keybindings` (under `$XDG_CONFIG_HOME` where it is
set), beside the hosts file. One action and its key per line, `#` to the end
of a line a comment:

    # entry jumps one row of the keyboard up, clear of Omarchy's M-1..9
    jump-1 M-q
    jump-2 M-w
    close-pane M-p # M-w is jump-2's now

An action the file leaves out keeps its default, so a file names only what it
changes, and with no file every key is the default. A key moved off `M-1` is
left unbound in the frame, so the usual tmux in the right pane receives it. A
key is spelt as tmux spells it (`M-s`, `C-M-Up`), where an action with
several keys takes them comma separated (`pin-1 M-z,M-S-z`). The sidebar's own
keys (above) are fixed, and not in the file. `#` starts a comment wherever it
stands in a line, so the file cannot name a key with one, `M-#` and `M-S-#`
among them; they are `pin-3`'s defaults, and leaving it out of the file keeps
them.

| action | default | does |
|---|---|---|
| `sidebar-toggle` | `M-s` | frame: move into the sidebar, and back out |
| `close-pane` | `M-w` | frame: close the pane with focus; from a float, or from the right pane on a pane running no Claude, without asking. A float closes and whatever it mirrors carries on. From the right pane the usual tmux's active pane closes, as `kill-pane` there would, on its host through an `ssh-tmux` relay. In the sidebar it offers to close the entry under the cursor: it asks, naming the host, the tmux session and window and the Claude sessions in it, and on `y` closes the whole window (ending those sessions, whose conversations `claude --resume` keeps), or stops a background session with `claude stop`; a window that is its session's last is closed too, the frame's right pane moving to another session, and where there is none nothing is asked and the frame says "only session on HOST: not closed". From the right pane a pane running Claude has its window offered in the same way, on its host through a relay. The last pane of a session's only window is left with a message, as closing it would end the usual tmux's client and the frame with it |
| `jump-1` … `jump-9`, `jump-0` | `M-1` … `M-9`, `M-0` | frame: show the entry numbered 1 to 9, or 0; start a session in a number's repo where it has none |
| `pin-1` … `pin-9`, `pin-0` | `M-!`, `M-S-1`, `M-S-!` … `M-(`, `M-S-9`, `M-S-(`, `M-)`, `M-S-0`, `M-S-)` | frame: give that number to the repo of the session on show, or take it away where it holds it, as `claude-sidebar pin-shown N` |
| `cursor-up` | `C-M-Up` | frame: in the sidebar, move its cursor up; elsewhere the key passes on |
| `cursor-down` | `C-M-Down` | frame: in the sidebar, move its cursor down; elsewhere the key passes on |
| `cursor-enter` | `C-M-Right` | frame: in the sidebar, as `Enter`; elsewhere the key passes on |
| `cursor-left` | `C-M-Left` | frame: in the sidebar, nothing; elsewhere the key passes on |
| `picker` | `M-Space` | frame: open a picker in a float over any pane, to show a session (those the sidebar leaves out as stale come first) or start one in a repo or a typed directory, on any host; `claude-sidebar --help` says how |

The frame's mouse bindings (`M-MouseDrag1Pane`, `M-MouseDragEnd1Pane`,
`M-MouseDown3Pane` and the wheel) only pass events on to the usual tmux or
the mirror floats, and are not in the file.

A line that names an unknown action, has no key or more than one, names an
action a second time, gives a frame action several keys, names a key tmux rejects, or takes a key an
earlier line has, is left out and logged naming the line, in
`${TMPDIR:-/tmp}/claude-sidebar.log` (`(default)` in place of a line number, for a
default that would not bind), and the action keeps its default; the
other lines apply. A default key another line takes goes to that line, and
the log says so.

The file is read when the frame starts and when its config is reloaded, and
when a sidebar starts. A running frame follows a change after

    tmux -L frame source-file ~/.tmux-frame.conf

for the frame's keys, and the sidebar's follow its restart:

    tmux -L frame respawn-pane -k -t '{left}'

In an `ssh-tmux` window such as `remote-1` the edges are those of the host's
pane: the workstation asks the host over the sidebar's ssh connection, so in
the frame `Cmd+Left`, `Cmd+Up` and `Cmd+Down` there each take a round trip to
the host. Outside the frame the edges do nothing.

Each host's sessions are grouped by repo: `~` first, then the rest of the home
directory, then the rest, alphabetically. A session started in a subdirectory
or a worktree joins its repo. The first of each group, the one on show (in the
right pane, or in the window of a shell there) when there is one, else the one
in the active window of its tmux session (among several, in `claude-sessions`
order), is labelled with the repo; the rest are indented under it and dimmed:
other panes in the repo, then background sessions. Selecting one makes it the
first, and the cursor follows it there.

No entry is numbered by its place in the list. A repo holds a number, 1 to 9
or 0, only when `M-Shift-N` gave it one, and then its whole group is listed in
an area above the first host's heading, in number order (1 to 9, then 0),
with the repo's first entry labelled `host:repo`, the host in its heading's
colour (`local:` for the workstation). The number stays on the repo while it has no session: its slot
shows dimmed (`unreachable` where its host does not answer), and `M-N` starts a
session there on its host.

A number held for a host the hosts file no longer lists shows dimmed as
`host:repo`, `unknown host`. `M-N` there starts nothing and says so in tmux's
message line, and `M-Shift-N` for that number on another repo takes it as
usual. The hotkeys live in
`${XDG_STATE_HOME:-~/.local/state}/claude-sidebar/pins`, one `number, ssh host (empty for the
workstation), repo` line apiece, tab-separated, `0` a number like the others.

A background session, one a `claude daemon` runs (`--bg`, or sent to the
background from Claude Code's session list), is dimmed as `background`.
Selecting it opens it with `claude attach` in a new window on its own host, in
the tmux session named for its repo, created there if missing: a session
started in a subdirectory or a worktree joins its repo's session, and on the
workstation that is the repo's sesh session. Outside a repo the tmux session
is named for its directory. While that window is open the entry counts as one
in a pane. Selecting it again goes back to the same window. Closing the
window, or `ctrl+z` in it, leaves the session running and the entry dimmed
again. Claude desktop app sessions are left out; the app's own sidebar lists
them. A remote session shows through the workstation's `ssh-tmux` relay to that
host, which the sidebar opens, in the tmux session named for the host's
heading, if none is open; it then moves that host's one client to the
session's pane, waiting up to 10s for a relay just opened to log in.

A pane follows the session it shows. Switching a Claude window to another
session from Claude Code's session list moves the pane's entry to that
session, found by the session's name in the pane's title, and switching back
moves it back. A window opened to hold a session that now shows another is
not reused: selecting the first session again opens a new one. A title naming
no session, or more than one, leaves the entry where it was.

## Mirror float

A floating pane of the frame stays on screen over the right pane whatever
window, session or host that shows, so it can hold a live, read-only copy of
another pane: a Claude session's instructions, say, while acting in the window
they are about.

1. `Ctrl+drag` over the right pane opens a float (tmux's own binding); drag
   its border to move it, and the corner to resize it.
2. `Option+drag` a pane, on the workstation or in the `remote-1` window, and
   release it over the float. The float now shows the bottom of that pane, cut
   to the float's size. Whatever the float was running ends. Drop another pane
   on it to switch.
3. The wheel over the float scrolls the mirrored pane as the wheel over that
   pane would: Claude Code or nvim scroll themselves, and a shell's pane
   enters copy-mode, which the float shows scrolled, and leaves the copy-mode
   it entered when scrolled back to the bottom.
4. Keys typed in the float go nowhere. Close it with `M-w`, its border's close
   control or `kill-pane`; the mirrored pane carries on. The float also closes
   when the mirrored pane does.

`tmux-mirror` draws it, from a `capture-pane` of the source every 0.2s, over
the sidebar's ssh connection for a host.

## Trap: EL10's tmux aborts on `capture-pane`

On EL10 (Enterprise Linux 10: RHEL and Rocky Linux 10), dnf's tmux is a git
snapshot (`tmux -V` says `next-3.4`) that aborts the whole server on any
`capture-pane`, which the mirror float uses. Such a host runs a tmux release
built into `~/.local/opt/tmux-<version>` and linked as `~/.local/bin/tmux`,
first on PATH. A shell whose PATH lacks `~/.local/bin` (root, `sudo`,
`env -i`) reaches the dnf one, and takes every session with it.

Still lost? Ask the Maintainer.
