## Updates show in the overlay too

**Category:** enhancement
**Summary:** `:update` reports each host's steps and outcome in the progress overlay, as `:connect` does, and a job whose outcome the overlay shows no longer flashes it on tmux's message line as well
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/054-background-work-shows-its-progress]

**Current behavior:**
`:connect` shows its steps and outcome in the overlay, then its summary again
on tmux's message line, across the bottom of the frame. That line stays for
`display-time`, 750 ms by default, so it is seen and not read, and draws the
eye from the overlay that holds the same text for longer.

`:update` reports no steps. The sidebar's heading says updating, and each
host's summary flashes on the message line, one after another.

**Desired behavior:**
- `:update` shows each host it updates in the overlay, this workstation
  included, with the steps `:connect` shows and then the outcome, success or
  the reason it failed.
- A summary goes to the message line only where no overlay could show it: no
  frame running, or a tmux without floating panes.
- The full report still goes to the log, and the sidebar's headings still say
  updating and update failed, as today.
- A host that needs no update adds no line. Where nothing needed one, the
  overlay says so.

**Key interfaces:**
- `job_step` and `job_end`, which record one line for each job's process,
  where an update is one process that takes several hosts in turn
- `show_report`, which writes the log and the message line
- `progress_open`, which hides whether an overlay opened

**Acceptance criteria:**
- [x] An update of two stub hosts, one of which fails, shows each one's steps
      and outcome in the overlay, and each outcome stays its few seconds
      (validated by: test)
- [x] With the overlay showing it, neither an install's nor an update's
      summary reaches the message line (validated by: test)
- [x] With no overlay possible, the summary is on the message line
      (validated by: test)
- [x] The log holds the same report as before, and the headings' marks are
      unchanged (validated by: test)
- [x] From the Mac, `:update` can be followed host by host in the overlay
      (validated by: maintainer)

**Out of scope:**
- Messages from anything but these jobs, such as a refused `:wrap`
- How long tmux shows a message
- Updating hosts at the same time rather than in turn

**Open for the Maintainer:**
- A bare `:update` shows a `local` line even where this workstation was
  already current, since `update` runs `install.sh workstation` each time, so
  "no host to update" can stand beside it. Leaving the line out needs the
  installed commit compared with the working checkout's before the job starts.
- This workstation shows one step, building and linking, where a remote host
  shows several: `install.sh workstation` prints no step lines.
