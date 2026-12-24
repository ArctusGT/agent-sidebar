## pi sessions show in the sidebar

**Category:** enhancement
**Summary:** A pi session is listed, jumped to and given a clawd like a Claude session, labelled by its agent and provider, so work on a local model is seen beside Claude's and a session open in the wrong project is noticed
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
The sidebar lists only Claude Code sessions: their state comes from the
Claude Code hooks running `claude-session-state`, and `claude-sessions`
counts a session live only while Claude Code's own records name it. pi,
installed on linux-ws with a Strata provider, keeps its state to itself; a
pi session in a tmux pane is not listed. Strata is served from a container
on model-host, at `https://model-server.example.ts.net/v1` on the
Maintainer's tailnet, behind an API key. herdr installs a pi
extension of its own on linux-ws (`herdr-agent-state.ts`) that reports
pi's state to herdr, which shows pi's events are enough to tell working,
waiting and idle apart.

**Desired behavior:**
- A pi session running in a tmux pane on any host the sidebar reaches is
  listed in that host's section, with a clawd, its state, its idle age and
  its repo, as a Claude session is
- Its state follows pi: working from the start of an agent run until pi
  settles, waiting while pi shows a prompt for the user's answer, idle
  otherwise
- Every session row carries a label for its agent and provider:
  `[claude]` for Claude Code, and `[pi-<provider>]` for pi, `[pi-strata]`
  where its provider is Strata
- A pi session is jumped to, from the sidebar and the picker, as a Claude
  session is
- A pi session that ends, or whose process is gone, leaves the sidebar as a
  Claude session does
- The extension is agent-sidebar's: `install.sh` puts it in pi's
  extensions directory where `pi` is on the PATH, and `push` puts it on a
  remote host where `pi` is found there, beside any extension another tool
  installed, which it leaves alone
- A pi run outside tmux, or a one-shot `pi -p`, is not listed as a session

**Key interfaces:**
- pi's extension events: `session_start`, `session_shutdown`,
  `agent_start`, `agent_settled`, `ui_prompt_start`, `ui_prompt_end`;
  `agent_end` is not the idle signal, `agent_settled` is
- The state file `claude-session-state` writes, which the pi extension
  either writes through that command or matches field for field, plus the
  agent and provider the label needs
- `claude-sessions`' rule that a session is live only while Claude Code's
  own records name it, which a pi session needs its own form of (its pid,
  its pane)
- `push`'s list of files and its stamp, which the extension joins

**Acceptance criteria:**
- [ ] A check with a stub pi state file lists the session with
      `[pi-strata]`, and a stub Claude session with `[claude]`
- [ ] A stub pi session moving through start, agent start, a prompt shown,
      the prompt answered and settled shows working, waiting, working and
      idle in turn
- [ ] A stub pi session whose pid is gone leaves the listing and its files
      are removed
- [ ] `push` to a stub host with `pi` on its PATH puts the extension in
      pi's extensions directory, and to one without `pi` does not
- [ ] An extension already in that directory is left unchanged by `push`
      and `install.sh`
- [ ] **Maintainer:** A pi session on the Mac, working against Strata on
      model-host through the tailnet proxy, shows in the Mac's sidebar as
      `[pi-strata]` with a clawd that runs while it works and stands when it
      settles, and jumping to it shows its pane

**Out of scope:**
- Strata work started from a Claude session, which shows as that
  session's subagent: strata/002
- Starting a pi session from the picker
- Agents other than Claude Code and pi
- Installing pi, or configuring its Strata provider and API key, on any
  host: the Maintainer's, and never carried by `push`
- A clawd of a different colour or shape for pi
