## Update a host from the workstation

**Category:** enhancement
**Summary:** A picker command brings a host to the workstation's commit through the same install path `:connect` uses
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/050-connect-installs-a-host-from-a-checkout, multi-host-agents/051-a-hosts-heading-shows-its-health]

**Current behavior:**
A host on its own checkout is updated only by hand, with a pull and
`install.sh host` run on it.

**Desired behavior:**
- `:update HOST` in the picker brings that host to the workstation's
  commit and reruns `install.sh host`, through the install entry point
  from multi-host-agents/050, with the same refusals: commit not on
  GitHub, or uncommitted changes on the host.
- `:update` with no host updates every host the health check marks behind
  or not a checkout, one at a time.
- While an update runs, the host's heading says **updating**. A failed
  update shows **update failed** and its reason until the next gather shows
  the host matching, or the next update.
- Tab completes `:update` and the host names, as it does for `:connect`.

**Key interfaces:**
- The picker's command dispatch and completion
- The host heading's marks from multi-host-agents/051

**Acceptance criteria:**
- [ ] `:update` on a stub host that is behind leaves it at the workstation's
      commit (validated by: test)
- [ ] `:update` with no host updates each behind host in turn, and leaves
      hosts that match alone (validated by: test)
- [ ] A refused update shows **update failed** with the reason in the
      heading (validated by: test)
- [ ] From the Mac, after a commit is pushed, `:update remote-1` brings
      remote-1's heading back to no mark (validated by: maintainer)

**Out of scope:**
- Updating hosts by themselves at each gather
- Updating a host to anything but the workstation's commit
