## Checks never reach the tmux they run from

**Category:** bug
**Summary:** The checks' stub tmux sends a command to whatever server `TMUX` names, so a check run from inside a live tmux, as every agent session is, can act on the Maintainer's frame; it reaches only the check's own servers instead
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
The checks' shared `scratch` helper puts a stub `tmux` first on the PATH of
everything a check runs. Where `TMUX` is unset the stub reaches the check's
own server (`-L <name>`); where `TMUX` is set it runs the real tmux as it
is, on the server `TMUX` names. A check started from inside the
Maintainer's tmux inherits that `TMUX`, so the commands its sidebar or
picker sends reach the Maintainer's live frame. The helpers' header says
nothing there touches the usual tmux, which holds only where `TMUX` is
unset.

This happened: `stale.sh`, run by an Agent during taskbar/001, sent
`run-shell -b "claude-sidebar jump '' '' '' s-25h"` to the Maintainer's
frame, which displayed its failure. `stale.sh` now unsets `TMUX` itself.
`picker.sh` strips `TMUX` at each command it starts, and needs the stub's
`TMUX` branch for the frame it builds on its own server. Nine other
checks use the stub and unset `TMUX` nowhere: `agent-session.sh`,
`attach.sh`, `install.sh`, `interrupted-turn.sh`, `profile.sh`, `push.sh`,
`respawn.sh`, `stopped-subagents.sh` and `unanswered-host.sh`.

**Desired behavior:**
- No check sends a command to a tmux server it did not start, whatever
  `TMUX` and `TMUX_PANE` hold in the environment it is started from
- A check that builds a frame on its own server, as `picker.sh` does,
  still reaches that frame through the stub
- The guarantee lives in the shared helpers, so a new check that uses them
  has it without doing anything; a check needs no `unset TMUX` of its own
- The helpers' header says what holds, and holds

**Key interfaces:**
- The `scratch` helper's stub `tmux`, and its branch for a set `TMUX`
- `tmux_on` and `claim_server`, which already reach a named server with
  `TMUX` stripped
- How each check starts: the `TMUX` it inherits from whoever ran it

**Acceptance criteria:**
- [x] Every check under `claude-sidebar-loop/checks/` that sources the
      shared helpers, run with `TMUX` and `TMUX_PANE` naming a throwaway
      decoy server, sends that decoy no command: its message log and its
      windows are unchanged after the run (validated by: test)
- [x] The decoy check can go red: with the helpers' guard, `stale.sh`'s
      `unset TMUX` and its `run-shell` stub all removed, it reports the
      picker's `jump` reaching the decoy (validated by: test)
- [x] Every `picker.sh` check that passes on main before the change still
      passes after it, bar its `:connect` section, whose verdicts already
      vary from run to run on main (validated by: test)
- [x] The decoy check is a script under `claude-sidebar-loop/checks/` that
      answers `--help`, and README.md's list of checks names it
      (validated by: test)

**Out of scope:**
- Fixing `picker.sh` and `e2e.sh` failures that predate this slice
- Isolating anything but tmux, such as `~/.local`, HOME or the state
  directory, which the helpers already give each run
- Changing what any check asserts
