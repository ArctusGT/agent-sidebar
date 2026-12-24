## Clean up a session from the picker

**Category:** enhancement
**Summary:** A picker command opens the chosen session and asks its agent, through a cleanup skill, what is left before it can be closed, so a stale session is closed knowing nothing is lost
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
A session no longer needed is closed by hand: shown, read back over for
what was left uncommitted or unfinished, then closed with `M-w`. Nothing
asks the session's agent, which knows what it left. The picker takes
`:connect` as its only `:` command.

**Desired behavior:**
- A picker command, `:wrap` with a session item chosen, shows that session
  and submits the cleanup skill's slash command into its Claude Code
  prompt, as though the Maintainer had typed it
- The cleanup skill has the agent report, from the session's own work and
  the repo's state, what stops the session being closed:
  - work left uncommitted, and whether it is the session's or someone
    else's
  - work that needs a slice raised, or a handoff written, before the
    context is lost
  - otherwise, that nothing is left
- The skill reports and changes nothing; it neither commits, writes a
  handoff nor exits. Closing stays the Maintainer's, with `M-w`
- `:wrap` on an item that is not a live session (a repo, a host heading,
  an unreachable host) opens nothing and says so
- `:wrap` on a session that is working or waiting opens it and sends
  nothing, and says why
- The skill is agent-sidebar's: `install.sh` puts it in the user's Claude
  skills directory on a workstation, and `push` puts it there on a remote
  host, so `:wrap` works on a session on remote-1 as on the Mac

**Key interfaces:**
- The picker's `:` commands, beside `:connect`, and its `--header` line
  that names them
- The picker's item fields (host, relay, pane, id, dir), which say which
  session was chosen
- `push`'s list of files it puts on a host, and its stamp, which the skill
  joins
- Sending keys into a remote session's pane goes through that host's
  tmux; on remote-1 that tmux is `~/.local/bin/tmux`, never `/usr/bin/tmux`
  (this repo's CLAUDE.md)

**Acceptance criteria:**
- [x] `claude-sidebar --help` names `:wrap` under the picker
- [x] A check with a stub idle session: `:wrap` sends the skill's slash
      command to that session's pane, followed by Enter, and shows the
      session
- [x] The same check: `:wrap` on a working session, on a repo item and on
      an unreachable host sends nothing and displays a message
- [x] `push` to a stub host puts the skill in that host's Claude skills
      directory, and the stamp changes when the skill does
- [x] `install.sh` puts the skill in the workstation's Claude skills
      directory
- [x] **Maintainer:** `:wrap` on a stale session on remote-1 brings up the
      session with the agent's report of what is left, and nothing in the
      repo has changed

**Out of scope:**
- The agent committing, handing off or exiting on its own
- A diff or git state shown in the picker
- Closing several sessions at once
- The stale section of the picker: taskbar/001
