## strata check stub lists its modes

**Category:** bug
**Summary:** The strata check's stub pi handles a mode its comment does not list
**Status:** ready-for-closure

**Current behavior:**
The strata check builds a stub pi that acts by a mode variable. The comment
above the stub lists partial, answer, quote, fail, wait and hang, but the
stub also handles `quote_err`.

**Desired behavior:**
The comment lists every mode the stub handles, `quote_err` included, with
what it does.

**Key interfaces:**
- The stub pi's mode list in the strata check

**Acceptance criteria:**
- [x] Every mode the stub's `case` handles is named in the comment above it
      (validated by: test)

**Out of scope:**
- Adding or changing stub modes
