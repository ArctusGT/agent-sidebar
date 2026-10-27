## Hand a slice to an agent

**Category:** enhancement
**Summary:** On the Maintainer's word, the session hands a `ready-for-agent` slice to a sub-agent that implements it end to end, and checks its work with a separate `code-review` sub-agent, so the session's own context stays small and the agent that wrote the code never runs `code-review` on it
**Status:** ready-for-closure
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
- The sub-agent implements, proves each change with evidence it observed,
  commits once per criterion, runs review passes 1–3 each in a new
  sub-agent, in order, fixes what they find, and reports back without
  setting a Status
- The session starts a new sub-agent to run `code-review`, the fourth
  pass, and passes its findings back to the implementing sub-agent, which
  fixes them or names them in the slice. Each `code-review` run is a
  round; rounds repeat while one fixes more than nitpicks, up to 3, or 5 for a
  finding about security, permissions, auth, data loss, or state and
  concurrency still open with evidence; the Maintainer can ask for another
  round at any time, past either cap
- The session keeps a ledger of the findings in its scratchpad
- A question the sub-agent cannot answer alone goes to the session, which
  asks the Maintainer with the harness's question tool
- The implementing sub-agent then sets the Status in its last commit, the
  session lands the branch with `.agents/bin/land` without asking, and reports to
  the Maintainer: what was committed and landed, each round's findings,
  what waits on the Maintainer, and which `ready-for-agent` slices could
  run next
- The session reads reports, not code: neither the diff nor the review's
  working material passes through its context
- Closing still waits on the Maintainer's word

**Key interfaces:**
- The `implement` skill: the session's part, the sub-agent's part, and the
  review, landing, proof and question rules both follow
- The effort tracker, which covers making, raising and closing slices and
  leaves how a slice is worked to `implement`

**Acceptance criteria:**
- [x] `implement` tells the session to hand a slice off and check it with
      a separate `code-review` sub-agent, and tells the implementing
      sub-agent to stop before `code-review` and fix what it is sent
- [x] `implement` holds the review rules: the passes in order, each in a
      new sub-agent, the rounds and when they stop, and the ledger; the
      tracker defers to it for review, Status and landing
- [x] `implement` has the session land the branch once the rounds end and
      the Status is set, without asking, and leaves closing to the
      Maintainer's word
- [x] `implement` has the sub-agent prove each change, and route a
      question it cannot answer through the session to the Maintainer
- [x] **Maintainer:** The next slice the Maintainer asks to have implemented runs this way:
      the session never runs a review itself, and the slice's commits show
      a fix from a `code-review` finding or the report says the first run
      found nothing

**Out of scope:**
- Starting work without the Maintainer's word, such as when a slice is
  raised
- Which model each sub-agent runs on, which the Maintainer's own settings
  choose
- Running several slices in parallel; the session only names the ones
  that could
