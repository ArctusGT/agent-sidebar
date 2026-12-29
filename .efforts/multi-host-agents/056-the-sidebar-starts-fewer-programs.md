## The sidebar starts fewer programs

**Category:** bug
**Summary:** A sidebar with nothing new to show gathers once a second, starts at most three programs for each gather, starts no poll for a host with no master to ride, and writes only the frame file that is read
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
Every remote host's answer brings a gather, whether or not it differs from
the one before, and a poll that fails is an answer too. With six hosts listed
and none answering, the loop gathered about three times a second. Each gather
starts four `tmux` commands and one `git rev-parse`, and writes all 48
animation frames to the cache, of which only the first, `rows.0`, is read.
A host listed with `login = false` is polled by starting `ssh` even when it
has no master connection, where the poll can only fail, and ssh starts a
shell to run `ProxyCommand=false`.

Measured on the Mac, with two Claude sessions open: 82 to 105 programs
started a second by the whole host, from how fast process ids grew over four
10 s windows, and 531 KB/s written by the loop, from its
`proc_pid_rusage` over the same time. Listing new processes with their
parents for 15 s put the loop first among those that start them.

The Mac has twice hung in the kernel while programs were being started at a
high rate. A check suite was running both times and is the larger part of
that rate, so this slice lowers the exposure and does not claim to end it.

**Desired behavior:**
- An answer that is the same as the last one kept for its host brings no
  gather. One that differs, a host going down or coming back included,
  brings one at once, as today.
- A kick gathers at once, as today, and otherwise a gather comes every
  `GATHER_EVERY`.
- A gather starts at most three programs of its own.
- The workstation's own commit is read at most once every 10 s, not at each
  gather.
- A host with `login = false` and no master connection is marked down and no
  poll is started for it. `ssh` is asked only for the path of its control
  socket (`ssh -G`, which connects to nothing), and only when the set of open
  masters changes. Once its relay opens a master, the next poll rides it.
- Only `rows.0` is written, and only when its bytes differ from the last
  written. `stale` likewise.

**Key interfaces:**
- `Polls` and `Wake::Answer`: whether an answer wakes the loop
- `Remote::ssh_stdout`: the poll of a host that may not be logged in to
- `Head::read`, called at each gather
- `write_rows`: `crustasium`'s readers use `rows.0` alone; the comparison of
  rendered rows under `checks` waits for the last frame's file and has to
  take the frames another way

**Acceptance criteria:**
- [x] With hosts whose answers do not change, some answering and some
      failing, the loop gathers no more than 12 times in 10 s
      (validated by: test)
- [x] A changed answer shows in the rows without waiting for the next
      `GATHER_EVERY` (validated by: test)
- [x] With stubs counting what the loop starts, a gather starts at most three
      programs, and `git` starts at most twice in 10 s (validated by: test)
- [x] A `login = false` host with no master is marked down and no poll is
      started for it; `ssh` is asked only for its control socket's path
      (`ssh -G`, which connects to nothing), and only when the set of open
      masters changes; once its master is open it is polled and listed
      (validated by: test)
- [x] With nothing changing, no file in the cache is written between two
      gathers, and no `rows.N` but `rows.0` exists (validated by: test)
- [x] On the Mac, with the hosts connected, the sidebar shows changes as
      promptly as before (validated by: maintainer)

**For the Maintainer:**
- `git` can start more than twice in 10 s when two or more hosts are at
  commits this checkout lacks: one `git` for each such commit every 10 s.
- A host's standing can lag a moved workstation HEAD by up to 10 s.
- The set of open masters is compared by socket name, so a `login = false`
  host can stay shown down although its master is open, where stale sockets
  are left under two host names of the Mac and the name changes back. Any
  other `crustasium` socket coming or going clears it.

**Out of scope:**
- Backing off from a `login = true` host that stays down
- The programs the status line, the hooks and tmux's own status bar start
- What the check suite starts, and where it is run
- Starting the tmux servers from launchd
