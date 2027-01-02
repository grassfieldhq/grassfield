# Memos spec · apps-engineer · owner brief 2026-11-05 (the "Luma ideas" work package)
Decision record: `docs/decisions/ADR-0051-memos.md` (D-1 to D-7). The app is "Memos" / « Mémos »; internal names `apps/memos`,
`grassfield-memos`, `org.grassfield.Memos`. No Apple name ("Stickies") appears in the UI, the desktop entry or the code's strings.

## macOS reference behavior (macOS 27's desktop notes app, described in words, no Apple image committed)
- Each note is a small window of its own: a thin strip at the top in a darker shade of the note's colour, a close box at the
  left end and a collapse box at the right end; the rest is the note's text on its coloured paper. A grip at the bottom-right
  corner resizes it; dragging the strip moves it; double-clicking the strip collapses the note to its strip (showing its first
  line) and back.
- Colours: yellow (the default), blue, green, pink, purple, grey (Color menu, Command-1 to Command-6).
- Font menu: Bold, Italic, Underline, Bigger, Smaller; lists in the text; Paste and Match Style; the middle button pastes the primary selection unless Settings > Mouse > Middle-click paste is off (`middle_click_paste` in `mouse-trackpad.lua`, read live).
- Note menu: Translucent (the desktop shows through), Collapse. (macOS also has Float on Top; Memos does not ship it for now, ADR-0051 D-6.)
- Closing a note with text asks before deleting it. Quitting keeps every note; at the next launch each one comes back where it
  was, at its size and colour. A new note opens near the front note.

