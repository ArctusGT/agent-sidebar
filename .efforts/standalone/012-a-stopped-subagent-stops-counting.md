## A stopped subagent stops counting

**Category:** bug
**Summary:** A subagent that was stopped rather than finished stops counting, whichever way it was stopped, so the sidebar's `+N` shows only subagents still running
**Status:** ready-for-closure

**Current behavior:**
The hooks count a session's running subagents by marker: `SubagentStart`
writes one named by the subagent's `agent_id`, `SubagentStop` removes it, and
the sidebar's orange `+N` is the markers left.

Claude Code fires no `SubagentStop` for a subagent that is stopped, so its
marker stays and the entry shows it as running until the session ends.
Measured on the Mac, both ways a background agent is stopped:
- by the main agent's `TaskStop` call: the entry kept `+1` for two hours
  while the agent itself reported nothing running
- from the `/tasks` panel: no hook and no tool call at all; the main session
  only receives a `<task-notification>` with `<status>killed</status>`

Either way the subagent's own transcript ends with a user entry reading
`[Request interrupted by user]` (after `TaskStop`) or `[Request interrupted
by user for tool use]` (from the panel). The transcript sits beside the
session's own, under the session's directory, named by the subagent's id.

**Desired behavior:**
- A subagent whose transcript ends in an interrupt is not counted, whichever
  way it was stopped
- Its marker stays, so a stopped subagent that is resumed and writes again
  counts again; `SubagentStop`, `SessionEnd` and the dead-session sweep
  remove markers as now
- A marker whose transcript cannot be found counts, as now
- Both gathers agree: this host's (`claude-sidebar-loop sessions`) and
  what `claude-sessions` reports for a remote host

**Key interfaces:**
- The `subagents` count of each session, as both gathers print it
- `claude-sessions --help`, which says what `subagents` counts

**Acceptance criteria:**
- [x] A check gives a session two markers, one whose transcript's last entry
      is an interrupt and one whose is not, and both gathers report
      `subagents: 1`
- [x] The same check with the interrupted transcript then gaining a later
      entry reports `subagents: 2`
- [x] A marker with no transcript is counted
- [x] **Maintainer:** A background agent stopped from the `/tasks` panel
      fires no `SubagentStop` and leaves its marker; its transcript ends in
      `[Request interrupted by user for tool use]`
- [x] **Maintainer:** In a live session, a background agent stopped from the
      `/tasks` panel, and another stopped by `TaskStop`, each drop the
      entry's `+N` within a gather

**Out of scope:**
- Expiring markers by age; a running subagent can sit in one long tool call
  without writing anything
- Reading the main session's task notifications
- A foreground subagent interrupted with Esc, which is unmeasured
