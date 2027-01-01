## Option drag moves panes between floats and tiles

**Category:** enhancement
**Summary:** Option+drag in the usual tmux moves a pane between floats and splits, and no longer makes a mirror float in the frame
**Status:** ready-for-human
**blocked-by:** [panes/001-the-usual-tmux-lines-move-into-crustasium, panes/003-m-shift-f-opens-a-mirror-float]

**Current behavior:**
In the usual tmux, Option+drag from one pane released over another swaps the
two, the drag's start kept in the window's `@drag_src`. Released over a
frame pane other than the right pane, the frame runs `tmux-mirror drop`,
which ends the usual tmux's drag and, over a frame float, turns that float
into a mirror of the drag's start pane.

**Desired behavior:**
- A float dragged and released over a split is tiled there: a new split
  opens beside that pane and the float moves into it.
- A split dragged and released over another split swaps the two, as now.
- A split dragged and released over a float changes nothing.
- Released over the sidebar or a frame float, a drag makes no mirror and
  changes nothing, and the usual tmux is left with no drag pending, so the
  next click is a click.
- In an `ssh-tmux` window the gesture goes to the remote tmux, which does
  the same with its own panes.
- The program in a moved pane keeps running.

**Key interfaces:**
- The usual tmux's `M-MouseDrag1Pane` and `M-MouseDragEnd1Pane`, through the
  file panes/001 ships, and `@drag_src`
- The frame's `M-MouseDragEnd1Pane`, and `tmux-mirror drop`, whose mirror
  half goes; the half that ends the usual tmux's drag stays wherever it is
  still needed

**Acceptance criteria:**
- [x] On a throwaway server, the drag-end binding with `@drag_src` naming a
      float and the pointer over a split leaves the float tiled beside that
      split, same pid (validated by: test)
- [x] With `@drag_src` naming a split and the pointer over another split, the
      two swap, as now (validated by: test)
- [x] With `@drag_src` naming a split and the pointer over a float, both
      panes keep their place and `@drag_src` is cleared (validated by: test)
- [x] A drag released over a frame float leaves that float running what it
      ran, sets no `@mirror`, and clears the usual tmux's `@drag_src`
      (validated by: test)
- [ ] On linux-ws and the Mac workstation, dragging a float onto a split
      tiles it, locally and through a relay to remote-1, and a release over
      the sidebar leaves the next click working (validated by: maintainer)

**Out of scope:**
- Moving a float around the window by its border, which tmux's own
  `M-MouseDrag1Border` does
- Any move between the frame's server and the usual tmux
