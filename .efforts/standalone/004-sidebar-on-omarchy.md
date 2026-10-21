## Sidebar on Omarchy

**Category:** enhancement
**Summary:** The sidebar's programs install and run on the Omarchy workstation, so the frame works there once dotfiles supplies an Omarchy-shaped configuration for it
**Status:** ready-for-closure
**blocked-by:** [standalone/002-install-by-host-role]

**Current behavior:**
The sidebar has only run on the Mac and on remote-1. The Omarchy workstation
runs tmux 3.7c, measured with `tmux -V`, on Arch, with Omarchy's stock tmux
config. Hyprland takes Super+arrow and Super+Shift+arrow, so the Mac's
Ghostty mapping of Cmd+arrows cannot carry over; Omarchy's own tmux config
already uses Ctrl+Alt+arrows typed directly, the keys the sidebar's
bindings receive.

**Desired behavior:**
- The `workstation` install succeeds on the Omarchy workstation from a
  fresh clone, prerequisites installed from Arch's repositories
- The shipped checks pass on its tmux, or the lowest tmux they pass on is
  found and stated in the README
- With the configuration dotfiles supplies for this host, the frame opens
  here and the sidebar lists this host's sessions; click, `Enter`,
  `M-1`…`M-9`, `M-s` and Ctrl+Alt+arrows work as on the Mac

**Key interfaces:**
- The installer's prerequisite checks, against Arch's package versions
- The checks' throwaway tmux servers, on this tmux

**Acceptance criteria:**
- [x] `workstation` installs from a fresh clone on the Omarchy workstation
- [x] The end-to-end and respawn checks pass on this workstation's tmux,
      or the README states the lowest tmux they pass on
- [x] With dotfiles' configuration for this host in place, the Maintainer
      opens `tmux-frame`, starts Claude sessions in two repos, sees both,
      reaches each by click and by `M-1`/`M-2`, and moves into the sidebar
      with Ctrl+Alt+Left from a window's leftmost pane

**Out of scope:**
- dotfiles' Omarchy configuration for tmux and Claude Code, which the last
  criterion waits on
- Remote hosts in this workstation's sidebar (006)
- Which keys the frame binds on this host: dotfiles' keybindings file (005)

## Comments

Named by the reviews for the Maintainer, beyond this slice:
- The cursor moves two ways: through `cursor` and fzf's `load` bind after a
  reload, and by a direct `pos` post without one. Writing the target per
  gather beside `rows.N` would leave one way
- `$cache` is spliced into fzf bind strings in single quotes, so a `'` in
  TMPDIR breaks them; the `reload-sync` bind had this before
- e2e.sh passes state through the globals `m` and `fail`
- e2e.sh's portable `mktemp`, `stat` and the `load` bind are unrun on the
  Mac
