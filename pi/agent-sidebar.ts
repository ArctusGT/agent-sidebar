// agent-sidebar's pi extension: keeps one state file per pi session in
// ${XDG_STATE_HOME:-~/.local/state}/claude-sessions, in the shape
// `claude-session-state` writes for a Claude session, which `claude-sessions`
// and the sidebar's loop read. Beside the Claude fields it carries `agent`
// ("pi") and `provider` (the active model's, "strata" for Strata), which the
// sidebar's label reads, and a pi session is live while `pid`, pi's own
// process, is.
//
// State follows pi's events: working from `agent_start` until `agent_settled`
// (`agent_end` is not the idle signal), waiting while a prompt of pi's UI
// stands (`ui_prompt_start` to `ui_prompt_end`), idle otherwise. A session is
// listed only in pi's TUI inside tmux: a `pi -p` run, or one outside tmux, has
// no file. A failure to write is swallowed, so the sidebar can never break pi.
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const stateDir = join(process.env.XDG_STATE_HOME || join(homedir(), ".local/state"), "claude-sessions");

export default function (pi: any) {
  let file: string | undefined;
  let sessionId: string | undefined;
  let turn = false;
  let waiting = false;

  // waiting while a prompt stands, else working while a run is open, else idle
  function derivedState(): string {
    if (waiting) return "waiting";
    if (turn) return "working";
    return "idle";
  }

  // when the file entered `state`: its `since` if it was already there, else now
  function sinceOf(state: string): number {
    try {
      const old = JSON.parse(readFileSync(file!, "utf8"));
      if (old.state === state) return old.since;
    } catch {}
    return Math.floor(Date.now() / 1000);
  }

  // writes `body` whole through a temp file, so a reader never sees half of it
  function writeAtomically(body: object) {
    mkdirSync(stateDir, { recursive: true });
    const temp = `${file}.tmp.${process.pid}`;
    writeFileSync(temp, JSON.stringify(body) + "\n");
    renameSync(temp, file!);
  }

  // rewrites the state file; a failure is swallowed
  function writeState(ctx: any) {
    if (!file) return;
    try {
      const state = derivedState();
      writeAtomically({
        session_id: sessionId,
        pid: process.pid,
        cwd: ctx.cwd,
        tmux_pane: process.env.TMUX_PANE,
        agent: "pi",
        provider: ctx.model?.provider ?? null,
        // the shape the Claude hooks write: the waiting actor is `main`
        waits: waiting ? ["main"] : [],
        turn,
        state,
        since: sinceOf(state),
      });
    } catch {}
  }

  pi.on("session_start", (_event: any, ctx: any) => {
    if (ctx.mode !== "tui" || !process.env.TMUX_PANE) return;
    sessionId = ctx.sessionManager.getSessionId();
    file = join(stateDir, `${sessionId}.json`);
    turn = false;
    waiting = false;
    writeState(ctx);
  });
  pi.on("session_shutdown", () => {
    if (file) try { rmSync(file, { force: true }); } catch {}
    file = undefined;
  });
  pi.on("agent_start", (_event: any, ctx: any) => { turn = true; writeState(ctx); });
  pi.on("agent_settled", (_event: any, ctx: any) => { turn = false; writeState(ctx); });
  pi.on("ui_prompt_start", (_event: any, ctx: any) => { waiting = true; writeState(ctx); });
  pi.on("ui_prompt_end", (_event: any, ctx: any) => { waiting = false; writeState(ctx); });
  pi.on("model_select", (_event: any, ctx: any) => writeState(ctx));
}
