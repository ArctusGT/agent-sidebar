## A slot keeps its stale session

**Category:** bug
**Summary:** A numbered slot keeps its session however long it has idled, so a stale session in a pinned repo still shows in its slot, and choosing it in the picker lands on that slot
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
The stale filter (taskbar/001) takes a session idle past `STALE_AFTER` out
of the rows before the slots are filled, so a slot whose repo's only
session is stale reads `no session`. Seen on the Mac with slot 2,
`remote-1:platform-infra`, and slot 5, `linux-ws:CAD`. Two things follow:

- choosing the session in `M-Space` shows it, but the sidebar has no row
  for it, so the cursor stays on the entry shown before
- the slot is a placeholder, so its hotkey (`M-2`) starts a new session in
  the repo rather than showing the one already there

**Desired behavior:**
- A slot's session shows in its slot whatever its idle age, with its age
  as any session's is shown; the stale filter leaves out only sessions in
  repos that hold no slot
- The picker still lists a stale session in a slot at the top, in the
  stale section, as taskbar/001 has it
- Choosing that session in the picker, or pressing its slot's hotkey,
  shows it and lands the sidebar's cursor on its slot
- A slot whose repo has no session at all still reads `no session`, and
  its hotkey still starts one

**Key interfaces:**
- `render` in `claude-sidebar-loop/src/frames.rs`: the slots are filled
  from `in_sidebar`, which already has the stale sessions taken out
- `is_stale` and `stale_list`: what leaves the rows, and what the picker
  lists as stale

**Acceptance criteria:**
- [x] A check with a slot whose repo's only session is a stub idle 25
      hours shows that session in the slot, numbered, not a `no session`
      placeholder (validated by: test)
- [x] The same check's picker still lists that session first, in the
      stale section (validated by: test)
- [x] `pick N` for that slot shows the stale session and starts no new
      one (validated by: test)
- [x] A stub session idle 25 hours in a repo with no slot is still left
      out of the sidebar (validated by: test)
- [x] **Maintainer:** On the Mac, choosing a stale session that sits in a
      slot, on remote-1 and on linux-ws, from `M-Space` shows it and puts
      the sidebar's cursor on its slot (validated by: maintainer)

**Out of scope:**
- The cursor following a stale session that holds no slot: it has no row
  to land on
- Changing the cutoff, or what counts as stale
- Closing or cleaning up a stale session: taskbar/002
