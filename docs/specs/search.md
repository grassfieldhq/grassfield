# Search spec · shell-engineer · M2

## Habit and form (cahier des charges § 6.6, R-4.8.5; `docs/design-system.md` § 12.8, § 13; ADR-0068)
- The habit kept: Super+Space opens a floating search field near the top of the screen, typing shows results grouped by kind
  under it (the best result first, inline calculator and conversion answers, apps, commands, Settings pages, documents),
  the arrows move, Return opens, Ctrl+Return shows the file in Files, Esc clears then closes.
- Grassfield's form (lot 5, 2026-12-02; ADR-0067's former target of another system's structure and look is superseded, its
  functional scope kept; the field integrated by the UI audit of 2026-12-09, 5.7, owner decision Q-35): **one panel** of
  Highland Mist (the overlay class) with the Apps panel's floating corner, whose first row is the query's field, the shared
  `SearchField` of Apps and Settings (the field is in the panel, as in Apps, not a separate field above it; the former field
  above the panel, 85 tall with its query at 22, is retired); each group of results opens under its header in Inter 13/600
  (never Fraunces: Search is a list, R-5.3.2), each result in the type scale (title body 13, line callout 12); the words are the
  lexicon's (Best Result, Recents, Calm, Updates). The selected result is a neutral fill under the ordinary text colours
  (it stays inside the A2 fill overlay).

## Purpose and non-goals
Providers: apps (DesktopEntries), Grassfield settings pages, calculator, unit conversion, commands
(lock, sleep, restart… as real actions), files (localsearch/TinySPARQL via `localsearch` CLI or D-Bus;
`plocate` fallback), recent documents (`~/.local/share/recently-used.xbel`, read when it changes, a second after the last write, not on each opening; the newest `Files.MAX_RECENT` (400) kept; audit B-20). Non-goals: own indexer, web search.
The clipboard history (⌘4, the Clipboard view) has its own spec: `docs/specs/clipboard.md` (ADR-0034).

## Functional requirements
1. S1 Open/close via IPC `search toggle` (bound to SUPER+SPACE) within 100 ms warm (P4).
2. S2 App results ≤ 50 ms per keystroke on 300 desktop entries; fuzzy + prefix ranking, usage boost.
3. S3 Calculator: arithmetic, parentheses, %, ^, constants; result copyable with Return (clipboard via wl-copy, in a transient scope of its own in a real session so that the copied text outlives a restart of the shell: `Apps.helperScoped`, ADR-0011 amendment 2026-11-30).
4. S4 Units: length, mass, temperature, data sizes; currency excluded (needs network).
5. S5 Files: query localsearch asynchronously (max 20 results, ≤ 300 ms on 100k files), cancel stale queries.
6. S6 Keyboard: ↑/↓, Page Down/Page Up (Ctrl+↓/Ctrl+↑) between groups, Tab opens the Actions of the selected row (command-palette.md §3.3, ADR-0067 D-11; Tab moved between groups before palette P3c), Shift+Tab to the last filter chip, Return open, Ctrl+Return reveal in Files, Esc closes Actions, else clears, else closes.
7. S7 Results show icon, name, subtitle (path/category); no network calls.

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| S2/S3/S4 | QML TestCase for ranking, calculator parser, unit converter | L0 |
| S1/S2 | timestamped log scenario in nested | L1 |
| S5 | `localsearch` provider latency test on the owner's index | L2† |
| Form (lot 5; the field integrated, UI audit 5.7) | `tests/unit/tst_searchlexicon.qml` (the lexicon's words in titles, no Apple product name, headers in Inter 13/600 and never Fraunces, the field inside the panel (the shared SearchField, its glyph, its keys), the panel's corner and one blur region, every surface the Mist overlay class, the shared ring, no macOS justification in the comments); `tests/unit/tst_searchrows.qml` (the headers as a role of the keyed rows, updated in place; where a row ends with the headers counted); `tests/unit/tst_visualaudit.qml` (the rows in the type scale, at Text Size 1 and 1.3), `tests/unit/tst_shellforms.qml` (`SearchField.glyph`) | L0 |

## Calculator and conversions in the session's language
`Calc.js` and `Units.js` take the session's `Qt.locale()` (`Numbers.js` holds the shared reading and writing): a decimal comma
and grouping spaces are read ("2,5 km en m", "1 000 + 5"; in English a comma between groups of three is grouping), the answer is
written with the language's decimal point and grouping ("19 560", "15,5343 mi"), conversions round by one rule (4 decimals
from 1 up, the integer part never rounded, 4 significant digits below 1; exponent form beyond 1e15 and under 1e-6), the
connectors are in, to, as, -> everywhere and also en, vers in French, and French unit names (kilomètres, pouces, pieds, livres,
onces, grammes, octets, Ko, Mo, Go, Kio…) are understood. A command and a Settings page of the same title are one row (the
command); in French the Settings page reads "Écran verrouillé" and the command "Verrouiller l’écran". Tests: `tst_searchunits`,
`tst_searchcalc`, `tests/shell/search_locale`.

