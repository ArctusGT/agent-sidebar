## Waits show in the sidebar only

**Category:** enhancement
**Summary:** agent-sidebar stops touching tmux's status bar. A turn ending or a question while nobody looks shows as the sidebar's `●` alone, with no bell, no bar marker and no bar hidden by a relay
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/042-daemon-jobs-get-the-unseen-mark]

**Current behavior:**
- `claude-tmux-status wait` sets `@claude_wait` on Claude's window, rings
  that pane's bell, and rings the host's `@relay_client` directly so a
  workstation's tmux marks its relay window
- The README asks each host's tmux to draw `@claude_wait_marker` in its
  status line, with a `MouseDown1Status` binding to jump to a marked
  window, and an `alert-bell` hook to set `@claude_wait` on a relay window
  a remote rang
- `ssh-tmux` records its client as `@relay_client` and turns the local
  session's bar off while it relays, restoring it on exit
- The sidebar's `●` already reads `@claude_wait` on each host, through
  `claude-sessions`, so it needs none of the bells

**Desired behavior:**
- `claude-tmux-status` keeps setting and clearing `@claude_wait`, and
  rings no bell, on its own pane or a relay's
- `ssh-tmux` leaves the local session's bar as it is, and records
  `@relay_client` as now, which `claude-sidebar`'s M-w reads
- The README no longer asks a host's tmux for the bar marker, its click
  binding or the `alert-bell` hook; what it still asks is what the
  sidebar reads (`@claude_wait` unset on `after-select-window` and
  `client-session-changed`)
- `claude-tmux-status wait` leaves a window unmarked only where a client
  other than the one `@relay_client` names shows it, whether Claude runs
  in a pane or as a daemon job
- The sidebar's `●` shows and clears for local and remote sessions as now

**Key interfaces:**
- `claude-tmux-status`'s `wait` and `clear`, and the hooks that call it
- `ssh-tmux`'s attach and its exit handling
- The README's "What a host's configuration wires in"

**Acceptance criteria:**
- [x] A local Claude's turn ending in an unwatched window marks its entry
      in the sidebar, rings no bell and changes nothing in tmux's bar
- [x] The same for a remote-1 session, seen through its relay: its entry is
      marked, and the relay window's bar flags and the local bar are
      unchanged
- [x] With `ssh-tmux` relaying, the local session's bar shows as it does
      without it, and nothing is restored on exit
- [x] e2e.sh's `@claude_wait` cases pass, and the README's wiring lists
      no bar marker, click binding or `alert-bell` hook

**Out of scope:**
- Removing the bar marker, click binding and `alert-bell` hook from
  dotfiles' tmux configs
- The frame's own bar, which stays off
- Claude Code's own status line (`claude-statusline`)
