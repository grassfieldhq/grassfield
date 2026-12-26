# ADR-0068: Direction change: from macOS parity to "inspired by macOS, distinctly Grassfield"
Status: Accepted (lot 0, 2026-12-02: the owner handed over the cahier des charges v2.0, `docs/design-system.md` and `CLAUDE.md` and asked for the work on the new direction to start; merged with them). Before: Proposed, with the owner decisions of 2026-11-30 and 2026-12-01 recorded below, all direction questions settled · Date: 2026-11-30 · Decider: owner (direction, timing, material, typefaces, Dock position, side of the controls, names, D1 thresholds), integrator (lots, values) · Number: 0068 (next free: `docs/decisions/` ends at ADR-0067 and no file in the tree names ADR-0068 on ffab149)

Supersedes, in the parts listed in D-2: ADR-0003, ADR-0024 (all but its radii), ADR-0039, ADR-0040 (the owner's rule of 2026-10-28
and the ID decisions taken under it), ADR-0013 (UI name and staging), ADR-0015 (the look of the controls), ADR-0067 (the
"macOS 27 first" design rule). Retires gate F1. Adds gate D1.

## Context

### Where the tree stands (main 0cffbcb, 1.0.0-rc9 of 2026-11-21)
The product is nearly feature-complete for 1.0: menu bar with the global menu (ADR-0008), one Dock that follows the active
display, Overview, Search, Quick Settings, notifications, lock, polkit and idle (ADR-0010, ADR-0041), the compositor plugin
(titlebars, real minimize, tiling, Stages), the native apps (Settings, Files, Preview, Screenshot, Activity, Memos,
Store), FR and EN, the accessibility settings, and the gates P1 to P5, A2, C1, Q1 and Q3.

Its visual direction is macOS parity, by decision:
- **ADR-0003 (D5)**: "near-identical macOS 27 layout, proportions, typography scale, spacing and motion". It includes a
  reference-measurement method (macOS captures in `design/reference/`) and gate F1 (±1 px, side by side).
- **ADR-0024**: "Je veux la cohérence de Golden Gate et l'approche glass de Tahoe". Structure from macOS 27, glass from
  macOS 26, lensing planned compositor-side (§2.7). F1 owner rule: "no difference even on a careful inspection".
- **ADR-0040**: the owner's rule of 2026-10-28, "the closest to macOS 27, no technical step for the end user", under
  which ID-1 to ID-21 were taken. The same rule is the agents' delegation rule (quoted in ADR-0067's context).
