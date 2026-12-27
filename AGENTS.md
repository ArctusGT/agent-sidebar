@.agents/AGENTS.md

# crustasium

The Claude sessions sidebar: a tmux frame with a sidebar listing every Claude
session on this host and on each remote host it reaches, the Claude Code hooks
that record each session's state, and the Rust loop that gathers and renders
them. It moved here from the Maintainer's dotfiles so that it is kept working
on every host by itself, and dotfiles is left holding only configuration.

It runs on three kinds of host, and a change has to work on all of them:
- the Mac workstation, where tmux is configured with Oh my tmux!
- a Linux workstation running Omarchy, kept on Omarchy's own tmux
  configuration
- remote Linux hosts, which only run the hook side and answer the
  workstation's `crustasium-sessions`

This project will be published, so tracked files name these roles and never a
real host: checks, fixtures and slices write `remote-1`, `rpi-1` and `iot-1`
for remote hosts, `linux-ws` for the Omarchy workstation and `ops` for an
account on a remote host. `CLAUDE.local.md` maps them to real names.
The GitHub account the project and its kit are published under is the one
real name tracked files hold: it is already in `.gitmodules` and in every
commit's author.

A remote host may carry a system tmux that aborts on `capture-pane`, taking
every session with it. Reach tmux there only through a PATH holding
`~/.local/bin`, never as root, `sudo` or `env -i`, and prefer `display -p` or
`list-windows -F` for reading state. `CLAUDE.local.md` says which host it is.

Most rules under `.claude/rules/` and every skill under `.claude/skills/` are
symlinks into `.agents/`, the shared kit. Editing one edits the kit and changes
every project that links it. To change a rule for this repo only, replace the
symlink with a real file.

Neither `find` nor `grep -r` descends into them. Both report only the few real
files and no error, so a search reads as a clean answer when it has seen almost
nothing. Use `find -L` and `grep -R`. From the main checkout, both then walk
every agent worktree's whole copy of the repo too, so leave
`.claude/worktrees` out as `.research` is:

    grep -R --exclude-dir=.research --exclude-dir=worktrees <pattern> .
    find -L . \( -path ./.research -o -path ./.claude/worktrees \) -prune -o <test> -print

## The checks

On the Mac, run the suite on the Linux workstation, with `dev/checks-on
linux-ws --against main`, in the background, as it takes several minutes. On
the Mac never run the whole suite, `decoy.sh` or `e2e.sh` locally, which can
hang its kernel. `dev/checks-on --help` says what it takes and reports.

## Worktrees

Agents work a slice in a worktree under `.claude/worktrees/`, which
`dev/worktree-create` makes as Claude Code's WorktreeCreate hook: from the
main checkout's HEAD, with `.agents` checked out.

Land an Agent's branch with `.agents/bin/land <branch>...` from the main checkout.
A merge made by hand there removes its worktree and
deletes the branch locally, through `dev/githooks/post-merge`, which
`install.sh` turns on in its checkout (`core.hooksPath`). A locked worktree, which
Claude Code holds for a live Agent, or one with uncommitted work, is kept.

Project-specific, and safe to edit in place: `AGENTS.md`,
`.claude/settings.json`, `.gitignore` and everything outside `.agents/`,
`.claude/` and `docs/agents/`.
