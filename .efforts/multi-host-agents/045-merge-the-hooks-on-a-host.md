## Give a host the sidebar's Claude settings

**Category:** enhancement
**Summary:** A push gives a host with no Claude Code settings the sidebar's hooks and status line, so its sessions show in the sidebar with no dotfiles applied; a host with settings of its own keeps them unless asked to replace them
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/044-push-the-host-side-to-a-host]

**Current behavior:**
The hooks that record each session's state, and the status line, reach
`~/.claude/settings.json` only through the host's own configuration,
dotfiles for the Maintainer's hosts. A host pushed to without that
configuration has the scripts and records nothing, so its sessions never
show in the sidebar.

**Desired behavior:**
- A push to a host with no `~/.claude/settings.json` leaves one holding
  the sidebar's hooks and status line, and nothing else
- A host that has the file keeps it as it was; the push says so, and
  names how to replace it
- `push --settings HOST` replaces the host's file with the sidebar's,
  keeping the host's own beside it as a backup
- The hooks and status line the sidebar writes, and the README's account
  of them, come from one place and cannot disagree
- A Claude session running while a push changes the scripts goes on
  recording its state

**Key interfaces:**
- `claude-sidebar push HOST` and its report, and `push --help`
- The README's section on what a host's configuration wires in

**Acceptance criteria:**
- [x] A push to a host with no `settings.json` leaves one, and a new
      session there shows in the sidebar with its state
- [x] A push to a host with a `settings.json` leaves the file unchanged,
      and the report says so and names `--settings`
- [x] `push --settings` writes the sidebar's file and keeps the host's
      as a backup; a second `push --settings` never loses the host's
      original
- [x] A session started before a push that changes the scripts goes on
      updating its state after it
- [x] The README's account of the hooks matches what a push writes
- [ ] **Maintainer:** On rpi-1, once it has `jq` and `claude`, a push
      leaves a new session there showing in the sidebar with its state

**Out of scope:**
- Merging the sidebar's hooks into a `settings.json` a host already has;
  that is done by hand
- Removing the hooks from dotfiles, or moving a dotfiles host onto the
  sidebar's file
- Installing Claude Code, jq or dotfiles on a host
- The workstation's own `settings.json`

**Open for the Maintainer:** a host that took the sidebar's `settings.json` is
not updated when the hook set changes; it is reported as differing and needs
`push --settings`.
