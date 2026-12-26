## Connect installs a host from a checkout

**Category:** enhancement
**Summary:** `:connect HOST` gives a remote host its own checkout of agent-sidebar at the workstation's commit and runs `install.sh host` there, in place of copying files with `push`
**Status:** ready-for-agent

**Current behavior:**
The picker's `:connect` adds a host to the hosts file and runs
`claude-sidebar push --tmux HOST`. That copies the host side from the
workstation's HEAD over ssh, with a stamp recording what was sent. A host
that runs `install.sh host` from its own checkout is left untouched by
`push`, and is updated only by hand.

**Desired behavior:**
`:connect HOST` installs the host from a checkout of the public repository
`https://github.com/ArctusGT/agent-sidebar`, at the workstation's HEAD:
- Where the host's scripts in `~/.local/bin` already link into a checkout,
  that checkout is used. Otherwise one is cloned over https to
  `~/.local/share/agent-sidebar`.
- The checkout fetches, checks out the workstation's commit (detached) and
  runs `install.sh host`.
- A host with no `~/.claude/settings.json` gets the sidebar's
  `host-settings.json`, as `push` gives it today (multi-host-agents/045). A
  host with settings of its own keeps them, and the report says they
  differ.
- Where the workstation's commit is not on GitHub, the host installs
  nothing and moves no checkout (a fetch may update the checkout's
  remote-tracking refs), and the report says to push it first. The same
  holds where the host's checkout has uncommitted changes, untracked files
  included, which are named.
- The report goes to the sidebar's log and its summary to tmux's message
  line, as `push --tmux` does now.

**Key interfaces:**
- The picker's `:connect` command and the host install it starts
- A host install entry point that slice 052 reuses, taking a host and a
  commit
- `install.sh host`, unchanged in what it links

**Acceptance criteria:**
- [x] Connecting a stub host with no checkout clones one, checks out the
      workstation's commit and links the host side into it
      (validated by: test)
- [x] Connecting a stub host whose scripts link into an existing checkout
      uses that checkout, and makes no second clone (validated by: test)
- [x] A workstation commit that the remote lacks installs nothing and moves
      no checkout (a fetch may update its remote-tracking refs), and the
      summary says to push first (validated by: test)
- [x] A host checkout with uncommitted changes, untracked files included, is
      left unchanged, and the report names the changed files
      (validated by: test)
- [x] A host with no Claude settings gets `host-settings.json`, and one
      with its own settings keeps them (validated by: test)
- [ ] From the Mac, `:connect` to a host the sidebar has never had shows
      its sessions in the sidebar at the next gather (validated by: maintainer)

**Out of scope:**
- Reporting a host's version or missing tools (multi-host-agents/051)
- Updating an already-connected host (multi-host-agents/052)
- Removing `push` (multi-host-agents/053)
- Private repositories or credentials: the repository is public
