## A host's heading shows its health

**Category:** enhancement
**Summary:** Each remote host's answer to a gather carries its checkout's commit and the tools it lacks, and its heading says how it stands against the workstation
**Status:** ready-for-closure
**blocked-by:** [multi-host-agents/050-connect-installs-a-host-from-a-checkout]

**Current behavior:**
A host's heading shows its name and whether it answered. Nothing shows
which version of the host side it runs, or that a tool it needs is
missing. Either surfaces only as a broken or empty host.

**Desired behavior:**
- A remote host's answer to each gather carries its checkout's commit, or
  says it is not on a checkout. It also lists the tools the host side
  needs that the host lacks: jq, bash 5, tmux and curl, plus pi where a pi
  session is recorded.
- The facts ride in the answer the gather already asks for, with no
  further ssh round trip.
- The heading marks a host as **behind**, **ahead**, **diverged** or **not a
  checkout**, compared with the workstation's HEAD, and says nothing where
  they match. It names each missing tool.
- A host whose commit the workstation has not fetched counts as diverged.
- A host that answered without its facts, its `crustasium-sessions` predating
  the request, is marked **unknown**, in the colour of the other marks.

**Key interfaces:**
- `crustasium-sessions`' output, gaining the host's commit and missing tools
  without changing what existing readers parse
- The gather's per-host record and the host heading the frames draw

**Acceptance criteria:**
- [x] A stub host at the workstation's commit shows no mark, and one
      behind, ahead or diverged shows that word (validated by: test)
- [x] A stub host with no checkout shows **not a checkout** (validated by: test)
- [x] A stub host lacking jq shows jq as missing (validated by: test)
- [x] The gather makes the same number of ssh calls per host as before
      (validated by: test)
- [x] On the Mac, remote-1's heading matches what `git -C <its checkout>
      rev-parse HEAD` says on it (validated by: maintainer)

**Out of scope:**
- Acting on a mismatch (multi-host-agents/052)
- Checking tool versions beyond bash's major version
