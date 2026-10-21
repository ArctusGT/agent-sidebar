## Close the focused pane

**Category:** enhancement
**Summary:** `M-w` in the frame closes the pane that has focus, as Super+W closes a window on Omarchy: a float of the frame if one has focus, otherwise the right pane's active pane in the usual tmux
**Status:** ready-for-agent
**blocked-by:** [standalone/005-keybindings-from-a-user-file]

**Current behavior:**
The frame binds no key to close a pane. A float closes by its border's
close control or `kill-pane`, and a pane of the usual tmux by its own
bindings through the right pane. `M-w` reaches the right pane, where
zsh and readline take it as copy-region.

**Desired behavior:**
- `M-w` in the frame closes the pane with focus, without asking
- With a frame float focused (the mirror float, the picker), the float
  closes and whatever it mirrors or runs in the right pane carries on
- With the right pane focused, the active pane of the usual tmux session
  on show closes, as `kill-pane` there would, local or through an
  `ssh-tmux` relay to its host's tmux
- With the sidebar focused, nothing closes; the sidebar and the frame's
  right pane are never closed by it, so the frame never ends by `M-w`
- `M-w` is an action in standalone/005's keybindings file, defaulting to
  `M-w`, so an installation can move it and hand `M-w` back to the shell

**Key interfaces:**
- The frame's binding for the action, and the action's name in the
  keybindings file
- How the frame reaches the usual tmux's active pane for the client in
  the right pane, including a relayed remote session

**Acceptance criteria:**
- [ ] With the mirror float focused, `M-w` closes it and the mirrored pane
      keeps running
- [ ] With the right pane focused on a window of two panes, `M-w` closes
      the usual tmux's active pane and the other remains
- [ ] The same on a session relayed from remote-1 closes the pane on
      remote-1's tmux
- [ ] With the sidebar focused, `M-w` closes nothing, and closing the last
      pane of a usual-tmux window leaves the frame open
- [ ] A keybindings file moving the action leaves `M-w` unbound in the
      frame, so the right pane's shell receives it

**Out of scope:**
- Closing windows or sessions
- A confirmation prompt
- The main tmux's own close bindings, which stay in dotfiles
