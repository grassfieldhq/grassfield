# Search spec · shell-engineer · M2

## Habit and form (cahier des charges § 6.6, R-4.8.5; `docs/design-system.md` § 12.8, § 13; ADR-0068)
- The habit kept: Super+Space opens a floating search field near the top of the screen, typing shows results grouped by kind
  under it (the best result first, inline calculator and conversion answers, apps, commands, Settings pages, documents),
  the arrows move, Return opens, Ctrl+Return shows the file in Files, Esc clears then closes.
- Grassfield's form (lot 5, 2026-12-02; ADR-0067's former target of another system's structure and look is superseded, its
  functional scope kept; the field integrated by the UI audit of 2026-12-09, 5.7, owner decision Q-35): **one panel** of
  Highland Mist (the overlay class) with the Apps panel's floating corner, whose first row is the query's field, the shared
  `SearchField` of Apps and Settings (the field is in the panel, as in Apps, not a separate field above it; the former field
  above the panel, 85 tall with its query at 22, is retired); each group of results opens under its header in 13/600
  (never a heading role: Search is a list, R-5.3.2), each result in the type scale (title body 13, line callout 12); the words are the
  lexicon's (Best Result, Recents, Calm, Updates). The selected result is a neutral fill under the ordinary text colours
  (it stays inside the A2 fill overlay).

## Purpose and non-goals
Providers: apps (DesktopEntries), Grassfield settings pages, calculator, unit conversion, commands
(lock, sleep, restart… as real actions), files (names from the nightly index of `plocate`, names and contents from `localsearch` where it is installed, and a
short walk of the home folder for what neither knows yet), recent documents (`~/.local/share/recently-used.xbel`, read when it changes, a second after the last write, not on each opening; the newest `Files.MAX_RECENT` (400) kept; audit B-20; read and parsed by `shell/search/recent-documents.py` in a process of its own, 5 s at most, never by the GUI thread: only a regular file, and of a file larger than 4 MiB only the last 4 MiB, where applications add; an answer that is not one keeps the list in memory; stability audit ST-C03, `tests/shell/recent_documents.sh`, `tests/shell/recent_documents_shell.sh`). Non-goals: own indexer, web results (a search that finds nothing offers to go to the Store or to the browser).
The clipboard history (⌘4, the Clipboard view) has its own spec: `docs/specs/clipboard.md` (ADR-0034).

## Functional requirements
1. S1 Open/close via IPC `search toggle` (bound to SUPER+SPACE) within 100 ms warm (P4).
2. S2 App results ≤ 50 ms per keystroke on 300 desktop entries; fuzzy + prefix ranking, usage boost.
3. S3 Calculator: arithmetic, parentheses, %, ^, √, constants, written by hand ("12*3=", "5 x 3", "2(3+4)"); result copyable with Return (clipboard via wl-copy, in a transient scope of its own in a real session so that the copied text outlives a restart of the shell: `Apps.helperScoped`, ADR-0011 amendment 2026-11-30).
4. S4 Units: length, mass, temperature, data sizes; currency excluded (needs network).
5. S5 Files: asked asynchronously (max 20 results, ≤ 300 ms on 100k files), stale queries cancelled; a file saved a moment ago is found; accents, case and the order of the words do not count.
6. S6 Keyboard: ↑/↓, Page Down/Page Up (Ctrl+↓/Ctrl+↑) between groups, Tab opens the Actions of the selected row (command-palette.md §3.3, ADR-0067 D-11; Tab moved between groups before palette P3c), Shift+Tab to the last filter chip, Return open (an open app comes forward), Ctrl+Return reveal in Files (an app: a new window), Esc closes Actions, else clears, else closes.
7. S7 Results show icon, name, subtitle (path/category); no network calls.

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| S2/S3/S4 | QML TestCase for ranking, calculator parser, unit converter | L0 |
| S1/S2/S5 | timestamped log scenario in nested (S2, S5: `just gate-search --nested`) | L1 |
| S5 | `localsearch` provider latency test on the owner's index | L2† |
| Form (lot 5; the field integrated, UI audit 5.7) | `tests/unit/tst_searchlexicon.qml` (the lexicon's words in titles, no Apple product name, headers in 13/600 and never a heading role, the field inside the panel (the shared SearchField, its glyph, its keys), the panel's corner and one blur region, every surface the Mist overlay class, the shared ring, no macOS justification in the comments); `tests/unit/tst_searchrows.qml` (the headers as a role of the keyed rows, updated in place; where a row ends with the headers counted); `tests/unit/tst_visualaudit.qml` (the rows in the type scale, at Text Size 1 and 1.3), `tests/unit/tst_shellforms.qml` (`SearchField.glyph`) | L0 |

