# Grassfield design system

Version 1.0 · 2026-12-01 · Status: the design reference for lots 0 to 7 of the direction change (ADR-0068) and lots 8 to 12 (ADR-0079).
Applies the cahier des charges v2.0 (`docs/cahier-des-charges.md`, French). Where the two disagree, the cahier wins and this file
is fixed in the same pull request.

Companion files:
- `ui/tokens/design-tokens.json`: the 184 new and changed tokens of this document, in the `{value, source}` format of
  `ui/tokens/tokens.json`. Merged in lot 1 with `scripts/dev/apply-design-tokens.py`.
- `CLAUDE.md`: the working rules for people and agents.
- The mockups: canvas "Grassfield — interfaces complètes" (70 boards, with the "Preuves D1b" page) and the film
  "Pousse, Repli et Vue d'ensemble". They illustrate; this file and the tokens decide.

Every value below is a token. A component never writes a literal (`just check-literals`).

---

## 1. The rule

**Familiar in habits, distinct in form.** Keep what a Mac user does without thinking: a global menu bar, a floating Dock
centred at the bottom, window controls at the top left, Super as ⌘, keyboard search, Space to preview, floating-first
windows. Make every form Grassfield's own: the window controls, the Dock, the material, colour, display type, motion,
sound and words.

Ask of every design decision: *is it familiar in the habit and different in the form?* If not, it is refused (cahier R-0.4).
When the cahier is silent: *the most Grassfield option that keeps the macOS habit* (R-0.2). "Closest to macOS" is never a
reason.

Three signatures carry the identity and must be visible in every screenshot:
1. **Highland Mist** (section 4): vegetal tint, fixed grain, a one-pixel dew rim.
2. **The horizon line**: the Dock's line (section 12.4). The active window no longer echoes it (owner decision Q-44,
   section 12.2).
3. **Grassfield Sans**, Grassfield's own typeface, for every text, and the symbols drawn with it (sections 5 and 10).

---

## 2. Colour

### 2.1 Brand palette (palette v2, owner decision of 2026-12-01)

| Name | Token | Hex | Use |
|---|---|---|---|
| Vert Grassfield | `color.brand.green` | `#27723F` | Light accent, logo on light grounds |
| Vert lumière | `color.brand.light` | `#52AE71` | Dark accent, logo on dark grounds |
| Encre | `color.brand.ink` | `#0C1A15` | Brand ink: mark, marketing text |
| Forêt | `color.brand.forest` | `#173C2B` | Deep grounds, origin of the dark Mist |
| Surface claire | `color.brand.surface` | `#F4F7F2` | Light ground, origin of the light Mist |
| Terre | `color.brand.terre` | `#9B4A35` | Close on hover, warm emphasis |
| Or | `color.brand.gold` | `#E7C87A` | Highlights, Notes |
| Ocre | `color.brand.ochre` | `#836431` | Tags, warm secondary |
| Sauge | `color.brand.sage` | `#6E967C` | Illustrations, quiet fills |
| Lichen | `color.brand.lichen` | `#A9BDB1` | Neutral-green fills |
| Ardoise | `color.brand.slate` | `#3E5A73` | Cool secondary |
| Lac | `color.brand.lake` | `#2F5878` | Cool deep |

Palette v2 moved the earlier values by an almost invisible step (CIEDE2000 1.5 to 2.8; Ocre 6.9) so that every identity
colour is at least 9 CIEDE2000 from Apple's system colours. The Brume tints are in section 4.

### 2.2 Interface roles

Only the roles that change are listed; every other role keeps its value in `tokens.json`.

| Role | Light | Dark | Note |
|---|---|---|---|
| `accent` | `#27723F` (white text 5.9:1) | `#52AE71` (text `#06240F`, 6.0:1) | Default accent ("multicolor") |
| `selection` | `#27723F` (white text 5.9:1) | `#2F804B` (white text 4.87:1) | The accent as a fill under white: a default button, what is on or checked, a selected row (12.7, 12.9) |
| `accentLine` (new) | `#27723F` | `#8FCB9B` | The horizon line: every progress and wait (12.22, Q-53), the selection, drop and focus rings; no longer on the active window (Q-44) |
| `windowBackground` | `#FBFCFA` | `#1F2722` | Vegetal paper, not warm paper |
| `groupFill` | `#F3F6F2` | `#28322C` | Grouped rows |
| `sidebarFill` | `#EEF3ED` | `#1A221E` | A step of Mist |
| `fieldFill` / `fieldText` | `#F5F8F4` / `#0C1A15` | unchanged | |
| `fieldPlaceholder`, `windowTextSecondary` | `#55645B` (5.8:1 on fields) | `#A3B0A7` (6.8:1) | |
| `materialTint` | `#E8F1E6` | `#17221C` | = `mist.tintLight`, `mist.tintDark` |
| `destructive` | `#BC2C18` (white 6.0:1) | `#CB403F` | |
| `danger` (text) | `#6E150F` | `#FFE0DC` | 4.5:1 on every Mist level |
| `inactiveSelection` (new) | `#D9E0DA` | `#3A4640` | Selection of a window that is not key |
| `text`, `textSecondary` | unchanged (`#1D1B18`, `#3D3B37`) | unchanged (`#F8F5F0`, `#DFDDD7`) | See below |

**Why text stays warm-neutral.** The accent colour used for text on the Mist (`accentGlass`) is mixed from the accent and
the text colour. A green-tinted text pushed the orange accent's hue past the 12° limit of
`test_accent_glass_keeps_the_hue_of_the_accent`, and a dimmer secondary text broke 4.5:1. Encre stays the brand ink; the
interface text keeps its tested values. The mockups' greener ink is illustrative.

### 2.3 Accent choices, status, charts, tags, tiles

The accent picker keeps its eight choices and names (generic colour names, not Apple names). 39 values that sat closer
than CIE76 9 to an Apple system colour were moved by the smallest step that keeps their luminance (so every contrast role
holds) and their hue. The list, with old and new values, is in `design-tokens.json` (their `source` says "gate D1a").
Examples: `statusOff` `#D7372F` → `#D43C27`; `accentLight.green` `#6DB53C` → `#77B335`; `tile.orange` `#C85402` →
`#D1480D`; `files.tagOrange` `#F08A24` → `#E38B22`.

### 2.4 Rules for any new colour

1. CIE76 ΔE ≥ 9 from every colour of the reference list (the 62 of `test_no_token_copies_a_macos_system_colour` plus the 48
   of Apple's HIG table: twelve colours in light, dark and both increased-contrast variants). Neutrals (HLS saturation
   under 0.08) are exempt.
2. Identity colours (accents, Terre, the capsule's colours): ΔE ≥ 20 on the same list.
3. A2: text 4.5:1, glyphs and focus rings 3:1, on every Mist level and transparency the tests sweep.
4. Find the value with the nudge method: keep the relative luminance (±6 %, and never the wrong way for its text), keep the
   hue (±18°), take the smallest CIE76 move that reaches 9.5.
5. The `source` cites the cahier rule and this file, never a macOS measurement (R-5.1.2).

Measured on `design-tokens.json` merged into main `ffab149`: **181 chromatic colour tokens, 0 under ΔE 9; identity colours
21.1 to 22.8**.

### 2.5 Category grounds (Q-143, ADR-0107)

The Store's nine categories each have a ground: the cards of Discover, the banner of the category's page and, light, the band of an app's
page. One value in both appearances: a ground is a colour of the land, as a wallpaper is, not an interface role.

| Category | Token | Hex | White text | From |
|---|---|---|---|---|
| Productivity | `color.category.productivity` | `#2F5878` | 7.5:1 | Lac |
| Graphics | `color.category.graphics` | `#9B4A35` | 6.1:1 | Terre |
| Photos and video | `color.category.photoVideo` | `#4F4A7A` | 8.1:1 | Bilberry (new) |
| Music and audio | `color.category.musicAudio` | `#7A4668` | 7.2:1 | Heather (new) |
| Development | `color.category.developerTools` | `#173C2B` | 12.2:1 | Forêt |
| Games | `color.category.games` | `#27723F` | 5.9:1 | Vert Grassfield |
| Internet | `color.category.internet` | `#1F6B6B` | 6.2:1 | Loch (new) |
| Education | `color.category.education` | `#836431` | 5.5:1 | Ocre |
| Utilities | `color.category.utilities` | `#5E4A3C` | 8.3:1 | Peat (new) |

They are for the Store's categories only: never a state, a tag, a chart or an accent. A category is always named beside its colour (R-8.4).
A category the catalogue adds and that is none of the nine takes Ardoise (`color.brand.slate`).

---

## 3. Space, size and density

**Spacing primitives**: 4 · 8 · 12 · 16 · 24 · 32 (`spacing.xs`, `sm`, `md`, `lg`, `xl`, `xxl`), marked `density`. Component
tokens refer to primitives.

**Scales are referred to, never copied** (R-5.1.3; UI audit of 2026-12-09, T3). Spacing (above), opacity (3.1), corners
(section 6), text sizes and line heights (section 5) are defined once, as primitives. A component token whose value is a step
says so with `"ref"` in `tokens.json`; `Tokens.qml` binds it to the step, and the token follows the step's `density` or
`textScale` mark. A token on a step whose surface does not yet follow Density or Text Size refers to it with `"fixed": true`:
it keeps the step's number without the scaling, and the reference still names the step (Density and Text Size reach those
surfaces with their own checks, R-5.4.2 and R-8.1). A value between two steps that a step would visibly move (a sum along a
row, an alignment, a gap of 10 between 8 and 12) stays, and its source says why. `tests/ci/token_primitives.py` (in
`just check-literals`) fails on a token of a scale's kind (told by its name: gap, padding, inset, margin, spacing, radius,
opacity, alpha, a text size, a line height) that equals a step without a reference; the coincidences are listed with their
reason in `tests/ci/token-primitives-allowlist.txt`.

### 3.1 Opacity scale

One ladder for every opacity drawn in the interface (the UI audit of 2026-12-09 counted 56 distinct values): `opacity.o05`
0.05 · `o10` 0.1 · `o14` 0.14 · `o20` 0.2 · `o25` 0.25 · `o30` 0.3 · `o35` 0.35 · `o40` 0.4 · `o50` 0.5 · `o60` 0.6 ·
`o70` 0.7 · `o85` 0.85. By role:

| Step | Role |
|---|---|
| 0.05 | the faintest wash: a table's stripe, a band behind a group, a field's fill in the dark appearance |
| 0.1 | a quiet rim or fill: a capsule's or a tile's hairline, a dark tile's fill |
| 0.14 | the material's fill and rim on the Mist (`material.fillOpacity`, `borderOpacity`) |
| 0.2 | a pressed or marked plate: a rubber band, a selection plate, a toolbar divider |
| 0.25 | the neutral selection of an item on the Mist (`material.selectionOpacity`) |
| 0.3 · 0.35 | a scroll bar's thumb, a separator; a selection over the wallpaper or a picture |
| 0.4 | an item that is not ready: a launching app, a progress track |
| 0.5 | half: a dragged item, a disabled knob, a scrim |
| 0.6 · 0.7 | a dim over the wallpaper; a strong fill that still lets the surface through |
| 0.85 | nearly opaque: a glyph or a title just under the text colour |

0 and 1 (none, whole) are not steps. The Highland Mist's own levels and classes (section 4) and the contrast-tuned opacities
of text (a secondary ink measured for A2) keep their values; an opacity between two steps stays where moving it would change
a measured contrast or the look.

**Density** (`density.*`, R-5.4): Comfort 1.0 (default) · Compact 0.875 · Dense 0.75. The multiplier applies to tokens
marked `density`: spacing, row heights, bar heights, icon sizes. Text size follows `textScale`, never density. Four marks have a
floor: `"hit"` stays ≥ 24 px (`density.minHit`, R-5.4.3: sidebars 32 · 28 · 24, Quick Settings' rows, Files'
tabs, path bar and search bar), `"lines"` never goes under a line of Body and a line of Callout with `spacing.xs` above and below, at
the text's size (Search's rows, 48 · 42 · 38: audit of January 2027, VQ-030), `"row"` never goes under a line of Body text (the lists of Files and Activity, 20 · 18 · 17), `"icon"`
never under the symbol grid's 16 (tool, sidebar and row symbols, 20 · 18 · 16). What stays: the menu bar, a menu's rows and the push
buttons, which are 24 already; the toolbars and title bars, which the compositor draws at one height for every window; what has a size
of its own to set (the Dock, the icons of Files); pictures. The lock and the system prompts are always Comfort.

**Base metrics kept**: menu bar 24 px; menu rows 24 px with 5 px padding; buttons 24 px; window unified toolbar 52 px;
plugin titlebar 32 px; Dock icon 48 px (32 to 96).

**Reference screens**: 1440 × 900 for mockups, 1920 × 1080 for `just shot`, 1366 × 768 as the smallest supported, and
2560 × 1600 at 2x. Every surface is checked at the smallest one with English and French (+30 %) strings.

---

## 4. Highland Mist

The only translucent material (R-5.2.1). It diffuses; it never refracts, lenses or shines.

### 4.1 Recipe

| Layer | Light | Dark | Tokens |
|---|---|---|---|
| Tint | `#E8F1E6` | `#17221C` | `mist.tintLight`, `mist.tintDark` |
| Blur | 28 px (Light Mist 18 px), saturation 1.15 | same | `mist.blurMist`, `mist.blurLight`, `mist.saturation` |
| Grain | fractal noise, frequency 0.9, 2 octaves, 140 px tile, ≈ 2 % strength, colour `#17261F` | ≈ 1.8 %, colour `#D9EBDE` | `mist.grain*` |
| Rim | 1 px top edge, white at 65 % | white at 7 % | `mist.rimOpacityLight`, `mist.rimOpacityDark` |
| Edge | 1 px, Forêt at 14 % | white at 10 % | `mist.edgeOpacityLight`, `mist.edgeOpacityDark` |

The grain is **fixed to the screen**: it never moves with content, never animates, and is one texture sample per pixel.

### 4.2 Levels (Settings › Appearance › Material)

| Level | Tint alpha | Blur | Grain |
|---|---|---|---|
| Opaque (= Reduce Transparency) | 1 (Q-62: nothing shows through) | none | none |
| Mist (default) | the class value below | 28 px | yes |
| Light Mist | class value × 0.78 | 18 px | yes |

**Increase Contrast**: grain off, tint alpha + 0.12 (`mist.contrastBoost`), edge doubled.

**Effects** (Settings › Appearance › Effects, `material.profile`; cahier § 5.2, Performance): Full blurs in 3 passes, Balanced (the
default) in 2, Reduced not at all, the tint and the grain staying; they also set how live window previews and moving wallpapers are.
The blur sizes above are the recipe's: the compositor's own scale is in docs/specs/ui.md, "Material blur follows transparency".

### 4.3 Classes (tint alpha at the Mist level)

| Class | Light | Dark |
|---|---|---|
| Menu bar (its band, when shown: 12.5) | 0.66 | 0.62 |
| Dock (shelf, veil) | 0.60 | 0.58 |
| Sidebar | 0.72 | 0.74 |
| Panel, sheet, popover, Quick Settings | 0.80 | 0.80 |
| Menu | 0.86 | 0.86 |
| Notification, Le Fil | 0.84 | 0.84 |
| Overlay (Overview, Apps, Search backdrop) | 0.55 | 0.60 |
| Lock screen | 0.38 | 0.42 |

The adaptive tint from the wallpaper luminance (ADR-0024) and the transparency slider (0 = opaque) keep working on these
values. A2 is checked per class by `tests/visual/test_contrast_tokens.py`.

### 4.4 Implementation

- **Compositor surfaces** (layers, titlebars): Hyprland blur as today, plus a grain pass in the plugin's shader: one
  140 px noise texture, tiled in screen space, mixed at `mist.grainStrengthLight` and `mist.grainStrengthDark`. Lot 1 measures it with P3 on the three
  profiles; the budget is < 1 ms per frame at 2560 × 1600.
- **Qt Quick surfaces**: `Material.qml` gains the grain as a `ShaderEffect` over the tint, the rim as a 1 px item.
- **Profiles**: Full (3 blur passes) · Balanced (2) · Reduced (no blur, tint and grain kept).
- **Retired** once every surface moved (lots 4 and 6, done): `glass.*`, the specular rims, `material.highlightOpacity*`, `material.edgeOpacityDark`.
- **Mockup recipe** (for boards and web previews): `background: rgba(232,241,230,α)`, `backdrop-filter: blur(28px)
  saturate(1.15)`, an SVG `feTurbulence` tile as `background-image`, `box-shadow: inset 0 1px 0 rgba(255,255,255,.65),
  inset 0 0 0 1px rgba(23,60,43,.14)`.

### 4.5 Time of day (owner decision Q-52, ADR-0075)

The Mist follows the light of the Highlands: where an output shows a wallpaper with phases (the Grassfield artwork in its
"Time of day" variant), its Mist takes the tint of the phase, and its elevation shadows (section 7) the phase's colour.

| Phase | Light tint | Dark tint | Shadow colour | Tokens |
|---|---|---|---|---|
| Dawn | `#ECEFE6` | `#1B221D` | `#120A08` | `mist.tintLightDawn`, `mist.tintDarkDawn`, `shadow.colorDawn` |
| Day | `#E8F1E6` | `#17221C` | `#000000` | `mist.tintLight`, `mist.tintDark`, `color.*.shadow` |
| Evening | `#EFEEE2` | `#211F1A` | `#1A0E05` | `mist.tintLightEvening`, `mist.tintDarkEvening`, `shadow.colorEvening` |
| Night | `#E6ECE7` | `#141C1B` | `#000814` | `mist.tintLightNight`, `mist.tintDarkNight`, `shadow.colorNight` |

- **Bounds.** Every phase tint passes D1a (ΔE 33 or more from the reference list) and A2 on the Opaque, Mist and Light Mist
  levels: `tests/visual/test_contrast_tokens.py` checks each as the backdrop of every text role, with its own legibility floor.
  No channel of a tint moves more than 10 units of 255 from the day's; a shadow stays a near-black.
- **The day's tint** wherever the output's wallpaper has no phases (a picture, a colour, another artwork, a fixed variant), under
  Increase Contrast, Reduce Transparency and the Opaque level, in the apps (their Mist is opaque) and on the lock and login
  screens (until the R12 follow-up of ADR-0075).
- **The change** glides with the wallpaper's phase crossfade (`wallpaper.phaseFadeMs`), one unit of 255 per step; Reduce
  Motion: a fade within `motion.reducedMax`. The first phase known at start and every change of gate are cuts.
- **What does not follow**: the palettes' `materialTint` and `shadow` (scrims, dims, fills, the focus ring's contrast), the
  controls' knob shadows, the plugin's tiling preview (ADR-0075 decision 7).

---

## 5. Typography

| Role | Family | Size / weight | Use |
|---|---|---|---|
| Heading large | Grassfield Sans | 44 / 500 | First run, About, Store hero |
| Heading | Grassfield Sans | 34 / 500 | Page titles (Settings panes, Store) |
| Heading small | Grassfield Sans | 26 / 500 | Section titles of large pages |
| Clock | Grassfield Sans | 96 / 400, fixed-width digits | Lock screen, first run |
| Title | Grassfield Sans | 15 / 600 | Window titles |
| Headline | Grassfield Sans | 13 / 600 | Group headers, list headers |
| Body, menus | Grassfield Sans | 13 / 400 | Everything else, in every app, the Store included (owner decision Q-50); the menu bar and menus follow Text Size too |
| Callout | Grassfield Sans | 12 / 400 | Secondary lines |
| Caption | Grassfield Sans | 11 / 400 | Labels under icons, metadata |

- **One family for the whole system** (owner decision Q-176, ADR-0121): `typography.family` "Grassfield Sans", then `fallbackFamily`
  "Inter" for a character it does not have. Tokens: `headingWeight` 500, `headingLarge` 44, `heading` 34, `headingSmall` 26,
  `clockSize` 96, `clockWeight` 400, `headlineSize` 13, `calloutSize` 12.
- **The optical size follows the size** (the `opsz` axis, 9 to 72): small text is wider, looser and sturdier, a title tighter and
  finer, with no added tracking. The text steps (11 to 17) share the files' own default, the text drawing (13); from 20 px a text sets
  `font.variableAxes: Appearance.axes(size)`, and what measures a text sets the axes of the text it measures.
- Line heights (the distance between two lines of one size): `typography.captionLineHeight` 14 (Caption),
  `calloutLineHeight` 15 (Callout), `bodyLineHeight` 17 (Body), `titleLineHeight` 19 (Title: the text steps' ratio, about
  1.27), `headingSmallLineHeight` 30, `headingLineHeight` 39, `headingLargeLineHeight` 51 (the display steps at about 1.15 their
  size, on a whole pixel). They follow Text Size with their text (`textScale`). **A text that wraps takes its role's line
  height** (`lineHeightMode: Text.FixedHeight`, `lineHeight: Tokens.typography*LineHeight`; UI audit of 2026-12-12, T7: 157
  wrapping texts took the font's own spacing, 15.7 for Body). `Heading`, and Quick Settings' `Label` and `Caption`, set theirs
  when they wrap; a text on one line keeps the font's height. `tests/ci/line_heights.py` (in `just check-literals`) fails on a
  `wrapMode` without a line height, in every path: the R12 surfaces (29 texts of `shell/security/` and the lock face's message)
  took theirs in the R12 security review's pull request and lost their exemption; a texture of tiny text says so on its line (`// line-height-ok:`).
- **Text Size reaches every text**: `typography.menuSize` (menu bar and menus), desktop icon labels, the Go to Folder field and
  Capture's readout follow it (they did not: UI audit of 2026-12-12, T6). Content keeps its size (Viewer's code and Markdown,
  ADR-0039 step 3), and so does a picture drawn at a fixed scale (the Mist preview's caption). No text under 11 px (Storage's
  legend moved from 10 to Caption); every size is a step of the table above, a Discover card's title included (26, weight
  600: a card title is not a page title, R-5.3.2); `tst_textsizelayout` holds the menu rows and the
  shared controls at 1.3.
- Every text size and line height of a component refers to these (section 3, "Scales are referred to, never copied").
- **Weights**: 400, 500 (page titles), 600 (titles, headlines, a notification's or an alert's title, a group or a
  sidebar header, a strong label). 700 is the menu bar's app name only (`typography.menuBoldWeight`, section 12.5; UI audit of
  2026-12-12, T5).
- **The heading roles** are for page titles and the clock, never for running text, menus, controls, tables or the menu bar.
  `tests/ci/type_roles.py` (in `just check-literals`) holds it: `Heading` and `ClockText` are used by the display surfaces it lists
  with their role (the clock and the lock and login faces, page titles of Settings, the Store, About, the Apps panel and the Feed).
  Every `font.family` is `Appearance.fontFamily` or the monospace token, and a text at 20 px or more sets its axes.
- The clock uses fixed-width digits from its component, so that no digit moves the others.
- **`monospace` is the person's choice** (Terminal, code). Grassfield Mono is installed with the family and can be chosen.
- The files come from `branding/type/` (sources, build, checks: `tests/ci/type_files.py`); nobody edits a font file.
- No SF Pro, no SF Symbols, no clone; the fontconfig aliases with Apple names are removed (R-4.6.2).

---

## 6. Radii (owner decision Q-11)

| Element | Radius | Token |
|---|---|---|
| Window, sheet | 16.7 pt (Hyprland `rounding = 17`, power 2.6) | `radius.sheet` 17, compositor |
| Menu, group | 12; menu highlight 7 | `radius.menu`, `radius.group` |
| Control | 6 | `radius.control` |
| Popover, panel, banner | 18 | `radius.popover`, `radius.panel`, `radius.banner` |
| Dock shelf, Dock veil | 24 | `radius.dock`, `dock.veilRadius` |
| Dock icon tile | 11 at 48 px | `radius.dockIcon` |
| Alert, search field | 26 | `radius.alert`, `radius.search` |
| Capsule | half its height (13) | `window.capsuleRadius` |

Their `source` cites Q-11, never a measurement. D1a does not check radii.

### 6.1 Roles: every other corner comes from the scale

The scale above is fixed (R-4.5.1). Every other corner takes one of these roles, and its token refers to the scale
(`"ref"` in `tokens.json`, R-5.1.3), so no component invents a radius (the UI audit of 2026-12-09 counted 44 off-scale
values: 2, 3, 4, 5, 8, 9, 14, 16, 20, 30, 33, 60…):

