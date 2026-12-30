## Clawd waits on running shells

**Category:** enhancement
**Summary:** An idle session with background shells still running animates its clawd, as an idle one with subagents running squats, so a turn that is over but still has work running reads apart from one that is done
**Status:** ready-for-closure
**blocked-by:**

**Current behavior:**
A session's clawd runs while it works, squats while idle with subagents
running, looks about and waves while waiting, and otherwise stands still.
An idle session with Bash commands still running in the background (a dev
server, a long build) shows an orange `$N` beside its state, and its clawd
stands still like a session with nothing running.

**Desired behavior:**
- An idle session with shells running, and no subagents, plays an animation
  of its own, 6 s (48 frames) at 8 frames a second: standing 1.5 s, his left
  arm up beside his eyes and his eyes left, checking a watch, 1.5 s, standing
  0.5 s, a glance right 0.5 s, standing, a second glance 0.5 s, and standing
  again. The glance is the wait's own pose (`Wait { eyes: Right }`); the
  watch, `Wait { eyes: Left, arm: 2 }`, is a new combination of the wait's
  fields that the wait never takes
- Clawd is purple, the theme's `#9d7cd8`, while that animation plays, and grey
  in every other idle state. No bandana takes that purple
- Subagents running take precedence: a session with both squats, as today
- Each session's animation runs at its own phase from its session id, as the
  squat and the wait do
- The orange `$N` label stays as it is
- A waiting session with shells running animates as waiting does today

**Key interfaces:**
- `Clawd::animation` in `frames.rs`, which picks a session's poses from its
  state, subagents and now shells
- The new poses, drawn as the existing ones are, 16 by 12 in `pose()` rows

**Acceptance criteria:**
- [x] An idle session with `shells` > 0 and no subagents running cycles the
      new poses, at a phase from its id
- [x] An idle session with `shells` > 0 and no subagents running is purple,
      and any other idle session grey (validated by: test)
- [x] An idle session with both shells and subagents running squats
- [x] Working, waiting and idle with nothing running animate as before
- [x] **Maintainer:** On the Mac, an idle session running a dev server reads
      apart from a finished one at a glance

**Out of scope:**
- The `$N` label
- How shells are counted (standalone/008)

**Context:**
- Branch `prototype/clawd-poses`, `crustasium-loop poses`: the
  candidates the Maintainer chose from; `$ D B then C` is this animation,
  its frame counts in `proto_candidates`