## Calculator and conversions in the session's language
`Calc.js` and `Units.js` take the session's `Qt.locale()` (`Numbers.js` holds the shared reading and writing): a decimal comma
and grouping spaces are read ("2,5 km en m", "1 000 + 5"; in English a comma between groups of three is grouping; the
apostrophes of Switzerland, "1’234", everywhere), the answer is
written with the language's decimal point and grouping ("19 560", "15,5343 mi"), conversions round by one rule (4 decimals
from 1 up, the integer part never rounded, 4 significant digits below 1; exponent form beyond 1e15 and under 1e-6), the
connectors are in, to, as, -> everywhere and also en, vers in French, and French unit names (kilomètres, pouces, pieds, livres,
onces, grammes, octets, ko, Mo, Go, To, Kio…) are understood; in French the answer's unit is French too (`Units.label`: "5 000 Mo",
"21 jours", "6,5617 pieds"; the international symbols stay, and a temperature always has its degree sign, "68 °F"). A calculation
is read as people write it: a final "=", an "x" between two numbers, "**", "√", no sign before a parenthesis ("2(3+4)"). A command and a Settings page of the same title are one row (the
command); in French the Settings page reads "Écran verrouillé" and the command "Verrouiller l’écran". Tests: `tst_searchunits`,
`tst_searchcalc`, `tests/shell/search_locale`.

## Timers and reminders
"timer 10 min", "rappel 15 h appeler Awa": one row before everything else ("Timer", "Reminder"), which Return sets (`docs/specs/notifications.md`,
"Timers and reminders"; `Countdowns.read`). Without the word ("10 min") Search converts, as before. The words come with
Settings > Search > Commands.

## Known limitations
- The contents of documents are searched only where `localsearch` is installed and has indexed them (Omarchy 4.6 does not install it); its indexer runs in the session since `XDG_SESSION_CLASS=user` reaches the user manager (`packaging/uwsm/env-grassfield`). It reads the Desktop, Documents, Downloads, Music, Pictures and Videos folders and the top of the home folder, on the power adapter only, and gives way to everything else (ADR-0027, amendment 3). On battery it reads no contents: a new document is found by its name, by its contents once on the adapter (ADR-0027 amendment 4).