| Role | Corner | Primitive | Where |
|---|---|---|---|
| Row | 7 | `radius.highlight` | a selected or hovered row: menus, sidebars (Settings, Files, the Store, Preview's pages), Emoji cells, the menu bar's open plate |
| Nested | outer radius less the inset | `ref` + `minus` | a plate that hugs its container's edge: Search's selected row (18 − 12 = 6), the menu highlight (12 − 5 = 7), a focus ring outside a shape (radius + outline) |
| Card | 12 | `radius.group` | a box inside a window or a panel: Settings groups, Quick Settings tiles and levels, Store cards, hero, categories, notices and hover plates, the Switcher's selection, Plateaus' ring, the Apps panel's Remove plates |
| Picture | 10, or 6 under 64 px | `radius.artwork`, `radius.control` | thumbnails, previews, wallpapers, screenshots, cover art; a small picture (appearance thumbnails, a notification's thumbnail, Files' small previews) takes the control corner |
| Floating | 18 | `radius.panel`, `radius.banner` | a surface that floats over the desktop: panels, popovers, banners, widgets (they share the Feed's column with the banners), the capture's floating thumbnail, the Switcher, the OSD, the capture toolbar, the Search panel |
| Tile | 0.225 of its edge | `radius.tileRatio` | an icon tile: app icons and their plate, Settings' row and header tiles (its sidebar has none), a notification's icon, the Store's generic icon |
| Full | half the height | `ref` + `times` 0.5 | capsules, pills, discs, bars: the window capsule, the countdown disc, sliders |
| Small | 3 | `radius.small` (control ÷ 2) | a check box, a selected line of text in a picture, a storage bar's segments |
| Drawing | its own | none | the shapes inside an illustration: the tiling miniature, mini windows, the trackpad and display drawings, appearance thumbnails' tiny menus |

A role is chosen by what the shape is, never by matching another system. A token with a `ref` keeps its `value` (the
generator checks they agree) and its `source` names the role.

---

## 7. Elevation and shadow

| Element | Shadow | Tokens |
|---|---|---|
| Active window | 0 24 60 at 28 % (dark 50 %) + 1 px black edge at 12 % (dark 58 %) | `window.shadowActive*`, `window.edgeActiveOpacity*` |
| Inactive window | 0 10 28 at 16 % (dark 35 %) + 1 px black edge at 10 % (dark 50 %) | `window.shadowInactive*`, `window.edgeInactiveOpacity*` |
| Menu, popover | 0 18 44 at 24 % + Mist edge | `shadow.*` |
| Alert, sheet | 0 30 80 at 32 % | `shadow.*` |
| Dock tile | none: the icon as it is, no rim (owner decision of 2026-10-23, `docs/specs/ui.md`) | |
| Notification | 0 12 32 at 20 % | `shadow.*` |

The Hyprland shadow values move to these in lot 4; nothing is measured from macOS. Hyprland holds one shadow colour pair for
every window: the shell pushes the pair of the appearance shown (the dark opacities in the dark appearance; UI audit of
2026-12-12, O1). It holds one size too, so an inactive window keeps the active one's 0 24 60 until the plugin draws the
reduced shadow (O2).

The shadows of the Mist surfaces (menus, popovers, alerts, notifications, panels) are black by day and take the phase's
near-black at dawn, in the evening and at night where the Mist follows the time of day (section 4.5, Q-52): the opacities
above do not change. The windows' Hyprland shadows keep their pair (the compositor holds one colour for every window).

---

## 8. Motion

Tokens: `motion.fast` 120, `normal` 220, `slow` 350, `panel` 650, `reducedMax` 100; curves `curveStandard`
(0.2, 0, 0, 1), `curvePanel` (0.3, 0.9, 0.3, 1.08; an overshoot of about 1.7 %, owner decision Q-23), `curveEnter` (0.32, 0.72, 0, 1), `curveExit` (0.4, 0, 1, 1).
New: `sproutFrom` 0.85, `curveSprout` (0.5, 1.86, 0.7, 1), `sproutDuration` 350, `sproutOvershoot` 0.03, `sproutStiffness` 260, `sproutDamping` 0.82, `foldDuration` 220,
`foldTravel` 330, `restoreDuration` 450, `overviewStagger` 70, `overviewOpen` 300, `dropOut` 350, `dropIn` 300, `curveDropRise` (0.22, 0.72, 0.36, 1),
`curveDropGrow` (0.42, 0, 0.24, 1.06), `curveDropIn` (0.36, 0, 0.66, 0.9).

| Gesture | Motion | Timing | Reduce Motion |
|---|---|---|---|
| **Drop** (between a window and its Dock icon; R-4.3.1, ADR-0126) | Opening or coming back: a drop of the Dock's Mist swells behind the icon, rises, opens into the window and shows its picture; a neck holds it to the icon, thins and lets go, and its two ends go home. Minimizing, and closing a window whose app is in the Dock: the same, backwards. The picture is cut by the drop's edge, never bent (no Genie). For the Dock's windows and the « En cours » capsule only (Q-190): no menu, panel, folder or notification | 350 ms out, 300 ms in; the size passes by 3 % at most; two frames in a row of 50 ms or more end it at once. Low Power Mode: no neck | 100 ms fade in place |
| **Sprout** (a window from the Dock, where the drop cannot be drawn or is not chosen) | The window grows from its icon, rises, overshoots 2–3 %, settles | 350 ms, `motion.curveSprout` from `motion.sproutFrom` (85 %), top 1 + `sproutOvershoot`: a fixed-length cubic stands for the spring 260 / 0.82 (Hyprland 0.56's spring ignores the duration and overshoots 1.1 % of the travel). Hyprland's styles (popin, slide, gnomed) start from the window itself, so the plugin draws it from the tile (ADR-0078, `docs/specs/compositor.md`), about the point of the window nearest the tile; a window without a visible source fades in at its size | 100 ms fade in place |
| **Sprout from every source** (owner decision Q-54) | What is born from a place grows from that place: a menu from its title, a status menu and Now Playing from their bar item, a Dock menu or a folder's panel from its tile, the tiling popover from the zoom light, a folder's window from its icon on the desktop. It grows from 85 % about the point of its own box nearest the source's centre, rises past its size and settles, while its ink reaches full; it is drawn and takes input from its first frame (menus stay instant, R-7.7). With no visible source, the fade alone. Walking the bar from one menu to the next swaps them at once | the sprout's 350 ms, curve and overshoot; ink `sprout.fadeDuration` (ref `motion.fast`); `SproutScale`, `SproutPath` | fade within 100 ms, no scale |
| Launching | No bounce. The icon's line appears pale and pulses until the first window | pulse 1.2 s | static pale line |
| Progress and waits (owner decision Q-53) | The horizon line (12.22): a known amount glides to its value; work with no count sends a segment across the line; a spring-loaded target's line fills over `drop.springDelay` at the clock's pace | `motion.normal`, standard; `horizon.sweepDuration` (the horizon arc's turn); the wait linear | the value at once; a still full line (the wait's fades in within 100 ms) |
| Launch line settles | When the first window shows, the pale line rises to full ink; a change of window count moves the line's length (25, 50, 70 %) | 220 ms, standard | the length changes at once; the ink fades within `reducedMax` |
| **Fold** (minimize, as a choice, and where the drop cannot be drawn) | The window folds into a band around its middle, then travels to its icon | 220 ms fold + 330 ms travel, exit curve | 100 ms fade |
| Restore | Fold reversed | 450 ms, enter curve | 100 ms fade |
| Overview | The desktops row comes down, windows glide to place one after another (70 ms stagger), the minimized strip rises | ≈ 300 ms, enter curve; follows the fingers | snaps, 100 ms fade |
| New desktop | The + tile moves aside, the desktop grows 60 → 100 %, its name field opens | 220 ms, panel curve | appears |
| Switch desktop | Horizontal slide of the whole desktop | 350 ms, standard | 100 ms fade |
| Panel, sheet, Le Fil | Enters from its edge with a slight overshoot (a popover that hangs from the bar sprouts from its item instead); leaves back towards it (a centred panel or a popover fades where it stands). Input stops as it starts to leave; it stays drawn and mapped until gone; opened again, it comes back from where it is (`PanelMotion`) | 650 ms, panel curve; exit 220 ms, exit curve | 100 ms fade, in and out |
| Notification banner | Enters from the right, stays, leaves | 650 ms in, 220 ms exit | 100 ms fade |
| Menus | Instant: drawn and taking input from the first frame, sprouting from their title (row above); fades out where it stands, drawn by the shell (status menus and dialogs too). Input stops as it closes; another menu opens at once, never after the fade | in: the sprout; out: 120 ms, standard | in: fade within 100 ms; out: same |
| Hover (every control, switches and sliders included, the Dock, the capsule) | The hover fill shows in the frame the pointer arrives and fades out when it goes (owner decision Q-46); the Dock's Mist veil behind the icon; the capsule tints. A press shows at once. One form, `HoverInk`; what a hover shows that is not ink takes `HoverFade` (`tests/ci/hover_rule.py`) | out: 120 ms, standard | same, no movement |
| Tooltip (owner decision Q-56) | One delay everywhere, the Dock's names included (`control.tooltipDelay`; `dock.tooltipDelay` refers to it); within the warm window after a tooltip (`dock.tooltipWarm` 400) the next shows at once; keyboard focus shows it at once | 500 ms dwell, then the fade of 120 ms | the dwell stays; the fade within `reducedMax` |
| Quick Settings resize (UI audit of 2026-12-12, M6) | One owner per change: opening or closing a detail glides the panel's height (its content clipped to the gliding edge, never its Mist); a Wi-Fi or Bluetooth list that gains or loses rows glides its own height and the panel follows. A list holds its order while the pointer or the keyboard is on it, never re-sorting under the pointer | 220 ms, standard | heights at once |
| Submenu aim | A pointer leaving a submenu's row toward the open submenu crosses other rows without taking them: inside the triangle from its last place to the submenu's near edge, the submenu stays open (`MenuNav.aimsAtSubmenu`); stopped or turned away, the row under it takes the highlight | at most `menu.submenuAimMs` 300 (a delay, not a motion) | same |
| Type to select | The first letters of a row, without case or accents, select it in the menus, Settings' lists and Files' views; a repeated letter steps through its rows; a pause starts a new prefix (`TypeAhead`) | `control.typeAheadResetMs` 1000 (a delay) | same |
| Pointer at rest | A pointer that rests over a list never takes the highlight the keys gave, whatever row scrolls or redraws under it; it takes it again when it moves (`PopupMenu.pointerRests`) | none | same |
| Alert | Appears from 96 % | 220 ms, enter | 100 ms fade |
| Dock attention | No hop. The veil pulses three times (1.5 s period); the third rises and stays, a static plate | `dock.attentionPulses` 3 | static plate |
| Remove from Dock | The icon dissolves into Mist | 220 ms, exit | fade |
| Wrong password (lock, login) | The password field shakes sideways (`lock.shakeDistance` 12, four legs) | `lock.shakeDuration` 60 a leg, the outer ones half | no movement: the field dims to `lock.failureFadeOpacity` and back within `reducedMax` (the login screen always) |

Rules: no motion longer than 650 ms; nothing moves under the pointer during a click; the Mist grain never moves; every row
has its Reduce Motion form, at most `reducedMax`. **Blur in a fade** (owner decision Q-47): the compositor cannot vary a blur, so
a Mist surface that fades has its blur while it is at least `material.blurThreshold` (half) drawn, in and out
(`Appearance.blurShown`); a surface that slides keeps its blur all the way. **Appearance change**: light to dark is one frame for
every control (the colour behaviours stand down while `Appearance.switching`, motion.fast); "Auto" switches on the wall
clock's minute in every process. No Genie, no bounce, no poof, no magnification, no fan.

**One scale.** Every interface motion lasts one of 0, 100 (`reducedMax`, always a fade), 120 (`fast`: hover, a tint, a menu
leaving), 220 (`normal`: a fade, a slide of the bar or the Dock, a move), 350 (`slow`: a desktop switch, a carousel's turn,
the entrance and the exit cover, the shrink) and 650 (`panel`), or one of the named gestures of the table (drop, sprout, fold,
restore, the Overview's stagger, the horizon line's sweep and wait). A module token that times a motion refers to the scale (`"ref": "motion.normal"`). The
compositor's leaves are on the same scale (`looknfeel.lua`: 1.2, 2.2, 3.5; what is not named moves in `normal` on the
standard curve). **One vocabulary of curves:** every animation names one of `curveStandard` (moves and fades), `curveEnter`,
`curveExit`, `curvePanel` or `curveSprout`; never Qt's linear fallback or a named Qt curve (`tests/ci/motion_curves.py`, run
by `just check-literals`). **Ambient** motions are not interface motion and keep their own pace: a wallpaper or phase
crossfade, the saver's drift and fade, a video settling, the idle dim (they happen while nobody acts). Under Reduce Motion a
surface that slides (the menu bar, the Dock) fades where it stands instead, within `reducedMax`.

**Interruptible** (ADR-0059, carried to the shell and the apps; the finish plan of 2026-12-12, J5): a motion asked for again on
its way goes on from where it is. In QML an animation without `from:` starts from the value on screen (a Behavior does too);
one with a fixed `from:` jumps when it starts again before it ended. `tests/ci/retarget.py` (run by `just check-literals`)
fails on a one-shot animation with a fixed `from:` unless it says on its line, or above it or its group, why no jump can be
seen (`// retarget-ok: <reason>`: an item made for that motion, a surface hidden until it starts). Loops (a pulse, a spinner)
are not judged. **Fluidity** (owner decision Q-57): the signature gestures (the Overview, a desktop switch, Sprout, a window
resize) need 99 % of their frames on time, everything else P3's 95 % (`docs/testing/gates.md`, P3 and P3s).

---

## 9. Sound

Grassfield's own palette (`branding/sounds/grassfield/`, `ui/Grassfield/Ui/SoundEffects.js`). Alerts: meadow (default),
dewdrop, reed, lantern, ember, thistle. Interface events: screen-capture, trash-empty, dock-remove, power-plug,
volume-change, notification. Gestures (drop, sprout, fold, Overview) are silent. Sounds are optional and discreet (R-7.4). No
Apple sound.

- **One tonal family** (mallet, felt mallet, bell, gliding tone, pluck); no noise burst, no shutter clicks (audit 10.3).
- **Loudness by class**, the loudest 400 ms of the K-weighted signal (ITU-R BS.1770 momentary): alerts −19 LUFS (within
  1.5 dB of each other), volume feedback −19 (played at the alert volume), events (capture, Empty Trash, Dock removal,
  power) −21, notification −23 (the most discreet). Peaks ≤ −3 dBFS. `just check-sounds` checks provenance and targets.
- A sound never restarts while it plays (`SoundEffects.gapFor`).
- **Calm** (one mode since Q-42) holds the alert and the notification sound; the answers to the person's own action
  (capture, Empty Trash, Dock removal, power, volume) stay (Q-28). The notification sound has its switch in Settings › Sound
  (Q-38); an app allowed during Calm keeps its banner and its sound.
- **A timer or a reminder** at its hour (A11-41) is the answer to the person's own request: the chosen alert sound, under Calm too, at half
  volume at least, every 3 s for half a minute (`notification.ringEveryMs`, `ringCount`) or until its notice is stopped.
- **Visual alert** (Q-27): Settings › Accessibility › Alerts, off by default; the active display's edge lights up in
  Mist with the horizon line on each alert sound, at most three times a second, a fade under Reduce Motion (`osd.alert*`).

---

## 10. Iconography

- **App icons** (owner decision of 2026-12-01: the squircle tile is kept): a rounded-square tile, one light from the top,
  two layers of Mist over a ground colour from section 2, a glyph drawn on Grassfield's grid. No glass refraction, no
  Apple artwork or symbol. The system apps first (`branding/icons/apps/`). **One optical size** (audit of 2026-12-24): the tile
  spans 112 of the 128 grid, as the icon pack's, so no icon of the Dock looks larger or smaller than its neighbour (ADR-0040,
  amendment of that date); two apps of the default Dock never share a ground colour and a silhouette.
