## Image paste from an Omarchy workstation

**Category:** enhancement
**Summary:** The workstation listener that `ssh-tmux` runs for image paste also answers on an Omarchy workstation, reading the Wayland clipboard, so a screenshot taken there pastes with Ctrl+V into Claude Code on a remote host
**Status:** ready-for-human
**blocked-by:** [remote-clipboard/001-image-paste-from-the-workstation]

**Current behavior:**
After 001, `ssh-tmux` runs a listener that reads the Mac's clipboard and
answers the remote host's `xclip` stand-in. On the Omarchy workstation,
measured: `wl-paste` and `wl-copy` come from wl-clipboard 2.3.0, and
Omarchy's `Print` screenshot puts the image on the clipboard with `wl-copy
--type image/png`, as well as saving it to a file.

**Desired behavior:**
- On a Linux workstation under Wayland, the listener answers each request
  with `wl-paste --type image/png` when the clipboard offers `image/png`,
  and with nothing otherwise, the answer the stand-in already expects
- The listener finds the Wayland session when `ssh-tmux` runs inside a
  tmux server, including the frame's, and answers nothing rather than
  failing when there is none
- The Mac's listener and the remote side are unchanged

**Key interfaces:**
- The listener's request and answer, as 001 settled them
- `wl-paste --type image/png`, whose failure is answered 404
- `WAYLAND_DISPLAY` and `XDG_RUNTIME_DIR` as a tmux server's panes see
  them

**Acceptance criteria:**
- [x] On the Omarchy workstation, a screenshot with `Print`, then Ctrl+V in
      Claude Code on remote-1 inside `ssh-tmux`, attaches the image
- [x] The same from an `ssh-tmux` window inside the frame
- [ ] With text on the clipboard, Ctrl+V there still reports no image, and
      the terminal's paste still pastes the text
- [ ] With no Wayland display to be found (none in the listener's
      environment and none on an attached client of its tmux server), Ctrl+V
      reports no image and `ssh-tmux` stays connected

**Out of scope:**
- X11 sessions
- Linux workstations other than Omarchy
- Copying images from a remote host to the workstation
