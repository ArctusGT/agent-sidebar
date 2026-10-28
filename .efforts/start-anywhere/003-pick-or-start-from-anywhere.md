## Pick or start from anywhere

**Category:** enhancement
**Summary:** `M-Space` in the frame opens a picker in a float from any pane listing every host's sessions and git repos; a pick jumps to the session or starts one, a typed directory that does not exist yet is made on its host and started in, and `! COMMAND` runs a command in the float in the picked item's directory
**Status:** ready-for-closure
**blocked-by:** [start-anywhere/002-new-session-in-a-repo-on-any-host]

**Current behavior:**
`alt-n` and `alt-o` start a session from the sidebar's fzf, on the host
whose heading or entry the cursor is on, so reaching another host means
moving into the sidebar and onto that host first. The Maintainer finds
this works but is bad form. dotfiles' `sesh-pick`, on `prefix f` in a
popup, works from any pane and lists running sessions with repos, but
only this host's. Neither starts a session in a directory that does not
exist yet. `M-Space` in the frame opens `slice-view`, which is no longer
wanted (slice-view/001 closed undelivered).

**Desired behavior:**
- `M-Space` in the frame opens the picker in a float over the pane it is
  pressed in, as `sesh-pick` opens in a popup, wherever focus is in the
  frame, with no host chosen first
- The picker lists every host the sidebar lists: each host's sessions and
  its repos (`~` first), each item marked with its host's heading
- Picking a session shows it in the right pane, as a jump does; picking a
  repo or `~` starts a new session there, as `alt-o` does
- Text typed that matches no item, written as `HEADING:PATH` or as a
  path for this host, starts a session in that directory on that host,
  making it and its parents first if missing. "Matches" is fzf's own
  fuzzy match over the items, so a new directory name that fuzzy-matches
  an existing item opens that item instead; type a name matching nothing
  to make one
- A host that does not answer is marked unreachable in the picker and
  does not hold up the other hosts' items; picking anything on it reports
  in tmux's message line and opens nothing
- Text typed as `! COMMAND` runs COMMAND in the float itself, in the
  directory of the item under the cursor (a repo, a session's directory,
  or `~`) on that item's host; the float closes when COMMAND exits
- Esc opens nothing
- `M-Space` no longer opens `slice-view`: the `slice-view` action and
  `claude-sidebar slice-view` are gone
- `alt-n` and `alt-o` in the sidebar keep working

**Key interfaces:**
- The frame's key, `M-Space` by default, an action in the keybindings
  file, taking the place of `slice-view`'s
- A host's listing of its sessions and repos for the picker, from the
  rows the loop already gathers and the host's `repos`
- The host-side start in a directory, which makes a missing one
- How a typed new directory names its host

**Acceptance criteria:**
- [x] From the frame's right pane, with focus in any window, the key
      opens the picker listing the Mac's and remote-1's sessions and repos,
      each marked with its host
- [x] The keybindings file names no `slice-view` action, and
      `claude-sidebar slice-view` is not a command
- [x] Picking a remote-1 session from it shows that session in the right
      pane through remote-1's relay
- [x] Picking a repo on either host starts a session there, grouped under
      that repo in the sidebar
- [x] Typing a directory that does not exist, on remote-1 and on the Mac,
      makes it and starts a session in it, listed in the sidebar
- [x] Typing `! pwd` with the cursor on a repo, on the Mac and on remote-1,
      shows that repo's directory in the float, which closes when it exits
- [x] With remote-1 unreachable, the picker opens with the Mac's items and
      remote-1 marked unreachable within ssh's ConnectTimeout, and picking
      or typing for remote-1 opens nothing anywhere

**Out of scope:**
- Cloning a repo into a new directory
- Removing `sesh-pick` or its `prefix f` binding from dotfiles
- A popup in a plain tmux client outside the frame
- Killing sessions from the picker
