## Push the host side to a host

**Category:** enhancement
**Summary:** The workstation puts the sidebar's host side on a remote host over ssh, building the loop there, so a host needs no checkout of this repo and no `install.sh host` run by hand
**Status:** needs-triage
**blocked-by:**

**Current behavior:**
A remote host lists sessions only once someone has cloned this repo on it
and run `install.sh host`, which links its scripts into `~/.local/bin` and
builds the loop there. A host added by `:connect` lists with no sessions,
and the picker marks it unreachable because its repo scan finds no
`claude-sidebar` to run.

**Desired behavior:**
- `claude-sidebar push HOST` (HOST an `ssh` from the hosts file) copies the
  host side from the workstation's own checkout to HOST over the sidebar's
  ssh master: `claude-sessions`, `claude-session-state`,
  `claude-statusline`, `claude-tmux-status`, `claude-sidebar`, the xclip
  stand-in, and the loop's crate
- On HOST the scripts land in `~/.local/bin` as files, and the loop is
  built there with HOST's cargo and copied in beside them
- Each file is replaced whole (written beside and renamed), so a hook
  running mid-push runs the old script or the new, never half of one
- HOST also gets a record of what was pushed: a stamp, the same on every
  host given the same checkout, computed from the pushed files' contents
- A prerequisite HOST lacks (jq, bash 5, tmux, cargo 1.92, curl) is named,
  and the scripts still land; the loop, where cargo is missing, does not
- A host whose `~/.local/bin` entries are links into a checkout of its own
  is left untouched, and `push` says so
- `:connect` pushes to the host it adds, in the background, after
  appending it to the hosts file
- Claude Code itself is not installed: a host with no `claude` on its PATH
  is named so in `push`'s report

**Key interfaces:**
- `claude-sidebar push HOST`, with `--help`
- The ssh options and master `claude-sidebar` and the loop share
- `install.sh host`'s list of what a host gets, which `push` must match
  rather than copy

**Acceptance criteria:**
- [ ] `push` to a host with nothing installed leaves the host side in
      `~/.local/bin` and the loop built, and the sidebar lists the host's
      sessions from the next gather
- [ ] A second `push` with nothing changed changes nothing on the host
- [ ] The stamp is the same across two hosts pushed from one checkout, and
      changes when a pushed file does
- [ ] A missing prerequisite is named, and with no cargo the scripts land
      and the loop does not
- [ ] A host installed with `install.sh host` from its own checkout is
      left as it was
- [ ] `:connect` pushes to the host it adds
- [ ] **Maintainer:** From the Mac, `:connect iot-1` (or a push to it)
      leaves iot-1 listing its sessions and its repos in the picker

**Out of scope:**
- Writing Claude Code's hooks on the host (045)
- Pushing on its own when a host's version differs (046)
- Installing Claude Code, or a host's prerequisites
- The workstation's own install, which stays `install.sh workstation`
