## A linked extension leaves the host alone

**Category:** bug
**Summary:** `push` leaves a host untouched where one of its scripts or skills is a link into the host's own checkout, but where only the pi extension is a link it skips that file and pushes the rest; and `install.sh` and `push` look for pi in different places
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
`push` checks every script and every file under `~/` it is about to put for a
link, which `install.sh host` makes, and where it finds one it leaves the whole
host untouched. Files in `host-side` that need a command, such as the pi
extension, are staged apart and are left out of that check: a linked extension
is only skipped by itself ("~/... is a link, left as it is") and the rest of the
host is still pushed. The README says a host where the extension is a link is
left untouched.

`push` puts a file that needs a command where that command is on the host's
PATH or in `~/.local/bin`; `install.sh` links it only where the command is on
the PATH.

**Desired behavior:**
- A host where the pi extension is a link is left untouched by `push`, as one
  with a linked script or skill is, whether or not pi is found there
- `install.sh` links a file that needs a command where that command is on the
  PATH or in `~/.local/bin`, as `push` puts it

**Key interfaces:**
- `push_remote_script` in `bin/claude-sidebar`: the `linked` check and the
  `needs/` loop
- `install.sh`'s `host-side` loop, its third word (`only_with`)
- `host-side`'s header, which says where a needed command is looked for

**Acceptance criteria:**
- [x] `push` to a stub host whose `~/.pi/agent/extensions/agent-sidebar.ts`
      is a link reports the host left untouched and changes none of its
      files (validated by: test)
- [x] `install.sh host` in a scratch home with `pi` only in `~/.local/bin`
      links the pi extension (validated by: test)

**Note for the Maintainer:** `checks/push.sh`'s stub ssh writes `PATH=\$path`
unquoted, so the check fails 61 cases under a PATH entry containing a space.
It predates this slice and is not fixed here.

**Out of scope:**
- Asking before replacing a pushed host's files, or checking the host's
  version on connect
