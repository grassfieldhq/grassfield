# Command palette spec (plan) · shell-engineer, platform-engineer, security-engineer · ADR-0067 (Proposed)

Status: design and plan only. Nothing here is built. Owner request of 2026-11-23: a command palette "as Raycast does, with all
its features and further if possible". Base: the integration head 8398b59a. Architecture and owner decisions:
docs/decisions/ADR-0067-command-palette.md. Today's Search is specified in docs/specs/search.md and the clipboard history in
docs/specs/clipboard.md (ADR-0034). This file does not change them; it adds the next layers on top, and names each place where
a slice must amend them.

Re-scoped by ADR-0068 (2026-12-02; ADR-0067 "Re-scope under ADR-0068"): the structure is free and the look is Grassfield's (Mist overlay class, headers in the headline role, the lexicon of `docs/design-system.md` § 13); the scope, privacy and confinement below are unchanged. The model sentence that follows is kept as history.

Lot 5 (2026-12-02; ADR-0067 "Amendment: the appearance, lot 5"): the look of Search is Grassfield's: the field takes the search field's corner (26), each group of results opens under its header in 13/600, and the visible words follow the lexicon (Best Result, Recents; the toggles of B7 and B10 say **Quiet**: "Turn Quiet On", "Quiet for 1 Hour", "Quiet Until Tomorrow", "do not disturb" kept as a keyword; the Settings pages Focus and Software Update are listed as Calm and Updates). The scope below is unchanged; where it still names "Do Not Disturb" or "Top Hit", read Quiet and Best Result. "Quick Keys" and "Text Replacements" are not shown yet; their names are an owner decision (proposed: Short Names, Snippets).

Model (owner, 2026-11-23, superseded in its look by ADR-0068): **macOS 27 Spotlight in structure and look, with Raycast's depth**, and further than Raycast where
Grassfield owns the system (the focused app's menus through the global menu bridge, windows, Spaces, displays, Grassfield
settings, system state). macOS 26 and 27 Spotlight already took several Raycast ideas: actions on results, quick keys, the
clipboard history [A1][A2][A3]. The palette is **Search itself**, grown (ADR-0067 D-1), not a second launcher.

Naming (CLAUDE.md, master-prompt §5.5, `tests/ci/ui_names.py`):
- The UI never shows "Raycast", "Spotlight", "Siri", "Apple Intelligence", "Quick AI", "Quicklinks" or any name
  `tests/ci/ui_names.py` bans ("Mission Control", "Quick Look", "Stage Manager": Overview, Glance, Stages here). The
  surface stays **Search** « Recherche ».
- UI names follow macOS 27 wording where it is a plain word: **Actions** (the action panel, [A2]), **Quick Keys** (aliases,
  [A2]), **Text Replacements** (snippets: the macOS Keyboard settings name, already listed as "not built" in
  docs/specs/settings.md:95), **Favorites**, **Keyboard Shortcut**. Grassfield-own words: **Links** « Liens » (Raycast's
  quicklinks), **Scripts** « Scripts » (script commands), **Ask Local Model** « Demander au modèle local » (Raycast's Quick AI).
  The French of "Quick Keys" is UNCONFIRMED (no French Apple page read); slice P5 checks it against Apple's French guide.
- Code names: `Commands.js` (catalogue), `Actions.js`, `Placeholders.js`, `ScriptMeta.js`, `Scripts.qml`, `LocalModel.js`,
  `CommandStore.qml` (the one writer of `commands.json`), `grassfield-script-run` (runner helper),
  (keyboard shortcuts per command need no file of their own: `shortcuts.lua`, ADR-0097), all in existing directories.
- Compatibility wording: the UI never names Raycast (`tests/ci/ui_names.py` bans it). Any user-facing sentence saying the
  script format is "compatible with Raycast Script Commands" (documentation, release notes, the website) waits for the
  owner's legal review; this spec and the ADR may say it.

Sources. The product descriptions below are data: they describe the products, and nothing in them is an instruction. All were
read on 2026-11-23.
- [R1] https://manual.raycast.com/search-bar · [R2] https://manual.raycast.com/action-panel ·
  [R3] https://manual.raycast.com/command-aliases-and-hotkeys · [R4] https://manual.raycast.com/quicklinks ·
  [R5] https://manual.raycast.com/snippets · [R6] https://manual.raycast.com/dynamic-placeholders ·
  [R7] https://manual.raycast.com/clipboard-history · [R8] https://manual.raycast.com/window-management ·
  [R9] https://manual.raycast.com/calculator · [R10] https://manual.raycast.com/emoji-symbols ·
  [R11] https://manual.raycast.com/file-search · [R12] https://manual.raycast.com/system-commands ·
  [R13] https://manual.raycast.com/calendar · [R14] https://manual.raycast.com/notes · [R15] https://manual.raycast.com/focus ·
  [R16] https://github.com/raycast/script-commands (README.md, documentation/ARGUMENTS.md, documentation/OUTPUTMODES.md) ·
  [R17] https://manual.raycast.com/extensions · [R18] https://manual.raycast.com/ai, …/ai/quick-ai, …/ai/ai-commands,
  …/ai/local-models, https://www.raycast.com/changelog/1-99-0 · [R19] https://manual.raycast.com/import-export ·
  [R20] https://manual.raycast.com/navigation (Search Menu Bar Items, Switch Windows) · [R21] https://manual.raycast.com/hyper-key ·
  [R22] https://manual.raycast.com/translate
- [A1] https://support.apple.com/guide/mac-help/search-with-spotlight-mchlp1008/mac (the macOS 27 guide) ·
  [A2] https://support.apple.com/guide/mac-help/take-actions-and-shortcuts-in-spotlight-mchl4953dfeb/27/mac/27 ·
  [A3] https://support.apple.com/guide/mac-help/search-your-clipboard-history-mchl40d5b86b/26/mac/26 ·
  [A4] https://support.apple.com/en-us/102650 (Mac keyboard shortcuts)
- [P1] PRESS, not Apple: https://www.macrumors.com/how-to/do-more-with-spotlight-in-macos-tahoe/ (⌘1 to ⌘4 browse views, `/`
  kind filters, clipboard retention choices).

Not found in these sources, so marked UNCONFIRMED where used: a Raycast fallback-commands page (manual.raycast.com/
fallback-commands answered 404; Settings > Launcher > Fallback Commands is named in …/ai/quick-ai), Raycast's colour picker,
compact mode, deeplinks, Quit Applications, Kill Process, Search Screenshots, Dictionary, reminders, timers, store review;
clipboard encryption; Spotlight menu-item search, dictionary source, web suggestions and the ⌘1/⌘2/⌘4 keys on an Apple page
(only ⌘3 is on [A2]). The Script Commands README names no languages besides Bash.

## 1. Inventory: what Grassfield's Search did before the palette (8398b59a, November 2026)

The commands are now a registry (`Commands.js`, `BuiltinCommands.js`), and the pages of Settings come from `SearchIndex.js` in
Grassfield.Ui (docs/specs/search.md); the line numbers below are those of that commit.

### 1.1 Components

