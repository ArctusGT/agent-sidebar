## Each workstation keeps its own window

**Category:** bug
**Summary:** Two workstations showing the same tmux session on a host each keep their own current window, and a relay whose connection died stops counting as someone watching
**Status:** needs-triage
**blocked-by:** [multi-host-agents/040-frames-on-several-workstations]

**Current behavior:**
- tmux keeps one current window per session, so two clients on one
  session show the same window: a workstation's relay and another
  workstation's relay, or a host's own frame and a relay to it.
  Selecting a window from one changes it for the other
- Each workstation's relay tags its own client on the host, and no
  longer detaches the session's other clients on connecting, so a
  second workstation does not drop the first. A connection that dies
  (sleep, wifi change) leaves its client on the host until sshd drops
  it, and that client still counts as watching the window it shows, so
  a turn ending there gets no `●` in any sidebar
- A relay's tag on the host names its client by pid and stays when that
  client goes, until the relay reconnects. A new client given the same
  pid in that time would be taken for the relay's

**Desired behavior:**
- Two workstations on the same repo's tmux session on a host work in
  different windows of it, each keeping its own current window, and a
  host's own frame keeps its window while a relay to that host switches
- A relay reconnecting after its connection died leaves no client of
  its old connection counting as watching, and no tag naming a client
  that has gone
- The sessions and panes the sidebar lists for a host are the same
  however many workstations relay to it: no session or pane listed
  twice, and `active` and `unseen` as one workstation alone would see
  them
- What a workstation's relays add on a host goes when they do, and
  nothing they add shows as a repo or session of its own in any sidebar
  or picker

**Key interfaces:**
- How a relay attaches on its host, and the client tag 040 gave each
  workstation's relay
- How a jump finds or opens the place its own relay shows a session
- `crustasium-sessions`' `active` and `unseen`, and the loop's reading of
  this host's panes

**Acceptance criteria:**
- [ ] In stand-in tmux servers, two workstations' relays on the same
      session of a host, each in a different window, stay on their own
      windows while either switches
- [ ] In stand-in tmux servers, a relay whose connection was cut and
      which reconnects leaves the window it showed marked by a turn
      ending there
- [ ] `crustasium-sessions` and the loop's rows list each session once, with
      the same `active` and `unseen`, with zero, one or two
      workstations relaying to the host
- [ ] **Maintainer:** Both frames, the Mac's and linux-ws's, on the same
      remote-1 repo session, each in a different window of it, stay on
      their own windows while either switches
- [ ] **Maintainer:** Sleeping the Mac with its frame on a linux-ws
      window, then ending a turn in that window from linux-ws's frame
      while looking elsewhere, marks the entry in linux-ws's sidebar

**Out of scope:**
- Two clients on the same window sharing its size, which is accepted
- The host's single clipboard socket, which a second workstation's relay
  takes from the first
- More than one frame on the same workstation
