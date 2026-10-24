## The key follows the agent session on show

**Category:** enhancement
**Summary:** The frame's `M-v` opens `slice-view` on the repo of the agent session the sidebar has on show, not on the right pane's cwd, and refuses where no agent session is on show
**Status:** ready-for-human
**blocked-by:** [slice-view/003-the-frame-opens-the-slice-view]

**Current behavior:**
`M-v` (`slice-view/003`) opens the view on the cwd of the pane the
frame's right pane shows: whatever shell or tool has the right pane,
whether or not an agent works there. On an ssh-tmux relay it refuses.

The view stands in for the Maintainer staging slices: it is for
watching the slices an agent works on, in the repo that agent's session
was started from. The panes around a session are utility to that repo
and should not decide which repo the view opens on, and a repo with no
agent session is not what the view is for. The sidebar already knows
the session on show and its repo: `claude-sidebar pin-shown` reads them
from the running sidebar's rows.

**Desired behavior:**
- `M-v` opens the view on the repo of the agent session the sidebar has
  on show, the entry `pin-shown` would pin, from whichever pane in the
  frame has focus
- No agent session on show (a shell the sidebar lists no session for)
  opens the float on a message saying so, closed by a key
- An agent session on another host keeps `slice-view/003`'s refusal,
  naming the host, until `slice-view/005`
- The lookup of the right pane's cwd and `@ssh_tmux` that `slice-view/003`
  added goes, as nothing else uses it

**Key interfaces:**
- The running sidebar's rows, as `pin_shown` reads the entry on show
  (host and repo)
- `claude-sidebar slice-view`, the float's command, and `slice-view
  [PROJECT]` from `slice-view/001`

**Acceptance criteria:**
- [x] In the Mac's frame, `M-v` with an agent session of this host on
      show opens the view on that session's repo, from a shell pane in
      another directory of the same window as well
- [x] With no agent session on show, the float says so and a key closes
      it
- [x] With an agent session of another host on show, the float names the
      host and says the view reads only this host

**For the Maintainer:**
- Before the live check: `./install.sh workstation` on the Mac, as the
  loop's gather changed, then restart the sidebar
- The rows marked a session on show only when its own pane was shown, so
  from a shell beside Claude nothing was on show for `M-v` or
  `pin-shown`. The gather now takes the window: the shown pane if it is a
  session's, else the session in its window's last active pane, else
  the first other. The sidebar's mark and group lead, and `pin-shown`,
  follow it as well as `M-v`; whether that wider reach is wanted is open
- A relay window keeps the exact pane: from a shell beside a remote
  session, nothing is on show. Widening it means changing the command the
  gather runs over ssh; it may belong with `slice-view/005`
- `M-v` reads the running sidebar's rows, so right after a move it can
  open on the session shown a gather (up to ~3s) earlier
- `claude-sidebar slice-view` by hand no longer falls back to the cwd: with
  no sidebar it says no session is on show. `slice-view` itself does that
- This worktree is `.claude/worktrees/slice-view+004-...`, as the
  built-in worktree tool named it, so the view does not link it to this
  slice

**Out of scope:**
- Running the view on another host: `slice-view/005`
- Subagents and background shells: the view follows the session the
  sidebar has on show
- Anything the view itself shows: `slice-view/001`
