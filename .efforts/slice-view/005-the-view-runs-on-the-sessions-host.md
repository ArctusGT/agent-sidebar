## The view runs on the session's host

**Category:** enhancement
**Summary:** With an agent session of another host on show, the frame's `M-v` runs `slice-view` on that host over ssh, on the session's repo, so its slices, worktrees and history are read where they live
**Status:** ready-for-human
**blocked-by:** [slice-view/004-the-key-follows-the-agent-session-on-show]

**Current behavior:**
After `slice-view/004`, `M-v` on a session of another host refuses,
naming the host: the view reads only the host it runs on, and the repo
is on the other one. `install.sh host` does not link the kit's
`slice-view`, and a host may lack the view's tools: remote-1's fzf is
0.58, below the view's 0.74 (measured by `install.sh workstation`
there).

**Desired behavior:**
- With a session of another host on show, the float runs the view on
  that host over ssh (`ssh -t HOST slice-view REPO`, reached as the
  sidebar reaches the host), on the session's repo
- `install.sh host` links `~/.local/bin/slice-view` into the kit, as
  the workstation role does
- A host missing one of the view's tools shows the view's own message
  in the float, closed by a key
- Quitting the view closes the float, as on this host

**Key interfaces:**
- The sidebar's entry on show, its host and repo, as `slice-view/004`
  reads them
- `install.sh`'s host role, and the ssh the sidebar uses to reach a host
- `slice-view [PROJECT]`, from `slice-view/001`

**Acceptance criteria:**
- [ ] In the Mac's frame, `M-v` with an agent session on linux-ws on show
      opens the view on that session's repo, read on linux-ws
- [ ] `␣yy` in that view pastes on the Mac, and `enter` and `␣gg` open
      nvim and lazygit on linux-ws
- [ ] On a host missing one of the view's tools, the float shows the
      view's message naming it, and a key closes it
- [x] `install.sh host` links `slice-view`, and a second run changes
      nothing, by `checks/install.sh`

**Out of scope:**
- Reading a host's slices from the workstation without ssh-ing in
- Installing the view's tools on a host, remote-1's fzf among them
- Anything the view itself shows: `slice-view/001`

**For the Maintainer:**
- `␣yy` and `␣yp` run `tmux load-buffer -w` on the session's host, outside
  any tmux, so the text goes to that host's tmux server and its OSC 52 to
  the client tmux takes as current, the one active last. It reaches the Mac
  only where that is the Mac's `ssh-tmux` relay; linux-ws's server held two
  clients when checked (`tmux list-clients`). If criterion 2 fails there,
  the fix is in the kit's view (where its yank sends the text), beyond
  this slice
