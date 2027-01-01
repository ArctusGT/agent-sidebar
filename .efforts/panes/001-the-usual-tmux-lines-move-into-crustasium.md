## The usual tmux lines move into crustasium

**Category:** enhancement
**Summary:** the keys, hooks and options the sidebar needs in the usual tmux ship from crustasium, to every host its host side reaches, instead of from the Maintainer's dotfiles
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
The README lists what the usual tmux carries for the sidebar: the `kick` and
`@claude_wait` hooks, the `Cmd+arrow` edge keys, the Option+drag swap that
keeps `@drag_src`, and `detach-on-destroy off`. crustasium ships none of it.
The lines live in the Maintainer's dotfiles, in a stow package of their own
that puts `~/.tmux-sidebar.conf` in place, and each host's tmux config loads
that file with a `source-file` line. A host that never stowed the package has
none of them, whatever crustasium it runs.

The file still calls the commands by their old names (`claude-sidebar`,
`claude-tmux-status`), which only work through the old-name links
crustasium/003 is waiting to remove.

**Desired behavior:**
- The file is tracked in crustasium and reaches a host through the host side,
  as the other `~/` entries do: `install.sh` links it on a workstation and a
  host, and `push` copies it. It keeps the name `~/.tmux-sidebar.conf`, so a
  tmux config that already loads it needs no change.
- Its content is what the dotfiles copy holds now, with every command called
  by its current name. Loading it twice still leaves the same state.
- `install.sh` treats a `~/.tmux-sidebar.conf` that links anywhere but a
  crustasium checkout as the host's own, as it does any other target, and
  says so.
- The README's list of what the usual tmux carries matches the file.

**Key interfaces:**
- The host-side list, which gains the file under its `~/` name
- The usual tmux's bindings, as `tmux list-keys -T root` and
  `show-hooks -g` report them after the file is loaded

**Acceptance criteria:**
- [x] After `install.sh host` on a stub host, `~/.tmux-sidebar.conf` links
      into the checkout, and a tmux server that sources it reports the
      Option+drag, `Cmd+arrow` and pin bindings and the `kick` hooks
      (validated by: test)
- [x] `push` to a stub host puts the file at `~/.tmux-sidebar.conf`
      (validated by: test)
- [x] The file names no old command (validated by: test)
- [x] With a `~/.tmux-sidebar.conf` that links into another directory,
      `install.sh` changes nothing and names that target (validated by: test)
- [x] On the Mac workstation, linux-ws and remote-1, the dotfiles package is
      gone, `~/.tmux-sidebar.conf` is crustasium's and Option+drag still
      swaps two splits (validated by: maintainer)

**Out of scope:**
- Adding the `source-file` line to a host's tmux config: each host's own
  config, the Mac's Oh my tmux! local file among them, does that as now
- Removing the package from dotfiles: the Maintainer does that in dotfiles
- Why `Cmd+Left` at a window's left edge does not reach the sidebar on
  linux-ws, where the live usual tmux binds it to a plain `select-pane -L`
- New bindings: the float and mirror keys are panes/002 to panes/004

**For the Maintainer** (raised in review, not changed here):
- The file mixes host-wide policy (`mode-keys`, `update-environment`,
  `detach-on-destroy`, `extended-keys`) with the sidebar's own bindings
- Each pin is bound under two key names, with no measurement of which one a
  terminal sends
- The `#{@ssh_tmux}` guard is written eight times
- The `crustasium edge` arguments are repeated three times
- `install.sh` takes a link into any crustasium checkout as its own only on a
  workstation; on a host only one into this checkout, where this slice says "a
  crustasium checkout"
- `push` overwrites a plain file at `~/.tmux-sidebar.conf`, as it does its
  other files under HOME, where `install.sh` refuses one
