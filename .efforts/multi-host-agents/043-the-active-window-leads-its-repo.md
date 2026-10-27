## The active window leads its repo

**Category:** bug
**Summary:** A repo's numbered entry stays on the session last used in it, read from the active window of its tmux session, rather than falling back to state-file order the moment the frame shows something else
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A host's sessions group by repo, and the first of each group leads it:
numbered, unindented, carrying the repo as its label. In a group, the
session in the pane the frame's right pane shows comes first, then the
others with a pane, then those with none, each in the order
`claude-sessions` printed them, which is state-file order. Once the frame
shows a session in another repo or on another host, the group has
nothing on show, and its lead becomes whichever session's file comes
first. On linux-ws, with `agent-sidebar:1` the active window, jumping to
a remote-1 session put `agent-sidebar:2` on top.

**Desired behavior:**
- In a group, the session on show leads, as now; with none on show, the
  session whose pane is in the active window of its tmux session leads;
  then the other sessions with a pane, then those with none
- Where several of a group's sessions are in active windows (more than
  one tmux session in a repo), the order among them is the order
  `claude-sessions` printed them
- The lead does not change when the frame shows a session elsewhere, on
  this host or another, and does change when a jump selects another
  window in the repo's tmux session
- Remote hosts' groups follow the same rule, from their own tmux; a host
  whose `claude-sessions` predates the field groups as today

**Key interfaces:**
- The panes the binary and `claude-sessions` list from the default tmux
  server, read with `#{window_active}`, and the session record each emits
- `listed` in the gather, which orders a host's sessions within a group
- The typed `Session` the renderer gets

**Acceptance criteria:**
- [x] A gather test: with nothing on show, a group's session in an active
      window leads one listed first in state-file order; with another of
      its sessions on show, that one leads
- [x] The binary's local sessions still equal `claude-sessions`' output, by
      the shipped comparison, with the field present in both
- [x] A session with no pane, and a remote host whose output lacks the
      field, order as today
- [x] **Maintainer:** The Maintainer jumps from a local repo with two sessions to a remote-1
      session and sees the local repo's lead unchanged; then jumps to the
      repo's other session and back to remote-1, and sees that other session
      keep the lead

**Out of scope:**
- How sessions group into repos, and the order of the groups
- Entry numbers and pins
- Which window a jump selects

**Left for the Maintainer (named by the reviews, past this slice):**
- The pane format is a tab-separated line read by position in
  `bin/claude-sessions`, `Pane::parse` and `checks/compare-sessions.sh`, so
  each new field shifts the title's index in all three. Naming the fields or
  sharing one serialization is a cross-cutting change.
- The placement rank in `listed` is the integers 0 to 3; a named, ordered
  enum would say what they are.
