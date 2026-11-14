## Frames on several workstations

**Category:** enhancement
**Summary:** Frames run on more than one workstation at once, each listing the same hosts' sessions and each moving only its own clients, so work goes on from either machine, or both, without one disturbing the other
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/041-waits-show-in-the-sidebar-only]

**Current behavior:**
The relay and the jumps assume one workstation per remote host:
- `ssh-tmux` attaches with `new -AD`, which detaches every other client
  on that session, so a second workstation's relay to a host drops the
  first one's
- A remote jump moves the first client on the host whose terminal name
  matches `tmux*`. A host that runs its own frame has such a client too,
  since the frame's terminal is `tmux-256color`, so a jump from another
  workstation can move that host's own frame instead of the relay
- A gather finds the session a remote host has on show the same way, so
  another workstation's sidebar can follow that host's own frame rather
  than its relay
- tmux keeps one current window per session, so two clients on one
  session show the same window, and selecting a window from one changes
  it for the other
- With `window-size latest`, as linux-ws has it, a window two clients
  show takes the size of the one last active, so focusing linux-ws's
  frame resizes the Mac's relay view of the same window

**Desired behavior:**
- Each workstation's frame lists every host its own `hosts.toml` names,
  with the same sessions any other frame lists for those hosts
- A jump, a pick or a new session from one frame moves only that frame's
  right pane and its own relay clients. No other workstation's frame or
  relay changes window, session or size
- A frame on a host is left alone when another workstation shows that
  host's sessions through a relay
- A workstation that sleeps, locks or closes its frame leaves the others
  as they were; its relays' clients go when their connections do, and
  hold nothing another frame needs

**Key interfaces:**
- How a relay attaches on its host, and how a jump names the client it
  moves: one tagged by its own relay, rather than the first matching one

**Acceptance criteria:**
- [x] A check of the sidebar's own, run in stand-in tmux servers for a
      host with its own frame client and two workstations' relays to it,
      shows a jump from either workstation moving only its own relay's
      client, and a gather finding each workstation's own relay's pane
- [x] **Maintainer:** With frames open on the Mac and linux-ws, both list linux-ws's
      sessions, the same in each, and the Mac's also lists remote-1's.
      linux-ws sits on one tailnet only and does not reach remote-1, so no
      real host carries two workstations' relays; the stand-in check
      above is that case's only test
- [x] **Maintainer:** From the Mac's frame, jumping to a linux-ws session leaves
      linux-ws's own frame on what it showed
- [x] **Maintainer:** From linux-ws's frame, jumping to a linux-ws session leaves the
      Mac's frame on what it showed: its right pane, and its sidebar's
      cursor on linux-ws's entries
- [x] **Maintainer:** Closing the Mac's frame or sleeping the Mac leaves linux-ws's frame
      and its relays working
- [x] **Maintainer:** A linux-ws Claude's turn ending marks its entry in both
      frames' sidebars

**Out of scope:**
- Sharing a sidebar's state (cursor, filter) between workstations
- Pins and hotkeys being the same on each workstation (each keeps its own)
- More than one frame on the same workstation
- Two frames keeping their own current window on one tmux session,
  which is multi-host-agents/048
