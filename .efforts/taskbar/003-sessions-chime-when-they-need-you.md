## Sessions chime when they need you

**Category:** enhancement
**Summary:** A workstation plays a sound when a session it is not showing starts waiting or finishes a turn, so a session that needs the Maintainer is heard as well as seen
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
A session that starts waiting, or finishes its turn, shows it only in the
sidebar: its state and clawd change, and a finished turn carries the
`unseen` dot. Nothing is heard, so a session that needs an answer waits
until the Maintainer next looks at the sidebar.

**Desired behavior:**
- When a session's state becomes waiting, the workstation plays the
  request sound
- When a session's turn closes (working to idle), the workstation plays
  the done sound
- No sound plays for the session the workstation's frame is showing
- Each workstation running the frame decides for itself: with the Mac and
  an Omarchy frame both attached, both play for a session neither shows
  (as herdr plays on each attached client for agents in workspaces it is
  not showing)
- A remote host never plays a sound; the workstation's gather is what
  hears the change
- A sidebar starting, or a host coming back after not answering, plays
  nothing for the states it finds; only a change seen between two
  gathers plays
- Several changes in one gather play one sound, the request sound where
  any of them is a wait
- Sound is on by default, and one setting turns it off
- On the Mac it plays through `afplay`; on Omarchy through the
  PipeWire/Pulse player the host has. A host with neither plays nothing,
  without an error

**Key interfaces:**
- The loop's previous and current gather of each session's state, which
  the change is read from
- The session the frame shows in its right pane, which the loop already
  knows
- The sidebar's settings, where the off switch and, if wanted, the sound
  files sit

**Acceptance criteria:**
- [x] A check with a stub session moving from working to waiting runs the
      player once with the request sound
- [x] The same check moving from working to idle runs it with the done
      sound
- [x] No player runs when the changing session is the one shown
- [x] No player runs on the first gather, or when a host that did not
      answer comes back
- [x] The off setting stops every sound
- [x] **Maintainer:** At the Mac, a linux-ws session asking a question is
      heard; the session on screen finishing is not

**Out of scope:**
- Working out which workstation the Maintainer is sitting at
- Desktop notifications or toasts
- A sound per session, per host or per agent kind
