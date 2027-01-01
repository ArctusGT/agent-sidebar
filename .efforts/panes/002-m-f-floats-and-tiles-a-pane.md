## M-f floats and tiles a pane

**Category:** enhancement
**Summary:** `M-f` in the usual tmux turns the active split into a float, closing its split, and turns a float back into a split, keeping the program running
**Status:** ready-for-closure
**blocked-by:** [panes/001-the-usual-tmux-lines-move-into-crustasium]

**Current behavior:**
tmux 3.8 floats a pane within its window with `break-pane -W`, the split
closing and its neighbours taking the space, and tiles a float back with
`join-pane`, which opens a new split for it. The process in the pane
survives both. The usual tmux offers them only as `Float` and `Tile` in the
Option+right-click menu. No key does either.

**Desired behavior:**
- `M-f` on a split floats it: the split is removed and the pane becomes a
  float of the same window.
- `M-f` on a float tiles it: a new split opens in its window and the pane
  moves into it.
- The program in the pane keeps running through both.
- In an `ssh-tmux` window the key goes to the remote tmux, which does the
  same to its own pane, as the window keys already pass through.
- In the frame, the key reaches the usual tmux only from the right pane. A
  frame float is on another tmux server, so it can never be tiled into the
  usual tmux, and `M-f` does nothing to it.
- `M-f` on the only pane of a window floats it, as `break-pane -W` allows, or
  does nothing, whichever tmux does. It is not guarded.

**Key interfaces:**
- The usual tmux's root key table, through the file panes/001 ships
- `pane_floating_flag`, which picks between the two

**Acceptance criteria:**
- [x] On a throwaway tmux server loading the file, `M-f` on one of two
      splits leaves one split at full width and the pane floating with the
      same pid (validated by: test)
- [x] `M-f` on that float again leaves two splits, the pane keeping its pid
      (validated by: test)
- [x] With `@ssh_tmux` set on the window, `M-f` is sent on to the pane
      rather than acted on (validated by: test)
- [x] In the frame on linux-ws and on the Mac workstation, `M-f` floats and
      tiles a split of the right pane, and does the same through an
      `ssh-tmux` relay to remote-1 (validated by: maintainer)

**Out of scope:**
- Where a tiled float lands: tmux's `join-pane` default is kept
- Floats of the frame's own server (the picker, the progress overlay,
  mirror floats)
- Mouse gestures: panes/004
