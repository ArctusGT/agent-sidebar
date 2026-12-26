## strata

**Baseline:** A build follows this spec. It changes only through a new `intent` run (realignment), which rewrites it in place; git keeps the earlier versions.

**Objectives:**
- A pi session on any host the sidebar reaches is listed, jumped to and given a clawd as a Claude session is, and a pi session's row says which provider it runs, where a Claude row says nothing. Checked by a stub check, and by the Maintainer seeing a `[pi-strata]` session on the Mac in the Mac's sidebar
- A Claude session can hand a question about a file to Strata, through pi running on the same host as that session, and only the answer reaches Claude. Checked by a stub check, and by the Maintainer with a canary string in a test repo on the Mac that never appears in Claude's transcript except where pi's answer quotes it, and again from a Claude session on linux-ws
- While Strata works for a Claude session, the sidebar shows it as one of that session's subagents. Checked by a stub check of the session's subagent count during and after a run

**Unwanteds:**
- A Claude model reached any way but the unmodified Claude Code on the Maintainer's subscription: no connector letting pi spend the subscription, and no Claude Code pointed at Strata
- The contents of a file handed to Strata reaching Anthropic through this route. The one exception, by the Maintainer's decision: on a failed run the result file holds pi's stderr as pi printed it, which may quote the file
- A failed or partial Strata run taken by Claude as a whole answer
- Another tool's pi extension changed or removed by agent-sidebar's
- Strata's API key carried by `push`, written into this repo, or shown in the sidebar

**Out of scope:**
- Email triage and its n8n workflow, and org-corpus's policy distillation: repos of their own, which may reuse what this effort proves
- An MCP server for Strata
- pi run on another host than the calling Claude session
- Serving Strata from Slurm nodes, or choosing between Strata servers
- Starting, stopping or watching Strata, which is the model-host repo's
- Configuring pi's Strata provider and its API key on each host, which the Maintainer does
- Enforcing that Claude never reads a sensitive file: the boundary is the project split
- Hermes Agent, kept as the fallback only if pi's one-shot proves unreliable
- pi signed in to Claude (`[pi-claude]`), by subscription or API key

**Premises:**
- Research data under IP protection, and other sensitive material, must not be sent to Anthropic, and the Maintainer's organisation has no enterprise agreement that would change that. Proof: the Maintainer's word
- Sensitivity is split by project: Claude works on infrastructure and on the example setups researchers share, and pi with Strata works where the real data is. The split is the boundary, kept by the Maintainer, and this route is best effort within it. Proof: the Maintainer's decision
- The work always runs in three tiers: the primary agent, Claude on the Mac or linux-ws; its subagent, pi on that same host; and the Strata model on model-host. Proof: the Maintainer's decision
- Under the consumer terms, Claude Code content may be used for training unless Model Improvement is off, and it is off on the Maintainer's account. Proof: Anthropic's Consumer Terms §4 and Privacy Center, read this session; the Maintainer checked the setting
- Unmodified Claude Code with a user-run tool that calls a local model is not barred: the terms restrict modifying or redistributing Claude Code, sharing credentials, and using Claude to build a competing product or train models. Proof: code.claude.com's legal and compliance page and the Consumer Terms §3, read this session. Unproven for local-model tools in particular, which no source addresses
- Strata is served by a container on model-host as the Maintainer's tailnet node `model-server`, at `https://model-server.example.ts.net/v1`, OpenAI-compatible and behind an API key. Proof: `/v1/models` there answered `missing or wrong API key`, from linux-ws and from the Mac, this session
- The Mac reaches the Maintainer's tailnet only through its userspace `tailscaled`, whose HTTP proxy is `localhost:1056` and SOCKS5 proxy `localhost:1055`. Proof: the launchd job's arguments, and `curl -x http://localhost:1056` reaching `model-server`, this session
- pi on the Mac reaches Strata through that proxy, set as pi's own `httpProxy` setting. Proof: pi 1.11.0, installed by Homebrew on the Mac, answered `pi -p --provider strata --model qwen4-35b-a3b-balanced "What is the canary in this file?" @/tmp/strata-probe.txt` with the canary and exit 0, measured by the Maintainer
- pi on linux-ws reaches Strata directly over the tailnet, with no proxy, its key read by `!secret-tool lookup service strata` while the desktop keyring is unlocked. Proof: pi 1.11.0, from the distribution's package, answered the same canary question with exit 0, measured by the Maintainer; pi 1.10.0 there sent no key Strata accepted, though curl with the same key was answered 200
- pi's extension events tell working, waiting and idle apart: `agent_start` to `agent_settled` working, `ui_prompt_start` to `ui_prompt_end` waiting. Proof: herdr's `herdr-agent-state.ts` on linux-ws reports pi's state from `session_start`, `agent_start` and `agent_settled`; pi's extension docs list the prompt events. The prompt events as the waiting signal are unproven, settled by a stub pi session showing a prompt
- `pi -p` answers one-shot on stdout and exits nonzero when the run fails. Proof: on the Mac, pi 1.11.0 answered against Strata with exit 0, and with `--api-key wrong-key` printed `401: {"type":"authentication_error","message":"missing or wrong API key"}` and exited 1, measured by the Maintainer. That line goes to stderr: with `2>/dev/null` only the exit status showed, measured by the Maintainer
- pi is kept over Hermes Agent: it already ran against Strata on linux-ws, its events fit the sidebar, and it carries no memory or messaging machinery for sensitive data to persist in. Proof: the Maintainer's decision, on a comparison of both tools' docs this session

**Nice-to-haves:**
- None

**Behaviour to build:**
agent-sidebar ships a pi extension: `install.sh` puts it in pi's extensions
directory where `pi` is on the PATH or in `~/.local/bin`, and `push` on a
remote host where `pi` is found likewise, beside any other extension there. A
host where any of the scripts in `~/.local/bin`, a skill, or a file that needs
a command (the pi extension is one) is a link, as its own `install.sh host`
makes them, is left untouched by `push`, whether or not it has the command. It records a pi session's state as
the Claude hooks record a Claude session's, so a pi session in a tmux pane is
listed with a clawd, its state, idle age and repo, jumped to, and cleared when
its process is gone. A pi session's row carries a label,
`[pi-<provider>]`, `[pi-strata]` for Strata, or `[pi]` where the provider
is not known; Claude rows carry none. A
one-shot pi run, or one outside tmux, is not a session.

agent-sidebar ships a `strata` skill and an `ask-strata` command. Claude passes
a path and a question, and runs the command as a background Bash command, so it
is told when the command ends. The command runs pi one-shot on the same host,
with its Strata provider, reading the file there, and passes the question after
`--` so pi never reads it as an option; only pi's answer is written to
a result file, whose path the command prints. A failed run ends it nonzero, with
the reason in the result file, followed by pi's stderr as pi printed it. While
it runs it raises a subagent marker on the calling session, the one Claude Code
names in `CLAUDE_CODE_SESSION_ID` (unset, the command runs with no marker), and
clears it however the command ends. The marker holds pi's pid, so a SIGKILL,
which no trap catches, leaves the marker until pi ends, when the gathers
drop it.
