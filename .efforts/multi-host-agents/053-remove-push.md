## Remove push

**Category:** enhancement
**Summary:** Delete `claude-sidebar push`, its remote script and its stamp, once every host runs from its own checkout
**Status:** ready-for-human
**blocked-by:** [multi-host-agents/050-connect-installs-a-host-from-a-checkout, multi-host-agents/052-update-a-host-from-the-workstation]

**Current behavior:**
`claude-sidebar push` copies the host side to a host over ssh, records a
stamp and commit in the host's state directory, and leaves alone a host
whose files link into a checkout. Its checks, help text and README describe
that path.

**Desired behavior:**
- `claude-sidebar push` is gone, with its remote script, the stamp and
  commit it records, the rule for linked hosts, and its checks.
- The help text, README and strata spec no longer describe pushing.
  `host-side` stays, as the list `install.sh host` links.
- The health check from multi-host-agents/051 no longer looks for a stamp.

**Key interfaces:**
- `claude-sidebar`'s subcommands and usage text
- `host-side`, still read by `install.sh`

**Acceptance criteria:**
- [ ] Every host the Maintainer uses runs from its own checkout
      (validated by: maintainer)
- [ ] `claude-sidebar push` is rejected as an unknown command, and no
      check refers to it (validated by: test)
- [ ] No tracked file but the git history describes pushing the host side
      (validated by: test)

**Out of scope:**
- Removing what an earlier push left on a host: the Maintainer takes it
  off by hand, as `push --help` says now
