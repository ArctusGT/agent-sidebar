## A session's age stops at its last recorded state

**Category:** bug
**Summary:** A live session whose hooks stop writing its state file goes on showing the age of the last state they wrote, so the sidebar can say `idle 278h` of a session that finished a turn four days ago
**Status:** needs-info
**blocked-by:**

**Current behavior:**
On remote-1, the sidebar's #21 (`iot-infra`, pane `%12`) showed `idle 278h`.
Its pane showed Claude Code's last turn as done Sunday, about four days
earlier, with Teleport output from the evening of 2026-10-25 above it. The
state file and Claude Code's own record agree on the session and the
process: `3ca57b27`, pid 2887492, `%12`, `since` 278 hours back. The pane
is not showing another session and the session id did not change, so the
turns since then reached no hook that writes the file.

A state file is rewritten only by `claude-session-state`, and its `since`
moves only when the state changes, so a session whose hooks do not run
keeps its last age for as long as its process lives.

Measured on remote-1: the process (`ps -o lstart=`) started 2026-10-17
11:39:51, and its state file was last written a second later, by
SessionStart. `~/.local/bin/claude-session-state`, the command the
settings' hooks name now, is a link made 2026-10-20 16:46, when the host
side moved into this repo. No error reaches the session or the sidebar.

The cause is unproven. The explanation first drawn from this, that a
process keeps the hooks it read at start, is contradicted by Claude
Code's settings documentation ("When edits take effect"): it watches its
settings files and reloads edits to `hooks` in the running session.
Whether the reload missed this process (`~/.claude/settings.json` is a
link into dotfiles there, and the version running on 2026-10-17 may not
have reloaded), or the hooks ran and did not write the file, is
unmeasured.

Not explained: no transcript named `3ca57b27*.jsonl` is under
`~/.claude/projects/-home-ops-iot-infra/`, though the process runs.

**Reproduce (on the host, read-only):**

    cd ~/.local/state/claude-sessions
    for f in $(ls *.json | grep -v context); do jq -r '[.session_id[0:8], .state, ((now - .since)/3600 | floor), .pid, .tmux_pane, .cwd] | @tsv' "$f"; done | sort -k6
    for f in ~/.claude/sessions/*.json; do echo "$(basename "$f" .json) $(jq -r '.sessionId[0:8] + " " + (.cwd // "")' "$f")"; done

A row whose age is far older than its pane's last turn, with the same pid
and session in both lists, is this bug.

**Desired behavior:**
- A session's age in the sidebar is no older than its last turn
- Nothing is built until the cause is measured

**Key interfaces:**
- `claude-session-state` and the state file's `since`
- `claude-sessions`, which joins the state files to Claude Code's records
- Claude Code's hooks as a running process holds them

**Acceptance criteria:**
- [x] **Maintainer:** On remote-1, whether pid 2887492 still runs, and
      whether its state file has been written since 2026-10-17, is
      reported in this slice: on 2026-11-01 the pid had ended and its
      state file was gone, under Claude Code 2.1.316, with
      `~/.claude/settings.json` a link into dotfiles since 2026-10-17
      10:18, before the process started. The case can no longer be
      measured; the next session found by "Reproduce" is
- [ ] The cause is measured on a host and named in this slice
- [ ] **Maintainer:** On remote-1, no session shows an age older than its
      last turn

**Out of scope:**
- Pushing the host side to hosts (044)
- Claude Code's own background-session list, which leaves out sessions
  in tmux panes by its own design
