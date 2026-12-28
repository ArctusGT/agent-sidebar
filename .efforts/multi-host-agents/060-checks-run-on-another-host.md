## Checks run on another host

**Category:** enhancement
**Summary:** One command copies a checkout as it stands to another host, runs the check suite there, brings back what failed, and shows as a subagent of the session that ran it
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
The checks run on the host they are started on. Run whole, the suite starts
throwaway tmux servers and short-lived programs by the hundred a second, and
`decoy.sh`, given no arguments, runs most of the other checks a second time.
The Mac has twice hung in the kernel about a minute into that stretch of the
suite, taking every session with it.

Running it on linux-ws instead has been done by hand: the files copied over
ssh, the checks run under a HOME and a tmux socket directory of their own, and
main run beside them, since some checks fail there without the change under
test. Nothing in the sidebar shows such a run.

**Desired behavior:**
- A command under `dev/`, given an ssh destination and optionally the checks
  to run, copies the checkout it is run from to a new directory on that host
  and runs `cargo test` and the checks there. With no checks named it runs
  all that take no argument.
- What is copied is the working tree, uncommitted and new files included, and
  ignored files left out.
- The run touches nothing else on the host: HOME, the tmux sockets and the
  state directories are inside its directory, so sessions and tmux servers
  already there are not reached.
- Several checks run at once, and any that fails is run again alone, so a
  failure that came only from the load is told apart from one that repeats.
- With `--against COMMIT` that commit's tree is run too, and only the failing
  lines the checkout has and the commit does not are reported as its own.
- It prints a line per check and the failing lines, and keeps each check's
  log in a directory on this host that it names. It exits 0 only when nothing
  failed, or with `--against`, nothing the commit does not fail as well.
- While it runs, the Claude session that started it shows one subagent more
  in the sidebar, as `ask-strata` does, cleared however the run ends.
- It rides the master connection a relay to the host already has. With none
  it says so and starts nothing, rather than raise a login prompt an agent
  cannot answer.
- When it ends, or is interrupted, its processes and its directory on the
  host are gone.

**Key interfaces:**
- `ask-strata`'s marker for the calling session, holding the pid of the run,
  which `crustasium-state agent-on` records and the gathers count
- The relay's master connection, at the control path `ssh-tmux` and the loop
  share
- The checks' shared setup, which already gives each its own tmux socket
  directory
- The project's instructions to agents, which say how the suite is run

**Acceptance criteria:**
- [x] With a stub ssh that runs its command locally, an uncommitted change and
      a new file reach the copy, and an ignored file does not
      (validated by: test)
- [x] A passing, a failing and a once-failing stub check are each reported as
      what they are, and the exit status follows (validated by: test)
- [x] With `--against`, a line both trees fail is not reported as the
      checkout's (validated by: test)
- [x] The calling session's subagent count is one more during a run, and back
      after it ends, fails or is interrupted (validated by: test)
- [x] After a run and after an interrupted one, no process or directory of it
      is left on the host (validated by: test)
- [x] With no master connection open it exits nonzero, says to open the
      host's relay, and runs no ssh that could ask for a login
      (validated by: test)
- [x] The project's instructions tell agents on the Mac to run the full suite
      this way, and `decoy.sh` and `e2e.sh` never locally
      (validated by: test)
- [x] A full run from the Mac on linux-ws shows as a subagent in the sidebar,
      and no session already on linux-ws is disturbed
      (validated by: maintainer)

**Out of scope:**
- Running Claude, or a whole subagent, on another host
- Fixing the checks that fail on main today
- Making the suite start fewer programs
- Installing what the checks need on the host: a missing tool is reported
