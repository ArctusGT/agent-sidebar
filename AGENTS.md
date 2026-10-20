@.agents/AGENTS.md

# agent-sidebar

The Claude sessions sidebar: a tmux frame with a sidebar listing every Claude
session on this host and on each remote host it reaches, the Claude Code hooks
that record each session's state, and the Rust loop that gathers and renders
them. It moved here from the Maintainer's dotfiles so that it is kept working
on every host by itself, and dotfiles is left holding only configuration.

It runs on three kinds of host, and a change has to work on all of them:
- the Mac workstation, where tmux is configured with Oh my tmux!
- a Linux workstation running Omarchy, kept on Omarchy's own tmux
  configuration
- remote Linux hosts such as remote-1, which only run the hook side and answer
  the workstation's `claude-sessions`

remote-1 runs tmux 3.8 built into `~/.local/opt` and linked as
`~/.local/bin/tmux`; EL10's own `/usr/bin/tmux` (reports `next-3.4`) is still
installed and aborts on any `capture-pane`, taking every session with it. So
never reach tmux on remote-1 through a shell whose PATH lacks `~/.local/bin`
(root, `sudo`, `env -i`), and prefer `display -p` or `list-windows -F` for
reading state.

Most rules under `.claude/rules/` and every skill under `.claude/skills/` are
symlinks into `.agents/`, the shared kit. Editing one edits the kit and changes
every project that links it. To change a rule for this repo only, replace the
symlink with a real file.

Neither `find` nor `grep -r` descends into them. Both report only the few real
files and no error, so a search reads as a clean answer when it has seen almost
nothing. Use `find -L` and `grep -R`.

Project-specific, and safe to edit in place: `AGENTS.md`,
`.claude/settings.json`, `.gitignore` and everything outside `.agents/`,
`.claude/` and `docs/agents/`.
