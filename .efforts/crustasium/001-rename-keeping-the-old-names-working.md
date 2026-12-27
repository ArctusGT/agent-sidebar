## Rename keeping the old names working

**Category:** enhancement
**Summary:** The project, its repository and its commands take the name crustasium, while a host still calling the old command names keeps working
**Status:** ready-for-closure

**Current behavior:**
The project is agent-sidebar, at `github.com/ArctusGT/agent-sidebar`. Its
commands are `claude-sidebar`, `claude-sessions`, `claude-session-state`,
`claude-statusline`, `claude-tmux-status` and the loop
`claude-sidebar-loop`. Its pi extension is `agent-sidebar.ts`. Its state lives
in `claude-sessions` and `claude-sidebar` under the XDG state directory, and its
keybindings in `claude-sidebar` under the XDG config directory. Every host's
`~/.claude/settings.json` hooks and status line call the old command names.

**Desired behavior:**
- Everything tracked uses the new names:

  | Old | New |
  |---|---|
  | `claude-sidebar` | `crustasium` |
  | `claude-sessions` | `crustasium-sessions` |
  | `claude-session-state` | `crustasium-state` |
  | `claude-statusline` | `crustasium-statusline` |
  | `claude-tmux-status` | `crustasium-tmux-status` |
  | `claude-sidebar-loop` | `crustasium-loop` |
  | pi extension `agent-sidebar.ts` | `crustasium.ts` |
  | state `claude-sessions` and `claude-sidebar` | state `crustasium` |
  | config `claude-sidebar` | config `crustasium` |

  The rename also covers the repository URL that `install-host` clones,
  `host-settings.json`, the help text, the README and AGENTS.md.
- `ssh-tmux`, `ssh-tmux-clipboard`, `tmux-frame`, `tmux-mirror`, the `xclip`
  stand-in and `ask-strata` keep their names.
- `install.sh` (both roles) also links each old name the role has to its new
  command, so hooks that still call an old name keep recording sessions; the
  loop's old name is linked on a workstation only.
- On a run that finds the old state or config directories and no new
  ones, `install.sh` moves their contents into the new ones. Where both
  exist, it leaves the old ones and says so.
- An old pi extension at `agent-sidebar.ts` that links into this checkout is
  replaced by `crustasium.ts`. Another file there is never touched.

**Key interfaces:**
- `host-side` and the names `install.sh` links
- Each command's state and config directory
- `host-settings.json`
- The repository URL in `install-host`

**Acceptance criteria:**
- [x] Every command answers `--help` under its new name, and the checks
      pass under the new names (validated by: test)
- [x] After `install.sh host` on a stub host, each old command name runs the
      new command (validated by: test)
- [x] A stub host with only the old state and config directories ends with
      them moved into the new ones, its recorded sessions still listed
      (validated by: test)
- [x] No tracked file outside `.agents/` and this effort's slices names an
      old command, state directory or the old repository, except where
      the compatibility links and the directory move name them
      (validated by: test)
- [x] A workstation on the new names still lists, starts, attaches and
      closes sessions on a host that has only the old names
      (validated by: test)
- [x] The GitHub repository is renamed to crustasium, and the old URL
      redirects (validated by: maintainer)
- [x] On the Mac and a remote host, sessions started before the update
      keep showing in the sidebar after it (validated by: maintainer)

**Out of scope:**
- Workstations installing from `~/.local/share` (crustasium/002)
- Removing the old names (crustasium/003)
- Renaming the Maintainer's working checkout folder
- The `CLAUDE_SIDEBAR_*` environment variables and the `@claude_sidebar` tmux
  option keep their names; `names.sh` does not cover them

**Noticed, for the Maintainer:**
- The former names are written out four times: `install.sh`'s table, the
  checks' `source_of` and `old_links`, `names.sh`'s allowed lines and the
  hard-coded old directory names. A former-name column in `host-side`, read by
  all of them, would keep the copies from drifting.
