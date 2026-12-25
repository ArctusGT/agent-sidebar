## Claude hands work to Strata

**Category:** enhancement
**Summary:** A Claude session hands a question about a file to the Strata model through pi on the same host, run in the background as its subagent, so data Claude may not see is read by our own model and only the answer reaches Claude
**Status:** ready-for-closure
**blocked-by:** []

**Current behavior:**
Strata serves a local model from a container on model-host, at
`https://model-server.example.ts.net/v1` on the Maintainer's tailnet,
OpenAI-compatible and behind an API key. pi on linux-ws has a Strata
provider, still pointed at its old local address; pi is not installed on
the Mac. A Claude session has no way to use Strata: anything Claude is to
reason about, Claude reads itself, and so sends to Anthropic. Research data
under IP protection, which Claude must not see, cannot be worked on by any
agent at all.

**Desired behavior:**
- The work runs in three tiers: Claude, the primary agent, on the Mac or
  linux-ws; pi, its subagent, on that same host; and the Strata model on
  model-host, which pi reaches through its Strata provider
- A `strata` skill tells Claude when and how to hand work over: a path to
  a file and a question about it. Claude chooses the path and the question
  and never reads the file
- An `ask-strata` command takes the path and the question, runs pi one-shot on
  the same host with its Strata provider and the file as input, and writes
  only pi's answer to a result file, whose path it prints
- The skill has Claude run the command as a background Bash command, so
  Claude goes on with other work and is told when it ends, as with any
  background command
- While the command runs, the calling session shows one subagent more in
  the sidebar, which lasts while pi runs and is gone once pi ends,
  including when the command is killed
- A pi run that fails (Strata not answering, a wrong API key, pi missing)
  ends the command with a nonzero exit and the reason in the result file,
  not a partial answer taken as whole
- The skill and command are agent-sidebar's, installed with `install.sh`
  and carried by `push`, as the sidebar's other scripts are; the API key is
  never among what they carry

**Key interfaces:**
- pi's one-shot run, `pi -p` (or `--mode json`), which is documented by
  search results only: whether it exits nonzero on failure, and how it is
  given a file, is the first thing to measure
- pi's Strata provider in its `models.json`, which the Maintainer configures
  per host with the endpoint and the API key; the command uses whatever
  provider is set up there and reads no key itself
- On the Mac, pi reaches the Maintainer's tailnet only through the userspace
  `tailscaled`'s HTTP proxy, `localhost:1056`, set as pi's own `httpProxy`
  setting, which the Maintainer measured reaching the tailnet
- The subagent markers `claude-session-state` keeps per session, through
  its `agent-on` and `agent-off` events keyed by `session_id` and
  `agent_id`, which the command raises and clears for its run; `agent-on`
  also takes the run's pid (`run_pid`), so a killed command's marker lasts
  while pi runs and is dropped by the gathers after pi ends
- Which session called: `CLAUDE_CODE_SESSION_ID`, which Claude Code's Bash tool sets (measured equal to the hooks' session id), in place of walking up to the nearest `claude` process

**Acceptance criteria:**
- [x] **Maintainer:** On the Mac, with pi installed and its Strata provider
      set to the model-host endpoint and key, `pi -p` answers a question about
      a file given to it, through the tailnet proxy; its exit status with a
      wrong key is measured and recorded in the command's `--help`, with
      which stream, stdout or stderr, carries pi's 401 line, since the
      failure path relies on stderr
- [x] `ask-strata --help` names its arguments, the result file and its exit
      statuses
- [x] A check with a stub `pi`: the command writes the stub's answer to the
      result file and exits 0
- [x] The same check with a stub `pi` that fails, and with no `pi` on the
      PATH: the command exits nonzero with the reason in the result file
- [x] The same check: while the stub runs, the calling stub session counts
      one subagent more while pi runs, and none once pi ends, including
      when the command is killed
- [x] The same check: the file's contents appear in the result file only
      where the stub's answer quotes them, or, on a failed run, where pi's
      stderr (passed through as pi printed it, by the Maintainer's decision)
      does; the command prints nothing of them
- [x] **Maintainer:** On the Mac, a test repo standing in for sensitive data
      holds a file with a canary string. A Claude session there hands a
      question about that file to Strata, shows a subagent while it runs,
      and reports the answer when the background command ends; the canary
      appears nowhere in the session's transcript except where pi's answer
      quotes it
- [x] **Maintainer:** The same from a Claude session on linux-ws, with pi
      there pointed at the model-host endpoint

**Out of scope:**
- An MCP server for Strata
- pi run on another host than the calling Claude session
- Serving Strata from Slurm nodes, or choosing between Strata servers
- Starting, stopping or watching Strata, which is the model-host repo's
- Configuring pi's Strata provider and API key on each host
- Enforcing that Claude never reads the file: the boundary is the project
  split the Maintainer keeps, and this route is best effort within it
- Hermes Agent, which documents exit codes for its one-shot `hermes -z`:
  the fallback if pi's one-shot proves unreliable, not part of this slice
