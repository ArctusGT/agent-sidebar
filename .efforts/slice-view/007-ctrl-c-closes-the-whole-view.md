## Ctrl-C closes the whole view

**Category:** bug
**Summary:** Ctrl-C in any pane of the slice view closes the whole view, and its float, rather than that pane alone
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
The kit's `slice-view` runs in a tmux of its own: a chart pane on the
left, which redraws the flow chart in a loop, and fzf beside it. Each
pane takes Ctrl-C on its own.

Measured by sending C-c to each pane of a view in a throwaway tmux:
- in fzf, the whole view closes, as esc does
- in the chart pane, only that pane closes: fzf widens to the whole
  width and the view stays open, with no chart, until fzf is quit

The Maintainer met the second in the Mac's frame.

**Desired behavior:**
- Ctrl-C in any pane of the view closes the whole view, as Ctrl-C and
  esc in fzf do now, and so the float it was opened in
- No pane of the view closes while the others stay
- Quitting leaves no server or socket behind, as now

**Key interfaces:**
- `slice-view --chart-pane ROOT`, the chart's redraw loop
- The view's own tmux server (`-L slice-view-PID`), which it starts and
  kills
- `tests/slice-view` in the kit, or a check driving the view in a
  throwaway tmux, as `send-keys C-c` to a pane can

**Acceptance criteria:**
- [x] C-c sent to the chart pane of a view in a throwaway tmux closes
      the whole view, and leaves no `slice-view-*` server or socket
- [x] C-c sent to fzf still closes the whole view, with nothing left
- [x] In the Mac's frame, Ctrl-C in the chart pane closes the float

**Out of scope:**
- Which pane has focus, and whether the chart pane can take it
- Keys other than Ctrl-C and esc
- The view's look
