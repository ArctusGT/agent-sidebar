## Hotkeyed repos above the hosts

**Category:** enhancement
**Summary:** Sidebar entries are no longer numbered by their place in the list. A number, `1`…`9` or `0`, is only ever set by `M-Shift-N`, and the repos holding one are listed in their own area above the hosts, in number order, each labelled with a coloured `host:` before its repo
**Status:** ready-for-closure
**blocked-by:** [standalone/005-keybindings-from-a-user-file]

**Current behavior:**
Each repo group's first entry is numbered if it is in a tmux pane. A repo
pinned with `M-Shift-N`, or with `alt-p` in the sidebar, keeps its number
and the rest take the numbers no pin holds, in list order, so an entry's
number shifts as sessions come and go. Numbers run `1`…`9`; in the pins
`0` means unpinned. Pinned repos stay under their host's heading.

**Desired behavior:**
- No entry is numbered unless its repo holds a hotkey; nothing takes a
  number from its place in the list
- `M-Shift-N`, for `N` in `1`…`9` and `0`, gives `N` to the repo on show in
  the right pane, taking it from any repo that held it. Pressed for the
  number that repo already holds, it removes it. Other repos' numbers never
  change, so `1`, `2`, `4`, `7` alone may be held
- `M-N` shows the session of the repo holding `N`; `M-0` is the tenth
- Repos holding a number are listed in a new area above the first host's
  heading, in number order (`1` … `9`, then `0`), and no longer under their
  host. Each is labelled `host:` in its host's colour, then its repo, as
  `remote-1:agent-sidebar`; the workstation's entries carry its own heading
  as their host
- A repo holding a number with no session is shown in its slot, dimmed;
  `M-N` on it starts a session in that repo on its host, as `alt-o` does
- `alt-p`, the in-sidebar pin, is gone. `M-Shift-N` is the only way to set
  or remove a number
- The edge keys' next and previous numbered entry step through the hotkey
  area in number order; stepping onto a repo with no session starts one,
  as `M-N` does
- A hotkeyed repo on a host that does not answer shows `unreachable` in its
  slot in place of `no session`
- A number held for a host the hosts file no longer lists shows dimmed as
  `host:repo`, `unknown host`, and counts as released: `M-N` on it starts
  nothing and says `no host <name> for hotkey N` in tmux's message line, and
  `M-Shift-N` of that number on another repo takes it as usual

**Key interfaces:**
- The pins file: `0` becomes a slot, so removal needs another encoding
  than number `0`; existing pins files keep their numbers
- The rows the loop renders: the hotkey area, its entries' `host:` label,
  and the placeholder row for a repo with no session
- standalone/005's action table: `jump-0` on `M-0` joins `jump-1`…`jump-9`,
  and the `pin` action is removed. The usual tmux's `M-Shift-0` (`M-)`)
  binding is dotfiles', wired as `M-Shift-1`…`M-Shift-9` are

**Acceptance criteria:**
- [x] With no pins, no entry in the sidebar shows a number
- [x] Giving `1`, `2`, `4` and `7` to four repos across two hosts lists
      them above the hosts in that order, each with its coloured `host:`,
      and none under its host; `M-4` shows the third of them
- [x] `M-Shift-4` on the repo holding `4` removes it; `1`, `2` and `7` stay
      on their repos
- [x] `M-Shift-0` gives `0`, listed last in the area, and `M-0` reaches it
- [x] A hotkeyed repo whose sessions all end stays in its slot, dimmed,
      and `M-N` starts a session there
- [x] Stepping with the edge keys onto a hotkey with no session starts one
- [x] A hotkeyed repo on an unreachable host reads `unreachable`
- [x] A hotkey on an unlisted host shows dimmed as `unknown host`; `M-N`
      starts nothing, and `M-Shift-N` of its number on another repo takes it
- [x] `alt-p` in the sidebar no longer pins, and the README's keys and
      keybindings tables say so

**Out of scope:**
- More than ten hotkeys
- Reordering the hotkey area other than by number
- dotfiles' `M-Shift-0` binding in the usual tmux
