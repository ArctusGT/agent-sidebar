## Hand a slice to an agent

**Category:** enhancement
**Summary:** On the Maintainer's word, the session hands a `ready-for-agent` slice to a sub-agent that implements it end to end, and checks its work with a separate `code-review` sub-agent, so the session's own context stays small and the agent that wrote the code never runs `code-review` on it
**Status:** ready-for-agent
**blocked-by:** [slice-workflow/001-review-follows-the-kit]

**Current behavior:**
`implement` is written for one agent doing everything: implementing,
committing, the four reviews, and setting the Status. The last review,
`code-review`, is run by the agent that wrote the code. Nothing says
whether the session the Maintainer talks to works the slice itself or
hands it off; handing off to a sub-agent comes only from the Maintainer's
own settings. A sub-agent left to review its own work collapsed the four
passes into one, and nothing caught it.

**Desired behavior:**
- When the Maintainer says to implement a `ready-for-agent` slice, the
  session makes the worktree named after the slice and starts a sub-agent
  on it, which runs `implement` in that worktree
- The sub-agent implements, commits once per criterion, runs the first
  three reviews in order, fixes what they find, and reports back without
  setting `ready-for-human` or `ready-for-closure`
- The session starts a separate sub-agent to run `code-review` on the
  slice's commits, and passes its findings back to the implementing
  sub-agent, which fixes them or names them in the slice; this repeats
  until a `code-review` run leaves nothing to fix
- The implementing sub-agent then sets the Status in its last commit, and
  the session reports to the Maintainer: what was committed, each
  review's findings, and what waits on the Maintainer
- The session reads reports, not code: neither the diff nor the review's
  working material passes through its context
- The session then lands the slice's branch with `bin/land` without
  asking; closing still waits on the Maintainer's word

**Key interfaces:**
- The `implement` skill: one part for the session handing a slice off,
  one for the sub-agent working it
- The effort tracker's rule on when `code-review` runs, which says who
  runs it

**Acceptance criteria:**
- [x] `implement` tells the session to hand a slice off and check it with
      a separate `code-review` sub-agent, and tells the implementing
      sub-agent to stop before `code-review` and fix what it is sent
- [x] The effort tracker says `code-review` is run by an agent other than
      the one that implemented the slice
- [ ] `implement` and the tracker have the session land the branch once
      `code-review` is done and the Status set, without asking, and leave
      closing to the Maintainer's word
- [ ] The next slice the Maintainer asks to have implemented runs this way:
      the session never runs a review itself, and the slice's commits show
      a fix from a `code-review` finding or the report says the first run
      found nothing

**Out of scope:**
- Starting work without the Maintainer's word, such as when a slice is
  raised
- Which model each sub-agent runs on, which the Maintainer's own settings
  choose
- Running several slices in parallel
