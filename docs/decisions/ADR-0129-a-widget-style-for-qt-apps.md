# ADR-0129: a widget style for Qt Widgets and KDE apps

Status: Accepted (asked by the owner, Q-196 of 2 January 2027, an exception to Q-163) · Date: 2027-01-02 · Decider: owner (that third-party apps look like Grassfield's own, completely); the lead, by delegation, for the way ·
Amends: ADR-0054 (the platform theme now names a widget style; a file that says the style's name joins the session's own configuration) · Related: ADR-0068 (the direction), ADR-0073 (whole device pixels)

## Context

ADR-0054 gives a Qt app Grassfield's palette, fonts, text size and, for KDE apps, colour schemes, all live. Its amendment of 2026-12-10 left the widget style out: a Qt Widgets app drew with Qt's Fusion, and a KDE app with Breeze where Breeze is
installed. The colours were Grassfield's and every shape was somebody else's: a button with a border and a gradient, a groove under a round knob, arrows on a scroll bar, square tabs, a menu with a square highlight.
The GTK apps got the shapes of Grassfield.Ui's controls on the same day. Qt's and KDE's were the last large group of apps with none of them.

## Decision

1. **A Qt style of our own, keyed `grassfield`**, a small plugin next to the platform theme (`packaging/qt-platform-theme/style/`), installed in Qt's `styles` directory. It is a `QProxyStyle` over **Fusion**: it draws the controls itself, and what it does not
   draw (a wizard's page, the window of an MDI area) is Fusion's in Grassfield's palette. A control can therefore never be missing.
2. **The shapes are those of Grassfield.Ui**, control by control (the table below), and every size, radius, opacity and colour is a token: `ui/tools/gen-tokens.py` writes them to `style/QtStyleTokens.hpp`, `--check` compares the file, and
   `tests/ci/qt_style_tokens.py` fails on a colour, a size or an opacity written in the style's C++, and on a text or a mark under A2's contrasts on the window's, a group's or a sidebar's ground. The marks (the check, the dash, the chevrons) are the outlines of Grassfield Glyphs, written in the same header.
3. **The colours come from the palette the app gives the control**, not from the portal: the style asks nothing of anybody and keeps no state of the session. An app that colours one button, and a KDE colour scheme the user chose in an app, both hold. What a palette does not say
   (the accent's text colour, the horizon line's) is looked up in the accents by the palette's accent, and worked out by contrast for an accent that is not one of ours. Light or dark is read from the palette too.
   Increase Contrast and Reduce Motion are Qt's own hints, which the platform theme answers from the portal (Reduce Motion, `reduced-motion`, from Qt 6.12 on, the first that has the hint).
4. **The session names it in two places and sets it nowhere.** The platform theme answers `StyleNames` with `grassfield`, then `Fusion`: Qt takes the first one it finds. KDE's apps do not ask the theme: `KStyleManager` sets the style that the configuration names and Breeze
   where it names none. The session's configuration, `/usr/share/grassfield/xdg-config`, which `env-grassfield` puts in `XDG_CONFIG_DIRS` in a Grassfield session only, gets a `kdeglobals` of one key: `[KDE] widgetStyle=grassfield`.
   It is a system default below the user's own files: a style chosen in an app's Settings menu, the user's `~/.config/kdeglobals`, `-style` and `QT_STYLE_OVERRIDE` all win. No file of the user's is written.
5. **The focus ring is outside the control** (R-8.3), drawn by Qt's `QFocusFrame`, which exists for this: a widget of its own over the control and its surroundings, that takes no room, no click and no child event. The keyboard shows it, a click does not; a text field wears it whenever it is
   typed in, as `TextField` does. Where there is no widget to follow (KDE's QML apps, whose controls are pictures this style paints), the ring hugs the inside of the control; so it does in a control the application paints itself, which only asks the style for a focus
   rectangle, and on the current row of a view.
   A dial wears it round its knob.
6. **Only Qt's public API.** Qt promises binary compatibility within Qt 6 for it: unlike the platform theme, the style survives a minor release of Qt. It is still rebuilt with it, and Qt ignores a plugin made for a later Qt than the one that runs.

### What each control takes

| Control | From | In Qt |
|---|---|---|
| Push button | `Button` | 24 px at least, radius 6, the control fill without a border, the selection's fill for the default one while its window is active; a flat one shows its ground under the pointer only |
| Tool button | `ToolButton` | radius 6, nothing at rest, the hover and press inks, one and a half times the fill when it is on; an arrow for its menu is the chevron |
| Check box, radio button | `CheckBox`, `RadioButton` | 16 px, radius 3 or a circle, the edge when off, the selection's fill and the mark when on; the same box in lists, trees, menus and group boxes |
| Slider, dial, progress bar | `Slider`, `ProgressBar` | the horizon line (2 px) and its track, bent into an arc for a dial; a 20 by 16 px capsule for the knob; a passage of the line for a wait, the whole line under Reduce Motion |
| Scroll bar | `ScrollBar` | a 6 px thumb, no track, no arrows, in a lane of its own (a Qt app lays its content beside the bar) |
| Line edit, text edit, spin box | `TextField`, `SpinBox` | radius 6, the ground and edge of the appearance, chevrons for the steps |
| Combo box | `ComboBox` | a button with the double chevron at its end, its list a menu with a check at the one in use |
| Menu, menu bar | `MenuPopup`, `MenuItem` | radius 12, rows of 24 px, the accent's plate at radius 7, the shortcut in the secondary colour |
| Tabs | `SegmentedControl`, Files' tabs | a pill in a track; the capsules of Files for a document's tabs, the name of one that is not the current one in `textSecondary` |
| Lists, trees, headers | `SidebarRow`, Files' list | the plate at radius 7, the stripe, the chevron of a branch, a header without buttons |
| Tooltip, group box, tool bar, status bar, splitter, dock title | `Tooltip`, the design system's groups | a card with its edge; hairlines; no grip, no gradient |

## Chosen by delegation

| Question | Choice | Why |
|---|---|---|
| What the style stands on | `QProxyStyle` over Fusion | Fusion is in QtWidgets itself: always there, complete, without an asset. `QCommonStyle` draws a part of the controls only, and each of the others would be a hole |
| How large a control is | What its content needs, and the token at least | An app's window is laid out by its author with Fusion or Breeze. A button of 24 px stands where one of 25 stood; text that grew with Text Size is never cut |
| The height of a list's row | `files.listRowHeight` at least, and the text's where it is taller | As Files' list. Fusion gives a row its text and nothing more, and the rounded plate of a selection would touch the letters |
| Menus and tool tips | On `groupFill`, the ground of the GTK themes' popovers | A surface above the window is raised, and the Mist (R-5.2.1) needs a blur that an app's own window cannot ask for |
| A frame that touches the window's sides | No sides and no corners, a hairline where it meets a bar | A rounded frame in a square window leaves four holes |
| The corners of a menu and of a tooltip | A translucent window, its corners clear | Nothing behind the corner shows as a black square; no mask, whose edge is a staircase |
| The selected row of a window that is not active | `inactiveSelection` and the text colour | R-4.1.8, as in Grassfield's apps |
| Animations | None, but the wait of a progress bar | The state of a control shows within a frame; a fade for each would be a timer for each, in every app |
| Icons in the buttons of a dialog | None; the icons an app puts in its menus stay | Grassfield's buttons are words, and a menu's icons are the app author's choice |
| What is under the pointer after the window lost it | Nothing | Qt keeps the last control marked as hovered when a window opens over it; the control would stay lit |
| KDE's QML controls | The same drawing, on the app's palette; a button that KDE marks as highlighted is filled like a default one; a field of a spin box and a progress bar keep a height of their own | KDE's QML style hands a picture of the control to the same functions, with no widget and smaller boxes |
| What KDE's apps leave to the style | The names of a settings window's pages in the regular weight, and the width of a line for a splitter's asked outside a splitter | KDE writes those names in bold and lets the style take it back, and Dolphin makes the margins of its status text from that width: under Fusion the first is bold and the second cuts its text. Breeze answers the same |

## Rejected

- **Kvantum with a Grassfield theme**: one dependency more, for a theme drawn in SVG files that hold neither a token nor Increase Contrast, and one file for each accent and appearance.
- **Breeze in Grassfield's colours**: that is what KDE's apps had. The shapes are KDE's, and the style brings a dozen libraries of KDE to a session that has none.
- **A style sheet for the whole application**: it changes the metrics of what it does not name, switches off the palette, and an app that sets one of its own replaces it.
- **`QT_STYLE_OVERRIDE` in the session**: it wins over the user's choice in an app, it reaches the apps of another session started from this one, and Qt complains in each process that does not find the style.
- **Setting the style from the platform theme** (`QApplication::setStyle`): the theme is loaded in processes without QtWidgets, and the app's own choice would be undone.
- **A platform theme that calls itself `kde`**: KDE's style manager then leaves the style alone, and so would everything else that KDE's apps do for the other themes.
- **Writing `widgetStyle` in the user's `kdeglobals`**: the project writes no file of the user's, and that one is also a Plasma session's.

## Consequences

- **What does not follow.** An app that sets its own style (`QApplication::setStyle("breeze")`, or a style of its own as a few editors have), an app that paints its controls itself, one with a style sheet for a control (that control), and the apps in Flatpak: their Qt is the runtime's,
  which does not see `/usr/lib/qt6`. Qt 5 apps keep their own look (ADR-0054, amendment of 2026-12-29). KDE's QML apps draw their menus, tool tips, the list of a combo box, switches, group boxes and the rows of a list in QML of their own, in Grassfield's colours and KDE's shapes.
- **It is loaded in every Qt Widgets process of the session** and in no process of Grassfield's shell: `qs` is a `QGuiApplication` and makes no widget style; the shell, the lock screen and the login screen pin another platform theme as well. Grassfield's own apps that are a
  `QApplication` (Files, the portal's panels) load it too, and draw nothing with it: their controls are Grassfield.Ui's.
- **It fails to Fusion.** The plugin missing, unreadable or built for a later Qt: Qt passes to the next name without a word, and the app looks as it did before this decision. A KDE app then takes Breeze where it is installed, as it did too (`tests/integration/qt_controls.sh` C and K).
- **The platform theme changes in two more ways.** It answers the fonts of single widget classes only where they differ from the application's: Qt Widgets keeps those of the start for the whole life of an app, so the labels and buttons of a real app did not follow Text Size (AP6b). And menus and tool
  tips get a palette of their own, on `groupFill`; the KDE colour schemes' tool tips take the same ground.
- One more plugin is rebuilt when Arch's Qt changes, in the same CMake project and with the same hold.
- The privacy documents do not change: nothing is read, kept or sent.
