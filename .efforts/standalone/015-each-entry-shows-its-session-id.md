## Each entry shows its session id

**Category:** enhancement
**Summary:** Every session entry in the sidebar shows the first six characters of its Claude session id, so the Maintainer and the Agent can name one entry unambiguously, apart from its hotkey or position
**Status:** ready-for-closure

**Current behavior:**
An entry is named by its repo, its session name and its hotkey number, if
it has one. Several sessions in one repo on one host share a heading, names
are clipped at the sidebar's width, and a hotkey belongs to a repo rather
than a session, so in conversation "the agent-sidebar entry on linux-ws"
can mean any of several sessions. The session id that would settle it is in
every entry's data (`session_id` in `claude-sessions`' output) and nowhere
on screen.

**Desired behavior:**
- Each session entry shows the first six characters of its session id,
  dimmed, on its status line right after the age and the unseen dot
- The same prefix finds the session in `claude-sessions`' output and in
  Claude Code's own record of it, with no other lookup
- A hotkey slot with no session, and a host's heading, show no id

**Key interfaces:**
- The loop's rendering of a session entry's three lines; a helper there
  already shortens an id, to eight characters, for an entry with no name
- `session_id` in each session as `claude-sessions` and
  `claude-sidebar-loop sessions` print it, unchanged

**Acceptance criteria:**
- [x] A unit test renders an entry and finds the session id's first six
      characters on its status line, after the age, for a local session and
      a remote host's session
- [x] An entry with no name still falls back to its shortened id on its
      name line, as now
- [x] A hotkey slot with no session and a host's heading carry no id
- [x] **Maintainer:** In the Mac's frame, an entry's id matches the
      `session_id` the Agent reads for that session from `claude-sessions`
      on its host

**Out of scope:**
- The picker (the frame's M-Space float)
- Matching the ids Claude Code's own peer list shows, which are not
  session ids
- Typing or jumping to an entry by its id
