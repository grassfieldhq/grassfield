# ADR-0079: Custom layouts, layouts during a drag, and the built-in tools

Status: Proposed (the scope is decided by the owner, Q-73 to Q-75; the design below is the integrator's and waits for the owner's
review) · Date: 2026-12-25 · Decider: owner (scope), integrator (design) · Related: cahier des charges § 6.14, § 10, § 12 and
§ 13 (Q-73 to Q-75), ADR-0068 (the direction and its release rule D-9, amended here), ADR-0036 (window tiling, amended here),
ADR-0007 (the plugin contract), ADR-0020 (settings), ADR-0066 (capture), ADR-0067 (the palette), ADR-0070 (named desktops),
`docs/specs/tiling.md` (TL36 to TL41) · Number: 0078 (the next free number after ADR-0077)

**Security-sensitive in part (R12).** Stay Awake (section 3.4) keeps the idle lock from engaging, and editable shortcuts
(section 6) write a file the compositor's configuration reads. Both need the dedicated security review before they ship.

Lots 8 to 12 are built on the branch of 2026-12-25; the specs named below say what each one does and what is still to be checked on a
real compositor. "To read" and "not verified" below are the words of the design, before the code.

## Context

**Owner request (2026-12-25).** Bring the functions of Microsoft PowerToys and the advanced window layouts of Windows into
Grassfield, « intégré au système, pas comme app externe ». The owner's answers of the same day:

| N° | Question | Answer |
|---|---|---|
| Q-73 | Before or after the 1.0? | « Avant 1.0 » (the integrator had recommended 1.1) |
| Q-74 | Reopen the zone editor and the layouts during a drag? | « Oui » |
| Q-75 | Leave out the five tools listed as out of place? | « Écarter ce que tu as demandé d'écarter » |

**What Q-74 reopens.** ADR-0036 refused two things. The layout bar during a drag (T1b, owner, 2026-10-27; `tiling.md` TL31) was
not taken because « the menu bar keeps its macOS role ». The custom zone editor (W30) was « outside both references' core ». Both
reasons measure Grassfield against another system, which ADR-0068 abolished five weeks later. The habit at stake (put a window
where I want it) is kept by either answer, so the question is open again, and the owner answers yes.

