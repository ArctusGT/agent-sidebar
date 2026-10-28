## Style the picker

**Category:** enhancement
**Summary:** The `M-Space` picker shows each item's host and kind at a glance, in the sidebar's host colours, with a mark or small sprite per kind, so a session, a repo and an unreachable host read apart without reading the words
**Status:** ready-for-human
**blocked-by:**

**Current behavior:**
Every picker item is plain text, `HEADING  session  NAME  ~/repo` or
`HEADING  repo  ~/repo`, in one colour; only an unreachable host is grey.
Hosts, sessions and repos are told apart by reading the first two words.
The sidebar already colours each host's heading by its place in the hosts
file and draws each session's clawd.

**Desired behavior:**
- Each item's heading is in its host's colour, as the sidebar colours it
- A session and a repo are marked apart at a glance by a one-cell Nerd Font
  icon before the item, as the prototype's variant B draws them: 󰚩
  (U+F06A9) a session, green working, plain idle; 󰀦 (U+F0026) a waiting
  session, yellow;  (U+E725) a repo, plain with a session, dim
  without; 󰅖 (U+F0156) an unreachable host, dim
- A session waiting on the Maintainer stands out, as it does in the sidebar
- A repo with a running session is marked apart from one without
- Fuzzy matching, typed paths and `HEADING:PATH` work on the words as now,
  not on the marks or colours

**Key interfaces:**
- `picker_items`' shown field, which fzf reads with `--ansi`
- The sidebar's host colours (`frames.rs`), shared rather than copied

**Acceptance criteria:**
- [x] Each item's heading is drawn in its host's sidebar colour
- [x] Sessions and repos carry different marks
- [x] A session waiting on the Maintainer is marked as the sidebar marks it
- [x] A repo with a running session is marked apart from one without
- [x] Typing a host's name, a repo path or `HEADING:PATH` matches as before
- [ ] **Maintainer:** On the Mac, sessions, repos and hosts read apart
      without reading the words

**Out of scope:**
- The sidebar's own look
- New picker commands

**Context:**
- Branch `prototype/picker-marks`, `bin/PROTOTYPE-picker-marks`: the four
  variants the Maintainer chose from (shapes, Nerd Font icons, a
  host-coloured gutter, letters); Nerd Font icons won, a one-cell mark rather
  than a scaled clawd
- The icons go into `bin/claude-sidebar` as literal UTF-8, not `$'\U…'`,
  which the Mac's bash 3.2 does not read
