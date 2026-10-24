## The frame opens the slice view

**Category:** enhancement
**Summary:** A key in the frame opens the kit's `slice-view` in a float, on the project of the pane on show in the frame's right pane, as the picker's `M-Space` opens a float
**Status:** ready-for-closure
**blocked-by:** [slice-view/001-a-view-of-slices-edges-and-worktrees]

**Current behavior:**
The slice view is opened by typing its command in a tmux popup by hand,
as the prototype was:
`tmux display-popup -E -w 90% -h 85% -d <project> "slice-view"`.

**Desired behavior:**
- A key in the frame opens `slice-view` in a float, on the project of the
  pane on show in the frame's right pane (the usual tmux's pane, whose cwd
  the frame cannot see), whether the sidebar or the right pane has focus
- Leaving the view closes the float and returns focus to the pane
- A pane outside any project with `.efforts` opens the float on the
  view's own message saying so, and closes on a key
- A pane showing an ssh-tmux relay to another host opens the float on a
  message saying the view reads only this host, and closes on a key,
  rather than on the projects of the directory the relay was opened in
- The key is rebindable from the user's keybindings file, as the frame's
  other keys are, and its default collides with nothing the frame, tmux
  or Omarchy's configuration binds

**Key interfaces:**
- The frame's key table and the user keybindings file it reads
- `slice-view [PROJECT]`, from `slice-view/001`

**Acceptance criteria:**
- [x] The key opens the view in a float on the shown pane's project, on
      the Mac workstation and on linux-ws
- [x] Quitting the view closes the float and the pane keeps focus
- [x] A pane outside a project with `.efforts` shows the view's message
- [x] A pane showing an ssh-tmux relay shows that the view reads only this
      host, on the Mac's frame with a relay to linux-ws
- [x] The key is rebindable, and its default collides with no binding of
      the frame, tmux or Omarchy's configuration, by a listing of their
      key tables

**Out of scope:**
- Opening it on a remote host's projects; the view reads the host it runs
  on. The Maintainer wants it working through the ssh-tmux relay in the
  end, by a later slice; this one only refuses there
- Anything the view itself shows or does: `slice-view/001`
