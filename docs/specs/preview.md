# Preview + Glance spec · apps-engineer · M4

Words (lot 6 of ADR-0068; cahier des charges R-4.8.5, `docs/design-system.md` section 13, `docs/specs/i18n.md`): the app is
**Viewer** (fr « Visionneuse »; its desktop entry's Name, its window title without a file, "Open with Viewer" in Glance,
"Open in Viewer" in the print sheet and the capture notice, "Opens it in Viewer" on a recording's thumbnail); the quick panel
is **Glance** (fr « Regard », « Regard sur « %1 » »). The desktop entry keeps "preview" and « aperçu » as keywords. Kept
identifiers (R-4.8.3): the app id and desktop file `org.grassfield.Preview`, the binary `grassfield-preview`, `apps/preview/`,
`PreviewApp`, and the menu ids `quickLook`.

Goal: the cahier des charges § 6.13 (R-6.13.5: Glance answers for every item; R-6.13.6: a received file is not trusted). What is
missing, and the plan, are in the audit of 2026-12-25, `docs/testing/files-audit-2026-12-25.md` (E1.3, E2.3, E3.5, E3.6).

## macOS reference behavior (described in words; history, not a reason: ADR-0068)
- Preview is one window with a toolbar (sidebar toggle, zoom out/in, fit, rotate, page navigation, search), a
  sidebar (page thumbnails of a document, the list of files when several were opened) and the document. The title is
  the file name. Zoom, rotation and page are properties of the view only.
- Quick Look is a small floating panel that shows the selected file at once: Space opens it, Space or Esc closes it,
  the arrow keys move between the selected files, a button hands the file to the full viewer.

- Live Text (Settings > General > Language & Region): over the text of a picture the pointer is an I-beam; a drag selects
  words in reading order across lines, a double click selects a word, a click clears the selection; Command-C and the
  context menu's "Copy Text" copy it, "Select All Text" selects all of it; the selection is drawn in the text highlight
  colour. A QR code gives a data detector button at the bottom right of the picture (a link opens in the browser).
- A file manager window (Finder) shows the opened image at once, and the arrow keys then walk the other files of its
  folder in the order of the Finder window. The opened file is always part of that walk at its sorted position, even
  when it is hidden; unreadable neighbours are skipped; an unreadable opened file shows an error in its place.

## Purpose and non-goals
View files, and do with a picture what one does while looking at it (P20, P21): copy it, throw it away, open or send it elsewhere,
turn it, save a part of it or another size as a copy. The viewer is "Preview" (code `grassfield-preview`, app id
`org.grassfield.Preview`); the quick look is called "Glance" (app id `org.grassfield.Preview.Glance`; never the Apple
name). Non-goals for v1 (Known limitations): annotations, markup, forms, editing a PDF or a text,
network streams, image adjustments, syntax highlighting, Glance as a persistent
single instance.

## Behavior
1. P1 Command line: `grassfield-preview [--glance] [--page <n>] [--] <path-or-file-url>…` (`--page`: the page a PDF opens at, from 1; `GRASSFIELD_PREVIEW_PASSAGE` in the environment: a passage José cites, `docs/specs/jose.md` section 10: its first words, 10 then 6, 4 and 2 until they are found, stand in the search field and are shown on that page; not there, the document opens as usual. It is no option, since a command line is read by every account, and nothing the Viewer starts gets it; `--follow`, given by Files only and absent from `--help`: P16). Arguments are validated in
   `src/previewlogic.cpp`: a path (relative ones against the current directory) or a `file:` URL (empty host or
   `localhost`, no query or fragment). Any other scheme (`http`, `ftp`, `smb`, `data`…), a remote file host, a
   directory, a device, a FIFO or a missing file is refused. The technical words go to stderr; the window says it in the person's
   language with the file's name as its title: "This file can’t be found. It may have been moved or deleted.", or that the Viewer
   opens files of this computer only (audit of 2026-12-26, A7-06; `PreviewApp.refusal`). At most 200 files, duplicates removed.
2. P2 Window (`qml/Viewer.qml`): toolbar with Sidebar, zoom out, zoom label, zoom in, Fit, Rotate, previous/next page
   and a search field (PDF); title = file name; opaque; light/dark, Reduce Motion, Increase Contrast and Text size follow
   `grassfield.json` (read only, watched), as in every app. The window and the Glance draw the window neutrals of
   ADR-0024 (`Appearance.windowSurface`: #FFFFFF / #292929, secondary text `Appearance.windowSecondary`), not the shell's
   material tint; text on a floating capsule of Mist (search, Info: the panel class, the Info popover with a popover's shadow,
   ADR-0068 lot 4) keeps the Mist's colours. Selected text is drawn in the
   text highlight colour (`Appearance.highlight`, Settings > Appearance), as in Settings and Files. The title, the search
   field and the PDF's file names use the body size, which follows Text size; the document's own text is content and
   keeps its reading size (ADR-0039 step 3). The sidebar lists the files when more than one was given and the page
   thumbnails of a PDF. The window's structure is every app's (ADR-0039 step 16): the sidebar edge to edge in Mist (cahier des charges § 6.3, ADR-0068 lot 4: `SidebarPanel`, the sidebar
   fill with the sidebar class's grain and a matt edge, its lists 8 from the window's edges as before) with the content beside it; the toolbar's groups and search circle
   are the toolbar's one grammar (docs/design-system.md section 12.9: `ToolbarGroup`, 26 tall, 32 x 26 buttons with nested
   plates and dividers; the title 15/600 with a Callout subtitle); overlay scroll bars
   on the image, the text and the sidebar's lists; a 1-px rule under the toolbar once the view's content has scrolled
   under it (D3; a PDF past its first page).
3. P3 Images (`ImageView.qml`): any format Qt can decode (`qt6-imageformats`, SVG through `qt6-svg`); fit (shrinks
   only) or zoom (0.05 to 16, Ctrl+wheel, pinch, + / - / 0 for 100 %, Ctrl+9 for Fit); rotation by quarter turns
   (Ctrl+R / Ctrl+L, P20); EXIF orientation applied; multi-page TIFF steps through pages (PgUp/PgDn, toolbar);
   animated GIF and WebP play through `AnimatedImage`; under Reduce Motion they wait on their first frame with a play
   control (a glass capsule at the bottom, Play / Pause), as macOS with "Auto-play animated images" off: Reduce Motion is
   for the chrome, the content is the viewer's to play; the play ends with the setting's change or another file (ADR-0039
   step 6). Decoding goes through `image://preview/<frame>/<file token>` (the sidebar's `image://preview/thumb/<file token>`):
   the token stands for the file's path for the app's life (`PreviewApp::tokenFor`), so the folder listing, which moves the
   opened file to another index, never decodes it twice nor shows a cached picture under another file's name. A vector
   picture (`.svg`, `.svgz`) over 8 MiB is refused from its size ("This file is too large to preview."), never parsed.
   A picture that cannot be shown as it is says so, or shows what there is of it (audit of 2026-12-26, A5-50): a JPEG over the P9 caps
   is read smaller, by halves (`reducedSize`), with a line under the picture that says it and its true size in Info; a file cut
   before its end (a copy that stopped) shows its beginning with "This picture is damaged: the end of the file is missing."
   (`jpegIsCut`); an empty file says "This file is empty.". The line is a quiet strip under the view (`Content.qml`, `contentNote`).
   Every file shown is inspected (type sniffing, size, frames, text) on a worker thread (`PreviewApp.requestInspect`,
   `inspected`; the newest request counts): the window shows the file's name meanwhile, no message and no viewer, and a
   sidebar text plate's first lines are read on a worker too (`snippetFor`).
   What still reads the file on the window's thread (reading a picture's text and codes, whether it may be printed or turned, the
   actions of the menus, an office document and an archive, the file named at the start) first asks its disk, off that thread and for
   half a second at most (`fileAnswers`, `apps/diskanswer.h`; stability audit ST-A09). A folder that does not answer, on a server that
   is gone, is not waited for again until it does: an action says that it failed, and a file opened from there gives "The folder this
   file is in is not answering. Try again later.". A PDF, an animation, a film or a sound already open is read by Qt's own players,
   without that care.
4. P4 PDF (`PdfView.qml`): QtPdf (`PdfMultiPageView`, pdfium, no JavaScript): continuous pages, zoom, fit to width,
   rotation, page navigation (PgUp/PgDn, Home/End, toolbar; Down and Up scroll by `preview.scrollStep` while something is left,
   A11-48), thumbnails, text search (Ctrl+F, Enter next, Shift+Enter previous, Esc closes). The match shown is said ("2 of 3"),
   counted from the first; the marks are the accent colour, not Qt's own cyan and yellow, and the page is scrolled so that a third of
   the window stands above and below the match (A5-45; at once under Reduce Motion).
   A document protected by a password asks for it in the window (A5-47): a password field and Open, "This password does not open it. Try again." after a wrong one. The password is held by QtPdf for the document shown and is written nowhere; the
   document's thumbnails and pages follow. It is not printed from the Viewer: the print sheet has no password to open it with.
5. P5 Text and code (`TextView.qml`): read only, monospace, always `PlainText` (never markup), selectable; zoom
   scales the font. A text over 64 K characters comes in pieces of whole lines (`inspect` `chunks`) laid out by a list,
   only the pieces on screen (a zoom step or a window width re-lays out a screenful, not 2 MiB; the width follows a live
   resize once it settles); Select All and Copy take the whole text, a drag selects within one piece. Of a file over 2 MiB the beginning
   is shown, with a line that says so and the whole weight (it is not printed: half a text would come out as if it were whole); files
   with NUL bytes in the first 8 KB show "This file is not text". Decoded by its mark (UTF-8, UTF-16), else as UTF-8, else as
   Windows-1252, what Windows writes in western languages (`decodeText`; audit of 2026-12-26, S2-12). Playlists (M3U, PLS, XSPF, WPL, every ASX suffix: asx, wax, wvx,
   wmx) are text, never handed to the player and never followed or fetched: decided by the canonical MIME type,
   its aliases and ancestors, the suffix, and the first 512 bytes (extensionless files).
   Find (audit of 2026-12-24: Ctrl+F did nothing in a text): Ctrl+F or the toolbar's search opens the field PDFs have. The places
   are found whatever their case, in what is shown (a rendered Markdown document as it reads, its source when that is shown, a
   long text in all its pieces), at most 10,000; the first one is selected and brought on screen, the field says "2 of 14", Enter
   and Ctrl+G go to the next, Shift+Enter and Ctrl+Shift+G to the one before, round at the ends; what is typed is never read as a
   pattern; Copy takes the place shown; Esc closes the field. `tests/unit/tst_previewfind.qml`.
   Markdown (owner report on 1.0.0-rc9, "Preview does not preview .md files": they showed their source; macOS Quick Look
   and Preview show a Markdown file formatted). A file of type `text/markdown` (or a type inheriting it: the `.md`,
   `.markdown`, `.mkd` suffixes of shared-mime-info) shows rendered in the viewer and the Glance: headings, emphasis,
   lists and task lists, block quotes, code (monospace, on `Appearance.buttonFill`, the control fill that shows in both appearances), links (accent colour), tables, rules
   and pictures. The backend reads it with Qt's own Markdown reader (`QTextDocument::setMarkdown`, GitHub dialect, raw
   HTML off: the document's own tags stay text) on the inspection worker and hands the view rich text
   (`inspect` `markdown`, `html`; `previewlogic` `markdownHtml`), shown by a read-only, selectable `TextEdit` in
   `RichText` (body `preview.markdownFontSize` 13 in the system font, margin `preview.markdownPadding` 24; zoom scales
   it; Copy gives the text). A picture is shown only when it is a local readable regular file that Preview shows as an
   image (a path relative to the document, an absolute path or a `file:` URL; not under /proc, /sys, /dev; within the P9
   caps), served by the image provider under its token (never by path, never fetched: an `http`, `data:` or missing
   picture shows its alternative text), at most 64 per document. A picture is served at most 2048 px per side
   (`kMarkdownImageMaxSide`, `image://preview/fit/<w>x<h>/<token>`: the provider decodes it at that size, scaling while
   decoding where the format can) and all the pictures of a document within 256 MiB of served pixels
   (`kMarkdownImageBudgetBytes`); past it a picture shows its alternative text (review 2026-11-22). The provider runs on Qt
   Quick's image reader thread (`ForceAsynchronousImageLoading`: a TextEdit's rich-text picture would otherwise be decoded
   on the window's thread). The pictures are laid out no wider than the column by `PreviewApp.fitMarkdownImages`, which
   changes their formats only: a resize never parses the text again and keeps the selection. A click on an
   http(s) link opens it in the browser through `PreviewApp.openLink` (refused in a dev session, ADR-0019); other targets
   (another file, an anchor) do nothing. View > Show Markdown Source and the toolbar's source button (`icons/source.svg`)
   show the plain text instead (monospace, `PlainText`), View > Show Formatted Text goes back; the choice is the view's,
   per file. A Markdown file over 512 K characters (`kMaxMarkdownChars`) shows its source only. Other text kinds (plain
   text, logs, source code, JSON, YAML, TOML, XML, HTML, CSV, shell scripts, subtitles, diffs) show their plain text.
6. P6 Audio and video (`MediaView.qml`): QtMultimedia `MediaPlayer`, only the local `file:` URL of a validated file;
   play/pause (button, Space in the viewer), a position slider, elapsed and total time. Glance and the Preview window start playing at
   once (Quick Look; the sound goes to the default output, so the system mute applies). A decode failure shows the player's message.
   While a film plays, or a slideshow runs, the displays stay on (audit of 2026-12-26, S2-09): `PreviewApp.keepAwake` holds an
   inhibitor at the session's `org.freedesktop.ScreenSaver` (the shell's), taken only while the picture moves and the window is on a
   screen (`apps/shownwatch.h`). It is given back when the film is paused or ends, the slideshow stops, the window is minimized,
   hidden or closed; an app that is killed loses it with its bus connection. A sound alone holds nothing.
