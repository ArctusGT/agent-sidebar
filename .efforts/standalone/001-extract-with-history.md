## Extract the sidebar with its history

**Category:** enhancement
**Summary:** This repo takes the sidebar's code and docs from dotfiles together with the commit history that built them, laid out as this repo's own, while dotfiles keeps running its copy unchanged until it switches over
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
The sidebar lives in the Maintainer's dotfiles: the loop's crate with its
checks, eight scripts in the `bin` stow package (`claude-sidebar`,
`claude-sessions`, `claude-session-state`, `claude-statusline`,
`claude-tmux-status`, `tmux-frame`, `tmux-mirror`, `ssh-tmux`), the frame's
tmux config in the `tmux` stow package, the sidebar's sections of the
dotfiles Readme, and the `multi-host-agents` effort. Most of dotfiles'
history is this work, measured as 317 of 383 commits. This repo holds only
the kit, its links, and copies of `multi-host-agents` 034 and 035.

**Desired behavior:**
- The history of each of those files, including names they had earlier
  (`claude-tmux-bell` and a `mouse.sh` check among them), is carried in this
  repo's history and merged into the commits already here
- The layout is this repo's own rather than a mirror of `$HOME`: the crate
  in a directory of its own, the scripts in one directory, the frame's tmux
  config beside the rest of the tmux files. Putting things in place on a
  host is install's job
- The `multi-host-agents` effort's history comes along, so `new-slice`
  numbers past the highest dotfiles handed out (038), and the copies of
  034 and 035 are the same files that history holds
- The sidebar's sections of the dotfiles Readme become this repo's README,
  in the shape of the kit's readme standard. Its keys and hooks are
  described as what a host's configuration has to wire in; the
  configuration itself stays in dotfiles, as tmux's and Claude Code's do
- The checks find the scripts and the binary in this repo's layout; none
  names dotfiles' layout
- The scripts still call each other, and the frame still reads its config,
  at the installed paths they use today; nothing installed on any host
  changes
- Left behind in dotfiles: the `tokyonight` effort, `claude-git-guard`,
  `sesh-pick` and `espidf-index`
- dotfiles is read and never written

**Key interfaces:**
- dotfiles' git history, read from a scratch clone; `git-filter-repo` is
  not installed on the Omarchy workstation (Arch packages it as
  `git-filter-repo`)
- The checks' discovery of the repo root, and their `SIDEBAR` and `BINARY`
  overrides
- `cargo build` and `cargo test` for the crate

**Acceptance criteria:**
- [x] `git log --follow` on `claude-sidebar` and on the crate's `main.rs`
      each reaches that file's first commit in dotfiles
- [x] `.agents/bin/new-slice multi-host-agents probe` prints 039; the
      probe file is deleted afterwards
- [x] `cargo test` passes for the crate from a clean clone of this repo
- [x] Every shipped check answers `--help`, and the sessions comparison
      runs against this repo's `claude-sessions` and a binary built here
- [x] `git grep 'bin/.local/bin'` finds nothing in this repo outside
      this slice
- [x] Nothing in this slice writes to dotfiles: its working tree stays
      clean and its HEAD before the extraction is an ancestor of its HEAD
      after (`git merge-base --is-ancestor`)

**Out of scope:**
- Putting anything in place on a host (002)
- The tmux bindings and the Claude hooks and status line, which are
  configuration and stay in dotfiles
- Removing anything from dotfiles (003)
- Renaming commands or changing what any script does
- Creating this repo's remote

## Comments

Left for the Maintainer after review:

- 039 holds only while the local branch `worktree-036-sidebar-mouse`
  exists, since main's history reaches 035 and `new-slice` reads
  `git log --all`. Push it with the remote, or `new-slice` will hand out
  036 again in a clone of main
- `checks/lib.sh`'s `scratch()` still uses BSD `mktemp -d -t x`, so the
  checks except `compare-sessions.sh` and `compare-rows.py` stay Mac-only,
  with `e2e.sh`'s BSD `stat`; for 004
- The checks sit inside the crate but drive `bin/` too, finding the repo
  as the crate's parent. Moving `checks/` to the root is possible, and
  low value
- The README's install-path table becomes a second copy of the install
  script once 002 exists; replace it with the install command then
- The README's hook table and tmux wiring list mirror config held in
  dotfiles, with nothing here to falsify them
- `README.md`'s history is dotfiles' whole Readme history, so old
  revisions still mention stow, `espidf-index` and TokyoNight
- 19519a6's message says `lib.sh` is Mac-only through BSD `stat`; it is
  through `mktemp`, and 25899d8 says so
