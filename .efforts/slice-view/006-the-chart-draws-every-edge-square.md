## The chart draws every edge square

**Category:** bug
**Summary:** The slice view's flow chart joins every blocker to what it blocks with unbroken square lines, however many columns git's graph spreads a group across
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
The kit's `slice-view` draws its chart with `git log --graph` over a
throwaway store, one commit per slice, turned over and redrawn in box
characters by `right_angles`. A group that stays in two or three
columns draws cleanly: SSCI-WHS's `cnc-router` group does.

A group whose edges cross several columns does not. In SSCI-WHS's
`pcb-milling-ra` group (`pmr:005`, `pmr:006`, `012`, `pmr:007`,
`pmr:001` to `pmr:004`), seen in the Mac's frame:
- edges step down diagonally as a staircase of `┘` and `┐`, rather
  than running straight
- a `─┐` hangs between rows, joined to nothing above or below
- `pmr:007` and the chain `pmr:001` to `pmr:004` sit a column or more
  away from the lines that should reach their `●`

So an edge can no longer be followed from a blocker to what it blocks.

**Desired behavior:**
- Every edge in the chart is an unbroken run of square box characters
  from a blocker's `●` to the `●` of each slice it blocks, as the
  `cnc-router` group draws now
- No box character joins a line that does not run through it
- Each slice's label sits on the row and beside the column of its `●`
- Groups that draw correctly now draw the same

**Key interfaces:**
- `graph`'s output, as `slice-view --chart LAYOUT ROOT` prints it
- `right_angles`, the redraw of git's `| / \ _ - '` into box characters
- `tests/slice-view` in the kit, whose fixture is where a group shaped
  as `pcb-milling-ra` is drawn and checked. Its `blocked-by` edges come
  from SSCI-WHS on the Mac, which the Maintainer supplies on asking:
  `grep -H '^\*\*blocked-by' .efforts/pcb-milling-ra/*.md` there

**Acceptance criteria:**
- [x] `tests/slice-view` holds a group with `pcb-milling-ra`'s edges,
      and its expected chart joins every blocker to what it blocks in
      unbroken square lines, each label beside its `●`
- [x] The test's existing merge is unchanged, and its diamond draws
      020's line to 022 crossing 019's lane rather than joining it
- [x] In the Mac's frame, `M-Space` on SSCI-WHS draws the
      `pcb-milling-ra` group's edges unbroken

**Left for the Maintainer:**
- Groups dense with merges can still draw a false join or a broken
  line. They come from git's rows below a merge, where it reshuffles
  lanes in ways its characters do not pin down
- Routing each edge from the blocked-by list on git's placement of each
  slice, on a track of its own, would close those, and the redraw's
  search, nets, split rows and octopus legs would go: they exist to
  make git's picture read as the edges. It would move lines the merge
  draws now
- The redraw reads each slice's blockers from git's parents (`%p` in
  the log's format), to tell a blocker stacked over what it blocks from
  two slices git stacks in one column with no edge between them
- A group whose chart turned two lines in one cell (`└─┼─┐`, the two
  lines meeting as corners) draws one of them a row earlier; the old
  drawing read right only as both lines went to one slice
- The sidebar's two readers of a session's pane, `claude-sessions`' jq
  and the loop's `sessions.rs`, each write the order recorded, tagged,
  any other; the order could be written once, as a claim (record, tag)
  before a guess (title). And a session has one pane, `tmux_pane`,
  where after /clear several can show it

**Out of scope:**
- The order the chart lists groups and slices in
- The chart's pane, box and legend
- Drawing the chart other than through git's graph, unless git's graph
  is found unable to be redrawn square; that goes to the Maintainer
  before any other way is built
