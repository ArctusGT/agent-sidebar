## README names ask-strata briefly

**Category:** enhancement
**Summary:** The README's install section explains ask-strata mid-paragraph and leaves Strata unexplained
**Status:** ready-for-closure

**Current behavior:**
The install section's paragraph on what a host gets explains `ask-strata` and
its skill in the middle of a run of install facts, and uses "Strata" without
saying what it is.

**Desired behavior:**
The install section names `ask-strata` in one line and points at
`ask-strata --help`. Where the README explains it further, it does so below
the commands, as the repo's README shape asks, and says in a few words what
Strata is.

**Key interfaces:**
- The README's install section and its paragraph on what a host gets

**Acceptance criteria:**
- [x] The install section mentions `ask-strata` in one line that points at its
      `--help` (validated by: maintainer)
- [x] "Strata" is explained at its first use in the README (validated by: maintainer)

**Out of scope:**
- Rewriting other sections of the README
