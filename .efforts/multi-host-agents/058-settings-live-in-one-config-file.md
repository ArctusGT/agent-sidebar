## Settings live in one config file

**Category:** enhancement
**Summary:** A config file holds crustasium's settings, its notification sounds and hotkeys among them, and `:config` in the picker opens it in nvim, written out with every option and its default the first time
**Status:** ready-for-agent
**blocked-by:** [multi-host-agents/056-the-sidebar-starts-fewer-programs]

**Current behavior:**
The hosts and the keys each have a file of their own beside each other in
crustasium's config directory. Everything else is an environment variable: the
sounds can only be turned off, with `CLAUDE_SIDEBAR_CHIME=off`, and the
context warning's percentage set, with `CLAUDE_CTX_WARN`. Which sound plays is
fixed in the code, the player is found once when the sidebar starts, and
changing any of it means knowing the variable's name and restarting the
sidebar.

**Desired behavior:**
- `config.toml`, beside `hosts.toml`, holds the settings. An
  option it leaves out keeps its default, and with no file every option does.
- Its options to begin with:
  - `[sounds]`: `enabled`, and `request` (a session starts waiting) and `done`
    (a turn ends), each a sound's name, a path to a file, or `"off"`. A name
    is looked for among the host's own sounds: the macOS system sounds, or
    freedesktop's on Linux.
  - `[sidebar]`: `context_warn`, the percentage at which a context line turns
    red.
  - `[keys]`: a key for each action the keybindings file can name today, or a
    list of them, spelt as tmux spells them. Quoted, so a key with `#` in it
    can be named, which the keybindings file cannot do.
- `[keys]` replaces the keybindings file, which is no longer read. No
  workstation has one. The rules stay: a key moved off its default is left
  unbound, and one that two actions claim goes to the first.
- `:config` in the picker lists the two files. Choosing one opens it in nvim
  in the picker's own float, which closes when nvim does.
- A file that does not exist is written first, holding every option, commented
  out at its default, with a line on what each does. For the sounds it lists
  the names this host has.
- Saving takes effect without restarting the sidebar: settings within a
  second, keys when the editor closes.
- A line that does not parse, an unknown option or a sound that is not found
  is logged naming the line, that option keeps its default and the rest apply.
  After `:config` closes on such a file, tmux's message line says so.
- An environment variable that is set still wins over the file.

**Key interfaces:**
- `Player::find`, which reads the setting and picks the sound files
- `warn_level`, read by the loop
- The hosts file's own small TOML reader, which may serve this file: the loop
  has no TOML dependency
- The picker's commands, beside `:connect`, `:update` and `:wrap`
- `key_actions`, the actions and their default keys, and `keys frame`, which
  applies the keybindings file and would apply `[keys]`

**Acceptance criteria:**
- [ ] With no config file, sounds, their files, the warning percentage and every
      key are as before (validated by: test)
- [ ] A sound given by name, by path and as `"off"` is played, played and not
      played, by a stub player (validated by: test)
- [ ] A changed setting applies to a running sidebar without a restart
      (validated by: test)
- [ ] An action given another key, a list of keys and a key with `#` in it
      answers to those and not to its default; a key claimed twice is logged
      (validated by: test)
- [ ] A bad line is logged naming it, and the other lines apply
      (validated by: test)
- [ ] The file written for a missing one changes no setting, and uncommenting
      any one line of it parses (validated by: test)
- [ ] `:config` opens each of the two files in the editor, and a key changed
      there works once it closes (validated by: test)
- [ ] On the Mac and on linux-ws, choosing another sound through `:config` is
      heard on the next finished turn (validated by: maintainer)

**Out of scope:**
- Merging the hosts file into this one
- The sidebar's own keys and the usual tmux's, which are fixed today
- Settings for a remote host's side
- New settings beyond those listed; a later slice adds its own
- A sound for each host or repo, volume, and desktop notifications
