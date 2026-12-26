## Agent sessions show in the sidebar

**Category:** enhancement
**Summary:** a Claude session the Maintainer starts as an unprivileged account through `claude-agent` is listed, jumped to and started from the sidebar like their own, read from outside the session, so nothing that account writes is parsed by the sidebar
**Status:** ready-for-human
**blocked-by:** []

**Current behavior:**
On remote-1 the Maintainer starts Claude Code as the local account `agent` with
`claude-agent <directory>`, from their own login in a tmux pane. The launcher
runs `sudo --set-home --user=agent -- bash -c 'cd "$1" && shift && exec
/usr/local/bin/claude "$@"' bash <directory>`, so the pane's foreground
process is a root-owned `sudo` and the `claude` under it belongs to `agent`.

The sidebar lists none of these sessions:

- tmux reports the pane's current command as `sudo`, not `claude`, so the pane
  is not taken as running Claude Code
- the `agent` session runs none of the sidebar's hooks or status line: its
  settings come from a managed file holding only `env` and `model`, it cannot
  read the scripts in the Maintainer's home, and a state file it wrote would
  land in its own home
- the picker and the hotkeys start `claude`, so a repo of `agent`'s, under
  `/home/agent/`, would start a session as the Maintainer

Claude Code's pane title does pass through `sudo`: an `agent` pane's title
reads `✳ <session name>`, as the Maintainer's own do.

**Desired behavior:**
A pane whose foreground `sudo` runs `claude` as another account is a session
entry, under this host, like the Maintainer's own:

- its state comes from the pane title's glyph: `✳` idle, `◐` or `◑` working
- its name is the pane title with the glyph taken off
- its repo is the directory named in the launcher's `sudo` argument list,
  where it started, which any user can read, unlike the session's cwd
- it carries the account's name, so the list tells it apart from a session
  of the Maintainer's
- what the sidebar cannot know from outside (context use, cost, subagents,
  shells, session id) is shown as absent, not guessed

A jump, M-w and the frame's up and down treat it as any pane entry.

Starting a session, from the picker or from a hotkey's repo, in a directory
under another account's home goes through `claude-agent` where that launcher
is on the PATH, and is refused with a message in tmux's line where it is not.

The sidebar reads nothing the other account writes: no state file, transcript
or record of its Claude Code. The boundary is that the account cannot write
anything the Maintainer's tools parse. The pane title is the one exception,
and it is shown as text, never used as a path, a pane or a command.

**Key interfaces:**
- The host's session gather, in both the loop's `sessions` and
  `crustasium-sessions`, which hold the same rules
- The pane list both read from tmux, which gains the process tree under a
  pane's foreground `sudo`
- The entry shape the list draws, which gains the account an entry runs as
- The picker's and `start`'s choice of launcher for a directory

**Acceptance criteria:**
- [x] A pane running `claude-agent <dir>` is listed under this host, with the
      title's name, `<dir>`'s repo and the account's name, in both
      `crustasium rows` and `crustasium-sessions`
- [x] The entry is idle under `✳` and working under `◐` or `◑`, in a check
      that sets a pane's title
- [x] A pane whose `sudo` runs anything but `claude` is not listed
- [x] Starting in a directory under `/home/agent/` runs `claude-agent`, and
      with no `claude-agent` on the PATH it is refused with a message
- [x] The README says how an other-account session is found, and what its
      entry cannot show
- [x] Whether Claude Code's title marks a session waiting on a permission
      prompt or a question is reported to the Maintainer, with how it was
      observed
- [ ] **Maintainer:** on remote-1, a session started with `claude-agent
      /home/agent/platform-infra` shows in the sidebar, goes working on a
      prompt and idle when the turn ends, and a jump reaches its pane
- [ ] **Maintainer:** a hotkey pinned to an `agent` repo starts a new session
      there as `agent`

**Out of scope:**
- Hooks or a status line for the other account, and any state it writes for
  the sidebar to read
- Giving the other account any reach to the Maintainer's tmux server
- The waiting state and the unseen marker for these sessions, beyond
  reporting whether the title could carry the first
- Listing the other account's repos in the picker: its home lists nothing to
  the Maintainer
- Sessions run as another account on remote hosts

**Open for the Maintainer:**
- Whether Claude Code's title carries `◐`/`◑` while working: on 2.1.335 on the
  Mac it stayed `✳` mid-turn, and also while a permission prompt waited, so the
  title marks no waiting. A sample of an agent pane on remote-1 decides the
  working half of the first **Maintainer:** criterion.
- The entry carries a made-up id, `sudo:<pane>`, where the slice says the
  session id is shown as absent, not guessed.
- Inside a `bash -c` script, `exec claude` counts anywhere, not only in the
  launcher's exact shape: `bash -c 'tail -f /x; exec claude'` as `agent` is
  listed.
- "Another account's home" is any sibling of `$HOME`, so `/Users/Shared/x` on
  the Mac also goes through `claude-agent`.
- Round-3 nits not taken: README line length near the id sentence, the
  README's wording looser than the code, the compare-sessions.sh header
  enumerating the fixtures, the null guard for an empty sudo command, and the
  removed missing-state-directory comment.
