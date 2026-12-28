## A subagent can run on another host

**Category:** enhancement
**Summary:** `claude-on HOST` hands a task to Claude Code on another host, in a copy of the caller's worktree there, and brings its commits and its report back
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
A Claude session's subagents run on the host the session does. Work that has to
happen elsewhere, such as checks that hang the Mac, is sent over one command
at a time by `checks-on`, which copies the working tree to a directory of its
own on the other host, runs a fixed script there and removes it all. The agent
itself stays behind, so everything it does between those runs, builds
included, loads the workstation, and it cannot try a thing on the other host
without a script made for it.

**Desired behavior:**
`claude-on HOST [--model MODEL] PROMPT-FILE`, run by a Claude session from a
worktree on a branch, does the following and ends when the agent does:

- Sends the branch as a git bundle, with the kit submodule at the commit the
  branch points at, over the relay's master connection. HOST needs Claude Code,
  signed in, and git; it needs no checkout of the project and no access to its
  remote. The bundle leaves out nothing HOST would have to fetch.
- Runs Claude Code there without a terminal, in a new directory of its own
  holding that branch, on the prompt in PROMPT-FILE. The model is `--model`,
  else the one the caller's own subagents get, never HOST's default.
- Uses HOST's own Claude Code sign-in. No credential, key or environment
  variable of the caller's is sent, and no ssh agent is forwarded.
- Runs in permission mode `auto`, with nobody to answer a prompt: what that
  mode does not allow is refused, and the agent carries on or says so.
- Brings back the commits the agent made and moves the caller's branch up to
  them, its working tree with it. The agent's last message is printed.
- Removes its directory on HOST and every process of the run.

What does not go cleanly is said, and no work is lost:

- A worktree with uncommitted work, a detached one, or the main checkout is
  refused before anything is sent.
- Where the caller's branch or worktree changed while the agent worked, the
  returned commits are kept under a ref of their own, named in the output, and
  the branch is left alone.
- Changes the agent left uncommitted, in the project or the kit, and commits it
  made in the kit, come back as patch files, named in the output.
- Where the connection drops or the caller is killed, the agent on HOST is
  stopped. Its directory is kept there if it holds commits or changes not
  brought back, and the output, or the next `claude-on` to that HOST, names it.

In the sidebar the run is a subagent of the session that called it, with
PROMPT-FILE's first line as its description and HOST as its place. It is not
an entry of its own under HOST as well.

**Key interfaces:**
- `checks-on`'s way of riding the master connection, watching for the caller's
  end and reaping a run by a mark in its environment, which both commands need
  and should share
- The subagent marker (`crustasium-state agent-on` with `run_pid`), given the
  description and place standalone/019 shows; before 019 the run counts in
  `+N`
- The state hooks on HOST, which would otherwise list the run as a session
- `claude --print`, with its permission mode, model and output format

**Acceptance criteria:**
- [ ] With a stub `claude` that commits, the commits are on the caller's branch
      and in its worktree afterwards, the last message is printed, and nothing
      of the run is left on the host (validated by: test)
- [ ] The host side works with no checkout of the project and no reachable
      remote, and the kit's files are there (validated by: test)
- [ ] The stub is started with the model, permission mode and prompt above, and
      none of the caller's credentials or variables are in its environment
      (validated by: test)
- [ ] Uncommitted work, a detached worktree, the main checkout and a host with
      no master connection are each refused with nothing sent
      (validated by: test)
- [ ] A branch moved during the run is left alone and the returned commits are
      under the ref named; uncommitted changes and kit commits come back as
      the patches named (validated by: test)
- [ ] A caller killed mid-run, and a connection dropped, each leave no process
      on the host, and a directory there only where it holds work not brought
      back (validated by: test)
- [ ] The run counts as one subagent of its caller while it lasts, and the host
      lists no session for it (validated by: test)
- [ ] From the Mac, a real task given to linux-ws comes back as a commit, with
      the row showing while it runs (validated by: maintainer)

**Out of scope:**
- Moving a running session or its conversation to another host
- Sending a follow-up to a finished run: a second run on the same branch starts
  afresh from the commits the first brought back
- Installing Claude Code on a host or signing it in
- Choosing the host by load, and running pi or another agent this way
- Showing what the agent is doing while it runs
- Changing the `implement` skill to use this, which is the kit's own slice
