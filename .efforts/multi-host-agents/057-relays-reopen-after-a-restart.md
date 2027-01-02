## Relays reopen after a restart

**Category:** enhancement
**Summary:** When the sidebar starts after a reboot, it reopens the relays that were open before, one login at a time, and a host with no relay reads `not connected` rather than `unreachable`
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/056-the-sidebar-starts-fewer-programs]

**Current behavior:**
A host listed with `login = false` is polled only through the master
connection its relay opens. A reboot closes every relay, so each such host
shows `unreachable` until the Maintainer opens its relay, by showing the
host's heading, although the host is up. Nothing says that this is the way
back, and `unreachable` reads as an outage.

Opening several relays at once raises an approval prompt for each at the same
time, and they get in each other's way. A relay whose login is refused tries
again every 30 s, raising another prompt each time.

**Desired behavior:**
- The workstation keeps which `login = false` hosts have a relay, across a
  reboot or a crash. A host is added once its relay has connected, and taken
  off when the Maintainer ends the relay by detaching from or exiting the
  host's tmux.
- When the sidebar starts, each host kept that has no relay window gets its
  relay opened, in its usual tmux session, without taking focus.
- They are opened one at a time, in the hosts file's order: the next starts
  only once the one before has connected or been given up on.
- A login refused, or not approved within the time `:connect` waits, is given
  up on: that relay closes, the host stays kept for the next start, and no
  prompt comes for it again until the Maintainer opens it. Showing its heading
  opens it, as today.
- A `login = false` host with no master connection reads `not connected`, on
  its heading and on its hotkey entries. One whose master is open and does
  not answer reads `unreachable`, as does any other host that fails.
- A relay the Maintainer opened keeps reconnecting after a dropped connection,
  as today.

**Key interfaces:**
- `ssh-tmux`: the reconnect loop, which has to end after one refused login
  when the relay was reopened by the sidebar and not by the Maintainer
- `open_relay` and `wait_for_relay_master`, which `:connect` already uses to
  open a relay and wait for its login
- The answer kept for a host, which today is up or down
- The picker and `jump`, which read `unreachable` from the rows to refuse
  opening a session there

**Acceptance criteria:**
- [x] With two hosts kept and stub logins, starting the sidebar opens the
      second relay only after the first has connected (validated by: test)
- [x] A refused login and one never answered are each given up on, the next
      relay still opens, and the host is not asked again
      (validated by: test)
- [x] A host whose relay was never opened, or was ended by detaching, is not
      opened on start (validated by: test)
- [x] Restarting the sidebar while the relays are up opens none
      (validated by: test)
- [x] A `login = false` host with no master reads `not connected`, one with a
      master that does not answer reads `unreachable`, and the picker refuses
      to open a session on either (validated by: test)
- [ ] After a reboot of the Mac, the relays open before it come back with one
      approval prompt at a time (validated by: maintainer)

**Out of scope:**
- Loading ssh keys into an agent at login: that is the workstation's own
  configuration
- Hosts without `login = false`, which the sidebar polls without a relay
- Reopening the Claude sessions that were running before the restart

**For the Maintainer:**
- Closing a relay's tmux window by hand looks the same to it as a shutdown, so
  that host is reopened at the next start. Detaching is what takes it off; say
  if closing the window should too
- A host whose first poll has not ended reads `no session` on its hotkey
  entries, as one that answered does
- Before its first connect, a reopened relay that cannot reach its host
  retries until `CLAUDE_SIDEBAR_AUTH_TIMEOUT` from its start, then gives up.
  That is the session's reading of "given up on", to be confirmed
