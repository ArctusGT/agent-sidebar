## A question is never read as a pi option

**Category:** bug
**Summary:** The `strata` command's question, or its caller's environment, can steer pi to a provider other than Strata, so a sensitive file could reach Anthropic through the route meant to keep it away
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
`strata PATH QUESTION` passes the question to `pi -p` as an argument after
its own `--provider` and `--model`. A question that starts with `-`, such as
`--provider=anthropic`, is read by pi as an option, and a later option
overrides the earlier one; the command's help asks the caller not to start a
question with `-`, and nothing enforces it.

The provider and model can also be overridden from the environment
(`STRATA_PROVIDER`, `STRATA_MODEL`), and Claude writes the command line the
skill runs, so a caller can name any provider pi knows.

Either way the file named by PATH would go to that provider, which is the
spec's Unwanted: the contents of a file handed to Strata reaching Anthropic
through this route.

**Desired behavior:**
- A question that pi would read as an option is refused before pi runs:
  the command exits nonzero, with the reason in the result file, and pi is
  never started
- The provider and model pi runs with cannot be chosen by the command's
  caller, through its arguments or its environment
- A question that only contains a `-` past its first character is passed as
  it is

**Key interfaces:**
- `strata PATH QUESTION`, its argument checks, and its `--help`
- The `strata` skill, which tells Claude how to word a question
- pi's command line, `pi -p --provider … --model … "<question>" "@<path>"`;
  whether pi accepts `--` to end its options is unmeasured, so refusing is
  the route that needs no measurement

**Acceptance criteria:**
- [ ] With a stub `pi`, a question starting with `-` exits nonzero, names
      the reason in the result file, and the stub is never run
      (validated by: test)
- [ ] With a stub `pi`, `STRATA_PROVIDER` and `STRATA_MODEL` set in the
      environment change nothing in pi's arguments (validated by: test)
- [ ] With a stub `pi`, a question with a `-` inside it reaches pi
      unchanged (validated by: test)

**Out of scope:**
- A question starting with `@`, which pi reads as another file to attach:
  that file still goes only to Strata
- Choosing between Strata servers or models, which the spec leaves out
