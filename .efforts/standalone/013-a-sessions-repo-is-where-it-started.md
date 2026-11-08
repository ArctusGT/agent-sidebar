## A session's repo is where it started

**Category:** bug
**Summary:** A session is grouped, and matched to a hotkey, by the repo it was started in, so it stays put while Claude moves between directories
**Status:** ready-for-human

**Current behavior:**
A session's `repo` is the repo root of its live working directory, the `cwd`
the hooks last recorded. That directory follows every `cd` Claude makes, so a
session moves between headings and drops off its hotkey as it works.

Measured on linux-ws: a session started in `~` and moved 24 times in two days
between `~`, `~/Play/wow-addons` and directories under it. The hotkey pinned to
`linux-ws ~/Play/wow-addons` showed it only while it was in that repo, and
"no session" the rest of the time.

Claude Code's own record of a running session (`~/.claude/sessions/<pid>.json`)
holds the directory it started in as `cwd`. It matches the first `cwd` in the
session's transcript and stays there when the session moves, measured on
sessions on the Mac and linux-ws that had moved to a subdirectory, another
directory or a worktree.

**Desired behavior:**
- A session's `repo` is the repo root of the directory it started in, from
  Claude Code's record, both in this host's gather and in what
  `claude-sessions` reports for a remote host
- A session with no record falls back to the live `cwd`, as now
- Everything keyed by `repo` follows: the heading a session is listed under,
  the hotkey it fills, and the tmux session a jump or a new session names
- The live `cwd` stays in the session's data as it is

**Key interfaces:**
- The `repo` field of each session, as `claude-sessions` prints it and as
  `claude-sidebar-loop sessions` prints it; both read Claude Code's records
  already, for the session's name
- `claude-sessions --help`, which says `repo` is "the repo root its cwd is in"

**Acceptance criteria:**
- [x] A check gives a session a record whose `cwd` is one repo and a state
      file whose `cwd` is another, and both `claude-sessions` and
      `claude-sidebar-loop sessions` report the record's repo
- [x] With no record, both report the state file's repo, as now
- [x] The two still agree with each other on every session, as the check
      comparing them already requires
- [ ] **Maintainer:** On linux-ws, a session started in `~/Play/wow-addons`
      stays on its hotkey while it works in `~` and back

**Out of scope:**
- Changing what a hotkey holds: it stays a host and a repo
- Moving a session started elsewhere onto a hotkey. A session started in `~`
  is `~`'s, wherever it goes
- Telling apart several sessions in one repo on one hotkey

**Open for the Maintainer:** a background session reattached with no pane now
opens its window in its repo, not in its live cwd; the slice named only the
tmux session. Keep it, or open the window in the live cwd.