- **Concrete traits** that make the session read as a Mac:
  - traffic lights at the top left (14 pt, 23 apart, #E83A52 / #E6C619 / #2DC47A, CIE76 ΔE ≥ 9 from the macOS list);
  - the Dock's wave magnification (`shell/dock/Magnify.js`), launch bounce, "poof", fanned stacks and running dot;
  - the Genie minimize (`compositor/src/GenieDraw.cpp`);
  - the macOS 27 window radius (16.5–16.7 pt, Hyprland `rounding = 17`, `rounding_power = 2.6`) and the measured
    shadows, menus and sidebars;
  - Inter chosen as "close to SF Pro", plus fontconfig aliases for `SF Pro`, `-apple-system`, `BlinkMacSystemFont` and
    `.AppleSystemUIFont`;
  - the Apps panel and Search with macOS 27's separate capsule;
  - Stages as a Stage Manager equivalent (a strip of thumbnails on the left).
- **Numbers**: `ui/tokens/tokens.json` cites macOS 658 times; the product code (shell, ui, apps, compositor, bridges,
  config) about 2,640 times.
- **Risk**: the README states that the visual identity "is close to macOS and carries trade-dress risk", and
  master-prompt §14 asks for a legal review before any public release.

What already holds for the new direction:
- no Apple product name in the 4,791 translated strings;
- Grassfield's own icons, sounds (dewdrop, meadow, reed, thistle, lantern, ember), cursors and wallpapers;
- the brand kit (`branding/brandkit-proposal/`): the "Deux reliefs" mark, the greens, and the story of the Grassfields
  highlands of West Cameroon;
- WhiteSur, dropped on 2026-10-21 (ADR-0017 amendment).

### The owner's brief (2026-11-30)
The cahier des charges (v1.0, then v1.1 at `docs/cahier-des-charges.md`): "Nous ne voulons pas un clone de macOS". Keep
the best experience ideas, reinterpret them with Grassfield's own identity, proportions, behaviours and philosophy. A user
must be able to say "this is not a Mac" in under 3 seconds. No traffic lights, no 1:1 proportions, no Apple names, a named
material of its own, no SF Pro and no clone of it.

## Question numbers: this ADR and the cahier des charges
This ADR numbers the owner's questions in the order they were asked (Q-1 to Q-21). The cahier des charges v2.0, § 13,
numbers the direction questions from the Dock silhouette on (Q-1 to Q-18), and rules, token sources and pull requests cite
the cahier's numbers. Concordance (added in lot 0):

| Cahier § 13 | This ADR | Decision |
|---|---|---|
| — | Q-1, Q-2, Q-3 | Timing (everything before 1.0), Highland Mist, Inter plus a display face |
| Q-1 | Q-4 | Dock floating and centred at the bottom |
| Q-2 | Q-5 | Fraunces |
| Q-3 | Q-6 | Controls on the left by default |
| Q-4 | Q-7 | Plateaux / Plateaus |
| Q-5 | Q-8 | D1 thresholds |
| Q-6 | Q-9 | Dock forms: Ligne d'horizon (default) or Étagère en Brume |
| Q-7 | Q-10 | The capsule |
| Q-8 | Q-11 | Material levels: Opaque, Mist, Light Mist |
| Q-9 | Q-12 | Typefaces validated |
| Q-10 | Q-13 | Colours validated, Terre for close on hover |
| Q-11 | Q-14 | Radii of macOS 27 |
| Q-12 | Q-15 | Squircle app tile kept |
| Q-13 | Q-16 | Overview layout kept |
| Q-14 | Q-17 | Lexicon adopted |
| Q-15 | Q-18 | Parental controls after 1.0 |
| Q-16 | Q-19 | Palette v2 |
| Q-17 | Q-20 | Horizon line on the active window |
| Q-18 | Q-21 | Rules and design files in English |

## Owner decisions (2026-11-30, asked with options)
- **Q-1 Timing.** Options: key elements before the public 1.0 (recommended), *everything before the public 1.0*, ship
  1.0 as it is and change in 2.0. **Answer: everything before the public 1.0.**
- **Q-2 Signature material.** Options: *Highland Mist* (recommended), reworked Grassfield glass, matte opaque by default.
  **Answer: Highland Mist (« Brume des hauts plateaux »).**
- **Q-3 Typeface.** Options: *Inter for text plus a distinctive display face* (recommended), change everything, keep
  Inter alone. **Answer: Inter for text plus a distinctive OFL display face.**

Second round (2026-11-30, the cahier des charges' § 13, asked with options):
- **Q-4 Dock silhouette.** Options: a floating shelf at the bottom left with the desktops strip (recommended), anchored
  edge to edge at the bottom, vertical at the left. **Answer (free text, given twice): "like the Mac's, but more
  original".** A follow-up offered three original forms ("two reliefs", "horizon line", Mist shelf); the owner kept the
  same answer. Recorded as: floating and centred at the bottom; the form of the shelf is chosen on captures in lot 3.
- **Q-5 Display face.** Options: Bricolage Grotesque (recommended), Manrope, Fraunces, test the three first. **Answer:
  Fraunces.**
- **Q-6 Side of the window controls.** Options: right with a left setting (recommended), right only, left by default.
  **Answer: left by default.**
- **Q-7 New name of Stages.** Options: Terrasses / Terraces (recommended), Plateaux / Plateaus, Groupes / Groups.
  **Answer: Plateaux / Plateaus.**
- **Q-8 D1 thresholds.** Options: as proposed (recommended), stricter, looser. **Answer: as proposed.**

Third round (2026-11-30, on the mockups of the canvas "Grassfield — maquettes de direction"):
- **Q-9 Dock form.** Shown: A "Deux reliefs" (recommended), B "Ligne d'horizon", C "Étagère en Brume". **Answer: B and
  C, the user chooses in Settings.** The default is B, the integrator's choice under D-1's delegation rule: it is the
  more distinct of the two, and D1b is judged on the default. The owner can change it.
- **Q-10 Window controls form.** Shown: A "Capsule", B "Segments" (recommended), C "Fermer + poignée". **Answer: A,
  the capsule.**

Fourth round (2026-12-01, the "Fondations" board):
- **Q-11 Material.** **Answer: the user chooses** among Opaque, Mist (default) and Light Mist, in Settings › Appearance.
- **Q-12 Typefaces.** **Answer: validated** (Inter for text, Fraunces for titles).
- **Q-13 Colours.** **Answer: validated**, with Terre `#9B4A35` for close on hover.
- **Q-14 Radii.** Shown: a Grassfield scale 4 · 8 · 22 · 32 kept 3 pt away from the measured macOS values. **Answer:
  "allons sur ce que fait macOS 27"**: the radii follow macOS 27.

Fifth round (2026-12-01, after the critique of the mockups against macOS 27; cahier des charges v2.0 § 13, Q-12 to Q-18):
- **Q-15 App icons.** Options: a non-squircle Grassfield tile (pebble or terrace), keep the squircle. **Answer: keep the
  squircle**, drawn by Grassfield (one light, two Mist layers, own glyph grid).
- **Q-16 Overview layout.** Options: "Terrasses" (desktops as tiers in depth), keep the current layout. **Answer: keep
  the current layout**: the named desktops row, the windows below, the minimized strip (O7). Reopened only if D1b fails.
- **Q-17 Lexicon.** **Answer: adopted as proposed** (Regard, Afficher la fiche, Arrêter une app, Le Fil, Silence, Calme,
  Coffre, Visionneuse…; cahier R-4.8.5).
- **Q-18 Parental controls.** **Answer: after 1.0.**
- **Q-19 Final colours.** Options: the tree's light accent `#195E3F` with the brand kit unchanged (recommended), one green
  `#26763F`, palette v2. **Answer: palette v2**: light accent `#27723F`, dark accent `#52AE71`, Encre `#0C1A15`, Brume tints
  `#E8F1E6` and `#17221C` (the dark tint kept at the luminance of the old one for A2), vegetal window, sidebar and field
  grounds; text colours keep their tested values.
- **Q-20 Active window.** **Answer: the horizon line**: a 2 px accent line on the active window's top edge, reduced shadow
  and grey selection when inactive.
- **Q-21 Language of the rules and design files.** **Answer: English** (`CLAUDE.md`, `docs/design-system.md`); the cahier
  stays in French.

## Decision

### D-1. The direction rule
**Familiar in habits, distinct in form.**
- *Habits that stay*: global menu bar, a floating Dock centred at the bottom (Q-4), window controls at the top left
  (Q-6), keyboard search, Super as ⌘, floating-first windows (ADR-0002, ADR-0036),
  the desktop focus model (ADR-0012), drag and drop, quick file preview with Space.
- *Forms that become Grassfield's own*: window controls, the Dock, the material, proportions, display type, motion,
  sounds, vocabulary.

The delegation rule "closest to macOS 27" is **abolished**. The new rule: *closest to the cahier des charges; where it is
silent, the most Grassfield option that keeps the macOS habit*. The agents' instructions are changed in lot 0: the "delegated
decisions" memory stays private, and `CLAUDE.md` becomes the public working rules for people and agents.

Amended in lot 0 (2026-12-02): this paragraph said that `CLAUDE.md` was not in the public tree. The cahier des charges
(R-0.5, lot 0 in § 12, annexe C) and the design system both place it in the tree, for contributors as well as agents, and
the cahier wins (R-0.5): `/CLAUDE.md` leaves `.gitignore`, and the maintainers' private instructions stay under the
ignored `/.claude/`.

### D-2. What is superseded, what stays
| ADR | Superseded | Stays |
|---|---|---|
| ADR-0003 | D5 parity; the reference-measurement method and F1; the traffic-light section; the font rationale "close to SF Pro"; the Apple-name fontconfig aliases; the icon stroke justified by macOS symbols (re-derived on Grassfield's scale) | Inter for text; Grassfield's own icons; no Apple asset ever; wallpaper provenance |
| ADR-0024 | macOS 26 glass, rims and specular highlights, §2.7 lensing, and the rest of the macOS 27 structure | The macOS 27 radii of §1 (Q-14); mechanisms reused with new values: per-surface classes, adaptive tint from the wallpaper luminance, slider remap (0 = opaque = Reduce Transparency), gate A2 |
| ADR-0039 | Values measured on macOS 27 (D-Q1 sheet buttons, D-Q4 fills as macOS 27) | One grammar for materials, controls, windows and accessibility settings |
| ADR-0040 | The owner's rule of 2026-10-28; ID-1 to ID-21 revisited one by one in lot 0 | The mark, the palette, "everything appears once, in its place", the transitions |
| ADR-0013 | UI name "Stages" (too close to Stage Manager), now Plateaux / Plateaus (Q-7); the left strip | The plugin model, transforms and input blocking |
| ADR-0015 | The look of the controls | The architecture: the shared framework draws the controls, the plugin draws third-party titlebars |
| ADR-0067 (Proposed) | "Spotlight of macOS 27 in structure and look"; D-11 "macOS 27 first" | The feature scope, privacy and confinement rules |
| ADR-0034, ADR-0066 (Proposed) | The macOS presentation of the clipboard history and of the floating capture thumbnail | Behaviour, privacy, storage |

Nothing in security (ADR-0010, ADR-0041, ADR-0065, R12), stability, packaging, the Omarchy coexistence, i18n or the
performance gates changes.

### D-3. The distinct elements
| Element | Today | New direction | Main files |
|---|---|---|---|
| Window controls | Three coloured lights, top left | One monochrome capsule holding close, minimize and zoom, glyphs visible at rest (Q-10); inactive: outline only; hover: accent tint, close in Terre with a white glyph; hovering or long-pressing zoom opens the tiling menu; colour for state only; tiling actions in the group; left side by default, right as a setting (Q-6); same look in apps and the plugin titlebar; distinguishable without colour. Because the position stays the Mac's, the group's form must read as different at first sight | `ui/Grassfield/Ui/WindowControls.qml`, `compositor/src/Titlebar.cpp`, `window.*` tokens |
| Minimize | Genie | A Grassfield "fold" toward the Dock icon; cross-fade under Reduce Motion | `compositor/src/GenieDraw.cpp`, `Minimize.cpp` |
| Dock | Floating centred shelf, wave magnification, bounce, poof, fan, dot | No magnification (not even as an option), no bounce, no poof, no fan; a line indicator whose length follows the window count; desktop-aware; floating and centred at the bottom (Q-4); two forms chosen in Settings › Desktop and Dock (Q-9): "Ligne d'horizon" by default (no shelf; the icons rest on a thin line that thickens under open apps) and "Étagère en Brume" (a Mist shelf with grain at the macOS 27 Dock radius, `radius.dock` 24); the form changes live | `shell/dock/`, `docs/specs/dock.md`, `dock.*` tokens |
| Material | macOS 26 glass | Highland Mist (D-4) | `ui/Grassfield/Ui/Material.qml`, `GlassTint.js`, `config/hypr/grassfield/looknfeel.lua` |
| Proportions | Radii, shadows, menus, sidebars measured on macOS | Radii stay macOS 27's (Q-14): windows and sheets 16.7 pt (Hyprland `rounding = 17`, power 2.6), menus and groups 12 with a 7 highlight, controls 6, popovers, panels and banners 18, Dock 24, alerts and search 26; their `source` now cites Q-14. Shadows, spacing, bars and sidebars follow the Grassfield scale | `looknfeel.lua`, `windows.lua`, `radius.*`, `shadow.*`, `menu.*` tokens |
| Display type | Inter Display | Fraunces (Q-5, D-5) | `typography.*` tokens, brand kit |
| Workspaces | "Desktop N" | Nameable and persistent | `shell/overview/`, `shell/platform/Compositor.qml` |
| Stages | Strip of thumbnails on the left | Renamed Plateaux / Plateaus (Q-7); window groups staged on tiers | `shell/plateaus/` (was `shell/stages/`), `compositor/src/Stages.*` |
| Search, Apps | macOS 27 capsule and panel | Grassfield layout on Mist; display face for group headers | `shell/search/`, `shell/launchpad/` |

### D-4. Highland Mist
- **Diffusion**: a soft, wide blur with restrained saturation.
- **Grain**: a static, tiled noise texture at low opacity (starting point 2–4 %, calibrated on captures). It is the
  recognisable trait and costs a texture sample, not a per-frame computation.
- **Tint**: vegetal (derived from Forêt `#173C2B` in dark, Surface claire `#F4F7F2` in light), never a neutral grey.
- **Edges**: a matte one-pixel edge in the surface's own tint; no specular rim.
- **Depth**: "two reliefs", a denser near plane and a lighter far plane.
- **Classes**: per surface (bar, Dock, panel, menu, notification, overlay, lock), reusing ADR-0024's class mechanism.
- **Modes**: Opaque (= Reduce Transparency), Mist (default), Light Mist, chosen by the user in Settings › Appearance (Q-11);
  the transparency slider stays.
- **Contrast**: gate A2 holds (4.5:1 text, 3:1 glyphs). Under Increase Contrast the grain goes and the Mist thickens.
- **Tokens**: in `mist.*`; `glass.*` and the rim tokens are retired once every surface has moved.
- **Performance**: profiles Full, Balanced and Reduced measured by P3. Reduced keeps grain and tint without blur.
- No refraction or lensing, now or later. Hyprland's "glass" blur variant is not adopted.

### D-5. Typography
- **Text**: Inter (Inter Display from 20 px where no display face applies), with the dynamic tracking of ADR-0003.
- **Display face: Fraunces** (Q-5), a soft serif under the OFL. It is used for the clock and lock screen, page titles,
  first run and the brand, and never for running text, menus or controls.
- **Fraunces' variable axes** (optical size, weight, softness) are fixed in tokens at calm values for the UI.
- **Checked in lot 1**:
  - full French support;
  - tabular figures for the clock (if missing, the clock component sets fixed-width digits; no second face);
  - packaged in Arch, or packaged by Grassfield within the Reserved Font Name clause.
- The brand kit takes Fraunces for its titles and keeps Inter for text.
- **fontconfig**: the Apple-name aliases go. Requests for those names still reach `system-ui` and Inter through the
  generic rules; `tests/shell/fontconfig_session.sh` is updated to prove it.

### D-6. Density modes
Comfort (default), Compact and Dense. A multiplier applies to tokens marked `density` (spacing, row and bar heights, icon
sizes), on the model of the tokens marked `textScale`. No component variants. Hit targets stay at least 24 px in Dense.

### D-7. Token provenance
- The `source` of a new or changed token cites a Grassfield decision (the cahier des charges, this ADR or a later one),
  never a macOS measurement.
- A new test (proposed `tests/visual/test_token_provenance.py`) fails when the count of tokens whose source cites macOS
  grows. For 1.0 the count is zero on every surface the 1.0 ships.
- Shared primitive scales (spacing, radius, duration, elevation, type size) are added; component tokens refer to them.

### D-8. Gate D1 replaces F1
Thresholds confirmed by the owner on 2026-11-30 (Q-8).
- **D1a (automatic)**:
  - the reference list is today's 62 colours of `test_no_token_copies_a_macos_system_colour` plus the 48 system colours of
    Apple's HIG (twelve colours in light, dark and both increased-contrast variants);
  - every chromatic token colour at CIE76 ΔE ≥ 9 from that list (neutrals under 0.08 HLS saturation exempt), the test
    extended to every colour token;
  - ΔE ≥ 20 for identity colours (accents, Terre, the capsule's colours);
  - D-7's provenance test passes.
  - State on 2026-12-01: with `ui/tokens/design-tokens.json` merged on main ffab149, 181 of 181 chromatic tokens pass;
    identity colours 21.1 to 22.8.
- **D1b (blind test)**: at least 8 people, at least 4 of them Mac users; three captures (desktop, app window, Overview).
  - At least 7 of 8 say "not a Mac" within 3 s.
  - At least 6 of 8 recognise Grassfield within 5 s after seeing the brand kit.
  - The report is filed in `docs/testing/runs/`.
- **D1c**: the legal review of master-prompt §14, now on the new direction.

**Early D1b.** With the Dock centred at the bottom, the controls at the top left and macOS 27's radii (Q-4, Q-6, Q-14),
the overall silhouette and proportions stay the Mac's. D1b therefore rests only on the forms: the capsule, the Dock form,
the Mist, the colours and Fraunces. A first D1b runs at the end of lot 3 on the desktop and app-window captures. If it fails, the forms are reworked before lot 4.
D1b is judged on the default Dock form (Ligne d'horizon). The Étagère en Brume, the closer of the two to the Mac, is
tested as well, and its result goes to the legal review (D1c).

`docs/testing/f1-reference-gaps.md` is kept as history and marked superseded. The reference captures stay out of the
tree, as before.

### D-9. Release rule
**Amended by ADR-0079 (2026-12-25, owner decision Q-73):** the public 1.0 also waits for lots 8 to 12, the custom layouts and the
built-in tools. Below, read "lots 0 to 12".

The public 1.0 ships only with lots 0 to 7 merged, D1a, D1b and D1c passed, and every existing gate still passing. Release
candidates continue on the beta channel meanwhile (rc10 onward).

## Lots (one pull request each, `just check`, `just test`, `just shot`, reviewed as the tree's practice)
0. This ADR and the cahier des charges merged (done 2026-12-02; ID-1 to ID-21 revisited in ADR-0040, "Revisited under ADR-0068").
   - Delegation rule replaced in the agents' instructions.
   - Pull request template asks for the cahier's rule numbers (R-x).
   - ADR-0067 re-scoped.
   - ID-1 to ID-21 revisited.
   - No new parity work is accepted from here on.
1. Foundations.
   - `ui/tokens/design-tokens.json` merged (184 tokens: Mist, capsule, Dock, headings, motion, density, palette v2, the 39
     colours moved for D1a); the three tests that pin retired values updated (`docs/design-system.md` § 14).
   - Provenance test and primitive scales.
   - Density mechanism.
   - Fraunces integrated (the lot 1 checks of D-5) and packaged: **done**, inside the Grassfield.Ui module (ADR-0069).
   - Mist prototype on one surface, with P3 (three profiles) and A2 measured: **built** on Quick Settings (Material's Mist
     mode: class density, levels, grain fixed to the screen, dew rim, matt edge; A2 through the glass's adaptive alpha as a
     floor). P3 and the grain's per-frame budget are **not verified**: they need a session on a GPU (`just gate-frames`).
2. The capsule window controls in apps and in the plugin titlebar, with the tiling menu; the active window's horizon line
   (Q-20); minimize without Genie (the fold).
   **Built** (2026-12-02): the capsule in the apps, the plugin's titlebar and the GTK themes, its side as a setting; the layout
   menu (450 ms hover or long press, with Floating and Send to Desktop); the horizon line; the fold. Not verified: the nested
   scenarios and captures of a live session (no Hyprland session in the integrator's container).
3. The Dock: the "Ligne d'horizon" (default) and "Étagère en Brume" forms, the "Dock form" setting, line indicators,
   no magnification, bounce, attention hop, poof or fan, folder panel. Early D1b at the end of the lot, on both forms.
   **Built** (2026-12-02): both forms and `dock.form`, the line indicators (by window count; pale with only minimized
   windows; pale and pulsing while launching), the hover veil and the shelf's lift, the label with the window count,
   attention as three pulses of the veil then a still plate, no magnification setting (`dock.magnificationMax` 1 until
   `Magnify.js`'s plain helpers move), no bounce, puff, fan, pile or dot, folders in a Mist panel. R-4.2.5 (windows by
   desktop) waits for the named desktops of lot 5. **Not done**: the early D1b, which needs a panel of people
   (`docs/testing/d1-protocol.md`) and the captures of a live session.
4. Proportions and Mist on every surface: shadows, menus, sidebars, toolbars, fontconfig aliases removed, Hyprland shadow
   values. The radii keep macOS 27's values; the `radius.*` sources are rewritten to cite Q-14, and the values still marked
   "estimate" are confirmed on captures.
   **Built** (2026-12-02): Mist on every surface but the security process's (lot 6, R12), with shadows by elevation; the
   glass retired but for those surfaces; sidebars edge to edge; menus with the accent highlight; no Apple font alias;
   window shadows on the Grassfield scale; symbols on the 24-unit grid. Open: the Mist level control in Settings, the
   blur strengths, the 1 px window edge and dark shadows, Omarchy's own aliases (owner), the `radius.*` sources still
   citing measurements. Not verified: anything on a compositor.
5. Nameable workspaces and Overview; Stages renamed Plateaux / Plateaus and restaged; Search and the Apps panel.
   **Built** (2026-12-02): named desktops stored by the shell and renamable in place (ADR-0070), shown in the menu bar, the
   Window and layout menus and the Dock's menu, the Dock's current-desktop filter (R-4.2.5), the Overview's staggered
   opening, horizon-line ring and + flow; Plateaus staged on tiers at the left, named plates of Mist, keyboard SUPER+ALT+P,
   the wire unchanged; the Apps panel's field inside the panel under a Fraunces heading; Search's corner, Inter group
   headers and the lexicon's words, ADR-0067's appearance clause amended. Not verified: anything on a compositor, the
   nested scenarios, Orca.
6. The "pousse" and fold motions, sounds, Quick Settings, Le Fil, the lexicon in the translation files, Quoi de neuf, the
   lock screen (security review, R12).
   **Built** (2026-12-02): the sprout as Hyprland can draw it (popin from 85 % on a token bezier, 350 ms, peak 103 %, from
   the window's centre); the sound palette checked against R-4.7.1; What's New from the checker's verified notes, no
   change to the R12 update path; Quick Settings as one Mist panel of tiles and Le Fil with its head plate and "N more"
   groups, both entering from their edge; the lock screen in Mist with the clock in Fraunces and the security sheets in
   Mist (**security review pending**, R12; no pinned file changed). Open: the sprout's origin (plugin), the panels'
   overshoot (owner), the security host's bindings (pinned), "Change user", the greeter and saver, the lexicon pass. Not
   verified: anything on a compositor or hardware.
7. D1a, D1b and D1c; legal review; rc10, then 1.0.

## Alternatives rejected
- **Ship 1.0 as it is and change in 2.0**: it ships the trade-dress risk the README names, and users would learn a look
  that then changes.
- **Key elements only before 1.0**: recommended at the question, not chosen by the owner. The owner wants one coherent
  identity at the first public release.
- **Reworked glass**: it stays on the path of macOS 26 and 27, whose signature is translucent glass with refraction.
- **Matte opaque by default**: it loses the "living material" principle of the cahier des charges.
- **Change the text face too**: Inter is tuned across 4,791 strings, GTK, Qt and fontconfig, and is not a clone. A
  display face carries the identity at a fraction of the layout cost.
- **A Dock off the centre and controls on the right** (recommended at Q-4 and Q-6): not chosen. The owner keeps the Mac
  habits of position and asks for the difference in form.
- **Bricolage Grotesque or Manrope** (Q-5): not chosen. Fraunces gives a warmer, more organic identity.
- **Terrasses / Terraces** (Q-7): not chosen in favour of Plateaux / Plateaus, which names the highlands directly.
- **Dock "Deux reliefs"** (Q-9): recommended, not chosen.
- **Controls "Segments" and "Fermer + poignée"** (Q-10): not chosen. "Segments" was the most distinct; the capsule is
  calmer and keeps every action visible at rest.
- **A non-squircle icon tile** (Q-15) and **an Overview in tiers, "Terrasses"** (Q-16): proposed after the critique, not
  chosen.
- **The tree's `#195E3F` with the brand kit unchanged** (Q-19): recommended, not chosen; palette v2 passes D1a with more
  margin under CIEDE2000.
- **A Grassfield radius scale (4 · 8 · 22 · 32) away from macOS** (Q-14): proposed, not chosen. The owner keeps macOS
  27's radii, against the cahier des charges v1.0 ("rayons de coins … ratios différents"); D1a no longer checks radii.

## Consequences
- Most of the work is changing values: every component reads `ui/tokens/tokens.json`. Behaviour changes are confined to
  the Dock, minimize, the window controls, workspace names and Stages.
- Tests that pin macOS values (F1 tools, the measured radius and shadow expectations, `icon_strokes.py`'s macOS-derived
  weights) are updated with their lots. Tests that pin behaviour, security and performance are untouched.
- Specs updated with their lots:
  - `docs/specs/ui.md`, `dock.md`, `compositor.md`, `stages.md`, `overview.md`, `search.md`, `command-palette.md`,
    `menubar.md`, `controlcenter.md`, `notifications.md`;
  - the brand kit.
- `README.md`: "Known limits" loses the trade-dress line once D1 passes. "Contributing" changes "macOS coherence" to the
  cahier des charges.
- `CONTRIBUTING.md`: the design rules point to the cahier des charges (replacement text in `CLAUDE.md` § 8).
- `CLAUDE.md` holds the working rules for people and agents; `docs/design-system.md` every value.

## Not verified, open questions
- The Mist's GPU cost on i915 and on the owner's hardware (P3), and its A2 values per class: lot 1.
- Whether Fraunces is in Arch's repositories today, and its tabular figures: lot 1. **Checked 2026-12-02** (lot 1), on an
  Omarchy machine of the stable channel (the gate-rc setup: `[omarchy]`, then Arch from the channel's mirror; Qt 6.12.0,
  Quickshell 0.3.2.r7, Hyprland 0.56.2-4) and on the Google Fonts build of Fraunces (`ofl/fraunces/Fraunces[SOFT,WONK,opsz,wght].ttf`,
  upstream commit d6d38578, version 1.000, sha256 177ff6c0f14e5550a3c624247cd1189611d4eb65d000b14944c63d967958abbb):
  - not packaged by `[omarchy]`, `[core]` or `[extra]`: Grassfield packages it;
  - SIL OFL 1.1 with **no Reserved Font Name** ("Copyright 2018 The Fraunces Project Authors"): the font may be shipped,
    and renamed or subset if ever needed, with its licence;
  - one variable file: `opsz` 9 to 144, `wght` 100 to 900 (default 900), `SOFT` 0 to 100, `WONK` 0 to 1 (default 1), so
    the tokens' axes (weight 500, softness 50, wonky off) must always be set;
  - French: every accented letter, « », ’ and U+00A0 are there; **U+202F (narrow no-break space) is missing**: a heading
    that needs it falls back to Inter for that one space, or uses U+00A0;
  - **no tabular figures** (GSUB has `case`, `liga`, `rvrn`, `ss01`, no `tnum`; the default digits are proportional): the
    clock takes R-5.3.4's fallback, fixed-width digits laid out by the component.
  - How it is packaged: **decided in ADR-0069** (the file ships inside the Grassfield.Ui module, loaded by `HeadingFont`).
- The risk that a Mac silhouette and macOS 27 radii fail D1b despite the new forms: measured early, at the end of lot 3.
- Terre `#9B4A35` against the macOS colour list (D1a): checked on 2026-12-01, ΔE 22.3.
- The three tests that pin retired values (accent glass pins, the GlassTint worst case, the lights' glyph): updated in
  lots 1 and 2. Lot 1 updated the first two and the other pins the tokens moved, and left the lights' colours for lot 2
  (`docs/design-system.md` § 14).
- Legal: this ADR draws no legal conclusion; D1c is the review.
