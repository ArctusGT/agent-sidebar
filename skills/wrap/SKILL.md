---
name: wrap
description: Report what stops this session being closed: uncommitted work, work needing a slice or handoff. Changes nothing. The sidebar picker's `:wrap` types it.
disable-model-invocation: true
---

The Maintainer is about to close this session and wants to know what the close would lose. Report from your own work in this conversation and from the repo's state; change nothing.

1. **Uncommitted work.** Run `git --no-optional-locks status --short` in each repo and worktree this session worked in. Sort every changed path into *mine* (this session wrote it) or *someone else's* (it was already there, or another agent or the Maintainer wrote it). Name each path with its group. Done when every path in the status is in a group.
2. **Work that outlives the context.** List each of these this session holds only in the conversation: a task begun and not finished, a finding or decision recorded nowhere in the repo, a question left with the Maintainer. For each, say whether it needs a slice raised or a handoff written. Done when every thread you worked on is either listed or finished.
3. **Report.** Give 1 then 2 in a few lines. When both are empty, say so in one line: nothing is left, closing loses nothing.

Reading is the whole job: leave the files, the index and the history as they are (no commit, no handoff, no slice), and leave the session running. Closing is the Maintainer's, with `M-w`.
