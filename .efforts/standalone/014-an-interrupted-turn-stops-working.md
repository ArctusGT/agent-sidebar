## An interrupted turn stops working

**Category:** bug
**Summary:** A turn the Maintainer interrupts stops showing as working, so the clawd settles when Claude stops rather than at the next prompt
**Status:** ready-for-closure

**Current behavior:**
The hooks open a session's main turn on `UserPromptSubmit` and close it on
`Stop`, and the sidebar shows a session with its turn open as working, with
its clawd running.

Claude Code fires no `Stop` for a turn the user interrupts. Measured on the
Mac: a session ran a Bash loop and the Maintainer pressed Ctrl-C. The
session's transcript ends in a user entry reading `[Request interrupted by
user for tool use]`, and its state file stayed `state: working`, `turn:
true`, so the clawd kept running though Claude had stopped. It stays that way
until the next prompt or the end of the session.

The session's transcript is `<sid>.jsonl` in its project's directory under
`~/.claude/projects`, beside the directory that holds its subagents'
transcripts, which both gathers already find for the subagent count.

**Desired behavior:**
- A session whose own transcript ends in an interrupt, by the same rule a
  subagent's is judged stopped by, has its main turn closed: it shows idle,
  or waiting where a wait stands
- The next prompt opens the turn again as now, since the transcript then
  ends in that prompt
- A session with no transcript found is shown as its state file says, as
  now
- Both gathers agree: this host's (`claude-sidebar-loop sessions`) and what
  `claude-sessions` reports for a remote host

**Key interfaces:**
- The derived `state` and `turn` of each session, as both gathers print them
- `claude-sessions --help`, which says how `state` is derived

**Acceptance criteria:**
- [x] A check gives a session a state file with its turn open and a
      transcript whose last entry is an interrupt, and both gathers report
      it idle with its turn closed
- [x] The same check with a later prompt entry after the interrupt reports
      it working
- [x] A session with its turn open and no transcript is reported working
- [x] **Maintainer:** In a live session, Ctrl-C during a tool call settles
      the clawd within a gather
- [x] **Maintainer:** In a live session, Ctrl-C while Claude is writing
      settles the clawd within a gather (its transcript's ending is
      unmeasured for a main session; a subagent stopped mid-reply ends in
      `[Request interrupted by user]`)

**Out of scope:**
- A session's age after an interrupt; it keeps counting from when the turn
  opened
- Whether an interrupt should also clear a wait that stood when it came
- Hooks such as `PostToolUseFailure`, which fire only while a tool runs and
  so miss an interrupt while Claude is writing