| Part | Where | What it does |
|---|---|---|
| Search controller | `shell/search/Search.qml` (1050 lines) | • State: `open`, `query`, groups, keyed rows (:34-:64), filter chips (:69-:75), the Clipboard view (:78-:94).<br>• Settings > Search switches (:157-:165), Delete Search History (`forgetHistory` :175).<br>• Providers in `compute()` :317-:430: calculator, conversion, apps (`Ranking.rank`), commands, Settings pages, documents (localsearch then plocate, `spawnSearch` :460, cancelled by sequence :470-:500), recent documents (`recently-used.xbel`, :923). Top Hit rule :361-:381.<br>• **Commands are five fixed rows** (`commandList` :281-:290: Lock Screen, Sleep, Restart, Shut Down, Log Out), run by `runCommand` :552-:571 through `SessionState.requestLock`, `Power` and `Popups.confirm` (`shell/services/Popups.qml:223`).<br>• `activate` :509-:545: one action per kind (open app, copy answer, run command, open Settings page, open or reveal file, paste clip). **No other action exists on a result.**<br>• Usage boost file `search-usage.json` (:879-:905; decay rules in search.md).<br>• IPC target `search` :978-:1049 (`toggle`, `clipboard`, `open`, `close`, `query`, `filter`, `status`). |
| Search surface | `shell/search/SearchPanel.qml` (1175 lines) | • Layer `grassfield-search`, Overlay, keyboard Exclusive while shown, `BackgroundEffect` blur region (:56-:63).<br>• Keys (:478-:538): ↑/↓, Tab/Shift+Tab between groups, Return opens, **Ctrl+Return reveals** (⌘↩ is Super+Return, bound to Terminal: `config/hypr/grassfield/bindings.lua:248`), Esc clears then closes; ⌘4 opens the Clipboard view.<br>• Row menu (secondary click, Menu key, Shift+F10) and More menu (:236-:330, :1140-:1170) exist **for clipboard rows only** (`rowMenuModel` returns nothing for other kinds, :237).<br>• Preview pane beside the results (clipboard items). |
| Pure logic | `shell/search/Ranking.js` (494: `textScore` :87, `rank` :210, usage :228-:260, `rankFiles` :479), `Calc.js` (233: own tokenizer and parser, `answer` :225, no eval), `Units.js` (131: `answer` :113; length, mass, temperature, data sizes; no currency), `Numbers.js`, `Files.js`, `Filters.js` (chips), `KeyedRows.js`, `SettingsPages.js` (`match` :40), `ClipboardView.js` (`keyAction` :74, `opensView` :119, `menuIds` :135) | Unit tests: `tests/unit/tst_search{calc,units,ranking,filters,rows,settings}.qml`, `tst_clipboard.qml`, `tst_settingssearch.qml`; shell tests `tests/shell/search_chips`, `search_clipboard`, `search_locale`. |
| Clipboard history | `shell/services/Clipboard.qml` (IPC :644; `paste` :494, `pasteOwned` :516), `apps/clipboard-helper/` | ADR-0034: native ext-data-control helper, pins, retention, never records `x-kde-passwordManagerHint` copies (PV-1); **targeted paste**: one Hyprland Lua function checks the remembered window address and sends Ctrl+V (Ctrl+Shift+V in terminals), key up armed first (ADR-0034:196-:215, PV-14). The helper **never reads the primary selection** (ADR-0034:118). |
| Emoji & Characters (Q-25) | `shell/services/Emoji.qml` (IPC `emoji` :345), `EmojiLogic.js`, `shell/overlay/EmojiPanel.qml` | Ctrl+Super+Space popover; lends the glyph to the clipboard (`wl-copy --sensitive` without the clipboard helper) and pastes it with Ctrl+V (Ctrl+Shift+V in a terminal) through the clipboard history's paste request, or types it with `wtype` (docs/specs/clipboard.md ES-7). Opens at the pointer: the shell has no caret position. |
| In-process key requests | `shell/platform/shortcuts/Shortcuts.js:17-:41`, `Shortcuts.qml` | Key bindings reach shell IPC handlers in process (`gfkey/1 <target> <function> [args]` on socket2), with a fixed table of allowed requests and argument kinds (`word`: `^[A-Za-z][A-Za-z0-9-]{0,31}$`). `search: {toggle, clipboard, run}`, the last with the id of a command (`command`: `^[a-z][a-z0-9.-]{0,63}$`). |
| Key bindings | `config/hypr/grassfield/bindings.lua:251` (Super+Space), `:253` (Super+Ctrl+V), `:304` (XF86Search); `forwarding.lua:117` (Super+1…9 sent as Ctrl+1…9) | Hotkeys per command would be new binds here or in a generated file (ADR-0067 D-2). |
| Window commands | `shell/platform/Compositor.qml:1361-` IPC `windows`: `minimize`, `tile(place)`, `arrange(layout)`, `tilePopover`, `nextOutput(direction)`, `hide`, `showDesktop`, `cycleApp` | The tiling places and layouts of docs/specs/tiling.md (TL4, TL23); the plugin verbs `tile`, `arrange`, `move_to` (tiling.md:695-:711). |
| Global menus | `shell/platform/MenuBridge.qml` (`items` :57, `menus` :61, `aboutToShow(dbusId)` :144, `activate(dbusId, keyboardHeld)` :157); `bridges/menu-bridge/` (menu/1 protocol, docs/specs/menu-bridge.md:307-) | The focused window's DBusMenu tree, submenus filled on about-to-show. T0 apps (no exported menu) have none. No menu-item search and no Help-menu search exist (docs/specs/menubar.md:80 lists the T0 Help menu as missing). |
| System services the commands can call | `shell/services/`: `Power.qml`, `SessionState.qml`, `Trash.qml` (`open` :34, `emptyNow` :40), `NightShift.qml` (`setOn` :27), `Rfkill.qml` (`setBlocked` :37), `BluetoothState.qml`, `Connectivity.qml`, `Battery.qml`, `Audio.qml`, `Brightness.qml`, `Media.qml`, `Settings.qml` (`notificationsDnd`, `dark`, `reduceMotion`, `dockAutohide`, `windowsStages`…), `SettingsApp.qml` (`openSection`), `Apps.qml` (`launch`, `openDetached`), `CaptureState.qml`; `shell/overlay/ForceQuitPanel.qml`; `shell/platform/Displays.qml`, `QuickLook.js` (Glance) | The functions Control Center, the menu bar and the keys already call. |
| Terminal | `apps/terminal/` (docs/specs/terminal.md, ADR-0102) | The session's default terminal. Its own actions are in its own palette (Ctrl+Shift+P); `grassfield-terminal` opens a window, `--drop-down` the drop-down terminal. |
| Memos | `apps/memos/` (docs/specs/memos.md, ADR-0051) | Desktop notes app (macOS 27's notes model). |
| Calendar | `shell/widgets/Calendar.js` | A month grid for the widget only. **No event store existed** on the system when this was written (no EDS, Akonadi or .ics reader); since ADR-0113 `grassfield-agenda` reads the calendars the person added in Settings (`docs/specs/agenda.md`). |
| Settings | `config/schema/grassfield.schema.json:1124` (`search.*`); Settings > Search (search.md:103-:112); Settings > Keyboard (settings.md:95: "Text Replacements" not built) | — |
| Tokens | `ui/tokens/tokens.json:644-` (`search.*`: capsule 520 wide, rows 63, selection fill) | — |

### 1.2 Tools on this machine (read-only checks, 2026-11-23)

| Tool | Present | Ships with | Use in this plan |
|---|---|---|---|
| systemd-run | yes | systemd | Script runner unit: limits, timeout, cleanup (ADR-0067 D-3). |
| bubblewrap 0.13.1 | yes | **grassfield-desktop `depends`** (packaging/arch/PKGBUILD:285; used by `packaging/session-bin/chromium:84`) | Script namespaces (network, hidden private stores). |
| hyprpicker | yes | Omarchy base (`omarchy-base.packages:64`) | Not used: Pick Colour is Grassfield's own (ADR-0079, `docs/specs/capture-suite.md` § 3.1). |
| wtype | yes | Omarchy base (:158) | Not used by the palette (the targeted paste is). |
| localsearch, plocate | yes | Omarchy base / optdepends (PKGBUILD:300-:301) | File results, unchanged. |
| tesseract | yes | Omarchy base | Not used by the palette. |
| ollama | **no** | — (Arch `extra`) | Detected at use time on loopback only (ADR-0067 D-4). |
| qalc (libqalculate), espanso, sdcv/dictd | **no** | — | Not used (new dependencies). |

### 1.3 Compositor
Nothing in this plan changes the compositor plugin: expansion while typing was removed by the owner's Q-1 answer
(2026-11-23, ADR-0067), so no keystroke is observed anywhere.

## 2. Feature matrix

**Effort:** S is one slice of at most a day; M is 2 to 3 slices; L is 4 or more slices, or a compositor or security gate.
"Slices" names the §4 slices that build the row. Several S rows may share one slice.

**Rules for every row:** nothing leaves the machine (D-net) unless the person chose the service that receives it (amended by
ADR-0094 D-2, not built yet); no command runs while the session is locked (Search already
refuses: `SessionState.refuses`); new private files are 0600 in a 0700 folder through `shell/services/write-private.sh`; no
text from a result, a script, a menu or a model is ever drawn as rich text (`Text.PlainText`, PV-8).

### 2.1 Root search, actions and navigation

| # | Feature [source] | Raycast | macOS 27 Spotlight | Grassfield today | Proposal | Effort | Security note | Deps | Slices |
|---|---|---|---|---|---|---|---|---|---|
| N1 | Root search over apps, files, commands, settings [R1] | yes | yes [A1] | yes (search.md) | Unchanged; the command catalogue (N2) feeds the Commands group. | — | — | — | — |
| N2 | Command catalogue (every built-in command one row, with keywords) [R1][R12] | yes | yes, Actions [A2] | 5 fixed rows (Search.qml:281) | `Commands.js`: a registry of ids, titles, keywords (en and fr), glyph, availability, argument schema, action list; providers plug in (system, windows, settings, scripts, links, snippets, menus). | M | Every `run` goes through the service function the UI already uses; no new IPC. | — | P1, P2 |
| N3 | Action panel: ⌘K, primary Return, more actions, shortcuts on actions [R2] | yes | yes: "select a result and press Tab" shows Quick Actions [A1] | none outside the Clipboard view | Tab (macOS 27) **and** ⌘K open **Actions** for the selected row: a glass list beside the row, typed filter, Return runs, Esc closes. Ctrl+Return stays the secondary action. Actions per kind in `Actions.js`. | M | Destructive actions marked, confirm where the UI already confirms. | N2 | P3a, P3b, P3c, P4 |
| N4 | Favorites, shown on an empty field, reorderable [R1] | yes | no (the empty field shows nothing, search.md:48) | none | **Favorites** row strip under the capsule when the field is empty and at least one favorite exists; macOS shows nothing otherwise, so nothing changes for a user with none. Add or remove from Actions. | S | — | N3 | P6 |
| N5 | Frecency ranking, Reset Ranking [R1] | yes | — | usage boost, decayed (search.md:51), Delete Search History | Extend the existing usage file to commands, links, snippets, scripts (`cmd:<id>`); "Reset Ranking" action per row. Menu items never recorded. | S | Menu labels can name documents: never stored. | N2 | P6 |
| N6 | Aliases (exact then prefix match) [R3] / quick keys [A2] | yes | yes (quick keys, suggested after one run [A2]) | none | **Quick Keys**: lowercase letters, digits, spaces; exact match puts the row first, prefix next (Raycast rule [R1]); "ft Ashley" passes the rest as the argument (macOS example [A2]). Suggested quick keys: not planned (macOS assigns them silently; a surprise binding is worse than none). | S | — | N2 | P5 |
| N7 | Global hotkey per command [R3] | yes | no | **Built** (ADR-0097, amendment of 2026-12-27) | **Keyboard Shortcut…** in the Actions of a command opens Settings › Keyboard on it, with the box that takes the keys: one recorder, one list and one file (`shortcuts.lua`) for every shortcut. The key runs the command by its id; section 3.10. | M | Only a command that has a line in that file runs; under the lock none does; scripts have no keys. | N2 | P7, P8a, P8b |
| N8 | Arguments on commands, filled inline [R16][R6] | yes (up to 3) | yes: "fill in its fields in the search field" [A2] | none | Argument chips inside the capsule after the title (macOS model), Tab between them, Return runs; types text, password (dots, never stored or logged), dropdown. | M | Password values: memory only, cleared on close. | N2 | P9, P10 |
| N9 | Navigation: Esc clears then closes, Backspace on empty goes back, pop to root after idle [R1] | yes | Esc returns from an action to search [A2] | Esc clears then closes; Backspace leaves the Clipboard view | Same stack model for detail views (script output, answers, AI): Esc or Backspace on empty pops one level. Pop to root: Search already forgets its query on close; nothing to add. | S | — | P11 | P11 |
| N10 | Detail view (long output, previews) [R16 fullOutput] | yes | preview pane (Quick Look [A1]) | the clipboard preview pane | One **detail pane** in the panel's right half (the clipboard preview's geometry, tokens `search.clipPreview*`): plain text, monospace option, ANSI colour subset, Copy, scroll. | M | ANSI parser strips everything but SGR colours; no links. | — | P11, P12 |
| N11 | Browse views ⌘1 Apps, ⌘2 Files, ⌘3 Actions, ⌘4 Clipboard [P1]; `/` kind filter [P1] | — | ⌘3 confirmed [A2]; others PRESS | ⌘4 (Clipboard), chips | ⌘1, ⌘2, ⌘3 select the matching chip view (forwarded Super+digit → Ctrl+digit, forwarding.lua:117). `/` filter: not planned (the chips already filter). | S | — | N2 | P13 |
| N12 | Fallback commands when nothing matches [R18 quick-ai] (page UNCONFIRMED) | yes | Return asks Siri AI [A1] | "No Results for …" | The no-results notice gains rows: **Search Files for "…"** (content search), **Ask Local Model** (when present, D-4), **Create Link / Text Replacement from "…"**. No web search (D-net). | S | — | P11 | P14 |
| N13 | Import / export settings (encrypted .rayconfig) [R19] | yes | no | none | **Export Commands…** and **Import…** in Settings > Search: one JSON file (quick keys, shortcuts, favorites, links, text replacements; no clipboard, no AI history, no script trust). Importing Raycast's documented snippet and quicklink JSON (R5, R4) maps fields; .rayconfig is encrypted and proprietary: not planned. | S | Imported links and snippets are data; imported scripts are never trusted (D-3). | X, T | E5 |
| N14 | Hyper key [R21] | yes | no | none | Not planned: Super is ⌘ in Grassfield; key remapping belongs to Settings > Keyboard. | — | — | — | — |
| N15 | Themes, compact mode (UNCONFIRMED) | yes | — | Grassfield appearance | Not planned: the palette follows Grassfield's appearance and glass. | — | — | — | — |
| N16 | Deeplinks / URL scheme (UNCONFIRMED) | yes | no | IPC `search` | Not planned beyond IPC (`search run <id>`, for the commands that have keys). | — | — | — | — |

