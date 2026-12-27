## Drop the old names

**Category:** enhancement
**Summary:** Remove the links from the old command names and the move of the old directories, once every host calls the new names
**Status:** ready-for-human
**blocked-by:** [crustasium/001-rename-keeping-the-old-names-working]

**Current behavior:**
After crustasium/001, `install.sh` links each old command name to its new
command, and moves old state and config directories into the new ones.

**Desired behavior:**
- `install.sh` no longer links the old command names and no longer moves
  old directories. Where an old name is still a link into this checkout,
  it removes the link.
- A workstation calls only the new names on a host: the loop's remote
  command and `host_ssh` no longer fall back to `claude-sessions` and
  `claude-sidebar` where the host lacks the new ones.
- Nothing tracked names the old commands, directories or repository.

**Key interfaces:**
- The names `install.sh` links and removes

**Acceptance criteria:**
- [ ] Every host the Maintainer uses has `~/.claude/settings.json` calling
      only the new names, and has the new commands installed
      (validated by: maintainer)
- [ ] After `install.sh host` on a stub host that had the old links, no old
      command name remains in `~/.local/bin` (validated by: test)
- [ ] No tracked file outside `.agents/` names an old command, directory
      or the old repository (validated by: test)

**Out of scope:**
- Editing a host's own `~/.claude/settings.json`: the Maintainer does that,
  or the settings step that installing does where the file is the
  sidebar's