- **Symbols**: Grassfield Glyphs (owner decision Q-177, ADR-0122): a 24-unit grid, a line of 1.75 at 24 px (two weights: 1.75
  regular, 2.25 bold), ends that open slightly as Grassfield Sans' stems do, dots in lozenges, a gap where one part passes before
  another. Filled outlines, **one drawing for each optical size**, on whole pixels: `Icon` takes the one that fits the device pixels it
  fills (`PixelGrid.symbolDrawing`). Optical sizes 16 / 20 / 24 and no other (owner decision Q-49: menus and small buttons 16, toolbars, sidebars and rows 20; the 14,
  15, 18 and 22 of the UI audit of 2026-12-12, T1, are retired). One drawing per symbol, reused everywhere (menu bar status,
  Dock, sidebars); a sign typed in a font never stands for a symbol that exists (T2). **One chevron** (UI audit of
  2026-12-12, T2): `chevron-right.svg`, turned for down (`chevron-down.svg` is that drawing turned, checked by
  `icon_glyphs.py`) and for Back (`NavChevron` turns it at run time), at two sizes: `control.chevronSize` 16 (menus, rows,
  disclosures, pop-up buttons, path bars, headers) and the tool glyph size 20 (a toolbar's Back and Forward); the drawn 8 × 14
  chevron and the sizes 10, 12, 12.5 and 14 are retired; a pop-up that offers both ways shows `chevron-up-down`. **Symbols
  follow Text Size** with the text they accompany: `Icon` draws its optical size times `Appearance.textScale` on whole device
  pixels (`PixelGrid`), up to `control.textSymbolMax` 24 (a larger symbol is a picture and keeps its size); fixed chrome
  (tool buttons, check boxes, fields, the Dock, the menu bar's bold status glyphs, previews) sets `followsText: false`;
  `Appearance.symbolSize` gives a layout the same size. **Files' sidebar** and its Open and Save panels wear these symbols
  (T3: `PlaceSymbols` names them; `home`, `eject`, `drive-external` and `disc` were drawn on the grid for it), never the
  installed theme's. Regular is the default:
  the shared set `branding/icons/symbolic` (`Icon`), the icon theme's device symbols and the apps' toolbar symbols. Bold is
  for the menu bar's status items only (`ui/Grassfield/Ui/icons-bar/`, `Icon.heavy`): each file is its regular twin
  drawn at the bold weight. A weight is read in grid units (stroke width × 24 ÷ the side of the square viewBox): 1.75 is
  1.17 px at 16 px and 1.46 px at 20 px; 2.25 is 1.5 px at 16 px. **The files are
  written by `branding/glyphs/build.py`** from one line of text a symbol: nobody edits an SVG. `tests/ci/icon_glyphs.py` fails on a file
  that the build did not write, on a missing size, on a stroke or a second colour, and on a name that the code asks for and nobody drew.
- **Chrome weight**: the capsule's symbols are drawn at 10 px, where the grid's weights would be 0.7 and 0.9 px. They take a
  weight of their own, 1.4 px (section 12.3), outside the grid's scale and outside `icon_glyphs.py` (they are tokens, not SVG).
  It is drawn in whole device pixels (1 at 1x, 2 at 1.25, 3 at 2x: `PixelGrid.stroke`, ADR-0073), so a straight stroke covers
  whole rows.
- **The mark** (owner decision Q-141; ADR-0040): "Horizon", two bell-shaped hills, a near one and a farther, taller one, parted
  by a cut of mist, above a rounded horizon line. One colour, no gradient, no sun, no letter. One geometry
  (`branding/brandkit-proposal/build-horizon.py`) writes every file and the `mark.*` proportions, and `just check-brand` fails on a
  file drawn by hand. Two versions: the optical one for 16 to 24 px (wider mist, thicker line), the full one from `mark.fullFrom`
  (32 px). In the interface it is always `GrassfieldMark`, whose line falls on whole device pixels at every scale. Its places are
  few (`tests/ci/mark_places.py`): the Grassfield menu, in the bar's text colour; About and Grassfield's own rows of Software
  Update, in the green of section 2.1 for the ground (light or dark); and the boot screen, in the lock face's text colour. The lock and login screens show none. The line is the mark's: no window wears one (Q-44).
- **Glyph colour**: monochrome, `text` or `accent`; tiles carry a white glyph at ≥ 3:1 on both ends of their gradient.
- **Cursors** (`branding/cursors/`, ADR-0014 amendment 2026-12-10): Grassfield's own set on a 32-unit grid, SVG hyprcursor
  plus XCursor at `cursor.sizes`. Habits kept (an arrow up-left, a hand on links, an I-beam, a busy sign); forms Grassfield's
  own. Ink: `cursor.fill` black under a `cursor.outline` white rim (21:1); any pair can be chosen in Settings, warned under
  `cursor.minContrast` 3:1 and kept. One rim: every shape stroked `cursor.rim` 2.8 in the outline colour under its fill; badge
  glyphs at 1.6. One arrow: `cursor.arrowPath`, hotspot (5,3), scaled `cursor.badgeArrowScale` 0.86 about its hotspot under a
  badge; badges on a 5.6 disc at (24.5,24.5) that ends inside the grid. One busy form, the horizon arc, shared with `Spinner`
  and `ProgressRing`'s waiting state (and the boot screen's throbber, ADR-0042 amendment): track at `cursor.busyTrack` 0.45, a
  100° arc, one turn in 1100 ms over 18 frames; `wait`
  is the ring, `progress` the arrow with the ring in its badge. Reduce Motion: the still twin `NAME-still`, the arc at the top,
  switched live. Third-party apps: dconf locks the packaged theme; the Settings portal serves the live theme and size. Never:
  fading spokes, a spinning colour disc, a pointer traced from another set.

---

## 11. Accessibility

- **Focus ring**: 3 px of `accentLine` outside the shape, with a 2 px gap in the surface colour (`control.focusOutline` 3,
  `control.focusGap` 2), each in whole device pixels (4 and 3 at 1.25, 6 and 4 at 2x: `PixelGrid.stroke`, ADR-0073).
  Keyboard focus only, never after a click. Every surface is keyboard-navigable: Ctrl+F2 menu bar, Ctrl+F3 Dock (Tab moves,
  Return opens, Esc leaves), Overview with arrows. What takes the keyboard is in view, whole: a surface that scrolls follows it
  (`FocusInView`, `tests/ci/focus_in_view.py`). The ring is drawn outside its control, so a view that clips leaves it its room
  on every side (`PixelGrid.ringRoom`, `tests/unit/tst_wholerings.qml`, `tests/shell/whole_rings.sh`).
- **Contrast**: A2 everywhere (4.5:1 text, 3:1 glyphs and rings), on every Mist level.
- **No colour alone**: the capsule shows its glyphs at rest; Dock lines encode count by length; states have a shape or a
  word.
- **Preferences honoured**: Reduce Motion, Reduce Transparency (= Opaque), Increase Contrast (section 4.2), text size 1 to
  1.3, density.
- **Screen reader**: every control has an accessible name; Orca run filed in `docs/testing/` (R-8.2).

---

## 12. Components

Each component lists anatomy, sizes, states and its tokens. Specs in `docs/specs/` are updated with their lot.

### 12.1 Window and titlebar
Unified toolbar 52 px, title 15/600, sidebar edge to edge in `sidebarFill` with the sidebar Mist class, content on
`windowBackground`. Radius 16.7 pt. Plugin titlebar 32 px for third-party apps, same capsule, no line.

### 12.2 Active window: the horizon line (R-4.1.8)
- **No window wears a line** (owner decision Q-44, 2026-12-12, cahier § 13: the 2 px `accentLine` across the top edge of
  the key window is retired in the apps, the file panels and the plugin's titlebars). The heading keeps its name because
  token sources cite it.
- **Active**: the active shadow; selection in `selection`; the capsule filled; the title in full ink.
- **Inactive**: inactive shadow; selection in `inactiveSelection`; the capsule turns to an outline; the title and glyphs at
  `window.inactiveTextOpacity*`.
- `window.activeLineHeight` stays: it is the weight of the horizon line elsewhere (the visual alert's band, the Overview's
  desktop line, the busy arc).

### 12.3 Capsule (window controls, R-4.1)
- One capsule, 26 px high, radius 13, 2 px padding, three 22 px buttons: close (×), minimize (−), zoom (rounded square). Left by
  default, right as a setting.
- **Symbols, one optical size** (UI audit of 2026-12-09, section 8.1): in a 10 px box (`window.capsuleGlyphSize`) the cross spans 7
  (`window.capsuleCloseSpan`), the bar 8 (`window.capsuleMinimizeSpan`), the square's centre line 7 with a 1.25 corner
  (`window.capsuleZoomSpan`, `window.capsuleZoomRadius`), all centred, one stroke of 1.4 (`window.capsuleGlyphStroke`, the chrome
  weight of section 10, drawn at its width in whole device pixels). A stroke along a row or a column of pixels (the bar, the
  square's sides) sits on the device grid: a pixel's centre for an odd width in device pixels, a pixel edge for an even one. The
  capsule, its buttons and its symbols' boxes are placed on the device grid, and its outline is one device pixel at least, in the
  apps as in the plugin (ADR-0073). The same drawing in the apps (`WindowGlyph`)
  and in the plugin's titlebar (`glyphMask`); the generated GTK themes and the libadwaita sheet draw the same symbols as
  images made from these tokens (`ui/tools/gen-gtk-themes.py` `symbol_shape`: SVG files for GTK 3, PNG in GTK 4's sheets), GTK's own
  icons hidden.
- **Rest**: fill `text` at 6 % (dark 10 %), outline 10 %, glyphs visible.
- **Hover**: the capsule takes the accent tint (14 %, outline 35 %); close fills Terre `#9B4A35` with a white glyph
  (6.1:1); minimize and zoom take the accent.
- **Pressed**: 28 %, and the pressed button's disc darkens by 12 % (`window.capsulePressedShade`). **Inactive window**: outline
  only, glyphs at 38 %.
- **Motion**: the tint, the outline and the disc come and go on `motion.fast` (120 ms), a fade of at most `reducedMax` under
  Reduce Motion.
- **Zoom**: hover 450 ms or long press opens the tiling menu: halves, quarters, full screen, floating, send to desktop.
- Keyboard: Super+W, Super+M, Super+Alt+F. Accessible names on each button.
- Tokens: `window.capsule*`, `window.closeColor`, `window.minimizeColor`, `window.zoomColor`.

### 12.4 Dock (R-4.2)
Three forms, chosen live in Settings › Desktop and Dock › Dock form (`dock.form`: `horizon` default, `shelf`, `open`).
- **Horizon line** (default): no shelf. Icons rest on a 2 px line (`dock.lineThickness`, 88 % of the ground colour). Under an
  open app the line thickens to 4 px over a length that tells the window count: one window 25 % of the icon width, two
  50 %, three or more 70 % (`dock.indicatorOne/Two/Many`). A 1 px separator before Downloads and Trash.
- **Mist shelf**: a Mist shelf, radius 24, grain and rim, same lines under the icons.
- **Open air** (owner decision Q-58, "completely transparent"): nothing under the icons, neither shelf nor long line. The
  icons stand on the wallpaper with their 4 px lines alone under the open apps (same lengths, same ink: the ground colour
  with the better worst-case contrast over the strip under them, 3:1 or more, A2) and the 1 px separator. It is not a
  material: no new transparency, Highland Mist stays the only translucent one. Nothing else changes: the icons' tone follows
  the wallpaper under them as with the Horizon line.
- **Hover**: the name and window count as a tooltip; Horizon line and Open air raise a Mist veil behind the icon (inset 14,
  radius 24 at 48 and following the icon's size, the Dock's Mist at its own 60 %); Mist shelf lifts the icon 3 px.
- **States**: launching = pale line (40 %) pulsing; minimized-only = pale line (45 %); attention = veil pulsing three times
  then a static plate; badges (counter) top right; progress under the icon as the horizon line (12.22) on a small plate of the
  ground colour, its percentage in the tile's name and tooltip ("42 % done", Q-53).
- **Folders**: open in a Mist panel, grid or list, sprouting from the folder's tile (section 8, Q-54); the Dock's menus sprout from
  their tile too. No fan, no pile.
- **Never**: magnification (not even as an option; no scale, no module, no token), bounce, poof, dot.
- Position bottom (default), left or right; autohide; one Dock that follows the active display; desktop-aware filtering.

### 12.5 Menu bar
24 px, transparent by default (owner decision of 2026-12-09, cahier Q-19): text and glyphs take the tone of the wallpaper
strip under the bar. The band, when one is needed, is the Mist bar class, dark in the dark appearance and adapted to the
wallpaper in the light one: the "Show menu bar background" setting, a strip over which neither text tone reaches 4.5:1, a
full-screen window, Reduce Transparency (Opaque) and Increase Contrast. Left: the Grassfield mark, the app name (bold), its
menus. Right: the named desktop (13, a small desktop glyph), status glyphs redrawn on the symbol grid at one size (no glyph scaled beside the
others), the clock. What is at each end of the bar stops `spacing.md` (12) from the screen's edge (`menubar.insetLeft`, `insetRight`;
R-4.5.2). The open item's plate has the menus' highlight radius (7) and one margin, `menubar.highlightPad`, for
every item. Compact mode follows density.

**The In Progress capsule** (ADR-0074, owner decision Q-51; `docs/specs/menubar.md`). An ongoing activity's item grows
downward from its own place in the bar into a one-row capsule of menu-class Mist at the menus' corner (`ongoing.capsuleRadius`,
`radius.menu` 12, never a pill), `ongoing.capsuleHeight` 36 tall, `ongoing.capsuleGap` 4 under the bar, its leading edge under
the item's (shifted only to stay on screen), at most `ongoing.capsuleMaxWidth` 300 wide: the app's icon at 20, the title in
13/600, the time or the percent in tabular figures (a check when done, the word when stopped), and the progress as a horizon
line along its lower edge (`accentLine`, the Dock's line weight, pale and pulsing without an amount). It comes at a moment (done,
stopped, a timer's end, an incoming call) for `ongoing.momentMs` 4 s, one at a time, or after the pointer rests on the item for
`control.tooltipDelay`; then folds back into the item. A phone's call that rings (ADR-0103 lot C3) is the one capsule with buttons: Decline (destructive) then Answer
(primary) at its end, at most `ongoing.callCapsuleMaxWidth` 416 wide, for as long as it rings; then its item in the bar has the caller's name beside its time, at most `ongoing.callNameMaxWidth` 160 wide. It comes and goes as a drop (section 8), a fade under Reduce Motion. A click opens its **large** size in place,
`ongoing.popoverWidth` 300 wide, with the details and the buttons; another activity then stands beside it as a small drop. The same capsule shows the music that plays
(cover `ongoing.artSize` 72), says the short messages (volume, brightness, mains, headphones; `ongoing.messageWidth` 240 at least), the next event and the files held for a
moment (`ongoing.fileSize` 48). One object with one form, whatever it says. Never centred,
never black, never a pill, never shaped round anything: the habit of glancing at what is going on, in Grassfield's form.

**José** (ADR-0123, ADR-0128, owner decisions Q-181 and Q-195; `docs/specs/jose.md`). Her symbol, `jose`, at the size and the weight of the status glyphs. Its horizon line (12.22), under it, moves while an answer is awaited; the words "Answer ready" beside
it say that one came, and her accessible name always says the same. Her panel is described in 12.30.

### 12.6 Menus and context menus
Mist menu class, radius 12, rows 24 px, highlight radius 7 in `accent` with `accentText`, shortcuts right-aligned (⌘
symbols on a Mac keyboard, text on a PC). Fewer icons: only where the icon is the content (open with, share). The menu bar's menus
(the Grassfield menu, the app's menus, the status menus) sprout from their title (section 8, Q-54). A menu taller than its room (a
small window, a long menu under the bar) keeps to it and scrolls between two strips with a chevron (`menu.scrollStrip`): the wheel,
the pointer resting on a strip (`menu.scrollStepMs` a row), the keyboard, which keeps its row in view. Nothing in a menu is ever out
of reach.

### 12.7 Buttons and controls
Height 24, radius 6. Primary: `selection` fill, `selectionText`. Secondary: `text` at 8 % fill. Destructive: `destructive`.

**Two fills of the accent, one rule each** (owner's answer to Q4 of ADR-0039, 2026-10-29). *What is chosen, on or the default* is
`selection`: a primary button, a switch, a checked box or radio button, a selected row, so that one green says "on" and a white mark reads
on it (4.87:1 in dark, where white on `accent` would not). *The menu row the pointer or a key is on* is `accent` with `accentText`
(12.6). They are the same colour in light and two greens in dark (`tst_selectionroles`).

Switch, segmented control, slider, checkbox and radio keep their components (`ui/Grassfield/Ui/`) with the new colours.
Focus ring as section 11. **The slider's track is the horizon line** (12.22, Q-53): `horizon.thickness` in `accentLine` up to the knob
(the inactive fill while the window is not key) over its track; the pill knob and its target are unchanged and its place carries
the value; Increase Contrast raises the track (`horizon.trackOpacity`) and outlines the knob. The knobless level of Quick Settings
is the OSD's level (12.11): the whole range is the thin line at `horizon.trackOpacity`, the level the line thickened
(`control.sliderTrackCompact`) in `accentLine`, or the text colour where that holds under 3.5:1, so the level is the strong part in
both appearances (2026-12-25; it was a white fill on a dark track, read the wrong way round in light). **An app's volume** (`AppVolumeRow`, A11-41:
the bar's Sound menu, Quick Settings' Sound, Settings › Sound) is one row: the volume glyph, which mutes the app, its name in the body
role over `control.appVolumeNameShare` of the row, and that knobless level; in a menu, narrower than `control.appVolumeStackWidth`, the
name stands over the level. A progress bar is the horizon line (`ProgressBar` draws `HorizonProgress`).

**What is off can be seen** (A2; 2026-12-25). A switch that is off, an empty check box and an empty radio button have an edge at
`control.offEdgeOpacity` of the neutral edge colour: 3:1 on every window surface and every Mist class
(`tests/visual/test_contrast_tokens.py`), where the fills alone are 1.25:1 to 1.4:1 in light. In light the switch's white knob has
the same edge, since its side is the state. Increase Contrast makes both stronger. A disabled menu row is dimmed whole, its shortcut
too.

**Targets** (R-5.4.3). A control drawn less than 24 px tall (a switch 16, a row's pop-up 20, a slider 22) answers in the room above and
under it up to `density.minHit`; in Settings a click anywhere on the row of one switch or one check box is that control's.

**One button per role** (UI audit of 2026-12-12, K3): a push button is `Button` (the Store's Install, Open and Update are its
variant: the accent ink at the title weight; disabled, the whole button dims; on an app's page, where it is the one thing to do, it is the
primary button: the accent fill, ADR-0107), an icon button is `ToolButton` (`menuButton` when
it opens a menu, a caption with `text`). Nothing outside `Grassfield.Ui` draws a button of its own; a card, a tile, a cell or a
row that is announced as a button says what it is (`tests/ci/buttons.py`, run by `just check-literals`).

**Two icon-button sizes** (K14), and no third: regular, a 28 box with a 20 symbol (`control.toolButtonSize`,
`control.toolIconSize`), and compact, a 24 box with a 16 symbol (`control.toolButtonCompactSize`, `control.toolIconCompactSize`)
for a dense row: a list's footer, a notification's close, the playback transports, Search's pin and copy, a tab's close, the
capture card. Both keep 4 px round the symbol; the compact box is the hit target of R-5.4.3. Only a toolbar group's buttons are
wider than tall (section 12.9).

**Close and dismiss** (R-4.9.2, R-5.4.3): one symbol, `CloseGlyph`, the capsule's cross (section 12.3) at
`control.closeSpan` (7: banners, cards, the Feed, tabs, a toolbar's Close) or `control.closeSpanField`
(6: inside a field, a chip or a small filled disc), stroke `window.capsuleGlyphStroke`, round caps. A `ToolButton` with
`iconName: "close-glyph"` draws it. No filled disc with a knocked-out cross, no octagon. The click target is at least
`density.minHit` around it, even when the disc drawn is smaller.

### 12.8 Fields and search
Fields: `fieldFill`, radius 6, placeholder `fieldPlaceholder`; every text entry is `TextField`, `TextArea` (several lines: it grows
with what it holds, then scrolls; Tab leaves it; Return adds a line and Ctrl+Return keeps it, or, for a message, Return sends it and
Shift+Return adds the line; radius 12, or 6 in small text in a card), `SearchField`,
`PasswordField` or `SpinBox` (one fill, `control.fieldHeight`, the focus ring outside; UI audit of 2026-12-12, K5: nine fields
were made by hand), Files' toolbar search included; `tests/ci/components.py` refuses an editable text role elsewhere. A hidden password's dots stand half a dot
apart, and so does the caret (`control.passwordDotGap`; `boot.bulletGap` on the boot screen). Search field: one component, `SearchField` (a flat field
`toolbar.searchHeight` 26 tall, its glyph, its clear button), in the windows' sidebars and toolbars, the Apps panel and
Search. Search panel (UI audit of 2026-12-09, 5.7; owner decision Q-35): width 520, Mist overlay class, the Apps panel's
floating corner (18) and place, the field as its first row (not a separate field above it), results in the type scale (title
13, line 12, rows of 48), group headers in 13/600 (no heading role in Search: it is a list).

### 12.9 Sidebars and toolbars
Sidebar edge to edge, `sidebarFill` with the sidebar class; section headers 11/600 uppercase tracking +0.06 em
(`SidebarHeader`, one component for Files and the Store; its words are written in sentence case, and read so by a screen reader);
selection in `selection` (active) or `inactiveSelection`.

**The one row** (UI audit of 2026-12-12, K1: five apps drew five selection rules and three row heights) is Grassfield.Ui's
`SidebarRow`: the selected row is filled with the accent (`colors.selection`, its text `selectionText`) while the window is key
(active, or held key by a shell menu) and with `inactiveSelection` while it is not, whether the list has the keyboard focus or
not; the pointer's row takes the hover ink (section 8, Hover); the corner is `radius.highlight`; a row is `sidebar.rowHeight`
(32) unless it holds more (Activity's resources: a graph and three lines; a page's thumbnail); the keyboard's ring stands
outside the row. Every sidebar (Settings, Files, the Store, Activity, the Viewer, Preview's thumbnails) and every list of an app
window (Files' views, Activity's processes, Settings' pickers, input sources and sound table) follows this one rule; there is no
"unemphasized" grey. Its rows and its search field start `sidebar.inset` (10) after the gutter (`window.sidebarPanelInset`, 8) and end 10
before the content, in every app (audit of January 2027, VQ-013). A sidebar row's symbol is monochrome on the Mist, on no tile, in the window's
secondary ink (the selection's text colour on the accent), one symbol per meaning (UI audit 2026-12-09, 5.10). Toolbars: unified
with the titlebar, 52 px, capsule groups.

**The toolbar's one grammar** (UI audit 2026-12-09, 8.2). Every app's toolbar is built from the same three pieces, so the
window capsule's form carries across the whole bar:

| Piece | Anatomy | Tokens |
|---|---|---|
| Group (`ToolbarGroup`) | A flat capsule as tall as the window capsule (26), white at `toolbar.capsuleFillOpacity` (light) or `capsuleFillOpacityDark`, a hairline of the text colour at `capsuleRimOpacity`, no shadow; Increase Contrast draws the control outline. No padding of its own. | `toolbar.capsule` (ref `window.capsuleHeight`) |
| Group button | 32 × 26; its hover, pressed and selected plate is a 28 × 22 pill nested 2 inside the group on every side (concentric, as the window capsule's 22 px buttons in theirs). Glyphs at the tool size. | `toolbar.groupButtonWidth`, `groupButton`, `buttonInset` (ref `window.capsulePadding`) |
| Divider | A hairline 14 tall between two neighbouring buttons that are shown, never beside a selected one (its pill parts them). | `toolbar.dividerHeight`, `dividerOpacity` |

- A single action is a single-button group (32 × 26), not a bare glyph. The closed search is one too; it opens into the
  shared field, 26 tall (`toolbar.searchHeight`, ref `toolbar.capsule`). A choice (Files' views, Screenshot's tools, the
  capture toolbar's Picture | Video and its areas) is a
  group of radio buttons whose selected one shows its plate.
- The title is the window title size at the title weight (`window.titleSize`, 15/600), on one line; a subtitle under it is
  Callout (12) in the window's secondary colour.
- Retired: the 36 px lifted capsule and its shadow (`toolbar.shadow*`), 34 px group buttons, the 28 px field and segmented
  control beside 26 px groups, Files' bare Share, Tags and Action glyphs, three private back and forward capsules, Files'
  own view-switcher geometry (`files.viewSegmentWidth`, `viewGroupPadding`, `viewPill*`, `viewSeparator*`).

### 12.10 Sheets, alerts, popovers
Sheets drop from the toolbar, radius 16.7, Mist panel class: an app's sheet is Grassfield.Ui's `Sheet` (it fills its window, drops
from the toolbar, Return and Esc; UI audit of 2026-12-12, K7); the shell's floating sheets (Force Quit, Share, an app's About)
are the sheet shape of `shell/overlay/Dialog.qml`, the same corner and footer. Alerts: radius 26, never a heading role; title
13/600; buttons full width. The symbol, 48 in a frame 64 high (`AlertSymbol`), starts on the line of the title and the text: its drawing, not
its box (`panel.alertSymbolInset`, VQ-059); an app's tile does the same. Every alert is `AlertFrame` with `AlertButtons`, the shell's confirmations and notices included
(`Dialog.qml` draws them since K7). A form in a sheet is groups of rows, as in Settings: the title at the row's leading edge, its control at the
trailing edge, no label set to the right and none ending in a colon (the print sheet; the Save panel since January 2027, VQ-082:
`PanelGroup`, `PanelRow`). Files' Go to Folder is a sheet with a field and a list of its own, on the same surface (VQ-098). The Open and
Save panels are not sheets but windows: a whole Files browser on the opaque ground of a window (`colors.windowBackground`), which the
person moves and resizes; only what opens over them is on Mist. Popovers sprout from their anchor (section 8, Q-54): Now Playing from its bar item, the
tiling popover from the zoom light. **A destructive button is never the default** (docs/specs/system-dialogs.md section 3): it is drawn with the
destructive label, Cancel is the filled default and takes Return and Esc, with no exception (Files' copy and move conflict asks
with Keep Both as its default since 2026-12-24: ADR-0035 Q18, amended). `Sheet` and the shell's confirmation apply it by themselves; a
sheet's extra button that loses something says so with `destructive: true`. Tab and Shift+Tab go round a `Sheet`'s own controls, never
to those of the window under it. Popovers: radius 18, a tail of 19 × 13. **A
question that answers itself** is the one other case: Restart, Shut Down and Log Out, just chosen and with a countdown, have the
action as their default, so that Return does now what waiting would do; Esc cancels, and the question names the commands that still
run in a terminal (docs/specs/menubar.md). **A question that comes by itself** and lets something happen (a permission, a screen to share,
a program to run, an agent's change) is pressed by Return and Space only on the button the person reached, whichever is filled, and what
is typed for another window leaves it as it opened (`AnswerGuard`: docs/specs/system-dialogs.md, common rule 3). A sheet is 420 px wide (`control.sheetWidth`); one that shows steps side by side asks for
more (`Sheet.panelWidth`, Connect's guides: `settings.guideSheetWidth`) and narrows with its window. While it is open Tab and Shift+Tab
go round its own controls, never to the window under it.

**The Help sheet** (« Aide » in the Grassfield menu, and from the search) is the shell's sheet shape, `panel.helpWidth` 720: its
topics in the sidebar's rows on the left (`panel.helpTopicsWidth` 224, a glyph and a name, the accent on the chosen one), the page
on the right with its title, at most three short paragraphs of body text, its keys in rows (the command in `textSecondary`, the
keys right-aligned at 600) and at most two buttons. `panel.helpHeight` 432 holds its thirteen topics without scrolling on 1280 × 720
(`tst_help`: a topic more makes it taller; the thirteenth was cut in two, VQ-077).
At the standard text size no page scrolls: a text that does not fit is shortened.

**The popover** is Grassfield.Ui's `Popover` (UI audit of 2026-12-09, T4: the bar's popovers had corners of 12, 18 and 30 and
two Mist classes): the panel class at the menu's elevation, `radius.popover`, and an optional tail (`popover.tailWidth` ×
`popover.tailHeight`) on one edge pointing at what opened it, kept clear of the corners, filled with the body's Mist and
overlapping it by one device pixel. The host's blur region takes `radius` and the tail's own triangle, row by row
(`Popover.tailSteps`), never its box. Inside an app's window, where nothing is
blurred behind it, `paper` lays the Mist over the window's paper, so what it covers never shows through (Files' View Options, the
Viewer's Info). Now Playing draws it (no tail: it
hangs under the bar), and the In Progress popover with its tail rising to the bar under its item; the sound menu and the
layout menu are menus of the menu class. Every other floating panel opened from a place or an item draws it too (UI audit of
2026-12-12, K6): Settings' colour well (its tail on the edge facing the well), the Viewer's Info (its tail at the Info button),
About This Wallpaper, the tiling suggestions, Emoji & Characters and the weather location (no tail: opened at a point or
centred in a zone). A tail is never drawn by hand (`tests/ci/components.py`); the Dock menu's tail (a menu), the tooltip's
pointer and the Dock stack (a Mist panel with a panel's elevation, R-4.2.3) are the written exceptions.

**Glance** is a panel with one header: the name, then previous and next with their count, the contact sheet, full screen, and one capsule
that opens the item (ADR-0083, ADR-0084). It is never narrower than `preview.glanceMinWidth`, where the capsule holds an application's name in French. In
full screen the item is on the window's paper, without a black surround; the header and the pointer leave after
`preview.fullScreenIdleMs` and come back with the first move. **The contact sheet** is a grid of the list's items, a picture of at most
`preview.sheetPictureSize` over a name, in cells of `preview.sheetCellWidth` × `preview.sheetCellHeight`; the current one is a plate of
the accent, as in Files' lists. Its three symbols (`sheet`, `fullScreen`, `leaveFullScreen`) follow section 10's grid and stroke.

**One form for every system prompt** (UI audit of 2026-12-09, section 10.5; ADR-0035 9-18 and 5a-4 amended). The polkit sheet,
the secret sheets and their notices, the safe-mode alert and the portal's permission alerts draw Grassfield.Ui's `AlertFrame`:
`panel.alertWidth` 260, `radius.alert`, the panel Mist with the alert elevation, the symbol in a 64 frame at the top left, the
bold title and the text left-aligned `panel.alertTextInset` from the edges, a little above the middle (`panel.dialogRaise`), the
alert's entrance (section 8). Its buttons are `AlertButtons`: capsules of one width filling the row, stacked at the row's width
with the default on top when the widest does not fit in its share (long labels, French, text size 1.3), in the order given
where none is the default. Identifiers (a polkit action, a program's path, the service that asked) are never on the alert
itself: a plain sentence says who asks, `AlertDetails` ("Details", closed, reached with Tab) holds the identifiers. An
application window's alert keeps the window opaque (`paper`: the Mist without blur over its paper). What tells the security
process's prompts apart is their content, never their frame: the authorization sheet alone shows the lock and the title
"Authentication required"; every system prompt dims the whole screen from the overlay layer, which no app window can. Their
fields are one style (`FieldFrame` under `TextField` and `PasswordField`) and one height, `panel.alertFieldHeight` (the
capsules' 28). A refused password reads "Incorrect password. Try again." everywhere (lock, login, authorization).

### 12.11 Notifications and Le Fil
Banner radius 18, Mist notification class, app icon 32, title 13/600, body 13. "Le Fil" (the notification history) opens
from the right edge; groups by app; Calm's switch at its top. Calm is one mode (Q-42: the former Quiet merged into it, with its
schedule and its allowed apps in Settings › Calm): its switch is on the head (a Mist plate with "The Feed" as a small heading and Clear
All); a collapsed group shows its newest card and "N more"; a card's first line ends with its sender's name and the time (a line of their own above the title where it has no room for them); Undo stands beside the
name of the Feed for a while after a clear; under the head the clock's card (A11-41), a second plate of the same class: a field that sets a
timer or a reminder in words, what it understood in the caption role under it, then a row of a menu item's height for each one that waits
(glyph 16, name, when in the secondary colour, an x); a bell before the menu bar's clock says that something came and went unseen. A banner comes alone over
anything: it casts the notification shadow and arrives on the panel curve. The Feed's plates are one column a banner gap apart, which scrolls and is clipped at its
edges: they carry their rim and no shadow (it would be cut there, and darken the next plate), and a card that arrives in the open column takes its place on the
move curve in `motion.normal`, as what changes inside a surface does (section 8). The OSD
is the first card of the Feed's column (UI audit 5.8; owner decision Q-35): a banner's width, the panel class, its glyph and
name, the level in words and the level drawn as the horizon line (the Dock's 2 px line thickening to 4 px over the level). It can say a
sentence in place of a name and a level (a place too small for a window): then twice as long, `osd.sentenceDelay`.

### 12.12 Quick Settings
Cells of 63, gap 13, Mist panel class; tiles and the levels are cards (radius 12, section 6.1); details open in place. One panel (radius 18)
with the tiles on it as its near plane; the toggle disk is concentric with the tile's rounded end; an on tile takes the
accent tint and outline, its state also in words. It comes in from the right edge on `motion.panel` (650 ms).

### 12.13 Overview (layout kept, owner decision of 2026-12-01)
A row of **named desktops** at the top (rename in place, + to add), windows of the current desktop below with their app
label, and the **minimized strip** under a divider (O7: 144 × 90 thumbnails, gap 16, up to 10). Mist overlay class. What
makes it Grassfield's: names, the Mist, the horizon-line selection ring, the staggered motion of section 8. The Switcher wears
the same ring round the chosen app, its name under the row in 13/600 (UI audit 5.8; owner decision Q-35).

**The selection ring** is Grassfield.Ui's `SelectionRing`, one component for every chosen item a keyboard moves through (the
Overview's desktops, their names, windows and minimized strip, the Switcher's app, Search's selected row, the share picker's
tile): `selection.ringWidth` 3 (the focus ring's width) in `colors.accentLine` where it holds `control.focusRingMinContrast`
on the surface under it, else the text colour; outside the item by `selection.ringGap` 1, concentric with its corner, so the
item keeps its size; or `inside`, on a row's own edge, so it never covers a neighbour. Over a picture no single colour shows on
(a window of the Overview on a wallpaper that goes from the sun to the night hills) it is two lines of that width: the light
ground's colour, and the deep one round it (`edgeColor`), so one of them holds 3:1 on anything (audit of 2026-12-25, A3-34). `DropRing` (12.19) is the same ring
for a drop target, `FocusRing` (section 11) the keyboard focus. No surface draws a ring by hand: `tests/ci/rings.py` (in
`just check-literals`) fails on a `border.width` taken from a ring width outside the three components (the security process
and the login screens excepted, R12).

### 12.14 Plateaux
Window groups staged on tiers in depth (not a strip of thumbnails on the left). The current group in front, others behind
on lower tiers, each with its name.

### 12.15 Apps panel
A Mist overlay with the search field inside the panel (not a separate capsule above it), the page heading "Apps", grid of
tiles. The delete mode is static (UI audit 5.7; owner decision Q-35): no icon moves; an app the Store may remove stands on a
plate of Mist (the panel class, the card corner) with its Remove button in the place of its name, clear of the icon.
A person's own arrangement (docs/specs/apps.md A13): a **folder** is a tile of an app's size and corner (`launcher.iconSize`,
`launcher.highlightRadiusScale`) in the neutral fill, with its first four apps two by two (`launcher.folderIconSize`,
`launcher.folderGap`); opened, it shows in the panel, Back and its name in the place of the chips. **As a list**, a row is a result row
of Search (`launcher.listRowHeight`, `launcher.listIconSize`: the name in the body role over its line in the callout role), its hover and
its selection the row's. **A drag** leaves the item dimmed in its place, carries its icon, says the new place with a line in the ring
colour (`drop.ringWidth`) and the item that would take it with the drop target's ring. The View button, a menu button, ends the row of
the chips.

### 12.16 Lock and login
Lock: wallpaper from the Grassfield collection, Mist lock class, clock at 96, the user's name, password field
radius 26. "Change User" at the foot only when the machine has more than one account (ADR-0096; the login screen's foot capsule); the
layout's code at the start of the field with several layouts; the line under the field says what the fingerprint reader waits for or
refused (security.md). Security code (`WlSessionLock`,
PAM) is untouched; any visual change gets the security review (R12).
Login (greetd, ADR-0071): the same lock face on the Grassfield hills at the hour it is (dark set, Q-197), from the same Grassfield.Ui parts the
lock draws; once the password is accepted it fades to its ground before the session starts (A-17).
`LockMist` (Mist of the lock class in two reliefs, in the hour's dark tint over the hills, ADR-0075), `LockClock` (date in the region's order, the clock), `AccountPicture`
(the picture or the initials), `PasswordField` (the dark inset, radius 26, the return arrow, no ring: U23), `LockMessage`
(the line under the field, the Caps Lock hint, `lock.messageSize`) and `ShakeCue` (the wrong-password cue, section 8). At
the foot: the keyboard layout ("Keyboard: French", a keyboard glyph before it, the name in the screen's language), Restart and Shut Down (not while somebody's session is
open: a line in the same place says so, `lock.messageSize`, ADR-0096), capsules in the field's dark inset with the lock
face's white ring (`lock.focusRingOpacity`, 3.48:1 over the Mist; the accent ring would fall to 2.06:1), reached with Tab, a
click never taking the keyboard from the field. Restart and Shut Down ask twice: the first press arms the button, whose word
becomes the question ("Restart now?", its new name announced), a second press within `lock.powerConfirmMs` confirms; Escape,
Tab away, a click elsewhere, typing or the window's end disarm it; the new word fades in (`motion.fast`, at most
`reducedMax`). Any click focuses the field, as on the lock. With two or more person accounts (owner decision Q-31) the
account column starts as the account picker: one tile per account, `AccountPicture` over the name (the full name, else the
login name) in the lock face's white, `lock.accountTileWidth` wide, wrapping within the screen; the arrows move, Return or
Space chooses, the tile with the keyboard wears the lock face's white ring; Escape on the empty field or the foot's
Change User goes back to it. What the lock or the login screen does with the password stays with each (PAM in
shell/security, greetd in packaging/greetd).

### 12.17 First run and Quoi de neuf
First run belongs to the ISO (ADR-0045); the seven-step board is the reference for that work. Quoi de neuf shows the signed
notes of `grassfield-notes.json` (ADR-0033) after an update as a simple alert, in the one alert form of 12.10 (UI audit
2026-12-09, 5.8: `AlertFrame` and `AlertButtons`): the Grassfield symbol, the bold title (never a heading role), the version, three
highlights after a short horizon line, "Continuer"; it enters as an alert (from 96 %), not as a sprout.

### 12.18 Desktop
Icons with labels in `text` on a light wallpaper (and white on a dark one, chosen by the wallpaper luminance), selection
plate in accent at 20 %. An icon is `desktopIcon.sizeSmall` 48, `size` 64 or `sizeLarge` 96 (Icon Size in the desktop's menu and in
Settings); its slot grows with it, and its name stands right under it, nearer to its own icon than to the next one. A name of two
lines breaks between words, else before its extension. When there are more items than slots, the last slot is a tile of the size of
an icon, neutral (`desktopIcon.moreFillOpacity`), with an ellipsis, named by what is not shown (« 39 autres éléments »): it opens the folder. A drive in use has its
icon among the files, with its label. **A group** (Group by Kind) is one tile, never a pile nor a fan: the kind's icon on that same plate, its
name, how many files it holds on the second line, an arrow in the corner (right: closed, down: open). It opens in place, its files after it on
a quiet neutral plate (`desktopIcon.groupPlateOpacity` 0.1, `radius.control`), one group at a time. While an icon is dragged, its picture is under the pointer, where it was taken.

Widgets in the Mist panel class, sizes S / M / L, each in the cells it was given: a widget that has no room on a smaller screen is
not shown there, and comes back in its place. Third-party widgets are not in v1. The widget gallery (`widget.galleryWidth` 624,
`galleryHeightFraction` 0.92) has two columns between the first column of cells (`widget.galleryInsetLeft` 196), where a new widget
lands in sight, and the Feed; under each preview its name, its sizes in a `SegmentedControl` and two quiet buttons (Add to Desktop,
Add to Feed): the one filled button is Done.

---

### 12.19 Drop target
One look for every drop target (Files' rows, icons, columns, sidebar and path bar, the Dock, the Overview's desktops,
Plateaus, the desktop): `DropRing`, the selection ring outside the target's shape (`drop.ringWidth`, `drop.ringGap`, ref
`selection.ringWidth` and `selection.ringGap`: the `SelectionRing` of 12.13), in `colors.accentLine`, fading in and out on `motion.fast` (a fade within `motion.reducedMax` under
Reduce Motion). A target that does not take the drag over it shows the ring in the secondary colour with a no-entry mark at
its corner (`drop.markSize`, `drop.markStroke`): a refusal is a shape, not only a missing highlight (R-8.4). A drop target is
never drawn in the keyboard focus colour. A target that opens under a resting drag (a Files tab, folder or sidebar place)
opens after the one spring delay, `drop.springDelay` 500 ms (`files.springDelay` refers to it); meanwhile the horizon line fills
under the target, from empty when the drag rests to full when it opens (`HorizonProgress` `waiting`, 12.22, Q-53): along a row's
name, a column entry's or a place's bottom, an icon's plate, a tab's foot. (UI audit 10.6.)
**What is dragged** (Files, R-6.13.8): the picture of the item held, at the icon view's size, and, for several items, their
number in the Dock's counter form (12.4) at the picture's top right corner (`files.dragCountSize`, `files.dragCountOverhang`),
on the accent: the red of a counter means something waits, and nothing does here. One picture, never a pile. A listing scrolls
while the drag is held within `files.dragScrollZone` of its edge, the faster the nearer the edge (`files.dragScrollSpeed` at the
edge itself); under Reduce Motion it moves a page at a time, at once.
**Everywhere** (the finish plan of 2026-12-12, J5): Files' tabs (their pill), Settings' wallpaper preview and a memo's writing
area wear it too. A DropArea that is not a target the ring can wear (the insertion slot between Files' tabs, a whole window, the
bare desktop whose folders wear it) says why above it (`// drop-ring-exempt: <reason>`); `tests/ci/drop_rings.py` (run by
`just check-literals`) fails on any other DropArea in a file without a `DropRing`.

### 12.20 States
`StateMessage` (Grassfield.Ui) is the one form for empty, loading, failed, missing-service and offline views: an optional
symbol at 24 px, or the `Spinner` while busy (none where the page already has the horizon line, as the Store: one progress at a time); one sentence at body size in the surface's secondary colour, with an optional
callout detail; one optional action, and after a failure Show Details for the system's own text. Centred in a column of at
most 320 px (`stateMessage.*`), or `leading` under a list or in a menu. A failure that needs an answer is an alert; work with a
known length is a progress bar, the horizon line (12.22) with its amount in words. Never a heading role, never colour alone. A missing service: the shell hides the control and
Settings explains (`docs/specs/ui.md`, States). A failed action in the shell is said in the Feed (`Failures`). (UI audit 10.6.)

**Illustration** (owner decision Q-55): an empty view or a first launch may show a small Highlands scene above its sentence, in
the symbol's place (`scene`): the wallpaper's hills in three flat layers under a quiet sky, in the picture corner
(`radius.artwork`), at most 132 x 88 (`stateMessage.sceneWidth`, `sceneHeight`) on whole device pixels, in the brand palette
only (section 2.1), with a light, a dark and an Increase Contrast form. One scene per subject: an empty folder (an open, empty
folder), no search result (a cairn on empty hills), the empty Feed (a low sun), the first memo (a sprout). Decorative: the
sentence says everything and assistive technologies skip the picture; still, so no motion. Not in a leading message, a narrow
column or while busy. Familiar in the habit (an empty view that is drawn, not blank), Grassfield's in the form (its own
Highlands, its own palette). Each is the project's own drawing (gate D1c is closed, Q-155).
- **Two items of one name** (Files' question about a taken name): both are shown, one under the other, each with its icon, its date and
  its size, the newer one marked in words. **A read-only folder** has the lock symbol after its name, in the secondary colour, named for the
  screen reader. **A window that shows work in the background** (Files' In Progress) opens without the keyboard, in the lower right
  corner of the window it belongs to, 16 points in; a question never opens under it.

**The steps of a guide** (owner decision Q-139; Settings › Connect, Add Phone… and Add iPhone…): at most three, side by side, each a
picture as wide as its column over one sentence that begins with its number. The picture is the wallpaper's artwork (day in light,
evening in dark) with a phone before it, cut by the lower edge: a body without a button, a notch or a camera, a screen of shared
symbols and lines that stand for words, the row the sentence speaks of filled in the brand green. Brand palette only, with its
Increase Contrast form; no word, no maker's phone, no maker's screen. Decorative and still, as a scene: the sentence says
everything. A QR code takes a picture's place and has a name for assistive technologies; it is black on white in both appearances,
four pixels a module at most, always a whole number of device pixels. These drawings are the project's own too.

### 12.21 Section header
`SectionHeader` (Grassfield.Ui) is the one caption of a group of rows (UI audit of 2026-12-09, 8.4: one section anatomy):
the title in the Headline role, 13/600 in the text colour, in sentence case, with an optional description under it in
Callout (12) in the surface's secondary colour, wrapping on the callout line height; both start at the labels' inset of the
group below (`inset`). A long title wraps like its description (French, Text Size); the header ends with its gap to the group
(`spacing.sm`), and its baseline is the title's first. Never a heading role, never bold 700, never capitals, never a header card that
repeats the page's title. It is a heading for assistive technologies. The sidebar's own section headers (12.9) are the sidebar's, not this caption.

### 12.22 Horizon line
The Dock's line is the form of every progress and every wait (owner decision Q-53, cahier § 13): one line from the Dock to the
apps. Grassfield.Ui's `HorizonProgress` draws it; nothing else draws a progress bar.

- **Anatomy**: a line `horizon.thickness` 2 thick (ref `window.activeLineHeight`), in whole device pixels at every scale (it is
  drawn with `PixelGrid.stroke` and placed on a device row), round ends of half its thickness (1 px). The filled part is
  `colors.accentLine` (light `#27723F`, dark `#8FCB9B`); the track is the same colour at `horizon.trackOpacity` (the ladder's
  0.14; 0.4 under Increase Contrast).
- **Determinate**: the filled part grows from the start to the value, never shorter than its own thickness once something is
  done; a new value glides in `motion.normal` on the standard curve (at once under Reduce Motion).
- **Indeterminate** (work with no count yet): a segment of `horizon.sweepFraction` of the line crosses it in
  `horizon.sweepDuration` (the horizon arc's turn), on the standard curve; under Reduce Motion, a still full line.
- **Wait** (`waiting`, a spring-loaded drop target, 12.19): the line fills from empty to full over `waitDuration`
  (`drop.springDelay`), at the clock's pace (its length is the time left, so it is the one linear motion besides the Overview's
  progress); under Reduce Motion, the still full line, which fades in within `motion.reducedMax`.
- **Never** along the top of a window (Q-44), and **never alone**: a number, a length or a word goes with it (a copy's
  "41.9 MB of 111.6 MB", a level's percentage, "Loading apps…", a page's "2 of 3" for assistive technologies, a tile's
  percentage in the Dock's tooltip and name). Disabled, it dims to `material.disabledOpacity`.
- **Sites**: `ProgressBar` draws it (Files' copy window under the item's name, Settings' updates and wallpaper, the Store's
  operation sheet); the Slider's track (12.7); the Store's page loading along its toolbar's bottom edge (indeterminate); the
  Dock's progress under a tile's icon (12.4); Files' spring-loaded targets (12.19); the OSD's level (12.11); Glance's card under
  "Preparing the pages…" (indeterminate, `preview.cardIconSize` wide, ADR-0085).
- **Pages**: `HorizonPager` shows pages as dashes on the line: one dash of `horizon.pagerDash` per page, the shown page's
  `horizon.pagerDashShown` long and in `accentLine`, the others in the surface's secondary ink, `horizon.pagerThickness` thick
  (the Dock's line under an open app), `horizon.pagerGap` apart; told by the length, never by colour alone. Horizontal under the
  Store's carousels, vertical along the Apps panel's edge (a page is a screenful of rows, as PageUp and PageDown step). Never dots.

### 12.23 A picture and what is done with it
Capture's editor and the Viewer share one crop (R-4.1.3; audit of 2026-12-26, A11-48): what stays is clear under a frame in the
accent (`screenshot.cropBorderWidth`), the rest is dimmed by `screenshot.cropScrimOpacity`, eight square handles
(`screenshot.handleSize`, their hit target `density.minHit`), and the size in pixels in a small label at the frame, above it or inside when there
is no room. Its two answers are buttons at the foot of the picture. The arrows do all of it.

A picture shown other than as it is says so in one line under it, on a quiet strip (the Viewer's `contentNote`): turned on the screen only, read smaller, damaged, a text's beginning. A thing just done (Copied, saved as "name") is one line in a capsule of the panel class over the foot of the picture, which goes by
itself (`SaidCapsule`; the Store says so that an app is installed, uninstalled or updated, above its notices: Q-146). Neither is an alert: nothing waits for an answer.

A recording's card (Capture) has the recording's first picture with a play mark on it, and under it "Recording · 0:07 · Videos": what it is, how
long, where it went. The countdown before a capture names the keys that cancel it under its number. In a list that sums what it
leaves out (Activity's Apps), the sum is the last line, apart from the sort, in the secondary colour, without an icon.

### 12.24 Layouts and zones (R-6.14.2 to R-6.14.4, ADR-0079; lot 8)
The forms of the custom layouts. Their tokens name this section as their source.

- **A zone on the desktop** (Shift held during a move, the editor): a plate of Highland Mist (panel class) with a window's corner
  (section 6), as far from its neighbours as tiled windows are (the margins setting), so what one sees is the window's future
  place. The zone that will take the window wears the drop ring (12.19), and its number goes from the secondary ink to the text
  colour: a ring, never colour alone.
- **The Layout Strip**: one plate of Mist (panel class, radius 18) hanging `spacing.sm` under the menu bar, centred, holding the
  miniatures of the layout menu (`TileGlyph`) larger, one row, the person's layouts first. It comes down on the enter curve and leaves
  on the exit curve; under Reduce Motion it fades in at most `motion.reducedMax`. It never touches or covers the menu bar.
- **The Layout Editor**: the wallpaper stays visible, the windows leave. The zones are plates as above; a **divider** is a short
  round-ended handle in the middle of the gap between two zones, longer under the pointer, with the focus ring at the keyboard
  and both sizes beside it while it moves. It is not the horizon line, which says a progress or a wait (12.22). The actions sit
  in one Mist panel at the bottom: the name (a field), Split, Merge, Undo, Cancel, Save. No heading role: it is a tool.
  The zone or divider that the actions act on wears the drop ring's colour and weight; the panel steps to the top of the work area
  when what is chosen from the keyboard would lie under it, and moves where the pointer drags it. Mist never lies on Mist in one
  surface: the panel, the New menu and the question stand on an opaque ground of the class's own colour, so no zone's text shows
  through.
- **Material opaque, Reduce Transparency, Increase Contrast**: opaque plates with the class's outline.
- **The test** (R-0.4): the habit is to drop a window in a place; the form is plates of Mist with Grassfield's rings, never a sheet of grey
  tiles pinned to the screen's top edge.
- **The bridge and the tab of joined windows** (tiling.md TL43, TL44; Q-190; ADR-0126). The bridge is the panel class's Mist between two
  sides that come together, waisted like the drop, `tiling.joinMist` strong; it touches both windows and covers neither, and its own curve ends it however close they are. It says "let go and they hold":
  the two outlines move together at the release, so nothing rests on the colour. The tab is one plate of Mist (menu class, `radius.menu`)
  as high as a compact tool button and its margins, `spacing.xs` above the group and centred on it, with a grip of six dots
  (`tiling.gripDot`), one word, a layout miniature (`TileGlyph`) and the minimize sign. It is a tool that stays out of the way: one tab at
  a time, for the group in use, with no title and no colour of its own. It comes and goes by a fade.

### 12.25 Window tools (R-6.14.9, ADR-0079; lot 10)
- **A kept window** wears nothing: Keep on Top is a checked row of the window's menus (`docs/specs/window-tools.md` § 1). No mark on the window,
  and no line along its top (Q-44).
- **A live miniature** is a floating card of the panel class (4.3): the window's own picture, opaque, with the panel's corner, its matt edge
  and its shadow, as the capture thumbnail's. No frame, no title and no controls at rest: under the pointer, Close at its top left and
  Smaller and Larger at its top right, in two capsules of Mist. It fades in and out on `motion.fast`.
- **The part picker** is the capture frame's: the veil round the part, its white edge, one line of advice on Mist (menu class) at the
  window's lower edge, over the frame's top when the frame reaches it.
- **Mise en place** is two sheets of the shell (12.10): the sets, a name over its apps, and the windows to keep, a box for each with its
  desktop at the right. In the Overview, a round button beside *Add Desktop*, with the symbol `arrange`.
- **The test** (R-0.4): the habit is a small picture that stays in view; the form is a card without a bar, a play button or a tail to
  grab.

### 12.26 The frozen screen, the pointer's marks and the drawing (R-6.14.7, R-6.14.10, ADR-0079; lots 9 and 11)
Behaviour: `docs/specs/capture-suite.md` 3.1, 3.4 and 3.5.
- **The loupe** (`capture.loupe*`): a square of device pixels eight times their size, 136 wide, on a plate of the panel class with
  the floating corner (6.1). A grid of middle grey between the pixels, the pixel looked at framed in the middle, one line of
  digits under it. Opaque: what it magnifies is a picture in the same window, which no blur reaches.
- **The Ruler** (`capture.ruler*`): near-white lines with a dark rim on both sides, a bar across each end. Seen on any picture, and
  never by its colour alone.
- **The bar of a tool** (Pick Colour, Ruler, Draw on Screen): the capture toolbar's plate at the capture toolbar's place, Close first,
  then the tools, then what belongs to the tool in hand. A colour is a disc; the one in hand has a ring round it.
- **A mark of the pointer** is a ring of the accent between two hairlines of the accent's own text colour. **A click opens** it
  from the pointer (`presentation.clickSize` 48); **finding closes** it on the pointer (`presentation.findFrom` 420 to
  `findSize` 64, heavier). It never covers the pointer. Reduce Motion: a still ring at its size, then the short fade.
- **The test** (R-0.4): the habit is a shake that finds the pointer and a mark at each click; the form is a ring that closes on
  the pointer, which keeps its size, and not a pointer that grows.

### 12.27 Shortcuts (R-6.14.11, R-6.14.12, ADR-0079, ADR-0097; lot 12)
Behaviour: `docs/specs/shortcuts.md` and `docs/specs/settings.md` "Modifier keys and accents".
- **Keys are words**: "Super+Ctrl+Left", in the person's language, or the symbols of an Apple keyboard where Shortcuts in menus says so.
- **The box that records the keys** (Settings, Change…) is a field (12.8) with its focus ring; it shows the keys held, then the ones pressed. The keys to
  hold can be ticked above it instead. The line under it says what the choice means and names who has the keys; its place is kept, so the
  buttons do not move.
- **Keyboard Shortcuts** is a sheet of the shell (12.10): a search field, then the list in its well, as every list of a sheet (a row cut in
  mid-air above the sheet's line looked broken: VQ-078), `panel.shortcutsWidth` wide. When the app in front shares
  its shortcuts they have a second list at the left, under the menus' own names, and the sheet is `panel.shortcutsWideWidth` wide. One
  button, Done.
- **The test** (R-0.4): the habit is one key that shows the shortcuts; the form is a sheet with a field that filters it, not a plate that
  lasts as long as a key is held.

### 12.28 Terminal
Grassfield Terminal (owner decision Q-60, ADR-0102; `docs/specs/terminal.md`) is built from the pieces above: capsule, unified
toolbar, `SearchField`, alerts, the drop ring, the horizon line. What is its own:

- **Ground**: every window's (`windowBackground`), opaque. Text is never set on the Mist or on the wallpaper, so there is no
  background opacity setting (R-5.2.1).
- **The sixteen colours** (`terminal.lightAnsi`, `terminal.darkAnsi`): the palette of section 2 in the places programs give their
  names to (in the light appearance red is Terre, green the accent, blue Lac). Each passes D1a; each reads at 4.5:1 on its ground,
  except the ones programs use as a fill (the dark set's black, the light set's two whites). Two of them on one another are
  brought to 4.5:1 as they are drawn (`terminal.namedContrast`).
- **The strip**: Files' tabs (`terminal.tab*`, by reference), where a command's progress is the horizon line at the foot of its
  tab with its percentage, and a bell a counter.
- **Panes**: a hairline between them. The one with the keyboard has the ground and a full cursor; the others are shaded with
  `fill` at `terminal.veilOpacity` and have a hollow cursor. Their text is not faded: it keeps its contrast.
- **The command palette and the pickers**: a panel on an opaque ground (letters behind letters never show), a `SearchField`, rows
  of the one row rule with their keys at the end.
- **Symbols**: `split-right`, `split-down`. **Motion**: none of its own; the grid, the cursor and the scrolling never animate.

### 12.29 The Store’s category cards
What Discover is entered by (Q-143, ADR-0107; `apps/store/qml/CategoryMosaic.qml`, `CategoryCard.qml`, `Ground.qml`).

- **Ground**: the category's colour (2.5), the card corner (`radius.group`), and two hills in white: the far one at `opacity.o05`, the near
  one at `opacity.o10` over it. Text may lie on the far hill, never on the near one (A2). No gradient, no shadow, no blur. Increase
  Contrast draws no hill and the control outline.
- **Card**: 124 tall; the name (Title 15/600), the number of apps (Callout) at the top left; up to three app icons on plates of 44 at the bottom
  right. A plate is `color.brand.surface` with the icon tile's corner in both appearances; the icon takes 0.74 of it, so an icon of any shape keeps
  its margin. Never an icon alone on the colour.
- **Large card**: two columns by two rows: the name at 26 (a card title is not a page title, R-5.3.2), its sentence, the
  count; plates of 72, 72 and 116.
- **Grid**: 16 between cards, two to four columns; the large card first, the others in the catalogue's order.
- **Banner** of a category's page: 148 tall, the page title, white, and the sentence; three plates of 72. The words come first: the
  plates that do not fit beside them, whole, are left out.
- **States**: the pointer's card takes a veil of the brand ink (`opacity.o20`), at once, and loses it in `motion.fast` (Q-46): it darkens, so
  the text gains contrast. The keyboard's ring stands outside. The arrows go from card to card, Return or Space opens. Nothing moves, grows or lifts.
- **An app's page** has the ground as a band behind its header, 0.14 on the paper (0.25 in the dark appearance), from the top of the window: the text
  colours stay the window's.
- **The cards of facts** and the Updates page's card are quiet groups (`groupFill`); Increase Contrast outlines them, as a group of Settings.

### 12.30 José
The system's AI has a name and a face (owner decisions Q-179, Q-181, Q-192 and Q-195; ADR-0123, ADR-0128; `docs/specs/jose.md`): a woman with a headscarf, pink unless the person chose another colour, its knot on the side, and gold hoops. One person, two drawings.

- **The portrait** (`JosePortrait`, `branding/jose/build.py`): from the front, on one of two grounds that its size chooses. **On ndop**, the indigo cloth of the Grassfields, on the app icons' tile and the same in light and dark: among controls,
  `jose.portraitSize` 44 at the head of her panel, never under `jose.portraitMinSize` 32. **With nothing behind her**, from `jose.portraitLargeSize` 104 on: beside the heading of her pane in Settings and at the head of her page in Help. Always whole: never
  cropped to the face, tinted, dimmed, drawn on another ground or used as a button.
- **She moves when something happens**, and at no other time (`JoseGestures.js`; the head and what hangs from it in `motion.panel`, the rest in `motion.normal`):

  | When | What she does | For how long |
  |---|---|---|
  | She comes into view | Once the panel is there, she looks up and smiles | `jose.gestureMs` |
  | The microphone is open | Her head leans by `jose.listenAngle` 4°, her eyebrows rise | as long as it is |
  | An answer is awaited | She looks to one side, then to the other, then rests | `jose.lookMs` each, `jose.lookRestMs` between two |
  | A whole answer is there | A nod and a smile | `jose.gestureMs` |
  | A file is brought over her panel | Her eyes follow it, her head leans after them, by quarters of a turn | as long as it is there |
  | At rest, a failure, a refusal, a stop | Nothing | |

  The hoops and the ends of the scarf follow with a swing. Under Reduce Motion she is still, without a fade: the word and the horizon line say it already. Nothing runs between two poses.
- **Her headscarf** has six colours (`jose.scarfPink`, `scarfCoral`, `scarfGold`, `scarfGreen`, `scarfBlue`, `scarfViolet`; D1a): only the cloth changes, with its two shades for the folds. They are a picture's colours: no control, no line and no state takes
  one. Chosen in a row of swatches (`Swatch`), beside the portrait that wears it.
- **When she shows a setting**, a horizon line runs along the foot of its row in Settings, and a plate of `radius.menu` under its end holds her portrait at `jose.portraitMinSize` and two to four words ("Here. Drag it."). It is opaque, takes no click, and goes
  once the setting is used.
- **The symbol** (`jose`, Grassfield Glyphs): her silhouette, in the colour of the text around it. It stands for José wherever a symbol does: the menu bar, Search, Help, the sidebar of Settings, the rows that ask her something. It is the one solid among the
  line symbols (ADR-0122); at 16 px it has a drawing of its own.
- **A face, not a character.** She never speaks in the first person and has no mood. Her state is the horizon line and a word; her gesture only goes with them. No orb, no gradient, no sparkle, no picture beside each answer.
- **Her panel** is the one Popover form (12.10), `jose.panelWidth` 448 wide, at most `jose.panelMaxHeight` 600 tall. It hangs under her symbol and grows downwards. Two states and one foot (Q-194, ADR-0127):
  - **At rest, a welcome** `jose.welcomeHeight` 308 tall: a greeting in the page role, what comes next in one line under it, three things to ask at most in rows of `jose.ideaHeight` 44, and the portrait without a ground, `jose.portraitWelcomeSize` 246, standing on
    the line of the field at the end side. The rows never go under her face.
  - **In a conversation, a head** of `jose.headHeight` 58: the portrait on ndop, "José", and under it a word when something goes on (Listening, Looking). At its end New Conversation and Fold. The newest question is at the top of what shows, in a bubble of the quiet
    fill at the end side, `jose.bubbleShare` 0.78 of the width at most; her answer has no bubble.
  - **The foot**: the buttons of the last answer, one of them prominent at most; "Over the internet" with its globe where a question leaves the computer, and nothing otherwise; the horizon line across the whole width; the field, bare, `jose.fieldHeight` 54, with Give (+) before
    it and one disc of `jose.sendSize` 32 after it: the microphone, an arrow once something is typed, a square to stop. The foot never scrolls away.
  - No model, company or program of AI is named in it, nor any setting: one button opens Settings when something is to be put right there (Q-193).
- **The line is her state.** The horizon line over the field sweeps while she looks for an answer, turns to dots while something comes from the internet, and becomes hills while the microphone is open (`jose.hillsHeight` 96, round in `jose.hillsMs`): three hills in the scenes' colours, which
  follow no voice, since Grassfield does not hear it. Under Reduce Motion each stands still. A word always says the same.
- **One form of answer**, wherever she gives one: a heading of a few words in `jose.leadSize` 20; the text in `jose.textSize` 14 on `jose.textLineHeight` 21, all of them following Text Size; at most one card. A card is a group of `radius.group` on the quiet fill: rows of `jose.rowHeight` 54 with a tile of `jose.tileSize` 34; a
  timer and the weather with their number in the clock role, the one place of the panel for it; the appearance as the system's own control; the day; a message, in a field of `jose.letterMaxHeight` 168 at most, with its own two buttons on the card, since what leaves for somebody else is pressed where it is read.
- **Amounts in an answer** stand on the same quiet fill: the name, and its amount at the end in figures that line up. To compare them, a horizon line under each, as long as its share; the one that the heading speaks of takes the title weight and the accent, and the others the second ink at `jose.otherLineOpacity` 0.75.
  A bill has hairlines, its total in the title weight and a word that says whether it is right. **Minutes to wait** stand side by side in the clock role, a hairline between two, each over what it is for: a press starts its timer. **A passage** that opens its document has a chevron and the hover fill.
- **In Search** the same answer stands in the view beside the results, under her portrait on ndop and her name, with the horizon line between the two while it is awaited.
- **The day is a landscape** (`jose.sceneHeight` 170, from `jose.sceneFrom` 8 to `jose.sceneTo` 20 h, more when an event is outside): the sky and the hills of the scenes (14), one hill for each event, as wide and as high as it is long, the sun where the hour is. The pointer and the arrows move
  the sun, and the hour it shows is said with what is there. The same events stand in rows under it, so the picture is never the only way to read them.
- **Beside a selected text** (`JoseCapsule`; ADR-0127 D-7): the Popover form again, one line of `jose.besideButtonHeight` 36: her portrait on ndop at `jose.tileSize` 34, then two to four words in the text's own size, without a symbol. The one that was pressed keeps the hover fill and
  takes the title weight. The answer comes under it, `jose.besideWidth` 390 wide and at most `jose.besideHeight` 260 tall, and the capsule stays where it was: it grows away from the text. The horizon line between the two sweeps while she thinks. In a corrected text each new word stands on
  the horizon line, in the title weight; put back, it stands on a hairline in the second ink. Inside an application the capsule is over the window's paper, like the other popovers there.
- **Beside the Dock** (ADR-0127 D-9): her bust without a ground, `jose.riseHeight` 190 tall, comes from behind a horizon line that lies on the top of the Dock, on `motion.panel`; the hills of the field rise under her while the microphone is open. At her start side a
  bubble in the Popover form, `jose.riseWidth` 390 wide, its foot `jose.riseLift` 76 over the line, grows from her mouth: the words as they are written, then the one form of answer. Under Reduce Motion both fade.
- **Her note** is a notification like any other, with her portrait on ndop in the place of the app's icon and one button at most.
- **A file brought to her** puts the drop ring (12.19) round her panel, or round her symbol, under which the horizon line fills until the panel opens.
- **Under her panel**, notification banners stand `jose.bannerGap` 6 away.

## 13. Words

Interface words are part of the design (cahier R-4.8.5). FR / EN:

| Apple's word | Grassfield FR | Grassfield EN |
|---|---|---|
| Quick Look | Regard | Glance |
| Get Info | Afficher la fiche | Show Card |
| Force Quit (menu / button) | Arrêter une app… / Arrêter | Stop an App… / Stop |
| About This Mac | À propos de Grassfield | About Grassfield |
| Notification Centre | Le Fil | The Feed |
| Do Not Disturb, Focus (one mode, Q-42) | Calme | Calm |
| Keychain | Coffre | Vault |
| Activity Monitor | Activité | Activity |
| Preview | Visionneuse | Viewer |
| Recent Items | Récents | Recents |
| Move to Trash | Mettre à la corbeille | Move to Trash |
| Clean Up (desktop) | Aligner | Align |
| Alias | Lien | Link |
| Badge | Compteur | Counter |
| Mirror Displays | Écrans en miroir | Mirror Displays |
| Software Update | Mises à jour | Updates |
| Stage Manager | Plateaux | Plateaus |
| Mission Control | Vue d'ensemble | Overview |
| Spaces | Bureaux nommés | Named desktops |
| Spotlight | Recherche | Search |
| Traffic lights | Capsule | Capsule |
| Liquid Glass | Brume | Mist |
| Screenshot (the app) | Capture | Capture |
| Focus (the Screenshot tool that dims all but a box) | Halo | Halo |
| Emoji & Symbols | Émojis et caractères… | Emoji & Characters… |
| Time Machine | Sauvegardes ; Versions précédentes… | Backups; Previous Versions… |

**One thing, one word** (audit of 2026-12-26, A7-31). What a person meets in two places has one name in each language; the words of the last
column are not shown any more. `tests/ci/ui_names.py` (`HOUSE`) refuses those that can be told by a program.

| Thing | French | English | Not |
|---|---|---|---|
| The system's AI (Q-179), "she" (Q-195) | José ; Demander à José, Dire à José ; « elle » | José; Ask José, Tell José; "she" | l'assistant, l'IA ; never the name of the model or of the service that answers, which is said beside it |
| A program | app | app | application (but the folder « Applications » of the disk keeps its name) |
| Sleep | mettre en veille, la veille, la mise en veille | sleep | suspendre l’activité, suspension |
| Open and close a session | ouvrir / fermer la session, l’ouverture de session | log in, log out | se connecter, déconnexion |
| The login screen and the moment | écran de connexion ; à la prochaine connexion | login screen, next login | |
| « Connexion » alone | the network, a server | connection | a session |
| A network that wants a name or a code | s’identifier, « Identifiez-vous » | sign in | connexion à faire |
| Bluetooth | jumeler | pair | associer |
| The way a keyboard writes | méthode de saisie | input source | source de saisie |
| Undo taken back | Rétablir | Redo | Refaire |
| The button that ends a sheet whose changes are already made | Terminé | Done | « OK » for “Done” (« OK » is “OK”: something was only read) |
| Turn a picture | Pivoter à gauche, pivoter | Rotate Left | Faire pivoter |
| What someone or an app may do | autorisation | permission | privilège, permission (in French) |
| End an app that no longer answers | Arrêter | Stop | Fin de tâche, End Task |
| The same picture on two displays | en miroir | mirrored | recopie |
| The Feed, in a sentence | le Fil | the Feed | « Le Fil » after a word |
| Settings, in a sentence | dans Réglages ; « Réglages › Général » | in Settings; Settings › General | dans les Réglages ; “>” |
| A page of Settings, in a menu | Réglages du son… | Sound Settings… | Réglages Son… |
| Search, in a sentence | la Recherche | Search | Recherche (alone) |
| The Store | le Store | the Store | la Boutique |
| Light of the keys | luminosité du clavier | keyboard brightness | rétroéclairage |
| The chip that calculates | processeur | CPU | CPU (in French) |
| Where sound goes | périphérique | device | appareil (that one is Bluetooth's and USB's) |
| Make a package or the extension | construire | build | compiler |
| Two files of one name | Garder les deux | Keep Both | conserver les deux |
| Windows side by side | Disposer | Arrange | Organiser |
| A search kept in Files | recherche enregistrée | saved search | dossier intelligent, Smart Folder |
| Films and clips | Vidéos | Videos | Movies |
| Films the screen | Filmer | Record | Enregistrer (it is “Save”) |
| A change that failed | La modification n’a pas pu être enregistrée. | The change could not be saved. | Le changement n’a pas pu… |
| Keys | Super first: Super+Ctrl+T ; Ctrl, Entrée, Échap | Super+Ctrl+T; Ctrl, Return, Esc | Contrôle, Retour ; Ctrl+Super+… |
| Hyprland | d’Hyprland | of Hyprland | de Hyprland |
| The net | Internet | the internet | internet (in French) |
| Units | ko, Mo, Go (1000) | kB, MB, GB | KB |

English is spelt as in Britain: colour, centre, grey, favourites, catalogue, licence, behaviour, cancelled, recognise. "Title bar" and "start-up"
are written so. A name of a button in a sentence stands between « » (“ ” in English): « Choisissez « Annuler » ». Sentences are those a
person would say: a verb, no noun piled on a noun, nothing a person of twelve would have to look up.

**Proposed with ADR-0079, taken as retained when the owner launched the work (2026-12-25; ADR-0079, Open questions):** Éditeur de dispositions / Layout Editor;
Bandeau de dispositions / Layout Strip; Garder au premier plan / Keep on Top; Miniature vivante / Live Miniature; Mise en place /
Mise en Place; Rester éveillé / Stay Awake; Pipette / Pick Colour; Règle / Ruler; Coller comme / Paste As; Utilisé par… / Used By…;
Retrouver le pointeur / Find Pointer; Annoter l'écran / Draw on Screen; Raccourcis clavier / Keyboard Shortcuts (« aide-mémoire des raccourcis » in the rule R-6.14.11; the sheet has one name).


**States and casing.** States are in sentence case. A noun phrase, or a state line among controls (a list or menu row, a
tile), takes no full stop ("No results", "Wi-Fi is off"). Prose (a view's message, a note, a notice, a detail line, a
footnote) is full sentences that each end with a full stop ("This folder is empty.", "This computer is offline."). Use …
for work under way, and the typographic ’ “ ” in both languages, in the QML, the C++, the polkit messages and the catalogue
(`tests/ci/typographic_apostrophes.py`). Offline always reads "This computer
is offline". A visible string never names a daemon, a protocol or a command.

**Other makers' products** (cahier R-4.8.6, Q-136). A device or a service that is not ours keeps its real name, written as its
maker writes it, in a sentence about it: "Add an iPhone", "Reply in WhatsApp Web". It never names a feature, an app or a
setting of Grassfield, has no logo (the glyph is ours: `phone`, `message`), and is the same in every language.

English is the source language of the strings (`qsTr`), French the first translation. Generic words (File, Edit, View,
Window, Help, Favourites, Tags) stay.

---

## 14. Verification

What the lots built, below, is told as it was then: it names Fraunces, Inter and stroked symbols, which Grassfield Sans and Grassfield Glyphs replaced
on 2026-12-30 (ADR-0121, ADR-0122). Sections 1 to 13 and 16 are what holds.

| Check | Command | State on `design-tokens.json` + main `ffab149` |
|---|---|---|
| D1a, every chromatic token | `scripts/dev/d1a-scan` (lot 1; the logic of section 2.4) | 181 tokens, 0 under ΔE 9 |
| D1a, identity ≥ 20 | idem | 21.1 to 22.8 |
| Token sources | `python3 -I tests/ci/token_sources.py` | PASS (with `docs/cahier-des-charges.md`, this file and ADR-0068 in the tree) |
| A2 roles | `python3 -m unittest tests/visual/test_contrast_tokens.py` | 54 of 57 pass; the 3 others pin old values (below) |
| Generated files | `python3 ui/tools/gen-tokens.py --check` | up to date after generation |

Tests to update with their lot:
- `test_accent_glass_colours_are_pinned` and `tests/unit/tst_accent.qml`: new derived pins (lot 1).
- `test_glass_worst_case_matches_the_qml_test` and `tests/unit/tst_glasstint.qml`: the shared worst case moves from 0.79 to
  0.81 (lot 1).
- `test_vivid_lights_keep_their_glyph_legible` and `tests/ci/gtk_themes.py`'s "glyph holds 3:1 on each light": replaced by
  the capsule's test, white glyph on Terre 6.1:1 (lot 2).
- `test_no_token_copies_a_macos_system_colour`: extended to every colour token and to the HIG list, identity ≥ 20 (lot 1).

Found when lot 1 merged the tokens (2026-12-02), updated in lot 1 with them:
- Value pins of the vegetal grounds: `tests/unit/tst_visualaudit.qml` (window paper, chips, dark window text),
  `tests/unit/tst_previewviewer.qml` (the sidebar panel under the window), `compositor/tests/TitlebarLayoutTest.cpp` (the
  plugin titlebar on the window paper), `tests/integration/portal_settings.sh` (the published dark accent),
  `tests/unit/portal-settings/tst_portalvalues.cpp` (the published green of each appearance and the dark blue moved by D1a).
- `tests/ci/gtk_themes.py`: the pinned thin-mark contrast of the light yellow and green accents (1.91 / 2.02, 2.33 / 2.46). Retired
  on 2026-12-29 (GF-RQ-103): the GTK and libadwaita thin marks take `accentLine`, 3:1 or more for every accent.
- Two icon-mode tokens re-derived by their own rule for the new Mist tints (A2, `tests/unit/tst_iconmodes.qml`):
  `iconMode.tintedRampLowDark` 0.62 → 0.63 (the blue tint at 2.99:1 over the dark Mist) and `iconMode.tileDarkenPivot`
  0.62 → 0.59 (between the darkest solid light materials, now 0.548 to 0.595).

- Gate D1a over every colour token (`scripts/dev/d1a-scan`): 282 chromatic colours once the items of list tokens and the
  `#AARRGGBB` values are counted, where the scan of 2026-12-01 counted the 181 `#RRGGBB` leaves. Six list items sat under
  dE 9 and were moved by the nudge method of section 2.4: the Tinted icon, folder and plain-wallpaper swatches
  `iconMode.tintColors` blue `#3E7BFA` → `#5077EC`, red `#E5484D` → `#DE484F`, orange `#F5883B` → `#F3873B`, yellow
  `#E6B422` → `#E1B21E`, and two artwork sky stops (`artwork.grassfieldDawnDarkSky` `#886646` → `#7E6641`,
  `artwork.grassfieldEveningLightSky` `#B8806A` → `#BD816E`). With the blue moved, `iconMode.tintedRampLowDark` takes 0.65
  (not 0.63) to keep it 3:1 out of the dark Mist. A swatch someone picked before reads as its new swatch where the setting
  only takes the palette (`icons.tint`, `icons.folderColor`: `iconMode.retiredTintColors` lists the former values index for
  index, `IconModes.currentSwatch` maps them, nothing is written back), and a folder's own colour picked among the colour tags
  reads as its new tag (`files.retiredTagColors`); the plain wallpaper and the pointer colours take any
  colour, so a former swatch there stays a colour of the user's own.
- Token provenance (`tests/visual/test_token_provenance.py`): 1219 tokens still cite macOS after lot 1 (1261 before), none of
  them a token of the direction; the count only goes down.

Review of lot 1 (2026-12-02), fixed in lot 1:
- Gate D1a judges as identity colours (ΔE ≥ 20) the default accents' horizon line and their dark selection fill too
  (`color.dark.accentLine`, `color.selectionDark.multicolor`): the fill moved `#2E8049` → `#2F804B` (19.4 → 20.5, a step of
  1.2, same luminance and hue, white text 4.87:1). `folderIcon.themePlate` stays Breeze's `#3daee9`: it models a third-party
  icon theme, so D1a does not judge it; `scripts/dev/d1a-scan` lists such tokens in `EXEMPT`, each with its reason, and
  `tests/visual/test_contrast_tokens.py` pins that list.
- Every text size follows Text Size, the new heading, headline, callout and clock sizes included; density never does.
- `window.shadow*OpacityDark` and `window.edge*Opacity*` carry the dark opacities and the 1 px edge of section 7.
- `ui/tools/gen-tokens.py` refuses a `density` or `textScale` mark it would drop (a colour role, a group the plugin reads as
  constants); `scripts/dev/apply-design-tokens.py` writes a value that only changes type (1 → 1.0).

Lot 2 (2026-12-02):
- The capsule replaces the lights in the apps (`WindowControls`, `CapsuleButton`), the plugin's titlebar (`core/TitlebarLayout`
  capsuleLook) and the GTK themes (`capsule_css`); `window.closeColor` (Terre), `window.minimizeColor` and `window.zoomColor`
  (the default accent) are merged from `design-tokens.json`, judged as identity colours (D1a 22.3 and 22.8). New tokens:
  `window.capsuleInsetUnified` (13: as far from the side as from the top of the 52 px row), `window.capsuleInsetTitlebar` (4:
  concentric with the 17 px corner), `window.capsuleCloseGlyph` (white). The side is a setting, `windows.controlsSide`.
- The horizon line of the key window: `colors.accentLine` (the accent's ink for the other accents, 3:1 or more on the window
  paper in every accent and appearance, `tst_windowcontrols`), drawn by `UnifiedToolbar` and the plugin's titlebar; retired
  on 2026-12-12 (Q-44, section 12.2), `accentLine` stays for the rings.
- The fold replaces the Genie (`windows.dockEffect` `fold`, the default until the drop of 2026-12-31, ADR-0126; `motion.fold*`, `motion.restoreDuration`,
  `motion.curveEnter` and `motion.curveExit` exported to the plugin: the minimize runs the exit curve, the restore the enter
  curve). `compositor/tests/GenieTest.cpp`, `tests/compositor/genie.sh` and `genie_shape.py` went with it;
  `compositor/tests/FoldTest.cpp` pins the fold, and gate C2's fallback check moved to `tests/compositor/minimize_fallback.sh`.
- Updated with them: `tests/unit/tst_windowcontrols.qml`, `tst_pixelgrid.qml`, `tst_iconmodes.qml` (the red swatch of before),
  `tst_foldercolors.qml`, `tst_minimized.qml`, `tst_appmenumodel.qml`, `compositor/tests/TitlebarLayoutTest.cpp`,
  `ClientChromeTest.cpp`, `TilingTest.cpp` (the long press), `tests/ci/gtk_themes.py`, the contrast suite
  (`test_the_capsules_symbols_hold` replaces the lights' glyph test). `tests/compositor/titlebar_geometry.sh`,
  `zoom_fill_apps.sh` and `tiling.sh` read the capsule's geometry. `tests/compositor/chrome.sh` and
  `gtk_lights.sh` measure the capsule's pixels in a nested session since 26 December 2026 (its box, its tones at rest, under the
  pointer and in a window that is not active, its symbols, the right side; GTK 3 and GTK 4): from lot 2 until then they said
  SKIP and verified nothing.

Lot 3 (2026-12-02):
- The Dock's two forms (`dock.form`: `horizon`, the default, or `shelf`; Settings › Desktop and Dock › Dock form), its line
  indicators, the hover veil and the shelf's lift, attention as three pulses of the veil, the folders in a Mist panel
  (`shell/dock/Indicators.js`, `Dock.qml`, `StackPopup.qml`; `Material.surfaceVisible` lets the horizon line lay its tiles out
  in a shelf it does not draw). New token: `dock.launchingPulseLow` (0.15, the low point of the launching line's pulse). The
  lines' ink is the ground colour (Surface claire or Forêt) that stands out most from the surface under the icons, by contrast
  ratio: whole, an indicator holds 3:1 over any uniform surface (`tst_dockindicators`).
- Retired tokens: `dock.poof*` (6), `dock.bounceHeightScale`, `dock.bounceDuration`, `dock.attentionHeightScale`,
  `dock.dotHalo`, `dock.dotHaloOpacity`, `dock.highlightOpacity`, `dock.magnificationLift`, `dock.stackFan*` (3),
  `dock.stackPile*` (5), `color.dark.indicator` and `color.light.indicator` (the running dot's), and
  `settings.dockMagnificationX`, `dockMagnificationSmallAt`, `dockMagnificationSmall`. `dock.magnification` and
  `dock.magnificationEnabled` are retired settings (schema `x-grassfield.retired`: a file written before still loads).
  `dock.magnificationMax`, `dock.magnificationRadius`, `Tau`, `MaxDt`, `dock.iconOversample` and `dock.fitSlack` went with
  `Magnify.js` (2026-12-10: its plain layout helpers `centersFor` and `totalWidth` moved to `Geometry.js`; see §14);
  `dock.tintAlpha*` stay the icon tone's model of a near-clear surface until lot 4 retires the glass.
- Tests that pinned what went, updated in this lot: `tst_dockattention` (`test_pulsesAreBounded` replaces the hops' test),
  `tst_dockdesktopfinish` (no `poofAnim`), `tst_dockgeometry` (the line replaces `Geometry.dotOrigin`), `tst_dockmodel`
  (`launchingKeys`), `tst_bartone` (the dot's contrast and pure tones go with it; the indicators' gate is in
  `tst_dockindicators`), `tst_dockstacks` (`test_automaticViewIsFanThenGrid`, `test_fanLayout`, `test_pileHasTheNewestOnTop`,
  `test_aNewerItemMakesANewTopSheet`, `test_pileEdgeCases` went with `Stacks.fanItems`, `fanLayout`, `pileSheets`,
  `StackPile.qml` and `StackWatch.qml`; `test_automaticIsTheGrid`, `test_aStoredFanReadsAsAutomatic`,
  `test_aStoredDisplayIsIgnored`, `test_theFanAndThePileAreGone` and `test_theStackOpensInAMistPanel` replace them),
  `tst_motionroles` ("the stack fan arrives"), `tst_radiusroles`, `tst_overlayblur`, `tests/shell/reduce_motion_wiring.sh`
  ("Stack panel"), the settings suites (`tst_settingsdesktop`, `tst_settingsstore`, `tst_displayscope`,
  `tst_settingscontract`, settings vectors, apply and round trip). `tests/shell/dock_transform.sh` (the magnification by
  transforms) became `tests/shell/dock_forms.sh`, the real Dock offscreen in both forms; `stack_watch.sh` and
  `stack_watch_cost.sh` now measure `StackHelper` alone. The nested and visual scripts (`dock-launch`, `dock-attention`,
  `dock-feel`, `dock-hit`, `presented-frames`, `scripts/gates/frame-pacing.sh`) read the launching line, the veil and the
  hover sweep: **not verified** (no nested session in the integrator's container).
- Not in this lot: R-4.2.5 (the Dock's windows by desktop) came with the named desktops of lot 5 (below); the early D1b needs a
  panel of people and the captures of a live session (`docs/testing/d1-protocol.md`).

Lot 4 (2026-12-02):
- Highland Mist on every surface but the security process's (R12, lot 6). Classes by section 4.3: **menu** (PopupMenu and
  the menu bar's menus, the layout menu, tooltips and the small labels under the pointer), **notification** (banners, Le
  Fil), **panel** (Quick Settings, the OSD, the switcher, Plateaus badges, widgets and their gallery, the capture toolbar
  and cards, dialogs and sheets, popovers), **overlay** (the Overview's Desktops band, the Apps panel, Search), **bar** (the
  menu bar's band, which keeps adapting its tone to the strip under it: `Appearance.mistBand`), **sidebar**
  (`SidebarPanel`, now edge to edge with a matt edge on the content side; app windows are opaque, so it is Mist without
  blur). `mistAlpha` = class density × level × slider, never below the legibility floor of a class with text
  (`GlassTint.legibleFloor`, `mist.contrastMargin`), then Increase Contrast. Shadows by `Material.elevation` (section 7:
  `shadow.menu*`, `shadow.alert*`, `shadow.notification*`). Menus: the highlight radius 7 in `accent` with `accentText`.
- Retired: the glass classes and `glass.*` except what the security process reads (`glass.menu`, `glass.contrastFrost`,
  `material.highlightOpacity*`: lot 6); `glass.accentInkMix*`, `contrastMargin`, `grid*` and `backdropPad` moved to
  `mist.*`; `window.sidebarPanel*` (radius, rim, shadow). `Material.highlightOpacity`, `borderOpacity`, `borderColor`,
  `baseTintAlpha` and the Appearance glass helpers went (docs/specs/ui-api.md).
- Symbols on the 24-unit grid (section 10): `icon_strokes.py` (replaced by `tests/ci/icon_glyphs.py`, ADR-0122) re-derived (it pinned 2 and 2.4); 172 regular
  symbols 2 → 1.75, 24 bold 2.4 → 2.25, drawings unchanged; `tst_visualaudit`'s twin test with them.
- No Apple font alias in the session's fontconfig (R-4.6.2); `tests/shell/fontconfig_session.sh` rewritten. Window
  shadows on section 7 (range 60, offset 0 24, 0.28 / 0.16): `tst_windowshadow` (new); `window_edge.sh` and
  `edge_measure.py` lose their macOS 27 target.
- Tests that pinned retired values, updated: `tst_glassclasses` and `tst_glasstint` (rewritten for Mist), `tst_mist`,
  `tst_settingsfinish`, `tst_popupmenu`, `tst_previewviewer`, `tst_filessidebar`, `tst_accent`, `tst_wallpapergrab`,
  `tst_barbandwiring`, `tests/shell/menu_grammar_wiring.sh`, the contrast suite (A2 over every Mist class with text at
  both levels; the "glass" backdrop is "mist") and the provenance ratchet (1173); `tst_materialshadow` gains the
  elevations.
- **Open**: the Mist level control (Opaque, Mist, Light Mist) is not in Settings yet (`Appearance.mistLevel` is unbound);
  the blur strengths of section 4.2 (28 px, 18 px) are not pushed to the compositor; section 7's 1 px window edge (12 %,
  10 %) and the dark shadow opacities are not applied (Hyprland 0.56 has one shadow size for every window); Omarchy's
  own fontconfig still maps two Apple names to Liberation Sans (an owner decision); `window.capsuleGlyphStroke` (1.6 on a
  12 px box) and three toolbar strokes are off the symbol scale; Preview and Screenshot keep their own drawings of a few
  symbols. Not verified: anything on a compositor (blur, grain, P3), the nested scenarios.

Lot 5 (2026-12-02):
- Named desktops (cahier § 6.4, ADR-0070): `desktops.names`, a list of {id, name} owned by the shell and cleaned by
  `shell/lib/DesktopNames.js` (one line, at most `overview.desktopNameMax` 40); one label everywhere
  (`services/Desktops.qml`: the name, else "Desktop N"); a name follows its workspace id and goes with the desktop. The
  Overview's row (12.13) on the overlay Mist: rename in place (double click, or Return on the name; Esc cancels; empty gives
  the default back), + grows the new desktop from `overview.newDesktopScale` and opens its field, the current desktop wears
  the horizon line, the selection ring is `accentLine` where it holds 3.5:1 on the Mist. Opening (section 8, R-7.7): the row
  comes down, the windows glide in `motion.overviewStagger` apart over `motion.overviewOpen` on the enter curve, the strip
  rises, all within `overview.openCeiling` 650; Reduce Motion: a fade within `reducedMax`. The menu bar (12.5) names the
  desktop its display shows, with the new `desktop` symbol (`menubar.desktopMaxWidth`). The Window and layout menus name
  desktops. The Dock (12.4, R-4.2.5): `dock.currentDesktopOnly`, and its menu groups an app's windows by desktop.
- Plateaus replace the left strip (cahier § 6.5, R-4.8.2, R-4.8.3; 12.14): `shell/stages` → `shell/plateaus`
  (`Plateaus.qml`, `Tier.qml`, `Tiers.js`). Groups stand on tiers at the left of each output: front tier 192 × 128, the
  lowest; each tier behind raised and 0.84 of the one in front, down to 0.5; each on a plateau (a tread lit by the Mist's
  dew, a panel-class plate with icon and name). No protocol change: the wire keeps its `stages` names (an ADR would rename
  it). SUPER+ALT+P gives the tiers the keyboard. `stages.*` (19) became `plateaus.*` (22).
- The Apps panel (§ 6.9, 12.15): one Mist overlay holding the heading "Apps" (`Heading`, page role) and the shared
  `SearchField` on one row (`Model.headerLayout`), then the chips and the grid; the capsule above the panel is gone; corner
  `radius.panel`; opening: a 16 px rise (`launcher.openRise`) on the enter curve, Reduce Motion a fade of at most 100 ms.
  Search (§ 6.6, 12.8): the field's corner `radius.search` 26, group headers in Inter 13/600 (`search.groupHeaderHeight`),
  the lexicon's words (Best Result, Recents, Quiet, Calm, Updates); ADR-0067's appearance clause amended. Retired:
  `launcher.panelRadius`, `chipsTop`, `selectionWidth`, `openScale`.
- New tests: `tst_desktopnames`, `tst_overviewmotion`, `tests/shell/overview_desktops.sh`, `menubar_desktop.sh`,
  `tst_plateaus`, `tst_appsheader`, `tst_searchlexicon`. Updated with what they pinned: `tst_appmenumodel`,
  `tst_dockindicators`, `tst_dockmodel`, `tst_settingsdesktop`, `tst_settingsstore`, `tst_visualaudit`, `tst_stages` (the wire
  only; its strip-layout tests replaced by `tst_plateaus`), `tst_glassclasses`, `tst_appspanel`, `tst_searchrows`,
  `tst_searchbuiltin`, `tst_searchfilters`, `tests/security/theme_icon_files.sh` (a pinned path), the wiring scripts,
  `contrast-roles.json`, the settings vectors, apply and round trip; the provenance ratchet (1164). `Heading` reads its
  role size for the optical axis (a binding loop on `font.variableAxes` otherwise).
- **Open**: the Settings app still titles its pages "Focus" and "Software Update" (lot 6, with the lexicon); the Apps
  panel's delete mode keeps its rocking icons; empty named desktops are not kept by Hyprland (ADR-0070 follow-up); the
  Plateaus' wire names. Not verified: anything on a compositor (workspace events, the plugin drawing the tiers, the
  staggered open's frames and P3, blur), the nested scenarios, `just shot`.

Lot 6 (2026-12-02):
- The sprout (R-7.2) as Hyprland 0.56 can draw it: `windowsIn` popin from `motion.sproutFrom` (85 %) on the token bezier
  `gfSprout` (`motion.curveSprout`), 350 ms, peaking at 103 %, from the window's centre (its origin and rise need the
  plugin). The Reduce Motion form now shortens the window fade too (it ran 200 ms). The sound palette was already the
  cahier's (meadow, dewdrop, reed, lantern, ember, thistle; five events; gestures silent): `tst_soundpalette` pins it
  (each file at most 1 s and -3 dBFS). What's New (§ 6.11): `shell/whatsnew/` keeps the verified notes of the offered
  release (`whats-new.json`, 0600) until it runs, then shows them once in a Mist panel under a Fraunces heading, with
  Continue; absent or invalid notes never show; no change to the R12 update path.
- Quick Settings and Le Fil (12.11, 12.12): one Mist panel with tiles as its near plane (toggles in rows, a levels tile,
  Now Playing, the battery line, details in place); Le Fil's head plate (Fraunces "The Feed", the Quiet switch, Clear
  All), collapsed groups as "N more", the counter, a worded Clear All; both come in from the right on `motion.panel`,
  Reduce Motion a fade. Renamed (R-4.8.3): `ControlCenter.qml` → `QuickSettings.qml`, `Module.qml` → `Tile.qml`,
  `StagesToggle.qml` → `PlateausToggle.qml`, `NotificationCenter.qml` → `Feed.qml`; the popup kind, IPC targets, layer
  namespace and settings keys keep their names. Tokens: `quicksettings.panelPadding`, `tile*`, `levelRowHeight`,
  `levelGlyph`, `notification.headHeight`, `moreHeight` added; the slider-module, detail, title and stack tokens retired.
- The lock screen (R12, security review pending): Highland Mist of the lock class in the dark tint (ADR-0041 S4 keeps the
  lock dark), two layers (the far one at the class density, the near one under the text at `lock.mistBandAlpha` 0.68:
  text 5.21:1, 4.87 at the grain's peak), the grain from the new `MistGrain`, Opaque under Reduce Transparency, +0.12
  under Increase Contrast, no blur (the compositor draws nothing behind a session lock); the clock is the new `ClockText`,
  Fraunces 96/400 with fixed-width digits (R-5.3.4). The security sheets, notices and the safe mode alert are the panel
  class with the alert elevation: no surface draws the glass any more. New tokens: `lock.mistBandAlpha`,
  `lock.submitFillOpacity`, `lock.fieldRadius`.
- New tests: `tst_sprout`, `tst_soundpalette`, `tst_whatsnew`, `tests/shell/whats_new_service.sh`, `tst_quicksettings`,
  `tst_feedform`, `tests/shell/quick_feed/`, `tst_lockmist`, `tst_clocktext`. Updated with what they pinned:
  `tst_minimized` (popin 94 %), `tests/visual/reduce-motion-compositor.sh`, `tst_cclabels`, `tst_ccmodel`,
  `tst_notifcenter`, `notif_center_list` scene 37, `tst_glassclasses`, `tst_glassrects`, `tst_motionroles`, `tst_plateaus`,
  `tst_radiusroles`, `tests/security/lock_palette.py` (new allowed members and rules, 14 new mutants),
  `test_contrast_tokens.py` (the lock as Mist, a "scrim" backdrop for the saver and the greeter), the wiring scripts,
  `contrast-roles.json`, `contrast-regions.json` (computed, not measured), the provenance ratchet.
- The lexicon (2026-12-03; R-4.8.1, R-4.8.5; section 13) in the strings and the French catalog: Show Card / Afficher la
  fiche ("%1 Card" / « Fiche de %1 »), Make Link / Créer un lien, Stop an App… and Stop / Arrêter une app…, Arrêter,
  About Grassfield, Recents, Quiet / Silence, Calm / Calme, The Feed / Le Fil, Vault / Coffre (the secret sheets: R12
  review pending), Activity / Activité, Viewer / Visionneuse, Align / Aligner, Updates / Mises à jour, Mist effects /
  Effets de Brume, « Regard » for Glance, « Mettre à la corbeille », "the zoom button". Former names stay lower-case
  keywords. `tests/ci/ui_names.py` gains the lexicon's Apple words (English and French, case-sensitive names);
  `docs/specs/i18n.md` holds the table. Updated with what they pinned: `tst_settingsnotifications`, `tst_settingsmain`,
  `tst_settingssoftwareupdate`, `tst_settingsappearance`, `tst_settingsmenubar`, `tst_settingslanguage`,
  `tst_settingsdesktop`, `tst_settingsstore`, `tst_activitymain`, `tst_printsheet`, `tst_storetext`, `tst_storemain`,
  `tst_storeoperations`, `tst_desktopicons`, `tst_capturemodel`, `desktop_menu_actions`, `entry_names`, `capture.d`,
  `secret_sheets.d`, `tst_secretsheetmodel`, the gtests `tst_fileops`, `tst_actions`, `tst_window`, `mark_places`,
  `capture-suite.sh`, `contrast-regions.json`.
- The glass retired (2026-12-03): `Material.glassClass`, the class-less glass (its one tint frosted by Increase Contrast,
  the specular rims, the dark edge), `Appearance.glassAlpha()` and `frosted()`, `GlassTint.targetAlpha()` and `alpha()`;
  tokens `glass.menu`, `glass.contrastFrost`, `material.highlightOpacity`, `material.highlightOpacityLight`,
  `material.edgeOpacityDark` (`material.borderOpacity` stays: the controls read it). A Material that names no class is
  the panel class (R-4.4.1); no surface changes. Updated with what they pinned: `tst_glassclasses`, `tst_mist`,
  `tst_glasstint`, `tst_materialshadow`, `tst_tokens`, `tst_pixelgrid`, `tst_glassrects`, `tst_sheetbuttons`,
  `contrast-roles.json`, the provenance ratchet (1130).
- **Open**: the sprout's origin and rise (plugin); `motion.curvePanel`'s overshoot was 0.14 %, invisible (settled since:
  about 1.7 %, owner decision Q-23); the security host binds neither the transparency,
  the Mist level nor the density (a pinned file: after the review); the screen saver keeps the old scrim and Inter
  clock (the SDDM greeter was dropped, Q-30); the
  words left by the lexicon pass: `bindings.lua` keeps "Notification Center", "Force Quit Applications" and "Activity
  Monitor" (shown through `Bindings.uiName`; Omarchy's keybinding list shows the file's words), the install script and
  `grassfield-store-run` say "Software Update" (R12 review), past release notes keep their words, and some specs'
  requirement text still names the old terms under a lexicon note. Not verified: anything on a
  compositor or hardware, the nested scenarios, P3, Orca, `just shot`.

Review of lots 2 to 7 (2026-12-03), fixed with them:
- The Dock's veil: back on an icon whose veil was still fading, the Dock blurs under that veil again (it lost its region
  when the other icon's veil went); `tests/shell/dock_forms.sh` hovers away and back.
- The Mist shelf's lift raises the icon only: the tile and its hit box stay under the pointer (the lift took the hover
  away from under it and the icon shook); the line indicators stay on the shelf.
- Quoi de neuf counts the notes' characters in code points, as the checker does (an emoji is one; a text of 8000
  emoji was refused), and reads back a state file holding two such texts escaped by JSON; the panel keeps the release it
  showed while it fades out. The desktop names and the Overview's rename field count code points the same way (Qt's
  `Array.from(string)` gives UTF-16 units: the string iterator is used).
- Plateaux: a drag ends when the tiers hide; the focused tier's group going leaves the focus at its place (`"stay"`),
  not one tier further in front.
- `ui/tools/gen-mist-grain.py --check` compares the PNG's pixels, not its compressed bytes (another zlib passes).
- The plugin's horizon line on the active window runs the titlebar's whole width, its ends following the window's
  corners (it was inset by the corner radius); `horizonLineInset` went with its test.
- The Mist's grain is laid in window coordinates from the fragment's position (`MistGrain.dpr`; the `origin` property
  went, it lagged a frame behind a moving surface and its grain swam).
- The A2 suite's justification for the 3:1 glyph floor cites WCAG 1.4.11 and section 12.3, not another system.

UI audit follow-up (2026-12-09, `docs/testing/ui-audit-2026-12-09.md`):
- The Dock's lines take their ink over the luminance span of the strip they are drawn on (`Indicators.inkOver`, `lineStrip`),
  the separator over the shelf's: on the default artwork the horizon line had been Forêt over a dark band, 1.05:1.
- The capsule's symbols share one optical size (section 12.3, the chrome weight of section 10): `window.capsuleGlyphSize` 12 → 10,
  `window.capsuleGlyphStroke` 1.6 → 1.4, new `window.capsuleCloseSpan`, `MinimizeSpan`, `ZoomSpan`, `ZoomRadius` and
  `window.capsulePressedShade`; the tint and the disc fade on `motion.fast`. Updated with them: `tst_windowcontrols` (metrics, the
  fade, the press, the symbols on the device grid), `compositor/tests/TitlebarLayoutTest.cpp` (`GlyphSize`, `GlyphMask` with the
  crisp bar at scale 1, `CapsuleLook.APressShowsOnTheButton`). Not verified on a Hyprland session: the plugin's titlebar on a
  real window at 1.25 (rendered from `core/TitlebarLayout` only).
- Menus are instant and leave in 120 ms (section 8): Hyprland no longer fades the shell's layers in (`layersIn`, `fadeLayersIn`
  off: each surface runs its own entrance, and the menus faded in while panels had two entrances) and fades them out in
  `motion.fast` on the exit curve, at most `reducedMax` under Reduce Motion (`Minimized.js` motionLeaves, `tst_minimized`).
  Not verified on a Hyprland session. (Superseded for the overlay by the lot D follow-up below: the shell fades its menus and the
  compositor no longer fades `grassfield-overlay`.)
- Headings in Fraunces where R-5.3.2 puts them (section 5). Settings' panes show their title as a `Heading` (page role) and the
  toolbar shows it only once the heading has scrolled away; the header cards no longer repeat it (`SettingsPage.groupsTop`;
  `tst_settingsmain`, `tst_settingsnotifications`, `tst_settingswallpaper`, `tst_settingssystem` updated). The Store's page
  titles take the page role at `store.pageHeadingTop` (the height of Settings' headings), its section titles and hero titles
  the small role; retired: `store.pageTitleSize`, `store.pageTitleInset`, `store.pageTitleBaseline` (Inter 35/700 measured on
  another store), `store.heroTitleSize`, `store.heroTitleWeight`, `store.shelfTitleSize` (the shelves' titles take the small role too). About Grassfield is Grassfield first (ADR-0040 amendment
  2026-12-09): the artwork band, the mark and "Grassfield" at the large role, the version, then the facts; retired:
  `settings.aboutWindowPictureWidth`, `settings.aboutWindowPictureHeight`, `settings.aboutWindowNameSize`; new
  `settings.aboutWindowArtHeight`, `settings.aboutWindowMarkSize` 14 → 30 (`tst_settingsabout` updated: no Software line, the
  Computer line, `test_grassfieldFirst`). The clock widget and the screen saver draw their time with `ClockText` (Fraunces,
  digits in cells of one width), which gains `pixelSize` and `fitWidth`; retired: `saver.clockWeight`.
- One close symbol (section 12.7; audit section 8.3): `CloseGlyph` with `control.closeSpan` and `control.closeSpanField` in the
  Feed, banners, cards, the Apps delete badge (gone since the still delete mode, below), the search fields, Files' tabs, chips, Go to Folder and copy progress, the
  capture toolbar and card, and Activity's Stop; the close targets reach `density.minHit`. Retired: `xmark-circle-fill.svg`,
  `xmark-octagon.svg`, `notification.closeGlyphInset`, `launcher.deleteBadgeGlyphScale`, `capture.toolbarCloseIconSize`
  (`tst_closeglyph`). Files' tab close button kept a 16 px disc and target; it is the 24 px compact button since
  12 December (K14; R-5.4.3).
- No blank slot for an app without an icon: `TintedIcon.fallback` "app" draws a Sauge tile with the app's initial in the brand
  ink (Dock, Apps, Search; new `iconMode.fallbackInitialScale`; `tst_iconfallback`). Appearance has its own symbol,
  `appearance` (a sun on the horizon line), in Quick Settings, its Auto choice and Settings' sidebar: the moon stays Quiet's.
- The menu bar's forms (section 12.5; audit 5.1): Quick Settings' glyph redrawn (a tile, a lit tile, a slider: no longer two
  switches); the Wi-Fi as stroked arcs and the speaker redrawn to fill the grid, so `menubar.wifiIconScale` (1.3) and
  `menubar.volumeIconScale` (1.25) are retired; the open item's plate takes the menus' radius and `menubar.highlightPad` (8)
  replaces `menubar.highlightOutset` (`tst_visualaudit` updated, `tst_menubarforms`).
- Quick Settings' finish (section 12.12; audit 5.4): the levels keep one leading and one trailing column so their tracks start
  and end on one vertical; the Now Playing strip shows only while something plays or a track is paused; the tiles' names and
  the disks answer the pointer with the shared hover in `motion.fast`; the Appearance tile is a button (role Button), not a
  switch; `quicksettings.edgeMargin` 14 → 16 and `quicksettings.topGap` 13 → 16, the Feed's inset (`tst_quicksettings`).
- Corners by role (section 6.1; lot B, R-5.1.3): `tokens.json` gains references (`"ref"`, `"minus"`, `"times"`, checked by
  `gen-tokens.py`, bound in `Tokens.qml`) and the primitives `radius.highlight` 7, `radius.small` 3 and `radius.tileRatio`
  0.225; every radius token takes a role. Changed values: Quick Settings tiles 30 and levels 20 → 12; the Switcher's panel 60
  and selection 33 → 18 and 12; widgets 26 → 18; the capture thumbnail 16 → 18; Search's row 18 → 14 (nested); sidebar rows
  8 or 9 → 7 (Settings, Files, the Store, Preview's pages 9); Emoji cells 8 → 7; Store cards 14, notices and hover plates 10
  → 12; pictures 3, 4, 5, 8 or 16 → 6 or 10; sheet buttons 7 → 6; check boxes 4 → 3; Settings' tiles take 0.225 of their
  edge (they took 0.25). `tst_radiusroles` asserts the roles. `radius.dialog` 14 retired (UI audit 10.5): every system prompt draws
  `AlertFrame` at `radius.alert`, R12 review pending. Not changed: the drawings' own corners.
- One motion scale (section 8; audit T5): 47 animations that fell back to Qt's linear curve and three named Qt curves take
  the standard curve, held by `tests/ci/motion_curves.py`; `menubar.hideDuration` 250 and `revealDuration` 200,
  `dock.hideDuration` 300 and `revealDuration` 240, `widget.dimMs` 300 → `motion.normal`; `session.revealMs` 250,
  `session.exitFadeMs` 400 and `store.carouselMoveMs` 250 → `motion.slow`; the compositor's global 300 → 220, border 200 →
  120, window moves and zoom 300 → 220 on the standard curve, desktops 400 on the decelerating curve → 350 on the standard
  curve, the scratchpad 300 → 220; the shrink's literal 300 → `motion.slow` (`kMotionSlow`); Shift's slow motion works in a
  development run only. Under Reduce Motion the menu bar fades instead of cutting (`tst_entrance`, `MinimizeTest` updated).
  Not changed: the lock and login motions (R12) and the ambient ones.
- The shell's centred dialogs (About, Force Quit, confirmations) enter as alerts: from `motion.alertFrom` (96 %, new) with a
  fade, in `motion.normal` on the enter curve (`Overlay.qml`); Button's and ToolButton's hover fill fades (out only since Q-46) in
  `motion.fast`, a press shows at once.
- The Store in Grassfield's forms (audit 5.12): its button is the push button (`radius.control`, `control.buttonHeight`, the
  title weight) and says "Install" (the grey capsule and "Get" were another store's); Installed is a sidebar row (no account
  row); the carousels show their pages as the line indicator (`CarouselPager`, new `store.pagerLine`, `pagerShown`,
  `pagerThickness`), with no card peeking and no round arrows; eyebrows in sentence case; story cards' art on an icon tile,
  not a disc. Retired: `store.account*`, `store.carouselArrow*` and `CarouselArrow.qml`.
- One toolbar grammar (section 12.9; audit 8.2): `ToolbarGroup` moves into `Grassfield.Ui` (Preview's and Screenshot's
  copies removed) and draws the flat 26 px capsule, the nested plates and the dividers; Files, Settings, the Store,
  Preview, Screenshot and Activity build every toolbar group from it (`tst_toolbargroup`, new). Window titles in Preview,
  Screenshot and Activity at 15/600 with a Callout subtitle. `toolbar.capsule` 36 → 26, `groupButton` 34 → 26 (new
  `groupButtonWidth` 32, `buttonInset` 2), `searchHeight` 28 → 26, `dividerHeight` 20 → 14; `toolbar.shadow*` and Files'
  view-switcher tokens retired. The tests that pinned 36, 34, 28 and the bare glyphs (`tst_previewtoolbar`,
  `tst_visualaudit`, `tst_filesfinish`, `tst_previewviewer`, `tst_toolbarsearch`) now assert the grammar.
- Memos' chrome (audit 5.13; ADR-0051 amendment 2026-12-09): the 32-pt titlebar row with the capsule and the horizon line
  replaces the 18-pt strip and its square boxes (`memos.stripHeight` ref `window.titlebarHeight`; `memos.boxSize`,
  `boxInset`, `collapsedTextSize` and `MemoBox.qml` retired; `windowMinHeight` 72 → 80); Translucent on the paper alone,
  opaque under Reduce Transparency; Delete and Quit Anyway destructive with full-width buttons (`tst_memos` updated).
- Long text and plurals (audit 10.2, 10.6): the menu bar's hidden menus go in one "More menus" title in the keyboard cycle
  (`tst_menubaroverflow`, new); the battery glyph is filled to its level with distinct low and critical shapes, one wording
  and one duration in `BatteryLogic` (now in Grassfield.Ui; `battery.lowPercent`, `battery.criticalPercent`); about 65 count
  strings use `%n` plurals with the English singular kept as its own string (`docs/specs/i18n.md`); whole-sentence patterns
  for the Dock; measured label columns (`files.panelLabelWidth` 96 retired for a measured column, itself retired with the right-aligned labels: VQ-082); SegmentedControl
  elides with a tooltip; Store, Settings and Capture open no taller than the screen minus `placement.reservedHeight`; French
  typography (no plain space before `: ; ! ? »`) checked by `check-i18n` part (g), 99 entries corrected.
- Edge states (audit 10.6): `StateMessage` (new, section 12.20) in the Feed, Quick Settings, the Apps panel, the Weather
  widget, Settings, Files (`FolderState`), Viewer and Activity, and since 2026-12-12 the Store's empty, no-result and loading
  pages, Files' loading notes, Settings' picker sheets and the share picker (UI audit of 2026-12-12, K8); written failure
  sentences instead of stderr, KIO,
  daemon or protocol text (Show Details keeps the raw text); the missing-service rule; silent shell failures said in the Feed
  (`Failures`, `FailureNotice.js`); typographic apostrophes in every visible string, held by
  `tests/ci/typographic_apostrophes.py` (allowlist: two R12 files and two files their owners finish). Tests:
  `tst_statemessage`, `tst_failurenotice` (new) and the surfaces' own.
- Several displays (audit 10.1; Q-21, Q-22): the active display is the active window's, else the pointer's
  (`ScreenChoice.active`, `Compositor.activeScreenName`); banners follow it (ADR-0044 amended); desktop widgets keep their
  display's identity and follow the monitor to another port, an orphan shows on the main display and goes back
  (`Placements.relink`, `tst_widgets` `test_widgetsFollowTheirDisplay`); a wallpaper is prepared at the output's real scale
  (`Compositor.outputScale`). `tst_screenchoice` `test_theActiveWindowsOutputWins` (new).
- Sounds (audit 10.3; Q-27, Q-28, Q-38): one tonal family, a loudness target per class, no stacking; Empty Trash sounds from
  Files too; the libcanberra bell follows the chosen alert and no longer inherits the freedesktop theme; Quiet and Calm hold
  the alert and the notification sound; a notification sound and a visual alert, each with its setting. Tests:
  `tst_soundpalette` (one family, lengths, loudness per class), `tst_visualalert` (new: the flash and three a second at
  most), `just check-sounds` in check-quick.
- The screen saver, the Clipboard view, Emoji & Characters and the wallpaper tiles (audit 10.3, 10.4; Q-25, Q-37): banners
  wait while the saver shows, nothing moves with the displays off, the drift steps on `saver.driftFrameMs`; Clear History…
  always asks; the clipboard preview never overlaps the panel and has loading and failure states; the emoji field shows its
  focus ring and each cell is named; the chosen wallpaper wears `colors.accentLine` at 3 px (`settings.wallpaperRingOpacity`
  retired), a failed thumbnail says so. Tests updated: `tst_settingswallpaper` `test_chosenTileRing`, `tst_emoji`
  (Emoji & Characters), `tests/shell/search_clipboard`; `search.clipButtonGlyph` 15 → 16; contrast roles for "No Preview".
- The Dock's magnification module (lot 4 row of the retirement table, audit T7): `shell/dock/Magnify.js` and its scales, smoothing,
  frame clock and growth are gone; `centersFor` and `totalWidth` moved to `Geometry.js`; shrink to fit is the closed-form
  `Geometry.fitSize` (`fitSizeMagnified`, `magnifiedShelf`, `widestShelf`, `fitCache` retired); the tile's hit box is the tile
  (`hitBox`, `grownHitBox`, `grownIconOrigin`, `scaleOrigin` retired; `iconOrigin(edge, indicatorArea)`, `tooltipOrigin` and
  `depth` lose their magnified arguments). Tokens retired: `dock.magnificationMax`, `magnificationRadius`, `magnificationTau`,
  `magnificationMaxDt`, `dock.iconOversample` (the Dock decodes like every TintedIcon) and `dock.fitSlack`. Tests updated:
  `tst_dockgeometry` (`test_theIconStaysInsideItsTile`, `test_centersAndTotalWidth` replace the magnified hit box, the column
  curve and the magnified fit), `tst_shelluifluidity` (`test_shrinkToFitIsCheap` on `fitSize`), `tst_dockfeel` and
  `dockfeel_mutants.sh` (auto-hide only), `tst_dockindicators` and `tst_iconmodes` (the retired tokens stay undefined),
  `tests/shell/dock_forms.sh` (no scale at all), the security scan's remote-import mutant (anchored on `DockModel.js`);
  `tst_magnify` went with the module (inventory updated).
- The drop target everywhere (audit 10.6, section 12.19): the Dock's tiles and every Files target (icon, list, column and
  gallery views, sidebar places, path segments) wear `DropRing`; the Dock's app tile shows the refusal mark for files its app
  cannot open (the drag kept with no action, so the source gets a cancel). Retired: `dock.dropHighlightOpacity` and the accent
  borders of Files (`files.dropBorder` stays only as the sidebar's insertion line). The Dock tile's and the Files sidebar's and
  gallery strip's keyboard focus moved outside, to `FocusRing`. Shift+F10 opens a Dock tile's menu. `tst_dropring`
  `test_theDockUsesIt` (new case).
- Cursors and the busy form (audit 10.3, 10.5; ADR-0014 amendment 2026-12-10): `Spinner` draws the horizon arc
  (`control.spinnerStroke` ref `dock.lineThickness`, `spinnerSweep` and `spinnerTurnMs` ref the progress ring; its `color` is
  the arc's, the selection colour by default). Retired: `control.spinnerSpokes`, `spinnerSpokeWidth`, `spinnerSpokeLength`,
  `spinnerTailOpacity`, `spinnerStepMs`. New `cursor` group (grid, fill, outline, rim, arrowPath, badgeArrowScale, busySweep,
  busyTurnMs, busyFrames, busyTrack, minContrast, sizes), generated into `branding/cursors/tokens.sh`. Tests updated:
  `tst_reducemotion` (the arc rests instead of the step), `cursors.sh` (sizes, frames and colours from the tokens),
  `tst_portalvalues` (eleven announced keys with the third-party theming; Reduce Motion also changes cursor-theme),
  `dconf_profile.sh` (three locks).
- One alert form for the system prompts (10.5, R12 pending): `AlertFrame`, `AlertButtons`, `AlertDetails`, `FieldFrame`
  (polkit, the secret sheet, the request-ended notices, safe mode, the portal's permission alert); `panel.alertFieldHeight`,
  `secret.codeTracking`; `radius.dialog` and `polkit.fieldHeight` retired; one refused-password sentence; jargon behind Details.
  Tests: `tst_alertframe` (new), `tst_glassclasses` `test_theAlertsShareOneFrame`, `tst_authdialog` 17–19, `lock_palette.py`
  FieldFrame mutants, `lock_surfaces.sh` (AlertFrame, a fourth `inputEnabled` guard and its Details mutant).
- Q-35 shell forms (2026-12-10): the switcher's chosen app wears the Overview's horizon ring; the OSD is the first card of
  the Feed's column with the level as the Dock's line; the capture bar is a Mist plate of `ToolbarGroup`s (kind, then area);
  the Apps delete mode stands still with one "Remove" button on a Mist plate; Search's field is the first row of its panel
  (the panel takes the panel corner, 18, R-4.5.1 "panneaux"; the field keeps its capsule, which is what `radius.search` 26
  gives a field under 52 px). The tests that pinned the copied forms now assert Grassfield's: tst_selectionroles (switcher
  ring), tst_searchlexicon `test_theFieldIsInThePanel`, tst_visualaudit and tst_tokens (Search rows 48 in 13/12),
  tst_radiusroles (Search row 18 − 12 = 6), tst_glassclasses (Search: two overlays), tst_capturemodel (kind and area, new
  words), tst_uninstall (`test_theDeleteModeStandsStill`); new tst_shellforms. Retired tokens: `osd.barHeight`;
  `capture.toolbarButtonWidth`, `toolbarButtonHeight`, `toolbarButtonSpacing`, `toolbarSeparatorGap`, `toolbarIconSize`;
  `launcher.jiggleAngle`, `jigglePeriod`, `deleteBadgeSize`; `search.capsule*` (8), `search.panelTop`.
- Drop targets (continued): one spring delay, `drop.springDelay` 500 ms (`files.springDelay` refers to it; its source no
  longer cites another system). Notices without a notification server (SS-05): `grassfield-capture` asks `NameHasOwner` and
  `session.lua` waits with `busctl --auto-start=no`; `tests/shell/capture.sh` (two new checks) and
  `tests/shell/notify_no_autostart.sh` (two new checks).
- The print sheet and Choose Application (audit 10.4; Q-32, Q-35): the sheet is Highland Mist with grouped rows in the
  Settings form, "Same settings as last time" instead of Presets, "Save as PDF…" and "Open in Viewer" instead of the PDF
  pull-down; Choose Application is one list with Recommended first and "Show all apps"; File › Print… and Super+P in the
  Viewer and Memos through the print portal (ADR-0072). `files.printPdfMenuWidth` retired; new `files.printRowHeight`,
  `printRowInset` (refs to the Settings rows) and `printScreenRoom`. `tst_printsheet.qml` updated for the new form;
  `tst_filesfinish.qml` drops PrintSheet from the window-secondary list (its text on the Mist takes the material's); new
  `tst_printdocument.cpp`, `FolderChooserApplications.RecommendedFirstThenEveryOne`, `PrintsPicturesPdfsAndTextsOnly`.
- The focus ring's gap (lot E; section 11): `FocusRing` stands `control.focusGap` 2 px off the shape, then
  `control.focusOutline` 3 px of ring (it was flush with the shape); the Store sidebar's hand-made ring is a `FocusRing`.
  Every ring of the shared component moves 2 px out, the lock and login faces' included (R12 review: visual only).
  `tst_controlsbuttons` `test_oneFocusRingOfTheTokenWidth` asserts the outset; `tst_filesfinish` finds the ring by it;
  `settings.wallpaperFocusGap` is retired (the wallpaper tile's focus ring takes the shared gap, at the same place as before).
- Toolbar buttons in the Tab chain (lot E, audit T6; section 16 "every control reachable by keyboard, toolbars included"):
  `ToolButton` takes `Qt.TabFocus` (Tab reaches it, a click still leaves the focus on the view it acts on); the ring shows on
  keyboard focus only.
- Search's selected row (audit 5.7, A2): the neutral fill alone was about 1.14:1; it now wears the one selection ring,
  `search.selectionRingWidth` (ref `overview.selectionWidth`) of the horizon line's colour, or the text colour where that
  falls under 3.5:1 on the Mist (`Accent.focusRing`), inside the row so neighbours are never covered. The fill's source no
  longer cites another system. `tst_selectionroles` `test_theSearchSelectionWearsTheRing` (new case).
- Settings' forms (audit 5.10; Q-8, Q-35): the sidebar carries no tiles, monochrome symbols in the secondary ink and the
  `inactiveSelection` role (retired: `settings.sidebarTileRadius`, `sidebarTileInactiveLight`, `sidebarTileInactiveDark`,
  `sidebarTileRimOpacityDark`, `color.tile.cyan`, `cyanTop`, `black`, `blackTop`, `blackDark`, `blackTopDark`;
  `settings.sidebarGlyphSize` 14 → 16; the tile family and the sidebar tokens have sources by role). About leads with the
  brand (retired: `settings.aboutHeaderHeight`, `aboutPictureTop`, `aboutPictureWidth`, `aboutPictureHeight`, `aboutNameSize`,
  `aboutNameBaseline`; new `settings.aboutArtHeight` ref `aboutWindowArtHeight`, `settings.headingMarkSize` 24; the device
  picture of Displays in the brand palette). Resolution is a stepped slider (the 15 `settings.displayChoice*` retired). New
  setting `material.level` (Opaque, Mist, Light Mist; `mist.levelLightScale`); "Mist effects" is "Live previews".
  `settings.wifiMoreSize` retired, row buttons at `density.minHit`. Tests updated: `tst_settingsmain` (symbols, hub names,
  pixel snapping, inactive role), `test_contrast_tokens` (sidebar symbols at 3:1; the panel test retired with the tiles),
  `tst_settingsabout` (`test_generalAboutLeadsWithTheBrand`, `test_detailsInSettingsAsksForGeneralAbout`),
  `tst_settingsdisplays`, `tst_radiusroles`; `REFERENCE_CITING_MAX` 1023 → 986. The panes' own row tiles still carry the
  coloured assignment (the SettingsRow lot); the security host does not follow `material.level` yet (hash-pinned, R12).
- Desktop forms (audit 5.3; Q-35): Weather on the host's Mist with a glyph and a word, high and low in words, the next five
  slots as a list (Inter Display 44 tabular for the temperature: Fraunces stays the clock's, R-5.3.2); the Calendar marks
  today with the horizon line; the gallery's size is a `SegmentedControl`; the desktop selection is one plate at 20 % of the
  accent on the key desktop (`desktopIcon.selectionPlateOpacity`, section 12.18). Tokens retired: `widget.weatherSky*` (6),
  `weatherTempSize`, `weatherTempWeight`, `widget.sizeButtonWidth`; changed: `weatherHours` 6 → 5, `weatherSymbolSize`
  18 → 24, `weatherHourSymbolSize` 20 → 16, `widget.radius` ref `radius.panel`. Tests updated: tst_weather (`test_sky` →
  `test_nightByHour`), tst_widgets (`test_widgetForms`), tst_dockdesktopfinish, contrast roles (Weather and Calendar sites,
  `weather-sky` removed).
- Activity (audit T7, 5.13; Q-41): the five annex windows (CPU Usage, CPU History, GPU History, Performance, App History)
  are three views of the main window, Processes, Performance and App History, chosen by a `ToolbarGroup` of radio buttons
  (12.9), the View menu or Ctrl+1 to Ctrl+6; their content is kept (Q-24); a view not shown is not built; the summary is
  a band under the toolbar, graph first. New symbol `chart-line`. Tokens retired: `activity.performanceWidth`,
  `performanceHeight`, `performanceMinWidth`, `performanceMinHeight`, `appHistoryWidth`, `appHistoryHeight`,
  `appHistoryMinWidth`, `appHistoryMinHeight`, `cpuUsageBarHeight`, `cpuUsageSegments`, `cpuUsageMinWidth`,
  `cpuHistoryWidth`, `cpuHistoryHeight`, `gpuHistoryWidth`, `gpuHistoryHeight`; changed: `activity.graphWidth` 200 → 240,
  `activity.windowMinWidth` 640 → 720 (an estimate, not measured). Tests: tst_activitymain (`test_threeViews`,
  `test_appHistoryView`, `test_performanceView`), FakeActivityBackend `setAuxShown`. Open: the main window still samples
  the process table while Performance or App History shows (cost not measured); `activity.json` still stores the old
  windows' sizes, unread.
- Updates (Q-40; audit 10.5, 10.6; R12 review pending): the pane is rebuilt, a status row `UpdateStatus` (one sentence,
  the current step in plain words, the ring and the line at one value, one primary action, Show Details after a failure), a
  terminal note `UpdateNote` (StateMessage voice) offered only when a step needs Omarchy's terminal, switch rows for the
  options; no InfoButton or link; Update Now never opens a terminal; ten failure kinds in written sentences; Cancel while the
  helper prepares; sizes from a read-only query. New tokens `softwareUpdate.detailsMaxChars`, `progressStepGap`. Tests:
  tst_softwareupdate, tst_settingssoftwareupdate (rewritten), tst_settingsfinish, tst_settingsmain, update_check.sh (sizes),
  helpers_fuzz; tests/integration/update_helper.sh gains cases (not run: it needs a Docker host and Arch mirrors).
- Login (Q-30, Q-31; audit 10.5, 5.9; R12 review pending): SDDM is dropped (`packaging/sddm/` deleted; the install script
  detects a login manager that is not greetd and refuses, or re-checks after Omarchy's own update; it never touches a login
  manager; ADR-0071 A-13); the greeter starts on an account picker with two or more person accounts (`lock.accountTileWidth`,
  A-14); greetd and PAM errors are written sentences with the service's words behind Show Details (A-15); the lock clock
  follows the menu bar's 12/24 h setting; an account without a full name shows its login name and initials; Plymouth's
  values come from a new `boot` token group (`packaging/plymouth/tokens.sh`), its lock glyph is the shared one at 1.75, its
  throbber the horizon arc; the installer's French has accents and vous. Tests: tst_accountpicker (new), tst_greeterlogic,
  tst_lockmachine, tst_lockcontroller, tst_clocktext, tst_settingslock, greeter_ui.py and login_themes.py mutants,
  public_install.sh, greetd_start.sh, login_session.sh, lock_palette.py.
- Token sources by role (lot B, CLAUDE.md section 3): 859 sources rewritten to say what the value does and which rule fixes
  it, ending with a followable pointer, then the widget, Activity and lock groups (sources only: the lock and login faces
  show the same values); no source cites the reference any more (was 931), `REFERENCE_CITING_MAX` 0;
  `tests/ci/token_sources.py`'s real-file mutation now renames a design-system pointer (`§ 12.4 Dock` → `§ 12.4 DockX`).
  The sources now say that `lock.clockSize` is only the screen saver's clock, that `lock.clockWeight` has no reader, and
  that `lock.focusRingOpacity` is the login foot's white ring. 374 sources say "kept from the first layout": values with no Grassfield reason yet,
  written as such rather than given an invented one. Retired, read by nothing: `control.checkBoxSpacing`,
  `iconMode.previewTileWidth`, `previewTileHeight`, `previewGap`, `preview.glanceGlyphPitch`, `files.toolbarButtonSize`,
  `files.previewWidth`, `files.previewIconSize`; since January 2027 (VQ-104) no token without a reader passes `just check`
  (`tests/ci/token_use.py`). Gaps written into the sources: the Store sidebar pill and Files' current
  place are neutral where section 12.9 asks the accent; `dock.tintAlpha*` are read only by the icon-shader tests;
  `dock.indicatorSize` is carried but never drawn; `tiling.hoverDelay` is the menu's close delay.
- Comments with Grassfield reasons (lot F, CLAUDE.md section 2): 1,201 comment, docstring, schema description and test
  message lines that justified a choice by macOS now give the habit kept, the cahier rule, the spec or the behaviour; Apple
  terms in those lines take Grassfield's words (section 13). Left: 19 lines in `shell/security` and 6 in R12 packaging
  files (for the security review), the D1a sources that state the distance from the reference colours, test inputs and
  the checks that police the word. `shaders/SOURCES.sha256` follows one shader comment (the built `.qsb` is identical);
  `gen-settings.py`'s template follows `SettingsContract.js`; `show_desktop_wiring.sh`'s anchor follows `Compositor.qml`.
- Lot B foundations (2026-12-10): the opacity scale (section 3.1) and line heights (section 5) as primitives; every token on
  a step refers to it (182 refs added, `fixed` where Density or Text Size do not apply yet; 23 "first layout" values moved
  by at most 1 px or 0.02 onto a step, 56 kept off the scale with their reason); `tests/ci/token_primitives.py` and
  `tests/ci/rings.py` in check-literals; `SelectionRing`, `SectionHeader` (12.21) and `Popover` in Grassfield.Ui; the
  Overview, the switcher, Search, the share picker and Now Playing migrated. Retired: hand-drawn selection rings;
  `quicksettings.radiusTile` as Now Playing's popover corner. Open: a row-height scale.
- Third-party apps, KDE (UI audit section 9, lot G): `ui/tools/gen-kde-colors.py` writes 36 colour schemes from the tokens,
  set by the Qt platform-theme plugin through `KDE_COLOR_SCHEME_PATH` and kept live (no `kdeglobals` written, a user's own
  scheme kept); `tests/ci/kde_colors.py` (values from tokens, every text role 4.5:1, no Breeze colour, plugin and PKGBUILD
  agree); `tests/integration/qt_platform_theme.sh` K1 to K6. The Qt palette's AlternateBase moved to
  `files.stripeOpacity`. Icons: `window-*-symbolic` from the capsule's geometry (`tests/ci/gtk_themes.py`,
  `tests/shell/icon_theme.sh`, `tests/shell/icons_compose.sh`).
- Shell rest (2026-12-10). Q-42: Calm is one mode with its schedule and allowed apps; the keys moved to `calm.*` with a
  MOVED migration in the settings contract (vectors); `CalmMode.js`, tst_calmmode; DoNotDisturbPage removed, Settings ›
  Calm holds it. Dock: the removal dissolves into Mist with its sound (DockDissolve, dock_forms); a folder tile takes
  dropped files and opens under a resting drag (tst_dockstacks). The Mist grain stays still while a sheet slides
  (tst_sheetbuttons). What's New is in the alert form (tst_whatsnew, tst_glassclasses). Apps: heading, field and chips on
  the grid column, chips at body size; `launcher.chipTextSize` retired (tst_appsheader). Lot D closed (2026-12-10): every
  panel leaves by its own exit, `motion.normal` on the exit curve: Quick Settings and the Feed go back to their edge; Search
  (Clipboard included), Apps, the Now Playing and ongoing popovers and Emoji & Characters fade; Reduce Motion fades within
  `reducedMax`. Input stops on close, the surface stays mapped until the exit ends, and a reopen reverses
  (`shell/platform/PanelMotion.qml`, tst_panelmotion, panel_exit_wiring, quick_feed). The compositor's fade is off for those
  layers (`gf-panels-no-anim`); the overlay keeps it for menus. With the plugin, the Overview's windows glide one after
  another (`delayMs` per window, OverviewTest). Not verified on a Hyprland session.
  Lot D follow-up (2026-12-10): menus, status menus and dialogs fade out in the shell over `motion.fast` on the standard
  curve. Popups keeps the closed kind and payload (`leavingKind`, `shownKind`) while the keyboard and input go at once; any
  open ends the fade and opens with no wait; the lock ends it at once. The compositor no longer fades the overlay
  (`gf-overlay-no-anim`); its old fade ran after the menu was already gone. A fading confirmation does not count down.
  Banners leave on `curveExit` (slide and fade; the slot closes on the move curve). Tests: tst_popupkinds,
  panel_exit_wiring, tst_feedform. Still compositor-faded: the desktop icons' and widgets' menus (their own layers); at once:
  menus inside another window (Search's row menus, the Feed's widget menu). Not verified on a Hyprland session.
- SectionHeader adopted (2026-12-10): Settings' group captions and Wallpaper's sections, Quick Settings' Output/Input, Files'
  print sheet, preview pane and Show Card, the Store's settings; the header sets `baselineOffset` and its title wraps
  (R-8.5); tokens retired: `settings.captionToGroup`, `settings.captionDetailGap`, `settings.captionDetailLineHeight`. The In
  Progress popover is on `Popover` with its tail (`radius.popover`, the tail's blur region). The headers of a list's groups (Files' Group By
  and duplicates, Search, the Emoji picker) keep one line of their list's grid and take the same form, 13/600 in the text colour (VQ-091). Tests: tst_sectionheader, tst_settingsrow, tst_printsheet,
  tst_overlayblur, tst_glassclasses.
- Cut text (lot E, R-8.5): `ElidedText` is the one cut label; 153 sites converted (the R12 surfaces, the Apps cell and
  the Settings rows follow); `tst_elidedtext`; `qml_scan.py` and `check-textformat.py` read it as text. Menu bar keyboard
  (lot E, T6): one cycle over every item (titles, More menus, desktop, status items, Search, Calm, clock); popup kind
  `barnav` holds the keys with the focus ring on the item; `tst_menubarcycle`, `tests/shell/menubar_keyboard.sh`. Text
  Size 1.3 in French at 1366 × 768: the shell, the Store and Activity hold; Settings' hero, header rows, Keyboard sliders
  and Language samples broke (handed to the Settings rows work). Row, bar and icon heights are density
  tokens since 2026-12-25 (section 3).
- Settings' rows (audit 5.10; Q-35): one row anatomy, `SettingsRow` (label and control, label and line, navigation,
  activatable, slider `wide`, check, symbol or picture, value, count, status dot, selected), one height scale that follows
  density (`settings.rowHeight` 38 now `density`; new `settings.rowHeightTall` 52, `rowSymbolSize` 18, `rowPictureSize`
  28, `rowWideControlMinWidth` 160, `rowDotSize` 8); titles and values in `ElidedText`. Fluid layout: controls under the
  title below the label column, titles in two lines then an ellipsis and a tooltip, the pane heading in two lines,
  Wallpaper's options under the preview, pickers that close their gaps; a row a search led to is marked by its held plate for
  `settings.rowMarkMs` 1600, without movement; a choice's ring is drawn for the keyboard only and its caption keeps one baseline
  under every ring; no overflow in any pane at 560 × 768, 740 × 690 and
  1366 × 768 in French at Text Size 1.3. One pane header form: the heading and `headingDetail`. Monochrome symbols on no
  tile; Storage's bar in the brand palette. Retired: NavigationRow, LargeRow, HeaderRow, ServiceRow, PaneBanner, PaneHero,
  TileGradient; DockSlider → LabelledSlider; 143 `settings.*` tokens and the 14 `color.tile.*`. Desktop & Dock split into
  Desktop & Dock, Windows and General › Default Apps (lot F); the shell's Search knows the new panes. The six Settings
  exemptions of `tests/ci/rings.py` are gone (AccentPicker on SelectionRing, the rings on FocusRing). ChoicePicker and the wallpaper grid wear SelectionRing too (2026-12-10): `settings.choiceRingWidth` and `settings.accentRingGap` now refer to `selection.ringWidth` and `selection.ringGap` (so `rings.py` sees them), the thumbnails' 0.5 px gap (`settings.appearanceThumbRingGap`) is retired for the ring's own 1 px, and the ring's colour is the horizon line's with its fallback, not the plain accent. Tests:
  tst_settingsrow (new); tst_settings* updated; test_contrast_tokens (row symbols 3:1).
- Third-party apps (UI audit § 9, Q-26): `tests/ci/gtk_themes.py` (variant files, the capsule's symbol geometry and states,
  focus ring 3/2 with the new `control.focusGap`, per-GTK-version properties, no macOS, the libadwaita sheet and its 4.5:1
  accent pairs); `tests/integration/gtk_themes.sh` (GTK 4 variant lookup, no parse error); `tests/integration/portal_settings.sh`
  1 and 4d plus `tst_portalvalues` (button-layout, text-scaling-factor, the sheet link); `tests/integration/qt_platform_theme.sh`
  A3 (Qt palette from the tokens through the real backend).
- Third-party apps, the shapes of the controls (sections 12.7 and 12.22; 2027-01-02): `tests/ci/gtk_themes.py` (sizes from the tokens in GTK 3,
  GTK 4 and the libadwaita sheet, the marks against `branding/icons/symbolic`, 3:1 in every accent, the Increase Contrast values in `-hc`) and
  `tests/integration/gtk_controls.sh` (new: the three toolkits drawn in light, in dark and with Increase Contrast and measured to the pixel, where a switch
  answers, and the height of a button in a header bar). No new token.
- Third-party apps, the shapes of the controls in Qt and KDE (Q-196, ADR-0129; 2027-01-02): `tests/ci/qt_style_tokens.py` (no literal, A2 on the
  window's, a group's and a sidebar's ground, each accent found by its colour and by its selection's in both appearances) and
  `tests/integration/qt_controls.sh` (drawn in light, in dark and with Increase Contrast at 1, 1.25 and 2; right to left; live changes; the ring for the
  keyboard only, in panels, on rows, in controls an app paints and whole at a window's edge; the access letters; whose style wins, and KDE). Menus and
  tool tips are on `groupFill`. No new token.
- Third-party apps in Flatpak (Q-196, ADR-0130; 2027-01-02): `tests/shell/flatpak_look.sh` (what is put in an app's folder, for which apps, and
  taken back) and `tests/integration/flatpak_look.sh` (what a real sandbox sees). No new token.
- Third-party apps, the other widgets (Q-196; sections 12.6 to 12.9; 2027-01-02): `tests/ci/gtk_themes.py` (fields, buttons, menus, tabs and header bars
  from the tokens, `-hc` included; 4.5:1 for every text on what it is written on, in every accent; what a GTK 4 theme gives the sheet) and
  `tests/integration/gtk_controls.sh` (the same colours in the three toolkits, libadwaita's ordinary button excepted; buttons and fields in a header bar, on a selected row and over a
  picture; the theme and the sheet together, and where an app forces an appearance).
  Retired: `gtk.tabIndicatorWidth` (the current tab is a pill, no longer underlined), GTK's own high-contrast fields, buttons and menus, and the theme
  test's ceiling of 20 000 characters a stylesheet, 80 000 now (GTK's own has 171 000).

- The Store by its categories (ADR-0107, Q-143 to Q-147, 2026-12-27; sections 2.5 and 12.29): `color.category.*` (nine grounds, four of them new
  colours), `store.mosaic*`, `feature*`, `banner*`, `ground*`, `plateIconShare`, `productBand*`, `fact*`, `group*`, `updateRow*`, `saidBottom`,
  `sidebarHeaderHeight` and `sidebar.headerTracking` (new); `store.lockupIconSize` 64 → 48, and a list of apps without rules between its rows;
  `SaidCapsule` (from the Viewer) and `SidebarHeader` in Grassfield.Ui. Tests: `tst_storediscover`, `tst_sidebarheader`,
  `tests/unit/store/tst_discover.cpp` (new); `test_contrast_tokens` StoreGrounds (white on the nine grounds and their far hill at 4.5:1, plates 3:1, the band's
  text in both appearances, the grounds apart from each other); updated with what they pinned: `tst_storemain` (the sidebar's rows, Ctrl+1 to 3, the
  categories page, the licence line), `tst_storefinish` (the rule between two apps), `tst_storetext` (`updatesStatus`, now `updatesState`), `tst_radiusroles`,
  `tst_storeview.cpp` and `tst_storebackend.cpp` (the built-in Discover's nine rows).

**Deferred to lot 2** (done in lot 2, above): `window.closeColor`, `window.minimizeColor` and `window.zoomColor` (Terre and the accent). They are the
capsule's hover colours under a white glyph; merged in lot 1, the traffic lights would draw their black glyph over them at
2.5:1, under A2's 3:1. Lot 1 merges the other 181 tokens (`scripts/dev/apply-design-tokens.py … --except
window.closeColor,window.minimizeColor,window.zoomColor`); lot 2 merges these three with the capsule and the tests above.

---

## 15. Retired with their lots

| Retired | Lot |
|---|---|
| `window.light*`, the traffic-light glyph tokens, `WindowLight.qml` | 2 (done) |
| Genie: `compositor/src/GenieDraw.cpp` and its tokens | 2 (done) |
| `dock.bounce*`, `dock.poof*`, `dock.stackFan*`, `dock.stackPile*`, `dock.dot*`; the magnification settings | 3 (done) |
| `dock.magnificationMax`, `Radius`, `Tau`, `MaxDt`, `dock.iconOversample`, `dock.fitSlack` and `Magnify.js` (its plain layout helpers moved to `Geometry.js`) | 4 (done, 2026-12-10) |
| `glass.*` (`glass.menu`, `glass.contrastFrost`), specular rims, `material.highlightOpacity*`, `material.edgeOpacityDark`; `Material.glassClass` and the class-less glass, `Appearance.glassAlpha()` and `frosted()`, `GlassTint.targetAlpha()` and `alpha()` | 4 and 6 (done): a Material that names no class is the panel class |
| `notification.stack*`, `notification.title*` (but `titleCloseSize`), the slider-module and detail `quicksettings.*` tokens | 6 (done) |
| `stages.*` and the left strip (`shell/stages/`) | 5 (done) |
| fontconfig aliases `SF Pro`, `-apple-system`, `BlinkMacSystemFont`, `.AppleSystemUIFont` | 4 (done) |
| `docs/testing/f1-reference-gaps.md` as a rule (kept as history) | 0 |
| The key window's horizon line: `UnifiedToolbar.horizonLine`, the file panel's line, the plugin titlebar's active line (Q-44) | owner request, 2026-12-12 |
| The drawn toolbar chevron (`toolbar.navChevronWidth`, `navChevronHeight`, `navChevronStroke`), `files.viewPopupChevronOffset`; the computed colours' factors `files.tagDotOutlineDarker`, `store.heroGradientLift` | UI audit of 2026-12-12, T2 and T12 |
| The Apps panel's overlay scroll indicator and `launcher.scrollbarWidth`, `scrollbarOpacity`, `scrollbarIdleMs`, `scrollbarMinLengthFactor` (its pages as dashes, `HorizonPager`); the pill progress bar and the slider's 6 px pill track (the horizon line, `HorizonProgress`) | owner decision Q-53, 2026-12-12 |
| The Store's page of categories (`CategoriesPage.qml`, `store.category*`), the rule between two apps of a list, the source badge and the licence line of an app's header | ADR-0107 (Q-143, Q-145), 2026-12-27 |

---

## 16. Finish standard

The bar every surface meets before it ships: the coherence and finish of a Mac (cahier § 1, "la finition et la cohérence
d'un Mac"), in Grassfield's own form (R-0.4). It covers the whole system, not one component: the shell, Grassfield's apps,
what the compositor draws, the session from boot to desktop, and the third-party apps as far as Grassfield can act on them.
A surface that misses one criterion is not finished, whatever else it does well. Status of each surface: section 16.3; the
evidence behind it: `docs/testing/ui-audit-2026-12-09.md`.

### 16.1 Criteria, by layer

| Layer | The surface meets it when | Checked by |
|---|---|---|
| Geometry | Every size, gap, radius and offset is a token that refers to a primitive of sections 3 and 6; edges fall on whole device pixels at 1, 1.25 and 2; strokes that run along a row or a column sit on the device grid; one alignment column per surface (a heading, its controls and its grid start on the same x) | `just check-literals`; a token-reference lint (lot B); `tst_pixelgrid`; captures at 1, 1.25, 2 |
| Typography | Only the roles of section 5; the heading roles only for page titles and the clock; no text under 11 px; changing numbers in tabular figures; one line or a designed wrap; every cut text ends in an ellipsis and shows its full text in a tooltip (R-8.5) | type-role lint (lot E); `ElidedText` (lot E); captures in French |
| Colour and contrast | A2 in every state the surface shows (rest, hover, pressed, selected, inactive window, disabled), on every Mist level, both appearances; D1a for every colour; information never by colour alone (R-8.4); no information drawn as a disabled row | `just check-contrast`; `contrast-roles.json`; review |
| Material | Every translucent surface is Highland Mist of its class (section 4.3), over a real blur, grain fixed to the screen; Opaque, Mist and Light Mist; Reduce Transparency and Increase Contrast | `tst_glassclasses`, `tst_mist`; captures per level |
| Symbols and icons | One drawing per symbol (R-4.9.2), on the grid's weights or the chrome weight of section 10, at the optical sizes 16, 20, 24; app tiles of section 10; a Grassfield fallback tile for an app without an icon; no third-party set that imitates Apple's drawings | `tests/ci/icon_glyphs.py`; a one-drawing lint (lot A); review |
| Components | One implementation per role (button, field, search field, segmented control, toolbar group, popover, menu, sheet, alert, section header, settings row, selection ring, close glyph, focus ring), every state drawn (rest, hover, pressed, focus-visible, disabled, checked, inactive window, dark, Increase Contrast, Reduce Transparency, Reduce Motion), hit targets of at least 24 px (R-5.4.3) | unit tests per component; a reimplementation lint (lot B) |
| Motion | Durations from the scale of section 8 (0, 100, 120, 220, 350, 650 and the gesture tokens), curves from `motion.curve*`; one owner per surface (the shell or the compositor, never both fading it); a Reduce Motion form that is a fade of at most 100 ms; nothing longer than 650 ms but the ambient class (pulses, progress, saver), which has a still form; a motion that changes target keeps its speed (ADR-0059); nothing moves under the pointer during a click | `tst_motionroles`; `reduce-motion-compositor.sh`; frame captures |
| Interaction | Hover and press show on the control within one frame and fade out on `motion.fast`; menus open at once; every control reachable by keyboard (toolbars and the menu bar included) with the focus ring of section 11 (3 px, 2 px gap, keyboard only); destructive actions confirm or undo | `tst_*` keyboard tests; Orca pass (R-8.2) |
| Words | The lexicon of section 13; short sentences in the brand's voice; no daemon, library or protocol name in a visible string; plurals with `%n`; shortcuts written by `keyboard.shortcutStyle` (R-7.6); French complete | `tests/ci/ui_names.py`; `just check-i18n`; review |
| Layout | Holds at 1366 × 768 and at 2560 × 1600 at 2, at Text Size 1.3, in Compact and Dense, with French (+30 %); empty, error and offline states designed, never a developer message | captures; `tst_*` layout tests |
| Performance | Gates P1, P2, P3 and P5; the signature gestures (sprout, fold, Overview, panels) at least 99 % of frames on time on the reference machine; every surface shows its final first frame (P-7: nothing jumps) | `just gate-*` |
| Session | Boot, login, lock and desktop as one sequence: the same artwork, the same Mist, the same face, no flash and no jump between them | captures of the sequence |
| Third-party apps | GTK 3 and 4, libadwaita, Qt 5 and 6, Electron and Chromium, Firefox: the theme, fonts, cursor, icons, portal dialogs and window controls follow Grassfield where the toolkit lets them; what cannot be reached is written down | third-party captures; `tests/ci/gtk_themes.py` |
| Sound | The palette of section 9 only, optional, discreet, gestures silent | `tst_soundpalette` |

### 16.2 How a surface is declared finished

1. Its captures exist for the matrix: light and dark; scale 1, 1.25 and 2; English and French; Reduce Motion, Increase
   Contrast and Reduce Transparency; 1366 × 768. The surface's motions are recorded as frames.
2. Every criterion of 16.1 is met, or the gap is written in 16.3 with the decision that accepts it.
3. The owner has looked at it on the reference machine, side by side with the previous version.
4. Its captures become the visual baselines (`tests/visual/baselines`), so a regression fails `just visual`.
   `tests/visual/matrix.sh` makes the candidates of step 1 (docs/testing/visual.md, "The finish matrix"); none were made on
   2026-12-12 (no Hyprland session in the remediation session, UI audit of 2026-12-12, D5).

### 16.3 Status (2026-12-09)

"Gaps" points to the section of the UI audit that lists them. No surface is declared finished yet: the captures of 16.2 on a
Hyprland session are still to be made for every one.

The second pass of 2026-12-10 (UI audit, section 10) adds gaps the first one did not cover: sounds, cursors and the screen
saver; the clipboard, Emoji & Symbols, the print sheet and the wallpaper chooser; the portals, the security prompts (R12),
boot and login; edge states (empty, loading, error, missing service, battery), keyboard paths, drag and drop; several
displays, long translations, plurals and right-to-left; Omarchy coexistence. Its priorities are 16 to 25 there.

The third pass of 2026-12-12 (`docs/testing/ui-audit-2026-12-12.md`) covers the pixel grid at 1.25, the seams between the
shell, the compositor and the apps (ghost, clipped and missing shadows), transitions and first frames, component and
typography consistency, and the third-party grounds. It finds four root causes (a layer blur rule that blurs every pixel
above 1 % alpha, hairlines computed from the screen's integer pixel ratio, a blur that switches on and off while the Mist
fades, third-party window grounds taken from the group fill) and lists the rows of this table that it found still open
although marked fixed (its D2). Its remediation plan is its section 7.

The visual audit of 2027-01-01 (`docs/testing/ui-audit-2027-01.md`) looks at most surfaces again, for the first time on a real
Hyprland session too (a virtual machine: shapes, windows and the real blur, never speed). Its 81 findings are corrected, each
named in its row by its number (VQ-001 to VQ-081); its table gives, surface by surface, what was seen and what was not.

| Surface | Status | Gaps (`docs/testing/ui-audit-2026-12-09.md`) |
|---|---|---|
| Window chrome (capsule, horizon line, plugin titlebar) | Symbols, motion and the toolbar grammar fixed (2026-12-09); one pixel grid (2026-12-12, ADR-0073): the capsule on device pixels with one outline width in the apps and the plugin (P6), symbols at their whole device width (P8: the 2026-12-09 fix left grey rows at 1x), the plugin's titlebar hairline one thickness wherever the window is (P7); the dark appearance's window shadows pushed (50 % and 35 %), Glance decorated, scroll bars clear the window's corner (2026-12-12, O1, O3, O7); the plugin draws the reduced shadow of a window that is not key, 0 10 28, and crossfades it in 100 ms (ADR-0076, O2); a window that opens does not keep a pointer that is elsewhere: no row lit without it, no click of the desktop given to it (VQ-064, 2027-01-02, Hyprland 0.57); a window its app makes taller than the screen keeps its titlebar below the menu bar (2027-01-01, VQ-032); one its app will not let be as small as the room opens that way too (2027-01-01, VQ-042); a small layout drawing keeps its zones apart (VQ-050, 2027-01-02); the Mist between two windows brought together ends by its own curve (VQ-055, 2027-01-02) | The shadow and the edge measured on Hyprland at scale 1 (2027-01-02); captures at 1.25 and 2 (`docs/testing/ui-audit-2026-12-12.md` section 8); third-party double shadows unverified (O12) |
| Menu bar and menus | Menu motion, plate and glyphs fixed (2026-12-09); the bar's items and the menus' padding, rows and separators on device pixels (2026-12-12, P2, P5); the In Progress capsule built (2026-12-12, ADR-0074, Q-51); one separator where a row between two hides (2027-01-01, VQ-006); the Sound menu on one column (2027-01-01, VQ-008); Search's item lit on the display where Search is open (VQ-053, 2027-01-02); a call that is answered folds its capsule from where it is, its words whole (VQ-073, 2027-01-02) | 5.1 (popover scale, overflow, shortcuts); the bar's text shadow is still a layer (now aligned, unverified on Hyprland); the capsule and its card seen on Hyprland (2027-01-02), its announcement unverified, its D1b capture not run |
| Dock | Horizon line ink fixed (2026-12-09); `Magnify.js` and its tokens removed (2026-12-10); the shelf, spacing, padding, separator and lines on device pixels (2026-12-12, P1, P9); the tile size, the gap under the shelf, the veil and the progress bar on device pixels at 1.25 (2026-12-12, P9); the edge of its menus and of its folder panel goes round the tail, one `Popover` shape (2027-01-01, VQ-007), and the blur under the tail follows its triangle (2027-01-02, VQ-076); auto-hidden, its line, its indicators and its separators are read on what is under them, the wallpaper unless a window is there (2027-01-01, VQ-039); the blur of the veil under the pointer follows a tile that glides (VQ-063, 2027-01-02) | 5.2; the Dock on device pixels unverified on Hyprland (a layer's ratio, ADR-0073 decision 3); an icon size that is not a multiple of 4 is still a fraction at 1.25 |
| Desktop and widgets | Clock widget in Fraunces (2026-12-09); Weather, Calendar, selection plate, panel corner, segmented size (2026-12-10); no halo round the desktop's menu (2027-01-01, VQ-026); a widget that is dragged stays over the others (VQ-065, 2027-01-02); the gallery's list goes on to the panel's edge (VQ-071, 2027-01-02) | Captures on Hyprland; the desktop icon plate unverified |
| Quick Settings | Appearance symbol, levels, media strip, hover, inset (2026-12-09); a tile's words inside it at Text Size 1.3 (2027-01-01, VQ-009); the dev guard's note says its words, no longer "undefined" (2027-01-01, VQ-038); the battery's line says On battery once (VQ-056, 2027-01-02); blurred at every opening, under Reduce Motion too (VQ-063, 2027-01-02); the Connect list keeps its order while the keyboard is in it (VQ-068, 2027-01-02) | 5.4 (shared detail components) |
| The Feed and banners | One close symbol (2026-12-09); the banners' shadow no longer cut by their window's side (2026-12-12, O10); no clipped shadow under the widgets (2027-01-01, VQ-004); its title whole beside Undo (2027-01-01, VQ-005); every button of the Feed a capsule (2027-01-01, VQ-033); the banners come under the volume's capsule (2027-01-01, VQ-035); what leaves and what makes room move together, whether an alert is cleared or a timer goes (VQ-066, VQ-070, 2027-01-02); the keyboard's ring whole round a card, its x and a widget (VQ-075, 2027-01-02) | 5.5 |
| Overview and Plateaus | The minimized strip's hover apart from its keyboard selection, a desktop's name in the shared field, the Plateaus' keyboard tier in the selection ring and their hover a plate (2026-12-12, K2, K5, K11); the rings read the horizon line's colour: one line round the chosen window where one is enough (2027-01-01, VQ-028); a hovered plateau keeps its window sharp (VQ-046, 2027-01-02), the Plateaus seen on a compositor for the first time; the Plateaus gone under the Layout Editor (VQ-047, 2027-01-02) | 5.6 |
| Search and Apps | Field in the panel, type scale, still delete mode (2026-12-10); the panel and the grid's cells on device pixels (2026-12-12, P3, P4); the selected app wears the selection ring, the hover plate is the pointer's alone (2026-12-12, K11); a result's two lines clear of the selection ring in Dense (2027-01-01, VQ-030); the chips' ring whole (VQ-075, 2027-01-02) | 5.7: the shell/apps rename, the grid column |
| Switcher, OSD, capture, What's New | Switcher, OSD and capture bar recomposed (Q-35, 2026-12-10); the Switcher's and the overlay alerts' blur follows their 96 % entrance (2026-12-12, O6); no halo round the Switcher, the OSD and the banners as they leave (2027-01-01, VQ-034); a live miniature without a halo round it (VQ-048, 2027-01-02); a live miniature asks for its pictures at its own pace, a still window costs nothing (VQ-054, 2027-01-02); Esc closes Capture from its bar too (VQ-058, 2027-01-02); the blur of What's New and of the Layout Editor's question grows with them as they enter (VQ-063, 2027-01-02); Help's thirteen topics whole (VQ-077, 2027-01-02); the shortcuts in a well, each key on its action's line (VQ-078, 2027-01-02) | 5.8: What's New's alert form; captures on Hyprland |
| Lock and login | Gaps (R12); 12 hours written from 1 to 12 (2027-01-01, VQ-029); a password prompt that closes no longer blurs the screen (2027-01-01, VQ-034); a password field tells a screen reader that it has the keyboard (VQ-057, 2027-01-02); with two displays, what is typed follows the keyboard from one to the other (VQ-060, 2027-01-02); safe mode's alert is blurred as it is drawn (VQ-063, 2027-01-02) | 5.9 |
| Settings | Pane headings and About Grassfield (2026-12-09); sidebar, About, resolution, Mist level, one row anatomy, fluid layout, Desktop & Dock split (2026-12-10); the sidebar, pickers and input sources on the one row rule, the colour well on `Popover`, the accent swatches on `Swatch` (2026-12-12, K1, K6, K12); a missing service said one way in every pane, `ServiceNote` (2027-01-01, VQ-014, VQ-022, VQ-023); two frames in the separator's grey (2027-01-01, VQ-015); a slider's labels dim with it and keep apart (2027-01-01, VQ-016, VQ-017); a shortcut written one way (2027-01-01, VQ-018); Storage on the symbols of Files (2027-01-01, VQ-019); the Wallpaper pane on the column (2027-01-01, VQ-020); Mouse and Trackpad start where the other panes start (2027-01-01, VQ-021); a picture's ring and a swatch's name inside their card in Dense (2027-01-01, VQ-031); what takes the keyboard comes into view in every pane (VQ-074, 2027-01-02); Keyboard Shortcuts as wide as the shell's, no French action over more than two lines (VQ-079, 2027-01-02) | About keeps the opaque window, not the Mist panel class (ADR-0040 amendment 2026-12-09) |
| Files | One close symbol, the toolbar grammar (2026-12-09); the sidebar and every view on the one row rule, the hand-made fields and the toolbar search on the shared fields, the scope bar's hover (2026-12-12, K1, K2, K5); the sidebar and the Open and Save panels on Grassfield's symbols, Group By on the grid, Show Card's cut labels with their tooltip (2026-12-12, T2, T3, T11); the gallery's preview pane finished down to its buttons (2027-01-01, VQ-010, VQ-011); the preview pane, the print sheet and the groups follow the keyboard (VQ-074, 2027-01-02); the ring whole in the path bar and at a group's Show All, the last column's edge within reach (VQ-075, 2027-01-02) | 5.11; the new sidebar symbols unverified on screen |
| Store | Headings, button, sidebar, carousels in Grassfield's forms (2026-12-09); its body, sidebar, lockup names and hero text at 13 px (Q-50, 2026-12-12); the sidebar on the one row rule, rows of 32 (2026-12-12, K1); card titles on the scale's 26 with their line height, the hero's lift and the cards' wash drawn from tokens (2026-12-12, T6, T7, T12); the Store by its categories, which stands without a catalogue (2026-12-27, ADR-0107): nine grounds, "Recently Updated", the category's banner, an app's band and facts, Updates on one card; no category lit beside the results of a search (VQ-052, 2027-01-02); the ring of the story whole (VQ-075, 2027-01-02) | 5.12: the Grassfield catalogue itself is not published (owner decision 5); captures on Hyprland at 1 and 1.25 (offscreen only so far); Q-143 to Q-147 to be confirmed |
| Terminal | Built from the shared pieces (2026-12-25, Q-60, ADR-0102, section 12.28): light, dark, French, 1.25, Increase Contrast, Reduce Motion and Reduce Transparency looked at on Xvfb; the pane beside one that closes takes its keyboard (VQ-067, 2027-01-02) | Its tab strip and Files' are two drawings of one form, to merge in `Grassfield.Ui`; captures on Hyprland; gates P1, P2, P3 on the reference machine |
| Activity, Memos, Viewer, Screenshot | Toolbar grammar and titles; Memos' titlebar, paper translucency and alerts (2026-12-09); Activity's and the Viewer's sidebars and Preview's thumbnails on the one row rule, the Viewer's Info on `Popover`, Screenshot's colours on `SwatchRow` (2026-12-12, K1, K6, K12); the Viewer's toolbar spaced as the others (2027-01-01, VQ-012); an opaque memo asks for no blur behind it (VQ-062, 2027-01-02); Activity's page follows the keyboard, its rings whole (VQ-074, VQ-075, 2027-01-02) | 5.13: the shared symbol set (Memos' papers from the palette and Activity's three views and summary band done, 2026-12-10) |
| Grassfield.Ui and tokens | Corners by role, token references (2026-12-09); one pixel grid, `PixelGrid`, with the window's ratio, adopted by the shared controls, the shell and the apps, `tst_pixelgrid` at 1, 1.25 and 2 and `tests/ci/pixel_grid.py` (2026-12-12, ADR-0073, C2, K10); app menus open without a selected row unless from the keyboard, hit targets at least 24 px, the concentric plates of Settings' groups, Glance's close on `CloseGlyph` (2026-12-12, K4, K9, K13, K15); the Popover's body and tail one shape, no row tinted twice (P11), the fields, the toolbar group and rows, the alert and the sheet on device pixels with a `tst_pixelgrid` scene each (P9); one component per role, part 1 (2026-12-12): `SidebarRow`, the one selection rule of sidebars and lists (K1), the floating popovers on `Popover` (K6), the hand-made fields on `TextField`, `SearchField` and `PasswordField` (K5), the overlay's alerts on `AlertFrame` (K7), the grids' keyboard selection on `SelectionRing` (K11), one swatch form, `Swatch` (K12), the off-scale hovers on the hover role (K2), locked by `tests/ci/components.py`; not seen on screen; one button per role, the hand-made buttons on `Button` and `ToolButton` with `tests/ci/buttons.py`, two icon-button sizes (28/20 and 24/16), `StateMessage` for the twelve hand-made states and its Highlands scene for the empty Feed, an empty folder, no search result and the first memo (2026-12-12, K3, K8, K14, Q-55; scenes unverified on Hyprland, each awaiting D1c); the dew rim ends in the corner (2027-01-01, VQ-002); the password field's placeholder as the other fields' (2027-01-01, VQ-003); one margin for every sidebar, `sidebar.inset` (2027-01-01, VQ-013); a toolbar's search field pales with its window (2027-01-01, VQ-027); a text with several French names its file, so that it no longer depends on what was clicked (2027-01-01, VQ-036); a hidden password's dots half a dot apart, in every field and on the boot screen (VQ-044, 2027-01-01); every alert's symbol starts on the line of its title and text, one component, `AlertSymbol` (VQ-059, 2027-01-02); what takes the keyboard comes into view, one shared `FocusInView` (VQ-074, 2027-01-02); the room of the ring, `PixelGrid.ringRoom` (VQ-075, 2027-01-02) | T3, T4, 5.14 (lot B: spacing, opacity and type scales; shared components); typography (2026-12-12, T6, T7, T11, T12): every wrapping text on its role's line height (`line_heights.py`), Fraunces and the families held (`type_roles.py`), the menus and the last fixed sizes under Text Size, no computed colour left in QML; the R12 surfaces' 29 wrapping texts on their role's line height, the lock's date on the scale (26, Inter Display), its initials in the display cut and its fades on `motion.normal` (2026-12-12, R12 review pull request, T6, T7, M11; awaiting that review, not seen on screen); `radius.dialog` retired, system prompts on `AlertFrame` (R12 review pending); scales referenced, SelectionRing, SectionHeader, Popover (2026-12-10); SectionHeader adopted in Settings, Quick Settings, Files and the Store (left: Files' Group By headers, Search's group headers, Emoji categories); In Progress on Popover with its tail; the sound and layout menus stay menus |
| Icons | Fallback tile, Appearance symbol (2026-12-09); symbols at the optical sizes 16 and 20 only (Q-49), the bar's overflow and Files' path and server buttons on shared symbols (2026-12-12, T1, T2); one chevron in two sizes, symbols that follow Text Size, Files' places on the set (2026-12-12, T2, T3); the tiles of the thirteen apps at one size (2027-01-01, VQ-001) | 5.15 (owner decision 1); the Text Size growth of symbols unverified on a session at 1.3 |
| Motion, system-wide | One scale and one set of curves, alert entrance, hover fades (2026-12-09); (2026-12-09); the blur switches in mid-fade (Q-47), light and dark in one frame, Auto on the minute, icons and pictures kept while they reload, the Dock's launch line settles, one scroll end (2026-12-12, C3, M1, M2, M4, M5, M7, M9, M10); (2026-12-09); one hover rule, at once and a fade out (Q-46), on the shared controls, the capsule, the Dock's veil and 16 hand-drawn hover fills (2026-12-12, D1, K2; the "hover fades" of 2026-12-09 had left 20 fills without a fade, D2) ; Quick Settings' heights glide and its lists hold under the pointer, the icons of Apps, the Switcher and Search decoded ahead, one tooltip delay, submenu aim, type to select, the drop ring on every target, a sheet closed on its way leaving from where it is, `tests/ci/retarget.py` and `drop_rings.py` (2026-12-12, finish plan J5: M6, M8, Q-56, Q-57) | T5: the apps' alerts' 96 % entrance, the Dock's dissolve, the Overview's stagger with the plugin, the grain during a sheet's slide; J5's items unverified in the session (heights, submenu aim, the first openings after login, P3s' desktop switch, Sprout and resize scenarios not yet in the harness) |
| Third-party apps | GTK 3, GTK 4, libadwaita, Qt and KDE (colour scheme, live) verified on Xvfb in light, dark and HC; window-*-symbolic in the icon theme (2026-12-10); the window on `windowBackground`, cards on `groupFill` (Q-48), Increase Contrast keeps the grounds, GTK 4 and libadwaita select in `inactiveSelection` in a window in the background (2026-12-12, C4, A1 to A3); thin marks in `accentLine`, libadwaita's accent text, Increase Contrast in the Qt palette (2026-12-29, GF-RQ-103, 104, 107); the selected row, the selected text and every other blue of GTK's sheets in the accent (January 2027, VQ-041); the switch, check box, radio button, slider, progress and level bars, scroll bar and tooltip in Grassfield's shapes in GTK 3, GTK 4 and libadwaita, Increase Contrast included (2027-01-02); buttons, fields, menus, tabs, header bars, sidebars, tables, the calendar, messages, toasts and banners too, looked at in GNOME Files, Text Editor, Calculator and the toolkits' own demos (2027-01-02, Q-196); Flatpak apps of GTK 3, GTK 4 and libadwaita (Meld, Volume Control, Calculator) in light, dark and Increase Contrast on a headless Sway (2027-01-02, ADR-0130); every control of Qt 6 Widgets apps and of KDE's in Grassfield's shapes, at 1, 1.25 and 2 and right to left, looked at in KWrite and qBittorrent (2027-01-02, ADR-0129) | Not yet on Hyprland, nor at 1.25 for GTK; KDE's QML apps draw their menus, tool tips, combo box lists, switches, group boxes and rows themselves, in our colours and KDE's shapes; Flatpak apps on a GTK 4 older than 4.20, and Qt and KDE ones, keep the toolkit's look; Flatpak not yet seen on Hyprland; outside a header bar a button keeps the toolkit's 34 px; browsers' title buttons not checked; Firefox not run (the owner checks it on the second machine). Qt 5 is out of reach: no plugin, its apps keep Qt 5's own look, and the portal's panels only with Qt 5's own portal theme (ADR-0054, amendment of 2026-12-29) |
| Cursors | One family, horizon-arc busy form, still twin, dconf + portal for GTK/Flatpak (2026-12-10) | Rendering in a live Hyprland session unverified |
| Portals: print sheet and Choose Application | Recomposed in Grassfield's forms (2026-12-10); the permission alert is its window, rounded and edged by Hyprland at radius.alert (2026-12-12, O4); every panel's row of buttons ends with its action, the phone's camera included (2027-01-01, VQ-037); the print sheet's lists fit their fields in French (2027-01-01, VQ-040); its words for a late sheet beside its buttons, and one width (VQ-080, 2027-01-02) | 10.4: Open/Save panels still on the opaque window; the sheet's Mist blur unverified on Hyprland; the sheet opened by the Viewer and Memos is not attached to their window (ADR-0072 decision 4) |
| Software Update | Recomposed, the run told in the pane, no terminal by itself (2026-12-10) | R12 review of the helper's Cancel and reason tokens; the tool setups still use the terminal sheet |
| Highland Mist, time of day (Q-52) | The tint and the elevation shadows follow the wallpaper's phases on the outputs that show the artwork with phases, gated by Increase Contrast, Reduce Transparency and the Opaque level, gliding with the wallpaper (2026-12-12, ADR-0075, section 4.5); A2 and D1a checked on every phase tint | Captures at dawn, evening and night in light and dark (`qs ipc call wallpaper phase <name>` in the nested session); the plugin's tiling preview, the lock and the login screen keep the day tint (ADR-0075 decisions 7 and 8, R12 follow-up) |
| Session continuity (boot, login, session, lock) | One ground from Plymouth to the desktop, held by `tests/unit/tst_sessionexit.qml` (the boot theme, the login screen's compositor and windows, the default artwork, the session's compositor, the lock's fallbacks; 2026-12-12, finish plan J6) | R12 follow-ups (ADR-0075 PR): the lock surface's colour is black until its screen is known; the login screen always shows the evening artwork and fades to nothing before the session; the lock's and the login screen's Mist keep the day tint. The DRM hand-off between the login screen and the session is not verified (no compositor) |
| Login, boot and install | SDDM dropped, greetd account picker, written errors, Plymouth from tokens, installer French (2026-12-10); the login screen's text in grey, as the session's (VQ-045, 2027-01-01); the boot theme seen drawn by Plymouth in the virtual machine, its busy arc shown (VQ-043, 2027-01-01) | R12 review; greeter_nested and lock_palette_render need a compositor (not run) |
| Horizon line and Sprout (Q-53, Q-54) | The horizon line is every progress and wait (2026-12-12): `HorizonProgress` and `HorizonPager` in Grassfield.Ui, the progress bar, the slider's track, the Dock's tile progress with its percentage, the Store's page loading under its toolbar, the Apps panel's pages as dashes, Files' spring-loaded targets; menus, status menus, Now Playing, the Dock's menus and folder panels and the tiling popover sprout from their source, a fade without one, a short fade under Reduce Motion (`SproutScale`, `SproutPath`); `tst_horizonprogress` at 1, 1.25 and 2, `tst_sprout`, `tst_popupkinds` | Captures on Hyprland at 1 and 1.25, light and dark (nested pass not run); the window opened from a Dock tile grows from it (ADR-0078; seen on Hyprland in slow motion, 2027-01-02); the desktop's folders open in Files, a window, which does not grow from its icon yet; the Dock's line over a busy icon unverified; the Store's empty catalogue keeps its spinner beside the line |
| Typeface and symbols | Seen in light and dark, in English and French, at 1 and 1.25 (2027-01-01, `docs/testing/ui-audit-2027-01.md`) | The screens of a real computer; R12 |
| José | Seen in light and dark without blur (2027-01-01); the welcome is gone before the conversation comes (VQ-069, 2027-01-02); what takes the keyboard comes into view (VQ-074, 2027-01-02) | A whole exchange in a session, unverified |
| Passwords, Messages, Phone | Passwords seen in light and dark; the one sidebar margin (2027-01-01, VQ-013); the question of a passkey in the person's appearance, accent, contrast and text size (VQ-049, 2027-01-02); a conversation opens on its last message, whole (VQ-051, 2027-01-02); the newest message is whole in every frame (VQ-072, 2027-01-02); Passwords' details follow the keyboard (VQ-074, 2027-01-02); the ring whole in Messages' conversation and in the import's plan (VQ-075, 2027-01-02) | Messages and Phone seen with a simulated phone, never a real one |
