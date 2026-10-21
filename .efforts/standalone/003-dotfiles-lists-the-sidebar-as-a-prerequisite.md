## Dotfiles lists the sidebar as a prerequisite

**Category:** enhancement
**Summary:** dotfiles stops holding the sidebar's programs and lists agent-sidebar as a prerequisite, cloned on its own and installed by role, while keeping the configuration that wires it in; the sidebar on the Mac and remote-1 behaves as it did
**Status:** ready-for-closure
**blocked-by:** [standalone/001-extract-with-history], [standalone/002-install-by-host-role]

**Current behavior:**
dotfiles holds the sidebar's scripts in its `bin` package, the frame's
config in its `tmux` package, the loop's crate, and the sidebar's Readme
sections. Its configuration wires them in: the sidebar's lines in the Oh
my tmux! local config, and the hooks and status line in the user-level
Claude settings. The Mac and remote-1 get both by stowing dotfiles.

**Desired behavior:**
- dotfiles no longer holds the sidebar's programs, the frame's config, the
  crate or its Readme sections
- dotfiles' Readme lists agent-sidebar beside its other prerequisites: clone
  it on its own, run its installer with the host's role, and read its
  README for the rest. dotfiles' agent instructions no longer describe the
  crate
- dotfiles keeps the configuration, as it does for tmux and Claude Code:
  the sidebar's tmux bindings and hooks, and the Claude hooks and status
  line, call the installed programs at the paths they use today
- On the Mac and on remote-1, after the switch, the sidebar behaves as before
- Switching a host leaves no symlink pointing at a dotfiles file that is
  gone

**Key interfaces:**
- The stow packages that lose files: `bin` and `tmux`
- The installed paths the configuration calls the programs by
- The switch-over steps per host: unstow before the pull, then restow,
  clone agent-sidebar and install

**Acceptance criteria:**
- [x] The Maintainer creates agent-sidebar's remote, and dotfiles' Readme
      names it
- [x] dotfiles' tree holds none of the moved files; what `git grep
      claude-sidebar` finds there is configuration calling an installed
      program, or the Readme's prerequisite entry
- [x] On the Mac, its dotfiles clone switched over and restowed, and a
      fresh clone of agent-sidebar installed as `workstation`, give the
      Maintainer a working frame
- [x] On remote-1, installed as `host`, the Mac's sidebar lists remote-1's
      sessions as before
- [x] On both hosts `find -L ~/.local/bin ~ -maxdepth 1 -type l` lists
      nothing

**Out of scope:**
- Changing the configuration itself, including moving the Mac's setup to
  Omarchy's conventions, which is dotfiles' work
- dotfiles' other packages

## Comments

Left for the Maintainer after review:

- The Mac criterion was reworded as it was ticked (ce9e4f5): the Mac
  switched its dotfiles clone over rather than cloning it fresh. Staging
  this slice accepts that wording
- The Mac runs agent-sidebar's `worktree-036-sidebar-mouse` (main merged
  in as ef011d8) to keep its mouse fix, so its frame depends on that
  branch until multi-host-agents/036 is merged to main
- remote-1 clones agent-sidebar with a read-only fine-grained token stored
  for the repo's URL only. Once the repo is public, remove the
  `credential.https://github.com/ArctusGT/agent-sidebar.git` section from
  `ops`'s git config and its line in `~/.git-credentials`, and revoke
  the token
- The switch-over steps left dotfiles' Readme in 50fcf8a; a host still
  holding stowed sidebar programs finds them in 83c5eaa
- dotfiles' `omarchy/001` still asks whether `.tmux-frame.conf` belongs to
  dotfiles or agent-sidebar; agent-sidebar now installs it, and that slice
  is the one `git grep claude-sidebar` hit outside configuration
- The EL10 tmux trap and the one-sesh-entry-per-host trap are written in
  both READMEs; one owner would stop them drifting
- `tmux-sidebar` holds the sidebar's own hooks beside the Maintainer's key
  choices, which an Omarchy host on its own tmux config will need too
  (004, 005); `ssh-tmux` now arrives only with the `workstation` role (006)
