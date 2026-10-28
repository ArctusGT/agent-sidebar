## Sidebar without fzf

**Category:** enhancement
**Summary:** The sidebar is drawn and driven by `claude-sidebar-loop` itself, with no fzf: no query line, the cursor moved by keys and the wheel, an entry jumped to by `enter` or a click
**Status:** ready-for-closure
**blocked-by:** [start-anywhere/003-pick-or-start-from-anywhere, multi-host-agents/039-hotkeyed-repos-above-the-hosts]

**Current behavior:**
The sidebar is an fzf the loop reloads over `--listen`. Its query line
sits at the top, holding the terminal's cursor whenever the sidebar has
focus; a letter typed filters the rows, `esc` only clears the query, and
the wheel competes with the query for the Maintainer's input. Search,
`alt-n`, `alt-o` and `alt-p` are what fzf is there for, and 003's picker
and 039's `M-Shift-N` take them over.

**Desired behavior:**
- The sidebar pane shows the rows and nothing else: no query line and no
  terminal cursor
- With the sidebar focused, `Up`/`Down` and `k`/`j` move the cursor an
  entry, the wheel scrolls, and `enter` jumps to the entry under the
  cursor, as today's `enter` does
- A click on an entry jumps to it, wherever focus was
- `esc` with the sidebar focused puts focus on the frame's right pane
- The frame's `cursor-up`, `cursor-down` and `cursor-enter` keep working
  from any pane
- The cursor follows the session on show as it does today, and a cursor
  the Maintainer moved stays put while that session stays on show
- `alt-n`, `alt-o` and `alt-p` are gone from the sidebar and from the
  keybindings file's actions

**Key interfaces:**
- `claude-sidebar-loop` owning the sidebar's terminal: raw mode, the keys
  above, SGR mouse reports for the wheel and clicks, and drawing the rows
  it already renders
- The `Sidebar` seam in `serve.rs`, whose fzf implementation goes
- The keybindings file's `fzf` consumer, which goes or becomes the
  sidebar's own

**Acceptance criteria:**
- [x] The sidebar shows no query line and no terminal cursor when focused
- [x] `j`/`k`, the arrows and the wheel move the cursor and scroll the rows
- [x] `enter` on an entry, and a click on one, show its session in the
      right pane, locally and through a relay
- [x] `esc` in the sidebar puts focus on the right pane
- [x] Letters typed in the sidebar change nothing
- [x] After a jump from elsewhere the cursor moves to the session on show,
      and a cursor moved by hand stays while that session stays on show
- [x] `alt-n`, `alt-o` and `alt-p` are not bound, and the keybindings
      file names none of them
- [x] **Maintainer:** On the Mac, the wheel and clicks work in the sidebar
      as they do in other panes

**Out of scope:**
- Filtering or searching the sidebar's entries, which 003's picker does
- How the rows look
