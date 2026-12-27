## Update lists the hosts

**Category:** enhancement
**Summary:** The picker lists the hosts to choose from while the query reads `:update`, as it lists aliases for `:connect`
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
While the query reads `:connect`, the picker's items become the aliases it
can add, narrowed by the text after it, and Enter takes the chosen one.
While it reads `:update`, the sessions and repos stay on screen. The host
names are offered only through Tab, and Enter ignores the chosen item.

**Desired behavior:**
- While the query reads `:update`, the items are an entry for every marked
  host, first and so chosen by default, then one per host in the hosts file.
- Text after `:update` narrows the hosts as it narrows `:connect`'s aliases,
  and drops the entry for every marked host.
- Enter on a host updates it. Enter on the first entry does what a bare
  `:update` does today, so `:update` and Enter still updates every marked
  host.
- Text that matches no host updates nothing, and tmux's message line says so.
- Going back past `:update`, or changing it to `:connect`, brings back the
  items that query shows.

**Key interfaces:**
- `picker_change` and `picker_list`: which items a query shows
- `picker_update`: takes the chosen item, as `picker_connect` does

**Acceptance criteria:**
- [x] With the query `:update `, the picker shows the entry for every marked
      host first, then each host in the hosts file, and no session or repo
      (validated by: test)
- [x] `:update` and part of a host's name, then Enter, updates the chosen
      host alone (validated by: test)
- [x] `:update` and Enter, with nothing else typed or moved, runs the bare
      `:update` (validated by: test)
- [x] Clearing the query brings the sessions and repos back, and changing it
      to `:connect` shows the aliases (validated by: test)

**Out of scope:**
- What an update does once started
- Showing each host's marks in the list
