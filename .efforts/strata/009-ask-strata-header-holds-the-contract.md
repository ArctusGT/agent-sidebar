## ask-strata header holds the contract

**Category:** enhancement
**Summary:** `ask-strata --help` carries a measurement and repeats values its code sets
**Status:** ready-for-closure

**Current behavior:**
`ask-strata --help` prints the header comment. That header:
- names the provider and model again, which the script sets once below it
- under exit status 1, carries a worked measurement: a probe file, a full
  `pi -p` command with a wrong key, and the 401 body pi printed under pi
  1.11.0. It drifts with pi's versions, and the Agent reads it on every
  `--help`.

**Desired behavior:**
The header states the contract only: exit 1 means no answer, and the result
file holds the reason and never a partial answer. It says the provider and
model are fixed in the command, without naming them.
The measurement, if kept, lives in git history, where it already is.

**Key interfaces:**
- `ask-strata --help` output (the header comment, printed by `usage`)

**Acceptance criteria:**
- [x] `ask-strata --help` names no provider, model or pi version
      (validated by: test)
- [x] `ask-strata --help` still lists every exit status and the environment
      it reads (validated by: test)

**Out of scope:**
- Changing which provider or model `ask-strata` uses
- The `strata` skill's text
