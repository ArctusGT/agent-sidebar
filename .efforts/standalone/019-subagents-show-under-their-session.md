## Subagents show under their session

**Category:** enhancement
**Summary:** With a setting on, each running subagent has a row of its own under its session in the sidebar: what it was asked to do, the directory it is in and the last thing it said or did, clipped to the sidebar's width
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/058-settings-live-in-one-config-file]

**Current behavior:**
A session's running subagents are a count, `+N`, on its status line. Which
ones they are, where they work and whether they are getting anywhere shows
only inside the session. A subagent need not run where its session does: a
`strata` run's model is on another host, and a run started on another host over
ssh counts for nothing here.

Claude Code keeps a record of each subagent beside its transcript, holding the
description it was started with and, where Claude Code made or handed it a
worktree, the worktree's path. The transcript's entries carry the directory
the subagent is in, its messages and its tool calls. The gathers already read
the transcript's tail, to tell a stopped subagent from a running one.

**Desired behavior:**
- `[sidebar]` in the config file takes `subagents`, `true` or `false`, `false`
  by default. Off, the sidebar is as it is today.
- On, a session with subagents running has one row for each under its status
  line and above its context line, oldest first. `+N` stays.
- A row holds, in this order, so that clipping takes the least useful first:
  1. the description the subagent was started with, or the first characters of
     its id where it has none
  2. where it runs, when that is not the session's own host: the name its
     marker gives, such as `strata` or a host's
  3. its directory's last part, left out where it is the session's own: the
     recorded worktree, or else the directory of its latest transcript entry
  4. dimmed, the latest thing it did: its last message's first line, or the
     last tool call's name and description where that is newer. Subagents
     seldom write a message before their last, so a message alone would mostly
     be missing.
- A row is one line, clipped at the sidebar's width and never wrapped. Control
  characters and escape sequences in any part are not passed to the terminal.
- A command that runs an agent elsewhere for a session can say so when it marks
  the subagent: `crustasium-state agent-on` takes a description and a place
  beside `run_pid`. `ask-strata` gives the file's name and `strata`. The row
  lasts while the local process does, as the count does today, and has no
  latest activity.
- A row goes when its subagent finishes or is stopped, as the count drops.
- Subagents started by a subagent are rows like the others.
- Rows are not entries: up and down, the slots' numbers and a jump pass over
  them, and a click on one is a click on its session.
- A remote host's sessions show rows too. A host whose installed scripts
  predate this shows `+N` alone.

**Key interfaces:**
- `running_subagents` in `crustasium-sessions` and its counterpart in the
  loop's gather, which hold the same rules and count what would be listed
- The session object both produce: `subagents`, a count, stays as it is, and
  the list is a field beside it
- `Entry`, which holds an entry's three lines and Clawd's picture beside them,
  and gains a varying number of lines
- The config file's `[sidebar]` table
- A subagent's marker, which holds a pid or nothing and gains the description
  and the place; both gathers read it, and must still read an older one

**Acceptance criteria:**
- [ ] With the setting off or absent, the rows drawn are the same as before,
      with subagents running (validated by: test)
- [ ] With it on, a session with two running subagents and one finished shows
      two rows, each with its description, its directory where that differs
      from the session's, and its latest message or tool call
      (validated by: test)
- [ ] A subagent with no record shows a row with its id, and one that is
      stopped loses its row (validated by: test)
- [ ] While `ask-strata` runs, its row names the file and `strata`, and goes
      when the run ends or is killed (validated by: test)
- [ ] A marker made with a host as its place shows that host in its row, and a
      marker holding only a pid, or nothing, still counts
      (validated by: test)
- [ ] At a narrow width each row is one line no wider than the sidebar, and an
      escape sequence in a description or message does not reach the terminal
      (validated by: test)
- [ ] Up, down, a slot's number and a click behave as before with rows showing
      (validated by: test)
- [ ] `crustasium-sessions` and the loop's own gather list the same subagents
      for the same files, and a host that sends no list still shows `+N`
      (validated by: test)
- [ ] On the Mac, with a few subagents running here and on a remote host, the
      rows tell which is doing what, and the sidebar is still easy to read
      (validated by: maintainer)

**Out of scope:**
- Starting a Claude subagent on another host, and copying a worktree there: the
  marker lets such a launcher show its run, and the launcher is its own slice
- What an agent on another host is doing while it runs
- Opening a subagent's transcript, or stopping one, from its row
- Finished subagents and their results
- Showing which subagent started which
- Working out a directory from the paths in a subagent's tool calls: one
  started in the main checkout and told to work in a worktree shows as being
  in the main checkout until Claude Code records otherwise
- A key that turns the rows on and off
