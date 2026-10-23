## Daemon jobs get the unseen mark

**Category:** bug
**Summary:** A session run by a `claude daemon` and shown in a pane through `claude attach` gets `@claude_wait` set on that pane's window when its turn ends or it asks something unwatched, so the sidebar's `●` shows for it as for a session started in its pane
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
`claude-tmux-status wait` marks the window of `$TMUX_PANE`. A background
job's hooks run under the `claude daemon`, not in the pane showing it, so
they have no `$TMUX_PANE`: the hook only rings the relay, and no window is
ever marked. `claude-sessions` and the binary's `sessions` still find the
job's pane, by its `@claude_attach` tag or by its title naming the
session, so the entry lists and jumps, but `unseen` is always false.

Seen on remote-1: `wtc-membrane-splc` (a job shown in `iot-infra-3:1`, its
state file's `tmux_pane` null) ended a turn in a detached session, and
the window's `@claude_wait` stayed unset.

**Desired behavior:**
- With no `$TMUX_PANE`, `claude-tmux-status wait` marks the window of the
  pane showing its session, chosen by the same rule `claude-sessions`
  uses for that session's `tmux_pane`, and does nothing where no pane
  shows it
- The "is anyone looking" test applies to that pane as it does to
  `$TMUX_PANE` today
- A session with `$TMUX_PANE` is marked as now
- The rule for which pane shows a session stays in the places that
  already hold it (`claude-sessions` and the binary's `sessions`); the
  hook does not become a third copy that can drift

**Key interfaces:**
- `claude-tmux-status`'s `wait`, and the hook JSON it is given on stdin
  (its `session_id`)
- `claude-sessions`' `tmux_pane` for a session
- `@claude_wait` on a window, as the sidebar reads it

**Acceptance criteria:**
- [x] On a throwaway tmux server with its own TMPDIR, a session whose
      state file has no `tmux_pane` and whose pane carries its
      `@claude_attach` tag gets `@claude_wait` on that pane's window from
      `wait` run without `$TMUX_PANE`, while that window is not looked at
- [x] The same run with the window looked at sets nothing
- [x] `wait` without `$TMUX_PANE` for a session no pane shows sets nothing
      and still rings the relay
- [x] e2e.sh's existing `@claude_wait` cases pass unchanged
- [x] The Maintainer sees the `●` on a remote-1 daemon job's entry in
      ArcM5's sidebar after it ends a turn unwatched, and sees it clear on
      jumping to it. Only while the relay is on another of remote-1's
      sessions: the one it sits on counts as looked at, and a daemon job has
      no `$SSH_CONNECTION` to say otherwise, so nothing marks it

**Out of scope:**
- The bells and status bar markers (multi-host-agents/041)
- How `claude-sessions` chooses a session's pane
- A pane tagged with a job that is no longer live (`%13` on remote-1,
  showing `claude agents`)

**Left for the Maintainer (named by the reviews, beyond this slice):**
- `clear` without `$TMUX_PANE` still does nothing, so a daemon job marked
  while unwatched is cleared only by selecting its window, not by a prompt
  sent through `claude attach`
- the pane found now also gets the bell on its tty, as `$TMUX_PANE` does;
  whether a daemon job's pane should ring is 041's question
- the hook runs the whole `claude-sessions` listing (which also removes
  dead sessions' state files) for one session's `tmux_pane`; a per-session
  query would avoid the scan
- nothing checks that `claude-sessions` and the binary's `sessions` pick the
  same pane for a daemon job
- the session the relay sits on is never marked, daemon job or not: the
  looking test counts any attached client, and only `$SSH_CONNECTION`
  excuses an ssh one, which a daemon job lacks and which only ever rang
  the bell. Proposed for 041: count a session as looked at only when a
  client other than `@relay_client` is attached