7. P7 Glance (`qml/Glance.qml`): same binary with `--glance`. A normal toplevel with app id
   `org.grassfield.Preview.Glance`, sized for the content of the first file on the screen it is shown on (image:
   native size scaled down to fit `preview.glanceScreenFraction` of the screen for the content area; PDF, text, video,
   audio, a folder and a card (P15) their token sizes, capped the same way; the header comes on top; `PreviewApp.inspectFirst` gives the kind
   and a picture's size only, so no text is read and no Markdown rendered on the window's thread before it maps: the
   content is inspected on the worker), header with the file name, "n of N" and
   the buttons: previous and next, the contact sheet and full screen (P17), and "Open with Viewer" while the content shows, the item's own
   otherwise (P15). The window is never smaller than `preview.glanceMinWidth` × `preview.glanceMinHeight`, where this header fits in
   French with an application's name, and a card under it. Qt only learns the output after mapping: the window is sized for Qt's first screen, then once
   for the screen it entered, requested as a fixed size (minimum = maximum, which Hyprland applies to floating windows,
   centred) and released after `motion.normal` (1200x800 PNG on 1920x1080: 1134x796).
   Space and Ctrl+W close it, and Esc once nothing is left to go back from (P17); Left/Right move through the files, fitted into the same
   window, and stop at the ends; Up/Down do too where nothing scrolls (a picture, a film, a sound, a card); a long text, a document and an
   archive's list have the keyboard as soon as they show;
   + / - / 0 zoom; Ctrl+O or the button opens the full viewer (`grassfield-preview -- <files>`, detached) and quits.
   The Hyprland rule `gf-glance` (`config/hypr/grassfield/windows.lua`) floats and centers it and tags it
   `grassfield-client-chrome` so the compositor plugin draws no titlebar; it keeps Hyprland's border and shadow and, in the
   dark appearance, the plugin's rim (it was `decorate = false`, which dropped all three: UI audit of 2026-12-12, O3). The header is therefore the panel's title bar (owner
   report on 1.0.0-rc9, "the Preview window cannot be moved": it started no move): it is the apps' `UnifiedToolbar`
   (no lights, no title of its own), so a drag on its empty space moves the window (the compositor's interactive move),
   as a Quick Look panel moves by its title bar; a drag from its controls does not; a double-click does nothing (a panel:
   no zoom, no minimize).
8. P8 Triggers: Files (Space, item menu "Glance at …", `docs/specs/files.md` F12) and desktop icons, folders included (Space toggles
   it, `docs/specs/desktop.md`; OFF in desktop keyboard safe mode, back with the macOS-model redesign). There is no single-instance logic in the app: a second launch is a second window. Files
   and the desktop each hold the one they opened (Files: P16).
   (Off in safe mode.) The desktop toggles through `shell/services/GlanceApp.qml`, which owns the process and closes it when Space is
   pressed again (a layer surface keeps the keyboard focus when a window maps, so the Glance cannot always close
   itself there: click it to use the arrow keys).
9. P9 Untrusted input: only items of this computer; only regular files are opened (a folder is listed, a pipe or a device gets its card); no
   file under `/proc`, `/sys` or `/dev`; `QImageReader::setAllocationLimit(256)` for every decoder (also QML
   `Image`/`AnimatedImage`); images over 16384 px per side or 256 MiB at 4 bytes per pixel are refused before decoding
   with a notice; PNG headers are sniffed so that a huge image gets the right message; the file is never opened for
   writing and never executed; no network access; text is `PlainText`, except a Markdown document's rendered view (P5:
   Qt's reader with raw HTML off, pictures only from the image provider).
10. P10 Global menu (T1, master-prompt 5.7, ADR-0008): the viewer (not a Glance) exports File (Close Window), Edit
    (Copy of the picture, of a text file or of the text of an image (P13), Select All, Find…, Find Next Ctrl+G, Find Previous Ctrl+Shift+G), View (Show/Hide
    Sidebar, Actual Size, Zoom to Fit, Zoom In, Zoom Out), Go (pages, previous/next file) and Tools (Rotate Left/Right)
    through DBusMenu (`qml/GlobalMenu.qml`; File and Tools also hold the actions of P20 and P21) when `com.canonical.AppMenu.Registrar` is on the session bus at start
    (`apps/globalmenu.h`); otherwise nothing is created and the bar keeps T0. "Use as Wallpaper" is in File and in a
    picture's context menu (audit 2, A13-15: the running shell takes the picture, as from Files). The toolbar stays. The file view is
    clipped (PDF pages never draw over the toolbar).

11. P11 Browsing the folder (Track B2): when one image is opened (a Glance: one file of any kind Preview can show), the
    other items of its folder can be browsed. The list follows the Grassfield Files order (same comparison: numeric,
    case-insensitive names; the folder's own key, direction and groups in `files-views.json`, the state file where Files keeps each
    folder's view, else by name as Files opens a folder; read only; audit of 2026-12-26, S2-11: it read a setting Files no longer
    writes). Only readable visible files that are images by their name for the viewer; every visible item, folders first where Files puts
    them first, for a Glance (hidden ones too when Files shows them); symlinks followed, broken ones skipped; the opened file is always in
    the list at its sorted position, hidden or unreadable or not. The whole folder, up to 20,000 items (`kMaxBrowsed`; audit of
    2026-12-26, S2-10: it was a window of 200 around the opened file, whose count passed for the folder's and where the slideshow
    stopped). A Glance opened from Files goes through Files' own list instead (P16).
    Left/Right (and Page Up/Page Down on images, the toolbar arrows) move without wrapping; the subtitle shows
    "n of N"; the sidebar lists the files as thumbnails (decoded at their size by `image://preview/thumb/<index>`), Selection is a ring in the accent colour around the thumbnail (macOS Preview), never a solid plate over it; a text file shows its first lines (`PreviewApp.textSnippet`, 12 lines of 40 characters) on white paper (GF-101).
    starts closed for a folder and open for several named files; Info (Ctrl+I) shows kind, size, dimensions, date and
    folder; a slideshow (full screen, `preview.slideshowInterval`) steps through the images and stops after the last;
    zoom is view-only. The Info's weight is written as Files writes it (`FileLogic::formatSize`, units of 1000; A7-05).
    When a file is changed or goes while the window is open, the view follows the list.
12. P12 Asynchronous listing: the opened file is shown immediately. The folder is listed in a worker thread
    (`PreviewApp::startBrowse`, started after the window's first frame so that it never competes with the first
    render); the GUI thread never blocks. The arrows and "n of N" appear when the list arrives (`files`, `startIndex`,
    `listing` change notifications); the viewer stays on the opened file (same file, same viewer, no flash). The
    listing is cancelled (a flag checked per directory entry, then the thread is joined) when the application quits or
    the backend is destroyed. The quit is bounded (stability audit ST-A09, `PreviewApp::drain`): the listing is waited
    for 1 s, then every worker that only reads for 5 s in all, and a turn or a copy being written for 30 s; a worker
    still at work then (a disk that does not answer) is left behind with the process (`_exit`), and nothing is left
    half-written (a turn and a copy are written whole, by rename). `GRASSFIELD_PREVIEW_TIMING=1` prints `TIMING first-frame` and `TIMING list-ready` on
    stderr. Measured offscreen (software renderer, machine at load 10 of 8 cores), time to the first frame: 1,000
    images 404-648 ms, 5,000 images 513-708 ms, 20,000 images 313-645 ms (no dependence on the folder size); the list
    is ready after about 0.6-1.0 s, 1.1-1.7 s and 2.8-4.3 s.
13. P13 Select Text in Images (ADR-0045 OC-2; macOS: Live Text; setting `preview.textInImages`, default on, Settings >
    General > Language & Region "Select Text in Images"). The viewer and the Glance (one image view, `ImageView.qml`) read
    the text and the QR codes of a still image (one frame, not animated) when the setting is on:
    - Reading (`ImageText.qml`, one per window, held by `Content.qml`): once the view has rested on an image for 300 ms
      (1.5 s while the computer runs on its battery, `PreviewApp.onBattery`; the arrow keys held through a folder start
      nothing), `PreviewApp.recognize` runs zbarimg and tesseract in the
      background; a new image or the setting going off cancels what still runs (`cancelRecognition`); a run per image
      shown, nothing stored. The languages are asked once per window (`tesseract --list-langs`): the traineddata of the
      session's language (`Qt.locale().name`, "fr_FR" → `fra`, Chinese by script) then English, among the installed
      ones ("fra+eng"); none of them installed: no text (one journal line).
    - The backend (`src/previewapp.cpp`, `apps/recognition.h` `recognitionCommand`): three allowlisted commands, each
      program looked up on the PATH at use time, an argument vector (never a shell): `tesseract --list-langs`;
      `tesseract stdin stdout --oem 1 --psm 3 --dpi 300 -l <langs> tsv` (Omarchy's `omarchy-capture-text` options, a whole
      page's segmentation instead of its one block); `zbarimg -q --nodbus -Sdisable -Sqrcode.enable pgm:-` (Omarchy's
      `omarchy-capture-qr`: QR codes only, the other symbologies false-positive on screen content; asked for the text on its output and nothing else). `<langs>` is one to
      four `[A-Za-z0-9_]` names joined by `+`. The image is the file of the list (an absolute path to a regular file,
      not under /proc, /sys or /dev, an image by type), decoded by Qt in a worker thread with the viewer's caps, EXIF
      orientation applied, decoded at 4096 px per side where the format scales while decoding (JPEG) and scaled down to it
      otherwise, flattened on white and handed to the tool on its standard input as a grey PGM, decoded once for both
      tools of an image (a request that comes while the decode runs waits for the same one; the last picture is kept for
      the image shown); the tools run at nice 19 with `OMP_THREAD_LIMIT=1`: the tools never parse the file (zbarimg's ImageMagick coders, tesseract's "list of images"
      reading of a text file), and the boxes are in the pixels Preview shows. Each run is killed after 60 s or 4 MiB of
      output; the answer is `recognized(request, tool, exitCode, output)` (-1: not started, killed, crashed, not decoded).
      A missing tool: `recognize` returns 0, no overlay, no chip, no message on screen, one journal line per tool
      ("grassfield-preview: tesseract is not installed: no text selection in images").
    - Text (`TextInImages.js`, `TextLayer.qml`): tesseract's TSV words (level 5) grouped into lines in its reading order
      (block, paragraph, line); a word below confidence 30 and a line averaging below 50 are dropped (the grain of a
      photograph). The layer lies on the picture with its size, centre and quarter turns, so the zoom and the rotation
      need no mapping. Over a line (its box, 20 % of its height above and below) the pointer is an I-beam; a press on a
      word and a drag select whole words from the anchor to the word nearest the pointer (the nearest line by distance,
      then its nearest word), across lines in reading order; a double click selects the word; a click clears the
      selection; a press elsewhere clears it and pans as before (the double click of Zoom to Fit stays off the text). The
      highlight is one box per line from its first to its last selected word, the text highlight colour
      (`Appearance.highlight`, Settings > Appearance) at `preview.textSelectionOpacity`, radius
      `preview.textSelectionRadius`, `preview.textSelectionOutset` past the ink boxes. Copy (Ctrl+C, Super+C as
      forwarded, Edit > Copy, the context menu's "Copy Text") puts the words on the clipboard, a space within a line and a
      line break between lines and paragraphs; Ctrl+A, Edit > Select All and "Select All Text" select every word. The
      context menu (right button over a picture that has text) is the app windows' `MenuPopup`.
    - QR codes (`CodeChip.qml`): each code (at most 4, duplicates dropped; a code's own line breaks kept) gives a glass
      capsule (`toolbar.capsule` tall, the play control's material) at the bottom right of the view, a glyph, a label and
      a 24-pt push button concentric with it. An http(s) link without user information, space, control or format
      character (at most 2048 characters) names its host and "Open Link" hands it to `xdg-open` through
      `PreviewApp.openLink`, which checks it again (`isOpenableLink`, strict URL) and refuses in a dev session (ADR-0019);
      any other code is labelled "QR Code" (numbered when there are several) and never shown, since it may be a Wi-Fi
      password or a one-time-password secret: "Copy" puts it on the clipboard with the password-manager hint
      (`x-kde-passwordManagerHint`, as Omarchy's `wl-copy --sensitive`), so the clipboard history (ADR-0034) skips it.
14. P14 Print (owner decision Q-32, ADR-0072; `docs/specs/system-dialogs.md` section 7, PR6). File > Print… and Super+P (shown
    as Super+P; the window answers Ctrl+P, as which the Grassfield session sends it, ADR-0098, and `Meta+P`, Super as Qt's Meta
    elsewhere) print the file shown: a picture,
    a PDF or a text (not a sound, a video, a file it cannot show, nor during a slideshow). `PreviewApp.printFile` makes it a PDF
    (`apps/printdocument.h`): a PDF goes as it is (its file opened read-only); a picture is decoded on a worker thread with
    the viewer's caps, EXIF orientation applied, at most 4096 px per side, and laid on one page (landscape when wider than
    tall) at its own size where it fits, else fitted to the page; a text is laid out on pages in the fixed-width font, a
    Markdown document rendered by Qt's reader (raw HTML off, its pictures left out: a print reads no file the document
    names). The paper is Letter where the locale measures in US units, else A4, with 18 mm margins; the sheet then chooses
    the printer's paper. The PDF (a private temporary file, 0600, removed once its descriptor is handed over) goes to the
    session's Print portal without a token (`org.freedesktop.portal.Print.Print`, no parent window, not modal), which opens
    Grassfield's print sheet with the document's preview, where it is printed, saved as a PDF or opened in the Viewer. Nothing
    reaches the portal from a dev session (ADR-0019). A print that cannot reach the sheet (no portal, a refused call) shows
    the alert "Can’t print" ("“name” couldn’t be sent to the print sheet. Try again in a moment.", OK), its reason in the
    journal.

15. P15 An item whose content does not show (R-6.13.5, ADR-0083): a folder, a type without a preview, an office document whose pages are not
    ready or cannot be made (P18), a file too large, damaged or
    unreadable, a link whose target is gone. `ItemCard.qml` takes the place of the view, in Glance and in the Viewer: the item's icon as
    Files draws it (`ItemPicture.qml`: the icon theme, the icon appearance, a folder's own colour and symbol), its name, its kind and
    size, its date, and why there is no preview. A folder says how many items it holds, what they weigh (`preview::folderWeight`, on a
    worker, within 10 s, then "more than") and shows the first five in Files' order. Everything it reads is on the inspection's worker;
    KService and QIcon stay on the window's thread.
    **The button** (Glance's header, Ctrl+O; in the Viewer, on the card) is named by `preview::openerOf`, from the same `LaunchGuard` as
    Files: "Open with <application>", "Open with Files" (an archive), "Open in Files" (a folder), "Show in Files" (a program, a launcher,
    a type no application opens); none for a trashed folder, archive or program. It runs `grassfield-files --open`, `--select` or the
    folder: **Glance opens nothing itself**, and Files decides again when it is pressed. If Files cannot start, the card says so.

16. P16 Glance and Files follow each other (R-6.13.5, ADR-0084). With `--follow`, `GlanceInput` reads one JSON line at a time on the
    standard input (`apps/glancewire.h`: the items the arrows go through, the one to show, a serial number) and writes the item it went to,
    with the last serial read, on the standard output. The items are Files' own list: its order, its groups, a search's results, what is
    unfolded in place. Each path is checked as on the command line (P9) and read once shown; a line over 2 MiB or that is not the message
    is ignored. New items around the one shown change neither the picture nor its zoom. When Files goes (its tab closed, its end), Glance
    closes with it; if it never heard Files (a launcher that keeps a program's input), it lists the folder itself as before (P11, P12).
    **An item that is not on this computer** (E3.6) is among them by a key, `away:<n>`, with its name, its type, its size and its date; its address is
    never said. Its card shows at once. If its type is one Glance shows, and its size one it reads (P9, P18), Glance asks for it (`ask: "get"`); Files answers
    how far it is, then where the copy is, which takes the key's place in the list and is checked as any path. The card says "Getting a copy to show…"
    with the horizon line, or why it can't be had. A folder's card has the number of items and the first five, not their weight. The button asks Files to
    open the item itself. A window made for a card takes the size of the first content that comes.
17. P17 Full screen and the contact sheet, with or without Files. **Full screen**: F, F11 or the header's button. The header and the
    pointer leave after `preview.fullScreenIdleMs` without a move and come back at the first one, or with a key that shows something in
    the header; the header slides (Reduce Motion: a fade, `motion.reducedMax`) and stays while the sheet shows or a control in it has
    the keyboard. **Contact sheet** (`qml/ContactSheet.qml`): G, Ctrl+Return or the header's button. Every item of the list, a picture and
    a name, on the item shown; the window takes at least `preview.sheetWidth` × `preview.sheetHeight`. The arrows, Home, End, Page Up and
    Page Down move, Return or a click shows the item, and Files' selection follows. A picture is decoded by the thumbnail decoder (P9);
    another file has the thumbnail Files already made, read from the shared cache (`preview::cachedThumbnail`: only if it is of this
    version of the file, never made here), else its icon.
    **Esc goes back one step**: the sheet, full screen, then the window. **Space always closes.**
18. P18 Office documents (R-6.13.5, R-6.13.6, decision Q-69, ADR-0085): texts, sheets, presentations and drawings (OpenDocument, Microsoft
    Office of both generations, templates and macro-enabled files included, RTF; the list is `preview::office::formatOf`). The card shows at
    once, with "Preparing the pages…" and the horizon line; the first `kMaxPages` (50) pages then take its place, in the PDF view, and a line
    under them says so when there are that many. The button stays the item's own ("Open with LibreOffice Writer"), and it does not print
    from here. `OfficePreview` makes the pages: LibreOffice in bubblewrap (`src/officesandbox.cpp`, `apps/confine.cpp`), one document at a time, 150 ms after the
    arrows have stopped on it, killed when they leave it; the last four PDFs are kept, in a folder of the session's runtime directory that goes with
    the process. **Bounds**: 20 s, 64 MiB for the document and for its pages, 1.5 GiB of memory and 96 tasks for the whole, 1 GiB of data and
    20 s of processor for each process, 256 MiB of files in memory. **It sees** `/usr`, the fonts, LibreOffice's configuration and the document
    under a name of ours: no other file, no network, no bus, no display. Macros, Python, active content and links to other files are off.
    The document must be what its name says (its first bytes; LibreOffice is told which filter reads it and never chooses): a damaged one,
    one with a password, a web page named `.xls` keep their card, with a sentence. **Never outside the sandbox**: without LibreOffice,
    bubblewrap, user namespaces, a scope of the user's systemd (a dev run does without the scope), or on a processor without a list of refused
    calls (x86-64 and ARM64 have one), the card says that the content does not show.
19. P19 Archives (R-6.13.5, R-6.13.6, ADR-0089): the archives Files expands, and rar, cab, disc images, cpio, rpm, jar, apk and comic books. The
    card shows at once with "Reading the archive…", then `ArchiveView.qml` takes its place: how many files and folders it holds and what they weigh
    once expanded, then its items in their folders, folders first, by name, each with its size. The list scrolls with the keys; the button is
    "Open with Files". `ArchiveContents` asks `bsdtar` for the list, in the sandbox of P18 without a scope: it sees `/usr` and the archive, writes nowhere, and expands
    nothing. **Bounds**: 8 s, 12 MiB of list, 50 000 items read and 2 000 shown, 512 MiB of data and 10 s of processor; past one of them the end of the list
    says there is more. A damaged archive shows what could be read, and says so. One under a password shows its names if they aren't
    hidden too.
20. P20 The picture itself (audit of 2026-12-26, A5-46, A11-48). For a still picture shown from a file, not in a Glance:
    - **Rotate** (Ctrl+R, Ctrl+L, Tools, the toolbar) turns the file, as Files' quick action does, with the same code
      (`apps/files/src/imagerotate.h`: a JPEG by its orientation mark, a PNG, WebP or TIFF without a loss, through a second file
      that takes the first one's place once it is whole). One word had two meanings in the two apps, and a picture turned here came
      back unturned (the audit of 2026-12-24 had kept them apart). A picture that cannot be turned without a loss or that is
      not the person's to write, a page of a TIFF and a PDF are turned on the screen only, and the line under the picture says so.
    - **Copy** (Ctrl+C, Edit, the picture's menu) puts the picture as it is turned, and the file, on the clipboard. When text of the
      picture is selected (P13), Copy takes the text.
    - **Crop…** (Ctrl+K, Tools, the picture's menu; `CropLayer.qml`, `Crop.js`): what stays is clear, the rest is dimmed. The frame
      is pulled by its corners and sides, moved by its inside, drawn again outside it; the arrows move it by one pixel (Ctrl by ten,
      Shift changes its size); Enter or Save This Part…, Esc or Cancel in the bar at the bottom.
    - **Save a Copy…** (Ctrl+Shift+E, File; `SaveCopySheet.qml`): the width in pixels (never more than there are; the height follows)
      and the format (those Qt writes among JPEG, PNG, WebP and TIFF). The copy is a new file beside the picture, "name 2.ext", the
      first free number: no file is ever written over, the picture itself is only read, and a copy that fails (a full disk, a
      folder one may not write in) leaves nothing behind and says so. It is then shown, next in the list.
    - The picture's menu opens with the right button, the Menu key and Shift+F10 (A8-29).
21. P21 The file (audit of 2026-12-26, A5-46), in File: **Open With…** (the session's own chooser, through the OpenURI portal),
    **Show in Files** (selected in its folder: `grassfield-files --select`, as the card's button of P15), **Send with LocalSend…** (Omarchy's sharing app, when it is installed) and **Move to Trash** (Delete
    or Ctrl+Backspace, as in Files): the next file is shown at once, the way one sorts photos; after the last one the one before, and
    the window closes when none is left. A Trash that refuses the file keeps it and says so. None of them acts in a development
    session (ADR-0019), nor while a slideshow runs.

**Components (UI audit of 2026-12-12, K1, K2, K6).** The page thumbnails and the Viewer's file plates are `SidebarRow` plates: the accent for the current one while the window is key, the inactive selection while it is not. The Viewer's Info is the one `Popover`, a tail's height under the toolbar, its tail pointing at the Info button. Glance's close hovers with the hover ink at `material.hoverOpacity` (Q-46).

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| P1 URL validation, P9 size caps, P5 caps, routing by type, P11 browse list (hidden/unreadable opened file, unreadable siblings, symlinks, a file that disappears, cancel), P13 commands and links | `tests/unit/preview/tst_previewlogic.cpp` (gtest, 24 tests, run by `scripts/dev/test.sh`) | L0 |
| P13 languages, TSV, hit testing, selection and copied text, links, QR codes; one reading per image, cancel, missing tools; the layer on the picture, drag, I-beam, context menu, chips | `tests/unit/tst_previewtextinimages.qml` | L0 |
| P13 the Settings row | `tests/unit/tst_settingslanguage.qml` | L0 |
| P14 what can be printed, a picture and a Markdown document made into a PDF on a worker, the dev guard | `tests/unit/preview/tst_previewapp.cpp` (PrintsPicturesPdfsAndTextsOnly) | L0 |
| P14 the PDF of a picture and of a text (pages, paper, orientation, black ink), the portal's call | `tests/unit/memos/tst_printdocument.cpp` (the shared `apps/printdocument.h`) | L0 |
| P11-P12 viewer state, list arriving after the opened file | `tests/unit/tst_previewviewer.qml`, `tests/unit/tst_previewlisting.qml` | L0 |
| Off the window's thread: inspection on a worker (newest answer kept), the SVG bound, the text pieces, sidebar snippets on a worker, one decode for both recognitions at nice 19 with one OpenMP thread, the battery rule, a folder that does not answer | `tests/unit/preview/tst_previewapp.cpp`, `tst_previewlogic.cpp` (gtest), `tests/unit/tst_previewasync.qml` | L0 |
| P11 browsing with the arrows, rotate/zoom, sidebar, info, Glance arrows | `tests/visual/preview-browse.sh` (nested, standalone) | L1 |
| P5 Markdown: type, pictures (local images only, never fetched, never a device or FIFO, bounded), raw HTML as text, rendered HTML from the backend, long documents as source | `tests/unit/preview/tst_previewlogic.cpp` (Markdown.*), `tst_previewapp.cpp` (MarkdownIsRendered...) (gtest) | L0 |
| P5 Markdown view: rendered then source, selection and copy of the text, pictures fitted, theme colours, web links only | `tests/unit/tst_previewmarkdown.qml` | L0 |
| P7 the Glance header moves the window, not from a control, no double-click action; a drag from any app toolbar control never moves its window | `tests/unit/tst_previewglance.qml`, `tests/unit/tst_windowcontrols.qml` | L0 |
| Moving the viewer (image, Markdown) by its toolbar and the Glance (Markdown, image) by its header; Markdown rendered, light and dark | `tests/visual/preview-move.sh` (nested at 1.25, standalone) | L1 |
| P15 the button of each item, nothing that runs offered, the Trash, a folder's items and weight (the same sum as KIO's), the command given to Files | `tests/unit/preview/tst_itemcard.cpp`, `tst_previewapp.cpp` (AnItemWithoutAPreviewHasItsCard) (gtest) | L0 |
| P15 the card's lines and name, the button's words, a folder's sum arriving, Files that does not start | `tests/unit/tst_previewglance.qml`, `tst_previewviewer.qml` | L0 |
| P16 the lines given and refused, the bound, a path refused, an old report dropped, the end of Files with and without a first message; one Glance for Files, its crash said, the items around one, the selection that follows | `tests/unit/preview/tst_glanceinput.cpp`, `tst_previewapp.cpp`, `tests/unit/files/tst_glancelink.cpp`, `tst_largefolder.cpp` (gtest), `tests/unit/tst_filesbrowser.qml` | L0 |
| P17 full screen, its header that leaves and comes back, the contact sheet, Esc one step at a time, Space, Up and Down | `tests/unit/tst_previewglance.qml` | L0 |
| P17 a thumbnail of the shared cache: of this version only, never of another file | `tests/unit/preview/tst_itemcard.cpp` (gtest) | L0 |
| P18 the command of the sandbox, the settings, the first bytes, the list of refused calls installed in a child and tried, the descriptors and the bounds of the command, the deadline, the size, cancel, the pages kept and removed | `tests/unit/preview/tst_officepreview.cpp` (gtest) | L0 |
| P18 the walls (no file, variable or network of the user's, nothing written but 256 MiB in memory, no namespace, no capability) and LibreOffice behind them | `tests/unit/preview/tst_officepreview.cpp` (TheWallsHold, LibreOfficeMakesThePages; skipped without bubblewrap, user namespaces or LibreOffice) | L0 |
| P18 the card, its line, the pages in its place, the button, a late answer, leaving | `tests/unit/tst_previewglance.qml` | L0 |
| P19 how a listing is read (names with any byte, links, devices, folders left out, twice the same, a cut one, the bounds), real archives of five formats, one cut, one empty, one under a password, the walls, a listing that never ends | `tests/unit/preview/tst_archivecontents.cpp` (gtest; the real ones skipped without bubblewrap or user namespaces) | L0 |
| P19 the card, the list in its place, what is missing said, the keys, leaving; P7 a long text that scrolls with the keys | `tests/unit/tst_previewglance.qml` | L0 |
| P18 the memory of the scope (`MemoryMax`) in a real session | on the owner's machine | L2 (owner) |
| P16 through `uwsm-app` (does the pipe hold?), P17 full screen under Hyprland, both with Orca | on the owner's machine | L2 (owner) |
| P20, P21 the crop's frame and its keys, the copy's sheet, Delete and the next file, a turn, the picture's menu by the keyboard, the displays kept on; P4 the password, the matches, the arrows | `tests/unit/tst_previewedit.qml` | L0 |
| P20, P21 a turn written, a copy never over another file, nothing left by a failed one, the Trash, the clipboard; P3, P5 a large or cut JPEG, a long, empty or missing file; P6 the inhibitor given back in every case (against a stand-in of the session's service) | `tests/unit/preview/tst_previewapp.cpp`, `tst_previewlogic.cpp` | L0 |
| lint | `scripts/dev/qmllint.sh` (covers `apps/**`) and `check-textformat.py` | L0 |
| config | `Hyprland --verify-config` for `dev.lua` and `session.lua` with `GRASSFIELD_CONFIG_DIR` | L0 |
| P2-P7 | nested screenshots: image + zoom, multi-page TIFF, GIF, PDF with thumbnails, text, binary notice, the first part of a 3 MB text, video, audio, Glance from Files and from a desktop icon, multi-file Glance, light and dark | L1 |
| P9 | nested: 50000 x 50000 PNG header shows the "too large" notice (RSS stays near 160 MB), `http://` and `file://host/` arguments refused | L1 |
| P7 sizing | nested GF-REF 1920x1080 (`scripts/nestctl clients`): 1200x800 PNG 1134x796, PDF 620x796, text 720x560, video 800x520 | L1 |
| P10 | `tests/integration/global_menus.sh` T1c: menus in the bar, Go > Next File and File > Close Window clicked with the pointer; phase B (no registrar): T0, clean log | L1 |
| HEIC, real audio output, compositor titlebar skip (the client chrome tag) | not testable here (no HEIC plugin, plugin not loaded in nested) | L2 (owner) |
| P13 with the real tools: a screenshot and a photo (EXIF-rotated) with text, French and English traineddata, a QR link and a QR Wi-Fi code, Ctrl+C and Super+C pasted elsewhere, the clipboard history skipping the QR copy, Glance, tesseract or zbar removed | nested screenshots on the owner's machine (not run yet) | L1 |

## Interfaces / contracts
- Desktop entry `org.grassfield.Preview.desktop`: `Exec=grassfield-preview %U`, MIME types of the common image, PDF,
  text, video and audio formats. Glance has no desktop entry.
- Settings: `preview.textInImages` (boolean, default true; read with the appearance from `grassfield.json`, watched).
- Commands (P13, looked up at use time, optional): `tesseract` with its traineddata (`tesseract-data-eng`, and the
  session language's), `zbarimg` (`zbar`); `xdg-open` for a QR code's link.
- D-Bus: `org.freedesktop.portal.Desktop` `org.freedesktop.portal.Print.Print` (P14) and `org.freedesktop.portal.OpenURI.OpenFile` (P21)
  on the session bus, never from a dev session; `org.freedesktop.ScreenSaver` `Inhibit` and `UnInhibit` (P6).
- Files read: `files-views.json` in Files' state folder (P11, read only).
- Commands (P15): `grassfield-files` (next to the program, else on the PATH; `GRASSFIELD_FILES_CMD` in a dev session).
- Commands (P18): `/usr/bin/systemd-run`, `/usr/bin/bwrap`, `/usr/bin/soffice` (optional), by their full path; none in a shell.
- Environment: `GRASSFIELD_PREVIEW_QML` (dev QML dir), `GRASSFIELD_PREVIEW_CMD` (callers: program and arguments of
  the dev build; `--glance` in it is ignored), `GRASSFIELD_CONFIG_HOME` (appearance file), `QT_QUICK_CONTROLS_STYLE`
  (default Basic, for QtPdf's views).
- Tokens: `preview.*` group of `ui/tokens/tokens.json`, plus `typography.monoFamily`.

## Dependencies (verified 2026-10-17)
Qt 6.11.2 (Core, Gui, Qml, Quick; runtime QML modules QtQuick.Pdf from `qt6-webengine`, QtMultimedia from
`qt6-multimedia`, image plugins from `qt6-imageformats`/`qt6-svg`), KDE Frameworks 6 KService (P15, the default application; 2 ms at the
start), gtest (tests only). P13 uses `tesseract`, `tesseract-data-eng` and `zbar`, Omarchy base packages (`install/omarchy-base.packages`
of v4.0.6), at run time only and only when installed (no package dependency of Grassfield). Build: `apps/preview/build-direct.sh` (g++), `CMakeLists.txt` for the package (not built here, cmake
is not installed).

## States (UI audit 2026-12-09, section 10.6)
An item that cannot show has its card (P15). Every other notice in place of a view (`Message.qml`) is the shared state form
(StateMessage, docs/specs/ui.md, States): its first line, the line under it, the shared Spinner while a PDF loads ("Loading…"). A media file that cannot be played says a written sentence
for the kind of error (format, permission, unreachable, unreadable); a decoder that refuses an image says "This image cannot be
decoded."; the media framework's or the decoder's own words go to the journal, and the media failure's behind Show Details.

## Known limitations
- Markdown: Qt's reader (CommonMark with GitHub tables, task lists, strikethrough and autolinks), not every extension
  (no footnotes, math, diagrams, emoji shortcodes, heading anchors); raw HTML in a document shows as text; a remote
  picture shows its alternative text (never fetched); a link to another file or an anchor does nothing; no syntax
  highlighting in code blocks; the source view's choice is not remembered between files.
- No annotations or page editing; a crop and a copy (P20) are of still pictures only. A copy holds the pixels alone, not the date and
  place a camera wrote (they stay in the picture). Print (P14) prints the whole file shown: the sheet's Pages chooses
  among its pages; the sheet opens on its own (no parent window is passed to the portal), not attached to the Viewer's window.
  A picture prints at most 4096 px per side, a text file up to 2 MiB (a longer one is not printed). Print through the real
  portal in a nested session is not verified yet.
- A Glance is sized for its first file; later files of a multi-file Glance are fitted into that window. Moving it
  to another output keeps its size.
- An office document looks as LibreOffice prints it: a sheet comes in the pages it would print, a presentation without its animations, and a
  font the document asks for and the machine lacks is replaced. A `.docx` cut short may show what LibreOffice could repair, without a word.
- The contact sheet shows the list the arrows go through (P11, P16).
- Glance opened from the desktop (OFF in desktop keyboard safe mode, back with the macOS-model redesign) does not
  take the keyboard focus (layer-shell on-demand focus): Space on the desktop closes it; click it before using
  the arrow keys.
- libtiff prints "foo: Not a TIFF or MDI file" to stderr while Qt probes multi-page TIFF; harmless.
- Select Text in Images (P13) reads still images only: not a page of a multi-page TIFF, not an animated GIF or WebP, not
  a PDF (a PDF's own text is selectable through QtPdf; a scanned PDF has none), not a video frame.
- Its accuracy is tesseract's: screenshots of plain UI text read well, photographs, handwriting, stylised or very small
  text and text at an angle less so (the boxes are axis-aligned, a word at an angle gets a box around it); words below
  the confidence floor are left out, so a part of a line can be missing. Only the installed traineddata are used: the
  session's language and English (Omarchy installs `tesseract-data-eng` only; French needs `tesseract-data-fra`), no
  automatic detection of other languages or scripts. Images larger than 8192 px per side are read scaled down.
- Not built from macOS Live Text: the Live Text button that highlights every text of the picture, data detectors in the
  text (dates, addresses, phone numbers), Look Up, Translate and Share in the context menu, triple click (line), the
  selection scrolling the view when a drag reaches its edge, and Live Text in video and in Quick Look's other kinds. A
  QR code's chip has no target-app icon (the browser's), and its glass is the window's opaque material (the play
  control's): the blur of the picture behind it waits for ADR-0024 phase 3.
- A QR code's link does not open from a dev session (ADR-0019 guard), and only http and https links open; any other code
  is copied, never shown.
