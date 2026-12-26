# ADR-0100: An everyday action does not lose work

Status: Accepted as built (written on 2026-12-26 for what 1.0.0-rc15 ships and the lots of 26 December extend; by the lead's
delegation, the owner may reopen it) · Date: 2026-12-24 · Decider: owner (the usage audit of 24 December, T7, accepted as a whole) ·
Amends: ADR-0035 Q18 (the default of the question about a taken name) · Related: ADR-0011 (one launch path), ADR-0022 and ADR-0029
(file operations), ADR-0038 (Activity), ADR-0051 (Memos) · The audit's register cited ADR-0082 and ADR-0083, never written under those numbers

## Context

Several ordinary gestures could lose work, or look as if they had: opening an app that was already open started it a second time; the question about
a name already taken proposed Replace first; closing the last window of Files during a copy hid the copy; an archive could not be stopped; Stop, in
Activity, did not say what it does.

## Decision

1. **Opening an app that is open brings its window forward** (`Apps.open`, docs/specs/search.md). A new window is asked for by its own command.
2. **A name already taken: Keep Both is the default** where there is a question, and what happens where there is none (the desktop, a folder of
   the Dock). Replace is a choice the person makes, never Return's.
3. **Work under way outlives the window that started it**: the progress window of Files stays until the end, and everything that takes time has a Stop.
4. **An action that ends something says what is lost** before it is chosen (Activity's Stop, Log Out, a memo deleted), and what can be undone has
   its Undo.
5. **"Close" puts away, "Delete" deletes.** The two are never one gesture.

## Consequences

- A new action that ends, replaces or deletes is judged on these five points, in its spec, before it ships.
- An exception is written where it is: Restart, Shut Down and Log Out have their action as the default button, because their question
  acts by itself when its time is up (docs/design-system.md section 12.10).