## Known limitations
- File results depend on localsearch indexing settings of the user.

## Implementation notes (v1, `shell/search/`)
- Files: `Calc.js`, `Units.js`, `Ranking.js`, `Files.js` (pure, unit-tested in `tests/unit/tst_search*.qml`), `Search.qml` (state, providers, activation, IPC), `SearchPanel.qml` (layer-shell window `grassfield-search`, keyboard exclusive, blur region, one per screen, shown on the focused screen).
- IPC target `search`: `toggle()`, `open(text)`, `close()`, `query(text)` (sets the query without opening), `status()` (JSON of visible groups).
- Groups: Best Result (best app, else command, else document; absent when an inline answer exists; "Top Hit" before lot 5), Calculator, Conversion, Applications, Commands, Settings, Documents, Recents ("Recent" before lot 5, R-4.8.5). Each group opens under its header (below, Rows). An empty query shows no results at all (the field alone until the first keystroke; there is no browse row to keep); documents, recent ones included, appear from the first keystroke.
- Calculator never uses eval/Function: own tokenizer and recursive-descent parser, depth limit 250, input limit 200 chars, function/constant lookup by `switch`.
- Files (ADR-0027, amendment 1; R-6.13.4: what exists is found): `localsearch search -f -l 60 -- term` and `plocate -i -b` are asked together and their answers shown as they come; once both have answered, `find` completes them on the disk (`Files.diskArgv`: from `$HOME`, one file system, no link followed, nothing hidden, 32 levels, the term as plain text), so a file downloaded since plocate's daily update is there. The walk ends after 2 s or 1500 names (`Files.DISK_LINES`); measured 0.13 s on a home of 197 000 items in the page cache. When it was stopped and nothing was found, the notice says so. Results are limited to `$HOME` and exclude hidden path segments. The 60 candidates (`Ranking.FILE_CANDIDATES`) are ranked (see "File ranking") and the best `Tokens.searchMaxFiles` (20) are shown. argv arrays only, wrapped in `timeout 2`, stale queries ignored by sequence number. Dev knobs: `GRASSFIELD_SEARCH_ROOT`, `GRASSFIELD_SEARCH_PLOCATE_DB`.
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
- Apps: entries with NoDisplay, or hidden by OnlyShowIn/NotShowIn for `$XDG_CURRENT_DESKTOP`, are not listed. Search uses the same list as the Apps window (`Apps.isListed()` in `shell/services/Apps.qml`, fed by `launchpad/hidden-entries.sh`); the list is rebuilt, debounced, when desktop entries change and Search re-ranks on `Apps.listChanged`.
- Commands: Sleep, Restart, Shut Down, Log Out reuse `Power` and the confirmation dialogs. Lock Screen (REQ-SRCH-PRV-d2) locks through the lock module (`Lock.lock("search")`, the singleton behind the `lock` IPC target of shell/security/lock; the System menu calls the same function); `Search.lockAvailable` is true.
- Settings pages provider (REQ-SRCH-PRV-d1; cahier § 6.6: Search finds the Settings pages): typing a page name or one of its keywords (title scores like a command, keywords at 0.8 of that) lists the page in a "Settings" group (also as Best Result when it beats the best app and command) and Return opens Grassfield Settings on it (`SettingsApp.openSection(id)`, `grassfield-settings --section=<id>`). Pure matching in `shell/search/SettingsPages.js` (page ids = the Settings sections; Desktop & Dock, Windows and Default Apps are three pages since the UI audit of 2026-12-09, 5.10, the tiling words finding Windows); a fourth filter chip "Settings" joins Applications, Commands and Documents. The pages are listed in the lexicon's words (lot 5, R-4.8.5): Focus as **Calm**, Software Update as **Updates**, their former names kept as keywords (the Settings app's own titles follow in its lot). The toggles of B7 likewise say **Quiet** ("Turn Quiet On", "Quiet for 1 Hour", "Quiet Until Tomorrow"), "do not disturb" a keyword. Test: `tests/unit/tst_searchsettings.qml`, `tests/unit/tst_searchlexicon.qml`.
- The results list is keyed (`Search.rowModel`, `KeyedRows.js`): a result that stays from one keystroke to the next keeps its row delegate, only new results make one (audit B-05). The panel's height glides, its legibility floor judged over its height at rest.
- Rows (lot 5, cahier § 6.6, `docs/design-system.md` § 12.8): one row per result; **the first row of each group draws the
  group's header above itself**: the group's title in Inter 13/600 (`typography.headlineSize`, `typography.titleWeight`) in the
  secondary text colour, level with the icons, in a band `search.groupHeaderHeight` 32 tall (the text on its bottom, `spacing.xs`
  above the row), an accessible Heading; each row also says its group (its accessible description). The headers are a role of
  the keyed rows (`header`, `KeyedRows.headers`), so the row index stays the result index: Page Down and Page Up move between
  the groups as before and bring a group's header to the top with its first row, `status()` reports the groups, the list scrolls
  to its top while the selected row is in the first screenful (`KeyedRows.rowBottom`). The Clipboard view has no headers (its
  field says "Clipboard"). The rows are in the type scale (UI audit 5.7: they were 63 tall in 17 / 15): the title in the body role
  (`search.titleSize` ref `typography.bodySize`, 13) and its line in the callout role (`search.subtitleSize` ref
  `typography.calloutSize`, 12), `search.rowHeight` 48 tall (two lines at Text Size 1.3 with `spacing.xs` above and below), the
  36 icon tile `search.rowIconInset` 24 and the text `search.rowTextInset` 72 from the panel's edge (each `spacing.md` past the
  one before); the selected row `search.rowInset` = `spacing.md` from the panel sides, its corner nested in the panel's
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
  there is text, the placeholder in the secondary colour, Inter at the body size), `search.fieldInset` (ref `spacing.lg`) from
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
- Latency is logged by the shell: `search open->visible N ms` (IPC call to first frame) and `search keystroke->results N ms`.
- The pointer selects a row only when it moves (`PointerGate.js`, `SearchPanel.pointerMoved`): the panel opening under a pointer
  at rest, or results arriving under it while typing, leave the selection on the best result, so Return opens what the keyboard
  chose. A click on a row still opens it. Test: `tests/unit/tst_searchpointer.qml`.