## Implementation notes (v1, `shell/search/`)
- Files: `Calc.js`, `Units.js`, `Ranking.js`, `Files.js` (pure, unit-tested in `tests/unit/tst_search*.qml`), `Search.qml` (state, providers, activation, IPC), `SearchPanel.qml` (layer-shell window `grassfield-search`, keyboard exclusive, blur region, one per screen, shown on the focused screen).
- IPC target `search`: `toggle()`, `open(text)`, `close()`, `query(text)` (sets the query without opening), `status()` (JSON of visible groups).
- Groups: Best Result (best app, else command, else document; a command of the application's menus when it is a better name for the words, docs/specs/command-palette.md "M2 and M3 as built"; absent when an inline answer exists; "Top Hit" before lot 5), Calculator, Conversion, Applications, Commands, Settings, In <the application Search opened over>, Documents, Recents ("Recent" before lot 5, R-4.8.5). Each group opens under its header (below, Rows). An empty query shows no results at all (the field alone until the first keystroke; there is no browse row to keep); documents, recent ones included, appear from the first keystroke.
- Calculator never uses eval/Function: own tokenizer and recursive-descent parser, depth limit 250, input limit 200 chars, function/constant lookup by `switch`.
- A query is 1,024 characters at most (`SearchPanel.qml`, `queryMaxLength`: the field takes no more, typed, pasted or dictated), and `Calc.answer` reads nothing longer (`MAX_INPUT`): what it does before the grammar's own limit costs the square of the length (60,000 spaces held the shell for 3 s; the stability audit of 2026-12-30, ST-V04). Test: `tests/unit/tst_searchcalc.qml` `test_aLongInputIsRefusedAtOnce`, `tests/unit/tst_searchrows.qml` (the field's limit, read from the source).
- Files (ADR-0027, amendment 1; R-6.13.4: what exists is found): `shell/search/find-files.py`, one process at a time for a query under `timeout -k 1 8` (ended with the query, and it ends what it runs), asks three sources at once, 1.5 s at most, and prints one line per result (folder or file, time of its last change, path):
  - `plocate -i -b`, one pattern a word (plocate wants them all), each letter with its accents (`r[eéè…]s[uù…]m[eéè…]`), the names read again without accents ("resume", "budget rapport", "facture elec" find their document; audit S1-09);
  - `localsearch search -l 60 -- query` (never `-f`, which answers by the names only since 3.12), whose results may answer by their contents only;
  - a walk of the user's XDG folders, then of the rest of the home folder, the folders changed last first, at most 0.25 s, 30,000 names and 7 levels, never into another disk nor a folder a program fills by itself: `plocate`'s list is made once a day, so what was saved, downloaded or renamed since is only found there (audit A4-23).
  Each answer shows as soon as it is there (ADR-0027, amendment 1, point 1; gate P4): the program gives its results in parts that an empty line ends, each result once. The first part is what the index names and what the walk found in 0.04 s (`FIRST_SECONDS`: it starts with the person's own folders, so a file saved a moment ago is there, and the best result seldom changes after it); then the rest of the walk; then a source that took longer. The selection stays on its file when more come, and a part that changes nothing of the list draws nothing. Until 2027-01-01 nothing showed before the walk's quarter of a second had passed and `localsearch` had answered. Tests: `tests/shell/find_files.sh`, `tests/shell/search_files_time.sh`.
  From one key to the next, the files found for the words before whose name holds the new words too stay on the screen, in their new order (`Search.keepFiles`), and a first search whose words only grew, or lost their end, goes on until the one of the new words starts: what it finds is read with the new words (`renewFiles`). Until 2027-01-01 each key emptied the list, and a word typed without a pause showed no file before its end. Until its words have had their first answer, a row that the person did not choose gives way to the best one; a row they chose stays. Nothing is kept once Search closes. Test: `tests/shell/search_files_time.sh`.
  The same program then reads the whole home folder (`--whole`: the same rules for the names, 32 levels, the folders a program fills by itself last, at a low priority, 2 s at most, in a scope of its own: `Apps.readerScoped`, ADR-0006 amendment 2026-12-28) and adds what it finds; "Nothing found" waits for it, and says when it did not reach the end.
  Results are limited to `$HOME`, exclude hidden path segments and what is no longer there. At most 60 candidates of each source (120 of the index, 1500 of the whole folder) are ranked (see "File ranking") and the best `Tokens.searchMaxFiles` (20) are shown. Dev knobs: `GRASSFIELD_SEARCH_ROOT`, `GRASSFIELD_SEARCH_PLOCATE_DB`. Test: `tests/shell/find_files.sh`.
- A document wears the icon the desktop and Files give it (`Apps.typeIcon`: its type in the shared MIME database), a folder the folder's, a picture its own look (`ThemeIcons.fileSource`, and `pictureContent` for its changes; audit A4-24).
- Ctrl+Return on a document (`Apps.showInFiles`, `shell/services/show-items.sh`): the item selected in its folder, through the desktops' common request `org.freedesktop.FileManager1.ShowItems`, when a program of Grassfield answers it, else by Files itself (`grassfield-files --select`), as a capture's and a Dock tile's Show in Files (another file manager that holds the name is never started: one for every folder). Test: `tests/shell/show_items.sh`.
- Usage boost: `$GRASSFIELD_STATE_HOME` or `$XDG_STATE_HOME/grassfield/search-usage.json`, mode 0600, directory 0700, at most 500 apps (by desktop id) and, capped apart so they never push the apps out, 200 files opened from Search (`file:<path>`), the most recent of each kind. Version 2 (2026-11-05): each entry is `{count, last, weight}`; a pick adds 1 to the weight decayed since the last pick (half-life `USAGE_HALF_LIFE_DAYS` = 14 days, weight capped at 50, a decayed weight under 0.01 counts as nothing) and the boost is `min(20, 5·log2(1 + decayed weight))`, so it fades when an app or a file is no longer used. A version 1 file (`{count, last}`) is migrated on read (weight = count, capped, decaying from its last pick); the next pick writes version 2. A newer version is read as empty.
- File ranking (2026-11-05): the Documents group orders the provider's candidates with `Ranking.rankFiles` (pure,
  `tests/unit/tst_searchranking.qml`), on the scale of the app scores. Inspired by Project Luma's luma-search ranking
  (Apache-2.0; mechanism only, no code copied).
  - Text: the best of the whole name and the name without its extension (`textScore`: 100 exact, 80 prefix, 65 word prefix,
    50 substring, ≤25 fuzzy); a query of several words matches when every word does (0.8 of the weakest); a file found by
    its content only (localsearch) scores 10.
  - Junk names, at most 40 in all: an editor backup (`name~`, `#name#`) 26; a backup extension (`.bak .old .orig .tmp .swp
    .swo .part .crdownload .rej`) 26; a duplicate mark (`(2)`, ` copy`, ` copy 3`, ` - Copy`, ` (copie)`, ` - copie 2`) 20;
    the first junk word of the name (camelCase and digits split words), English and French: backup(s)/bak/bck/bkp/copy/tmp/
    autosave/sauvegarde(s)/copie 22, old/temp/conflicted/temporaire(s)/conflit 20, orig/ancien(ne)(s) 18, stale/obsolete/
    vieux/vieille/périmé 16, archived 12. A word or extension the query touches is not junk (a search for "backup" wants the
    backups).
  - Location: below the home, two levels are free (`~/Documents/a.txt`) and each further level costs 3 (at most 18); a path
    outside the home costs 12; a generated, cache or hidden folder on the way (node_modules, __pycache__, cache, build,
    builddir, _build, dist, target, obj, venv, site-packages, vendor, deps, cmakefiles, rpmbuild, buildroot, tmp, temp,
    bower_components, __macosx, `.anything`) costs 45. The result's own name is not judged as a folder (a folder named
    "build" answers "build").
  - XDG folders: +20 for one of the user's Desktop, Documents, Download, Music, Pictures, Videos folders, +8 for what lies in
    one. They are read from `$XDG_CONFIG_HOME/user-dirs.dirs` (`Files.parseUserDirs`, followed live), so they carry the
    user's language ("Téléchargements"); without that file no folder is favoured (no English name is assumed); a folder set
    to the home itself (xdg-user-dirs' "off") is ignored.
  - Usage: the decayed boost above, for the files opened from Search (Documents or Recent, `file:<path>`). Delete Search
    History forgets them with the apps.
  - Order: score, then the shorter path, then code unit order. Cost (S2/P4): `test_filePerformanceOn300Paths` ranks 300
    paths with 50 usage records in about 6 ms in the container (limit 50 ms); it runs once per file answer, not per
    keystroke. The app ranking with a usage record per app (`test_performanceOn300Entries`) stays about 2.5 ms per keystroke.
- Apps: entries with NoDisplay, or hidden by OnlyShowIn/NotShowIn for `$XDG_CURRENT_DESKTOP`, are not listed. Search uses the same list as the Apps window (`Apps.isListed()` in `shell/services/Apps.qml`, fed by `shell/apps/hidden-entries.sh`); the list is rebuilt, debounced, when desktop entries change and Search re-ranks on `Apps.listChanged`.
- "Use My Phone as a Camera" and "Scan with My Phone" ("webcam", "scanner un document"…) open the panel of `docs/specs/phone-camera.md`.
- Commands: Emoji & Characters opens the emoji panel ("emoji", "smiley", "symbole"…). The five system commands understand the everyday words of both languages whatever the session's ("mettre en veille", "éteindre l'ordinateur", "se déconnecter", "reboot"; `Commands.SYSTEM_WORDS`). Sleep, Restart, Shut Down, Log Out reuse `Power` and the confirmation dialogs. Lock Screen (REQ-SRCH-PRV-d2) asks the security process, which holds the lock, through `SessionState.requestLock("search")` (the System menu calls the same function); `Search.lockAvailable` is true.
- Settings pages provider (REQ-SRCH-PRV-d1; cahier § 6.6: Search finds the Settings pages): every page of Grassfield Settings this machine has (Battery with a laptop battery, Energy without; Mouse and Trackpad both, Settings opens the one it has), its sub-panes included under their hub's name ("Settings › Accessibility"), in a "Settings" group and as Best Result when it wins. Return opens Settings on it (`SettingsApp.openSection(id)`, `grassfield-settings --section=<id>`). The list, its words and the matcher are **one file shared with Settings' own sidebar search**, `ui/Grassfield/Ui/SearchIndex.js` (usage audit of 2026-12-24, T3; until then the shell offered 25 of the 44 pages, with words of its own). It holds places inside a page too (`SearchIndex.placesOf`: Change My Password, Text Size…; `docs/specs/settings.md`), opened by the same call with `<page>#<place>`. A fourth filter chip "Settings" joins Applications, Commands and Documents. Tests: `tests/unit/tst_searchindex.qml`, `tst_searchsettings.qml`, `tst_searchlexicon.qml`, `tests/shell/search_answers`.
- People and numbers to call (`Callees.qml`, `Callees.js`; docs/specs/connect.md CN-26, ADR-0111), while a phone's calls come to this computer: a group "Calls" after the Settings pages. Grassfield Connect holds the contacts and answers with five people at most; Search keeps none of them. Return runs such a row only when the query asks for a call by a verb ("call ewa", "appeler ewa"; a noun is not an order) and nothing here begins with these very words, or once the row is chosen. A number asked for comes first, whoever has these digits in theirs. Test: `tests/shell/search_call.sh`.
- How a query is read (`SearchIndex`, for the pages and the commands): case, accents, hyphens, apostrophes and spaces do not count ("wifi" = "Wi-Fi", "ecran" = "Écran"); the words come in any order and the small ones ("le", "the") are dropped; everyday words of English and French find a page whatever the session's language ("mode sombre", "second screen"); a word matches at the start of a word, never in its middle ("fich" is not in "Afficher"). Scores: the same text 100, its beginning 80, the words in a row 65, scattered 63, a keyword at 0.8 of that. When nothing at all matches as typed, one slip is forgiven in words of four letters or more whose first letter is right, for pages, commands and app names; a document or a recent item whose name holds what was typed is a match too, and once the files have answered it puts the forgiven slips away.
- A noun is not an order: a command that would switch off or cut what its name says (`cuts`: the toggles that are on, Airplane Mode while it is off, Mute) is never the Best Result nor the selected row for a query that only names the thing ("wifi" gives the Wi-Fi page); with a verb ("turn wifi off", "couper le wifi"; `SearchIndex.asksForAction`) it comes first. The same for a command that the query names only by a word that is not its own (`own` in `Commands.js`): "heure" and "demain" do not turn Calm on, "ordinateur" does not lock or suspend ("mettre l'ordinateur en veille" does). When it is all there is, no row is selected until Down.
- An app that is open comes forward (its most recent window, on that window's own Desktop, once Search's layer is gone) instead of starting again: `Apps.open(entry, surface)` in `shell/services/Apps.qml`, the one function of Search, the Apps grid and the Grassfield menu (Recents; Settings… through `SettingsApp.open`). Ctrl+Return, or Tab and New Window, opens another window (the entry's own New Window action, else the app started again). Test: `tests/unit/tst_applaunch.qml`.
- Script commands (command-palette.md, lane X) are listed only once their gate and runner are connected (`Search.scriptRunner`, off): a row that can only say that it cannot run is not offered.
- The results list is keyed (`Search.rowModel`, `KeyedRows.js`): a result that stays from one keystroke to the next keeps its row delegate, only new results make one (audit B-05). What only a clipboard row shows (its page or picture, its app's badge, its two buttons) is made for a clipboard row alone: on every row it was half of the cost of a search's list. The panel's height glides, its legibility floor judged over its height at rest.
- Rows (lot 5, cahier § 6.6, `docs/design-system.md` § 12.8): one row per result; **the first row of each group draws the
  group's header above itself**: the group's title in 13/600 (`typography.headlineSize`, `typography.titleWeight`) in the
  text colour (`docs/design-system.md` § 12.21), level with the icons, in a band `search.groupHeaderHeight` 32 tall (the text on its bottom, `spacing.xs`
  above the row), an accessible Heading; each row also says its group (its accessible description). The headers are a role of
  the keyed rows (`header`, `KeyedRows.headers`), so the row index stays the result index: Page Down and Page Up move between
  the groups as before and bring a group's header to the top with its first row, `status()` reports the groups, the list scrolls
  to its top while the selected row is in the first screenful (`KeyedRows.rowBottom`). The Clipboard view has no headers (its
  field says "Clipboard"). The rows are in the type scale (UI audit 5.7: they were 63 tall in 17 / 15): the title in the body role
  (`search.titleSize` ref `typography.bodySize`, 13) and its line in the callout role (`search.subtitleSize` ref
  `typography.calloutSize`, 12), `search.rowHeight` 48 tall (two lines at Text Size 1.3 with `spacing.xs` above and below; in every density its two lines keep that room,
  so 42 in Compact and 38 in Dense, where 36 put them under the selection ring: audit of January 2027, VQ-030), the
  36 icon tile `search.rowIconInset` 24 and the text `search.rowTextInset` 72 from the panel's edge (each `spacing.md` past the
  one before, so the text follows the tile when a density makes it smaller); the selected row `search.rowInset` = `spacing.md` from the panel sides, its corner nested in the panel's
  (`search.rowRadius` = `search.panelRadius` − `search.rowInset`, 6), a neutral fill (`colors.fill` at `search.selectionFillOpacity`, ordinary text colours, inside the A2
  material fill overlay) with the one selection ring inside its edge (Grassfield.Ui's `SelectionRing`, `inside`; `search.selectionRingWidth`, ref
  `selection.ringWidth`, in
  the horizon line's colour or the text colour where that falls under 3.5:1 on the Mist; UI audit 5.7: the fill alone was about
  1.14:1). Tests: `tests/unit/tst_selectionroles.qml`, `tests/unit/tst_searchrows.qml`, `tests/unit/tst_searchlexicon.qml`.
- Field, integrated (UI audit of 2026-12-09, 5.7: the field stood 85 tall above the panel with its query at 22, the
  dimensions of another system's search; owner decision Q-35; cahier des charges § 6.6 and § 6.9): ONE panel, 520 wide
  (`search.width`, § 12.8), its top at `search.topFraction` (ref `launcher.topFraction`, 0.157 of the screen: where Apps opens),
  Highland Mist of the overlay class with the floating corner `search.panelRadius` (ref `radius.panel`, 18: the Apps panel's;
  the clipboard preview beside it takes the same) and one blur region. Its first row is the query's field: the shared
  `SearchField` (the field fill, its capsule `toolbar.searchHeight` 26 tall, the glyph at its start, its clear button while
  there is text, the placeholder in the secondary colour, at the body size), `search.fieldInset` (ref `spacing.lg`) from
  the panel's top and sides; the Clipboard view gives it the clipboard glyph and "Clipboard" (`SearchField.glyph`). The field
  keeps the text focus while Search is open, so its own ring stays off (`focusRing: false`): the caret marks it, and the zones
  (chips, More, Not Now, Allow) move the shared ring. At the row's end, outside the field: the Clipboard button while the field
  is empty, the More button in the Clipboard view (its ring the shared FocusRing, R-8.3; its menu hangs under it). Under the
  field, `spacing.sm` below it: the chips (`search.chipBottom` = `spacing.xs` above the first result), the results, "No
  Results", the first-use prompt or the footer; with nothing to show, the panel is the field's row, the field as far from the
  panel's foot as from its top. The keys, the accessible names ("Search", "Clipboard" and their descriptions) and every
  behaviour of the field are kept.
- Motion (`docs/design-system.md` section 8, lot D): the panel and the Clipboard view's preview fade in over `motion.fast` and,
  closed, fade out where they stand over `motion.normal` on `motion.curveExit` (a centred panel has no edge to go back to; under
  Reduce Motion both fades are within `motion.reducedMax`). `shell/platform/PanelMotion.qml` owns it (`SearchPanel.panelMotion`,
  `enter: "fade"`, `fades: true`). The window stays mapped through the fade (`SearchPanel.mapped`), its input mask and keyboard
  follow `shown` (a late press is swallowed), its blur goes as the fade starts, and the view resets once it is unmapped
  (`Search.released`, U9). The compositor adds no fade (`windows.lua`, `gf-panels-no-anim`). Tests: `tests/unit/tst_panelmotion.qml`,
  `tests/shell/panel_exit_wiring.sh`.
- Latency is logged by the shell: `search open->visible N ms` (IPC call to first frame), `search keystroke->results N ms` (computed, without the
  render) and `search keystroke->files N ms, M files via <index | the disk | contents | filters>`: from the key to the frame that shows the first
  files of the query, once per query, only for a typed one, only when files are found and only when none was there with the key itself (`FilesFrame.qml` listens to the window's frames while files
  wait to be shown, and asks for none). No line holds a word of the query. Gate P4 judges them (`docs/testing/gates.md`). Test:
  `tests/shell/search_files_time.sh`.
- The pointer selects a row only when it moves (`PointerGate.js`, `SearchPanel.pointerMoved`): the panel opening under a pointer
  at rest, or results arriving under it while typing, leave the selection on the best result, so Return opens what the keyboard
  chose. A click on a row still opens it. Test: `tests/unit/tst_searchpointer.qml`.

- Filter chips (F2c): with a query that has results in two or more of Applications, Commands and Documents (files and recents), a chip row sits under the field (`Filters.js`; the capsule is the Apps category chip). A click narrows the results to that kind (the Best Result joins its kind; inline answers are hidden) and a second click clears it; a new query clears it. The commands of the application's menus go with Commands. IPC `search filter <apps|commands|documents|"">` is the test hook. The field keeps the text focus; the chips are reachable by keyboard: Shift+Tab (from the field or the results; palette P3c, it was Tab past the last result group) moves the focus ring to the last chip (reverse order), Left/Right/Home/End move along them, Space or Return selects or clears, Esc or Tab past the last chip returns to the field, and any other key (typing, Up, Down) leaves the chips and acts on the field. The ring is the shared outside accent ring (`control.focusOutline`). Test: `tests/shell/search_chips`. The `filter` hook answers only in a visual fixture session (`VisualFixtures.active`).
- The Help (`Commands.helpPages`; pages and words in `shell/overlay/HelpPages.qml`, docs/specs/menubar.md, Help; shown with Settings > Search > Commands): "aide", "help" or "guide" opens it, and a question ("comment partager l'écran", "help windows") opens the page that answers; asked so, it may be the best result. Words of a page alone ("trois doigts") list it, under the header "Help", only when no app, command or Settings page answers them, and Return does not run it by itself. Three pages at most; no typo is forgiven.
- Nothing found (audit A13-06): once the files have answered too (`filesAnswered`), a group titled "No Results for “query”" holds two rows, Search the Store (when the Store is installed; `grassfield-store --page=search:<words>`) and Search the Web (`Apps.searchWeb`, `shell/services/search-web.sh`: the default browser with the search engine chosen there; a browser that cannot be asked so opens duckduckgo.com). When the disk was not read to its end (`filesStopped`), a first row says so and opens Files, which searches one folder to its end. No row is selected, so Return after a slip opens nothing; Down takes the first. Say and Ask (docs/specs/command-palette.md section 3.8) are offers and no result: their rows stand under these two. Apps says the same with two buttons (apps.md). Test: `tests/shell/search_web.sh`, `tests/shell/search_answers`.
- Clipboard view (ADR-0034, `docs/specs/clipboard.md`): ⌘4 in the field (Super+4, forwarded as Ctrl+4), the Clipboard button right of the empty field, or Super+Ctrl+V (IPC `search clipboard`, opening only through `show()`) switch the same window to the clipboard history: the clipboard symbol and "Clipboard" in the field, the More button, the history's rows, the row and More menus and a preview panel beside the results. Backspace in the empty field returns to the results. Test: `tests/shell/search_clipboard`.

## Find: a sentence about a file (lot 13, slice 5.2; ADR-0094 D-13 and D-15)
"The quote of last week", « le bail qui parle de garantie décennale »: the sentence becomes words, what the file holds, a
kind and a date, and Files searches with them. No model takes part: `Find.js` reads English and French, both always, with
lists of words and dates, so it works with no model installed and nothing leaves the computer.
- **What is read.** A date or a period (today, an hour ago, last week, in June, since Monday, 12 June, between March and May,
  the week of 9 November, last summer, the first quarter; seasons are those of the calendar, the other way round in the
  south; weeks start on the locale's day, 6/12 is read in the locale's order), which is that of the last change unless the
  sentence says opened, created, made, downloaded or received; what the file holds ("that says…", "containing…", « où figure…
  », a phrase in quotes after "with"); a kind of Files; and the words left, looked for in the names. The end of a name ("logo
  png") stays a word, more exact than a kind. A picture taken or a page scanned counts as changed that day: a copy keeps that
  date, not the one of its creation. A word that is not understood stays a word.
- **What is not.** A calculation, a question that asks for no file, a kind or a date alone, more than 200 characters or 8
  words, a year at the end of a name ("invoice 2024" is a name), and words with a typing mistake.
- **The search** is the one of Files: `grassfield-files --search <location>` (ADR-0027, amendment 2), started 0.1 s after the
  last key, 0.6 s when what files hold is asked, stopped by the next key and by closing Search. Its files join Documents:
  those whose name is the sentence as written come first, then the ones it found, by name when there are words, else the
  newest first; at most 20, none outside the home folder and none hidden.
- **The filters are shown** in a last row, "Search in Files": "quote · Modified last week", then "Searching…", "Show in
  Files, where each filter can be changed", or what is missing (no file, stopped before the end, contents that can't be
  read). Return opens Files on the same search, each filter in its own row there. A result is a file, never an answer.
- **When it may be something else** (a kind and words, "video editor"; words and a day, "restart the computer tonight"; a
  month at the end, "devis cuisine avril", which may be a name: Documents looks for it as written), the row shows only when a
  file was found, and nothing is searched when an app, a command or a setting matches.
- Settings › Search › Documents off: nothing is read as a sentence.
- Tests: `tests/unit/tst_searchfind.qml` (the reading), `tests/shell/search_find.sh` (the real Search against a stand-in for
  Files), `tests/unit/files/tst_search.cpp` (`SearchCommandLine.*`).
- **Measured** on 360 sentences in three sets of 120 (315 about a file, 45 about something else), each set written by a
  separate model session that had not seen the lists of words nor the other sets: `tests/fixtures/find/sentences.json`. Read
  whole as their author meant (words, phrase, kind and days) before the reader learned from the set: 51, then 69, then **76
  of 105**; that last number is what to expect of new sentences. With what each set taught: 99, 98 and 99 of 105, which the
  test holds. Of the 45 others, 1 shows a row with no file found. What stays wrong is mostly a typing mistake in the very
  word that says the kind ("spredsheet"), Easter, and a name that holds the word of a kind ("contrat prestation photo"): the
  row says how the sentence was read, and Files changes it. Not measured: people. The sentences come from models told to
  write as people do.

## Settings > Search (2026-10-26)
Settings > Search chooses which kinds of results Search shows: `search.showApps`,
`showDocuments` (no file search runs while it is off, and the results already in are dropped),
`showRecents`, `showCalculator`, `showConversions`, `showSettings`, `showCommands` (the menus' commands too); a kind turned off never shows, the Best Result
included. Delete Search History writes `search.historyResetAt` (milliseconds); the shell forgets the results picked before it
(`Ranking.forgetUsageBefore`), in memory and in `search-usage.json`, also when the deletion happened while it was not running.
Tests: `tests/shell/search_chips` (the switches and the deletion on the real controller), `tests/unit/tst_searchranking.qml`.
The clipboard history's group comes last (ADR-0034 step 3, `docs/specs/clipboard.md` CB-13): Results from Clipboard, the time
the history is available (30 minutes, 8 hours, 7 days), Keep clipboard history after logging out, and Clear Clipboard History…
(asks first; "Also delete pinned items" deletes the pins too). Test: `tests/unit/tst_settingssearch.qml`.

