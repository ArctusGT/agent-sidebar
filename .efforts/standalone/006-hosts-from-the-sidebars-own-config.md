## Hosts from the sidebar's own config

**Category:** enhancement
**Summary:** The sidebar reads the remote hosts it lists from a hosts file of its own in the user's config, which dotfiles provides, and opens a host's relay session itself, so sesh is no longer needed
**Status:** ready-for-agent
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
- [ ] With a hosts file naming remote-1, the Mac's sidebar lists remote-1's
      sessions under its heading, with sesh's config moved aside
- [x] With no hosts file, the sidebar lists local sessions only and logs
      nothing
- [ ] With no relay session open, selecting a remote-1 session opens one and
      shows the session's pane in the right pane
- [x] The loop's test reading hosts from the sesh config is replaced by
      one reading the hosts file

**Out of scope:**
- Starting new sessions on a host (start-anywhere)
- Removing `sesh-pick` or sesh from dotfiles
