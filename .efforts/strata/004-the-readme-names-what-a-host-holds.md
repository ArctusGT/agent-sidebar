## The README names what a host holds

**Category:** bug
**Summary:** The README's list of what `host-side` carries leaves out `strata`, and the `strata` command's help repeats the default model its code sets
**Status:** ready-for-agent
**blocked-by:** []

**Current behavior:**
The README's prose list of what `host-side` holds names the scripts, the
skills and the pi extension, and not the `strata` command, though the next
paragraph describes it. The `strata` command's help names the default model
as a value, and the code sets the same value again, so the two can drift.

**Desired behavior:**
- The README's list of what `host-side` holds names everything `host-side`
  lists, `strata` included
- The `strata` command's help says it uses the Strata provider and its
  model, without restating the model's name the code sets
- The measured exit statuses stay in the help, as strata/002 asked

**Key interfaces:**
- `host-side`, the list the README describes
- The `strata` command's `--help` header

**Acceptance criteria:**
- [ ] Every name `host-side` lists appears in the README's description of it
      (validated by: test)
- [ ] The model's name appears once in the `strata` command, where the code
      sets it (validated by: test)

**Out of scope:**
- Whether a linked file under `needs/` should leave the whole host
  untouched or only itself: a decision put to the Maintainer
- install.sh finding `pi` on its own PATH where `push` also looks in
  `~/.local/bin`
