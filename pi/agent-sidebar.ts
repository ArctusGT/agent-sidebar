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

const dir = join(process.env.XDG_STATE_HOME || join(homedir(), ".local/state"), "claude-sessions");

export default function (pi: any) {
  let file: string | undefined;
  let sessionId: string | undefined;
  let turn = false;
  let waiting = false;

  // rewrites the state file; `since` stays unless the derived state changes
  function record(ctx: any) {
    if (!file) return;
    try {
      const state = waiting ? "waiting" : turn ? "working" : "idle";
      const now = Math.floor(Date.now() / 1000);
      let old: any = {};
      try { old = JSON.parse(readFileSync(file, "utf8")); } catch {}
      const body = {
        session_id: sessionId,
        pid: process.pid,
        cwd: ctx.cwd,
        tmux_pane: process.env.TMUX_PANE,
        agent: "pi",
        provider: ctx.model?.provider ?? null,
        waits: waiting ? ["main"] : [],
        turn,
        state,
        since: old.state === state ? old.since : now,
      };
      mkdirSync(dir, { recursive: true });
      const temp = `${file}.tmp.${process.pid}`;
      writeFileSync(temp, JSON.stringify(body) + "\n");
      renameSync(temp, file);
    } catch {}
  }

  pi.on("session_start", (_event: any, ctx: any) => {
    if (ctx.mode !== "tui" || !process.env.TMUX_PANE) return;
    sessionId = ctx.sessionManager.getSessionId();
    file = join(dir, `${sessionId}.json`);
    turn = false;
    waiting = false;
    record(ctx);
  });
  pi.on("session_shutdown", () => {
    if (file) try { rmSync(file, { force: true }); } catch {}
    file = undefined;
  });
  pi.on("agent_start", (_event: any, ctx: any) => { turn = true; record(ctx); });
  pi.on("agent_settled", (_event: any, ctx: any) => { turn = false; record(ctx); });
  pi.on("ui_prompt_start", (_event: any, ctx: any) => { waiting = true; record(ctx); });
  pi.on("ui_prompt_end", (_event: any, ctx: any) => { waiting = false; record(ctx); });
  pi.on("model_select", (_event: any, ctx: any) => record(ctx));
}
