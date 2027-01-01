## M-Shift-f opens a mirror float

**Category:** enhancement
**Summary:** a frame key opens a float that mirrors the pane the right pane has active, replacing Option+drag onto a float as the way to make a mirror
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
A mirror float is made by Option+dragging a pane of the usual tmux and
releasing it over a float the frame already has open: `tmux-mirror drop`
respawns that float to show the drag's start pane, in the usual tmux or on
an `ssh-tmux` window's host. There has to be a float open to drop onto, and
the gesture ends whatever it was running.

**Desired behavior:**
- A frame action, `mirror`, opens a new float in the frame that mirrors the
  active pane of the window the right pane shows: in the usual tmux, or on
  the host where that window is an `ssh-tmux` relay, the host's pane that
  this workstation's relay client shows.
- It is bound to `M-Shift-f` by default, under each name a terminal may give
  it, as the pin keys are, and the keybindings file can rebind it like the
  frame's other actions.
- The float behaves as a mirror float does now: read-only, scrolled by the
  wheel, closed by `close-pane`, the mirrored pane carrying on.
- Pressed from the sidebar or from a frame float, it mirrors the same pane:
  the right pane's active one.

**Key interfaces:**
- The frame's actions that `crustasium keys frame` binds from the
  keybindings file, which gain `mirror`
- `tmux-mirror`, whose `show` and `wheel` stay as they are, gaining a way to
  open the float from a key rather than from a drop

**Acceptance criteria:**
- [x] `crustasium keys frame` binds `mirror` to `M-Shift-f`'s names by
      default, and to the key the keybindings file gives it (validated by:
      test)
- [x] With a frame and a usual tmux on throwaway servers, the action opens
      one float whose `@mirror` names the right pane's active pane
      (validated by: test)
- [x] From an `ssh-tmux` window, the float's `@mirror` names the host's pane
      and the host (validated by: test)
- [x] On linux-ws, `M-Shift-f` opens a mirror of a local pane and of a pane
      on remote-1 through its relay, the wheel scrolls it and `M-w` closes
      it (validated by: maintainer)

**Out of scope:**
- Removing the Option+drag drop: panes/004
- Choosing which pane to mirror other than the active one

**For the Maintainer:**
- `tmux-mirror open` finds the right pane's client by `list-clients` filtered
  by name, `drop` by `display -p -c`, which can read another client's window.
  Left for panes/004 to settle.