## Requirements
| # | Requirement | Status |
|---|---|---|
| MM1 | One window per memo, its titlebar row the 32-pt titlebar of every Grassfield window (`UnifiedToolbar` style "titlebar", `memos.stripHeight` ref `window.titlebarHeight`): the capsule (R-4.1.3, R-4.1.6) and the horizon line while key, on the paper. The capsule's close is the memo's Close (MM10); minimize and zoom are every window's. A memo is paper, light in both appearances: its window takes the light appearance (`Theme.paper`) so the capsule, ring and selection read on it (A2). The UI audit of 2026-12-09 (5.13) retired the 18-pt strip with its two square boxes | built |
| MM2 | Drag the strip to move (`startSystemMove`); the bottom-right grip resizes (`startSystemResize`) | built (compositor side NOT VERIFIED) |
| MM3 | Double-click on the titlebar's empty space (`UnifiedToolbar.emptyDoubleClicked`, `doubleClickAction: "none"`), Note > Collapse or Ctrl+Alt+C: the window becomes its titlebar, with the first line as its title ("Not saved" while a write fails); again expands to the stored height. The window really resizes: the tag is sent again with `!<w>x<h>` and `placement.lua` `memo_resize` applies it (ADR-0051 D-6) | built, proved in nested at 1.25 |
| MM4 | Six papers drawn from the palette (owner decision Q-33), in Color menu order on Ctrl+1 to Ctrl+6: Gold (Or), Sage (Sauge), Lichen, Lake (Lac), Earth (Terre), Light (Surface claire); keys `gold`, `sage`, `lichen`, `lake`, `earth`, `light`. Paper and band tokens, ink 4.5:1 or more on each (`tests/visual/test_contrast_tokens.py`). A memo saved with a former name (yellow, green, purple, blue, pink, grey) opens as the paper it now is (`MemoLogic.legacyColors`, `memostore.cpp legacyColor`) and is saved with the new name | built |
| MM5 | Rich text: Bold, Italic, Underline, Bigger, Smaller, Bulleted List (`MemoFormatter`, `QTextCursor`) | built |
| MM6 | Every paste and drop is plain text; stored HTML is cleaned of images, links and background images on load (ADR-0051 D-4); while text is dragged over a memo its writing area wears the drop ring (`DropRing`, design-system 12.19) | built |
| MM7 | Translucent per memo, with a check mark (Note menu): the paper alone lets the desktop through (`memos.translucentOpacity`), never the text, the capsule or the alerts (R-5.2.1); Reduce Transparency makes it opaque. Float on Top is not shipped (ADR-0051 D-6) | built |
| MM8 | Memos restored at launch with size, colour, collapsed state, flags; position through the tag and `placement.lua` | built (positions NOT VERIFIED) |
| MM9 | A new memo opens `memos.cascadeStep` down and right of the front memo (when its position is known) | built (NOT VERIFIED on screen) |
| MM10 | Close has one meaning (audit of 2026-12-26, S2-13): the capsule's close, Ctrl+W, File > Close, the session's Super+W and the Dock's Quit all put the memo away and keep it; an empty memo, which holds nothing, goes. The memos that were closed come back with File > Show All Memos (Ctrl+Shift+A; off while none is away), with a second launch, and at the next start. "Delete Memo…" (File, Ctrl+Shift+Backspace) is the one command that deletes: at once for an empty memo; with text, the in-memo alert "Delete this memo?" with "Its text goes to the Trash." (Cancel, Delete). Delete, the default since nothing is lost, first writes the memo's plain text, its lines ending with a new line, to the user's Trash as "<first line>.txt" (`src/memotrash.cpp`: the freedesktop.org Trash, 0600, "name 2" when taken, put back in Documents; a dev session has its own Trash), and the memo goes only once it is there; its colour and its styles go with it. When the Trash cannot take it (a full disk) the memo stays and the alert says that its text can't be recovered: Delete is then destructive and never the default, so Return and Esc cancel (system-dialogs.md section 3). "Quit Anyway" is destructive too, and Return cancels it. The questions' buttons are `AlertButtons` (design-system 12.10): they share the alert's width, or stack when a label needs more. Both questions are one form (`MemoAlert.qml`), which fades in and out (`motion.fast`; VQ-095). While a question is up it has the keyboard, also when it opened a collapsed memo, and nothing changes the text behind it. ADR-0051 D-5, amended on 2026-12-24 and 2026-12-26 | built, tst_memos.qml |
| MM11 | Quit keeps every memo; the last memo deleted quits the app; every close keeps the memo (MM10); SIGTERM and SIGINT save first. Quit (Ctrl+Q, the last window closed) waits for a write that passes: while it fails the memos come back if the compositor had closed them and the front one shows "Quit without saving?" with the reason (Cancel, Quit Anyway); a later write that passes lets Quit go on by itself. With no memo left (only a deletion unsaved), or nothing new to write, it quits | built, gtest + tst_memos.qml |
| MM12 | Global menus T1 (File, Edit, Font, Color, Note) while the registrar exists, the same keys without it | built (export NOT VERIFIED) |
| MM13 | One instance per user (D-Bus name); a second launch brings the memos forward, or opens a new memo when none is open. A running Memos that says nothing for 2 s is not waited for (stability audit ST-A03, `apps/secondstart.h`): when it was started less than 20 s ago it is still starting and the launch leaves, its request queued; otherwise the launch shows a notification, "Memos is not answering" with how to stop it (Stop an App), and ends with status 1. It never opens a second Memos. Without a session bus the store's lock file (`memos.lock`, `QLockFile`, stale when its process is gone) keeps a second process out. A lock that cannot be written (a full disk) is not another Memos: the memos open, say "Not saved" at once (MM18), and the first save that can takes the lock; nothing is written without it (audit of 2026-12-26, A9-06) | built, gtest |
| MM14 | Store: one JSON file, 0700/0600 re-asserted, atomic, debounced (each window flushed first; a memo left is saved), dropped entries kept aside, forward-only migration, newer schema refused untouched, no text in logs | built, gtest |
| MM17 | Saving never blocks typing: the windows' text is taken on the GUI thread (a snapshot), the write (`QSaveFile`, fsync) and the Hyprland frame read run on the backend's worker thread. A collapse and a New Memo near a memo wait for the frames read there (`refreshFrames`, `framesRead`); the first line comes from the live document's plain text | built, gtest + tst_memos.qml |
| MM18 | A write that fails is said in every memo ("Not saved: <reason>" band at the bottom; "Not saved" on a collapsed strip) until one passes; it is tried again after 2 s, then twice as late each time up to 60 s. Reasons: disk full, read-only disk, no permission, too much text (the file would pass the 16 MiB bound open() reads with: never written, not retried until the next edit), any other error | built, gtest + tst_memos.qml |
| MM15 | Dock icon and Apps entry (`org.grassfield.Memos.desktop`, `branding/icons/apps/org.grassfield.Memos.svg`) | built |
| MM16 | Shell Search finds memo text | not built (optional; ADR-0051 Options rejected) |
| MM20 | The first launch (no stored memo) opens a new memo ready to type in; until its first character it shows the Memos scene, a sprout on the near hill, with "Your first memo" (« Votre premier mémo ») in the paper's light form and its ink (StateMessage `scene: "memo"`, `sceneDark: false`; owner decision Q-55). It opens at `memos.firstWindowHeight` (260, later memos at `memos.windowHeight`), so the scene, the sentence and the two-line detail show whole in English and French at text size 1 and 1.3 (GF-RQ-305: at 200 the detail's last line was cut). The words are always whole in the memo's own window: where the picture and the words do not fit together (a longer language, a larger text size) the picture gives its place (`StateMessage.sceneRoom`; audit of 2026-12-24). The scene is decorative and takes no pointer or key; it goes for good with the first character | built, tst_memos.qml |
| MM19 | Print (owner decision Q-32, ADR-0072; `docs/specs/system-dialogs.md` section 7, PR6): File > Print… and Super+P (shown as Super+P; the window answers Ctrl+P, as which the Grassfield session sends it, ADR-0098, and `Meta+P`, Super as Qt's Meta elsewhere) print the memo's text as a document, for a memo with text. `MemosApp.printText` copies the window's document (its bold, italic, underline, sizes and lists kept; the text in black, never the paper's colour), lays it out on pages (Letter where the locale measures in US units, else A4, 18 mm margins), its sizes in pixels as points (96 pixels per inch: 13 px are 9.75 points; `printing::sizeInPoints`), as a PDF in a private temporary file (0600, removed once its descriptor is handed over), titled by the memo's first line, and sends it to the session's Print portal without a token (`apps/printdocument.h`): Grassfield's print sheet opens with its preview, where it is printed, saved as a PDF or opened in the Viewer. Nothing reaches the portal from a dev session (ADR-0019) | built, gtest (`tst_printdocument.cpp`); through the real portal NOT VERIFIED |
| MM21 | Ask José… (Edit; ADR-0123 D-7): about what is selected, else about the whole memo. It goes to a model of this computer only (Q-184, `docs/specs/jose.md` section 7) | built, `tst_memos.qml`; not seen in a session |
| MM23 | José beside a selection (ADR-0127 D-7; `docs/specs/jose.md` section 13): Correct and Softer, by `JoseSelection`; the answer takes the place of the words by a paste, which Undo takes back. Not while the memo is rolled up or asks a question | built, `tst_joseselection.qml`; not seen in a session |
| MM22 | A memo from José (ADR-0123 D-8; `docs/specs/say.md` section 6): `grassfield-memos --new` reads a text on its standard input and opens a memo that holds it, in front; an empty memo that is open takes it. The Memos that runs does it (`NewMemo` below), or one is started. Plain text, at most 20000 characters, its control characters dropped; no text, no memo. Its status says whether the memo is there | built, `tst_memosinstance.cpp`, `tst_memos.qml`; run for real offscreen on a private bus (none running: 0.5 s; one running: under 0.1 s); not seen in a session |

