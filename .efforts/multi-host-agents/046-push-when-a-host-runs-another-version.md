## Push when a host runs another version

**Category:** enhancement
**Summary:** Each gather learns the stamp of the host side each remote host runs, and the sidebar pushes to a host whose stamp is missing or differs from the workstation's checkout, so a change reaches every connected host without a hand on it
**Status:** needs-triage
**blocked-by:** [multi-host-agents/044-push-the-host-side-to-a-host, multi-host-agents/045-merge-the-hooks-on-a-host]

**Current behavior:**
After 044, a host gets a new host side only when `push` is run for it, by
hand or from `:connect`. A change to the scripts, the loop or the hooks
waits on a push to each host.

**Desired behavior:**
- Each remote host's answer to a gather carries the stamp and commit 044
  records, or none where nothing was pushed
- Where the stamp is missing, or differs from the stamp of the
  workstation's `HEAD` and the host's commit is an ancestor of that
  `HEAD`, the sidebar pushes to that host, one push per host at a time,
  in the background, without slowing the gather
- A push that fails is not retried at every gather: it waits until the
  workstation's stamp changes or a set time has passed, and the host's
  heading says it failed
- A host running the host side from its own checkout (044's links) is
  never pushed to, and its heading says it is on its own checkout where
  its stamp differs
- A host being pushed to says so in its heading until the push ends
- A host whose stamp differs and whose commit is not an ancestor of the
  workstation's `HEAD`, newer, on another branch, or one the workstation
  has not fetched, is left as it is, and its heading says it was pushed
  from another checkout; so two workstations on different commits never
  push over each other in turn

**Key interfaces:**
- The remote command each gather runs, which grows the stamp
- The workstation's stamp, computed as 044 computes it
- The host heading's line, which already carries `unreachable`

**Acceptance criteria:**
- [ ] A host with no stamp is pushed to once from the gather, and lists its
      sessions afterwards
- [ ] Changing a pushed file on the workstation pushes to every connected
      host once, and not again
- [ ] A failing push shows in the host's heading and is not retried every
      gather
- [ ] A host on its own checkout is never pushed to, and is marked where
      its stamp differs
- [ ] A host pushed from a commit the workstation's `HEAD` does not
      contain is not pushed to, and is marked; one pushed from an
      ancestor of `HEAD` is
- [ ] A gather while a push is out takes no longer than one without
- [ ] **Maintainer:** On the Mac, a pulled change reaches remote-1 and
      iot-1 without running anything on either

**Out of scope:**
- Pushing to hosts the hosts file does not list
- Rolling a host back to an older stamp by hand
- remote-1's move off its own checkout, which is the Maintainer's call
