## The key follows the agent session on show

**Category:** enhancement
**Summary:** The frame's `M-v` opens `slice-view` on the repo of the agent session the sidebar has on show, not on the right pane's cwd, and refuses where no agent session is on show
**Status:** ready-for-agent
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
- [ ] In the Mac's frame, `M-v` with an agent session of this host on
      show opens the view on that session's repo, from a shell pane in
      another directory of the same window as well
- [ ] With no agent session on show, the float says so and a key closes
      it
- [ ] With an agent session of another host on show, the float names the
      host and says the view reads only this host

**Out of scope:**
- Running the view on another host: `slice-view/005`
- Subagents and background shells: the view follows the session the
  sidebar has on show
- Anything the view itself shows: `slice-view/001`
