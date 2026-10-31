## Merge the hooks on a host

**Category:** enhancement
**Summary:** A push also writes the sidebar's Claude Code hooks and status line into the host's `~/.claude/settings.json`, leaving the rest of that file as it was, so a pushed host records its sessions with no dotfiles applied
**Status:** needs-triage
**blocked-by:** [multi-host-agents/044-push-the-host-side-to-a-host]

**Current behavior:**
The hooks that record each session's state (`SessionStart`,
`UserPromptSubmit`, `PreToolUse` on `AskUserQuestion`, `PostToolUse`,
`Notification`, `Stop`, `SubagentStart`, `SubagentStop`, `SessionEnd`) and
the `statusLine` are wired into `~/.claude/settings.json` by the host's
own configuration, dotfiles for the Maintainer's hosts. The README's table
under "What a host's configuration wires in" lists them. A host without
that configuration runs the scripts and records nothing.

**Desired behavior:**
- `push` merges the sidebar's hook entries and its `statusLine` into the
  host's `~/.claude/settings.json`, creating it where it is missing
- Entries that are not the sidebar's, other keys, and their order are left
  as they were; a hook entry the sidebar already has is not added twice
- An entry the sidebar used to write and no longer does is removed, so a
  change to the hook set reaches the host on the next push
- A `statusLine` the host has set to something else is left, and `push`
  says so
- A `settings.json` that does not parse is left untouched, and `push` says
  so
- The sidebar's own hook set is written down once, in the repo, and both
  `push` and the README's table read from or point at it; `push` reads it
  from `HEAD`, as 044 reads the scripts
- A command path the hook set names, once written to a host, keeps
  working there. Claude Code runs the hooks it read at start, so a
  process started before a command moved runs the old path for as long
  as it lives, and stops recording its state without an error (047). A
  push replaces what sits at a path, never which path the hooks name; a
  script renamed in the repo leaves its old name on the host as a link to
  the new one

**Key interfaces:**
- The hook set as data in the repo (the commands under `~/.local/bin`,
  per event and matcher)
- How an entry is known to be the sidebar's, for the removal above
- The fixed command paths under `~/.local/bin`, which the hook set names
  and a push only ever fills
- jq on the host, which 044 already requires

**Acceptance criteria:**
- [ ] A push to a host with no `settings.json` leaves one holding the
      hooks and `statusLine`, and a new session there shows in the sidebar
      with its state
- [ ] A push to a host whose `settings.json` has other hooks and keys
      keeps them, unchanged and in order
- [ ] A second push changes nothing in the file
- [ ] A hook dropped from the set is removed from the host on the next
      push
- [ ] A foreign `statusLine`, and an unparseable file, are left and
      reported
- [ ] A Claude session started before a push goes on updating its state
      file after the push, including a push that changes the scripts
- [ ] Where a host's existing hooks name a command at another path, that
      path still runs the sidebar's script after the push, so a session
      started on the old hooks keeps recording
- [ ] **Maintainer:** On a host whose hooks came from dotfiles, a push
      leaves Claude Code running each hook once, not twice

**Out of scope:**
- Removing the hooks from dotfiles, which is the Maintainer's, in that
  repo
- The workstation's own `settings.json`
- Claude Code settings other than the hooks and `statusLine`
