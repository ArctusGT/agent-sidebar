## A question is never read as a pi option

**Category:** bug
**Summary:** The `strata` command's question, or its caller's environment, can steer pi to a provider other than Strata, so a sensitive file could reach Anthropic through the route meant to keep it away
**Status:** ready-for-closure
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
- A question that pi would read as an option reaches pi as the question,
  after `--`
- The provider and model pi runs with cannot be chosen through the
  command's arguments or variables of its own
- A question that only contains a `-` past its first character is passed as
  it is

**Key interfaces:**
- `strata PATH QUESTION`, its argument checks, and its `--help`
- The `strata` skill, which tells Claude how to word a question
- pi's command line, `pi -p --provider … --model … -- "<question>" "@<path>"`;
  pi 1.11.0's parser (`dist/cli/args.js`) takes every argument after `--` as
  a message, except one starting with `@`, which it reads as a file

**Acceptance criteria:**
- [x] With a stub `pi`, a question starting with `-` reaches pi as the
      question, after `--`
      (validated by: test)
- [x] With a stub `pi`, `STRATA_PROVIDER` and `STRATA_MODEL` set in the
      environment change nothing in pi's arguments (validated by: test)
- [x] With a stub `pi`, a question with a `-` inside it reaches pi
      unchanged (validated by: test)

**Out of scope:**
- A question starting with `@`, which pi reads as another file to attach:
  that file still goes only to Strata
- pi's own configuration and environment (its agent directory, proxy
  variables, its `models.json`), which reach pi whoever runs it
- Choosing between Strata servers or models, which the spec leaves out
