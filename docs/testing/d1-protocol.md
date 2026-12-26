# Gate D1: difference from macOS

Gate D1 replaces F1 (ADR-0068 D-8; cahier des charges § 11, thresholds confirmed by the owner, cahier Q-5). F1 checked that
Grassfield looked like macOS 27; D1 checks that it does not, while the habits stay familiar. It has three parts: D1a is
automatic, D1b is a blind test with people, D1c is the legal review.

## D1a: colours, automatic

- **Reference list**: the 62 colours of `test_no_token_copies_a_macos_system_colour`
  (`tests/visual/test_contrast_tokens.py`) plus the 48 system colours of Apple's Human Interface Guidelines: twelve colours
  in light, dark, increased-contrast light and increased-contrast dark.
- **Every chromatic token colour**: CIE76 ΔE ≥ 9 from every colour of the list. Neutrals (HLS saturation under 0.08) are
  exempt.
- **Identity colours** (the accents, Terre, the capsule's colours): ΔE ≥ 20.
- **Provenance**: no new or changed token whose `source` cites a macOS measurement (cahier R-5.1.2); the count of tokens
  whose source cites macOS only goes down, to zero on the surfaces the 1.0 ships.
- **Supplementary measure** (not a gate): the palette colours (cahier § 1) at CIEDE2000 ≥ 9 from the HIG colours and the
  system greys, except Surface claire, an almost neutral ground.
- **Tools**: the extended test and the provenance test land in lot 1. A new colour is found with the nudge method of
  `docs/design-system.md` § 2.4.

## D1b: blind test

The thresholds, the panel size and the three captures are the cahier's; the fourth is ADR-0074's. The rest (who may sit on the
panel, the screen, the order, how long the brand kit is shown, what counts as recognised) is the integrator's proposal where the
cahier is silent; the owner can change it before the first run.

### Panel
- At least **8 people**, at least **4 of them Mac users** (a Mac as their main computer for a year or more).
- Nobody who worked on Grassfield or saw its mockups. Record for each person: Mac user or not, and which other systems they
  use daily. No name in the report.

### Material
- **Four captures**, taken with `just shot` at 1920 × 1080, scale 1.25, in the default settings, those a new
  account starts with (`config/defaults/grassfield.json`: dark appearance, default accent, Mist level, the default Dock form Ligne
  d'horizon, the default Grassfield wallpaper). People are asked about what they would really see first, so the verdict is the dark
  set's; the same captures in light are a second set, reported apart like the Étagère's:
  1. **the desktop**: menu bar, Dock, desktop icons, no window;
  2. **an app window**: Files or Settings, active, over the desktop, with its capsule and sidebar visible;
  3. **the Overview**: three named desktops and four windows, one of them minimized.
  4. **the In Progress capsule** (ADR-0074, owner decision Q-51: a fourth capture, judged as the others): the desktop of capture 1
     with a "done" moment out, its capsule hanging under its menu bar item. In the nested session, within the moment's 4 s:
     `tests/visual/ipc.sh menubar ongoingTest transfer "Copying 3 items to “Docs”" 1`, then
     `tests/visual/ipc.sh menubar ongoingTestEnd` and `just shot d1b-capsule` (or the scenario
     `tests/visual/scenarios/ongoing-capsule.sh`, which checks that the capsule is out before it captures). A failure sends the
     capsule's form back to the owner before any release.
- A second set with the **Étagère en Brume** Dock form, shown to a separate half of the panel or after the first set: its
  result is reported apart and goes to the legal review (D1c); D1b is judged on the default form.
- No Grassfield name, logo or wallpaper credit may be readable at the shown size beyond what the default desktop shows; the
  menu bar's mark stays (it is part of the form).
- The brand kit sheet (`branding/brandkit-proposal/`, palette v2 and Fraunces) for the second question.

### Procedure
For each person, in a quiet place, on a screen of at least 24 inches or a laptop at full screen:
1. Say only: "You will see four screens of a computer, one at a time, each for a few seconds."
2. **Question 1, "not a Mac"**: show each capture full screen for **3 seconds**, then a grey screen. Ask: "Was that a Mac?"
   Record yes, no or unsure, and the time to answer. Unsure counts as a failure.
3. Show the brand kit sheet for 20 seconds, without comment.
4. **Question 2, "Grassfield"**: show each capture again, in a new order, for **5 seconds**. Ask: "Which system is it?"
   Record the answer. "Grassfield", or a description that names its brand kit's elements, counts as recognised.
5. Ask, last and open: "What told you?" Record the words; they say which forms carry the identity.

### Pass
- Question 1: at least **7 of 8** people (or the same share of a larger panel) answer "no" for **every** capture, within
  3 seconds.
- Question 2: at least **6 of 8** people recognise Grassfield for every capture, within 5 seconds.
- A capture that fails on its own names the form to rework (cahier § 11): the Overview reopens its layout (cahier Q-13);
  the desktop and the app window send the capsule, the Dock form, the Mist, the colours or Fraunces back to their lots.

### When
- A first D1b at the **end of lot 3**, on the desktop and app-window captures. If it fails, the forms are reworked before
  lot 4.
- The full D1b (four captures, both Dock forms) in lot 7, before rc10.

### Report
One file per run in `docs/testing/runs/`, `<UTC stamp>-d1b.md`: the commit and build of the captures, the captures' hashes,
the panel (anonymous rows), each answer with its time, the two verdicts and the open answers. The captures themselves stay out
of the tree.

### Status (2026-12-02, lots 1 to 6 built)
- Ready: the protocol above, the default settings it names (the Horizon line Dock form, the Mist level, palette v2,
  Fraunces), and both Dock forms (Settings > Desktop and Dock > Dock form, or `qs ipc call dock form horizon|shelf` with
  the visual fixtures).
- Not run: the first D1b of lot 3 and the full D1b of lot 7. Both need a panel of people (at least 8, 4 Mac users) and
  the three captures from a live session (`just shot` at 1920 × 1080, scale 1.25): the integrator's container has no
  Hyprland session to take them. The run reports go to `docs/testing/runs/`; the legal review's packet is
  `docs/legal/d1c-review-packet.md`.

## D1c: legal review

The legal review that master-prompt § 14 asked for, now on the new direction, before any public release. Its input: the D1a
result, the D1b reports of both Dock forms, the list of habits kept (cahier § 1) and the forms that differ. This file draws no
legal conclusion.
