## An editor and lazygit a key away

**Category:** enhancement
**Summary:** One key shows nvim, and another lazygit, in a float over the frame at the project of the session on show, and the same key hides it again
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/058-settings-live-in-one-config-file]

**Current behavior:**
Looking at a file or a diff beside a session means splitting its window, then
starting nvim or lazygit in the split, and closing both afterwards. The split
also narrows the session while it is open.

**Desired behavior:**
- `M-e` shows the editor and `M-g` shows lazygit, each in a float over the
  frame, at the root of the git repo that the right pane's active pane is in,
  or its directory where that is in no repo. The session's own window is not
  split or resized.
- The same key hides the float again, from inside the program, and gives focus
  back to where it was.
- A hidden editor keeps running, one per project, so showing it again is
  immediate, with its open files, cursor and unsaved changes as they were.
  Quitting it in the usual way ends it, and the next press starts a new one.
- Hiding lazygit ends it, and showing it starts it afresh: a hidden one would
  go on running git in the background.
- For a session on a remote host, the program runs on that host, in that
  session's project, over the connection its relay already has, so it asks for
  no login of its own.
- Where the program is not installed on the host, tmux's message line says so
  and nothing opens.
- Both keys and both programs can be changed in `config.toml`: the keys under
  `[keys]`, the programs under `[tools]` as `editor` and `git`.
- The editors kept running are not listed in the sidebar, or among the usual
  tmux's sessions.

**Key interfaces:**
- `key_actions`: a new action is a row in it
- The key has to reach something while the float is up: a tmux popup takes
  every key, so the program inside cannot be hidden by a binding of the
  frame's
- `host_ssh`, which reaches a host through its relay's master
- The config file's `[tools]` table and the file `:config` writes out

**Acceptance criteria:**
- [ ] The key shows the editor at the repo's root from a pane in one of its
      subdirectories, and hides it again from inside (validated by: test)
- [ ] An editor hidden and shown again is the same process, and two projects
      have one each (validated by: test)
- [ ] A hidden lazygit leaves no process running (validated by: test)
- [ ] The window under the float keeps its panes and their sizes, and focus
      returns to the pane it was in (validated by: test)
- [ ] For a session on a remote host, a stub ssh is given the program and that
      session's project, on the relay's connection (validated by: test)
- [ ] A missing program says so and opens nothing (validated by: test)
- [ ] Neither default key is bound already by Oh my tmux!, Omarchy's tmux
      configuration or the frame (validated by: test)
- [ ] On the Mac, with a session here and one on remote-1, both keys show and
      hide their program without a visible pause once it has been opened
      (validated by: maintainer)

**Out of scope:**
- Opening the file or line a session last edited
- Programs beyond these two
- Bringing a hidden editor back after a reboot
- nvim's and lazygit's own configuration
