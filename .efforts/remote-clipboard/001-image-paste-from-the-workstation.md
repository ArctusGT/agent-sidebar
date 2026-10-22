## Image paste from the workstation

**Category:** enhancement
**Summary:** A screenshot on the Mac's clipboard pastes with Ctrl+V into Claude Code on a remote host reached through `ssh-tmux`, by a stand-in for `xclip` that the `host` install provides and that fetches the image back over `ssh-tmux`'s connection; text paste is unchanged
**Status:** ready-for-closure
**blocked-by:** [standalone/002-install-by-host-role]

**Current behavior:**
Measured on remote-1 with Claude Code 2.1.304, from `strings` on its binary:
on Linux, Ctrl+V checks for an image and then saves it with these commands:

    xclip -selection clipboard -t TARGETS -o 2>/dev/null | grep -E "image/(png|jpeg|jpg|gif|webp|bmp)" || wl-paste -l 2>/dev/null | grep -E "image/(png|jpeg|jpg|gif|webp|bmp)"
    xclip -selection clipboard -t image/png -o > <tmp> 2>/dev/null || wl-paste --type image/png > <tmp> 2>/dev/null || xclip -selection clipboard -t image/bmp -o > <tmp> 2>/dev/null || wl-paste --type image/bmp > <tmp>

remote-1 has no `xclip`, `xsel` or `wl-paste`, and `DISPLAY` and
`WAYLAND_DISPLAY` are both empty, so the check fails with "No image found
in clipboard. You're SSH'd; try scp?". Text paste does not touch the
host's clipboard: the terminal types it through the ssh connection.
`ssh-tmux` loops one `ssh -t` per connection and reconnects after a drop,
with no forwards.

**Desired behavior:**
- The `host` install provides a stand-in `xclip` that answers only the two
  calls above: `-selection clipboard -t TARGETS -o` prints `image/png`
  when the workstation holds an image, and `-selection clipboard -t
  image/png -o` writes its PNG bytes; otherwise, and for any other
  arguments, it exits 1 with no output, as a missing `xclip` does today.
  The `workstation` install provides it too, as a workstation is also a
  host another workstation reaches (the Mac reaching linux-ws). With no
  socket it exits 1, so Claude Code there falls through to `wl-paste`
- It fetches the image through a unix socket on the host that `ssh-tmux`
  forwards back to the workstation; a missing or dead socket is a quiet
  exit 1
- `ssh-tmux` adds that reverse forward to each connection it makes, so
  that a reconnect rebinds the socket, and runs the workstation's listener
  for as long as it runs: each request is answered with the clipboard's
  image as PNG, or nothing when it holds none. On the Mac that is
  `pngpaste -` where installed, else `osascript` reading `«class PNGf»`
- Rebinding a stale socket needs `StreamLocalBindUnlink yes` in the host's
  sshd config. Where it is unset, `ssh-tmux` removes the stale socket on
  the host before connecting, or the sshd line is a Maintainer step
  needing root, whichever measurement on remote-1 shows is needed
- A plain `ssh` to the host gets no forward, and Ctrl+V behaves as today

**Key interfaces:**
- The two `xclip` invocations above, which are Claude Code's and may change
  with its version
- `ssh-tmux`'s ssh options, and the socket paths on both ends
- The `host` and `workstation` install roles
- Whichever of `curl --unix-socket` or `nc -U` the host has

**Acceptance criteria:**
- [x] On the Mac, a screenshot to the clipboard (Cmd+Ctrl+Shift+4), then
      Ctrl+V in Claude Code on remote-1 inside `ssh-tmux`, attaches the image
- [x] With text on the Mac's clipboard, Ctrl+V there still reports no image,
      and Cmd+V still pastes the text
- [x] After `ssh-tmux` reconnects (its ssh killed and left to loop), image
      paste works again with nothing done by hand
- [x] The stand-in answers `--help` with its header, per the kit's scripts
      rule, and exits 1 for any call but the two image calls
- [x] nvim on remote-1 still reports no clipboard tool in `:checkhealth
      provider`
- [x] On the Mac, Ctrl+V in Claude Code on linux-ws inside `ssh-tmux`
      attaches the image, as on remote-1
- [x] On linux-ws with no relay from the Mac connected, Ctrl+V in a local
      Claude Code, in a fresh Ghostty and in the frame, still pastes a
      `Print` screenshot through `wl-paste`

**Out of scope:**
- Copying images from a remote host to the workstation
- Remote hosts with a real X or Wayland clipboard
- An Omarchy workstation's listener, which would read its clipboard with
  `wl-paste`
- Any scp or file-path workaround
