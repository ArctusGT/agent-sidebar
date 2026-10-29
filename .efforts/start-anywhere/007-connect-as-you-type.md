## Connect as you type

**Category:** enhancement
**Summary:** `:connect` in the `M-Space` picker lists the ssh aliases as soon as it is typed, filtered by what follows it, and Tab completes command names and aliases
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A query starting with `:` turns search off, and nothing changes until
Enter. Enter on `:connect` opens a second fzf, `connect>`, listing the
`Host` aliases the hosts file lacks; anything after the name, as in
`:connect iot-1`, makes the whole text an unknown command. Tab has fzf's
own meaning in the picker.

**Desired behavior:**
- Once the query reads `:connect`, the picker's items are the aliases
  `:connect` would list, in place of the sessions and repos, with no Enter
  and no second prompt; text after `:connect ` filters them
- Enter adds the alias under the cursor, as picking one from `connect>`
  does today
- Enter on `:connect NAME`, where NAME is exactly one of the listed
  aliases, adds NAME whatever the cursor is on
- Leaving `:connect` (deleting back past it) brings the sessions and repos
  back, and the picker filters them as before
- Tab completes the query: a partial command name after `:` to the command
  and a space (`:con` → `:connect `), and a partial alias after
  `:connect ` to the alias where one matches, or to the longest prefix the
  matches share where several do. Tab with nothing to complete changes
  nothing
- `:connect` with no alias to offer reports so in tmux's message line, as
  today
- An unknown command, Esc, `!`, `HEADING:PATH` and typed paths behave as
  they do now

**Key interfaces:**
- The picker's fzf: its `change` binding, which already switches search on
  `!` and `:`, and a reload of its items
- `connect_candidates`, the alias listing, and `picker_add_host`, the
  appender, both unchanged in what they accept
- The picker's dispatch on the chosen item and query after fzf exits

**Acceptance criteria:**
- [ ] Typing `:connect` lists the aliases in the picker with no Enter, and
      deleting it brings the sessions and repos back
- [ ] Text after `:connect ` filters the aliases
- [ ] Enter on an alias adds it, and the sidebar shows its heading from the
      next gather
- [ ] `:connect NAME` with an exact alias adds NAME wherever the cursor is
- [ ] Tab completes `:con` to `:connect `, a unique partial alias to the
      alias, and several to their shared prefix; Tab with no match changes
      nothing
- [ ] Esc on the aliases adds nothing, and `:nope` still reports an
      unknown command
- [x] **Maintainer:** On the Mac, `:connect iot` then Tab then Enter adds
      `iot-1`

**Out of scope:**
- Command or search history on Up/Down
- New commands beside `:connect`
- How the aliases are read from the ssh config
