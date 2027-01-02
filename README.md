# crustasium

For whoever builds, checks or runs the Claude sessions sidebar: a tmux frame
listing the Claude and pi sessions in recent use on this host and on each
remote host it reaches, with the rest in its Option-Space (`M-Space`) picker.

## Build and check

From the Mac, run the suite on the Linux workstation, with its ssh relay open,
and never `e2e.sh` or `decoy.sh` on the Mac itself:

    dev/checks-on linux-ws --against main

It prints `ok`, `flaky`, `FAIL` or `known` for each check, then the directory on
the Mac that holds their logs; `dev/checks-on --help` says what each means.

On the Linux workstation, from the repo root:

    cargo test --locked --manifest-path crustasium-loop/Cargo.toml
    crustasium-loop/checks/replay-state.sh
    crustasium-loop/checks/compare-sessions.sh
    crustasium-loop/checks/e2e.sh

`cargo test` should end in `test result: ok`, `replay-state.sh` prints each
sequence's state words and exits 0 with no `FAIL`, `compare-sessions.sh` prints
`identical` or `DIFFER` for each output it compares, and `e2e.sh` one `ok` or
`FAIL` line per case, among the timings it prints. The checks build the binary into
`crustasium-loop/target/` when it is missing.

`crustasium-loop/checks/` holds the scripts that check the sidebar and the
binary; `--help` on each says what it checks. Each runs in a directory of its
own, and in tmux servers of its own where it needs one, so none touches the
usual tmux, the tmux it was started from or a running sidebar's cache.
`SIDEBAR` and `BINARY` choose the script and binary the sidebar's checks run,
by default this repo's `bin/crustasium` and the crate's release build;
`install.sh` always runs the repo's installer and its build.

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

That installs the sidebar under `~/.local/share/crustasium`.

`install.sh` names any prerequisite that is missing (`--help` lists them per
role), or a target already holding a file or a link elsewhere, and then
changes nothing. A second run prints `nothing to change`.

A remote host that runs only the host side needs no clone and no build. From
the workstation:

    crustasium push HOST

