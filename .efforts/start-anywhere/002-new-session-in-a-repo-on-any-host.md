## New session in a repo on any host

**Category:** enhancement
**Summary:** From the sidebar, the Maintainer picks a git repo on this host or on any listed host and starts a new Claude session there, joining that repo's tmux session and its group in the sidebar
**Status:** ready-for-closure
**blocked-by:** [start-anywhere/001-new-session-in-home-on-any-host]

**Current behavior:**
`sesh-pick`, in dotfiles, lists the git repos under three roots of the
local home directory and connects to a tmux session for the one picked; it
knows nothing of other hosts' repos. The sidebar starts sessions only in a
host's home directory (001).

**Desired behavior:**
- A key in the sidebar opens a picker of the git repos under the home
  directory of the host the cursor is on, found by that host and listed as
  paths from `~`, with `~` itself first
- Picking one starts a new session as 001 does, in the repo's tmux session
  by the same naming rule, so a repo's subdirectories and worktrees share
  it; the session joins the repo's group in the sidebar
- The listing on a remote host rides the sidebar's existing ssh connection
  to it, and the `host` install provides whatever the host runs to list
  its repos
- Repos are found to a bounded depth with hidden directories skipped, so a
  home directory with large trees still lists promptly

**Key interfaces:**
- The picker's key, `alt-o`, bound in `bin/claude-sidebar` beside `alt-p`'s
  pin until standalone/005's keybindings file moves it
- The host-side listing installed by the `host` role, and its output shape
- The tmux session naming rule shared with `attach` and 001

**Acceptance criteria:**
- [x] On the local host, the picker lists the repos `sesh-pick` lists
      under its three roots, among others, and picking one opens a session
      there that the sidebar groups under that repo
- [x] From the Mac, the picker lists remote-1's repos, and picking one opens
      a session on remote-1 shown in the right pane
- [x] Picking a repo whose tmux session exists adds a window to it rather
      than a second session
- [x] The picker shows a host's repos within two seconds over a warm
      connection, measured on remote-1

**Out of scope:**
- Cloning a repo that is not yet on the host
- Directories that are not git repos, other than `~`
- Removing `sesh-pick` from dotfiles

## Comments

- `start_on` and `repos_on` share one shape, run a subcommand here or over
  ssh as `claude-sidebar X`; a helper for it waits for a third use.
- `repos` stops at each `.git` but still walks each repo's working tree
  (`node_modules`, `target`) to its depth bound. Left as it is unless the
  remote-1 timing (criterion 4) misses 2s.
- standalone/005's "Current behavior" lists `alt-p` but not 001's `alt-n`
  or this slice's `alt-o`.
- On the Mac, `repos` walks `~/Library`, which is not hidden, to its
  depth bound, and may prompt for access to Desktop, Documents or Photos.
  Left until the Mac's own listing is timed.
- `sesh-pick` lists repos under hidden directories (`fd -H`), which this
  slice skips; criterion 1 holds while no repo sits under one.
- `start` also takes an absolute path, which nothing passes yet.
- `alt-n` now runs `claude-sidebar start` on a remote, so a host's checkout
  older than this slice loses `alt-n` as well as `alt-o` until pulled.
