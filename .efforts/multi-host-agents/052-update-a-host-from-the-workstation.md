## Update a host from the workstation

**Category:** enhancement
**Summary:** A picker command brings a host to the workstation's commit through the same install path `:connect` uses
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/050-connect-installs-a-host-from-a-checkout, multi-host-agents/051-a-hosts-heading-shows-its-health, crustasium/002-workstations-install-from-local-share]

**Current behavior:**
A host on its own checkout is updated only by hand, with a pull and
`install.sh host` run on it.

**Desired behavior:**
- `:update HOST` in the picker brings that host to the workstation's
  commit and reruns `install.sh host`, through the install entry point
  from multi-host-agents/050, with the same refusals: commit not on
  GitHub, or uncommitted changes on the host.
- `:update` with no host updates every host the health check marks behind,
  unknown or not a checkout, one at a time, and retries every host left by
  a failed `install.sh`.
- While an update runs, the host's heading says **updating**. A failed
  update shows **update failed** and its reason until the next gather shows
  the host matching, or the next update. Where `install.sh` is the step that
  failed, **update failed** stays until an `:update` or `:connect` of that
  host succeeds, with the latest failure's reason.
- Where an update rebuilds a loop, on a workstation host or on this
  workstation, the running sidebar there is restarted to run it. So it is
  where `:connect` rebuilds the loop of a workstation host.
- Tab completes `:update` and the host names, as it does for `:connect`.
- A host that is itself a workstation, one with the loop installed, is
  updated in its installed checkout like any host, and reruns
  `install.sh workstation` there, rebuilding its loop. Its working checkout
  is left alone.
- `:update` with no host also brings this workstation's own installed
  checkout to the working checkout's commit, and rebuilds the loop where
  its sources changed.

**Key interfaces:**
- The picker's command dispatch and completion
- The host heading's marks from multi-host-agents/051

**Acceptance criteria:**
- [x] `:update` on a stub host that is behind leaves it at the workstation's
      commit (validated by: test)
- [x] `:update` with no host updates each behind or unknown host in turn, and
      leaves hosts that match alone (validated by: test)
- [x] A refused update shows **update failed** with the reason in the
      heading (validated by: test)
- [x] `:update` on a stub host with the loop installed moves its installed
      checkout to the workstation's commit and reruns `install.sh workstation`,
      leaving its working checkout unchanged (validated by: test)
- [x] `:update` with no host moves this workstation's installed checkout to
      the working checkout's commit (validated by: test)
- [x] After `:update` rebuilds a loop, the running sidebar's pane runs it and
      its neighbours are untouched (validated by: test)
- [x] From the Mac, after a commit is pushed, `:update remote-1` brings
      remote-1's heading back to no mark (validated by: maintainer)
- [x] From the Mac, `:update linux-ws` brings linux-ws to the Mac's commit,
      and its own sidebar runs the rebuilt loop (validated by: maintainer)

**Before the maintainer checks:** run `./install.sh workstation` once from
the working checkout, so that a bare `:update` knows where it is.

**Open for the Maintainer:** P7, left unfixed, found by reading and not by
running: this workstation's own failed update loses its mark if `install.sh`
fails here and the next local update is then killed. A bare `:update` always
redoes the local step, so nothing is skipped as a result.

**Out of scope:**
- Updating hosts by themselves at each gather
- Updating a host to anything but the workstation's commit
