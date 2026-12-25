// pi-session.sh's stand-in for pi: loads agent-sidebar's pi extension as pi
// would, hands it the events named one per line on stdin, and prints `done`
// after each. Its first line out is its pid, which is the pid the extension
// records.
//   node pi-driver.mjs EXTENSION SESSION_ID PROVIDER
//   PI_MODE  the mode pi reports (default tui)
//   PI_CWD   the directory pi reports
// An event line is a pi event name; `model_select PROVIDER` also changes the
// model's provider first. Touches only what the extension does.
import { createInterface } from "node:readline";

const [extension, sessionId, provider] = process.argv.slice(2);
const handlers = {};
(await import(extension)).default({ on: (name, handler) => (handlers[name] = handler) });
const ctx = {
  mode: process.env.PI_MODE ?? "tui",
  cwd: process.env.PI_CWD,
  model: { provider },
  sessionManager: { getSessionId: () => sessionId },
};
console.log(process.pid);
for await (const line of createInterface({ input: process.stdin })) {
  const [event, arg] = line.split(" ");
  if (event === "model_select") ctx.model = { provider: arg };
  await handlers[event]?.({}, ctx);
  console.log("done");
}
