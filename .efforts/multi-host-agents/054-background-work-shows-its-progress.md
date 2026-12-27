## Background work shows its progress

**Category:** enhancement
**Summary:** A small overlay in a corner of the frame shows each step of work the sidebar runs in the background, such as a host install, while it runs, and closes once it ends
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/050-connect-installs-a-host-from-a-checkout]

**Current behavior:**
`:connect` starts a host install in the background. Nothing shows until it
ends, when its summary goes to tmux's message line and its report to the
sidebar's log. An install waiting on a prompt, or stuck, looks the same as
one that has not started, and only the process list tells them apart.

**Desired behavior:**
- While a background job runs, an overlay of a few lines in a corner of the
  frame names the host and its current step (connecting, cloning, checking
  out, linking), each replacing the last.
- A job waiting on the Maintainer, such as an approval prompt, says so.
- When the job ends, the overlay shows its outcome, success or the reason
  it failed, for a few seconds, then closes. Two jobs at once each have
  their own line.
- The overlay never takes focus and never blocks typing in either pane.
- The report and summary still go where they go today.

**Key interfaces:**
- The host install entry point 050 adds, as the first job to report steps
- A way for a background job to report a step, which the overlay reads

**Acceptance criteria:**
- [x] A stub install that reports three steps shows each in turn, then its
      outcome, then the overlay closes (validated by: test)
- [x] A failed stub install leaves its reason on show before the overlay
      closes (validated by: test)
- [x] Typing in the frame's right pane while the overlay shows reaches that
      pane (validated by: test)
- [x] From the Mac, `:connect` to a host shows its steps in the overlay as
      it installs (validated by: maintainer)

**Out of scope:**
- Updating hosts (multi-host-agents/052), which can report steps the same
  way once it exists
- A history of past jobs: the log holds that

**For the Maintainer:** left as it is.
- A resize of the terminal during a step leaves the overlay where it was until
  the next step.
- An install whose parent process is killed with KILL can go on for a while
  after the overlay says it stopped.
- An install cut off by a crash shows "stopped before it finished" once, when
  the next overlay opens.
- The `close-pane`, `e2e`, `picker`, `strata` and `wait-daemon` checks fail the
  same 35 lines on main without this slice, on the Linux workstation
  (`linux-ws`).
