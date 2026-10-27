## Criteria name who checks them

**Category:** enhancement
**Summary:** An acceptance criterion the Maintainer must check is marked as the Maintainer's in the slice, so the Agent knows from the slice alone which criteria are its own and where it stops
**Status:** ready-for-agent
**blocked-by:** [slice-workflow/001-review-follows-the-kit]

**Current behavior:**
Whether a criterion waits on the Maintainer is read from its wording: "in
the Mac's frame", "observed once in a real run". The tracker and
`implement` turn on it, reviewing once every criterion the Agent can check
is ticked and setting `ready-for-human` while one waits on the Maintainer,
but the slice never says which criteria those are. The Agent judges it
each time, and the brief handing a slice to an Agent has to say it.

**Desired behavior:**
- A criterion only the Maintainer can check is marked as the Maintainer's
  in the slice; an unmarked criterion is the Agent's
- The slice template and its examples show the mark
- The tracker and `implement` decide when to review and which Status to
  set from the mark, not from the wording
- The Agent never ticks a criterion marked as the Maintainer's until the
  Maintainer reports it met

**Key interfaces:**
- The acceptance-criterion line in the slice template
- The effort tracker's rules on reviewing and on `ready-for-human`
- `implement`'s report-back step

**Acceptance criteria:**
- [ ] The slice template and its examples mark a Maintainer's criterion
- [ ] The tracker and `implement` name the mark where they decide review
      timing and Status
- [ ] An Agent handed a slice with one marked criterion stops at
      `ready-for-human` with only that one left, without being told in the
      brief

**Out of scope:**
- Marking criteria in slices already raised
- Kinds of checker other than the Agent and the Maintainer
