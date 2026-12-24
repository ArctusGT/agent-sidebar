## Stale sessions move to the picker

**Category:** enhancement
**Summary:** A session idle for a day or more leaves the sidebar and is listed in a top section of the M-Space picker, so the sidebar reads as a taskbar of the agents in recent use
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
The sidebar lists every live session on every host it reaches, each with
its clawd, whether it went idle a minute or days ago. Sessions left idle
for days take most of the sidebar's height, and the ones in recent use are
found by reading the `idle 212h` ages. The M-Space picker lists the same
sessions, read from the sidebar's rows, among the repos it can start in.

**Desired behavior:**
- A session idle for less than the cutoff shows in the sidebar exactly as
  it does today, its clawd asleep after `SLEEP_AFTER` as before
- A session idle for the cutoff or longer, with no subagents or shells
  running, is not shown in the sidebar
- The picker lists those sessions first, above every other item, in a
  section of their own, each with its host and its idle age, oldest first
- Choosing one there shows it, as choosing a session in the picker does
  today; a session shown is not thereby made fresh, its age is still its
  idle age
- The cutoff is 24 hours, one value set in one place
- A session that leaves idle (a prompt, a wait, a subagent or shell
  starting) returns to the sidebar at the next gather
- A host's heading stays in the sidebar while it has any live session,
  shown or not

**Key interfaces:**
- The idle age the sidebar already shows, counted from a session's
  `since`: the cutoff is read against it, as `SLEEP_AFTER` is
- The picker builds its session items from the sidebar's rows
  (`claude-sidebar-loop rows`), so a session hidden from the sidebar has
  to still reach the picker, marked as stale
- The `unseen` dot, which a stale session carries into the picker as it
  carries it in the sidebar

**Acceptance criteria:**
- [x] A check with stub sessions idle 1 minute, 23 hours and 25 hours
      shows the first two in the sidebar and not the third
- [x] The same check's picker lists the 25-hour session first, in its own
      section, with its host and age
- [x] A stub session idle 25 hours with a subagent or a shell running stays
      in the sidebar
- [x] A stub session's state moving from idle to working returns it to the
      sidebar at the next gather
- [x] Changing the one cutoff value moves the line between sidebar and
      picker
- [x] **Maintainer:** On the Mac, sessions on the Mac, linux-ws and remote-1
      idle past a day are gone from the sidebar and listed at the top of
      M-Space, and choosing one shows it

**Out of scope:**
- Closing or cleaning up a stale session: taskbar/002
- A cutoff that depends on git state, or one set per host
- A count of hidden sessions in the sidebar
- A session whose `since` stops moving while it is in use, which this
  slice files as stale: multi-host-agents/047

## Comments

Stale sessions are serialised a second time: a tab-separated list in
`frames::stale`, parsed by perl in `picker_rows` and again by `read` in
`picker_items`, with a side file `CACHE/stale`, because the picker's only
session source is the rows' text. A framing that removes the duplicate is for
the loop to write one set of session records carrying a stale flag, from which
both the sidebar's rows and the picker's items are rendered. Left for the
Maintainer to weigh; this slice keeps the side file.

---
