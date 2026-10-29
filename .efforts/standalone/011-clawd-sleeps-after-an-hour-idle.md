## Clawd sleeps after an hour idle

**Category:** enhancement
**Summary:** A session idle for more than an hour, with nothing running, shows its clawd asleep, so the sessions in recent use stand out from the ones left for days
**Status:** ready-for-agent
**blocked-by:**

**Current behavior:**
An idle session with nothing running shows its clawd standing still,
whether it went idle a minute or days ago; only the `idle 3h`, `idle 212h`
age beside it tells them apart.

**Desired behavior:**
- An idle session whose idle age is over an hour, with no subagents or
  shells running, shows its clawd asleep, a 6 s cycle of 12 poses that each
  hold a whole half-second:
  slumped as he squats, with no floating ribbon and his eyes shut to a
  pixel each; a `z` three pixels square, in his body's colour, rises up and
  off to the right above his head, and as it rises he breathes in, his belly
  filling the ground between his outer feet, then out once it has gone. In
  order, the 12 poses are:
  1. slumped
  2. slumped
  3. slumped, the `z` at its first place
  4. breathing in, the `z` at its first place
  5. breathing in, the `z` higher and to the right
  6. breathing in, the `z` at its last place, highest and furthest right
  7. breathing in, the `z` gone
  8. slumped, breathing out
  9. slumped, breathing out
  10. slumped, at rest
  11. slumped, at rest
  12. slumped, at rest

  Poses 8 and 9 are the breath out, and the 3 added rest poses are 10 to 12,
  so he is slumped from 8 to 12 for 2.5 s before the next breath.
- Under an hour, or with anything running, it animates as it does without
  this slice
- It wakes, back to its usual animation, as soon as its state changes or
  something starts running in it
- While only sleepers move, the loop renders at 2 frames a second; it goes
  back to 8 as soon as any other clawd moves, and to none when nothing does,
  as today

**Key interfaces:**
- `Clawd::animation` in `frames.rs`, which picks a session's poses from its
  state, its idle age and what it has running
- The idle age the status line already shows (`since`)
- The loop's frame rate, 8 a second while a clawd moves

**Acceptance criteria:**
- [x] An idle session idle for over an hour with nothing running shows the
      sleeping poses
- [x] At just under an hour, or with subagents or shells running, it does not
- [x] A sleeping session wakes on a state change within one gather
- [x] With only sleeping and standing sessions listed, the loop renders 2
      frames a second, and 8 once a session works, waits or squats
- [ ] **Maintainer:** On the Mac, the day-old sessions read as asleep at a
      glance

**Out of scope:**
- Hiding or collapsing old sessions
- Changing the idle age shown

**Context:**
- Branch `prototype/clawd-poses`, `claude-sidebar-loop poses`: the
  candidates the Maintainer chose from; `zz D belly + z` is this animation,
  its poses `SLUMP`, `proto_z` and the belly row, its frame counts in
  `proto_candidates`

**For the Maintainer:**
- One hour is the threshold asked for; it could live in the config instead
  of the code if it wants tuning
