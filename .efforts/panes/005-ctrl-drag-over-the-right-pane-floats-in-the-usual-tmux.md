## Ctrl drag over the right pane floats in the usual tmux

**Category:** bug
**Summary:** a Ctrl+drag over the frame's right pane opens the float in the usual tmux, beside the splits it can tile into, instead of in the frame
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
tmux 3.8 binds Ctrl+drag to `new-pane -M` by default, which draws a new
float where the drag goes. The frame sees the mouse first and binds nothing
of its own for it, so a Ctrl+drag over the right pane opens the float in the
frame, drawn over the usual tmux's window. That float is a frame float: it
cannot be tiled into the usual tmux's splits, and an Option+drag from it onto
a split does nothing, since a pane cannot move between the two servers. The
Maintainer makes floats this way, so every float made over the right pane is
one that can never join the splits.

**Desired behavior:**
- A Ctrl+drag over the right pane reaches the usual tmux, whose own
  `new-pane -M` opens the float there, in the window the right pane shows.
  An Option+drag from it onto a split then tiles it, as for any usual float.
- In an `ssh-tmux` window the usual tmux passes the gesture on to the remote
  tmux, as it does Option+drag, so the float opens on the host beside that
  host's splits.
- A Ctrl+drag over the sidebar, a frame float or empty frame space behaves
  as now: it opens a frame float.

**Key interfaces:**
- The frame's root bindings for `C-MouseDrag1Pane`, which gain a case for
  the right pane (`@frame_main`)
- The frame's `C-MouseDragEnd1Pane`, which forwards on `@frame_main` and else
  runs `tmux-mirror end-drag`, and its `C-MouseDragEnd1Border`, which runs it
- The usual tmux's `C-MouseDrag1Pane`, through the file the host side ships,
  which forwards in an `ssh-tmux` window

**Acceptance criteria:**
- [x] With a frame and a usual tmux on throwaway servers, a Ctrl+drag over
      the right pane leaves one new float in the usual tmux's window and no
      new pane in the frame (validated by: test)
- [x] A Ctrl+drag over the sidebar still opens one frame float and no pane in
      the usual tmux (validated by: test)
- [x] In an `ssh-tmux` window, the usual tmux sends the Ctrl+drag on to the
      pane rather than opening a float itself (validated by: test)
- [x] On linux-ws and the Mac workstation, a float drawn with Ctrl+drag over
      the right pane tiles into a split with Option+drag, locally and in a
      window on remote-1 (validated by: maintainer)

**Out of scope:**
- The `M-f` float/tile key: panes/002
- Moving frame floats that already exist into the usual tmux
- Changing what Ctrl+drag does inside the usual tmux itself

**For the Maintainer:** the Option+drag bindings (panes/004) have no
`M-MouseDragEnd1Border`, so an Option+drag released on a frame border may
swallow the next click, as a Ctrl+drag did before its Border binding. Not
tested with Option, and not changed here.
