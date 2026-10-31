## Push the host side to a host

**Category:** enhancement
**Summary:** The workstation puts the sidebar's host side on a remote host over ssh, from its checkout's last commit, so a host needs no checkout of this repo, no `install.sh host` run by hand, and no loop built there
**Status:** ready-for-human
**blocked-by:**

**Current behavior:**
A remote host lists sessions only once someone has cloned this repo on it
and run `install.sh host`, which links its scripts into `~/.local/bin` and
builds the loop there with the host's cargo. A host added by `:connect`
lists with no sessions, and the picker marks it unreachable because its
repo scan finds no `claude-sidebar` to run.

On a remote host the gather runs only `claude-sessions` (`gather.rs`'s
`REMOTE_COMMAND`) and the picker `claude-sidebar repos`; the one thing
there that needs the loop is `claude-sidebar attach`, which reads the
sessions through `claude-sidebar-loop sessions`, a reader
`compare-sessions.sh` holds byte for byte to `claude-sessions`.

**Desired behavior:**
- `claude-sidebar attach` reads the sessions through `claude-sessions`, so
  a host needs no loop; `install.sh host` stops building it, and no push
  builds or copies it
- `claude-sidebar push HOST` (HOST an `ssh` from the hosts file) copies
  the host side from the workstation checkout's `HEAD` (`git archive`),
  never its working tree, to HOST over the sidebar's ssh master:
  `claude-sessions`, `claude-session-state`, `claude-statusline`,
  `claude-tmux-status`, `claude-sidebar`, and the xclip stand-in
- `push` names each host-side file whose working tree differs from
  `HEAD`, as not pushed
- On HOST the scripts land in `~/.local/bin` as files, each replaced whole
  (written beside and renamed), so a hook running mid-push runs the old
  script or the new, never half of one; the paths are fixed, as 045 needs
- The xclip stand-in lands only where HOST has no real `xclip` on its
  PATH, and `push`'s report says which
- HOST also gets a record of what was pushed: a stamp, a hash of all the
  checkout's host-side files at `HEAD` whatever HOST took, so it is the
  same on every host pushed from one commit; and that commit
- A prerequisite HOST lacks (jq, bash 5, tmux, curl) is named, and the
  scripts still land; a host with no `claude` on its PATH is named so
- A host whose `~/.local/bin` entries are links into a checkout of its own
  is left untouched, and `push` says so
- `:connect` pushes to the host it adds, in the background, after
  appending it to the hosts file; it ends with a one-line tmux message
  (`iot-1: pushed`, `iot-1: pushed, missing jq`), and the full report
  goes to `${TMPDIR:-/tmp}/claude-sidebar.log`
- What was pushed stays when a host leaves the hosts file; `push --help`
  lists what a push puts on a host, for taking it off by hand

**Key interfaces:**
- `claude-sidebar push HOST`, with `--help`
- `claude-sidebar attach`'s reader
- The ssh options and master `claude-sidebar` and the loop share
- `install.sh host`'s list of what a host gets, which `push` must match
  rather than copy

**Acceptance criteria:**
- [x] `attach` opens a background session's pane with no
      `claude-sidebar-loop` on the host, and `install.sh host` no longer
      builds the loop
- [x] `push` to a host with nothing installed leaves the host side in
      `~/.local/bin`, and the sidebar lists the host's sessions from the
      next gather
- [x] A host-side file changed but not committed is not pushed, and
      `push` names it
- [x] A second `push` from the same commit changes nothing on the host
- [x] The stamp is the same across two hosts pushed from one commit, one
      with a real `xclip` and one without, and changes when a host-side
      file does; the commit is recorded beside it
- [x] The stand-in lands on a host with no `xclip` and not on one with
      it, and the report says which
- [x] A missing prerequisite is named, and the scripts still land
- [x] A host installed with `install.sh host` from its own checkout is
      left as it was
- [x] `:connect` pushes to the host it adds and reports in tmux's message
      line and the log
- [ ] **Maintainer:** From the Mac, `:connect iot-1` (or a push to it)
      leaves iot-1 listing its sessions and its repos in the picker

**Out of scope:**
- Writing Claude Code's hooks on the host (045)
- Pushing on its own when a host's version differs (046)
- Installing Claude Code, or a host's prerequisites
- An `unpush`; taking the host side off a host is by hand
- A guard for accounts shared with other people: every account pushed to
  is the Maintainer's alone
- The workstation's own install, which stays `install.sh workstation`
