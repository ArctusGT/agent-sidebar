## Option Ctrl drag moves panes between floats and tiles

**Category:** enhancement
**Summary:** Option+Ctrl+drag in the usual tmux moves a pane between floats and splits, and Option+drag is left to tmux, which moves a float
**Status:** ready-for-closure
**blocked-by:** [panes/001-the-usual-tmux-lines-move-into-crustasium, panes/003-m-shift-f-opens-a-mirror-float]

**Current behavior:**
The usual tmux binds Option+drag from a pane to its own gesture: released
over another pane, a split swaps with it or a float tiles beside it, the
drag's start kept in the window's `@drag_src`. That replaces tmux 3.8's
default for the gesture, `move-pane -M`, for floats too, so an Option+drag
from inside a float no longer moves it. tmux still binds Option+drag on a
border (`M-MouseDrag1Border`) to `move-pane -M`, and once the pointer
crosses the float's border mid-drag, that binding fires and tmux's own move
takes over the rest of the drag. A float dragged towards a split has to
cross its own border, so it is moved rather than tiled.

**Desired behavior:**
- Option+drag is tmux's default again: from inside a float or on its
  border, it moves the float around the window. Over the frame's right
  pane it reaches the usual tmux, which moves its float there.
- Option+Ctrl+drag is the gesture that moves panes between floats and
  splits:
  - A float dragged and released over a split is tiled there: a new split
    opens beside that pane and the float moves into it.
  - A split dragged and released over another split swaps the two.
  - A split dragged and released over a float changes nothing.
  - Crossing a border mid-drag changes nothing: the gesture still ends where
    it is released.
- Released over the sidebar, a frame float or a frame border, an
  Option+Ctrl+drag makes no mirror and changes nothing, and the usual tmux
  is left with no drag pending, so the next click is a click. The same
  holds for an Option+drag.
- In an `ssh-tmux` window both gestures go to the remote tmux, which does
  the same with its own panes.
- The program in a moved pane keeps running.

**Key interfaces:**
- The usual tmux's `C-M-MouseDrag1Pane` and `C-M-MouseDragEnd1Pane`,
  through the file panes/001 ships, and `@drag_src`; its
  `M-MouseDragEnd1Pane` goes back to tmux's default, unbound, and its
  `M-MouseDrag1Pane` is bound to the default, `move-pane -M`, but for an
  `ssh-tmux` window, where it sends the drag on: the default does not forward
  it there, and a running server keeps the old binding when the file is
  sourced again
- The frame's `C-M-MouseDrag1Pane`, `C-M-MouseDragEnd1Pane` and
  `C-M-MouseDragEnd1Border`, which pass the gesture on over the right pane
  (`@frame_main`) and end the usual tmux's drag elsewhere, as its
  `M-MouseDrag*` and `C-MouseDragEnd*` bindings do, through
  `tmux-mirror end-drag`

**Acceptance criteria:**
- [x] On a throwaway server, the drag-end binding with `@drag_src` naming a
      float and the pointer over a split leaves the float tiled beside that
      split, same pid (validated by: test)
- [x] With `@drag_src` naming a split and the pointer over another split, the
      two swap (validated by: test)
- [x] With `@drag_src` naming a split and the pointer over a float, both
      panes keep their place and `@drag_src` is cleared (validated by: test)
- [x] With a frame and a usual tmux on throwaway servers, an Option+Ctrl+drag
      from inside a float over the right pane, crossing the float's border,
      released over a split, tiles the float there (validated by: test)
- [x] An Option+drag from inside a float over the right pane moves the float
      and leaves every split in place (validated by: test)
- [x] An Option+Ctrl+drag released over a frame float or the sidebar leaves
      that float running what it ran, sets no `@mirror`, clears the usual
      tmux's `@drag_src`, and the next click is a click (validated by: test)
- [x] On linux-ws and the Mac workstation, Option+drag moves a float, and
      Option+Ctrl+drag tiles a float onto a split, locally and through a
      relay to remote-1; a release over the sidebar leaves the next click
      working (validated by: maintainer)

**Out of scope:**
- Moving a frame float by Option+drag
- Any move between the frame's server and the usual tmux
- Whether the terminal passes Option+Ctrl+drag through: the Maintainer's
  check settles it on each workstation

**For the Maintainer** (noted in review, beyond this slice):
- A release on one of the usual tmux's own split borders leaves `@drag_src`
  set, as no `C-M-MouseDragEnd1Border` is bound there. The next drag from a
  pane overwrites it; one from a border released on a pane would use it.
- The drag's source is two window options, `@drag_src` and `@drag_src_float`,
  always set, cleared and read together (`tmux/tmux-sidebar.conf`,
  `bin/tmux-mirror`).
