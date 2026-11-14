## M-w on an entry closes its window

**Category:** enhancement
**Summary:** M-w with the sidebar focused closes the window of the entry under its cursor, after a prompt to confirm, ending the Claude sessions in it and keeping their conversations
**Status:** ready-for-closure

**Current behavior:**
The frame's M-w acts only from the right pane: it closes the active pane
of what the right pane shows, and refuses a pane running Claude ("Claude
runs here: not closed"). With the sidebar focused it does nothing. Ending
a session listed in the sidebar means jumping to it, quitting Claude and
closing its window by hand, and a background session has no way to be
stopped from the sidebar at all.

**Desired behavior:**
- With the sidebar focused, M-w acts on the entry under its cursor, on
  whichever host the entry is on
- For an entry with a pane, it asks to confirm in the frame, naming the
  host, the tmux session and window, and how many Claude sessions run in
  that window. On yes it closes the whole window, every pane in it
- Each Claude session in the window ends, and its conversation is kept,
  as quitting Claude keeps it: `claude --resume` reopens it
- For a background entry, with no pane, it asks to confirm the same way
  and on yes stops the session with `claude stop`, which keeps its
  conversation too
- Anything but yes leaves everything as it was
- A window that is the last of its tmux session is closed the same way,
  after the same prompt, which then ends that tmux session. The frame
  survives it: a client in the frame's right pane that showed the session,
  the usual tmux's or a relay's, moves to another session rather than
  ending
- A heading, or a hotkey slot with no session, does nothing
- M-w from the right pane on a pane running Claude asks the same way for
  that pane's window, on whichever host it shows, rather than refusing,
  since a click on an entry jumps to it and leaves the right pane focused.
  On any other pane, and from a float, it closes the pane as now

**Key interfaces:**
- The frame's key table and its `close-pane` action, which M-w runs today,
  and the keybindings file that lets the Maintainer rebind it
- The sidebar's notion of the entry under its cursor: its ssh host, pane,
  relay session and session id, as a jump reads them
- `claude stop <id>`, which takes the daemon's job id, as `claude attach`
  does

**Acceptance criteria:**
- [x] In stand-in tmux servers, M-w on an entry with a pane, answered
      yes, closes that entry's whole window and nothing else
- [x] Answered anything but yes, nothing is closed or stopped
- [x] A window that is the last of its tmux session, answered yes, is
      closed, and the frame's right pane goes on showing another session
- [x] On a background entry, a yes stops that session through
      `claude stop` with its job id
- [x] On a heading or an empty hotkey slot M-w does nothing, and from
      the right pane it closes a pane that runs no Claude as before
- [x] In stand-in tmux servers, M-w from the right pane on a pane running
      Claude asks, and a yes closes that pane's window, for a local pane
      and a host's
- [x] **Maintainer:** On the Mac's frame, M-w on a linux-ws entry asks,
      and a yes closes its window there; the session's conversation is
      listed by `claude --resume` on linux-ws
- [x] **Maintainer:** M-w on a local background entry asks, and a yes
      removes it from the sidebar

**Out of scope:**
- Closing a single pane from the sidebar
- Parking an interactive session as a background job instead of ending it
- Closing several entries at once
- The picker (the frame's M-Space float)
