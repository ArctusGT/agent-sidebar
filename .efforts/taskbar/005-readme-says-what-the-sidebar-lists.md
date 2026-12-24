## The README says what the sidebar lists

**Category:** bug
**Summary:** The root README's opening says the sidebar lists every session, and its check list restates what each check's `--help` already says
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
The README's opening line describes the frame as listing every Claude
session on this host and each remote host it reaches. Since the stale
cutoff, the sidebar lists only sessions in recent use, and the rest are in
the `M-Space` picker; the sidebar's own section of the README already says
so, the opening does not.

The paragraph naming the scripts under the loop's `checks/` describes what
several of them check, `stale.sh` and `decoy.sh` at length, in the same
words as each script's `--help`. It has grown into one long sentence that
also carries how the checks keep away from the usual tmux and which
settings choose the script and binary they run.

**Desired behavior:**
- The opening says the frame lists the sessions in recent use on this host
  and each remote host it reaches, with the rest in its `M-Space` picker
- The checks paragraph names the scripts and points at `--help` for what
  each checks, instead of describing them
- What stays in prose is what no `--help` holds: that each check runs in
  its own directory and tmux servers, away from the usual tmux, and the
  settings that choose the script and binary the checks run

**Key interfaces:**
- The root README's opening and its "Build and check" section
- Each check's `--help`, which becomes the one place its description lives

**Acceptance criteria:**
- [x] The README's opening no longer says the sidebar lists every session
      (validated by: test)
- [x] No check's description in the README repeats its `--help`; every
      check script the README names exists and answers `--help`
      (validated by: test)

**Out of scope:**
- Changing any check's `--help` text
- The rest of the README beyond the opening and the checks paragraph
