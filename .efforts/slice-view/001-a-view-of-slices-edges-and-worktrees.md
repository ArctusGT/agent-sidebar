## A view of slices, their edges and worktrees

**Category:** enhancement
**Summary:** The kit carries a `slice-view` command: a watch-mostly fzf view of a project's `.efforts` slices, the blocked-by edges between them and the agent worktrees working them, opening on a tree of the edges beside a flow chart of slice numbers, with a which-key box under a space leader, lazygit to act and nvim to read
**Status:** ready-for-agent
**blocked-by:**

**Current behavior:**
A slice's state, its blockers and any worktree working it are read by
hand: each slice's `**Status:**` and `**blocked-by:**` lines, `git worktree
list`, and the sidebar for which agent is busy where. Whether a blocker is
still open is learnt by looking for its file, since a closed slice is
deleted. Nothing shows the edges together, so three slices holding up one
is visible only by reading all four.

A throwaway prototype answered what the view should look like, used in a
tmux popup on linux-ws. It is kept, with the Maintainer's calls in its
commit messages, on the branch `prototype/slice-view` (`prototypes/
slice-view` there, and a fixture drawing the flow chart for a merge and a
diamond). This slice builds it for real, in the kit, for every project
with `.efforts`.

**Desired behavior:**
- `slice-view [PROJECT]` opens on the main checkout of the project the
  cwd is in, or of PROJECT, and reads only; a project with no `.efforts`
  says so and exits
- Each slice is one line: a glyph for its state (not started, a worktree
  working it, `ready-for-human`, `ready-for-closure`), its
  `<effort>/<NNN-slug>`, criteria ticked of total, and each blocker,
  marked open while its slice file exists and closed once it is gone
- Three layouts, deps first:
  - **deps**: a tree of the blocked-by edges in right-angle box lines:
    each closed blocker a dim root over the slices it freed, each open
    slice under the blockers it names (under each of two), and slices
    naming none last
  - **board**: by Status, in the triage labels' order
  - **worktrees**: worktrees working a slice, worktrees with none, then
    slices with no worktree
- A worktree links to a slice when its path under the project's
  worktrees directory is the slice's `<effort>/<NNN-slug>`, and is marked
  guessed when only the number matches; its line adds the branch, commits
  ahead and behind the default branch, uncommitted files, locked, and the
  session tag: the Claude sessions whose cwd is in it and their states
- The preview beside the list shows the line's worktree (its commits
  ahead and uncommitted files) over the slice itself; a line with neither,
  a heading or a closed blocker, shows the flow chart instead
- The flow chart: every slice and closed blocker as its number (with its
  effort's initials where two efforts share a number) and state glyph,
  each blocker joined to what it blocks in right-angle lines, several
  blockers of one slice meeting at it, each connected group drawn apart,
  in the order of the layout on the left. The prototype has git lay it
  out, a commit per slice with its blockers as parents; any layout that
  draws the fixture's merge and diamond as faithfully will do
- A space as the first key of the query is the leader, as in lazyvim:
  search pauses and a which-key box takes the preview pane, at its bottom
  right and as wide as its longest entry, listing the keys that follow
  (`g` views and lazygit, `y` copy), `esc close` and `⌫ back` at its
  foot. `esc` closes the box, not the view; backspace steps back a
  level; any other key leaves the leader. Every key the view takes is
  behind the leader, so tmux and the sidebar keep theirs
  - `␣gd` deps, `␣gb` board, `␣gw` worktrees, `␣gr` refresh
  - `␣gg` lazygit in the line's worktree, else the main checkout
  - `␣yy` copies the slice's text, `␣yp` its path, through tmux as OSC 52
- `enter` opens the slice read-only in nvim with the mouse on and yanks
  going to the clipboard through OSC 52; `q` there returns to the view
- Colours are the terminal's own 16, so the view and the box take its
  theme

**Key interfaces:**
- The slice header lines the view parses, as `templates/slice.md` gives
  them: the `## ` title, `**Status:**`, `**blocked-by:**` as a list of
  `[<effort>/<NNN-slug>]`, and `- [ ]` / `- [x]` criteria
- The worktree-to-slice naming `slice-view/002` makes the convention
- `--help`, as every kit script answers

**Acceptance criteria:**
- [x] In a fixture project, each layout lists every slice once (deps
      repeating a slice under each of its blockers), with the right glyph,
      ticks and open or closed blockers
- [x] The flow chart draws the prototype's fixture: three slices into one
      meeting at it, and a diamond with a closed blocker, every edge
      present and no unrelated slices joined
- [x] In a fixture with real worktrees, one named after its slice links,
      one carrying only the number is marked guessed, and one with a
      generated name lists as linked to nothing
- [x] The leader's keys each do what they name, and `esc` in the leader
      leaves the view open
- [ ] The Maintainer opens it in a tmux popup on linux-ws, over ssh from
      the Mac, and finds it as the prototype was: `␣yy` pastes on the
      Mac, `enter` reads in nvim and `q` comes back, `␣gg` opens lazygit

**Out of scope:**
- Acting on slices from the view (raising, staging, closing, editing):
  lazygit and the Maintainer's own tools do that
- A live nvim pane following the list: tried in the prototype, slower,
  and it broke the flow chart
- Any key or float opening it from the frame: `slice-view/003`
- Naming worktrees after their slices: `slice-view/002`
- Projects reached over ssh; the view reads the host it runs on
