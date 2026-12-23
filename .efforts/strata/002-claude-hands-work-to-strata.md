## Claude hands work to Strata

**Category:** enhancement
**Summary:** A Claude session hands a question about a file on a host to the local Strata model, through a skill and a script that run pi there in the background, so data Claude may not see is read on our hardware and only the answer reaches Claude
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
Strata serves a local model behind an OpenAI-compatible endpoint. It ran on
linux-ws, where pi is still configured with it as its default provider, but
the GPU it ran on (a 5060 Ti) has moved to model-host, so it is to be served
from there. Setting it up on model-host is the model-host repo's work, not this
one's; model-host does not yet resolve from the Mac. A Claude session has no
way to use Strata: anything Claude is to reason about, Claude reads itself,
and so sends to Anthropic. Research
data under IP protection, which Claude must not see, cannot be worked on by
any agent at all.

**Desired behavior:**
- A `strata` skill tells Claude when and how to hand work over: a file on
  a host, given as `HOST:PATH`, and a question about it. Claude chooses the
  path and the question and never reads the file
- A `strata` command takes `HOST:PATH` and the question, runs pi one-shot
  on that host against its Strata provider with the file as input, and
  writes pi's answer to a result file on the calling host, whose path it
  prints
- The skill has Claude run the command as a background Bash command, so
  Claude goes on with other work and is told when it ends, as with any
  background command
- While the command runs, the calling session shows one subagent more in
  the sidebar, which ends when the command ends, however it ends
- The file's contents never pass through the calling host: pi reads it on
  `HOST`, and only the answer comes back
- A pi run that fails, or a host that does not answer, ends the command
  with a nonzero exit and the reason in the result file, not a partial
  answer taken as whole
- `HOST` is model-host; the host is a parameter, so a Slurm node later is a
  matter of what is named
- The skill and command are agent-sidebar's, installed with `install.sh`
  and carried by `push`, as the sidebar's other scripts are

**Key interfaces:**
- pi's one-shot run, `pi -p` (or `--mode json`), which is documented by
  search results only: whether it exits nonzero on failure, and how it is
  given a file, is the first thing to measure on model-host
- The subagent markers `claude-session-state` keeps per session, through
  its `agent-on` and `agent-off` events keyed by `session_id` and
  `agent_id`, which the command raises and clears for its run
- Which session called: the nearest `claude` process above the command,
  as `claude-session-state` finds it, and the state file whose pid is that
  process
- The sidebar's ssh master to each host, which the command reaches `HOST`
  through

**Acceptance criteria:**
- [ ] **Maintainer:** On model-host, once the model-host repo serves Strata
      there, `pi -p` against Strata answers a
      question about a file given to it, and its exit status on a stopped
      Strata is measured and recorded in the command's `--help`
- [ ] `strata --help` names its arguments, the result file and its exit
      statuses
- [ ] A check with a stub host and a stub `pi`: the command writes the
      stub's answer to the result file and exits 0
- [ ] The same check with a stub `pi` that fails, and with a host that
      does not answer: the command exits nonzero with the reason in the
      result file
- [ ] The same check: while the stub runs, the calling stub session counts
      one subagent more, and none once the command ends, including when it
      is killed
- [ ] The file's contents appear nowhere on the calling host after a run,
      bar what pi's answer quotes
- [ ] **Maintainer:** From a Claude session in slurm-infra on the Mac,
      Claude hands a question about a file on model-host to Strata, the
      session shows a subagent while it runs, and Claude reports the answer
      when the background command ends

**Out of scope:**
- An MCP server for Strata
- Dispatching to Slurm, or choosing a host by load
- Starting or watching Strata itself, which stays started by hand
- Enforcing that Claude never reads the file: the boundary is the project
  split the Maintainer keeps, and this route is best effort within it
- Hermes Agent, which documents exit codes for its one-shot `hermes -z`:
  the fallback if pi's one-shot proves unreliable, not part of this slice