- Filter chips (F2c): with a query that has results in two or more of Applications, Commands and Documents (files and recents), a chip row sits under the field (`Filters.js`; the capsule is the Apps category chip). A click narrows the results to that kind (the Best Result joins its kind; inline answers are hidden) and a second click clears it; a new query clears it. IPC `search filter <apps|commands|documents|"">` is the test hook. The field keeps the text focus; the chips are reachable by keyboard: Shift+Tab (from the field or the results; palette P3c, it was Tab past the last result group) moves the focus ring to the last chip (reverse order), Left/Right/Home/End move along them, Space or Return selects or clears, Esc or Tab past the last chip returns to the field, and any other key (typing, Up, Down) leaves the chips and acts on the field. The ring is the shared outside accent ring (`control.focusOutline`). Test: `tests/shell/search_chips`. The `filter` hook answers only in a visual fixture session (`VisualFixtures.active`).
- No-results notice: a non-empty query that nothing answers, once the file search settled (`filesPending`: the debounce timer and every live `localsearch`, `plocate` and `find` process), shows "No Results for ...", centred under the field; a second line says when the disk was not read to the end (`filesStopped`) and sends to Files, which searches one folder. The Ask row (docs/specs/command-palette.md section 3.8) is an offer and no result: the notice stays above it.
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

## Limitations (v1)
- Ctrl+Return reveals with `gio open <parent folder>` (default file manager) until Grassfield Files exists (M4).
- localsearch output parsing (`file://` URIs per line) could not be verified against real results: nothing is indexed on the dev machine.

## Settings > Search (2026-10-26)
Settings > Search chooses which kinds of results Search shows: `search.showApps`,
`showDocuments` (no `localsearch`/`plocate` process runs while it is off, and the results already in are dropped),
`showRecents`, `showCalculator`, `showConversions`, `showSettings`, `showCommands`; a kind turned off never shows, the Best Result
included. Delete Search History writes `search.historyResetAt` (milliseconds); the shell forgets the results picked before it
(`Ranking.forgetUsageBefore`), in memory and in `search-usage.json`, also when the deletion happened while it was not running.
Tests: `tests/shell/search_chips` (the switches and the deletion on the real controller), `tests/unit/tst_searchranking.qml`.
The clipboard history's group comes last (ADR-0034 step 3, `docs/specs/clipboard.md` CB-13): Results from Clipboard, the time
the history is available (30 minutes, 8 hours, 7 days), Keep clipboard history after logging out, and Clear Clipboard History…
(asks first; "Also delete pinned items" deletes the pins too). Test: `tests/unit/tst_settingssearch.qml`.