**What is already built.** The list of utilities is Microsoft's own
(<https://learn.microsoft.com/en-us/windows/powertoys/>, read on 2026-12-25: 31 of them). Read against `main` 72387083:

| State | Utilities |
|---|---|
| Built (8) | PowerToys Run and Command Palette (Search), Peek (Glance), File Explorer add-ons (Files' preview pane), Text Extractor (Capture Text), Grab And Move (Super+drag), Window Hopper (Super and the key above Tab), Light Switch (Automatic appearance, fixed hours) |
| Partly built (6) | FancyZones (ADR-0036: layouts, suggestions, groups, shared edge; no custom zones), PowerRename (Files' Rename: replace, add, format; no patterns), Advanced Paste (plain text only), Power Display (brightness only, ADR-0045 OC-4), Shortcut Guide (a read-only sheet in Settings), ZoomIt (zoom and recording; no drawing on the screen) |
| Not built (12) | Always On Top, Awake, Color Picker (inside the capture editor only), Screen Ruler, Image Resizer, New+, File Locksmith, Mouse utilities, Workspaces, Crop And Lock, Keyboard Manager, Quick Accent |
| Left out (5, Q-75) | Registry Preview, Hosts File Editor, Environment Variables, Command Not Found, Mouse Without Borders |

## Decision

### 1. One rule for every tool: it lives where one looks for it

There is no "tools" app, no tools page and no new background service. A function goes to the surface that already owns its
subject: windows to the capsule's menu, the Window menu and Settings › Windows; files to Files; pixels to Capture; text to
Search; the machine's state to Quick Settings; keys to Settings › Keyboard. Every one is also a command of Search (ADR-0067).

- No new dependency, language, daemon or top-level directory. A tool that cannot be built without one is left out. (As built:
  Settings links libxkbcommon, which hyprland and qt6-base already need, to name a letter as Hyprland finds it, § 6; nothing more is
  installed.)
- No product or feature name of Microsoft in a visible string: `tests/ci/ui_names.py` gains the distinctive ones (PowerToys,
  FancyZones, Snap Layouts, Snap Assist, PowerRename, ZoomIt, Crop And Lock, Mouse Without Borders) in lot 8.
- "As Windows does" is no more a reason than "as macOS does" (`CLAUDE.md` section 2). The cahier's non-goal « devenir un clone de
  Windows » (§ 10) stands: the habit is taken, the form is Grassfield's.
- Each tool is refused while the session is locked, as every surface is (`SessionState.refuses`), and hidden, never greyed
  without a reason, when what it needs is missing (the compositor plugin first).

### 2. Layouts (lot 8)

**2.1 The person's own layouts.** The catalogue is compiled into the plugin and the shell from `tokens.json` (`tiling.layout*`),
with at most 4 zones on a grid of twelfths (`kMaxZones`, `kZoneGrid`). It stays as the built-in part. A second part is added at
run time:

- At most **16 layouts** of 1 to **8 zones**. A zone is a rectangle in 1/120 of the work area (a twelfth is 10/120, so the
  built-in layouts are exact on it; thirds, quarters, fifths, sixths and eighths too).
- **Zones tile the work area: no overlap, no hole.** Shared edges (TL30), tile groups (TL29) and "the zone is free" (TL14) all rest
  on that. A free canvas of overlapping zones is therefore refused.
- The shell owns them, in `grassfield.json` under `windows.layouts`: a list of `{id, name, zones}` (`x-grassfield.settable: false`,
  like `desktops.names`). It sends the plugin the ids and the zones, never the names, through a new verb `layouts(json)` that
  replaces the whole set. The plugin trusts nothing: it checks the count, the bounds, the ids (`user-<n>`) and the tiling rule,
  and refuses the whole set on the first error, keeping the previous one.
- New feature `tiling-custom-layouts`. Without it (an older plugin) the shell shows the built-in layouts only.
- **A layout changed** places its windows again in their zones (the machinery of a margins change, TL2). **A layout removed**, or a
  zone that no longer exists, leaves its windows where they are and Free: removing a layout never moves a window.
- `arrange` takes up to 8 windows. The suggestions, the number keys, the Window menu and Search show the person's layouts beside
  the built-in ones.

**2.2 The Layout Editor.** A full-screen surface of the shell on the display being edited, because it draws the real zones on the
real work area. It opens from the capsule's layout menu, from Settings › Windows and from Search.

- One starts from a built-in layout or from one zone, then **splits** a zone (across or down), **merges** two neighbours whose union
  is a rectangle, or **moves a divider**. Nothing else is possible, so an invalid layout cannot be drawn.
- A divider stops on the halves, thirds and quarters of the work area and shows both sizes in per cent and in pixels.
- Everything works with the keyboard: Tab goes through zones and dividers, the arrows move a divider, each action has a key shown
  in the surface. Each zone and divider has an accessible name and its size (R-8.3, R-8.4).
- Undo, Duplicate, Rename, Remove, Reset. Nothing is written before Save. Esc asks only when something changed.
- A divider may not make a zone smaller than a minimum set by a token.

**2.3 A layout per display and per desktop.** One layout is *active* on each desktop. It is what the Shift drag shows and what a key
applies. `windows.activeLayouts` keeps, by display identity (ADR-0044's `DisplayRole.identity`, never a connector alone), the
display's layout, and by workspace id the desktop's own when it has one; the latter goes with its desktop, as its name does
(ADR-0070). Without a choice, the active layout is the first of the output class.

**2.4 Layouts during a drag.** Two gestures, each with its switch in Settings › Windows, both on:

- **Shift held during a move** shows the zones of the active layout on the display under the pointer; the release places the window
  in the lit zone. Near a boundary, both zones light up when their union is a rectangle, and the window takes both (`Placement`
  gains a set of zones). Alt keeps its meaning, the nearest half or quarter (TL18).
- **The Layout Strip**: when a dragged window comes near the top of the screen, a strip of Mist (the panel class) comes down under
  the menu bar with the layouts in miniature. Each zone is a target. The release places the window there, then the suggestions
  offer the rest (TL28). **The menu bar itself still fills the screen at once** (TL17, TL21): the strip hangs below it and never
  covers it. TL31 already describes how: the shell draws the strip and publishes its boxes, the plugin hit-tests them (as it does
  for the Plateaus) and posts the zone under the pointer, because a layer surface gets no pointer during a compositor drag.

The strip must not come down on a plain move across the top: it waits for the preview's delay (`tiling.previewDelay`). Under
Reduce Motion it fades in at most `motion.reducedMax`.

**2.5 Windows return with their display.** Today, when a display comes back, nothing moves (TL11, a known limitation). The tile
record now keeps the identity of the display the window left and its zone there. When that display returns, each window that is
still where the removal put it goes back to its zone; a window moved, tiled or closed since stays as it is. To read first: which
workspaces Hyprland 0.56 and 0.57 give back to a returning output by themselves. (Read in 0.56.2, 2026-12-25: all those of the output
that left, by its connector name. The return is therefore the desktop's, with its windows: docs/specs/tiling.md TL41.)

**2.6 Cost.** The shared edge resizes every window along it, up to 7 beside the dragged one with 8 zones. The gate of ADR-0036
(D34 final: 1 ms of plugin work per frame, 1.25 times Hyprland's own resize) applies unchanged and is measured with 8 windows. If
it fails, the handle is limited to 4 windows, not the layouts.

### 3. Everyday tools (lot 9)

**3.1 Files.**
- **Rename** gains a switch "Pattern" in Replace Text (a `QRegularExpression`, with captured groups in the replacement) and "Match
  Case". The preview shows every new name, not the first alone. A pattern that is invalid, or that passes the engine's match
  limit, renames nothing and says why.
- **Convert Images…** on a selection of pictures: PNG, JPEG or WebP, a size (per cent or longest side) and a quality. The
  originals are never replaced; the location and the camera's details are removed, with a switch to keep them. The pictures are
  decoded in a worker process, never in the window's. Qt's own image formats only, already a dependency.
- **New From Template ›** lists the files of the XDG templates folder. Choosing one copies it here and starts its renaming. An
  empty folder shows one row, Open Templates Folder.
- **Used By…** in Show Card, and offered when an eject or a removal fails because an item is in use: the person's own processes
  that hold the item open, read from `/proc`. Those of other accounts are not readable, and the sheet says so. Stopping one goes
  through Stop an App.

**3.2 Capture.** **Pick Color** and **Ruler** work on the frozen screen of ADR-0066 (slices A5 and A6: the frozen surface and its
loupe, whose helper side is built and whose shell side is not). They are therefore built after those two slices. Pick Color
copies the colour (hexadecimal, RGB, HSL, or `oklch()`); Ruler gives the distance in device and logical pixels, between edges
found in the frame. Windows with `no_screen_share` stay hidden from both.

**3.3 Search.** The Clipboard view's menu gains **Paste As ›**: One Line, Upper Case, Lower Case, Markdown (from formatted text),
Indented JSON. Pure functions, on the machine; nothing is sent anywhere (ADR-0067 D-net). An item the clipboard history refuses
to keep (passwords, PV-1) never reaches them.

**3.4 Quick Settings: Stay Awake.** For 30 minutes, 1 hour, 2 hours, or until it is turned off. The shell renews the lease that
applications' inhibitors already use (`idle inhibit <seconds>`, at most 150 s each, ADR-0041 S2), so a shell that dies lets the
idle lock come back by itself, and `shell/security/` does not change.
- It never blocks a lock the person asks for, nor the lock before sleep.
- While it is on, a menu bar item says so and turns it off.
- It ends with the session, when its time is over, on a manual lock, and on battery at the low battery warning.

**3.5 Settings › Displays.** Contrast and input source for external displays over DDC/CI, beside the brightness of ADR-0045 OC-4.
A change of input source asks first, since the picture leaves the screen. To read: whether Omarchy's command can do it, or
whether `ddcutil` must be called directly.

### 4. Windows (lot 10)

**4.1 Keep on Top.** A checked row in the Window menu and in the capsule's menu. Hyprland's `pin` is not it: a pinned window shows on
every desktop, and the plugin leaves pinned windows out of tiling, the Overview and the Plateaus. **Spike first**: the plugin keeps
the order itself, raising the kept windows again after each raise. A kept window is never above a full-screen window, a sheet or
the lock, and stays an ordinary window for everything else. If the spike shows a flash of the wrong order, the tool is dropped
from the 1.0 rather than shipped so.

**4.2 Live Miniature.** A small floating view of a window, or of a part of it chosen with a frame. **It shows; it does not take
clicks** for the window: Wayland gives no way to put a client's surface in another window and keep it interactive. A click brings
the window forward. At most 3 at once; they stop while locked, and `no_screen_share` windows are refused. P1 and P2 are measured
with 3 open.

**4.3 Mise en place** (working name). A named set of apps, each with its display, its desktop and its layout zone or frame, saved
from what is on screen and opened again from Search or the Overview.
- It keeps app ids and places. **Never** a title, a document, an address or a command line.
- Opening it reuses the windows already open, starts the missing apps through `Apps.launch` (ADR-0011), and places each window as it
  arrives. An app that brings no window in the given time is left aside and named in the Feed.
- It is not a session restore: nothing opens by itself at login.

### 5. Presentation (lot 11)

- **Find Pointer**: a shake of the pointer, or a key, closes a ring of the accent colour on it. Settings › Accessibility › Display. A
  still ring that fades under Reduce Motion.
- **Show Clicks** outside a recording too: the plugin capability of ADR-0066 (slices D1 and A11), with its limits: click positions
  only, never keys.
- **Draw on Screen**: pen, arrow, rectangle and highlighter over the live or the frozen screen, with the drawing code of the capture
  editor. Esc clears and leaves. Nothing is saved unless the person captures the screen.

### 6. Keyboard (lot 12)

- **Editable shortcuts.** The sheet of Settings › Keyboard stops being read-only. The person's chords go through the mechanism of
  ADR-0067 D-2 (a file of chords the configuration reads as data, never as code), which is not built yet and is built here. A
  chord already taken is refused and says by what. The keys that protect the person (Lock, Stop an App, stopping a recording) can
  gain a second chord and never lose their own.
- **Modifier keys** (swap Ctrl and Caps Lock, Alt and Super…) through the keyboard options of xkb, from a fixed list.
- **Shortcut Sheet**: one key shows the shortcuts of the system and, through the menu bridge, those of the app in front.
- **Accents**: the session already sets a Compose key (`config/hypr/grassfield/omarchy.lua`). The Keyboard page says which one and
  shows examples.

**Refused: anything that reads every keystroke.** Remapping any key to any other needs a daemon with access to the input devices,
and a menu of accents on a held key needs an input method between every app and its keyboard. Both would see passwords. The
owner's answer Q-1 of ADR-0067 (no keystroke is observed anywhere) stands.

### 7. Left out (Q-75)

| Tool | Reason |
|---|---|
| Registry Preview | No registry here. |
| Hosts File Editor | Root access to a system file for a rare need; a text editor does it. |
| Environment Variables | They belong to the session's and the shell's own files; a second editor would fight Omarchy's. |
| Command Not Found | The terminal's business, and Omarchy's. |
| Mouse Without Borders | A network service that types on the computer: the largest attack surface of the list. |

Also not taken, inside the tools above: overlapping zones, one layout across several displays, opening every new window in its
last zone (a window that moves by itself is a surprise), pointer wrap, pointer jump and crosshairs, any function that calls a
remote model.

### 8. Lots, gates and release

Q-73 puts lots 8 to 12 before the public 1.0. **ADR-0068 D-9 is amended**: the public 1.0 ships only with lots 0 to **12** merged,
D1a, D1b and D1c passed, and every existing gate still passing.

| Lot | Content | Sections | Depends on |
|---|---|---|---|
| 8 | Layouts, in four pull requests: 8a the plugin's catalogue at run time; 8b the editor and the active layout; 8c the Shift drag and the strip; 8d the return of a display | 2 | — |
| 9 | Everyday tools, one pull request per surface: Files, Capture, Search, Quick Settings (R12), Displays | 3 | Capture: ADR-0066 A5, A6 |
| 10 | Keep on Top (spike first), Live Miniature, Mise en place | 4 | Mise en place: 8a, 8b |
| 11 | Presentation | 5 | ADR-0066 D1, A11 |
| 12 | Keyboard (R12) | 6 | — |

- **D1b does not wait.** Its captures (the desktop, an app window, the Overview) show none of these surfaces, so the panel can run
  now. It is run again only if a lot changes one of them.
- **D1c gains an addendum**: the layout strip, the zones shown during a drag and the editor are where a likeness to Windows could
  be raised.
- Each lot passes D1a and A2 for its colours, and C1 to C3, P1 to P3 for the plugin and the shell. The soak (C1) gains the custom
  layouts and the drags of lot 8.
- If a tool of lots 9 to 12 holds the 1.0 back, moving it after the 1.0 is the owner's decision, tool by tool. Lot 8 is the heart of
  the request.

## Consequences

- The 1.0 comes later than the plan of ADR-0068, and the plugin, which was stable since the capsule, changes again: every nested
  scenario of `tests/compositor/tiling.sh` is run again.
- ADR-0007's table gains the verb `layouts`, the strip's messages and their features, in the pull requests that add them.
- `config/schema/grassfield.schema.json` gains `windows.layouts`, `windows.activeLayouts` and the switches of 2.4 (ADR-0020).
- The specs move with each lot: `tiling.md` (TL36 to TL41, planned there now), `files.md`, `capture-suite.md`, `clipboard.md`,
  `controlcenter.md`, `settings.md`, `overview.md`.
- `docs/design-system.md` section 12.23 gives the forms of the zones, the strip and the editor. Their tokens arrive with lot 8.

## Open questions (owner)

The owner launched the work on every lot on 2026-12-25 with both questions open and no objection to what is proposed here. The
names and the two gestures are therefore **taken as retained**, not confirmed in words: each can still be changed by an answer, a
name in one string and a gesture's default in one line of the schema.

1. **The names.** Proposed, in `docs/design-system.md` section 13: Layout Editor « Éditeur de dispositions », Layout Strip « Bandeau de
   dispositions », Keep on Top « Garder au premier plan », Live Miniature « Miniature vivante », Stay Awake « Rester éveillé »,
   Mise en place (the same word in both languages, or another one).
2. **The two gestures of 2.4 on by default?** This ADR says yes: hidden, they would not be found (R-7.5).
