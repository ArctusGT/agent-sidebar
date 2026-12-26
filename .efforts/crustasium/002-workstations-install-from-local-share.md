## Workstations install from local share

**Category:** enhancement
**Summary:** A workstation runs crustasium from its own checkout under `~/.local/share/crustasium` at a chosen commit, so the working checkout is only a working copy
**Status:** ready-for-agent
**blocked-by:** [crustasium/001-rename-keeping-the-old-names-working, multi-host-agents/052-update-a-host-from-the-workstation]

**Current behavior:**
`install.sh workstation` links `~/.local/bin` straight into the checkout it
runs from, the Maintainer's working copy, and builds the loop there. Every
edit there is live at once, an unfinished one included. Remote hosts
already install from a checkout under `~/.local/share` (multi-host-agents/050).

**Desired behavior:**
- A workstation's installed checkout is `~/.local/share/crustasium`, at a
  chosen commit, like a remote host's. `install.sh workstation` links into
  it and builds the loop from it.
- Run from any other checkout, `install.sh workstation` installs that
  checkout's HEAD into `~/.local/share/crustasium` and links there. The
  checkout it was run from stays a working copy that nothing links into.
- `:update` with no host also brings this workstation's installed checkout
  to the working checkout's commit, and rebuilds the loop where its
  sources changed.
- A workstation whose links point into a working checkout today is moved
  to the installed checkout by its next `install.sh workstation`.

**Key interfaces:**
- `install.sh workstation`
- The install entry point `:connect` and `:update` share (multi-host-agents/050, 052)

**Acceptance criteria:**
- [ ] `install.sh workstation` run from a working checkout leaves every link
      pointing into `~/.local/share/crustasium`, at the working checkout's
      commit (validated by: test)
- [ ] Editing a tracked file in the working checkout changes nothing the
      links reach (validated by: test)
- [ ] `:update` with no host moves the installed checkout to the working
      checkout's commit (validated by: test)
- [ ] On the Mac, the sidebar runs from `~/.local/share/crustasium`, and a
      change reaches it only after a push and `:update` (validated by: maintainer)

**Out of scope:**
- Releases, tags or version numbers: the installed commit is the working
  checkout's
- Installing without git
