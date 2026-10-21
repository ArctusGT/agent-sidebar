## Hosts from the sidebar's own config

**Category:** enhancement
**Summary:** The sidebar reads the remote hosts it lists from a hosts file of its own in the user's config, which dotfiles provides, and opens a host's relay session itself, so sesh is no longer needed
**Status:** ready-for-closure
**blocked-by:** [standalone/001-extract-with-history]

**Current behavior:**
The sidebar and the loop take their hosts from the sesh config: each sesh
entry whose startup command runs `ssh-tmux` is a host, its name the host's
heading and the name of the workstation's tmux session relaying it. A
remote pane is shown through that relay session, which `prefix f` opens
through sesh. Omarchy does not ship sesh. The Maintainer reports sesh
breaking when opening new chats in git repos on other systems.

**Desired behavior:**
- A hosts file under the user's config lists each remote host: its
  heading and its ssh destination, in the order the sidebar shows them
- With no hosts file, the sidebar lists this host alone
- Jumping to a remote session whose host has no relay session yet opens
  one, running `ssh-tmux`, and shows the session through it
- The sesh config is no longer read; a sesh entry the Maintainer keeps
  for a host still works as a relay as long as its session name is the
  host's heading

**Key interfaces:**
- The hosts file's shape and path
- The host list the loop gathers from, and its heading and relay session
  name per host
- `ssh-tmux`

**Acceptance criteria:**
- [x] With a hosts file naming remote-1, the Mac's sidebar lists remote-1's
      sessions under its heading, with sesh's config moved aside
- [x] With no hosts file, the sidebar lists local sessions only and logs
      nothing
- [x] With no relay session open, selecting a remote-1 session opens one and
      shows the session's pane in the right pane
- [x] The loop's test reading hosts from the sesh config is replaced by
      one reading the hosts file

**Out of scope:**
- Starting new sessions on a host (start-anywhere)
- Removing `sesh-pick` or sesh from dotfiles

## Comments

- `Host.relay` is now always the host's heading (`label`), so the rows
  carry it twice (field 3). Dropping it reshapes the rows fzf reads and
  `jump`'s arguments, beyond this slice; left for the Maintainer.
- A `[[host]]` table missing `ssh` shows as an unreachable host, and one
  missing `name` has no heading and opens its relay in a session named
  `""`. Left unguarded: the file is the Maintainer's own and short, and
  a broken table shows on screen at once.
- A heading holding `.` or `:` is renamed by tmux, so a jump would open a
  new relay every time. The README states the rule; nothing checks it.
- "a sesh entry ... still works as a relay as long as its session name is
  the host's heading" holds only in part. A relay is found by ssh-tmux's
  `@ssh_tmux` tag, its ssh destination, so a sesh entry is shared when its
  `ssh-tmux` argument is the host's `ssh`; its name only decides that a
  relay the sidebar opens lands in sesh's session. The README and dotfiles
  say both. Amending the line to "its name is the host's `name` and its
  `ssh-tmux` argument the host's `ssh`" is the Maintainer's call.
- A jump that opens a relay waits up to 10s on the host for a relay client,
  and takes the first. A stale client from a relay that died uncleanly
  could be moved instead, as with any relay before this slice; an ssh
  still at its passphrase past 10s leaves the host's client where it is,
  with the relay window on screen.
- `ssh-tmux` is run by name from the usual tmux server. Measured on the
  Omarchy workstation: the server's PATH holds `~/.local/bin`.