puts the host side on HOST (an ssh destination, as the hosts file names
them) from the clone's last commit, never its working tree. `:connect` in the
picker runs `crustasium install-host --tmux --relay NAME HOST` instead (NAME
is the host's table name), at the workstation's HEAD, which must be on the
host's origin first (GitHub, for a fresh clone). `install-host --help` says the
rest. The host side is what `host-side` lists, which `install.sh host` links
from a checkout on the host and `push` copies as files:
`crustasium-sessions`, the three scripts the hooks and status line call
(`crustasium-state`, `crustasium-statusline`, `crustasium-tmux-status`),
`crustasium`, which the workstation runs there as
`crustasium attach` to open a background session, `crustasium repos` to
list the host's git repos and `crustasium start` to start a new session in
one of them or in `~`, and `xclip`, a stand-in for Claude Code's image paste
(below), which `push` leaves off a host with a real one, and removes where an
earlier push left it. The usual tmux's config for the sidebar,
`tmux/tmux-sidebar.conf`, goes to `~/.tmux-sidebar.conf` (below), and the
`wrap` skill to `~/.claude/skills/wrap/SKILL.md`; the picker's `:wrap` types it
into a session so its agent reports what is left before it is closed. Where
`pi` is on the PATH or in `~/.local/bin`, the host side holds the pi extension
too, `pi/crustasium.ts`, put at `~/.pi/agent/extensions/crustasium.ts` beside
any other extension there, which it leaves alone. `crustasium push --help` says
the rest: the state a host keeps, and its `~/.claude/settings.json`. A host
where any of the scripts, a skill, the tmux config or the extension is a link,
as its own `install.sh host` makes them, is left untouched.

A host also gets `ask-strata`, for Strata, a self-hosted model server;
`ask-strata --help` says the rest.

Links an earlier install made into a checkout that still exists are moved over
by the next `./install.sh workstation`; a link into a removed checkout is
refused and has to be removed by hand. `./install.sh --help` says the rest.

## What a host's configuration wires in

The configuration itself stays with the host's own tmux and Claude Code
configuration (dotfiles, for the Maintainer's hosts).

**Claude Code** (`~/.claude/settings.json`): the hooks that record each
session's state and mark a finished turn or a question, and the status line,
each a command under `~/.local/bin/` (`crustasium-state --help` says what
each event does). They are listed in `host-settings.json`; `push --help` says
when it becomes the host's `settings.json`. A host with settings of its own gets
those hooks added by hand.

**pi** (`~/.pi/agent/extensions/crustasium.ts`): the extension that records
each pi session's state, as the Claude hooks do, put only where `pi` is found.
A pi run outside tmux, or a one-shot `pi -p`, is not a session.

**The usual tmux**, the one the frame's right pane attaches to: the host's tmux
config loads `~/.tmux-sidebar.conf`, which the host side puts there, with

    source-file ~/.tmux-sidebar.conf

A host whose `~/.tmux-sidebar.conf` is a file or a link of its own is refused by
`install.sh`, and `push` leaves such a linked host untouched. The file carries:

- hooks running `crustasium kick` on `client-session-changed` and
  `session-window-changed`, so a running sidebar rebuilds at once
- `@claude_wait` unset on `after-select-window` and
  `client-session-changed`
- `prefix a`, the tree of windows that carry `@claude_wait` or the bell
- `Cmd+Left`, `Cmd+Up` and `Cmd+Down` (sent as `C-M-arrow`) at a window's edge
  running `crustasium edge SIDE #{client_tty} #{pane_id} #{@ssh_tmux}`, and
  otherwise moving to the pane that way, `Cmd+Right` included, without wrapping
- `C-Left` and `C-Right` to the previous and next window
- `M-!` to `M-(` and `M-S-1` to `M-S-9` running `crustasium pin-shown 1` to `9`
- `M-f` floating the active split (`break-pane -W`) and tiling a float back
  into its window (`join-pane`)
- Option+drag: tmux's default, which moves a float from inside it or by its
  border
- Option+Ctrl+drag: `C-M-MouseDrag1Pane` keeps the drag's start in its
  window's options, the pane in `@drag_src` and whether it floats in
  `@drag_src_float`, and `C-M-MouseDragEnd1Pane` tiles a float beside the
  split the drag ends over or swaps a split with it, and does nothing where a
  split ends over a float. The frame passes both drags over its right pane on
  to it. Where one ends over the sidebar, a frame float or a frame border,
  `tmux-mirror end-drag` clears both options, on a remote host's tmux too, and
  sends the usual tmux the release, so the next click is a click
- Ctrl+drag: `C-MouseDrag1Pane` draws a float with `new-pane -M`, tmux's
  default. The frame passes a Ctrl+drag over its right pane on to it, so the
  float can tile into the splits, and draws a frame float elsewhere. A float
  in the usual tmux belongs to its window, so it leaves with the tab; a frame
  float, drawn from the sidebar, stays on screen across tabs. Where the
  drag ends over another frame pane or a border, `tmux-mirror end-drag` ends it
  as above
- `detach-on-destroy off`, so closing a session's last window does not end
  the frame or an `ssh-tmux` relay
- `mode-keys vi`, `extended-keys always` in a server started inside tmux, and
  `update-environment` without `WAYLAND_DISPLAY`

In an `ssh-tmux` window (`@ssh_tmux`) the window, pane, drag and float keys go
to the remote tmux.

**The terminal** sends Option as Alt (Ghostty: `macos-option-as-alt = true`)
and `Cmd+arrow` as `Ctrl+Option+arrow`, since tmux has no `Cmd` modifier.

**The hosts** come from `~/.config/crustasium/hosts.toml` (under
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
`not connected` while no relay is connected. It is for a host whose key asks for
approval at each signature (Secretive with Touch ID), where a poll would raise
a prompt nobody sees and wait on it.

A reboot closes every relay. A starting sidebar reopens those of the
`login = false` hosts that had one, without taking focus, one at a time in the
file's order, so one approval is asked at a time. `ssh-tmux` keeps which hosts
had one in `~/.local/state/crustasium/relays` (under `$XDG_STATE_HOME` where it
is set), a file per host. A reopened relay whose login is refused closes and
asks no more. Until it first connects, one that cannot reach its host, as
before the network is up, tries again until `CLAUDE_SIDEBAR_AUTH_TIMEOUT`
(60s) from its start, and closes then, as does one whose login is still not
approved. Once connected it retries after a drop as usual, each login having
that long, and closes if one is refused or not approved. Showing its heading
opens it again. Detaching from the host's tmux, or exiting
it, takes the host off that list; closing the relay's window does not.

`:connect` in the `M-Space` picker adds one: as soon as it is typed the picker
lists the `Host` aliases of `~/.ssh/config` (and the files it `Include`s,
wildcards left out) that the file lacks, filtered by what follows it, Tab
completes it, and Enter appends the one picked, or the one named, as a table,
its `name` the alias with `.` and `:` made `-` (and a number after it where
another host, or `local`, has the name). The loop rereads the file at each
gather. The new host runs the hook side once `:connect` has installed it there.
While it installs, a small pane at the top right of the frame shows each step
and then the outcome, such as `HOST: installed 1a2b3c4d5`, without taking the
focus. The whole report is in `${TMPDIR:-/tmp}/crustasium.log`. The pane needs
a tmux with floating panes. Without them the install runs the same, and its
summary goes to tmux's message line instead.

`:update HOST` in the picker brings a host already listed to the workstation's
commit, through the same install as `:connect` and with the same refusals. HOST
is the host's `name`, which Tab completes. As soon as `:update` is typed the
picker lists the hosts, below an item for all that need an update. Text narrows
the hosts and Enter updates the one chosen. `:update` and Enter alone updates
this workstation and then every host that needs it, and each one's steps and
outcome show in that pane, as `:connect`'s do. `crustasium update --help`
says which those are and what is refused.

A host with the loop installed is a workstation itself. `:connect` and
`:update` work in its installed checkout, `~/.local/share/crustasium`, cloning
it where there is none, run `install.sh workstation` there, which builds its
loop, and leave its working checkout as it is. Where either rebuilds a loop
there, or `:update` rebuilds this workstation's, the running sidebar is
restarted so that it runs it (`crustasium restart-sidebar`).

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
with none it answers 404. `crustasium-loop/checks/clipboard.sh` checks the
Wayland side against the live clipboard, so it needs a Wayland session.

`install.sh` requires `curl` on every host, which the stand-in runs, and the
stand-in shadows a real `xclip` in `~/.local/bin`: every call but the two above
fails. sshd does not remove the socket of a dropped connection unless
`StreamLocalBindUnlink yes` is set, so `ssh-tmux` removes it over ssh before
each connection and the sshd line is not needed.

## The sidebar

The sidebar lists every Claude and pi session on the workstation and on each host
its hosts file lists, under one heading per host, but for a session idle past
the stale cutoff with nothing running, which leaves the sidebar for the top of
the `M-Space` picker. A repo holding a hotkey also keeps it in its slot, behind
any session of that repo that is not stale. Each entry
shows Clawd, Claude Code's mascot, beside its number and repo, then name, then state,
time in that state, a magenta `●` where its window carries `@claude_wait` (a
turn ended or a question came while nobody looked; the sidebar is what
shows it), the first six characters of its session id, dimmed (for a session
another account runs, `@` and the account instead; see below), running subagents (`+N`) and, once its turn is over, the Bash
tool commands still running under it (`$N`, a dev server or test run it
started in the background). A pi session also shows a dim
`[pi-<provider>]` label (`[pi-strata]` for Strata) after the repo, and a Claude
session shows none. Clawd is orange and runs while the session
works, yellow while it waits on you, looking about, stamping and
waving every few seconds, and squatting too while its subagents work, and grey
while it is idle, squatting over and over while its subagents still work, or
purple and checking his watch over and over while only shells (`$N`) still run
in the background, and grey and asleep, a `z` rising as he breathes, once it has idled over
an hour with nothing running. He
wears a bandana in the session's own colours, the same on every refresh. The
entry ends in a line across the sidebar showing its context use: filled up to
the share used, green over its first quarter, then yellow, orange and red,
with the percentage at its end, and all grey before the session reports any.
At or past `CLAUDE_CTX_WARN` percent (default 50) the filled part and
percentage turn red, the cue to hand off and clear. A session the frame's right
pane is not showing plays a sound on the workstation when it starts waiting or
its turn closes; `CLAUDE_SIDEBAR_CHIME=off` turns the sounds off. A host whose poll
has failed shows `unreachable` beside its heading, or `not connected` where it
is `login = false` and has no relay connected; one that has not answered since
the sidebar started is listed with no sessions. The list comes from the same
session files and process table read in-process on the workstation, rebuilt
every second and at once when a tmux client changes session or window, and from
`crustasium-sessions` on each remote host. Each remote host is polled on its own,
one poll at a time over one shared ssh connection, each starting a second after
the last ended, or at once on a kick, and a rebuild reads the latest answer
kept for each, so a host that does not answer holds up no other.

A host's heading also says where its checkout stands against the workstation's
HEAD: `behind`, `ahead`, `diverged`, or `not a checkout` where its scripts link into none, as after a
`push`. It names the tools it lacks (`missing jq`). Both come from
`crustasium-sessions --host`, which rides the same ssh call as the sessions.
A host whose script predates `--host` shows `unknown`; a host that matches
shows no standing. While `:update` runs on a host its heading says `updating`.
After one that failed it says `update failed` and why, on the lines below,
until a gather shows the host matching or the next update; where `install.sh`
was what failed, until an `:update` or `:connect` of that host succeeds.
A failure under `local` stays until a later bare `:update` or `install.sh
workstation` there succeeds.

### Fonts

Clawd is drawn in Unicode 16's block octants (U+1CD00 on, and the quadrants
listed above `OCTANTS` in `crustasium-loop/src/frames.rs`), and the picker marks
a repo with a session by the Nerd Font branch icon, U+E725. A terminal that
draws block characters itself, as Ghostty does, needs only a Nerd Font. One
that takes every character from a single font, as Termux does from
`~/.termux/font.ttf`, shows a box for each glyph that font lacks: Adwaita Mono
has the octants but not the icon, and JetBrainsMono Nerd Font the icon but not
the octants.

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
| `M-Shift-f` | open a float that mirrors the right pane's active pane (see [Mirror float](#mirror-float)) |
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

`~/.config/crustasium/keybindings` (under `$XDG_CONFIG_HOME` where it is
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
| `pin-1` … `pin-9`, `pin-0` | `M-!`, `M-S-1`, `M-S-!` … `M-(`, `M-S-9`, `M-S-(`, `M-)`, `M-S-0`, `M-S-)` | frame: give that number to the repo of the session on show, or take it away where it holds it, as `crustasium pin-shown N` |
| `cursor-up` | `C-M-Up` | frame: in the sidebar, move its cursor up; elsewhere the key passes on |
| `cursor-down` | `C-M-Down` | frame: in the sidebar, move its cursor down; elsewhere the key passes on |
| `cursor-enter` | `C-M-Right` | frame: in the sidebar, as `Enter`; elsewhere the key passes on |
| `cursor-left` | `C-M-Left` | frame: in the sidebar, nothing; elsewhere the key passes on |
| `picker` | `M-Space` | frame: open a picker in a float over any pane, to show a session (those the sidebar leaves out as stale come first) or start one in a repo or a typed directory, on any host; `crustasium --help` says how |
| `mirror` | `M-F`, `M-S-f`, `M-S-F` (`M-Shift-f`) | frame: open a float over the frame that mirrors the active pane of the window the right pane shows, on its host where the window is an `ssh-tmux` relay; see [Mirror float](#mirror-float) |

The frame's mouse bindings (Option+drag, Option+Ctrl+drag, Ctrl+drag,
`M-MouseDown3Pane` and the wheel) are not in the file.

A line that names an unknown action, has no key or more than one, names an
action a second time, gives a frame action several keys, names a key tmux rejects, or takes a key an
earlier line has, is left out and logged naming the line, in
`${TMPDIR:-/tmp}/crustasium.log` (`(default)` in place of a line number, for a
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
in the active window of its tmux session (among several, in `crustasium-sessions`
order), is labelled with the repo; the rest are indented under it and dimmed:
other panes in the repo, then background sessions. Selecting one makes it the
first, and the cursor follows it there.

No entry is numbered by its place in the list. A repo holds a number, 1 to 9
or 0, only when `M-Shift-N` gave it one, and then its whole group is listed in
an area above the first host's heading, in number order (1 to 9, then 0),
with the repo's first entry labelled `host:repo`, the host in its heading's
colour (`local:` for the workstation). The number stays on the repo while it has no session: its slot
shows dimmed (`unreachable` or `not connected` where its heading says so), and
`M-N` starts a session there on its host.

A number held for a host the hosts file no longer lists shows dimmed as
`host:repo`, `unknown host`. `M-N` there starts nothing and says so in tmux's
message line, and `M-Shift-N` for that number on another repo takes it as
usual. The hotkeys live in
`${XDG_STATE_HOME:-~/.local/state}/crustasium/pins`, one `number, ssh host (empty for the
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

1. `M-Shift-f` opens a float that shows the bottom of the right pane's active
   pane, cut to the float's size, whether pressed there, in the sidebar or in
   a float. The float takes focus; click the right pane to go back to it. Drag
   its border to move it, and the corner to resize it.
2. The wheel over the float scrolls the mirrored pane as the wheel over that
   pane would: Claude Code or nvim scroll themselves, and a shell's pane
   enters copy-mode, which the float shows scrolled, and leaves the copy-mode
   it entered when scrolled back to the bottom.
3. Keys typed in the float go nowhere. Close it with `M-w`, its border's close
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
