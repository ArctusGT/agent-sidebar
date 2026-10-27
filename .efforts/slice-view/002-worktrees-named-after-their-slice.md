## Worktrees named after their slice

**Category:** enhancement
**Summary:** An agent working a slice in a worktree names it after the slice, `<effort>/<NNN-slug>`, so the worktree, its branch and the slice name each other with no guessing
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
An agent isolating its work names the worktree whatever it likes. In
agent-sidebar, slice `standalone/008` was worked in
`008-background-shells`, which later carried an unrelated branch, so
nothing ties a worktree to its slice but the agent's memory. Subagents
started with worktree isolation get generated names such as
`bold-oak-a3f2`, and have no slice.

Worktree names may hold `/`, so the slice's own path fits as it is:
`<effort>/<NNN-slug>` makes the worktree's path mirror the slice's under
`.efforts`, and its branch `worktree-<effort>/<NNN-slug>`.

**Desired behavior:**
- The `implement` skill tells the agent, when it works a slice in a
  worktree, to name the worktree after the slice: its `<effort>/<NNN-slug>`
- The effort tracker states the convention beside its layout, as the
  link between a slice and the worktree working it
- Nothing enforces it: a worktree with any other name, a subagent's
  included, is made as before

**Key interfaces:**
- The worktree name an agent passes when it isolates: `<effort>/<NNN-slug>`
- The branch that follows from it, `worktree-<effort>/<NNN-slug>`

**Acceptance criteria:**
- [x] The `implement` skill names the worktree a slice is worked in after
      the slice
- [x] The effort tracker documents the convention as the slice-worktree
      link
- [x] An agent given a raised slice with `implement` makes its worktree
      under `<effort>/<NNN-slug>`, observed once in a real run

**Out of scope:**
- Refusing other names in a WorktreeCreate hook: it would refuse
  subagents' generated names, which have no slice
- Renaming worktrees that exist already
- The view that reads the link: `slice-view/001`

## Comments

2026-10-27: For the Maintainer, not fixed: "Current behavior" narrates the `standalone/008` incident; the documentation gradient asks for one clause naming the failure. The slice is raised, so its wording is left as staged.
