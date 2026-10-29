## Connect a host from the picker

**Category:** enhancement
**Summary:** A query starting with `:` in the `M-Space` picker is a command; `:connect` lists the `Host` entries of `~/.ssh/config` the sidebar does not list, and picking one adds it to the sidebar's hosts file so the sidebar gathers from it
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A host reaches the sidebar only by editing `~/.config/claude-sidebar/hosts.toml`
by hand, a `[[host]]` table with `name` and `ssh`. The picker reads typed
text as a filter, `HEADING:PATH` or a path, or `! COMMAND`; nothing in it
adds a host.

**Desired behavior:**
- A query starting with `:` is a command, not a filter or a path; `/…`
  stays a path and `HEADING:PATH` is unchanged, as its colon follows a
  heading
- `:connect` lists the `Host` aliases of `~/.ssh/config`, and the files it
  `Include`s, that are not already some host's `ssh` in the hosts file;
  wildcard patterns (`*`, `?`, `!`) are left out
- Picking one appends a `[[host]]` table to the hosts file with that alias
  as `ssh` and a `name` made from it with no `.` or `:`, then the sidebar
  lists the host under that heading from its next gather
- An unknown command after `:` reports in tmux's message line and changes
  nothing
- Esc in the `:connect` list adds nothing

**Key interfaces:**
- The picker's dispatch on the query's first character, beside `!`
- Reading `~/.ssh/config` and its `Include`s for `Host` aliases
- Appending to the hosts file without disturbing what is already there, and
  how the loop picks up a changed hosts file

**Acceptance criteria:**
- [x] `:connect` lists an ssh config's concrete `Host` aliases, including
      one from an `Include`d file, and leaves out wildcards and hosts the
      hosts file already has
- [x] Picking one appends a `[[host]]` table that the loop reads, and the
      sidebar shows its heading from the next gather
- [x] A hosts file's existing tables and comments are left as they were
- [x] `:nope` reports an unknown command and changes nothing; Esc adds
      nothing
- [x] `/tmp/x` typed with no match still starts a session in `/tmp/x`
- [x] **Maintainer:** On the Mac, `:connect` adds a host from the Mac's
      ssh config and the sidebar lists it

**Out of scope:**
- `:new` and other commands
- Removing a host
- Installing the hook side on the new host (`install.sh host`); until it
  is, the host shows as it does today without it

**For the Maintainer:**
- The README says the Maintainer's `hosts.toml` comes from dotfiles. If it
  is a symlink into the dotfiles repo, `:connect` writes into that repo's
  working tree, which then needs committing there
