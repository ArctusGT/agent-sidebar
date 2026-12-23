## strata

**Baseline:** A build follows this spec. It changes only through a new `intent` run (realignment), which rewrites it in place; git keeps the earlier versions.

**Objectives:**
- A pi session on any host the sidebar reaches is listed, jumped to and given a clawd as a Claude session is, and every session row says which agent and provider it runs. Checked by a stub check, and by the Maintainer seeing a `[pi-strata]` session on model-host from the Mac
- A Claude session can hand a question about a file on a host to the local Strata model, and only the answer reaches Claude, the file's contents never passing through the calling host. Checked by a stub check, and by the Maintainer from slurm-infra on the Mac against a file on model-host
- While Strata works for a Claude session, the sidebar shows it as one of that session's subagents. Checked by a stub check of the session's subagent count during and after a run

**Unwanteds:**
- A Claude model reached any way but the unmodified Claude Code on the Maintainer's subscription: no connector letting pi spend the subscription, and no Claude Code pointed at Strata
- The contents of a file handed to Strata reaching Anthropic through this route
- A failed or partial Strata run taken by Claude as a whole answer
- Another tool's pi extension changed or removed by agent-sidebar's

**Out of scope:**
- Email triage and its n8n workflow, and org-corpus's policy distillation: repos of their own, which may reuse what this effort proves
- An MCP server for Strata
- Dispatching to Slurm, or choosing a host by load
- Starting, stopping or watching Strata, which stays started by hand
- Enforcing that Claude never reads a sensitive file: the boundary is the project split
- Hermes Agent, kept as the fallback only if pi's one-shot proves unreliable
- pi signed in to Claude (`[pi-claude]`), by subscription or API key

**Premises:**
- Research data under IP protection, and other sensitive material, must not be sent to Anthropic, and the Maintainer's organisation has no enterprise agreement that would change that. Proof: the Maintainer's word
- Sensitivity is split by project: Claude works on infrastructure and on the example setups researchers share, and pi with Strata works where the real data is. The split is the boundary, kept by the Maintainer, and this route is best effort within it. Proof: the Maintainer's decision
- Under the consumer terms, Claude Code content may be used for training unless Model Improvement is off, and it is off on the Maintainer's account. Proof: Anthropic's Consumer Terms §4 and Privacy Center, read this session; the Maintainer checked the setting
- Unmodified Claude Code with a user-run tool that calls a local model is not barred: the terms restrict modifying or redistributing Claude Code, sharing credentials, and using Claude to build a competing product or train models. Proof: code.claude.com's legal and compliance page and the Consumer Terms §3, read this session. Unproven for local-model tools in particular, which no source addresses
- Strata serves an OpenAI-compatible endpoint, `http://127.0.0.1:8080/v1` where it ran on linux-ws, with pi 1.10.0 there configured for it as its default provider. Proof: pi's `models.json` and `settings.json` on linux-ws, read over ssh this session
- Strata is served from model-host, where the 5060 Ti it ran on has moved; it is no longer usable from linux-ws, and Slurm nodes on slurm-infra come later. Setting it up on model-host, pi included, is the model-host repo's work, done from linux-ws, and the Maintainer's checks here wait on it. Proof: the Maintainer's word. Unproven that it runs there yet: model-host does not resolve from the Mac, measured this session
- pi's extension events tell working, waiting and idle apart: `agent_start` to `agent_settled` working, `ui_prompt_start` to `ui_prompt_end` waiting. Proof: herdr's `herdr-agent-state.ts` on linux-ws reports pi's state from `session_start`, `agent_start` and `agent_settled`; pi's extension docs list the prompt events. The prompt events as the waiting signal are unproven, settled by a stub pi session showing a prompt
- `pi -p` answers one-shot on stdout and exits nonzero when the run fails. Proof: pi's CLI docs, through search results only. Unproven: run `pi -p` on model-host with Strata up, then stopped
- pi is kept over Hermes Agent: it already ran against Strata on linux-ws, its events fit the sidebar, and it carries no memory or messaging machinery for sensitive data to persist in. Proof: the Maintainer's decision, on a comparison of both tools' docs this session

**Nice-to-haves:**
- None

**Behaviour to build:**
agent-sidebar ships a pi extension: `install.sh` puts it in pi's extensions
directory where `pi` is on the PATH, and `push` on a remote host where `pi` is
found, beside any other extension there. It records a pi session's state as
the Claude hooks record a Claude session's, so a pi session in a tmux pane is
listed with a clawd, its state, idle age and repo, jumped to, and cleared when
its process is gone. Every session row carries a label: `[claude]`, or
`[pi-<provider>]`, `[pi-strata]` for Strata. A one-shot pi run, or one outside
tmux, is not a session.

agent-sidebar ships a `strata` skill and command. Claude passes `HOST:PATH` and
a question, and runs the command as a background Bash command, so it is told
when the command ends. The command runs pi one-shot on `HOST` against its
Strata provider, with the file read there, writes pi's answer to a result file
on the calling host and prints its path. A failed run or an unreachable host
ends it nonzero, with the reason in the result file. While it runs it raises a
subagent marker on the calling session, the nearest `claude` process above it,
and clears it however the command ends. `HOST` is model-host; Slurm nodes later
are a matter of what is named.
