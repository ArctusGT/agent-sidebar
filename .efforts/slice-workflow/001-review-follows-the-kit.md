## Review follows the kit

**Category:** enhancement
**Summary:** `code-review` given a project's commits that move `.agents` also reviews the kit's commits between the two pointers, and a slice is reviewed before it waits on the Maintainer
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
`code-review` diffs the project between a fixed point and `HEAD`. Where a
slice's work lives in the kit, the project's commits only move the `.agents`
pointer, so the review sees a one-line submodule change and nothing of the
work. `slice-view/007` was such a slice: its review needed the kit's range
named by hand.

The tracker asks for a review before `ready-for-closure` only. A slice whose
last criterion is a live check waits at `ready-for-human` with no review, and
is reviewed after the Maintainer's check, a turn later; `slice-view/007`
reached `ready-for-human` unreviewed.

**Desired behavior:**
- Where the range moves `.agents`, both reviewers get the kit's diff and
  commits between the pointer at the fixed point and the pointer at `HEAD`,
  beside the project's own
- A range that leaves `.agents` where it was is reviewed as now
- A pointer whose kit commit is not in the local kit is fetched once; where
  it still cannot be found, the review says so and goes on with the project's
  diff alone
- The review runs once the Agent's own criteria are ticked, whether the
  Status then becomes `ready-for-human` or `ready-for-closure`, and a live
  check ticked afterwards needs no second review

**Key interfaces:**
- `code-review`'s pinned fixed point and the diff command it captures
- The effort tracker's closing rules, which say when the review runs

**Acceptance criteria:**
- [x] Run on `slice-view/007`'s project commits alone, `code-review`
      reports on `bin/slice-view` and `tests/slice-view-close` in the kit
- [x] Run on a range with no `.agents` change, it reviews only the project,
      as before
- [x] The effort tracker asks for the review before `ready-for-human` as
      well as `ready-for-closure`, once per slice
- [x] `implement` runs it at that point

**Out of scope:**
- Submodules other than `.agents`
- Reviewing the kit on its own, outside a project's range
- What the reviewers check

## Comments

2026-10-27 Review passes named for the Maintainer, beyond this slice's scope:

- Make criterion owner (Agent or Maintainer) a field of the slice
  template, so Status and review timing follow from data. The tracker's
  "every criterion the Agent can check" and "every acceptance criterion"
  agree only while no live check exists.
- The kit-range procedure is an inline shell block in the skill. A helper
  script would be easier to test; it is new machinery and needs a decision.
- `code-review` could take a commit range directly rather than deriving the
  kit's from the pointers at each end.
