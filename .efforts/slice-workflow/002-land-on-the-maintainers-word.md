## Land on the Maintainer's word

**Category:** enhancement
**Summary:** A slice is raised and closed on the Maintainer's word rather than by staging; the Agent lands a branch with one `land` command, which merges it with its kit commits, pushes both mains, and removes its worktree and branches; a branch stays off origin unless asked for
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
The effort tracker takes the Maintainer's staging of a slice as the
confirmation to raise it, and staging one at `ready-for-closure` as the
confirmation to close it. Each worktree has its own index, so staging works
only in the main checkout: a project's AGENTS.md overrides the tracker to
raise an Agent's slice by a commit on main, a slice drafted in a worktree is
cherry-picked across, and a slice is closed only once its branch is merged
and the slice sits unstaged on main. The Maintainer says "close it" and then
stages it, two turns for one decision.

Landing an Agent's branch is done by hand, the same way each time: merge the
kit commits its `.agents` points at into the kit's main, merge the branch
with the `.agents` conflict resolved to that, push the kit before the
project. The merge commit needs a bare `git commit`, which the kit's
commit rule forbids. A merge made with `--no-commit` skips the post-merge
hook that removes the worktree. `git worktree remove` refuses any worktree
holding `.agents` without `--force`, which auto mode blocks as destructive.

Agents push their branches, the project's and the kit's, though nothing in
the kit asks them to, and the merged ones stay on origin. A worktree's kit
commits live in that worktree's own `.agents`, not the main checkout's, so
the kit merge needs them fetched from somewhere.

**Desired behavior:**
- A slice is raised when the Maintainer says so in the conversation, and
  closed the same way; the Agent's commit names the instruction. A draft
  still waits uncommitted in the working tree for the Maintainer to read.
  Nothing in the tracker, the kit's AGENTS.md or `implement` asks for staging
- The Agent lands a branch when the Maintainer says to, or as part of
  closing its slice; the Maintainer never merges by hand
- A branch, the project's or the kit's, stays off origin. Agents push only
  the two mains, through `land`, unless the project's AGENTS.md or the
  Maintainer asks for a branch there, such as to try it on another host
  before it lands
- `land <branch>...`, run in the project's main checkout, for each branch:
  fetches the kit commit its `.agents` points at from the worktree's own
  `.agents`, merges it into the kit's main, merges the branch into the
  project's main with `.agents` at the kit's new main, and makes both merge
  commits itself
- Once every branch has merged, it pushes the kit's main, then the
  project's, then removes each branch's worktree, its branch, and the kit
  branch its `.agents` was on, and deletes either from origin where one was
  pushed
- It changes nothing and says why where a worktree is locked, holds
  uncommitted work, or a merge conflicts anywhere but the `.agents` pointer;
  no merge it made before the refusal is pushed
- A slice whose criteria are all ticked when it lands is closed by its
  branch's own close commit; one still waiting on a live check is closed on
  main afterwards, on the Maintainer's word

**Key interfaces:**
- `land <branch>...` in the kit's `bin`, answering `--help`
- The effort tracker's raising and closing rules, and the kit AGENTS.md's
  commit rule
- A project AGENTS.md's override for raising by a commit on main, which this
  makes redundant

**Acceptance criteria:**
- [x] The tracker, the kit's AGENTS.md and `implement` raise and close a
      slice on the Maintainer's word, with no staging step left; this
      project's override for raising by a commit on main is removed
- [x] The kit's AGENTS.md keeps branches off origin unless the project's
      AGENTS.md or the Maintainer asks for one
- [x] In throwaway repos, `land` on two branches that each move `.agents`,
      with no branch on origin, leaves both mains merged and pushed, kit
      first, with `.agents` at the kit's main, and no worktree or branch of
      either left
- [x] In throwaway repos, `land` on a branch that was pushed deletes it
      from origin too
- [x] In throwaway repos, `land` on a locked worktree, a dirty one, and a
      branch conflicting outside `.agents` each refuses, leaving both mains
      and both origins as they were
- [x] The next slice an Agent finishes here is landed by the Agent with
      `land`, on the Maintainer's word, with no branch on origin and no hand
      cleanup after it

**Out of scope:**
- Branches already on origin from before `land` exists
- The post-merge hook, which still serves merges made by hand
- Running the kit's or the project's tests from `land`
- Claude Code's own removal of an unchanged worktree
