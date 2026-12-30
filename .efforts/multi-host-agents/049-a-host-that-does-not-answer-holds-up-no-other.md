## A host that does not answer holds up no other

**Category:** bug
**Summary:** Each remote host is polled on its own and its last answer kept, so a gather reads this host's sessions and each remote's latest answer without waiting on ssh, and a hotkey given or a session started shows at once rather than after the slowest host's timeout
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A gather reads this host's sessions in-process and polls every remote host
over ssh at once, then waits for all of them before it renders. A host that
does not answer (one that is asleep, such as a Steam Deck, or off the
network) costs the whole ssh `ConnectTimeout` of 3 s, so every gather takes
3 s while any listed host is down.

Measured on the Mac with `time crustasium-loop rows`: 3.03 s on each of
5 runs with the hosts file listing two unreachable hosts, 0.03 s with an
empty hosts file (`CLAUDE_SIDEBAR_HOSTS` pointing at one).

A kick (from `pin-shown`, `new`, a jump, a closed entry) waits for any
gather already running, then gathers again, so the change it made shows 3
to 6 s later.

**Desired behavior:**
- Each remote host the hosts file lists is polled on its own, one poll at a
  time per host, each starting `GATHER_EVERY` after its last ended, and its
  latest answer (its sessions, its client's pane, or that it did not
  answer) is kept
- A gather reads this host's sessions and the latest answer kept for each
  remote, and never waits on ssh
- A remote's answer arriving brings a gather, so what changed there shows
  as soon as it is known, not on the next local gather
- A kick gathers at once, as today, and each remote starts a new poll as
  soon as its current one ends, without waiting out `GATHER_EVERY`, so a
  session started or closed on a remote host shows one round trip later
- A host that has not answered yet since the sidebar started is listed
  under its heading with no sessions, not marked down; it is marked down
  once a poll of it fails, and no longer once one succeeds
- The cursor follows a jump as it does today: a gather whose parts may
  predate the latest jump does not take the cursor back to the session on
  show before it
- The `rows` subcommand, which gathers once and prints, still waits for
  every host, so its output is unchanged

**Key interfaces:**
- `gather::gather()`, which today spawns a poll per remote and joins them
  all; the per-host polls outlive one gather and are read by it
- `poll`, which resolves the remote's `on_show` from the frame's current
  `OnShow`. A kept answer keeps the relay client's pane, and which host the
  frame shows is resolved at gather time, so switching to a host's relay
  needs no new poll to put its session on show
- `Gather`'s `since` and `moved`, which `Serve` compares with `jumped` to
  decide whether the cursor follows. They assume a gather's data is no
  older than its start, which a kept remote answer breaks: `since` must be
  the `jumped` read before the oldest part of the gather began, not before
  the gather did
- The kick fifo's protocol, `pos N`, `close`, and an empty line for a kick,
  is unchanged

**Acceptance criteria:**
- [x] With a hosts file listing a host that does not answer, a kick's
      gather is rendered in well under a second, measured by a check
- [x] A remote host that answers has its sessions listed, and one that
      stops answering is marked down within one poll timeout
- [x] A host not yet answered is listed with no sessions and not marked
      down
- [x] A kick has each remote poll again as soon as its current poll ends
- [x] A jump to a session on a remote host leaves the cursor on it, and an
      answer kept from before the jump does not move it back
- [x] `crustasium-loop rows` prints the same list as before this slice
- [x] No check under `checks/` fails that passed before this slice
      (validated by: test)
- [x] **Maintainer:** On the Mac with the Steam Deck asleep, giving the
      session on show a hotkey and starting a session from the sesh picker
      each show in the sidebar without a visible pause

**Out of scope:**
- Changing the ssh options or `ConnectTimeout`
- Backing off from, or hiding, a host that stays down
- Remote hosts pushing their sessions to the workstation instead of being
  polled
- How the pins file is written or read

**For the Maintainer:**
- A host not yet answered is listed with no sessions rather than marked
  down, so the sidebar does not flash every host down for a second on
  start; say if it should show as down until it answers instead
- The cursor's `since` is the `jumped` read before the oldest of this host's
  read and the kept answer of the host whose relay the frame shows, not of
  every host's answer, so a host that does not answer cannot hold the cursor
  back after a jump; say if every part should count instead
- A host that hangs, rather than refusing, is marked down up to
  `GATHER_EVERY` plus `ConnectTimeout` (about 4 s) after it stops answering,
  where the criterion says within one poll timeout (3 s); say if it should be
  tightened
- Checks that failed before this slice too: on the Mac, with and
  without this slice, `close-pane.sh` fails 8, `keys.sh` 1, `push.sh` 50,
  `respawn.sh` 11, `wait-daemon.sh` 2, `workstations.sh` 11 and `picker.sh`
  22 to 31 (varying run to run); the rest, `e2e.sh` included, pass. Method:
  each of `attach`, `clipboard`, `close-entry`, `close-pane`,
  `compare-sessions`, `e2e`, `install`, `interrupted-turn`, `keys`, `picker`,
  `push`, `respawn`, `stopped-subagents`, `wait-daemon` and `workstations`
  run as `./<name>.sh` from `crustasium-loop/checks/` of this branch's
  worktree and of the main checkout before this slice, once each, counting
  the lines that begin `FAIL`; `picker.sh` was run more than once on each tree
