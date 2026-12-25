## The command is ask-strata

**Category:** bug
**Summary:** The command that hands a file question to Strata is named `strata`, which another program already uses on linux-ws, so the skill there would run that program with the file's path
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
The command is `strata PATH QUESTION`, installed as `~/.local/bin/strata`
by `install.sh` and `push`. On linux-ws, `~/.local/bin/strata` is already a
link to `~/.local/share/strata/terminal/current/bin/strata`, a separate
program, measured by the Maintainer with `ls -l`. Where both are present,
the `strata` skill runs whichever `strata` comes first on the PATH, and the
other program's handling of a file path is unknown.

**Desired behavior:**
- The command is named `ask-strata`, in `bin/`, `host-side`, `install.sh`,
  `push`, the skill, the checks, the README and the spec
- The skill keeps its name, `strata`, and tells Claude to run `ask-strata`
- `install.sh` and `push` never touch a `strata` on a host, such as
  linux-ws's; a `strata` an earlier run of this repo left behind stays
  until the Maintainer removes it, and only runs the earlier command
- A path or name that means the Strata model or provider, rather than the
  command, is unchanged

**Key interfaces:**
- `host-side`, which lists what `install.sh host` links and `push` copies
- `install.sh`, which links into `~/.local/bin` from the clone
- `claude-sidebar push`, which copies to a remote host
- `skills/strata/SKILL.md`

**Acceptance criteria:**
- [x] `ask-strata --help` and the stub-pi cases in `checks/strata.sh` pass
      under the new name (validated by: test)
- [x] `install.sh` in a scratch home links `ask-strata` and leaves a
      `strata` link pointing elsewhere untouched (validated by: test)
- [x] `push` to a stub host copies `ask-strata` and leaves a `strata` there
      untouched (validated by: test)
- [x] The skill names `ask-strata` and no `strata` command (validated by:
      test)
- [x] **Maintainer:** On linux-ws, after pulling and running `install.sh`,
      `command -v ask-strata` finds this repo's command and
      `~/.local/bin/strata` still points into `~/.local/share/strata/`

**Out of scope:**
- What linux-ws's own `strata` program does
- Removing a `strata` an earlier install or push left
- Renaming the effort, the skill or the provider
