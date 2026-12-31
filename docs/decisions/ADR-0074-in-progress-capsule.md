# ADR-0074: The In Progress capsule (amends ADR-0052 D6)

Status: **Accepted** (owner decision Q-51, 2026-12-12: every question answered with its recommended option, (a); a phone's call that rings has two buttons, Q-138 of 2026-12-26, ADR-0103; amended on 2026-12-31, below: the drop, the large capsule, music, messages, the next event, held files); built on
2026-12-12 (`shell/menubar/OngoingCapsule.qml`, `shell/platform/Ongoing.js`; the built behaviour in `docs/specs/menubar.md`) · Date: 2026-12-12 ·
Decider: owner · Related: ADR-0052 (ongoing activities: the bus service, the identity, the lock, the menu bar items and the
popover), ADR-0068 (the direction change), ADR-0073 (the pixel grid), cahier des charges § 6.1 (menu bar), R-4.1.8, R-7.3,
R-7.7, R-8, owner decisions Q-19, Q-22, Q-42, Q-46, Q-47 · Number: 0074 (the next free number after ADR-0073, itself
proposed in #69; renumber at merge if another change took it)

## Context

ADR-0052 shows what is going on (a copy, an install, a timer, a call, a command run with `grassfield-ongoing`) as a compact
item in the menu bar, and its details in a popover on a click. Nothing comes forward by itself: a copy that finishes or a timer
that ends changes a few digits in the bar, then the item goes. On 12 December the owner asked whether Grassfield could have
"an effect like the island" of another system's phones: activities that grow out of the top of the screen when something
happens, then fold back.

The habit is worth keeping: what is going on is glanceable at the top of the screen, and an event worth seeing comes forward
for a moment without a notification. The form is not: a black pill at the top centre that changes shape round a camera is
another system's own drawing and name (CLAUDE.md § 3), a desktop has no camera notch to justify it, and it would fail gate
D1b ("not a Mac" in three seconds, `docs/testing/d1-protocol.md`). The test of CLAUDE.md § 2: familiar in the habit,
different in the form.

What Grassfield already has to build on: the In Progress item and its popover (ADR-0052), the transparent menu bar with its Mist
band (Q-19), Highland Mist, the horizon line, the Sprout gesture (`docs/design-system.md` § 8: grow from where it comes from,
overshoot 3 %, settle), the one hover rule (Q-46), the blur rule for fades (Q-47), the active display (Q-22), Calm (Q-42).

## Proposed decision

### P1. Three states of one activity, all from its own place in the bar

1. **Item** (as built, ADR-0052 D6): the kind's symbol and its short text in the menu bar, right of the third-party status
   items.
2. **Capsule** (new; the word names the state, not a pill shape: its corner is `radius.menu`, P4): the item grows *downward from
   its own place* into a capsule of Highland Mist hanging just under the bar,
   its leading edge under the item's leading edge, never centred on the screen. One row: the publishing app's icon (the
   desktop entry the bridge verified, 20 px, an optical size), the title (Inter 13/600, elided with its tooltip, R-8.5), the
   time or the percent (tabular figures), and the progress as a **horizon line** along the capsule's lower edge
   (`accentLine`, the line weight of the Dock, its length the progress; an indeterminate activity's line is pale and pulses as
   the Dock's launching line, still under Reduce Motion). No button in the capsule: a click opens the popover.
   (ADR-0103, lot C3: one exception, a phone's call that rings, with Decline and Answer.)
3. **Popover** (as built): the details and the app's buttons, on a click on the item or on the capsule.

### P2. When the capsule shows

- **At a moment**: an event of an activity brings its capsule forward for `ongoing.momentMs` (4 s), then it folds back into its
  item: the end of a timer, a transfer or an install that finishes or fails, an incoming call, an activity that starts
  (option, Q-51.1). The moments are read by the shell from what ADR-0052 already sends (an `ongoing-end` after a progress at
  1 is "done"; a timer at its `ends` is "done"; a call that starts is "incoming"; an end before completion is "stopped"): **no
  change to `org.grassfield.Ongoing1`** in this proposal. A failure an app wants to say keeps its notification.
- **On hover** (option, Q-51.4): resting on the item shows the capsule after the tooltip delay; leaving folds it.
- **One at a time**: a new moment replaces the shown capsule; moments that come together are shown one after the other, at most
  `ongoing.momentQueueMax` (3), the newest last.
- **Never** while the session is locked (ADR-0052 D4: redacted, no capsule), over a full-screen window (the bar is hidden
  there), while a menu or a popover of the bar is open, or (option, Q-51.2) while Calm holds alerts.
- **Where**: on the active display only (Q-22), the display the banners and the OSD use.

### P3. Motion

- **Comes**: the Sprout gesture from the item: the capsule grows from `motion.sproutFrom` (85 %) about the item's lower edge,
  overshoots `motion.sproutOvershoot` and settles, in `motion.sproutDuration` (350 ms) on `motion.curveSprout`. Its blur follows
  the scale (a region that follows an item ignores its scale: UI audit of 2026-12-12, O6) and is asked for from half the fade in (Q-47).
- **Goes**: it folds back into the item in `motion.normal` (220 ms) on `motion.curveExit`, the item's text taking over.
- **Reduce Motion**: a fade in place within `motion.reducedMax` (100 ms), no scale, no movement (R-7.3).
- Hover follows Q-46 (at once in, a fade out); nothing moves under the pointer during a click.

### P4. Look

- Mist of the **menu** class (the density of menus and popovers, `mist.class*`), the menu elevation's shadow
  (`shadow.menu*`) kept inside the bar's layer margin (no clipped shadow, UI audit O10), the corner of the system's scale for its
  role: a menu-class surface hanging from the bar takes the menus' and groups' corner, `radius.menu` (12, owner decision Q-11),
  never the Full role of a pill (half its height, 18: a capsule of that shape was neither on the scale nor clear of another
  system's form; owner remark of 12 December). The dew rim and the matt edge of every Mist, on the pixel grid (ADR-0073). Opaque under Reduce Transparency; edge doubled
  under Increase Contrast.
- Height `ongoing.capsuleHeight`: the menu bar's height plus `spacing.md` (36 px); the gap to the bar `spacing.xs`; at most
  `ongoing.popoverWidth` wide, at least the item's own width.
- Text and line colours on the Mist pass A2 (4.5:1 text, 3:1 the line) on every Mist level, both appearances; the line falls
  back to the text colour where the accent line does not hold 3:1 (as every ring and line on the Mist).

### P5. Accessibility

- A moment is announced once to assistive technologies, politely (an accessible notification: "<App>: <title>, done"), never
  read again while the capsule stays; the capsule takes no keyboard focus (nothing is stolen).
- From the keyboard: the item is in the bar's keyboard navigation (Ctrl+F2) as today; Down opens the popover; Esc folds a shown
  capsule.
- Every state has a word or a shape besides its colour (done: a check symbol; failed or stopped: the word; R-8.4).

### P6. What does not change

The bus service, the identity from the kernel, the limits and lifetimes, the lock redaction and the menu/1 lines of ADR-0052
D1 to D5; the item and the popover of D6; the producers of D7. This proposal adds a shell surface and tokens only.

## Tokens to add (with Q-51)

| Token | Value | Source to write |
|---|---|---|
| `ongoing.capsuleRadius` | 12 | ref `radius.menu`: the corner of the system's scale for a menu-class surface, never a pill |
| `ongoing.capsuleHeight` | 36 | `menubar.height` + `spacing.md` (ref and plus): one row of the body size with the menu's padding |
| `ongoing.capsuleGap` | 4 | ref `spacing.xs`: under the bar's lower edge |
| `ongoing.capsuleMaxWidth` | 300 | ref `ongoing.popoverWidth`: the capsule never outgrows the popover it opens |
| `ongoing.capsuleIconSize` | 20 | the optical size 20 (Q-49) |
| `ongoing.capsuleLineThickness` | 2 | ref `dock.lineThickness`: the horizon line's weight |
| `ongoing.momentMs` | 4000 | how long a moment stays: long enough to read a title, short enough not to sit over the content (an ambient timing, not an interface motion) |
| `ongoing.momentQueueMax` | 3 | moments waiting their turn |

Motion uses the existing `motion.sprout*`, `motion.normal`, `motion.curveExit` and `motion.reducedMax`; no new duration.

## Consequences

- One new shell surface (`shell/menubar/OngoingCapsule.qml`, in the bar's own layer: it is part of the bar and must not be a
  second layer surface under it), a moment model in `shell/platform/Ongoing.js` (pure, tested), tokens, the spec
  (`docs/specs/menubar.md`), the design system (§ 12.5) and the lexicon if the name changes (Q-51.5). No new service, process,
  bus interface or dependency.
- Gate D1b: the capsule is shown in a fourth capture (a moment over the desktop), judged by the panel as the others; a failure
  sends the form back to the owner before any release.
- Risks: crowding of the bar's right side on a 1366 × 768 screen in French (the capsule hangs under the bar and covers the top
  of a window for 4 s: Q-51.1 decides how often); the Mist blur of a scaled surface in the bar's layer (the live checks of the
  UI audit of 2026-12-12, C1 and O6, come first).
- Tests to write with the build: the moment model (which events make a moment, the queue, Calm, the lock, full screen),
  the capsule's geometry on the pixel grid at 1, 1.25 and 2 (`tst_pixelgrid`'s walk), Reduce Motion, the accessible
  announcement; a visual scenario for the finish matrix (`tests/visual/scenarios/`).

## Questions for the owner (Q-51)

Answered on 2026-12-12: 1 (a), 2 (a), 3 (a), 4 (a), 5 (a) (cahier des charges § 13, Q-51).

1. **When does the capsule come forward by itself?** (a) at moments only: done, failed or stopped, a timer's end, an incoming
   call (recommended); (b) also when an activity starts; (c) never by itself: on hover or never, the popover on a click.
2. **Calm**: (a) no moment while Calm holds alerts, but an incoming call from an app Calm allows (recommended); (b) no moment at
   all during Calm; (c) Calm does not change the capsule.
3. **What the capsule shows**: (a) one row: icon, title, time or percent, the horizon line (recommended); (b) two rows, with the
   subtitle and up to two of the app's buttons.
4. **Hover**: (a) resting on the item shows its capsule after the tooltip delay (recommended); (b) hover only shows the tooltip,
   the capsule comes at moments only.
5. **Name**: (a) keep « En cours » / "In Progress" (built, translated; recommended); (b) a word of the lexicon of its own (to
   propose with the owner, § 13 of the design system); the Now Playing item stays « En cours de lecture », which (a) keeps
   close.

## Amendment of 2026-12-31: one capsule for everything short (owner decisions Q-190 and Q-191)

The owner asked for a capsule that does more and belongs more to the system. What stays from the decision above: its place under its item, never centred, never black,
the menus' corner, one at a time, the lock, full screen, Calm. What changes:

1. **It comes as a drop** (ADR-0126), in place of P3's Sprout: from under its item, on a neck of Mist, and back the same way. Menus, popovers and the rest keep their
   motion (Q-191).
2. **It has a large size.** A click on the item or on the small capsule opens it in place: the details that the popover had, with their buttons. The popover stays for the
   keyboard and while a menu tracks the pointer (a capsule never takes the keyboard). This amends P1's third state.
3. **Another activity stands beside it** as a small drop that leaves the large one's side; a click on it changes places. One only: the last one that started.
4. **Music is one of them**: at rest or on a click, its cover, title, time and commands. It makes no moment: a song that changes is not news.
5. **The short messages of the system use it** in place of the OSD's card on the display where a bar can show it: volume, brightness, keyboard light, microphone, the mains
   plugged in, headphones that come. They hold nothing up and wait for nothing: a moment or an open capsule keeps the card. Under Calm those that nobody asked for (mains,
   headphones) are not said.
6. **The next event of the day** has an item from the minutes of its reminder to its start, or while one can still join it.
7. **Files can be put down on the bar** and carried: their places are kept in memory, nothing is copied, moved or written, and the shell's end forgets them. They go to a
   paired phone or computer (`connect/1`, `send-files`), are taken back by a drag, or are put down.
8. **A timer can be paused** from its capsule.

Consequences: `connect/1` gains one line from the shell, bounded like the others (64 absolute paths, whole or refused; the helper checks each again as it does for the
chooser's). No new service, process or dependency. Nothing new is sent or kept without a click, so `PRIVACY.md` does not change.
