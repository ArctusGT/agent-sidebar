## Keybindings from a user file

**Category:** enhancement
**Summary:** Every key the sidebar and its frame bind comes from a keybindings file in the user's config, which dotfiles provides and which can differ per installation; without one, the shipped defaults are today's keys
**Status:** ready-for-closure
**blocked-by:** [standalone/002-install-by-host-role]

**Current behavior:**
The frame's config binds `M-1`…`M-9` to the sidebar's numbered entries,
`M-s` into and out of the sidebar, and `C-M-arrow` to the sidebar's cursor
inside it; the sidebar's fzf binds `Enter` and a click to jump and `alt-p`
to pin. All are fixed in the sidebar's own files. On an Omarchy host,
Omarchy's tmux binds `M-1`…`M-9` to its windows, which the frame's
bindings take first while the frame runs.

**Desired behavior:**
- The frame's keys and the sidebar's fzf keys are read from one
  keybindings file under the user's config directory, where dotfiles
  stows it; each installation can bind them differently
- With no such file, the sidebar uses shipped defaults equal to today's
  keys. The Maintainer leans to `M-` keys as the sidebar's defaults, as
  less likely to clash with Omarchy, whose Hyprland takes the Super keys
- A key the file leaves out keeps its default, so a file need only name
  what it changes
- A file naming an unknown action, or a key twice, is reported in the
  sidebar's log naming the line, and the rest of the file applies
- The bindings the main tmux holds stay tmux config in dotfiles; this file
  is for the frame and the sidebar

**Key interfaces:**
- The file's shape: one action per line, naming an action and the key it
  takes, readable by eye; the action names cover everything bound today
- Where the file is looked for, and how a running frame picks up a change

**Acceptance criteria:**
- [x] With no file, the frame's `list-keys` and the sidebar's fzf bindings
      are as today
- [x] A file moving the entry jumps from `M-1`…`M-9` to other keys leaves
      `M-1`…`M-9` unbound in the frame, so the right pane's tmux receives
      them, and the new keys jump
- [x] A file with one bad line logs that line and applies its others
- [x] The README lists every action, its default key, and the file's path

**Out of scope:**
- Deciding Omarchy's own choice of keys, which belongs in dotfiles
- The main tmux's sidebar bindings
- Changing what any action does

## Comments

Named by the reviews for the Maintainer:
- The sidebar's fzf defaults stay `alt-p`, `alt-n`, `alt-o`, which are
  Option keys (`M-` in tmux's spelling), so "today's keys" and the lean to
  `M-` keys agree
- An unknown action is logged by the frame's side only, once per apply; a
  sidebar run outside a frame logs none
- The frame's keys are bound by `run-shell -b` as its config loads, so a
  key pressed in that moment reaches the pane, and with no
  `~/.local/bin/claude-sidebar` none are bound
- `key_valid`'s list of fzf events is copied from fzf 0.74.3's man page,
  and an event a later fzf adds would pass as a key
