## Spec follows 006

**Category:** bug
**Summary:** The strata spec still describes where the pi extension goes as it stood before 006
**Status:** ready-for-closure

**Current behavior:**
The spec's "Behaviour to build" says `install.sh` puts the pi extension where
`pi` is on the PATH. Since 006, `install.sh host` also counts a `pi` in
`~/.local/bin`, as `push` already did. The spec also says nothing about links:
006 made a linked pi extension leave the whole host untouched by `push`,
whether or not pi is found there. That rule came from 006's own criteria,
drafted by the Agent, and the spec never took it up.

**Desired behavior:**
The spec states where the extension is put (on the PATH or in
`~/.local/bin`) and, where the Maintainer accepts it, the link rule. Where the
Maintainer rejects the link rule, the code is brought back to the spec
instead, in a slice of its own.

**Key interfaces:**
- The spec's paragraph on the pi extension and where `install.sh` and `push`
  put it

**Acceptance criteria:**
- [x] The Maintainer decides whether the link rule belongs in the spec
      (validated by: maintainer)
- [x] The spec's description of where the extension goes matches
      `install.sh --help` and `claude-sidebar push --help` (validated by: maintainer)

**Out of scope:**
- Any change to `install.sh` or `push`
