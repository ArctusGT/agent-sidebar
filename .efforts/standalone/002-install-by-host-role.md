## Install by host role

**Category:** enhancement
**Summary:** One installer puts the sidebar in place for a host's role, `host` for a remote that only needs to be listed and `workstation` for one that runs the frame, so the sidebar is a prerequisite installed from its own clone, as tmux and Claude Code are, and dotfiles holds only the configuration that wires it in
**Status:** ready-for-human
**blocked-by:** [standalone/001-extract-with-history]

**Current behavior:**
Stow links the scripts into `~/.local/bin` and the frame's config into
`$HOME` from dotfiles, and the loop is built with `cargo install --root
~/.local`. A remote such as remote-1 stows dotfiles to get the four scripts
its sessions need to be listed, along with every other config in the repo.
Missing prerequisites show up as failures at run time; on the Omarchy
workstation `cargo` was missing, measured with `command -v`.

**Desired behavior:**
- One installer, given a role:
  - `host` installs what a remote needs for a workstation's sidebar to list
    its sessions: `claude-sessions`, `claude-session-state`,
    `claude-statusline` and `claude-tmux-status`; and to open its background
    sessions, which the workstation does by running `claude-sidebar attach`
    there: `claude-sidebar` and the loop built and installed from this
    checkout
  - `workstation` installs everything: those four, the frame, the sidebar,
    the mirror, `ssh-tmux`, the frame's config, and the loop built and
    installed from this checkout
- Things land at the paths the scripts already use, as symlinks into this
  checkout, so a pull updates the scripts; the loop is rebuilt by
  running the installer again
- A second run changes nothing and says so
- A target that is a real file, or a symlink pointing anywhere but this
  checkout, is named and left alone, and the installer exits non-zero
  having changed nothing
- A missing prerequisite for the role is named before anything is linked
- Runs on macOS and on Linux

**Key interfaces:**
- The installer's command line: one role argument, `--help`
- The installed paths the scripts call each other by, and the path the
  frame reads its config from
- The prerequisites `install.sh --help` lists for each role: `jq`, bash 5, tmux
  and `cargo` 1.92 or later for both roles; `fzf` 0.74 or later, `curl` and
  `perl` for the workstation

**Acceptance criteria:**
- [x] With `HOME` set to a scratch directory, `host` links exactly the four
      hook-side scripts and `claude-sidebar` and installs the loop, and
      `workstation` links all eight and the frame's config and installs the
      loop under that `HOME`
- [x] A second run of either reports no change and changes nothing
- [x] A real file at one target is named, the exit status is non-zero, and
      no other target was created
- [x] With `PATH` lacking `jq`, the installer names `jq` and links nothing
- [ ] On the Omarchy workstation, after `workstation`,
      `claude-sidebar-loop --help` runs and `tmux-frame` opens the frame

**Out of scope:**
- The Claude hooks, the status line setting and the main tmux's bindings:
  configuration, which stays in dotfiles. The frame's own config is the
  sidebar's and is installed
- Uninstalling
- Installing prerequisites through a package manager

## Comments

Waiting on the Maintainer: criterion 5's frame. `./install.sh workstation`
ran on the Omarchy workstation and a second run prints `nothing to
change`; `claude-sidebar-loop --help` runs, and `~/.tmux-frame.conf` loads
in a throwaway server. `tmux-frame` opening the frame needs a terminal.

Left for the Maintainer after review:

- The loop goes in through `cargo build` and a copy, not `cargo install`,
  which rewrites the binary and its records on every run. A host set up
  the old way keeps cargo's records claiming the loop, and a later
  `cargo uninstall --root ~/.local` there would delete it
- Not yet run on macOS. Read for portability only: nothing past bash 3.2
  and nothing GNU- or BSD-only
- The Mac and remote-1 hold stow links into dotfiles at these targets, so
  `install.sh` refuses there until they are unstowed (003)
- A link into this checkout by a relative path, or through a symlinked
  directory such as macOS `/tmp`, is refused as a link elsewhere; it
  fails safe
- `bash 5` is a host prerequisite because `claude-sidebar` uses
  `EPOCHREALTIME`; the four hook-side scripts alone run on bash 3.2