## Keys (Grassfield's Command is Ctrl, as in the other apps)
| Key | Action |
|---|---|
| Ctrl+N | New Memo |
| Super+P (Ctrl+P) | Print… (MM19) |
| Ctrl+W | Close (the memo is put away and kept) |
| Ctrl+Shift+A | Show All Memos (the closed ones come back) |
| Ctrl+Shift+Backspace | Delete Memo… (asks first when it has text, which goes to the Trash) |
| Ctrl+Q | Quit (keeps every memo) |
| Ctrl+Z, Ctrl+Shift+Z | Undo, Redo |
| Ctrl+X, Ctrl+C, Ctrl+V, Ctrl+A | Cut, Copy, Paste (plain text), Select All |
| Right click, Menu key, Shift+F10 | The text's menu (`TextMenu`): Undo, Redo, Cut, Copy, Paste (plain text), Delete, Select All |
| Ctrl+B, Ctrl+I, Ctrl+U | Bold, Italic, Underline |
| Ctrl++ (Ctrl+=), Ctrl+- | Bigger, Smaller |
| Ctrl+Shift+7 (the key 7 of a French keyboard too) | Bulleted List |
| Ctrl+1 to Ctrl+6 | Gold, Sage, Lichen, Lake, Earth, Light (MM4) |
| Ctrl+Alt+T, Ctrl+Alt+C | Translucent, Collapse |

## Interfaces
- Store: `$XDG_DATA_HOME/grassfield/memos/memos.json` (ADR-0051 D-3), schema 1; its lock `memos.lock` beside it.
- Session bus: `org.grassfield.Memos` (`.Dev` and a digest in dev or isolated runs), object `/org/grassfield/Memos`, method
  `Activate(s token)`, and `NewMemo(s token, s text) → b` (MM22): it adds a memo, and reads, changes and answers with nothing else.
- Hyprland: `j/clients` read on the request socket (read only); window tag `memo:<id>[@<x>,<y>][!<w>x<h>][~]`
  (`config/hypr/grassfield/placement.lua`, `windows.lua`; `~` while the memo is translucent: what is behind it is then blurred, and only
  then, VQ-062).
- Reads `grassfield.json` (appearance, accessibility, accent, shortcut style), never writes it.
- Session bus (MM19): `org.freedesktop.portal.Desktop` `org.freedesktop.portal.Print.Print` (Print… only, never from a dev
  session).

## Tests
- `tests/unit/memos/tst_memostore.cpp`, `tst_hyprframes.cpp`, `tst_memosapp.cpp`, `tst_printdocument.cpp` (gtest;
  `apps/memos/build-direct.sh --tests`).
- `tests/unit/tst_memos.qml`: `apps/memos/qml/MemoLogic.js` and a memo window offscreen with a fake backend.

## NOT VERIFIED
Everything that needs Hyprland or a nested session (ADR-0051 "NOT VERIFIED"): positions, the global menu export, the window's look on a real screen;
that a collapse waiting for the frames (a few ms) shows no visible delay, and the "Not saved" band and Quit alert on a real full disk.
Print… (MM19) through the real portal and its sheet; the sheet opens on its own (no parent window is passed to the portal),
not attached to the memo. A print that cannot reach the sheet is said in the journal only (a memo has no room for an alert of
its own; `MemosApp.printFailed` is emitted for a later notice).
