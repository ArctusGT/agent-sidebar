## New session in home on any host

**Category:** enhancement
**Summary:** From the sidebar, the Maintainer starts a new Claude session in the home directory of this host or of any host the sidebar lists, and it opens in the right pane as an entry of that host's `~` group
**Status:** ready-for-human
**blocked-by:** [standalone/006-hosts-from-the-sidebars-own-config]

**Current behavior:**
The sidebar lists and jumps to sessions that already run, grouped per host
with `~` first. Selecting a background session opens it with `claude
attach` in a new window of the tmux session named for its directory on its
own host, created if missing. A new session is started by hand: open or
reach a tmux session on the right host, then run `claude` there. Through
sesh this breaks for other hosts, as the Maintainer reports.

**Desired behavior:**
- A key in the sidebar starts a new session on the host whose heading or
  entry the cursor is on: a new window running `claude` in that host's
  home directory, in the tmux session that host's naming rule gives `~`,
  created if missing
- The right pane shows the new window, through the host's relay session
  for a remote host, as a jump does
- The new session appears in the host's `~` group within a gather, and is
  where the cursor lands
- A host that does not answer shows the failure in tmux's message line and
  opens nothing

**Key interfaces:**
- The key, `alt-n`, bound in `bin/claude-sidebar` beside `alt-p`'s pin
  until standalone/005's keybindings file moves it
- The rule naming a directory's tmux session, shared with `attach`
- The relay session per host (standalone/006)

**Acceptance criteria:**
- [ ] On the local host, the key opens a new window running `claude` in
      `~` and the sidebar lists the session under `~` within a gather
- [ ] On remote-1, the same from the Mac's sidebar, shown in the right pane
      through remote-1's relay session
- [ ] With remote-1 unreachable, the key reports it and creates no window
      or tmux session anywhere
- [ ] The Maintainer starts one session in each place and reaches both
      again with `M-N`

**Out of scope:**
- Starting in any directory other than home (002)
- Claude Code options for the new session, such as a model or a resume

## Comments

- `home` is `open_in "$(tmux_session_for D)" -c D claude` with D the home
  directory; 002's repo start is the same with another D, so `home` is the
  seam 002 generalises (a `start DIR` on the host), not this slice.
- On a host with no tmux server running, `claude-sidebar home` over ssh
  starts the server with ssh's non-interactive environment, as remote
  `attach` already can. Left unless the remote-1 live check shows it.
- The cursor lands on the new session once a gather lists it, which waits
  on Claude's SessionStart hook writing its state: a gather or two after
  the window shows.
- A host that opens the window and then drops ssh before answering keeps
  that window, with no relay opened for it.
- Over ssh, `claude-sidebar home` reaches the host's tmux through the
  non-interactive PATH, as remote `attach` does. On remote-1 that has to find
  `~/.local/bin/tmux` before EL10's `/usr/bin/tmux`, or a first `home`
  with no server running starts the wrong one.
