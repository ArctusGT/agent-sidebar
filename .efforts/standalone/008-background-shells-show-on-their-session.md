## Background shells show on their session

**Category:** enhancement
**Summary:** Each session record carries `shells`, the count of Bash tool commands still running under its Claude Code process, and the sidebar shows it on an entry that is not working, so a session reading idle while a dev server or test run it started goes on is visibly still busy
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A Bash tool call run with `run_in_background` outlives the turn that
started it. The hooks record nothing when it ends, and no hook fires for
its end at all, so the session reads idle once its turn stops while the
command is still at work. On linux-ws a camelot session read idle with
two such commands under it: `scripts/dev.sh` (a server on :8000 and vite
on :5173) and a `cargo test` then `pytest` run. Subagents already have
this signal, as the `subagents` count and its `+N` label; shells have
none.

Each Bash tool command runs as a direct child of the session's Claude
Code process, as `bash -c source <claude config dir>/shell-snapshots/…`,
its command inside the `eval '…'` that follows. Other children, such as
stdio MCP servers, do not start that way. Measured on Claude Code
2.1.300 with `ps -o pid,args --ppid <session pid>`: the camelot
session's two children were exactly its two shells.

**Desired behavior:**
- Every session record from `claude-sessions`, and from the binary's own
  reader of the local host, carries `shells`: the number of direct
  children of the session's pid whose command line begins with bash
  running a shell snapshot, as above. 0 where there are none.
- The entry shows the count when the session is idle or waiting and
  `shells` is above 0, beside the subagents label and distinct from it.
  While a turn is working its foreground Bash call is a shell too and is
  expected, so nothing shows then.
- It reads the same on the Mac workstation and on Linux hosts.
- A remote host whose `claude-sessions` predates the field lists as
  today, with no label.

**Key interfaces:**
- The session record `claude-sessions` emits, and the binary's local
  reader that must equal it (the shipped comparison checks this)
- The typed `Session` the renderer gets, beside `subagents`
- The entry's status line in the frames renderer. "background" there
  already means an entry with no pane (a background job), so the label
  and the field avoid that word.

**Acceptance criteria:**
- [x] A session with a `run_in_background` Bash command still running
      lists with `shells` of 1 or more in `claude-sessions`, and 0 once
      it ends
- [x] The binary's local sessions still equal `claude-sessions`' output,
      by the shipped comparison, with the field present in both
- [x] A frames test: an idle entry with `shells` above 0 shows the label,
      and a working one or one with 0 does not
- [x] A remote host's output without the field renders as today
- [x] **Maintainer:** The Maintainer starts a background dev server in a session on the
      Mac and on linux-ws, lets the turn end, and sees the label on the
      idle entry; then stops the server and sees it go

**Out of scope:**
- Naming the command in the entry; a count only
- Signalling a background command's end, or its exit status
- Counting the processes those shells start
- Telling a subagent's foreground Bash call from a background shell;
  under an idle session with subagents running, both count
- Any change to the hooks or the state file

**For the Maintainer:**
- Both readers match `<shell> -c source …/shell-snapshots/…` with any
  shell, not bash alone, since the Mac's Claude Code may run zsh. Only
  bash was measured, on linux-ws; the Mac run in the last criterion
  settles it, and an entry there showing no `$N` with a server running
  points here first.
- `claude-sessions` hands jq each session's side data as a separate map
  (`repos`, `shells`, and the subagent counts as named arguments), each
  built by its own pass. One `{sid: {repo, shells, subagents}}` object
  built in the loop would replace them, and touches the existing `repos`
  plumbing, so it is left for a decision.