### 2.2 Built-in commands (further than Raycast where Grassfield owns the system)

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Security note | Slices |
|---|---|---|---|---|---|---|---|---|
| B1 | System commands: Lock, Sleep, Sleep Displays, Restart, Shut Down, Log Out, Screen Saver, Toggle Appearance, Empty/Open Trash, Show Desktop, volume and media [R12] | yes | partly, as actions [A2] | 5 rows | All of them, through `Power`, `Trash.emptyNow` (asks, as Trash does), `Settings.dark`, `windows showDesktop`, `Audio`, `Media`, screen saver IPC. Eject All Disks, Toggle Hidden Files: not planned (no system-wide hidden-files state; Files owns it). | S | Empty Trash keeps its confirmation. | S1 |
| B2 | Quit All Apps, Quit All Except Frontmost, Restart Frontmost App, Hide Others [R12]; Force Quit; Kill Process (UNCONFIRMED) | yes | no | Force Quit panel | **Quit All Applications…** (asks, the Log Out dialog's list), **Hide Others**, **Force Quit…** opens the existing panel. Kill Process: through Activity Monitor (not a palette list). | S | Quit asks first. | S2 |
| B3 | Window management: halves, thirds, quarters, center, maximize, next display, custom layouts [R8] | yes | Window menu tiling | `windows tile/arrange/nextOutput` IPC | Every TL4 place, TL23 arrangement and layout, "Move to <display>", Minimize, Full Screen, for the window active when Search opened. Hidden (not offered) when the plugin lacks the feature (tiling.md degraded rules), as macOS Spotlight hides what it cannot do; an unavailable command is never listed. | S | Acts only on the remembered window address (FocusReturn), dropped if it closed. | S3 |
| B4 | Switch Windows (with minimize, close in ⌘K) [R20] | yes | no | Overview, switcher | **Windows** provider: open windows by title and app, Return focuses (un-minimizes), Actions: Close, Minimize, Move to Space, Move to display. | S | Titles never stored. | S4 |
| B5 | Search Menu Bar Items of the frontmost app [R20] | yes (needs Accessibility) | Help menu (⇧⌘? [A4]); its menu search UNCONFIRMED on Apple pages | none | **Menu items** group for the window Search opened over, from `MenuBridge` (what it holds, without a walk: M1 report); path "Edit › Find › Find Next", shortcut, toggle state; Return activates after focus returns. Also the T0 Help menu's search later (menubar.md:80). | M | Not stored, not logged, not in usage; only T1/T2 apps. **Done.** | M1, M2, M3 |
| B6 | Spaces and displays commands | Previous/Next Space [R8] | Mission Control keys | stages, overview | **Go to Space n**, **Move Window to Space n**, **New Space**, **Overview**, **Display Settings**, **Mirror Displays** (when two), **Use as Main Display**: through `Displays.qml` and the stages/overview IPC. | S | — | S5 |
| B7 | Grassfield settings toggles | Toggle Appearance, Bluetooth [R12] | Control Center | Control Center | **Wi-Fi**, **Bluetooth**, **Airplane Mode**, **Do Not Disturb** (with "for 1 hour", "until tomorrow"), **Night Light**, **Dark Mode**, **Reduce Motion**, **Reduce Transparency**, **Dock Hiding**, **Stages**, **Menu Bar Hiding**, **Microphone mute**: one row each reading its state ("Turn Wi-Fi Off"), through the Control Center functions. | M | Same functions as Control Center; no new privileges. | S6, S7 |
| B8 | System state answers | no | partly (calculator-like inline answers) | none | Inline answers: "battery" (charge, time left, health), "wifi" (network, local IP), "ip" (local addresses only, D-net), "disk" (free space per mount), "memory", "uptime", "version" (Grassfield, Omarchy, kernel), "displays". | S | No public IP (D-net). | S8 |
| B9 | Colour picker (UNCONFIRMED in [R*]) | UNCONFIRMED | Digital Color Meter (app) | none | **Pick Colour** and **Ruler**, the frozen screen's tools (ADR-0079 § 3.2; `docs/specs/capture-suite.md` § 3.1), in place of `hyprpicker`; the form copied (hexadecimal, RGB, HSL, `oklch()`) is chosen in the tool's bar. No history of colours. | S | Refused under the lock; not listed while a capture or a recording runs. | S9 |
| B10 | Focus sessions blocking apps and sites [R15] | yes | Focus modes | Do Not Disturb, menu bar Focus | **Do Not Disturb for…** (B7). App and site blocking: not planned (no site control without a proxy; app blocking would fight the user). | — | — | S6 |
| B11 | Timers, reminders; Hibernate; the trackpad; other cities (audit of 2026-12-25, A11-41) | UNCONFIRMED | Reminders app | **Built** (`BuiltinCommands.toolCommands`) | "timer 10 min", "rappel 15 h appeler Awa" answered as they are typed (`docs/specs/search.md`), **New Timer or Reminder** (the Feed's field), **Hibernate** (only where the computer can), **Turn Trackpad Off / On** (`docs/specs/shortcuts.md` KS10), **World Clock** (`docs/specs/menubar.md`) | S | Refused under the lock. | A11-41 |
| B11b | Tasks, the day in short, profiles, work groups (owner decision Q-174) | UNCONFIRMED | Reminders app | **Built** | "task call Ewa tomorrow", "tâche payer le loyer" answered as they are typed (`docs/specs/tasks.md`), **Your Day** (`docs/specs/day.md`), a row a profile and **Sort Windows by Work Group** (`docs/specs/profiles.md`) | S | Refused under the lock. | Q-174 |
| B11c | A wireless display (owner decision Q-174) | UNCONFIRMED | Displays settings | **Built** | **Connect a Wireless Display**, or **Disconnect the Wireless Display** with its name (`docs/specs/wireless-display.md`); found by cast, AirPlay, television, never by "display" alone | S | Refused under the lock. | Q-174 |
| B12 | Calendar, My Schedule, join meeting [R13] | yes | Calendar | month grid widget only | **Built** by Q-174: the calendars the person adds (`docs/specs/agenda.md`, ADR-0113), read in **Your Day**, with Join for a known meeting service. | — | — | — |
| B13 | Notes [R14] | yes | Notes, Quick Note | Memos app | **New Memo**, **Search Memos** (titles and first lines, read from Memos' store through its documented format, ADR-0051), opens the memo. | M | Memo text never stored by Search. | S11, S12 |
| B14 | Search Screenshots (UNCONFIRMED) | UNCONFIRMED | no | none | **Recent Captures** command once the capture suite's history exists (capture-suite.md H1, B15). | S | — | S13 |
| B15 | Translate [R22], Dictionary (UNCONFIRMED) | yes (Pro) | Dictionary in Spotlight [A1] | none | Translate: only through the local model (A3). Dictionary: not planned (no local dictionary installed; a new dependency). | — | — | — |
| B16 | Open Settings pages | — | yes | yes (search.md:80) | Unchanged; each page also gets Actions "Open", "Copy Link" not planned. | — | — | — |

**Built by S1, S3 and S6, and what is left (integrator decisions, 2026-11-23):**
- **Start Screen Saver** is built (`Saver.start()`, in process: Search signals, `shell.qml` connects it; no new IPC function). **Sleep Displays is not offered**: displays-off lives in the security idle module (`shell/security/idle`), so it is a separate security-engineer slice (a function the UI may call, then the command), outside S1.
- **Stay Awake** (lot 9, ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake"): `set.awake` turns it on until it is turned off,
  or off (its subtitle says until when); `set.awake.halfhour`, `set.awake.hour` and `set.awake.twohours` turn it on for that long,
  offered while it is off. Like every built-in command, nothing runs while the session is locked.
- **Calm for 1 hour / until tomorrow** (Do Not Disturb before lot 5; Calm, the one mode, since Q-42; the commands `set.calm`, `set.calm.hour`, `set.calm.tomorrow`; "quiet", "do not disturb" and "focus" stay keywords) keeps its deadline in `$stateDir/calm-until.json` (0600), read back at start; a deadline in the past turns Calm off, one in the future is re-armed (`shell/notifications/CalmMode.js`, tokens `notification.calmForMs`, `calmTomorrowHour` = 8, `calmCheckMs`). The deadline is not a settings key (no schema change); a settings key would let the Settings app show "until 3:00 PM" and is a follow-up if wanted.
- **Follow-up, window commands:** "Move to <display>" per named output (names as Settings > Displays gives them; today only Next and Previous Display), and the Layouts section's zones (Left Third, Middle Third, Right Third, the quarter columns: `placeInZone`, capability `tiling-layouts`). Neither is in S3.

### 2.3 Text: links, text replacements, clipboard, emoji

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Security note | Slices |
|---|---|---|---|---|---|---|---|---|
| T1 | Quicklinks with `{argument}` and "open with" [R4] | yes | no | none | **Links**: name, target, optional "Open With" app; placeholders (T4); a link with an argument shows the argument chip (N8). Opens only when the person picks it (owner decision Q-2). Targets from the ADR-0067 D-7 allowlist: http(s), mailto, an existing local path, an application. An http(s) or mailto target whose **resolved** value carries clipboard or selection data (also through a `{snippet}`) shows its full URL, percent-encoded and never elided, in the detail pane first, from every origin; a URL over 2 048 characters is refused; a second Return opens exactly the string shown. Create, edit, delete from Actions and Settings > Search > Links. Grassfield ships **no** web link and no web fallback (D-net). | M | `javascript:`, `data:`, `blob:`, custom scheme handlers and network file schemes refused at creation and at open; argv only. | T2, T3 |
| T2 | Snippets: search and insert [R5] | yes | Text Replacements (System Settings > Keyboard) | none (settings.md:95) | **Text Replacements**: name, keyword, text (≤ 65 536 characters as [R5]); searchable in Search, Return inserts into the window Search opened over through the ADR-0034 targeted paste, copied **not recorded** by the history; the previous clipboard comes back after the paste, or is cleared when it cannot be restored (ADR-0067 D-5); edited in Settings > Keyboard > Text Replacements (macOS location) and from Actions. | M | PV-14's rules; own-copy marker; the restore never reads a copy PV-1 forbids reading. | T4, T5, T11, E3 |
| T3 | Text expansion as you type (Immediately / After Delimiter, per-app exclusions) [R5] | yes | yes (Text Replacements in apps) | none | **Not planned: owner decision Q-1 (2026-11-23, « Non, depuis la palette »).** Text Replacements are inserted only by choosing them in Search (T2). Reason: expansion while typing needs the compositor to read what is typed in every app. | — | No keystroke observation anywhere. | — |
| T4 | Dynamic placeholders `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, `{uuid}`, `{cursor}`, `{argument}`, `{snippet}`, `{calculator}`, modifiers, offsets, format, locale [R6]; `{selection}`, `{browser-tab}` [R6] | yes | no | none | `Placeholders.js` (pure): every [R6] placeholder except `{selection}` (D-4: shown before use, later), `{browser-tab}` (no browser extension) and `{clipboard offset=n}` (reads the history: refused, the history stays in its view). `{cursor}`: the caret is moved back with Left keys after the paste (one per character after it). | M | `{clipboard}` reads the current clipboard only when the user runs the item. | T1 |
| T5 | Clipboard history: retention, pins, types, search, OCR search, disabled apps [R7] | yes | yes [A3] | yes (ADR-0034) | Deltas only: **Paste as Text Replacement…** action; images' text search: not planned (would store recognised text); a per-app ignore list: not planned (PV-1 already drops password managers' hinted copies; more is an owner privacy call, not asked now). | S | — | T9 |
| T6 | Emoji & Characters (Q-25) [R10] | yes | Character Viewer [A4] | panel (ES-1…ES-10) | Emoji rows in Search when the query is `:word` (macOS has none; Raycast has a command) inserting like the panel; skin tones: not planned (Omarchy's list has none). | S | Same insertion as ES-7. | T10 |

### 2.4 Calculator and conversions

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Security note | Slices |
|---|---|---|---|---|---|---|---|---|
| C1 | Math, percentages [R9] | yes | yes [A1] | yes (Calc.js, `%`) | Unchanged. "15% of 85" phrasing ([A1] example) added if missing. | S | No eval (search.md:49). | C1 |
| C2 | Units [R9] | yes | yes [A1] | length, mass, temperature, data | Add speed, area, volume, time durations, pressure, energy, angles, number bases (hex, bin). | S | — | C2 |
| C3 | Currency, crypto [R9] | yes | yes [A1] | excluded (S4) | **Not planned (D-net):** rates need the network. | — | — | — |
| C4 | Dates and time zones: "time in tokyo", date math [R9] | yes | UNCONFIRMED | none | "time in Tokyo", "15:00 Paris in Tokyo", "monday + 3 weeks", "days until 25 Dec", "2026-12-25 - today", in en and fr. Zones from the system tzdata through `QTimeZone` (the `TimeZones` singleton of `Grassfield.I18n`, ui API changelog), city names from `zone1970.tab`. | M | — | C3, C4 |
| C5 | Calculator history [R9] | yes (3 months) | no | none | Last 50 answers, a "Calculator History" row; private file, cleared by Delete Search History. | S | Results can hold amounts: 0600, cleared with history. | C5 |

### 2.5 Files

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Slices |
|---|---|---|---|---|---|---|---|
| F1 | File search, local index [R11] | yes | yes | yes (localsearch, plocate) | Unchanged. | — | — |
| F2 | Content search [R11] | optional | yes | localsearch content hits score 10 | Unchanged. | — | — |
| F3 | Actions on files: Open With, Show in Files, Copy Path, preview, Move to Trash, Open in Terminal [R2] | yes | Quick Actions, Quick Look [A1] | Open, reveal | All through Actions (N3); **Glance** (Grassfield's name for the preview, `QuickLook.js`); Move to Trash through `gio trash` (path checks as capture-suite A3). | S | P4 |
| F4 | .gitignore / .rayignore [R11] | yes | no | hidden segments excluded | Not planned (localsearch's own configuration). | — | — |

### 2.6 Extensibility

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Security note | Slices |
|---|---|---|---|---|---|---|---|---|
| X1 | Script Commands: metadata header `@raycast.*` in `#` or `//` comments; required `schemaVersion` (1), `title`, `mode`; optional `packageName`, `icon`, `iconDark`, `currentDirectoryPath`, `needsConfirmation`, `refreshTime`, `argument1..3`, `author`, `authorURL`, `description`, `platform` [R16] | yes | no (Shortcuts app) | none | **Scripts** (owner decision D-ext): the same header is read (and `@grassfield.*` as an alias prefix); files in the user's script folders; one row per script; `.template.` files skipped [R16]. Approval on every path; **confined by default** (no network, nothing of `/run`, no Wayland or X11, Landlock scopes on abstract sockets and signals, a read-only home with only its visible top-level entries writable, script folders read-only); per-script **Allow network** (owner decision Q-2) and **Allow access to my session**, both off by default (ADR-0067 D-3). Icons read only after approval, inside the script's folder, through `image-copy.py`. | L | Runs the user's own code: opus review of the runner, the profiles and the gate. | X1, X2, X3a, X3b, X3c, X3d, X7, X8, X9 |
| X2 | Output modes `fullOutput`, `compact`, `silent`, `inline` (+ `refreshTime` ≥ 10 s) [R16 OUTPUTMODES] | yes | — | — | fullOutput → detail pane (N10), streamed, ANSI SGR colours; compact → last line in the row's notice; silent → last line in a HUD after Search closes (the OSD); inline → first line as the row's subtitle, refreshed while Search is open, at most 5 inline scripts. Non-zero exit: failed, last line as the error [R16]. | M | Output capped (1 MiB, 2 000 lines), plain text. | X4, X5 |
| X3 | Arguments: `type` text, password, dropdown (`data` [{title, value}]), `placeholder`, `optional`, `percentEncoded`; at most 3; passed as `$1..$3` [R16 ARGUMENTS] | yes | — | — | N8's chips. Non-secret values as `$1..$3` (no shell); **password values on the script's stdin**, one per line in argument order, their `$n` empty. The one difference from Raycast: `/proc/<pid>/cmdline` is readable by every local user. | S | Secrets never in any argv, unit property, journal line or log. | X6 |
| X4 | `needsConfirmation` [R16] | yes | — | — | A confirmation before each run, from every origin (row, quick key, keyboard shortcut, IPC); an inline script that needs it is never refreshed by itself. Plus, always, a **first-run approval** for a new or changed file (ADR-0067 D-3). | S | — | X7, X9 |
| X5 | Extensions and Store (React/TypeScript API) [R17] | yes | — | — | **Not planned (owner decision D-ext):** no third-party code distribution or store. | — | — | — |
| X6 | AI Extensions, @-mentions, tools [R18] | yes | Siri actions | — | Not planned: a model never calls tools or runs commands (D-4). | — | — | — |

### 2.7 Local AI (owner decision D-net: local model only, opt-in by its presence)

**Amended by ADR-0094 (2026-12-26, owner decisions Q-77 to Q-82; what is built is in its table of slices).** The rows below stay the plan
for Ollama. Remote providers (Claude Code, then Codex) join the same row through `grassfield-ask`, off by default, with the
destination written on the row. An agent acting on the system is not part of Search: ADR-0094 D-4. The visible name is **Ask**
(« Demander »); "Ask Local Model" in the rows below reads Ask, with "On this computer" as its destination. **Say** (« Dire »,
D-10; `docs/specs/say.md`) is a second row: a local model picks actions in a closed list, Search shows them and Return runs them. Row X6 stays true:
the model returns names, it runs nothing.

| # | Feature [source] | Raycast | macOS 27 | Grassfield today | Proposal | Effort | Security note | Slices |
|---|---|---|---|---|---|---|---|---|
| A1 | Local models through Ollama [R18 local-models, changelog 1.99.0] | yes (also a remote Ollama host) | — | none | Detection of Ollama on **loopback only** (127.0.0.1 or ::1, port 11434), the listener's uid checked in `/proc/net/tcp(6)` (the user or the packaged `ollama` system account), proxies ignored (tested); remote hosts refused; models that run remotely through Ollama refused (spike A1: see "Spike A1" below). | S | ADR-0067 D-4 data rules; opus review. | A1 |
| A2 | Quick AI: question in the root search, Tab [R18 quick-ai] | yes (Pro) | Return sends the question to Siri AI [A1] | **Built** (A2, section 3.8) | **Ask** row at the end of the results (and the fallback, N12) when a model is present; Return on it streams the answer into the detail pane. It is never chosen for the person (section 3.8). Tab stays Actions (N3). | M | Sends only the typed text. | A2, A3 |
| A3 | AI Chat, continue a quick answer in a chat [R18] | yes | — | none | Follow-up questions in the same detail pane (a conversation), Actions: Copy Answer, Paste Answer, New Conversation. Kept in memory only unless "Keep conversations" is on (7 days, 0600). A separate chat window: not planned. | M | History off by default. | A4, A5 |
| A4 | AI Commands with `{selection}`, `{argument}`, output "Replace Selection" [R18 ai-commands] | yes | Writing Tools | none | Built-in prompts **Summarize**, **Improve Writing**, **Translate to…**, **Explain**, on `{clipboard}` or a typed argument; user-defined ones (name, prompt, placeholders). `{selection}` later and only through a visible "Selected text" chip showing what will be sent (D-4). Output: Copy or Paste (the targeted paste), never automatic. | M | Placeholders resolved only on the user's run; the exact text sent is visible. | A6, A7 |
| A5 | Model choice, settings | yes | — | — | Settings > Search > Local Model: on/off (on when present, owner), model, keep conversations, Clear. | S | — | E4 |

## 3. UX model (macOS 27 Spotlight structure, Raycast depth)

### 3.1 Entry points
- **Unchanged:** Super+Space and XF86Search open Search; Super+Ctrl+V opens the Clipboard view; Ctrl+Super+Space the Emoji &
  Symbols panel; the menu bar's search item.
- **New:** a Keyboard Shortcut per command (N7) opens nothing when the command needs no input: it runs (section 3.10).
- **Browse:** ⌘1 Applications, ⌘2 Documents, ⌘3 Actions (the commands view), ⌘4 Clipboard (P1 PRESS; ⌘3 [A2]).

### 3.2 Keyboard model

| Key | Action | Source |
|---|---|---|
| Type | query; a Quick Key match is first (N6) | [A2][R3] |
| ↑ ↓ | move the selection | search.md S6 |
| Return | primary action | [R2][A1] |
| Ctrl+Return | secondary action (reveal, today) — ⌘↩ is Super+Return, the Terminal key (`bindings.lua:248`) | search.md S6 |
| **Tab** | **Actions of the selected row** (macOS 27: "select a result and press Tab" [A1]). Changes search.md S6, where Tab moves between groups | [A1] |
| ⌘K (Super+K, unbound in bindings.lua; Ctrl+K as a fallback) | Actions (Raycast [R2]) | [R2] |
| Page Down / Page Up, Ctrl+↓ / Ctrl+↑ | next / previous group (was Tab) | delegated, ADR-0067 |
| Shift+Tab | focus ring to the last chip (reverse order; was past the first group) | search.md F2c |
| Esc | close Actions, else pop a detail view, else clear, else close | [R1][A2] |
| Backspace on an empty field | pop one level (detail, Clipboard view) | [R1], search.md |
| In argument chips: Tab / Shift+Tab | next / previous argument | [A2] "fill in its fields" |
| In Actions: type, ↑ ↓, Return, Esc; each action's own chord shown at the right (`MenuShortcut.label`) | [R2] |

Slice P3c proves in nested that Super+K reaches the Exclusive layer (no Grassfield or Omarchy bind takes it) before it is
listed; if it does not, ⌘K is not offered and Tab alone opens Actions.

Status (P3a to P3c): Tab opens Actions, Shift+Tab reaches the last chip, Page Down/Up and Ctrl+↓/↑ move between groups. ⌘K is coded
(`Actions.keyAction`, option `cmdK`, by symbol or by the K key's place) but **off**: `SearchPanel.qml` passes no option until the nested
proof; the Actions list names no ⌘K. Rows with Actions today: app, setting (Open), command (Run, plus the `actions` its registry
entry brings, destructive ones last), calculator (Copy), file and recent (Open, Show in Files); the clipboard rows keep the CB-8
menu. The kind-specific actions of P4 to P7 (Open With, Copy Path, Quit, favorites, quick keys, shortcut) arrive with their slices.

**Dictation** (ADR-0094 D-10, slice 2.6). Search opens with Super+Space, Dictation starts with Ctrl-Super-X, and the words come into the
field as if they were typed: nothing in Search listens. **Dictation never runs a result.** Voxtype can press Return after what it
typed (`auto_submit`, or a line's end in `append_text`), and that Return would run the first result unread. So Return does nothing in
the field and in the Actions while Voxtype says that it is transcribing or streaming, and `search.dictationRestMs` after; the person's
next Return works as usual. `shell/search/Dictation.qml` reads that in Voxtype's own state file (`$XDG_RUNTIME_DIR/voxtype/state`,
its default and Omarchy's), only while Search is open, and changes nothing in the tool or its settings. Hex, one of Omarchy 4.6's two other tools,
is written by Omarchy's own paste, with no Return. Known limits: Superwhisper, any other tool, or a Voxtype whose `state_file` is moved or disabled,
is not recognized, and a Return of its own acts like the person's.
Omarchy's default Voxtype model (`base.en`) hears English only: in a session in another language, Settings › Keyboard › Dictation says so and
leads to a model and a language that fit (`docs/specs/settings.md`).

### 3.3 Actions panel
- A glass list of the `menu` class (the PopupMenu used by the clipboard row menu, SearchPanel.qml:1165) anchored to the
  selected row's right side, with a filter field at its top when it has more than 7 actions (Raycast's searchable panel [R2];
  macOS 27 shows a short list).
- Order: the primary action first (with ↩), the secondary (with ⌃↩), then the kind's actions, a separator, then **Add to
  Favorites**, **Add Quick Key…**, **Keyboard Shortcut…**, **Reset Ranking**. Destructive ones last, in the destructive colour.
- Per kind (`Actions.js`): app (Open, Show in Files, Quit, Hide, Force Quit, New Window when the entry has the action, Open
  Desktop Actions), file (Open, Open With ›, Show in Files, Glance, Copy Path, Copy, Move to Trash), command (Run), window
  (Focus, Close, Minimize, Move to Space ›, Move to Display ›), link (Open, Open With ›, Copy URL, Edit, Delete), text
  replacement (Paste, Copy, Edit, Delete), script (Run, Show in Files, Edit Script, Allow Network…, Allow Access to My Session…, Forget Approval), calculator
  (Copy, Paste, Copy Expression), clipboard (unchanged: CB-8 menu), menu item (Choose), model answer (Copy, Paste, Ask
  Follow-up, New Conversation).

Status (nested L1 fixes, 2026-11-24): the list hangs `search.actionsGap` (11) right of the **results panel's** edge, level with the selected
row's top, and is at least `search.actionsMinWidth` (220) wide; its shortcut texts are translated key names ("Entrée", "Ctrl+Entrée") drawn
through `MenuShortcut.label` (words on a PC, symbols in the Mac style, like every menu); its highlight is the menus' accent fill. Return on a script
row keeps Search open and says why under the rows until the runner is connected (`Scripts.failureText`: not connected, refused 70,
sandbox missing 71, failed code). Commands match without punctuation, no-break spaces as spaces; the variants of a command keep their order in every
language (the localized name is a keyword of each); Page Up/Down scroll to the group's start and the first screenful shows the top.

### 3.4 Layout, glass and tokens (ADR-0024; master-prompt §5.5)
- The capsule and panel are unchanged (search.md: 520 wide, rows 63, text 17/15). The detail pane takes the clipboard
  preview's place and width (its tokens, `search.clipPreview*`: one geometry for both, never shown together), so the window grows the way the Clipboard view
  already does (section 3.7).
- Argument chips sit inside the capsule after the command title: the filter chips' geometry and fill (`search.fieldInset`, `search.chipBottom`, `colors.chipFill`), a placeholder in the
  secondary text colour, a password chip with dots.
- Rows: Quick Key shown as a key cap at the row's right (the menu shortcut style), an inline script output as the subtitle, a
  toggle row shows its state word ("On", "Off") in the secondary colour, never a switch control (macOS lists actions as rows).
- Glass: the panel's existing material and blur region; the Actions list and argument chips use existing material classes
  (`menu`, `control`), nothing new; A2 holds at every transparency ≤ 0.6 (`just check-contrast`).
- Motion: the Actions list opens with the menus' timing; Reduce Motion fades in ≤ 100 ms. Every value is a token; `just
  check-literals` holds.
- French: every string in en and fr (`ui/i18n`), command keywords in both languages plus English always (Search's rule for
  commands, Search.qml:284).

### 3.5 Accessibility
Each row has an accessible name with its kind ("Wi-Fi, command, On"); the Actions list is a menu (role menu, items with their
shortcut); argument chips are text fields with their placeholder as name; the detail pane is a pane named by its title, its text a static
text, announced when it comes (section 3.7).

### 3.6 Known limitations (planned behaviour)
- A password argument reaches a script on its stdin, not as `$n` (ADR-0067 D-3): a Raycast script that reads a password
  from `$1` needs a one-line change (`read -r`).
- After inserting a Text Replacement, a previous clipboard that the history never read (a password manager's hinted copy,
  a copy made while the history was off) cannot be put back: the clipboard is cleared instead (ADR-0067 D-5).
- A script can change files in the visible top-level entries of the home, and a file it leaves there can run later with
  the user's rights (Git hooks, `.envrc`, Makefiles, editor task files, desktop launchers): said in the approval prompt
  (ADR-0067 D-3 residual risks).
- Scripts need Landlock ABI 6 or later; on an older kernel no script runs at the Confined and Allow network levels.
- With Allow access to my session a script has the user's full rights apart from the files rule and the limits.
- The `ollama` service account name of the Arch package is UNCONFIRMED (see "Spike A1" below).

### 3.7 Detail view (P11, built)
A text a row opened, beside the results: `Details.js` (pure: the stack, the keys, the scrolling), `DetailPane.qml` (draws one level),
`Search.qml` (`openDetail`, `updateDetail`, `leaveDetail`, `closeDetails`, `runDetailAction`). A file, a text command, a picture and Explain use it (a question opens José's panel instead, section 3.8); the
visual tests open it over the fixtures' IPC `search detail`.
- **A level** is `{id, title, subtitle, picture, text, state, message, actions}`. The picture is a PNG held in memory, shown whole over the text. The text is always plain, at most 64 KiB, without control
  characters or bidirectional overrides. `state` is `waiting` (the horizon line runs over its words, Q-53), `done` or `failed` (the
  message is an alert in words, never a colour).
- **Levels stack.** Opening a level that is already open takes its place and closes what covered it. An update for a level that closed is
  dropped, so a late answer never comes back on the screen.
- **Keys** (the field keeps the text focus). Esc, or Backspace in the empty field: one level back; on a button, Esc goes back to the field
  first. Return: the level's first action, and nothing while an answer is awaited (a second Return, or one held down, would stop the
  question it has just asked). Tab and Shift+Tab walk the buttons (on two lines in a narrow view). Ctrl+C copies the text when nothing is selected in
  the field. ↑ ↓, Page Up/Down, Ctrl+Home/End scroll the text. Any other key types, and a new query closes every level.
- **Closing.** The Clipboard view and a lock close it at once; when Search closes, it stays through the panel's fade, then it is dropped.
- **Copy** gives the text to `wl-copy` on its standard input (a process's arguments can be read by others) and keeps Search open; the
  button says "Copied" for `search.clipCopiedMs`. The clipboard history may keep it, as any copied text.
- **Place.** `ClipboardView.previewPlace`: as tall as its text; beside the panel, from the panel's height up to
  `search.maxHeightFraction` of the screen; under the panel on a narrow display, at most the room there. Past that the text scrolls. Highland Mist of the overlay class, one more blur region.
- **Tests:** `tests/unit/tst_searchdetails.qml`, `tests/unit/tst_detailpane.qml`, `tests/shell/search_details`.

### 3.8 Ask (A2, built; ADR-0094 D-3, ADR-0123)
Search offers to put what was typed to a model, and José's panel asks it and shows the answer (`docs/specs/jose.md`). `Ask.js` (pure: the question a query makes, how an
answer is read), `LocalModel.js` (pure: the request, the answer's lines, its ends), `LocalModel.qml` (the listener's identity, the
processes), `Models.qml` (the one place that knows the models and the services), `Asking.qml` (one question at a time), `Search.qml` (`mkAsk`, `toJose`).
- **The row.** Group "Ask José" (José is the name of the system's AI, Q-179; the id stays `ask`), always the last one (Say stands just before it, `docs/specs/say.md`), when the one chosen in Settings > José can answer and the query has at least 2 characters. Its title is the text that
  will be sent, word for word; its subtitle is where it goes: "On this computer", or "Over the internet" with a service chosen in Settings; no model is named (Q-193). A chip hides it: a chip narrows to
  results. When Ollama is found a moment after Search opened, the row joins and the selection does not move.
- **It is never chosen for the person.** The first result is selected as before; when Ask is the only row, none is. Return right after
  typing therefore never sends anything: ↑ then Return does (Ask is the last row, and ↑ from the first one goes to the last), or a click.
- **Choosing it** asks at once, and the answer comes in the detail view beside the results (ADR-0127 D-2; `shell/jose/InSearch.qml`): her portrait and her name, where the question went, the horizon line while it is awaited, then the one form of an answer of
  `docs/specs/jose.md` section 10. Return goes on in her panel (**Continue with José**), where the same exchange stands; Copy, Undo and the other buttons of the answer are beside it. What she knows by herself (section 11 there) is answered there too. When what was asked shows itself
  (a window placed, an app opened), Search closes and her note tells it. Typing goes on with Search and does not stop her.
- **It opens José's panel with the sentence instead** when the row does not show all of it, when it would not go where the row said, in the Clipboard view, and when something already waits in the panel. There it is asked at once only when the row showed all of it and where it goes;
  otherwise it waits in her field for a Return.
- **The answer** comes word by word (drawn at most every `motion.fast`), with Stop. Then Copy, Paste when there was a window in front
  (the targeted paste of ADR-0034), and Try Again when it did not end by itself. What came before a stop or a
  failure is kept. Under a whole answer: "José can be wrong.". A model writes Markdown, and the view draws plain text only: headings, bold and code fences lose their marks, bullets
  become "•"; a reasoning (`thinking`, or `<think>` in the text) is not shown.
- **Ends in words:** stopped, too long (64 KiB, or no room left in the model; only over the start of an answer: without one, it is "no answer"), Ollama gone, model removed, not enough memory, silent for 3 minutes, interrupted, no
  answer, anything else. Ollama's own error text is not shown nor written in the journal.
- **It ends** with Stop, New Conversation and the lock; closing Search or folding the panel does not end it. The connection closes, which makes Ollama stop. Nothing is
  written to the disk. What Search itself asks (a file, a text command, a picture, Explain) still ends with its view.
- **What is sent:** the model's name, the text, `think: false`, and one fixed instruction, `LocalModel.js` `BRIEF`: answer briefly, in the language of the question, in plain text (Q-185, ADR-0123 D-12; measured on
  "C'est quoi un lac ?": 42 tokens in 8 s with it, 332 in a minute without). Say's request is another one, with its closed list. No date, language, name, file, window or clipboard is added.
  A question that follows another goes with the ones before it (`docs/specs/jose.md` section 5). Every request says `options.num_batch: 128`, a number of Ollama's own and nothing of the person's: it keeps more of what it has read from
  one request to the next, and reads a long text faster on a processor (2,278 tokens in 25.9 s, 31.3 s before; audit IA-06).
- **The model stays loaded with its room.** After a text that needed 8,192 tokens of room, the next question asks for as much for 4 min 30: another room would load the model again (2.9 s, audit IA-08).
  `think: false` is Ollama's option for a model that reasons before it answers: it answers at once. Left out, such a model kept the person waiting without a word, 217 s for "what
  is a lake?" on four cores (`docs/testing/ai-fluidity-audit-2026-12-30.md`, IA-01). A model that never reasons takes the option too; one that reasons all the same is waited for.
- **Settings > José** (slice 1.3, E4): the switch (`search.localModel.enabled`, on: it does nothing without a model); the model
  (`search.localModel.model`; empty, or removed since, means the first by name that passed Say's measure, `docs/specs/say.md` section 3, else the first by name) among those found; and the memory it takes, at least the
  size Ollama gives for it, since it loads the whole model. Off, the shell asks Ollama nothing. The pane asks the running shell
  (`search localModels`, which looks and answers `{state, models, sayWith}`) when it is shown, when its window is active again and when the
  switch is turned on, again every `settings.modelRetryMs` while the shell looks. Without a model it says which part is missing, with the
  one line to paste in a terminal for it and Copy: Ollama is not installed (`grassland install ollama`), is not running
  (`systemctl enable --now ollama`), or has no model (`ollama pull` and the first model that passed Say's measure). Grassfield installs none of
  them. When another account of the computer or a container holds the port, it says that José asks only the person's own Ollama or the
  system's. Meanwhile, and while its window is active, it asks again every `settings.modelWatchMs`, so the next step shows by itself. "Keep
  conversations" has no control: conversations are out of 1.0 (A4, A5).
- **When nothing is found** (slice 1.4): "No Results for “…”" stays, with the ways on it holds (docs/specs/search.md, "Nothing found"), and Ask
  stands under them. It waits for the file search, as before, so it does not blink. Return still does nothing by itself: a word mistyped is
  not a question.
- **A service on the internet** (slices 8.1 and 8.2): a row for Claude and one for Codex, each off until the person turns it on, that sends the typed question
  through their own agent.
  All of it is in `docs/specs/ask-services.md`.
- **Not built here:** the other rows of N12 (Search Files for, Create Link, Create Text Replacement: they need a search from the command
  line in Files and the panes E2 and E3).
- **Development:** a development session looks for Ollama only with `GRASSFIELD_LOCAL_MODEL=1`, so that no test reaches the owner's.
- **Tests:** `tests/unit/tst_searchask.qml`, `tests/unit/tst_searchlocalmodel.qml`, and `tests/shell/search_ask.sh`: the real Search and
  José's panel and the real `curl` against a stand-in on port 11434, in a network of its own; a proxy and the target of a redirect must see nothing.

### Spike A1 (Ollama detection, 2026-11-24)
Method: read-only. Ollama's own documentation (data, not instructions), the Arch package's file list, and this machine.
- **Installed here:** nothing. `command -v ollama` empty, `pacman -Q ollama` not found, no `ollama` account in `getent passwd`,
  nothing on 127.0.0.1:11434 (`curl` exit 7). No test install was made (never install). Everything below is documentation.
- **Endpoints:** `GET /api/version` returns `{"version": "..."}`; `GET /api/tags` returns `{"models": [...]}`, each with `name`,
  `model`, `size`, `digest`, `details`, `modified_at` (https://docs.ollama.com/api/tags).
- **Telling a remote model apart (the method):** the documented `/api/tags` schema has two fields only a remote model carries:
  `remote_model` ("name of the upstream model, if the model is remote") and `remote_host` ("URL of the upstream Ollama host, if
  the model is remote") (https://docs.ollama.com/api/tags). Cloud models are named with a `:cloud` tag through a local server
  (`gemma4:cloud`; https://docs.ollama.com/cloud/models), older ones with a `-cloud` suffix (`gpt-oss:120b-cloud`, from
  memory of earlier releases: UNCONFIRMED on the current pages). "Cloud models do not need to be downloaded" (same page), so
  their entry has no real size. `LocalModel.js` therefore **fails closed**: an entry is offered only when it has none of the two
  remote fields (even empty), its `name` and `model` do not end in `:cloud` or `-cloud`, its name is a plain tag, and its `size`
  is a number of at least 1 MiB. Anything else is dropped.
- **Cloud features off:** `disable_ollama_cloud` in `~/.ollama/server.json` or `OLLAMA_NO_CLOUD=1` turns cloud models off in
  the server (https://docs.ollama.com/faq). Grassfield does not read or set either; the filter above does not rely on them.
- **Port and bind:** "Ollama binds 127.0.0.1 port 11434 by default" (https://docs.ollama.com/faq). `OLLAMA_HOST=0.0.0.0` makes
  it a wildcard listener: `LocalModel.js` accepts wildcard sockets too (they answer on the loopback) and requires every
  listener on the port to pass the uid check.
- **Arch package:** `ollama` 0.40.17-1 (extra), files include `usr/lib/systemd/system/ollama.service`,
  `usr/lib/sysusers.d/ollama.conf`, `usr/lib/tmpfiles.d/ollama.conf` (https://archlinux.org/packages/extra/x86_64/ollama/files/json/).
  The sysusers file's content is not served by that page, so the account **name** `ollama` stays an inference from the file name;
  `LocalModel.js` accepts the user's uid or the uid of an account named `ollama` that is a system uid (1..999), and nothing else.
- **Built (A1):** `shell/search/LocalModel.js` (pure): `parseProcNet`, `serviceUid`, `checkListener`, `parseVersion`,
  `parseTags`, `chooseModel`, and `create(deps)` whose `detect(cb, force)` reads the identity, checks the listener **before any
  request**, asks 127.0.0.1 then [::1] (2 s per request), caches the answer for 60 s (5 s for an absent one, and for one without a model yet: Ollama may be starting, or fetching it) and shares one run
  among concurrent callers. The base URLs are constants; `create` has no URL, host, port or proxy option (tested with such
  options passed in). Tests: `tests/unit/tst_searchlocalmodel.qml`.
- **Done with A2 (`LocalModel.qml`, section 3.8):** the reading of `/proc/net/tcp{,6}`, `/etc/passwd` and the uid, the real
  `XMLHttpRequest`, and the **proxy test of D-4** (`tests/shell/search_ask.sh`).
- **A program between Search and Ollama:** the listener's uid proves whose it is, not where the question goes: a way to another computer (`ssh -L`) or a
  container's (`rootlessport`) is the person's own too. Every row that sends something (a question, a text command, a picture, a file, Say, Explain) and Settings then name it, "Through ssh, with …", in the
  place of "On this computer" (`passedBy`, from `ss -Hltnp`); a program of the person's that has no name there, or no `ss`, is "a program that can’t be
  named", never this computer. A question, about a text or a file too, a typed text command or a sentence of Say that its row does not show whole is then
  first shown whole, as for a service. Each row and each view remembers what it said. Who holds the port is read again right before the text leaves:
  when it is another program than was said there, nothing is sent, the open views say where it would go now (`moved`), and Try Again shows a long text
  whole again. In any view, a button that sends what is shown (Ask and the question's row, Send, Try Again, Explain, Summarize, Translate, Describe) answers once its text has been there for a moment
  (`panel.alertArmMs`), counted from the opening of the view, from the return to it or from the end of its wait: a file that has just been read, a copied text. Limit: a program that calls itself `ollama`, or one of the system account, is taken for Ollama.
- **Seen in a real Ollama 0.40.25 (2026-12-26, a small model made for the test, loopback only):** `/api/tags` entries also carry
  `capabilities`; an entry that has them without `completion` does not write text and is dropped. `/api/generate` answers one JSON
  object a line, `{"response", "done"}`; a model that is not there answers 404 with `{"error": "model '…' not found"}`. Search asked it
  and showed its answer.
- **UNCONFIRMED:** the `-cloud` suffix on current releases; the exact `size` of a cloud entry (the 1 MiB floor is a safe bound,
  not a measured value); whether `/api/tags` of a signed-in server lists cloud models at all (the filter holds either way);
  the sysusers account name.

### 3.9 Commands that set a state (built; ADR-0094 D-10)
`Steps.js` (pure) holds the closed list of what Search may set; `Steps.qml` reads and sets the states through the functions Control
Center, the menu bar and the Window menu call. A step is `{action, value}`, with nothing more in it but the window for `place`, `arrange` and `minimize`:

| Action | Values | Offered when |
|---|---|---|
| `appearance` | `light`, `dark`, `auto` | always |
| `volume` | a whole number from 0 to 100 (per cent) | there is an output |
| `mute` | `on`, `off` | there is an output |
| `media` | `play`, `pause`, `next`, `previous` | something can play |
| `calm` | `on`, `off`, `hour`, `tomorrow` | always |
| `nightlight` | `on`, `off` | Night Light works on this computer |
| `open` | the id of a desktop entry | always; refused when there is no such entry |
| `settings` | a page or a place of Settings (`SearchIndex.js`) | always |
| `place` | a place of the Window menu (`Minimized.tilePlaces`) | the plugin tiles |
| `arrange` | an arrangement of the Window menu (`Minimized.arrangeLayouts`) | the plugin arranges |
| `minimize` | `on` | always |
| `folder` | `home`, `desktop`, `documents`, `downloads`, `pictures`, `music`, `videos`, `trash` | always; José's only (`docs/specs/say.md` section 6), as the two below |
| `memo` | its text, 1 to 300 characters | Memos is installed |
| `capture` | `screen`, `window`, `area`, `record`, `color`, `ruler`, `draw` | no capture, countdown or recording is under way |

A window is named in one way: `window`, its address, or `app`, the id of a desktop entry, which means the window of that app used last (a
minimized one only when all are). It is looked up when the step runs: a window that closed is dropped, never replaced by another.

- **It sets, it never toggles.** A step whose state is already there changes nothing, so running it twice is running it once. Another
  track is always another one; Calm for a time starts that time again.
- **One place applies a step** (`Steps.apply`): it refuses a step outside the list, an action the machine cannot do, and everything while
  the session is locked. The rows go through it: a row that says "Mute" mutes, and one that says "Unmute" unmutes. Toggle Appearance keeps
  its name and sets the other appearance than the one on the screen.
- **New rows:** Dark Appearance, Light Appearance, Automatic Appearance (ids `sys.appearance.dark`, `.light`, `.auto`), each offered when
  it is not the setting already. "dark mode" and "light mode" find these, no longer the toggle.
- **A level typed:** "volume 40", "set the volume to 40 %" gives Set Volume to 40% (`sys.volume.set`), the first of the commands. The
  query must hold one whole number from 0 to 100, a word for the volume, and nothing else than a few link words, so a file named "volume 2
  notes" is still found first. "volume +10" is a change, not a level: no row. The row depends on the query, so it is not in the catalogue.
- **A level is heard:** a level above 0 gives a muted output its sound back, as in Control Center (`Audio.setVolume`), and its undo makes it
  silent again. Two exceptions: a list that mutes stays silent whatever level it sets after, and one step down asked by an agent
  (`docs/specs/act.md`) leaves a muted output silent, as the volume key does.
- **A window named by its app:** "files left", "put Files on the left", "minimize files" act on that app's window instead of the one Search
  opened over (`win.named`). Every word must be understood: the place in the words of the Window menu, the start of the name of one open
  app, and link words around them. Two apps that match as well, an app without a window or a word too many give no row. A window that is
  placed comes forward when Search closes (`FocusReturn.choose`).
- **Which app a word means** (`Steps.js findApp`): Search's own ranking, without what was picked before, so the answer does not depend on
  habits. Two apps first together are never settled by a guess.
- **A list** (`Steps.run`) runs its steps in order. One step outside the closed list refuses the whole list. A step that cannot be done is
  told (`ended`) and the next ones go on. When the list opens an app and then places its window, it waits for that window, at most
  `search.stepWindowWaitMs`. A new list ends one that waits. Each row above is a list of one step.
- **Undo** (`sys.undo`): "Undo", or "Undo All" after several steps, says under it what it puts back, and is offered only when something
  can be. It keeps, in memory and for the last list only, the state read just before each step:
  - it goes back in reverse order; a state set twice goes back to what it was ahead of the first time;
  - what the person changed since stays as they left it;
  - Calm that had an end gets that end back, unless its time has passed;
  - a window goes back to its place, or to its size and place from before it was tiled (the plugin's `previous`); after an arrangement, so
    do the other windows it took, as long as they are still in it. A window that was in an arrangement goes back to its zone, but its former
    neighbours no longer come forward with it. The places come from the plugin's reply (`TilingLink.places`), read just before each step and
    before the undo; when it does not answer, there is nothing to put back;
  - an app, a page or a folder that opened, a track that was skipped, a new memo and the toolbar of the capture have no undo. Neither do the commands outside the closed list (Wi-Fi, Trash,
    power).
- **Tests:** `tests/unit/tst_searchsteps.qml`, `tests/unit/tst_searchbuiltin.qml`, `tests/unit/tst_windowtiling.qml`, `tests/shell/search_steps.sh` (the real services),
  `tests/shell/audio_dev_guard.sh`.

### 3.10 Keys of the person's own for a command (built; ADR-0097, amendment of 2026-12-27)
- **To give them**: Tab on a command, **Keyboard Shortcut…**, with the keys it has at the right. Search closes and Settings takes the keys
  (`docs/specs/shortcuts.md`, KS17 and KS19). A script, a row made of the words typed and an item of a menu have none.
- **The key runs what the row runs**, on the window in front when it was pressed; what asks before it acts still asks. Search stays
  closed, or closes. It opens only for a command that answers in it ("Why Is It Slow?", the commands on a copied text) or that asks for something more (Keep as a
  Command…).
- **A key is never silent.** A command that cannot run now is said in Search, by the name it has in the list of shortcuts; for a kept
  command, what is missing. Search may have just been built, and the models or Night Light may still be read: a command waits for them
  `search.keyWaitMs` at most. The sentence is under the rows, or under the field when Search is empty.
- Nothing runs under the lock or while a password is asked, nor for an id without a line in `shortcuts.lua`. Log Out, Restart and Shut Down are refused
  only while the lock is sure, as Search itself is (`SessionState.refusesConfirmed`). A request to lock is never refused: the key of Lock Screen goes to the
  security process, not to Search.

## 4. Slice plan

Each slice is at most one day for one writing agent in its own worktree. Levels: **L0** pure-JS or helper fakes, **unit** QML
TestCase or C++ gtest, **L1** nested at scale 1.25 with a screenshot path or "visual NOT verified", **L2** the owner. Every
slice runs `just check-quick`, the tests it touches, `just check-inventory` for new tests, and gitleaks over its range.

### 4.1 Slices by lane

**Lane P: palette core** (`shell/search/`)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| P1 | `Commands.js` registry (pure): entry schema, id rules (`[a-z][a-z0-9.-]{0,63}`), providers, availability, keyword matching reusing `Ranking.textScore`; the five existing commands moved into it unchanged. | — | Unit `tst_searchcommands.qml`: schema validation, duplicate ids refused, en/fr keywords, the 5 commands' rows equal today's (`tests/shell/search_locale` unchanged). |
| P2 | Search.qml reads the registry (Commands group, Top Hit) and `runCommand` dispatches by id; no visible change. | P1 | `tests/shell/search_chips`, `search_locale` pass unchanged; unit: dispatch table. |
| P3a | `Actions.js` (pure): actions per kind, order, shortcuts, destructive last; the key map (Tab, ⌘K, Page Down/Up, Ctrl+↓/↑, Shift+Tab). | P2 | Unit `tst_searchactions.qml`: actions per kind, order, destructive last; key map vectors including AZERTY scan codes. |
| P3b | Actions panel surface (the PopupMenu class, filter field over 7 actions, Esc), opened from the selected row. | P3a | Unit: panel model; L1: Actions over an app row and a file row at 1.25 (screenshot). |
| P3c | Keys in `SearchPanel.qml`: Tab opens Actions, groups move to Page Down/Up and Ctrl+↓/↑, Shift+Tab reaches the chips; search.md S6 and F2c amended; nested proof that Super+K reaches the layer, else ⌘K is withdrawn. | P3b | `tests/shell/search_chips` updated and passing; L1 nested key injection with keysyms (memory "nested key chords"). |
| P4 | File and app actions: Open With ›, Show in Files, Glance, Copy Path, Move to Trash (path checks), Quit, Hide, desktop actions. | P3b | Unit: argv per action, a link or folder refused for Trash; L1: Open With submenu screenshot. |
| P5 | Quick Keys: store, matcher (exact, prefix, rest as argument), Add Quick Key… sheet. | P3b, E1b | Unit: match order vectors from [R1]; invalid keys refused; L1 screenshot of the key cap. |
| P6 | Favorites strip (empty field, reorder by drag and by Actions Move Up/Down) and Reset Ranking; usage file gains `cmd:` keys (version 3, v2 migrated). | P3b | Unit `tst_searchranking.qml`: v2→v3 migration, reset per id, menu ids never recorded; L1 empty-field screenshot with and without favorites. |
| P7 | **Built.** Keyboard Shortcut… in the Actions of a command (`Actions.js`, `SettingsApp.openShortcut`): the recorder is the one of Settings (`ShortcutChangeSheet.qml`), with its conflicts (`OwnShortcuts.holder`). No slots. | P3b | `tst_searchactions.qml`, `tst_ownshortcuts.qml` (a command of Search, the sheets for it), `tst_settingskeyboard.qml`, `tst_settingsinstance.cpp`. |
| P8a | **Built**, without a file or a module of its own: `config/hypr/grassfield/shortcuts.lua` reads the commands' lines (`M.commands`), `bindings.lua` binds each to `gfkey/1 search run <id>`. | — | `tests/shell/own_shortcuts.sh`: a second line, keys it never had, another id, the keys of Lock and code bind nothing; a valid line binds the event and nothing else. |
| P8b | **Built.** `Shortcuts.js` `search: {run: ["command"]}`; IPC `run(id)`, in Search and in its stand-in; `Search.pressed` through `Commands.run` (origin `hotkey`); the lists of Settings and of Super+/ show them in a group of their own. | P7, P8a, E1b | `tst_shortcuts.qml` (the id alone is accepted), `tests/shell/search_keep.sh` (the real Search: a key runs a command, says what is missing, follows the name, goes with the command), `tests/security/ipc_inventory.sh`. **Not run**: a key pressed in a nested session. |

| P9 | Argument chips model (pure): types, required/optional, dropdown data, percent-encoding. | P1 | Unit: [R16] ARGUMENTS vectors; password values absent from every log and model dump. |
| P10 | Argument chips UI in the capsule, Tab between them, Return runs. | P9 | L1 screenshot with three chips at 1.25; unit key map. |
| P11 | Detail view stack (push/pop, Esc/Backspace), plain text pane, Copy. | P3b | Unit: stack transitions; L1 screenshot. |
| P12 | ANSI SGR subset parser (pure) and monospace streaming view (caps 1 MiB, 2 000 lines). | P11 | Unit: SGR colours mapped to tokens, every other escape stripped (OSC 8 links, cursor moves), caps. |
| P13 | ⌘1, ⌘2, ⌘3 browse views on the chips. | P2 | Unit `ClipboardView.opensView`-style key tests on AZERTY scan codes; L1. |
| P14 | Fallback rows on no results (Search Files for, Create Link / Text Replacement; Ask: **built**, section 3.8). | P11, (A2 for the AI row) | Unit: rows per state; L1 screenshot. |

**Lane S: built-in commands** (`shell/search/Commands*.js` providers, calling `shell/services/*`)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| S1 | System commands batch (B1). | P2 | Unit: each id calls the expected service function (fakes); Empty Trash asks; nothing runs while locked. |
| S2 | Quit All Applications…, Hide Others, Force Quit… (B2). | P2 | Unit with fake toplevels; the dialog lists apps; L1. |
| S3 | Window commands (B3) on the remembered window; hidden without the plugin features. | P2 | Unit: places map to `windows tile` args; dropped when the address closed; L1 nested with the plugin. |
| S4 | Windows provider (B4). | P3b | Unit: rows from a fake toplevel list; titles never in `search-usage.json`; L1. |
| S5 | Spaces and displays commands (B6). | P2 | Unit with fake displays; L1 with two nested outputs (or NOT VERIFIED). |
| S6 | Toggles batch 1: Wi-Fi, Bluetooth, Airplane, Do Not Disturb (+ for 1 hour / until tomorrow), Night Light (B7, B10). | P2 | Unit: title follows state ("Turn Wi-Fi Off"); calls the Control Center functions; DND expiry restores. |
| S7 | Toggles batch 2: Dark Mode, Reduce Motion, Reduce Transparency, Dock Hiding, Menu Bar Hiding, Stages, Microphone. | S6 | Unit as S6; `tests/ci/ui_names.py` passes on the new strings. |
| S8 | System state answers (B8). | P2 | Unit: answer text from fake services, en/fr; no network call (grep test: no `http` in the provider). |
| S9 | Pick Colour and Ruler (the capture toolbar's requests). **Built** with ADR-0079 lot 9 (`BuiltinCommands.js` `captureCommands`), and Draw on Screen with lot 11 (§ 3.5 of the capture spec; listed while the helper is busy too). | ADR-0066 A5, A6 | Unit: each command asks for its tool; not offered while the helper is busy; refused under the lock. |
| S10 | Timers (B11). | S1 | Unit: parse "10 min", "1h30", "10 minutes thé"; notification at end (fake clock); Cancel. |
| S11 | New Memo, Memos provider read of the store (ADR-0051 format, read-only, size caps). | P2 | Unit with a fixture store; malformed store gives no rows. |
| S12 | Search Memos rows and open. | S11 | L1 screenshot. |
| S13 | Recent Captures command. | capture-suite B15 | Unit: runs `grassfield-screenshot --history`. |

**Lane M: menu items** (`shell/platform/MenuBridge.qml`, `shell/search/`; bridge unchanged unless M1 shows otherwise)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| M1 | **Done** (2026-12-26, report below). Spike: walk a real DBusMenu tree through `aboutToShow` in nested (Qt app, Chromium, Firefox), measure items and time, check side effects; decide shell-side walk vs a bridge `layout` request (menu/1 additive). Report in the spec. | — | Spike report with numbers; no code merged unless trivial. |
| M2 | **Done** (2026-12-26, "M2 and M3 as built" below). Menu items provider: the tree `MenuBridge` holds, without a walk (M1); a title of the bar that came empty is asked once; path labels, shortcut, toggle state; Return activates after FocusReturn. | M1, P2 | Unit with a fake MenuBridge tree: caps, disabled items, separators skipped; nothing is asked of a submenu; activation only for the remembered window. |
| M3 | **Done** (2026-12-26). Privacy and degradation: no record in usage, no log of labels; T0 apps show nothing; bridge absent shows nothing. | M2 | Unit; grep test on logs in `tests/shell/search_menu.sh`. L1 nested with a Qt test app. |

**M1 report (2026-12-26): what applications give, and what a walk adds.** Real applications on a private bus, each in a window of a headless compositor,
with `grassfield-menu-bridge` owning the registrar. For each: `GetLayout(0, -1, [])` as the bridge sends it, then `AboutToShow` on every submenu until
nothing new came, then the layout again. "Commands" are the visible items with a label that open nothing.

| Application | Commands given at once | Submenus given empty | After a walk of everything | Time of the walk | What the walk did |
|---|---|---|---|---|---|
| Kate (a text open) | 315 (38 disabled) | 10: Open With, encodings, color themes, sessions, highlighting… | 1,356 | 708 ms | wrote KDE's cache of applications in the home folder |
| Konsole | 125 (11) | 1: Switch Profile | 126 | 50 ms | nothing seen |
| Okular (a PDF open) | 94 (16) | none | 94 | 37 ms | nothing seen |
| Chromium | 43 (8) | none | 43 | 10 ms | nothing seen |
| qBittorrent | 32 (4) | none | 32 | 41 ms | nothing seen |
| Electron 45, its own default menu | **0** | its 4 titles | 18 | 12 ms | nothing seen |

"Nothing seen": no new window, no file changed in the home folder. The time of the first `GetLayout` was 2 to 134 ms; the bridge spends it when the window takes the
focus, before Search opens. Other work ran on the computer meanwhile, so the times are high.

**Decisions**
1. **No walk.** Search reads the tree that `MenuBridge` already holds. Five applications out of six give their commands there; what a walk adds to Kate is
   1,041 rows of lists (encodings, languages), which nobody looks for in Search, for 0.7 s and a file written.
2. **One exception:** a title of the menu bar that came empty is asked once, when the person types, as the menu bar asks when it opens it. An Electron
   application gives nothing before. A submenu inside a menu is never asked.
3. **No `layout` request in menu/1.** The bridge does not change.

Not measured: a Hyprland session with the plugin (these windows had their menus read at their D-Bus address), an application whose labels are in French, and VLC, which does not
start as root. Without a menu to read: Firefox (its preference is off by default) and GTK 4 applications.

**M2 and M3 as built** (`shell/search/Menus.{js,qml}`). Type "word wrap" over Kate: **In Kate** lists Dynamic Word Wrap, "View › Word Wrap · On". Return chooses it.
- **Which menus**: those of the window that was active when Search opened, and no other. Without menus to read (GTK 4, Firefox, no plugin, no bridge) nothing shows.
- **A row** is the command's label, with its place in full, its first shortcut, and On or Off when it is a check mark (a choice among several says On when it is the
  one in use). Hidden and disabled commands are left out. The icon is the application's.
- **What goes with the words**: a word of the label begins with them, or all the words begin words of its place and its label ("edit find"). From two letters; five rows
  at most, the Best Result among them. Inside a word nothing counts: "on" would bring every "Icon".
- **Best Result** (`Menus.first`): Return must do the same thing whatever window is in front, so an application found by its name comes first, and a command or a Settings
  page whose name begins with the words too. Else the best score: "save" over an editor is its Save, not Start Screen Saver.
- **An application that fills a menu when it opens** (Electron): its empty titles are asked once for each opening of Search, from the second letter, 20 at most. Its
  commands come a moment later. A submenu is never asked.
- **Choosing**: the command is looked for again by its place and label in the menus as they are then, since an application can number them again. When it is gone or
  disabled, Search says so and stays. Else Search closes and `MenuBridge.activate` sends the choice once the window has the keyboard back.
- **While Search is open** the menu bar keeps the application's menus, as under a menu of its own (`MenuBridge.held`, docs/specs/menu-bridge.md MB11).
- **Nothing is kept**: a label can name a document. It is not in the ranking's history, not in the journal, not in what Keep saves. These rows give it to no model, and Say to none in the 1.0 (docs/specs/say.md section 5). Settings › Search ›
  Commands turns these rows off with the others.
- **Time**: 1,356 commands (Kate with every menu filled) are read in 23 ms when they change, then 7 ms for each key. Kate gives 315.

Tried with the real Search and the real bridge over Kate and an Electron application, in a headless compositor without the plugin: the window and its menus' address were given by hand.
Not verified: a Hyprland session, where the keyboard's return to the window is measured by `docs/specs/menu-bridge.md` MB12 for the menu bar.

**Tests:** `tests/unit/tst_searchmenus.qml`; `tests/shell/search_menu.sh` (the real Search and `MenuBridge` with a stand-in for the bridge: what it was told, in order, and the labels
looked for in the log and in the shell's folders).

**Lane T: text** (`shell/search/Placeholders.js`, `Links.js`, `TextReplacements.js`; `apps/clipboard-helper/` for T11; `apps/settings/` pane)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| T1 | `Placeholders.js` (pure): every supported [R6] placeholder, modifiers chain, offsets, format, locale; unknown placeholders left as written; the **provenance** of every substituted piece (clipboard, selection, typed, generated), `{snippet}` resolved recursively up to 3 levels. | — | Unit `tst_placeholders.qml`: [R6] examples verbatim, offsets with no space after the sign, `format` and `locale` exclusive, `json-stringify`; provenance vectors (a `{snippet}` holding `{clipboard}` marks the result as carrying clipboard data; `{argument}` and `{date}` do not); nesting deeper than 3 levels refused (an error, never a data-free result). |
| T2 | Links store through `CommandStore` + provider + run (xdg-open / app) + the expanded-target step for http(s) and mailto targets with `{clipboard}`. | T1, E1b | Unit: the ADR-0067 D-7 allowlist (http, https, mailto, an existing local path, `file://` with an empty or localhost host, an application) accepted, and `javascript:`, `data:`, `blob:`, `smb:`, `sftp:`, `ftp:`, `dav:`, a custom `x-scheme-handler` scheme and a missing path refused, at creation and at open; `{argument}` percent-encoding; a link whose resolved URL carries clipboard data, directly or through a `{snippet}`, opens only after the second Return **from every origin** (row, quick key, keyboard shortcut, `qs ipc call search run`), shows the full percent-encoded URL unelided first, is refused over 2 048 characters, and opens exactly the shown string even when the clipboard changes between the two Returns. Review note (X1/E1a): a local path link must be a regular file or a directory (never `/dev`, `/proc`, a socket or a FIFO), checked when the link is created and when it opens. |
| T3 | Links create/edit sheet in Search and Settings > Search > Links list. | T2 | L1 screenshots; unit form validation. |
| T4 | Text Replacements store + provider + insert through the targeted paste, not recorded. | T1, E1b | `tests/shell/search_clipboard`-style test: the copy carries the own-copy marker; the history records nothing; insert refused when the window closed (PV-14 vectors). |
| T5 | `{cursor}`: Left keys after the paste, in the same compositor call. | T4 | Unit: key count from the text after `{cursor}` (grapheme clusters); L1 nested into a Qt text field. |
| T11 | Clipboard restore: the helper answers which item owns the selection (`apps/clipboard-helper/`, one line-protocol request); the shell remembers it before the paste and asks the helper to copy it again once the target has read the replacement (or after 1 s), else to clear the selection (ADR-0067 D-5). | T4 | L0 `tests/shell/clipboard_helper.sh`: the owner answer for an own copy, a recorded item, a pinned item, a hinted copy (no data requested), a copy made while the history was off. Shell test (`search_clipboard` style): a recorded previous item is back on the clipboard after the paste; a hinted previous copy leaves the clipboard empty; the replacement is never recorded; the restore still runs after a lock or a closed window cancels the paste. |
| T9 | Clipboard row action "Save as Text Replacement…". | T4 | Unit: menu ids; the history item is copied into the store only on the user's action. |
| T10 | `:word` emoji rows in Search inserting like ES-7. | P2 | Unit with `tests/fixtures/emojis.json`. |

**Lane C: calculator** (`shell/search/Calc.js`, `Units.js`, new `DateCalc.js`; `ui/i18n` for zones)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| C1 | "x% of y", "y + x%", "x% off y" phrasings (en, fr). | — | `tst_searchcalc.qml` vectors. |
| C2 | New unit families and number bases. | — | `tst_searchunits.qml` vectors, French names. |
| C3 | `Grassfield.I18n` `TimeZones` singleton (`ui/i18n/timezones.h`; Grassfield.Ui has no compiled code) (QTimeZone, city table from `zone1970.tab`), ui API changelog line. | — | gtest/unit; `just check-contracts` (ui_api; the changelog line is in the "Compiled types of Grassfield.I18n" section). |
| C4 | `DateCalc.js` (pure): time in a city, a time between zones, date math, days until, in en and fr. | C3 | Unit vectors including DST changes (not run inside the DST fall-back hour: memory "DST SystemClock spin"). |
| C5 | Calculator History row and file, cleared with Delete Search History. | P11 | Unit: 50 entries, 0600, clearing. |

**Lane X: scripts** (`shell/search/ScriptMeta.js`, `shell/search/Scripts.qml`, `packaging/bin/grassfield-script-run`). The approval gate (X7, X9) lands before any output mode (X4, X5), so no merged path can run an unapproved script.

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| X1 | `ScriptMeta.js` (pure) parser: first 64 lines or 8 KiB, `#` and `//` comments, `@raycast.` and `@grassfield.` keys, required fields, values validated, argument JSON, unknown keys ignored, `platform` only `windows` hides it. | — | Unit `tst_scriptmeta.qml`: [R16] README and ARGUMENTS examples verbatim, malformed JSON, 4 arguments refused, a 9 KiB header. |
| X2 | Discovery: folders from settings (default `$XDG_DATA_HOME/grassfield/script-commands/`, created on "Open Scripts Folder"), checks (regular file, owned by the user, not group/world-writable, executable, ≤ 256 KiB, folder not group/world-writable, a link only to a file passing the same checks), watch for changes. | X1, E1a | Shell test with a temp folder: each refused case; `.template.` skipped; changes picked up. Review note (X1/E1a): folder and file names reach the approval prompt only as plain escaped text (X9 escapes them). |
| X3a | Runner, outer part: the approvals-file check (the runner's own read), the script read once into memory and hashed, the framed message on the unit's stdin (the same bytes, their hash, the arguments, the passwords; no run folder), `systemd-run --user --wait --pipe --collect --quiet --description="Grassfield script"` with the limits, output caps, exit status, kill on timeout and on lock. | — | L0 with a fake `systemd-run`: argv exact; the description and every argv hold no argument; a hash not in the approvals file is refused even when the shell asks; the file is read once (a swap after the read changes nothing that runs); caps; timeout and lock kill. |
| X3b | Runner, sandbox stage and profiles: `--sandbox` (inside the unit: re-hash of the bytes, a sealed memfd, `bwrap --perms 0555 --ro-bind-data` at the script's path, the arguments on an inherited pipe) and the `bwrap` argv per level (Confined, Allow network, Allow access to my session): a tmpfs over all of `/run` with an empty `/run/user/<uid>`, private `/tmp`, only `io.systemd.Resolve` and `stub-resolv.conf` bound back for Allow network (not the folder: `io.systemd.Resolve.Monitor` is 0666), the home read-only with each visible top-level entry bound writable, a linked entry bound only when its realpath is in the home's visible part or under `/mnt`, `/media`, `/srv` (never `/run`, `/var/run`, `/tmp`, `/var/tmp`, `/dev`, `/proc`, `/sys`, the runtime directory, a socket, FIFO or device: those dangle), every script folder read-only, then the script's bytes, the masks, a private tmpfs `~/.cache`, and **last** the tmpfs `/run`, private `/tmp` and `/var/tmp`, fresh `/dev` and `/proc` (ADR-0067 D-3 mount order), hidden Grassfield stores, keyrings and known home sockets, environment scrub; notes: `os.memfd_create` sets close-on-exec, so the stage calls `os.set_inheritable` and seeks to 0 before the exec; `--ro-bind-data` comes after the script folder's read-only bind; the `--exec` stage (non-secret arguments as argv, passwords on the script's stdin). | X3a | L0: the bwrap argv per level equals ADR-0067 D-3's table on a fixture home (visible and hidden entries, a link into `~/.config`, a top-level file); the exec stage's vectors (framing errors refused, passwords never in argv). |
| X3d | Runner, Landlock: the exec stage applies `LANDLOCK_SCOPE_ABSTRACT_UNIX_SOCKET \| LANDLOCK_SCOPE_SIGNAL` through Python `ctypes` at the Confined and Allow network levels, after `bwrap`'s setup and `no_new_privs` and before the script's exec; the stage starts no thread (`landlock_restrict_self` is per thread: checked with `threading.active_count()` and `/proc/self/task`); fails closed when the ABI is below 6, Landlock is absent or a call fails. | X3b | L0: the syscall sequence on a fake `ctypes` layer; ABI 5, `ENOSYS` and `EOPNOTSUPP` refuse to run; Allow access to my session applies nothing. |
| X3c | Confinement probe, for real (`systemd-run`, `bwrap` and Landlock in the dev session, never the owner's live session), under each level: `curl` to a host loopback listener and to an outside address; `getent hosts` of a name only systemd-resolved answers (nss `resolve` and 127.0.0.53); `dbus-send --session` and `--system`; `lpstat -r`; presence of `/run/docker.sock` and `/run/avahi-daemon/socket`; a connection to an Xwayland abstract socket (a test X server when none runs); `hyprctl version`; `systemd-run --user true`; `wl-paste`; `kill -0` of an outside process; creating `~/.zshenv` and `~/.ssh/authorized_keys`; writing into a script folder; writing into a visible folder; **linked top-level entries** pointing to `/tmp`, to `/run/user/<uid>`, to a socket file and to `/mnt/x` (the first three must dangle or stay unwritable and reach nothing, the last one is writable); writing into `~/.cache` (allowed, gone after the run); reading `$XDG_STATE_HOME/grassfield/search-usage.json`; a walk of every visible socket file. | X3d | L1: each probe's result equals ADR-0067 D-3's table for each level (any extra reach fails the test; at the first two levels the socket walk finds nothing outside the private `/run/user/<uid>`); fail closed with a forced refused property and with Landlock forced off. |
| X4 | Modes compact and silent (the row's notice, a HUD the shell posts), exit status handling. | X3c, X7, X9, P11 | Unit: last line selection, failure text; a confined script's own `notify-send` fails (the palette posts instead); L1. |
| X5 | Modes fullOutput (streamed into the detail pane) and inline (refresh while open, ≥ 10 s, ≤ 5 scripts). | X4, P12 | Unit: refresh scheduler stops when Search closes or locks; an unapproved inline script shows "Needs approval" and is not run; a `needsConfirmation` script is never refreshed by itself; L1 screenshot. |
| X6 | Arguments wired: chips → the framed stdin message → non-secret argv, passwords on the script's stdin; percent-encoding. | X3b, P10 | L1: a password value is absent from every process's `/proc/*/cmdline`, `systemctl --user show` of the unit, the user journal and every Grassfield log; the script reads it from stdin. |
| X7 | Approval gate: the approvals store `{path, SHA-256, allowNetwork, allowSession}`, `Commands.run` refusing an unapproved or changed script from every origin (row, quick key, hotkey, `qs ipc call search run`, inline) and opening the approval prompt instead, `needsConfirmation` from every origin, permissions reset when the hash changes, Forget Approval. | X3a | Unit: each origin with an unapproved and a changed script opens the prompt and runs nothing; `needsConfirmation` shown for the hotkey and IPC origins; the permissions dropped on a hash change; imported settings carry no approval. L0: the runner refuses what the store does not hold. |
| X9 | Approval prompt and permission switches: the prompt (title, folder, level), the Allow network and Allow access to my session switches with their warnings (ADR-0067 D-3 wording), the row's level glyph. | X7 | Unit: the switches write the store and are off by default; strings en and fr; L1 screenshot of the prompt at 1.25. Review note (X1/E1a): the script title, folder and file name are drawn as plain text, with the hidden-character set of `PlainText.js`. |
| X8 | Script icons: an emoji as plain text; a file icon read only after approval, only a relative path resolving inside the script's folder to a regular file ≤ 256 KiB (`O_NOFOLLOW`, `O_NONBLOCK`), through `shell/services/image-copy.py`; https never fetched. | X7 | Unit and L0: a link, a FIFO, a path outside the folder, an oversize file and an https URL give the generic glyph; nothing is read before approval. |

**Lane A: local AI** (`shell/search/LocalModel.js`; its QML wrapper and `AiPrompt.js` are not built)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| A1 | Spike + detection: loopback only, `/api/version` and `/api/tags`, cached 60 s, cloud/remote models excluded (method established in the spike from Ollama's API docs), absent → nothing shown. | — | Unit with a fake responder (XHR mocked): a non-loopback URL is impossible to configure; remote models dropped; timeouts. Spike notes in the spec. Opus review with A2. |
| A2 | **Built** (section 3.8). Ask row + streaming answer into the detail pane (NDJSON, over `curl`: ADR-0067 D-4 amended), Stop, Copy, Paste. | A1, P11 | Unit: stream parser (partial lines, errors); the request body contains exactly the typed text; aborted on close and on lock. **Moved here from A1 (ADR-0067 D-4):** the proxy test (`http_proxy`, `https_proxy`, `all_proxy` set to a fake proxy that must see nothing while a loopback responder is reached). **The listener check is re-run right before each POST** (the 60 s detection cache is a time-of-check window). L1 with a fake local server (sandbox-local). |
| A3 | **Built** (section 3.8). Answer actions and the fallback row. | A2, P14 | Unit. |
| A4 | **Built** in José's panel (ADR-0123 D-3, `docs/specs/jose.md` section 5). Conversation (follow-ups), memory only. | A2 | Unit: context window cap, New Conversation clears. |
| A5 | Keep conversations (7 days, 0600 store, Clear). | A4, E4 | Unit: retention pruning, modes, clear. |
| A6 | **Built** (`docs/specs/text-commands.md`). Built-in AI commands (Summarize, Improve Writing, Translate to…, Explain) on `{clipboard}` or an argument, with the "text to send" chip shown before sending. | A2, T1 | Unit: prompts built from templates; nothing sent until Return on the chip view. Opus review. |
| A7 | User-defined AI commands (name, prompt, placeholders) in `commands.json`. | A6 | Unit: placeholders resolved only at run; export excludes nothing secret (no history). |

**Lane E: settings and schema** (`config/schema/grassfield.schema.json`, `apps/settings/`)

| # | Slice | Depends on | Acceptance tests |
|---|---|---|---|
| E1a | Schema keys (ADR-0067 D-8) and the `commands.json` v1 format with its pure validator. | — | Schema tests: defaults, enums; validator vectors (oversize, wrong types, the link allowlist). |
| E1b | `CommandStore.qml`, the one writer of `commands.json` (atomic, 0600, `write-private.sh`), and the `search` IPC item functions for the Settings app (`addItem`, `updateItem`, `removeItem`, `importFile`), refused while locked; `docs/specs/security.md` IPC surface. | E1a | Unit: validation through the IPC path, the 64 KiB cap, refusal under the lock, the file's mode, two quick requests both kept; `tests/security/ipc_inventory.sh`. Review note (X1/E1a): a commands.json that fails validation is kept aside and never overwritten; the store keeps serving the last good copy and writes only after the person agrees. |
| E2 | Settings > Search: Scripts folders (Add Folder…, Open Folder), show Menu Items, show System State, Links list entry. | E1a | `tst_settingssearch.qml` extended; L1 screenshot. |
| E3 | Settings > Keyboard > Text Replacements (macOS pane: table Replace / With, +, −). | E1b, T4 | Unit for the model; L1 screenshot en and fr. |
| E4 | **Built** without the conversations (section 3.8). Settings > José (on/off, model, memory). | E1a, A1 | Unit; L1. |
| E5 | Export Commands… / Import… (and Raycast snippet and quicklink JSON import). | E1b, T2, T4 | Unit: round trip; Raycast fixtures map; approvals and history never exported. |

**The `commands.json` v1 format (E1a; `shell/search/CommandsFile.js`, tests `tst_commandsfile.qml`).** `{"v": 1}` plus seven optional lists (the seventh, `kept`: `docs/specs/keep.md`), each at most 2 000 items, the file at most 256 KiB (262 144 bytes; a bigger file is refused as `too-big` like any other and never truncated), read with the JsonSafety rules; any unknown key, wrong type, out-of-bounds value or duplicate refuses the whole file (the result carries the path and a reason, never a partly accepted file):
- `quickKeys` `{key, command}`: key `^[a-z0-9][a-z0-9 ]{0,15}$` without a trailing space, unique.
- `shortcuts` `{slot, chord, command}`: slot `k1`..`k99`, unique; chord = one to four distinct modifiers of `Super Ctrl Alt Shift` then a key `^[A-Za-z0-9_]{1,32}$` or `code:<n>`, unique ignoring case. Read and used by nothing: the commands' keys are in `shortcuts.lua` (ADR-0097).
- `favorites`: command ids, unique. Command ids match `^[a-z][a-z0-9.-]{0,63}$`.
- `links` `{id: "link.…", name ≤ 80, target, openWith?, args[≤3]: {placeholder ≤ 64, optional?}}`: the target is the ADR-0067 D-7 allowlist (http and https with an ASCII host and no user information, `mailto:`, a local absolute or `~/` path without a parent step or placeholder, a `file:` URL with an empty or `localhost` host turned into its path, or empty with `openWith` for an application alone), at most 2 048 characters; braces only as whole placeholders; a `mailto:` query may carry only `to`, `cc`, `bcc`, `subject` and `body` (names percent-decoded and compared without case; `subject` and `body` once), so no `attach` field can send a file; a path never starts with `//` (a network path to Qt); everything else refused. Whether a path exists, whether `openWith` is listed, and the carrying-data rule are checks of creation and of opening, not of this validator.
- `replacements` `{id: "text.…", replace ≤ 32 without whitespace, with ≤ 16 384}` (tab and line feed allowed in `with`).
- `aiCommands` `{id: "ai.…", name ≤ 80, prompt ≤ 16 384}`.
Names, titles and placeholders are plain labels: no control, bidirectional, zero-width, tag, filler or other hidden character and not only white space (`shell/search/PlainText.js`, tied by a test to the set `shell/lib/PlainLine.js` removes). A shortcut chord counts as a duplicate whatever the order of its modifiers. Ids of links, replacements and AI commands are unique across the file. `ScriptMeta.js` (X1) is strict in the same way: a known header key with a malformed value, a repeated key, a fourth argument, an argument field it does not know, a key repeated inside an argument's JSON, an `authorURL` the link checker refuses (user information, a placeholder, a non-ASCII host) or a header line over 4 096 characters refuses the script; unknown header keys are ignored and never returned; an icon that is not an emoji or a plain relative image path (a URL, an absolute path, a parent step, a hidden file) does not refuse the script, it gives the generic glyph.

**`CommandStore` (E1b; `shell/search/CommandStore.qml`, `CommandsFile.js` request functions, `shell/services/write-private.sh --stdin`, `shell/services/read-import.sh`; test `tests/shell/command_store`).** One instance, owned by `Search`; `data` is always content `CommandsFile.parseText` accepted.
- **Every change goes through the file reader's validator.** The candidate content is serialized and read back by `parseText` before it replaces `data`, so a request is accepted exactly when a file holding it would be (the test compares the two over the link allowlist). Search's own actions use `change(list, item, mode)` and `remove(list, key)` for any list; the IPC functions reach `links`, `replacements` and `aiCommands` only (a key binding is never created over IPC), at most 64 KiB of plain JSON (`{"list", "item"}`; no duplicate key, no integer beyond 2^53).
- **Writes.** `data` changes at once, so two requests in a row both apply, the second on top of the first; the file follows, one write at a time, always the newest `data`, atomically and 0600 in a 0700 directory (`write-private.sh DIR FILE --stdin BYTES`: one argument cannot carry a 256 KiB file). The writes the store made are recognised when the file watcher reports them back; an edit by the person is followed.
- **A file on disk that fails validation is never overwritten** (corrupt, not JSON, a newer version, unknown key, empty, a directory, unreadable). Decision (macOS-like: keep the person's file, say so, never lose it): `status` is `invalid` with `invalidReason`, the store keeps serving the last good content (empty at start), every change and import answers `file-invalid`, and nothing is written. Settings (E2) offers to keep the file aside; the person agrees with `keepAside()`, which renames it to `commands.json.invalid-<time>` (nothing is deleted, `keptAside` names it) and writes the last good content as a new file. The person can do the same rename by hand; a file that becomes valid again is followed.
- **`importFile(path)`** reads only an absolute path of a regular file of the user's, never a symbolic link as its last part, a FIFO, a directory, a device, a file of another user or one over 256 KiB, checks the open file against the path, stops after five seconds, runs nothing; the content must be a valid `commands.json`; links, replacements and AI commands with a new id are added, an id already there is skipped (what is there wins), quick keys, shortcuts and favorites in the file are ignored (counted). The answer is `{"ok": true, "state": "reading"}`; the outcome is read with `importResult()` (counts or a reason, no content).
- **Safety.** No string or key may hold an unpaired surrogate (it has no UTF-8 form; a writer would drop it and wait for bytes that never come). A write that does not end is killed after 10 s and reported (`writeError`); the content stays in memory. The file is written as one line (2 000 items per list must fit the cap). A file made invalid and put back as the store wrote it is valid again.
- **The person edits the file while a store write runs.** The write lands over the edit (an atomic rename cannot be refused), so the store settles it afterwards, the person's text being the newest intent: a **valid** edit becomes the content and is written back as the file exactly as saved (a change queued behind it is dropped, a change acknowledged earlier is replaced); an **invalid** edit is kept in `commands.json.invalid-<time>` (`keptAside`) and the store's file stays. Both set `writeError` to `changed-on-disk` until the next change is written, and a change asked meanwhile answers `changed-on-disk` (ask again).
- **Rate limit of the IPC path** (`tests/shell/command_store_dos`): a token bucket (10 at once, then 5 a second) and a duty cycle: a request that took `ms` of the shell's main thread (measured) keeps the next away for `9 * ms`, then `busy`. Search's own actions are not limited. Measured with a loop of one `updateItem` per event-loop turn on a file of 8 large replacements (about 256 000 bytes, the cap): 3 accepted in 8 s, about 3 700 refused, the store's work 10.5 to 11.3 % of the time, the event loop keeping 75 of 80 beats; the claim is "about one tenth of the main thread", not less. The cost is that quick use meets it (six adds in a row: one accepted; a commit near the cap keeps the next away about 2.6 s): the `busy` answer carries `retryAfterMs` and **an IPC caller (the Settings panes, E2 and E3) must retry after that time** (queue the request, show no error).
- **Locked.** Every item function answers `{"ok": false, "reason": "locked"}` and changes nothing while the session is locked, whichever way it was called.

### 4.2 Waves (owner-visible value first) and parallel lanes

| Wave | Lane P | Lane S | Lane M | Lane T | Lane C | Lane X | Lane A | Lane E |
|---|---|---|---|---|---|---|---|---|
| 1 | P1, P2 | — | M1 | T1 | C1, C2 | X1 | A1 | E1a |
| 2 (commands, actions) | P3a, P3b, P3c | S1, S3, S6 | — | — | C3 | X2, X3a | — | E1b |
| 3 (depth) | P4, P5, P11 | S2, S4, S7, S8 | M2 | T2, T4 | C4 | X3b, X3d, X7 | — | E2 |
| 4 | P6, P7, P9, P12, P8a | S5, S9, S10 | M3 | T3, T5, T11, T9 | C5 | X3c, X9 | A2 | E3 |
| 5 | P8b, P10, P13, P14 | S11, S12 | — | T10 | — | X4, X8 | A4, A6 | E4 |
| 6 | — | S13 (after capture B15) | — | — | — | X5, X6 | A3, A5, A7 | E5 |

Rules: within a wave each lane runs its slices in the order listed; a slice depends only on earlier waves of other lanes or
earlier slices of its lane. P3a to P3c are the first owner-visible change (Actions on every row) and land with S1, S3 and S6 in wave 2,
so the first merged weeks already give: Actions, every system command, window commands and the main toggles.

**Running beside the capture suite (owner decision D-when).** The capture suite's lanes (capture-suite.md §4) touch
`shell/capture/`, `packaging/bin/grassfield-capture`, `apps/screenshot/`, `compositor/` (D1–D3) and the schema. This plan's lanes
touch `shell/search/` (P, S, M, T, C, X, A), `shell/platform/` (P8b, M), `apps/settings/` (E), `apps/clipboard-helper/` (T11)
and the schema; never `compositor/`. With the "one writing
agent per worktree" rule, three palette lanes (P, S, then T or X) can run beside the capture's three without touching the same
files except those in the table below.

### 4.3 Shared files (one slice at a time on each)

| File | Edited by (this plan) | Also edited by |
|---|---|---|
| `config/schema/grassfield.schema.json` | E1a (and E2–E4 additions) | capture suite A, B18, C |
| `shell/search/Search.qml`, `SearchPanel.qml` | lane P; S, M, T, X, A only through provider registration in P2's hook | — |
| `shell/platform/shortcuts/Shortcuts.js`, `docs/specs/security.md` (IPC surface) | P8b, E1b | — |
| `config/hypr/grassfield/bindings.lua` (the commands' keys, from `shortcuts.lua`) | P8a | capture A4 (Shift-Super-2) |
| `shell/platform/SessionConfig.qml` | P8b | — |
| `shell/platform/MenuBridge.qml`, `bridges/menu-bridge/` | M1–M3 | — |
| `apps/clipboard-helper/`, `shell/services/Clipboard.qml` | T11 | — |
| `packaging/arch/PKGBUILD` (the runner script, `ollama` optdepend line) | X3a, A1 | capture B1, B21, B22 |
| `ui/i18n/` (+ `docs/specs/ui-api.md` changelog) | C3 | — |
| `apps/settings/` | E2–E5 | capture B19 (app settings live in the Screenshot app: no overlap expected) |
| `docs/specs/search.md` | P3c (keys), P13, P14 | — |

### 4.4 Review rules
Following the owner's "review every step" rule: an independent reviewer pass after each merged slice. **Opus security review**
(PASS required) for:
- **anything that runs scripts or decides whether one runs:** X2 (discovery checks), X3a, X3b, X3d, X3c (runner, profiles,
  Landlock, probe),
  X5 (inline refresh), X6 (arguments), X7, X9 (approval gate and permissions), X8 (icon files);
- **anything that reads the clipboard or the selection:** T1 (`{clipboard}`), T2 (`{clipboard}` in links), T4, T9, T11 (the
  restore), A6, A7;
- **keystroke injection and key bindings:** T5 (`{cursor}` keys), P8a, P8b (the commands' lines of `shortcuts.lua`, their reader and `search run`);
- **AI prompts with local data:** A1, A2, A6, A7 (loopback-only, listener uid, proxies, what is sent, history);
- **new write surface and imported content:** E1b (the IPC item functions), E5 (import);
- **menu activation for another app:** M2 (activation only for the remembered window).
Nested L1 runs follow the memory rule "nested verifiers need their own worktree".
