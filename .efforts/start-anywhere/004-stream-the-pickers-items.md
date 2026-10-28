## Stream the picker's items

**Category:** enhancement
**Summary:** The `M-Space` picker opens at once with every host's sessions, adds each host's repos as that host answers, shows fzf's spinner until the last has, and greys out a host that fails as unreachable
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
`picker_items` gathers every host's repos in parallel and waits for all of
them before fzf starts, so the float stays blank for as long as the slowest
host's ssh and `find` take, up to ssh's ConnectTimeout for one that does not
answer. The sessions, which come from the sidebar's cached rows, wait with
them.

**Desired behavior:**
- The picker's fzf starts at once, listing every host's sessions from the
  sidebar's rows, as today's first items
- Each host's repos are added to the list as that host's scan returns,
  without moving the cursor or clearing the query
- fzf's spinner shows while any host's scan is still out, and stops when
  the last has returned or failed
- A host whose scan fails, or that the rows already mark down, shows as one
  greyed `HEADING  unreachable` item, and picking it reports in tmux's
  message line and opens nothing, as today
- Everything else about the picker is unchanged: fuzzy first, `HEADING:PATH`
  and paths from `~` or `/`, `! COMMAND`, Esc

**Key interfaces:**
- `picker_items`, which writes items as they come rather than once all are
  in
- fzf reading a stream: its input stays open until the last host returns,
  which is what drives the spinner

**Acceptance criteria:**
- [x] With a host that hangs past ConnectTimeout, the picker shows the
      local sessions and repos within half a second of `M-Space`
- [x] The hanging host's repos, or its unreachable item, appear once its
      scan returns or times out, with the cursor and query left as they were
- [x] fzf's spinner is on while a scan is out and off once all are in
- [x] A failed host's item is greyed and picking it opens nothing
- [x] picker.sh's existing cases pass
- [x] **Maintainer:** On the Mac, `M-Space` opens with sessions at once and
      remote-1's repos fill in after

**Out of scope:**
- Caching the last scan
- `:` commands in the picker (start-anywhere/005)
