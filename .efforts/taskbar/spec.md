## taskbar

**Baseline:** A build follows this spec. It changes only through a new `intent` run (realignment), which rewrites it in place; git keeps the earlier versions.

**Objectives:**
- The sidebar shows only sessions in recent use: one idle for less than the cutoff, or with subagents or shells running, is shown as it is today, and one idle for the cutoff or longer is not, unless its repo holds a numbered slot, which keeps it there. Checked by a stub-session check either side of the cutoff
- Every session hidden from the sidebar is listed in a top section of the M-Space picker with its host and idle age, and is shown from there as any session is. Checked by the same stub check, and by the Maintainer on the Mac against the Mac, linux-ws and remote-1
- From the picker, the Maintainer can have a session's agent report what stops it being closed (uncommitted work, work to slice or hand off), on any host the sidebar reaches. Checked by a stub check of the keys sent, and by the Maintainer on remote-1
- A session that starts waiting, or finishes a turn, is heard on each workstation not showing it. Checked by a stub check of the player run, and by the Maintainer at the Mac

**Unwanteds:**
- A session closed, committed or handed off without the Maintainer: the cleanup reports and the Maintainer closes, with `M-w`
- A session idle under the cutoff looking or behaving differently from today
- A sound from a remote host, for the session a workstation is showing, or for states found at start-up rather than seen changing
- Any change to the Maintainer's live herdr or its configuration

**Out of scope:**
- A cutoff that depends on git state, or one per host
- A diff, or git state, shown in the picker
- Working out which workstation the Maintainer is sitting at
- Desktop notifications
- Closing several sessions at once
- The frozen `since` that can file a live session as stale: multi-host-agents/047, worked first

**Premises:**
- tmux with agent-sidebar's frame stays the daily driver on every workstation, and herdr is kept only as a test bench. Proof: the Maintainer's word; agent-sidebar already lists every session on every connected host, which herdr needs setting up to do
- The M-Space picker is the preferred way into sessions, and the sidebar a taskbar of the agents in recent use. Proof: the Maintainer's word
- The picker builds its session items from the sidebar's rows, so a session hidden from the sidebar has to reach the picker another way. Proof: read in `claude-sidebar`'s picker, which parses `claude-sidebar-loop rows`
- herdr 0.9.5 offers nothing for idle sessions to copy: it does not hide, collapse, age or clean them up, and `done` persists until viewed. Proof: herdr's docs at v0.9.5 and `herdr --default-config`, read this session
- herdr plays its sound on each attached client, for agents in workspaces that client is not showing, on done and on request, and agent-sidebar follows it. Proof: the same docs; the Maintainer's word to follow herdr
- A session's idle age is counted from its state file's `since`, which moves only when its state changes. Proof: `claude-session-state`'s header; 047 measured one frozen on remote-1, cause unproven

**Nice-to-haves:**
- None

**Behaviour to build:**
A session idle for less than the cutoff, 24 hours, set in one place, or with
subagents or shells running, shows in the sidebar exactly as it does now, its
clawd asleep after an hour as before. Past the cutoff it leaves the sidebar, unless
its repo holds a numbered slot, which keeps it there, and either way it is
listed first in the M-Space picker, oldest first, with its host, its idle
age and its `unseen` dot. Choosing it shows it. A session that leaves idle
returns to the sidebar at the next gather.

A picker command, `:wrap`, on a live idle session, shows it and submits a
cleanup skill's slash command into its prompt. The skill has the agent report
what is uncommitted and whose, what needs a slice or a handoff, or that nothing
is left, and change nothing. On anything else the command sends nothing and
says why. agent-sidebar ships the skill: `install.sh` puts it on a workstation
and `push` on a remote host.

Each workstation's gather compares each session's state with the last gather's.
A change to waiting plays the request sound, and a turn closing plays the done
sound, unless the session is the one that workstation's frame shows. Several
changes in one gather play one sound, the request sound where any is a wait.
The sound plays through `afplay` on the Mac and the host's PipeWire/Pulse player
on Omarchy, is on by default, and one setting turns it off.
