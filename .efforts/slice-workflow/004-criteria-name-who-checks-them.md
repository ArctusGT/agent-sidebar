## Criteria name who checks them

**Category:** enhancement
**Summary:** An acceptance criterion the Maintainer must check is marked as the Maintainer's in the slice, so the Agent knows from the slice alone which criteria are its own and where it stops
**Status:** ready-for-closure
**blocked-by:** [slice-workflow/001-review-follows-the-kit]

**Current behavior:**
Whether a criterion waits on the Maintainer is read from its wording: "in
the Mac's frame", "observed once in a real run". The tracker's Closing
slices sets `ready-for-human` while one waits on the Maintainer, and
`implement` has the implementing sub-agent work the criteria it can check
before the review passes and pick the Status from what is left, but the
slice never says which criteria those are. The sub-agent judges it each
time, and the session handing the slice off has to say it.

**Desired behavior:**
- A criterion only the Maintainer can check is marked as the Maintainer's
  in the slice; an unmarked criterion is the Agent's
- The slice template and its examples show the mark
- `implement` has the implementing sub-agent leave a marked criterion unticked, and
  set the Status, from the mark, not from the wording; the tracker's
  `ready-for-human` rule names the mark
- No Agent ticks a criterion marked as the Maintainer's until the
  Maintainer reports it met

**Key interfaces:**
- The acceptance-criterion line in the slice template
- The tracker's `ready-for-human` rule, under Closing slices
- `implement`'s sub-agent steps and its Landing step that sets the Status

**Acceptance criteria:**
- [x] The slice template and its examples mark a Maintainer's criterion
- [x] The tracker's `ready-for-human` rule and `implement`'s Status step
      name the mark
- [x] A sub-agent handed, through `implement`, a slice with one marked
      criterion stops at `ready-for-human` with only that one left, without
      the session's brief saying which criterion it is

**Out of scope:**
- Marking criteria in slices already raised
- Kinds of checker other than the Agent and the Maintainer
