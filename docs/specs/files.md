# Files spec · apps-engineer · M4

Words (lot 6 of ADR-0068; cahier des charges R-4.8.5, `docs/design-system.md` section 13, `docs/specs/i18n.md`): Get Info is
**Show Card** (fr « Afficher la fiche ») and its window is the item's card ("%1 Card", « Fiche de %1 »); Make Alias is **Make
Link** (« Créer un lien »; the link is named "%1 link", « %1 (lien) », and the messages say link); Quick Look is **Glance**
(« Regard », « Regard sur « %1 » »); Move to Trash is « Mettre à la corbeille » in French; the print sheet's PDF pull-down says
"Open in Viewer". Where this spec still says Get Info or alias, it names that command and window. Kept identifiers (R-4.8.3):
`CardWindow.qml`, `InfoCard.qml`, `getInfo()`, `makeAlias()`, the menu ids `info` and `alias`, `--info`, `FolderModel::info`, `glance()`.

Goal (cahier des charges § 6.13, R-6.13.1 to R-6.13.14, owner decision Q-66): Files and Glance hold their own against the best
file managers in daily use, in a form of Grassfield's own. Other file managers measure the gap; they justify no form (R-0.4).
Where Files stands, its open defects and the plan with its follow-up are in the audit of 2026-12-25,
`docs/testing/files-audit-2026-12-25.md` (lines E0.1 to E3.9); a pull request of that plan cites its line.

## macOS reference behavior (described in words; history, not a reason: ADR-0068)
- The file manager is one opaque window: a sidebar on the left (Favorites with the standard user folders,
  Locations with volumes and the network, Tags), a unified toolbar (back/forward, folder title, view switcher for
  icons/list/columns/gallery, action menu, search field), the folder contents, and optional path and status bars
  at the bottom ("12 items, 120 GB available").
- Toolbar (ADR-0024 lot 5, C-12; the toolbar's one grammar, docs/design-system.md section 12.9): the items sit in the
  shared 26-pt groups (see "Toolbar capsules" below); the last
  item is 8 from the trailing edge (`window.itemsInset`), and there is no line under the toolbar until the icons or the
  list scroll under it (or a tab bar sits there).
- Window and sidebar (macOS 27 Finder, ADR-0024 lot 2): a white content area (#292929 in the dark appearance); the sidebar
  edge to edge in Mist (cahier des charges § 6.3; ADR-0068 lot 4, which replaced the floating panel of ADR-0024's amendment
  2026-11-03): `SidebarPanel`, `color.*.sidebarFill` with the sidebar class's grain and a matt edge on the content's side, its rows
  `window.sidebarPanelInset` from the window's edges as before; icons in the window's secondary ink, Grassfield's own symbols (UI
  audit of 2026-12-12, T3: `PlaceSymbols`, `apps/files/src/placesymbols.cpp`, names a file of `branding/icons/symbolic` for every
  place: Recents `clock`, Home `home`, Desktop `desktop`, Documents `document`, Downloads `download`, Pictures `wallpaper`, Music
  `music-note`, Videos `film`, Applications `apps`, a folder `folder` or, on a server, `globe`, a saved search `search`, Computer
  `drive`, a volume `drive`, `drive-external` (removable, USB, card), `disc` (optical), `phone` or `camera` from its backend's
  icon name, Network `globe`, Trash `trash` or `trash-full`, Eject `eject`; never the installed theme's `-symbolic` icons; the
  Open and Save panels show the same; `tst_placesymbols.cpp`, `tst_filessidebar.qml`); they follow Text Size with the names;
  32-pt rows under 34-pt section headers (`SidebarHeader`, shared with the Store: ADR-0107); the current place on the one sidebar row (`SidebarRow`: the accent while the window is
  key, the inactive selection while it is not; UI audit of 2026-12-12, K1, which replaced Files' neutral fill). A selection in the
  views is the selection pair (white on the light accent in both appearances) while the window is key.
- Icon view shows large icons or thumbnails with names below; a selected item gets a grey rounded backdrop and an
  accent pill behind its name. List view has sortable columns (Name, Date Modified, Size, Kind), folders show "--"
  as size, dates read "Today at 14:05" (written again at midnight and when Files comes back in front: `FolderModel::lookAtDay`).
  Sorted by something that has no column (Created, Last Opened, Tags, Application), the list shows it in place of Kind, with the arrow. A row being
  renamed has no accent plate, so that its field and the field's ring show. Column view shows one column per folder level with a preview column for a
  selected file. Gallery view shows a large preview of the selected item above a strip of thumbnails, with an optional
  preview pane on the right (name, kind, size, dates, tags); Left/Right walk the strip, Space opens the quick look.
- Colour tags: the item menu ends with a row of seven colour dots; clicking one tags the selection (or removes the tag
  when every item has it). Tagged items show small coloured dots next to their names in every view; the sidebar's
  Tags section lists the tags in use, and clicking one shows the tagged items.
- One name for one folder (R-8.5, audit A5-41): the person's own folders of `user-dirs.dirs` that keep their English name on the disk
  (Downloads, Pictures, Music, Videos, Documents, Desktop, Templates, Public) are shown in the person's language wherever they
  appear: the views, the title, the path bar, the menus, the messages of a view, the Open and Save panels, as in the sidebar
  (`FileLogic::shownFolderName`, the one rule). The disk is untouched: the address stays (Go to Folder, Copy Path), a folder
  the person renamed keeps its own name, and the card tells the name on the disk. A rename that keeps the shown name does nothing.
- Kinds are written with a capital, and the usual types whose comment in the MIME database is long or unclear have a short name of our
  own (`FileLogic::kindText`: Text, TAR archive, Excel spreadsheet, App launcher…), so the Kind column holds them at the default width.
- A launcher (`.desktop`) outside the Applications location shows a launcher's icon and the kind App launcher, never the icon, the
  comment or the thumbnail it asks for (audit A5-22: one wore the PDF icon).
- Tabs appear from the second tab (Cmd+T), or always with View > Show Tab Bar (Shift+Cmd+T); a tab drags to reorder,
  onto another window or out to become a window (section "Tabs and windows"). Get Info opens a small separate window (one item, or one card for a selection of several: F9); its labels (and Customize Folder's) take a column as wide as the widest label, never past `files.infoLabelMaxWidth`, eliding past it (UI audit 2026-12-09 § 10.2). Space opens
  Glance. Type-to-select jumps to the first matching name. Drag and drop moves on the same volume and copies
  across volumes.

## Purpose and non-goals
Browse and manage files on KDE Frameworks KIO (owner decision D6): the feature is called "Files" (code
`grassfield-files`, app id `org.grassfield.Files`; never "Finder"). Trash, mounts, network protocols and thumbnailers
are KIO/Solid's, never reimplemented. Non-goals for v1: an indexed search (the shell Search covers files; the tag
search walks one folder tree, F16), named tags created in Files (only the colour tags are set here; tags of other
applications are shown, kept and searchable), sharing services of its own (the Share menu offers Connect's paired devices and
LocalSend, Omarchy's: see "Share menu" below), a built-in viewer (Space
starts Glance of `grassfield-preview`, see `docs/specs/preview.md`). Recents and Group By arrived with PR 2 ("Views and
selection").

## Functional requirements
1. F1 Launcher `apps/files/src/main.cpp`: `QApplication` (KIO's widgets library expects one; its dialogs are Grassfield sheets, ADR-0035 D-12 a),
   `setDesktopFileName("org.grassfield.Files")`, `grassfield-files [locations...]` opens one window per location
   (default: home). One process holds them all (ADR-0086, `src/filesinstance.h`): it owns `org.grassfield.Files` on the session's bus (a
   development run and a run with its own state directory have other names), and a later start hands it over what it was asked to show,
   then leaves: `Show(as addresses, s how, s token)`, how being `windows`, `select` (the tab that already shows the folder, else a new
   window) or `info`. An address is shown, never opened (R-6.13.2): `--open` is not handed over, and a call has no word for it. A Files
   that does not answer in 5 s is not waited for (R-6.13.12). QML from the baked-in directory (installed `/usr/share/grassfield/files/qml`); a dev session only may
   name another with `GRASSFIELD_FILES_QML` (`runmode::devValue`: an installed Files never loads its interface from a
   directory the environment names). Image providers `image://icon/<theme name>` (asynchronous for QML, rendered through
   QIcon on the GUI thread only, a few milliseconds per event loop turn) and `image://thumbnail/<id>`. Everything
   but `main.cpp` is the Files library (`apps/files/files-core.cmake`, a static library) that `grassfield-portal` links too:
   its Open and Save panels (`FilePanels.qml`, `FilePanel.qml`; ADR-0035 D-4, `docs/specs/system-dialogs.md` section 1) are
   Files' browser, with a tab that browses for a panel (`BrowserTab.chooser`: no file operation, items the panel cannot take
   dimmed through `FolderModel.chooser`).
2. F2 Listing: `FolderModel` = the items of a KIO `KDirLister` (`ListingModel`, one flat list) behind a `QSortFilterProxyModel` with flat QML roles
   (name, url, iconName, isDir, size(Text), modified(Text), kind, thumbnail, largeThumbnail, selected, hidden, canPreview,
   emblem, tags, tagColors, folderColor, folderGlyph, group).
   Sort By the eight keys of "Views and selection" (Name natural and case-insensitive, Kind, Application, Date Last Opened,
   Date Modified, Date Created, Size, Tags) and Group By; Keep Folders on Top; ascending/descending (the dates and Size
   default descending, the others ascending: `FileLogic::defaultDescending`); show hidden files; name filter (search field).
3. F3 Selection: click, Shift (range), Ctrl (toggle), Ctrl+A, rubber band (icon, list and column views), keyboard arrows, Home/End,
   PageUp/PageDown, type-to-select (without case or accents; a letter typed again goes to the next name it begins, as in the menus: `TypeAhead`; `files.typeaheadResetMs`, which refers to the one delay `control.typeAheadResetMs`, 1 s;
   the prefix through Grassfield.Ui's `TypeAhead.extend`, shared with the menus and Settings' lists; a space typed within that
   delay belongs to the name, `TypeAhead.accepts`, otherwise Space is Glance: audit of 2026-12-25, E1.5). The selection is keyed by URL and survives re-sorting.
4. F4 Views: Icon (thumbnails), List (sortable headers), Columns (miller columns + preview column), Gallery (F15);
   Ctrl+1/2/3/4, View As (item and background menus), the global View menu and the toolbar switcher. The view and the
   sort chosen in a folder are that folder's (decision F-3, `files-views.json`): a folder opens in its own view, a folder
   without one in the view the tab already shows (a new tab: the default `view/mode`), and column view sticks while
   browsing; its own sort key and order, else the default `view/sortKey`/`view/sortDescending`. Keep Folders on Top,
   Show Hidden Files and the preview pane of each view stay global (QSettings `Grassfield/Files`); each folder keeps its
   view, sort, grouping, icon size, columns and width in the column view (F-3). Tag search results (F16) in the column mode show as a list.
   **The icons' size** (R-6.13.10): seven sizes from 32 to 256 px (`files.iconSizes`; the usual one, 64, is `files.iconSize`), kept for
   the folder. Ctrl and the wheel over the icon view give the next size for each notch, Ctrl++ (Ctrl+= too) and Ctrl+- the same
   from the keyboard, Ctrl+0 goes back to the default size; also in View (Larger Icons, Smaller Icons, Default Icon Size) and in View
   Options. The view changes size round one item (`IconView.resize`): the one under the pointer for the wheel, else the current one,
   else the first in view; at the top of the folder it stays at the top. A cell keeps the same room round its icon and is never
   narrower than the usual one, so a name reads as well under a small icon. Thumbnails are made again for the new size; the ones
   there are stay until then, and fewer large ones are kept than small ones (32 MiB, at least 128: `ThumbnailLru::capacityFor`).
   **View Options** (Ctrl+J, View > Show View Options, the item in the background and Action menus; FP-47, FP-86): one popover under
   the view switcher, not modal, about the folder and the view shown, which it follows: Sort By and Descending, Group By (icons and
   list), Icon Size (a slider with a stop for each size, icons), Columns (list). A change applies at once and is the folder's. "Use as
   Default" makes what the folder shows (view, order, groups, icon size, columns with their widths, its width in the column view) what every folder without options of
   its own opens with; the button is dimmed when that is already so, and in a search, Recents and Applications, which open in a way of
   their own. "Follow the Default" drops what the folder had of its own. A line under the folder's name says which of the two it is.
   The keyboard starts on the first control and stays there while the view changes; Esc or Ctrl+J gives it back to the files, a press
   outside closes the panel and does what it does anyway. In a short window its rows scroll. The Open and Save panels follow the
   defaults and have no View Options.
   **The list's columns** (R-6.13.10): Name first, always, then any of Date Modified, Size, Kind, Date Created, Date Last Opened, Tags
   and Application, in the order and with the widths chosen for the folder (`columns` in `files-views.json`: `[{id, width}]`, a width
   left out is the column's own; none: Name alone). A folder without columns of its own shows Date Modified, Size and Kind; Recents
   shows Date Last Opened, the date it is sorted by, in place of Date Modified. Name takes the width the others leave. The edge between
   two headers moves with the pointer: the column it goes towards gives its width to the other, then the next one gives, down to
   `files.listColumnMinWidth`, so the table never outgrows the window (`Nav.moveListEdge`); a double-click on it fits the column at its
   left to what it shows (Name's edge: the first column), at Name's expense. A header dragged sideways moves its column, an upright
   insertion line shows where. A right-click on the header, View > List Columns and the item and background menus choose the columns;
   one added out of sight is scrolled to. **Keyboard**: the header is one stop of Tab (Shift+Tab from the rows): the arrows go from
   header to header, Space or Return sorts, Shift and the arrows set the width by 8 px, Ctrl and the arrows move the column, the Menu
   key or Shift+F10 opens the choice, Down or Escape goes back to the rows. A role is read only for a column that is shown.
   **In the list and the columns**, a picture and a film show their thumbnail in place of the type icon (`isPicture`); a document
   keeps its icon, its page being a blank sheet at that size. **A folder's Size** is the number of items it holds ("23 items"), hidden
   ones only when they are shown, "--" until it is known and where it can't be. It is counted for the rows a view shows
   (`src/foldercount.*`): on a worker, 16 folders at a time, only where the whole path stays on local disks (the rule of
   Dimensions, `ImageSize::check`: a share or a FUSE mount is never opened), up to 100,000 items ("Over 100,000 items"). The last 256
   folders counted are watched: a copy into one shows its number grow, twice a second at most. Sorting by Size does not use it: folders
   stay together, by name.
   **Folders expanded in place** (FP-34, R-6.13.9), in the list only: the chevron before a folder's icon shows what it holds under it,
   one step further in, and folders open inside it the same way. **Keyboard**: Right expands the selected folders, then goes to the first
   item inside; Left closes them, then goes to the folder that holds the item. The items inside are rows like the others: selected,
   opened, renamed, dragged, tagged, deleted and shown by Glance at their own address, in the order of the list, a folder always just
   before what it holds; in groups, they are in their folder's. Selected with the folder that holds them, they go with it and are taken
   once (`selectedUrls`). The status bar counts the rows shown. Each expanded folder is listed by a `KDirLister` of its own, so changes
   made there show; its file system is asked first on a worker (`FsKindCache`), so a share that does not answer holds nothing: after
   `files.loadingDelay` the horizon line crosses under the folder's name. A folder that cannot be read says why in the banner and stays
   closed. Closing a folder selects it when nothing else is left selected. The folders stay expanded when the list is read again or one
   of them is renamed; going to another folder, or to another view, closes them. Search results, Recents, the Trash, Applications and the
   Open and Save panels do not expand, and keep no room for the chevron.
5. F5 Sidebar: Favorites = Home, Applications, Desktop, Documents, Downloads, Pictures, Music, Videos when the folder exists
   (Applications always; Go > Applications, Ctrl+Shift+A; whether a folder exists is asked off the GUI thread, and one on a
   mount that does not answer stays listed, dimmed, until it answers, ADR-0035 4b-18); Tags (F16);
   Locations = Computer (`/`), Solid storage volumes (not ignored, filesystem usage) with mount on click and eject
   (`Solid::StorageAccess::setup/teardown`), every other filesystem udisks2 lists (the internal drives' partitions, mounted
   or not; `VolumeLogic::volumes`: no swap, EFI, boot, reserved or recovery partition, no hint-ignored or hidden one, none
   mounted on the system's own paths such as `/`, `/boot`, `/home`, `/var`), named by label else by size ("500 GB Volume"),
   mounted on click by udisks2's `Filesystem.Mount` (polkit through the session's own agent; never a format, a
   partition or a write), the list kept by udisks2's ObjectManager signals. A removable volume is ejected (the row's button, its
   menu, File > Eject, Ctrl+E); any other mounted one but the system's is unmounted by the same paths, without a button
   (`Filesystem.Unmount`, never forced; R-6.13.11), and the encrypted container it came from is then locked when that asks
   nothing (`volumeactions.h`). An encrypted volume still locked has its row too, with the lock sign: a click, or Unlock… in its
   menu, runs `udiskie-mount` with the password command the session's udiskie has, so `grassfield-askpass` asks in the shell's
   secret sheet and udiskie unlocks and mounts; **the passphrase never enters Files**. The volume inside then takes the row's
   place and opens. A passphrase refused is said in the banner; a closed request is not. Then the phones, tablets and players
   plugged in (Phones, below). Network (`remote:/`) only when a KIO `smb` or `sftp` worker exists (its
   listing hides kio-extras' two lists of phones, `mtp:` and `afc:`, which have their places here; the second had an Apple
   trademark for a name, master-prompt §14: `FileLogic::hiddenNetworkEntry`),
   Trash (`trash:/`, full/empty icon from the trash folders, see below). Items accept drops.
   **Applications** (`grassfield-apps:/`, macOS: Finder's Applications): a virtual, read-only location listing the desktop
   applications the shell's Apps grid lists, by the grid's own behaviour (`ApplicationsLogic`: Quickshell 0.3.2's
   DesktopEntries as measured, `shell/apps/hidden-entries.sh`, `Model.disambiguate`; the header of
   `applicationslogic.h` lists the rules). Not the desktop entry specification: Quickshell does not read TryExec, so an entry
   whose program is missing is listed here as in the grid, and it trims each line but not the blanks around `=` (a CRLF file
   is listed as GLib and KConfig read it, `Name = x` is not understood, and a `Categories` list that ends without `;` behaves
   as in the grid). Quickshell 0.3.1 read lines untrimmed (it dropped a CRLF file and ignored `  NoDisplay=true`); Files follows 0.3.2, the version CI pins. Two apps of one name are told apart as in the grid
   ("Files" and "Files (GNOME)"). `tests/shell/apps_grid_vs_files.sh` runs the real Quickshell DesktopEntries, the script
   and Model.js and the Files logic on ~130 fixture entries and requires equal lists, in English and French; localized names,
   theme icons through the same provider as the rest of Files, sorted by name. Search filters it by name. Double-click, Ctrl+O (File > Open) and
   Ctrl+Down start the application (`FilesApp::launchApplication`, the way the Apps grid starts it: the Exec line without its
   field codes, behind `xdg-terminal-exec` for Terminal=true entries, in the uwsm-app scope of a real session; Return renames
   in Finder and here, so in this read-only location it is refused like F2); Get Info shows what the desktop entry says. Nothing can be renamed, copied, moved, trashed or created in it,
   nothing can be dropped into it or dragged out of it; the refusal reads as Finder's (no permission to access some of the
   items) and the menu items are dimmed, not hidden. An absolute `Icon=` file is decoded by `appicons.h` (PNG, and SVG that
   names nothing outside itself; sizes capped; on a worker thread; see security.md GF-070); anything else shows the generic
   application icon. Known differences from the grid (symbolic link loops, the icon decoder) are listed in `applicationslogic.h`.
6. F6 Operations, all KIO jobs: copy/cut/paste (`KIO::paste`, `text/uri-list` + KDE cut flag + GNOME format),
   Move to Trash (`KIO::trash`), Put Back (`KIO::restoreFromTrash`), Delete Immediately (only in `trash:/`,
   confirmed), Empty Trash (`KIO::emptyTrash`, confirmed), New Folder (`KIO::mkdir`, "untitled folder", inline
   rename), Rename (`KIO::moveAs`, inline, F2, base name preselected), Duplicate ("name copy.ext", `KIO::copyAs`),
   drop (`KIO::move`/`copy`), undo/redo (`KIO::FileUndoManager`, Ctrl+Z / Ctrl+Shift+Z; one step per command: Rename N Items, Make Alias, New Folder with Selection, a tag, a comment, a rotation and the copies of pictures are kept by Files, ordered against KIO's by `newCommandSerialNumber`, review of PR #98). Errors show in a banner.
   Pasting copies into the same folder makes duplicates instead of a conflict.
7. F7 Opening: folders navigate; documents open with `KIO::OpenUrlJob` (MIME associations; KIO never runs an executable:
   `setRunExecutables(false)`). Programs are Files' own decision, before KIO, the Gatekeeper way (`src/launchguard.h`,
   `src/programlaunch.h`; GF-070 and DT-10 as amended on 2026-11-08 after the owner's report that AppImages and other
   programs could not be started; ADR-0011 amendment; `docs/specs/security.md` "Files opens apps the Gatekeeper way"):
   - a native program or AppImage runs, in the home folder, through the Dock's launch path; when it came from the Internet
     (the browsers' `user.xdg.origin.url` / `user.xdg.referrer.url`, kept by Expand on what it extracts and written by Files
     on what it copies from a server) a sheet asks first ("“Tool.AppImage” is an app
     downloaded from the Internet. Are you sure you want to open it?", with the host; Cancel is the default), and once the
     user said Open the approval (`user.grassfield.approved`, bound to inode, modification time and size) keeps it from
     asking again until the file changes; a program without the execute bit gets the same sheet, and Open sets u+x; one that
     can't run where it is (noexec, read-only) is copied to `~/Applications` first; a start that fails in its first second
     gets a plain alert (another computer's program, a missing library, an AppImage without fuse2);
   - a script opens in the default text editor; Open With > Terminal runs an executable one in the session's terminal;
   - Windows and Java programs are explained ("This file is a program for Windows; it doesn’t work directly on Linux."),
     with "Open with Wine/Bottles/Java" when installed, after the same origin line; a `.dmg` or `.pkg` is explained ("This
     file contains an app made for another operating system …") with Search the Store;
   - app launchers (`.desktop`) are still refused (a launcher outside an applications folder run after a sheet is a
     follow-up); program content under a document's name (also "Invoice" + any character but a dot + "pdf"), another
     computer's program and anything with other rights are refused; nothing runs from a server or the Trash; nothing under
     an Expand or Compress staging name (`.grassfield-expand-…`) is opened, listed, searched, renamed, copied, moved,
     dragged or trashed, and a killed Files' staging items are removed at the next start.
   Open With lists `KApplicationTrader::queryByMimeType` apps and launches with `ApplicationLauncherJob`; any application
   may run what it is given, so a downloaded program, AppImage, script, or Windows or Java program gets a sheet naming the
   application first ("… Are you sure you want to open it with <app>?").
8. F8 Context menus (Grassfield `PopupMenu`; opened with the pointer, no row is selected until it moves over one; `tests/unit/tst_filesmenulayer.qml`): item menu (Open, Open With, Open in New Tab, Open in New Window, Move to Trash, Show Card,
   Rename, Duplicate, Glance, Copy, Cut, Show in Enclosing Folder while searching), Trash item menu
   (Put Back, Delete Immediately…, Show Card, Copy), background menu (New Folder and New File, or Empty Trash…, Show Card, Paste,
   View As, Sort By, Show Hidden Files). The toolbar Action menu offers the same items. Submenus (Open With, View As,
   Sort By) open to the left of the menu, or move up, when they would leave the window (`PopupMenu.bounds`).
9. F9 The card (Show Card; the Get Info window before lot 6): icon/thumbnail, name (to be changed there, "The card's name"), kind, size (folders: `KIO::directorySize`), where, created, modified,
   opened, link target, owner, group, permissions, and Sharing & Permissions, which can be changed for one's own items (`FilesApp`, ADR-0028). Open with comes before Sharing & Permissions, whose rows
   follow each other; a size under 1 KB is written once. In the Trash it says where the item was and when it was deleted; a name whose
   letters are not UTF-8 has its real one under "Name on disk".
   Several items have one card (`SharedInfoCard.qml`, R-6.13.8), however many: their number, folders and files apart; the
   kind and the place when they share them; the total size (files added up from the listing, folders measured together by
   `FilesApp::directorySizes`; a folder that cannot be read gives "… without the folders", never a total that looks
   complete); the first and last creation and modification dates; the tags of all and "on some: …"; owner, group and
   permissions, "Mixed" where they differ. A tag, a permission or a group is given to every item, never to what a folder
   holds; when one item cannot be changed here, none is and the padlock says why. Permissions and tags are read, and
   changed, on a worker (`readShared`, `setSharedAccess`, `setSharedGroup`), each item pinned by descriptor as for one; what
   could not be changed is counted in one message. What the items share is decided by `SharedLogic` (pure). The card is of
   the selection as it was when it opened, its sizes and dates too; tags and permissions are read again after a change.
   In both cards the tag discs go under their label when they do not fit beside it.
10. F10 Window: tabs (section "Tabs and windows": Ctrl+T, Ctrl+W, Ctrl+Shift+W, Ctrl+Alt+W, Ctrl+Tab, Ctrl+Shift+[ ],
    Ctrl+Shift+T, Ctrl+Alt+Shift+T, middle click, drag), new window (Ctrl+N), back/forward (Ctrl+[ / ],
    Alt+Left/Right, a mouse's side buttons and the XF86Back / XF86Forward keys: `HistoryButtons.qml`, over every view and the
    sidebar, in the browser window and the Open and Save panels), enclosing folder (Super+Up, which reaches Files as Ctrl+Up: Ctrl+Up itself is the Overview's), open (Ctrl+O, Ctrl+Down), rename (Return, F2), Go to Folder (Ctrl+Shift+G / Ctrl+L:
    `~`, paths, `trash:/`), Home (Ctrl+Shift+H), reload (Ctrl+R/F5), hidden files (Ctrl+H, the key the menus show; Ctrl+Shift+. too, by the name each keyboard gives it), search (Ctrl+F),
    context menu (Menu, Shift+F10). Path bar (clickable, drop targets) and status bar ("N items, X available",
    "K of N selected (size)", job progress), both hidden by default (View > Show Path Bar, Show Status Bar; "Views and
    selection").
11. F11 Drag and drop: items drag out as `text/uri-list` (Drag.Automatic, works with other apps); drops on the
    background, folders, sidebar items and path segments; same filesystem moves, otherwise copies; Option (Alt) copies,
    Cmd (Ctrl) moves, Cmd+Option makes a symbolic link (`FileLogic::dropAction`, "Views and selection" Drop modifiers);
    Recents refuses every drop (no target, the drag shows it); spring-loaded folders open under a resting drag. Every view
    is a drag source (icons, list, columns, gallery strip); the column view keeps its columns until a drag that started in
    one has ended (`ColumnView.dragging`), so a spring-loaded folder never frees the column the platform drag runs in.
    A target under a drag (a folder of the icon, list, column or gallery view, a sidebar place, a path segment) shows the one
    drop target, `DropRing` (design-system 12.19): `drop.ringWidth` outside its plate, in the horizon line's colour; the
    accent border it used to have (`files.dropBorder`, kept only for the sidebar's insertion line) is gone. The sidebar's and
    the gallery strip's keyboard focus is a `FocusRing` outside the row, no longer a border inside it.
    The four views share one drag picture (`qml/DragSource.qml`): the held item's icon or thumbnail at the icon view's size and,
    for several items, their number (R-6.13.8), drawn at the press; a drag faster than the next frame goes with the item's plain
    icon. A listing scrolls while files are held at its edge (`qml/DragScroll.qml`; rows of the icon, list and column views,
    sideways for the columns and the gallery strip), whatever window or application the drag comes from: `FilesApp::dragMoved`
    tells where it is, and after each step `refreshDrag` tells the drag again what lies under a pointer that rests, so the drop
    goes to the folder on screen. Reduce Motion: a page at a time.
12. F12 Glance: Space, Ctrl+Y and the menu item "Glance at “name”" show the selection in Glance; Space and Ctrl+Y again close it, the menu
    item always shows. Files holds **one** Glance for all its windows (`GlanceLink`, ADR-0084; `docs/specs/preview.md` P16): started
    with `grassfield-preview --glance --follow -- <paths>`, it closes with the tab that opened it.
    - **One item selected**: the arrows of Glance go through what the window shows around it (its order, groups, results, items unfolded in
      place), at most 200 items (`FolderModel::glanceList`, sent again as they near an end), and the selection goes with them
      (`FolderModel::lookAt`), scrolled into view. The other way too: selecting another item in Files shows it.
    - **Several selected**: the arrows go through these, the selection stays, and the keyboard goes to the item shown. Over 200, the window
      says "Glance shows 200 of the N items selected."
    - Folders are included; an item of the Trash is looked at where it lies. An application has no content: Space shows its card (R-6.13.5,
      ADR-0083).
    - **An item that is not on this computer** (a server, a phone, the inside of an archive) has its card at once: its name, its kind, its size and its date,
      as Files lists them. If its content could show, Files gets a copy of it (`GlanceCopies`, `LocalCopy`; ADR-0084, amendment), the card says how far that
      is, and the content takes its place. Only the item shown is got, one at a time; going to another stops it. 64 MB at most: a larger one keeps its
      card, which says so. A folder says how many items it holds and shows the first five. What fails is said on the card. The copies are the
      person's alone (0700, 0400) and go with Glance, at most eight at a time; the one opened with the Viewer stays a day at most. Glance's button opens the
      item itself, as Return does in the window, never its copy.
    - The Glance window takes the focus. Blocked by `GRASSFIELD_FILES_NO_LAUNCH=1` like every launch. A missing binary, or a Glance that
      stops by itself, is said in the banner (R-6.13.3).
    Ask José… (ADR-0123 D-7), in the menu of one file and in File, opens José's panel with it, when she can read it (PDF, .docx, .odt, a text; `docs/specs/jose.md` section 7).
    Not in the Trash, not in a panel, not for a file that is not on this computer.
13. F13 Appearance: light/dark and Reduce Motion follow `grassfield.json` (read only, watched); app windows are
    opaque; tokens only (`files.*` group of `ui/tokens/tokens.json`). Error banners use the destructive colour.
14. F14 Global menu (T1, master-prompt 5.7, ADR-0008): each browser window exports its menus through DBusMenu
    (`qml/GlobalMenu.qml`, a `Qt.labs.platform` MenuBar) while `com.canonical.AppMenu.Registrar` is on the session
    bus: `apps/globalmenu.h` watches the name (QDBusServiceWatcher) for the life of the app, creates the MenuBar when it
    appears (an app started before the bridge), destroys it when it goes away and recreates it on an owner change (a
    bridge restart); without it the bar keeps the T0 menus and the in-window controls stay usable. File (New Window,
    New Folder, New Tab, Open, Open With for the selection, Close Tab/Window, Show Card, Rename, Duplicate, Make Link, Glance,
    Tags (the seven colours, checked when every selected item has one), Move to Trash or Put Back, Delete Immediately…
    and Empty Trash… in the Trash, Find), Edit (Undo, Redo, Cut, Copy, Paste, Select All), View (as
    Icons/List/Columns/Gallery, Use Groups, Group By, Sort By, Show/Hide Sidebar, Show/Hide Preview, Show Path Bar, Show
    Status Bar, Show Hidden Files, Show Previous/Next Tab, Reload), Go (Back, Forward, Enclosing Folder, Recents, the
    sidebar places without the tags, Go to Folder…). The app menu and Window are the shell's
    T0 menus. Items run the same BrowserTab actions as the window and show the window's shortcuts; a key registered
    by both a menu item and an in-window Shortcut runs once (the Shortcut also acts on `activatedAmbiguously`). An
    operation error shows in the window that was active last (a global menu action runs while the shell's menu holds
    the keyboard).
15. F15 Gallery view (`qml/GalleryView.qml`): a large preview of the current item above a horizontal strip of
    thumbnails, and the preview pane on the right ("Preview pane") shown or hidden with View > Show Preview
    (Ctrl+Shift+P, `view/galleryInfo`, on by default). The
    preview is a KIO thumbnail at `files.galleryPreviewSize` x `files.thumbnailOversample` px (at most the 1024 px
    xx-large cache size) from the same pipeline as the icon thumbnails: FolderModel runs two channels (icon size, role
    `thumbnail`; gallery size, role `largeThumbnail`), each with its LIFO request queue, 32-item PreviewJobs and an LRU
    cap (512 and 8). Each preview page asks for its thumbnail when created and drops the request when destroyed, so the
    neighbours kept around the current page are ready before the arrows reach them; until then the icon-size
    thumbnail, then the type icon, is shown (never enlarged past its pixels). The first item is selected once the
    folder is listed. Keyboard: Left/Right move along the strip, Home/End, PageUp/PageDown by the visible thumbnails
    (`Nav.stripMove`), Space opens Glance, Return renames, Ctrl+O and Ctrl+Down open, Ctrl+Up as everywhere. In the strip a click selects (Shift
    extends, Ctrl toggles), a double click opens, items drag out and folders accept drops; a right click opens the item
    menu, on the empty area the folder menu. The name under the preview is also the inline rename field (F2).
16. F16 Tags (`src/taglogic.*`, `src/tagstore.*`, `src/tagsearch.*`):
    - Storage: the extended attribute `user.xdg.tags` (freedesktop Common Extended Attributes, as Dolphin, Baloo and
      KFileMetaData write it), UTF-8, tags separated by commas, read and written with `lgetxattr`/`lsetxattr`/
      `lremovexattr` on local files and folders only; an empty value removes the attribute. Files edits the stored bytes,
      not a parsed list (`TagLogic::applyTag`): it adds one entry at the end or removes the entries of one name,
      and every other entry stays byte for byte and in order (spaces, duplicates, line breaks, invalid UTF-8). Decided
      (as macOS, which matches tag names without regard to case): a colour tag matches case-insensitively everywhere,
      so a foreign `red` is Red: the row shows it checked, one click removes it (every spelling of it, the entry the
      user removes); adding Red next to an existing `red` is a no-op; the menu, the toggle, dots, sidebar and tag search
      all use that one rule. Other tags match exactly. Nothing is written from a failed read: only ENODATA means "no
      tags"; any other error (permission, I/O, a vanished file) stops the change and shows the banner ("The tags of
      … couldn't be read/changed"), so other applications' tags are never replaced by a guess
      (`TagStore::readRawChecked`). The seven colour tags are stored under fixed English keys (Red, Orange, Yellow, Green,
      Blue, Purple, Gray: the attribute does not depend on the UI language), matched case-insensitively, shown under
      translated names (context `Tags`) in the colours of tokens `files.tagRed` … `files.tagGray`. Symbolic links are
      never followed (Linux keeps no user attributes on links; tagging a link must not tag its target).
    - Setting: the item menu ends with a colour row (PopupMenu swatch row): each colour shows whether all, some or no
      selected item has it; a click adds it to every item, or removes it when all have it. The same row is in Get Info
      (with every tag name of the item) and File > Tags in the global menu. Items that can't carry tags (not local, in
      the Trash, links, missing, FIFOs and other special files, read-only items (no write permission, read-only mount),
      on a filesystem without user extended attributes such as some network or FAT volumes) get the row disabled; the
      reason shows as the row's caption and, in Get Info, as a tooltip. Symbolic links stay untaggable on purpose: a link
      is never followed, so its target is never tagged by accident. A write that still fails (a race, a sticky folder)
      shows in the error banner with the system's reason. Get Info lists the item's tag names live, also after tagging
      from the window itself; on a read-only item the swatches still show its tags (checked, disabled) and the caption
      names the tags with the reason in brackets (the tooltip carries the reason). Files' own writes refresh every window at once.
    - Showing: coloured dots (at most `files.tagDotsMax`, overlapping) before the name in the icon view, after it in the
      list view, before the chevron in the column view and in its preview column, on the gallery strip thumbnails and
      in the preview pane (roles `tags`, `tagColors`; one attribute read per shown item, cached). The dots say their tags' names (R-8.4):
      in a tooltip, and in the item's description for a screen reader (`TagDots.names`).
    - Sidebar Tags section: the tags in use, colour tags first (a hollow ring for a tag without a colour). "In use"
      means seen on an item Files has shown, or set in Files; the list is kept across sessions (QSettings
      `tags/known`, at most 64). Remove from Sidebar (right click) hides the tag for good, as in the macOS Finder: the
      tag stays on the files and stays usable, but it is not listed again when a folder holding it is shown (QSettings
      `tags/hidden`, at most 256). Setting that tag again from Files (colour row, drop) lists it again, and so does the
      Tags section's context menu (a right click on a tag or on the "Tags" header): "Show Hidden Tag" is a submenu of the
      removed tags (shown by name); choosing one lists it at once. A drop on a tag tags
      the dropped local items. Tags are not places of the Go menu.
    - Tag search: a click on a sidebar tag opens the location `grassfield-tag:/<tag>?in=<folder>` (Files-internal,
      never handed to KIO): the items tagged so in the folder shown at the click (a local folder; from a remote place or
      the Trash, the home folder) and below. TagSearch walks the tree on a worker thread without an index: breadth
      first, on the folder's filesystem only, never through symbolic links, hidden entries only with Show Hidden Files,
      bounded to 50,000 entries, 2,000 matches and 32 levels, cancelled when the tab navigates elsewhere or closes.
      Matches arrive in batches, each carrying its search's generation: `SearchRunner` forwards only the current one, so a
      tag or folder switch or a reload never shows the old search's matches or its end (queued signals survive a
      `disconnect`); the status bar reads "Searching…" and tells when a bound stopped the search. The
      results follow KIO's change notifications (KDirNotify: renamed, moved, removed, changed) and Files' tag writes (an
      item that loses the tag leaves, one under the folder that gets it joins). The path bar shows the folder then the
      tag; history, tabs and Back work as for folders. In the results, rename, cut, copy, Move to Trash and tags work;
      nothing can be created (New Folder, Paste, Duplicate are off); Show in Enclosing Folder opens the item's folder
      with the item selected; a drop on the results or on the tag's path segment tags the dropped items.

**Components (UI audit of 2026-12-12, K1, K2, K5).** The sidebar's current place is the one sidebar row (`SidebarRow`): the accent while the window is key, the inactive selection while it is not, its symbol in the window's secondary ink and the selection's text colour on the accent (it was a neutral fill of Files' own). Every view follows the same rule: the list (`SidebarRow` over the stripes), the icon and gallery views and the column view's active column take the accent while the window is key, with the focus in the view or not; the path's folders in the other columns and every selection of a window in the background take the inactive selection (the unemphasized grey is gone). Go to Folder's path, Customize Folder's colour and symbol, the preview pane's tags and the inline rename are the shared `TextField` (one fill, `control.fieldHeight`, the focus ring outside); the rename keeps the name's size. The toolbar search is the shared `SearchField` in a toolbar, folded to a single-button group while it has neither the focus nor text; Escape clears the words, a second Escape goes back to the view. The scope bar's pills and buttons show the hover ink (Q-46); the buttons rest on the shared control fill.

## Acceptance criteria
| ID | Test | Level |
|---|---|---|
| F2 sort keys (the eight of Sort By, missing values last), sizes, dates, groups (dates newest first, kind, name, size, tags, application), drop modifiers, F10 path segments, F6 names, F5 hidden Network entry | `tests/unit/files/tst_filelogic.cpp` (gtest, 27 tests, run by `scripts/dev/test.sh`) | L0 |
| F3/F10 keyboard moves (also grouped), history, type-to-select, header sort, rubber band (also grouped: list spans, icon cells with sideways scroll), grouped icon layout, column prefix; F4/F15 view modes (Ctrl+1..4, saved value fallback, tag results as a list), strip moves, initial gallery row; a drag keeps its view (`Nav.shownView`) | `tests/unit/tst_filesnav.qml` (20 cases) | L0 |
| F15 gallery on a stand-in listing: first item shown, Left/Right/Home/End along the strip, Up/Down still, Space and Return reach the tab, large previews asked for on the way, preview pane preference, the pane's Tags field; Recents refuses a drag, a strip drag is bracketed by the tab's dragStarted/dragFinished | `tests/unit/tst_filesgallery.qml` (8 cases) | L0 |
| The selection says what it weighs (R-6.13.8): files added up, folders named as left out, nothing written when no size is known (folders alone, applications); a selected file that grows is measured again, once for many changed rows; the status bar | `tests/unit/files/tst_folderchooser.cpp` (`SelectionSize`), `tests/unit/tst_filesbrowser.qml` (`test_statusBarGivesTheSelectionsSize`) | L0 |
| The card of several items (F9, R-6.13.8): one window for twelve items; count, total with measured folders, an unreadable folder, first and last dates, shared and mixed permissions and tags, a change to every item and to nothing inside a folder, items of others and links refused, remote items | `tests/unit/files/tst_sharedlogic.cpp`, `tst_folderchooser.cpp` (`SharedInfo.*`), `tst_fileops.cpp` (`SeveralItemsAreReadAndChangedTogether`), `tests/unit/tst_filesinfoapp.qml`, `tst_filesbrowser.qml` (`test_severalItemsHaveOneCard`) | L0 |
| The icons' size (R-6.13.10): the cells, the wheel round the item under the pointer and a trackpad's parts of a notch, the current item kept in view with and without groups, the top of a folder, new thumbnails asked for; View Options: the keyboard, what the shown folder and view have, Use as Default, Follow the Default, a press outside, the tail on the view switcher, a short window | `tests/unit/tst_filesiconsize.qml` (6 cases), `tst_filesbrowser.qml` (`test_iconSizeKeys`, `test_viewOptions`, `test_viewOptionsPress`), `tst_filesnav.qml`, `tests/unit/files/tst_folderviews.cpp`, `tst_previewqueue.cpp` | L0 |
| Drag: the number of items on the drag's picture (none for one item, afresh at each press), the edge zones, scrolling under a resting pointer to the last row and back, another window's drag ignored, sideways, Reduce Motion by pages | `tests/unit/tst_filesdrag.qml` (11 cases) | L0 |
| Grouped icon view on a stand-in listing: a view made before its size makes the cells it shows, only the sections near the view are made (600 groups), Show All and reveal | `tests/unit/tst_filesgrouped.qml` (3 cases) | L0 |
| Unmount: never forced, the encrypted container locked after it without a question, what udisks2 answers | `tests/unit/files/tst_volumeactions.cpp` (gtest, 3 tests, a stand-in for udisks2 on a private bus) | L0 |
| A locked volume listed until it is unlocked; udiskie's answers (closed, refused, unlocked), the passphrase in no output | `tests/unit/files/tst_volumelogic.cpp`, `tst_volumeactions.cpp`, `tests/unit/tst_filessidebar.qml`, `tests/integration/unlock_volume.sh` (the installed udiskie, stand-ins for udisks2 and the helper) | L0 |
| `--open`: a document and a script without a window, a program, a launcher, an unknown type and a failure in one, nothing else started; Space on an application, a server's item | `tests/integration/open_item.sh` (the built Files, a stand-in application), `tests/unit/files/tst_applicationchooser.cpp`, `tests/unit/tst_filesbrowser.qml` | L0 |
| One process: the name, the addresses accepted, no call that opens, a Files that is silent or ends; a second start on one bus; the tab used for an item; a copy that outlives the last window | `tests/unit/files/tst_filesinstance.cpp`, `tests/integration/one_files_process.sh`, `tests/unit/tst_filestabs.qml`, `tests/unit/files/tst_fileops.cpp` | L0 |
| The windows at the next start: written, forgotten, held, back; a damaged file, no password; a tab that sleeps, a search; the real program | `tests/unit/tst_fileswindows.qml`, `tests/unit/files/tst_windowsstore.cpp`, `tests/unit/tst_filesbrowser.qml`, `tests/integration/one_files_process.sh` | L0 |
| F4 the list's columns: a folder's own ones, the edge, a dragged header, a fitted column, the keyboard, the menus; the stored list, damaged or not; the new roles | `tests/unit/tst_fileslistcolumns.qml`, `tst_filesnav.qml`, `tst_filesglobalmenu.qml`; `tests/unit/files/tst_folderviews.cpp`, `tst_fileslaunch.cpp` | L0 |
| F4 the number of items of a folder: hidden ones, a link, a file, a share never opened, never waited for, again when the folder changes, dropped with the listing; the Size text | `tests/unit/files/tst_foldercount.cpp`, `tst_fileslaunch.cpp` | L0 |
| F4 folders expanded in place: under their folder in every order and in groups, changes on disk, selection, filter, hidden items, a renamed folder, one that can't be read | `tests/unit/files/tst_expandinplace.cpp` | L0 |
| F4 folders expanded in place: the chevron, Right and Left, the step, the wait, the message | `tests/unit/tst_filesexpand.qml` | L0 |
| F4 thumbnails of the list and the columns: asked once per row, dropped with it, none for a document | `tests/unit/tst_filesreuse.qml` | L0 |
| Sidebar: Eject and Unmount target and menu; Recents takes no drop and does not spring; the Applications place opens its location; a paired phone's place, closed, opening and open | `tests/unit/tst_filessidebar.qml` | L0 |
| Quick actions: the lists of the pane, the item menu and the File menu (`tst_filesgallery.qml`, `tst_filesbrowser.qml`, `tst_filesglobalmenu.qml`); a rotation undone and redone, with a picture that is gone (`tst_fileops.cpp`). Copies and PDF: `tst_picturecopy.cpp` (what is read, names, upright, sizes, transparency, texts not carried, colour space, full disk, pages) and `tst_picturejob.cpp` (nothing replaced, a disk without unnamed files, a picture that can't be read, a read-only folder, a child that hangs or dies, Stop, Undo and Redo, the editor given the copy). Rotation: EXIF orientation table, kinds, minimal EXIF segment, little-endian tags, broken files, tags and mode kept, inode kept in place, PNG turned pixel by pixel; links, other kinds, animated PNGs and hard-linked files refused; the content decides (a JPEG named .png turns by its tag, a PNG named .bmp stays a PNG, a GIF, TIFF or WebP named .png is left byte for byte); a file over 128 MiB refused unread | `tests/unit/files/tst_imagerotate.cpp` (gtest, 13 tests) | L0 |
| Preview pane Dimensions: a FIFO and a link to /dev/zero named .png refused without being opened, a 4 GiB file read up to the budget, a header that never ends (a PBM comment running through 4 GiB) stopped by the budget, a link swapped in after the check never followed (for the file or a folder above it; at the end of the path only where openat2 answers ENOSYS or EPERM), network and FUSE mounts never looked at (links into them included), sizes by content and EXIF orientation, the reader never blocks its caller and calls nobody after its owner | `tests/unit/files/tst_imagesize.cpp` (gtest, 10 tests, sandbox under `GRASSFIELD_TEST_TMP`) | L0 |
| What a file says of itself: Exif in each container and both byte orders, a damaged picture read within its bounds, the answers of the two programs, their sandbox (its options, its walls tried from inside, ffprobe on real files), once for each state of the file, never a FIFO or a device, a program that hangs, floods or fails, the last shown first | `tests/unit/files/tst_filefacts.cpp`, `tests/unit/files/tst_factsreader.cpp` (gtest; two of them need a kernel with user namespaces) | L0 |
| Key window: Get Info (opened with Ctrl+I) and Customize Folder take the keys; Ctrl+W (Escape in Get Info) closes them alone and the browser window stays with its tab, with and without the global menu; none of the browser's Shortcuts or keyed global menu items is live meanwhile, all are again after; with Get Info or Customize Folder open and the browser the key window, Ctrl+T, Ctrl+W (every press) and Escape act on the browser only. A drag keeps its view on a real tab until its handlers have returned | `tests/unit/tst_filesbrowser.qml` (9 cases: the real windows offscreen over a stand-in FilesApp) | L0 |
| Recents: the xbel parse (local files, newest first, once), broken documents, location and file, the loader (existing regular files only), renames followed; only a regular list is read, bounded and whole (a link to /dev/zero, a FIFO, a folder, over 32 MiB refused), the loader ends on them | `tests/unit/files/tst_recents.cpp` (gtest, 8 tests, sandbox under `GRASSFIELD_TEST_TMP`) | L0 |
| Applications location (FP-26): the list of what the Apps grid lists, entry ids, Copy of the entries, refusals; icon decoding in a child (PNG and SVG by their bytes, hostile SVGs refused, a big icon written in pieces is read to EOF: without the fix `TheDecoderChildReadsAnIconWrittenInPiecesToTheEnd` and `ABigIconFileGoesThroughLoadIsolated` fail, 0 of 3) | `tests/unit/files/tst_applications.cpp`, `tst_appicons.cpp`, `tst_imageproviders.cpp` (gtest); `tests/unit/tst_filesinfoapp.qml` (Get Info), `tst_filesnav.qml` (history with the location, the icon source routing), `tst_filessidebar.qml`, `tst_filesbrowser.qml` (double-click and File > Open launch, at most ten), `tst_filesglobalmenu.qml` (no Open With, no Glance), `tst_filesgrouped.qml` (no drag out of it); the launch command (`execArguments`, `launchCommand`: xdg-terminal-exec for Terminal=true), a FIFO named .desktop and a folder link to a huge tree (folder limit 5000) in `tst_applications.cpp` | L0 |
| Per-folder views (F-3) with grouping and the new sort keys; hostile files and lock paths | `tests/unit/files/tst_folderviews.cpp` (gtest, 23 tests) | L0 |
| Global menu: bar items (Path Bar, Status Bar, Sidebar, Preview), Group By follows the tab | `tests/unit/tst_filesglobalmenu.qml` (6 cases) | L0 |
| F16 tag parse/serialize, colour keys, selection states, search locations; byte-for-byte edits (`applyTag`, the reviewer's foreign value), sidebar hiding, `user.xdg.tags` write/read/remove, raw round trip, foreign tags, long values, links, FIFOs, read-only files, the probe cache, folders on files under the test sandbox (`GRASSFIELD_TEST_TMP` in `.dev/`; skipped without user xattrs) | `tests/unit/files/tst_tags.cpp` (gtest) | L0 |
| F16 a superseded search's queued batches and done never arrive (switch, stop); done once | `tests/unit/files/tst_tagsearch.cpp` (gtest, 3 tests) | L0 |
| F16 tag dots and swatch marks reach 3:1 (fill or darker edge) on the window colour | `tests/visual/test_contrast_tokens.py` | L0 |
| F16 palette from tokens, swatch models, dots cap, swatch row states, pointer, keyboard, disabled reason; PopupMenu swatch rows | `tests/unit/tst_filestags.qml` (5 cases), `tst_popupmenu.qml`, `tst_menunav.qml` | L0 |
| F6 copy/paste, F2 rename, new folder + inline rename, undo/redo, duplicate, trash + Put Back, Ctrl+W quit, no app launch, no QML errors, owner Trash untouched | `tests/apps/files_sandbox.sh` (nested compositor, own private D-Bus bus, app through `scripts/dev/isolated.sh`, refuses the owner's bus; keyboard + pointer, 19 checks) | L1 |
| F15 | `tests/apps/files_tags_shots.sh [en\|fr]`: nested screenshots of the gallery view with a thumbnail preview, the strip and the info panel; Right moves the preview (`.dev/shots/files-tags-<lang>-2-gallery.png`, `-3-gallery-next.png`) | L1 |
| F16 | `tests/apps/files_tags_shots.sh [en\|fr]` (sandbox files only): dots in the icon view and the sidebar's Tags section (`-1-icons`), the gallery panel's tags, Get Info before and after tagging from the window (caption names the tag, `-5-info`, `-6-info-tagged`), a read-only file's disabled row with its reason (`-7-info-readonly`), the tag search (`-8-tag-search`); earlier evidence: item menu colour row, a tag set (sandbox file), dots in the icon, list, column and gallery views, Get Info tag row, sidebar Tags section and a tag search listing the tagged files of the sandbox tree | L1 |
| F14 registrar | `tests/apps/files_registrar.sh` (nested, private bus, stand-in registrar `tests/apps/files_registrar_stub.py`): no menu bar before a registrar; one appears with it; destroyed when the registrar is killed (SIGKILL, like a crash) and when it exits cleanly; back with the next owner; no QML error. Observed: the menu bar object (a `created`/`destroyed` log line of the Loader) and the app's own registrar log; the DBusMenu reaching the shell's bar needs the compositor plugin and the menu bridge (covered for Preview by `tests/integration/global_menus.sh`) | L1 |
| F4/F5/F8/F9/F10/F13 | nested screenshots: icon view with thumbnails, list sorted by date, columns, Get Info, item menu, two tabs with Trash, light icon/list, search, hidden files | L1 |
| F11 | nested: drag of a file onto a folder moved it (sandbox), Ctrl+Z moved it back | L1 |
| F14 | nested, private bus with the bridge: File, Edit, View, Go in the bar; File > New Folder and Edit > Undo clicked with the pointer created and removed the folder (sandbox); Open With lists the selection's applications; `tests/integration/global_menus.sh` covers the same T1 path with Preview | L1 |
| Search (ADR-0027): location round trips, criteria on facts, saved search JSON and file names, the walk, localsearch and plocate stand-ins (root and hidden filtering, no match vs error, Contents needs the index), the disk completing both (a file newer than the database, a folder the index skips, each path once), a program that hangs, the bound that stopped it, superseded runs, the saved searches store (0600, same name replaces), an empty smart folder asks for nothing | `tests/unit/files/tst_search.cpp` (gtest, sandbox under `GRASSFIELD_TEST_TMP`) | L0 |
| Contents rows in a folder without an index: the phrase as plain text, no link, nothing hidden, no large or binary file, never the user's ripgrep configuration (it can name a program); several rows; the home folder too, the nearest files first (ADR-0027, amendment 2); a folder reached through a link is searched (E1.1) | `tests/unit/files/tst_search.cpp` (`FileSearchContents.*`, `AFolderReachedThroughALinkIsSearched`; skipped without `rg`) | L0 |
| What a search lacks is said with the status bar hidden: in the empty view, above the results, never while it runs; the home folder is offered once (E1.1) | `tests/unit/tst_filesbrowser.qml` (`test_aSearchSaysWhatItLacks`, `test_searchScopesAreTwoPlaces`) | L0 |
| Glance on items of another place (E3.6): asked, got, shown, left, too large, unreadable, written again, a folder's first items, at most eight copies, none left after; the addresses never leave Files | `tests/unit/files/tst_glancecopies.cpp`, `tst_glancelink.cpp`, `tests/unit/preview/tst_previewapp.cpp`, `tests/unit/tst_previewglance.qml` | L0 |
| What Git says (E3.7): each line of its answer, folders, a repository found from any folder in it, linked working trees; a program that hangs or says too much; asked again after a commit; a repository received runs nothing and writes nothing (with bubblewrap) | `tests/unit/files/tst_gitwatch.cpp` |
| The rows of a project have their signs, follow Git, and lose them with the setting or out of the project | `tests/unit/files/tst_foldergit.cpp` |
| A sign has a name in every view, for a screen reader too; the name keeps its room; the status bar says the project (E3.7) | `tests/unit/tst_filesgit.qml`, `tests/unit/tst_filescolumns.qml`, `tests/unit/tst_filesbrowser.qml` |
| Phones among the places (E3.6): addresses, names, the child's list read back and bounded, a child that hangs or fails, the place kept while the phone changes its address, the sentence of a locked one, a server's question closed; the tab and its history take the address it answers with; Try Again and the keyboard | `tests/unit/files/tst_phones.cpp` (gtest), `tests/unit/tst_filesbrowser.qml` (`test_aPhoneAnswersUnderItsName`, `test_aFolderThatMayAnswerTheNextTime`), `tests/unit/tst_filessidebar.qml` | L0 |
| A space in a typed name (E1.5): "Photo 7" is typed whole, Glance stays shut; Space alone, or once the typing has rested, opens it | `tests/unit/tst_filesbrowser.qml` (`test_spaceInATypedName`) | L0 |
| Search as you type: nothing before typing rests, one history entry refined in place, emptied back to the folder | `tests/unit/tst_filesbrowser.qml` (`test_searchAsYouType`) | L0 |
| Go menu (FP-75..77): Go to Folder targets and matches, a file's path opening its folder with the file selected (real files under `GRASSFIELD_TEST_TMP`), Connect to Server addresses and refusals (no password kept, no file: or trash:), recent lists, place shortcuts | `tests/unit/files/tst_navlogic.cpp` (gtest, 5 tests) | L0 |
| Used By… (R-6.14.6): an open file, a working directory, a program, a mapped file, hard links, a deleted file, a neighbour's name, the unit's application; read and offered through FilesApp only for an item in use; the sheet, its Stop an App and its refusal; the banner's button. An eject refused by a real volume: not testable here (F5) | `tests/unit/files/tst_usedby.cpp` (gtest, 5 tests, real child processes); `tests/unit/files/tst_fileops.cpp` (UsedByIsReadAndOfferedOnlyForAnItemInUse); `tests/unit/files/tst_filelogic.cpp`; `tests/unit/tst_filesinfoapp.qml` (test_usedByTellsWhoHoldsTheItem); `tests/unit/tst_filesbrowser.qml` (test_usedByIsOfferedAfterAFailure) | L0 |
| Rename N Items (FP-57): Replace (text, regular expression, any part), Add, Format (index, counter, date, date taken), Change Case, checks before renaming, the order of the renames | `tests/unit/files/tst_renamelogic.cpp` (gtest) | L0 |
| Rename N Items: every name at every change, what is wrong and where, a name taken in the folder, the dates read off the GUI thread; its sheet with the keyboard | `tests/unit/files/tst_renamebatch.cpp` (gtest), `tests/unit/tst_filesrenamesheet.qml` | L0 |
| Compress and Expand (ADR-0029): Finder names, bsdtar argv (./names, no -P), the listing's size, a password-protected archive; real round trips with bsdtar (an @name, a folder, a link kept as a link), a hostile `../` member written nowhere outside, no temporary name left, a cancel | `tests/unit/files/tst_archive.cpp` (gtest, sandbox under `GRASSFIELD_TEST_TMP`; skipped without bsdtar) | L0 |
| Compress As… and passwords: each format made and expanded again, the password asked until it is the one, given up, one that can't be given, a damaged archive in words; the two sheets with the keyboard, the password in no other reply | `tests/unit/files/tst_archive.cpp` (gtest), `tests/unit/tst_filescompresssheet.qml`, `tests/unit/tst_fileskiosheets.qml` | L0 |
| Sharing & Permissions (ADR-0028 option 1): privileges of a mode, a change per class (folder Read is r-x, a file keeps x, special bits kept), the recursive operators, a sleeping setuid or setgid bit that no change wakes, the mode text | `tests/unit/files/tst_permissionlogic.cpp` (gtest) | L0 |
| Take Ownership… (ADR-0092): every refusal, the look inside, the two commands, the pinned item and the environment the program gets, a change between the sheet and the question, what is said afterwards; the sheet and the card | `tests/unit/files/tst_ownership.cpp`, `tests/unit/files/tst_ownershipchange.cpp` (gtest; those with mounts, and the one that gives files away and takes them back, run as root only: in a throwaway system, after any change to these rules), `tests/unit/tst_filesinfoapp.qml` | L0 |
| pkexec and chown themselves, eight probes with polkit 127 and 128 | `scripts/dev/pkexec-probes.sh`, by hand and as root, in a throwaway system only | manual |
| Decisions F-6 and F-18, FP-51: Cut and Move Item Here in the menus act, Empty Trash never in a dev session | `tests/unit/tst_filesbrowser.qml` (`test_cutAndMoveItemHere`) | L0 |
| Combined PR 3–5 in the headless session (sway, `scripts/dev/isolated.sh`, the test home only): a search of the home folder, the scope bar, a Kind row, Save into the sidebar, Go to Folder completion, Connect to Server, the item menu, Rename N Items, Compress, Get Info's privileges changed on a test file (644 → 604, then restored), the copy window during a 30 000-file copy | screenshots listed in the PR (not committed); visual NOT verified on the owner's compositor | L1 (headless) |
| lint | `scripts/dev/qmllint.sh` (covers `apps/**`) and `check-textformat.py` | L0 |
| F5 mount/eject, removable media | not testable without a removable device | L2 (owner) |

## Interfaces / contracts
- `grassfield.json` version 1 (read only): `appearance`, `accessibility.reduceMotion`; location like the shell
  (`GRASSFIELD_CONFIG_HOME` → `$XDG_CONFIG_HOME/grassfield` → `~/.config/grassfield`).
- `files-views.json` in the Grassfield state directory (`GRASSFIELD_STATE_HOME`, else `$XDG_STATE_HOME/grassfield`), 0600,
  written atomically: `{"version":1,"folders":[{"url":…,"mode":…,"sortKey":0-7,"descending":bool,"groupBy":0-8,"iconSize":16-512,
  "columns":[…]}, …]}` (`FileLogic::SortKey` and `FileLogic::GroupBy`; an out-of-range value reads as unset), the folders in the
  order they were last set (at most 2000; the first goes when full); a missing version reads as 1. It is read like
  `grassfield.json` by the shell's store: never opened unless the path leads to a regular file (a FIFO, a device, a
  directory is refused without blocking), at most 2 MiB + 1 bytes read and used only when the read returned the file's
  whole size; a change is noticed by device, inode, size, mode and modification time. A file it cannot use (not a
  regular file, over 2 MiB, unreadable, malformed, a newer version) is left exactly as it is; the views chosen meanwhile
  hold in the running Files and are written with the next choice once the file is usable again. Writes take
  `files-views.json.lock` without waiting: when another Files process holds it, the write stays pending and is tried
  again on a timer (50 ms doubling up to 5 s; a lock left by a dead process is taken over at once), and at exit Files
  waits at most 0.5 s for it (`folderviews.h`). A lock path that is not a regular file (a directory, a FIFO, a link) is
  not another Files writing: the write is refused at once without opening it, never retried by the timer, and the reason
  is logged once until a write succeeds; the choice stays pending for the next one.
- QSettings `~/.config/Grassfield/Files.conf`: `view/tabBar` (Show Tab Bar), `window/width` and `window/height` (the
  last browser window's normal size, 200-16384, ADR-0026 part 1), `view/mode` (the default view: icons|list|columns|gallery, anything else reads as icons),
  `view/sortKey` (0 name, 1 kind, 2 date modified, 3 size, 4 date created, 5 date last opened, 6 tags, 7 application),
  `view/sortDescending`, `view/defaults` (the default grouping, icon size and list columns once View Options set them: one JSON
  object with the fields of `files-views.json`), `view/foldersFirst`, `view/showHidden`, `view/galleryInfo` (default true), `view/preview` (the
  preview pane beside the icon and list views, default false), `view/columnPreview` (default true), `view/pathBar` and
  `view/statusBar` (default false), `view/sidebar` (default true), `windows/restore`, `windows/newWindow`, `search/inFolder`,
  `rename/warnExtension`, `trash/removeOld` and `trash/lastLook` ("Settings" below), `tags/known` (the sidebar's tags, stored names in display order, at most 64),
  `tags/hidden` (tags removed from the sidebar, at most 256), `sidebar/favorites` (the folders the user added to Favorites,
  URLs in display order, at most 64) and `sidebar/hidden` (the standard places the user removed from it, by URL; F-17),
  `go/recentFolders` (Go > Recent Folders and Go to Folder's
  list: local folders and servers, newest first, at most 10), `servers/recent` and `servers/favorites` (Connect to Server:
  at most 20 each, the URL without any password, decision F-9).
- Search location `grassfield-search:/?q=<text>&in=<local folder URL>&c=<attribute>:<op>:<unit>:<value>…` (ADR-0027;
  Files-internal like a tag search: `in` absent searches the home folder, each `c` is a filter row, all percent-encoded).
- `grassfield-files --search <search location>` (ADR-0027, amendment 2): the same search without a window, for the shell's Search.
  One JSON object a line on standard output: `{"path":…,"when":<ms>}` as the files are found, then `{"done":true,"lacks":[…]}`
  (`results`, `items`, `contents`, `texts`); exit 2 for anything that is not a search location. Test: `tst_search.cpp`
  (`SearchCommandLine.*`).
- Saved searches: one JSON file per search in `$XDG_DATA_HOME/grassfield/saved-searches/` (folder 0700, files 0600,
  written atomically; ADR-0020): `{"version":1,"name":…,"scope":"computer"|<folder URL>,"query":…,"filters":[{attribute,
  op, value, unit}],"sidebar":bool}`; at most 200 files of 64 KiB are read, a file that is not version 1 JSON is left as
  it is and not listed.
- Drags carry `text/uri-list` and the same list as `application/x-grassfield-uri-list` (`FilesApp::dragData`; the desktop too), which
  Files, the desktop and the Dock read first: for the first one Qt 6.12 asks the documents portal, waits 10 ms and then hands over the
  portal's key in place of the list (audit A4-48; to report to Qt). For another app's drag Files asks the portal itself, 1.5 s at most and
  without waiting for it (`apps/droppedfiles.h`, which Terminal and Settings use too); a drop that still names nothing says so in the banner.
- Drags are offered for copying only. Hyprland 0.57 settles on "move" as soon as a source offers it, whatever the target asks, and a target that only copies
  (most GTK apps) then refuses the file. Between two places of Files nothing changes: what a drop does there is decided by Files, not by the offered action.
  Another file manager copies what is dragged into it.
- External programs, never through a shell: `localsearch search -l N -- <term>` (never `-f`: names only since 3.12) and `plocate -i -b -l N -- <words>`
  (search backends, ADR-0027), `rg --no-config --no-pre --fixed-strings --files-with-matches … -- <folder or files>` (the Contents rows
  of a search: ADR-0027, amendments 1 and 2; ripgrep comes with kio-extras), `bsdtar` (Compress and Expand, ADR-0029), `xdg-terminal-exec` (Open Terminal Here and
  terminal applications, decision F-7), `/usr/bin/chmod -R -- <ops> <folder>` (Apply to enclosed items, ADR-0028 option 1),
  `/usr/bin/pkexec --disable-internal-agent /usr/bin/chown …` (Take Ownership…, ADR-0092: two fixed forms, the item as standard input).
- Extended attribute `user.xdg.tags` (F16): UTF-8 tag names separated by commas, no escaping (a comma inside a tag
  becomes a space when Files writes it); colour tags under the keys Red, Orange, Yellow, Green, Blue, Purple, Gray.
- Tag search location `grassfield-tag:/<tag>?in=<percent-encoded folder URL>` (Files-internal: history, tabs, the
  path bar and Go to Folder; never passed to KIO).
- Recents location `grassfield-recents:/` (Files-internal, like a tag search); it reads `$XDG_DATA_HOME/recently-used.xbel`
  (`~/.local/share` without it) and never writes it (decision F-5; KIO's open jobs add the files Files opens).
- Command line: `grassfield-files [--info | --select | --folders | --open] [--] [LOCATION…]` (`--info`: the cards; `--open`: each location opened as a
  double-click opens it, below; `--folders`: each location shown and none opened, ADR-0082; `--select`: each location selected in its
  folder, ADR-0082: one window per folder, `navlogic.h` `startWindows`; one that is not there, or hidden, is said by its name in the
  window's banner). Settings' diagnostic report uses `--select`.
- Desktop entry `org.grassfield.Files.desktop`: `Exec=grassfield-files %U`, `Icon=org.grassfield.Files` (own icon, branding/icons/apps, hicolor),
  `MimeType=inode/directory;`.
- Environment: `GRASSFIELD_FILES_QML` (dev QML dir, read in a dev session only), `GRASSFIELD_FILES_NO_LAUNCH=1` (scripted tests: opening
  reports an error instead of starting apps, logged), `QT_LOGGING_RULES="grassfield.files.debug=true"` (listing
  times, selection and expectation traces).
- Glance: `FilesApp.glance(list, owner)` runs `grassfield-preview --glance --follow -- <paths>` (`--away <item>` in their place when the first item is not
  on this computer: its name, kind and size, never its address); the program is
  `GRASSFIELD_PREVIEW_CMD` (dev, may carry arguments), else `grassfield-preview` next to the Files binary, else the PATH.

## Dependencies (verified 2026-10-17)
Qt 6.11.2 (Core, Gui, Widgets, Qml, Quick), KDE Frameworks 6.29 (KIOCore, KIOGui, KIOWidgets, CoreAddons, Service,
Solid), gtest (tests only). No new package. Build: `apps/files/build-direct.sh` (g++, parallel units, explicit
`/usr/include/KF6/*`, `KF_DISABLE_DEPRECATED_BEFORE_AND_AT=0x061D00`); `CMakeLists.txt` for when cmake/ECM are
installed (not built here).

## Degraded behavior
- A folder KIO cannot list (UI audit 2026-12-09, section 10.6): the view shows a written sentence for the kind of failure
  (`KioPromptLogic::folderError`: "This folder can’t be found.", "You don’t have permission to see what’s in this folder.", "The
  server isn’t responding."…, `tests/unit/files/tst_kioprompts.cpp`), never KIO's `errorString()`, which goes to the journal and
  behind the view's Show Details (`FolderModel.errorDetail`). A listing stopped on purpose says nothing. The list, icon, gallery
  and column views say their states with one component, `FolderState` (StateMessage, docs/specs/ui.md, States): "No results",
  that sentence, or "This folder is empty."; an empty folder and a search without a result show their Highlands scene (an open,
  empty folder; a cairn) where the view has room for it (owner decision Q-55). A slow listing and a column still listing say
  "Loading…" or "Searching…" with the same component, busy (UI audit of 2026-12-12, K8). The search scope bar's Save is a push
  `Button`, its + and − compact `ToolButton`s; a copy's Stop is the compact icon button with the close symbol (K3, K14).
- No thumbnailer for a type: the theme icon for the MIME type.
- No udisks2/Solid backend: only Computer under Locations.
- A volume in use is not unmounted or ejected, and never forced: the banner names it and says to close what uses it. An
  authorization the person closes is not an error.
- No KIO network worker: no Network entry.
- No job-tracker service (kuiserver): progress shows in the status bar (jobs run with `HideProgressInfo`).
- Compositor plugin absent (nested dev): no titlebar; the window still works (title in the toolbar).
- Icon theme missing a name: generic MIME icon, then `text-x-generic` / `folder`.
- No paired device that takes files, and LocalSend (`localsend`) or `systemd-run` not on PATH: no Share button in the toolbar and no Share… in the item menu (looked up when
  a window opens or becomes active and when a menu is built); a send that cannot start says so in the window's banner.

## Automated tests · Manual verification steps
- `scripts/dev/test.sh` (gtest + QML), `scripts/dev/qmllint.sh`, `tests/apps/files_sandbox.sh [output]` (needs
  `scripts/dev/nested-up.sh` and `apps/files/build-direct.sh`; all files under `.dev/files-sandbox`; the app runs
  through `scripts/dev/isolated.sh` with its XDG homes in `.dev/isolated/files-sandbox`, so the Trash is a sandbox
  Trash, on a private dbus-daemon started by the script with the same homes and the nested Wayland socket, so KIO's
  D-Bus-activated helpers (kiod6, kpasswdserver6, kioexecd6) never run with the owner's environment; the script
  refuses to run on the owner's session bus and stops the app's and the bus's process groups on exit).
- Tags on real files: only under `.dev/` (the gtests use `GRASSFIELD_TEST_TMP`; nested evidence tags sandbox files).
- Manual (L2, owner): plug a USB stick (mount on click, eject), open a text file and an image with the default app,
  drag files to and from another app, Empty Trash on a test item.

## Performance (gates affected) · Accessibility · i18n
- Nested, 2000 empty files: listing completes in 0.6–1.0 s (cold); RSS ≈164 MB idle, 171–181 MB with the folder
  listed and scrolled (baseline with a 2-item folder ≈166 MB); wheel scrolling through the icon and list views:
  103/102 frames, render median 15 ms, max 16–17 ms (≥ 99 % under 16.7 ms), polish ≤ 1 ms
  (`QSG_RENDER_TIMING`). Not measured on the reference hardware (L2).
- Thumbnails are requested by created delegates and cancelled when the delegate is destroyed (a request not yet
  started is dropped); the newest request is served first (LIFO, `previewqueue.h`), jobs hold at most 32 items,
  and at most 512 thumbnails are kept, fewer when the icons are large (F4) (oldest evicted, re-requested when shown again). Measured with 2000 PDFs:
  the visible page after End is thumbnailed in ~0.3 s; paging through the whole folder generated ~140 thumbnails.
- The lister uses delayed MIME types: the Kind sort uses the extension/name guess (memoized) until an item's type is
  known, and rows a view displays refine their type from content once (never the whole folder on the GUI thread).
  Kind sort of 2000 extension-less files: 529 ms (was ~3100 ms).
- Tags cost one `lgetxattr` per shown item (cached per URL; 8-17 us each measured, so a screenful costs about 1 ms);
  filtering never reads them, and sorting or grouping reads them only by Tags (one read per item, the same cache; not
  measured on a large folder). The menus ask the tag state of the whole selection on every selection change:
  measured with 1000 selected files, 41 ms (untagged) and 66 ms (tagged) per change before; now one probe pass
  (lstat, access, one lgetxattr per file, 19-28 ms) the first time and 2-3 ms from the 3 s cache (`TagStore::Cache`,
  dropped for the files Files writes; another application's change shows on the next lookup (one `lstat`, the ctime moves; two changes inside one kernel clock tick may be missed until the 3 s expire); a write always reads afresh). The tag search runs
  off the GUI thread (one `readdir` per folder, one `lgetxattr` per entry, one `lstat` per subfolder) and hands
  matches over in batches (64 items or 100 ms). Gallery previews: at most 8 gallery-size thumbnails are kept (up to
  4 MB each at 1024 px). Not measured on the reference hardware (L2).
- Per-folder view settings (`files-views.json`, F-3): opening a folder costs one `stat` of the store when nothing changed;
  the load is linear (68,000 short entries in a 2 MiB file: about 0.2 s, `FolderViews.ManyShortEntriesLoadInLinearTime`;
  it was 41 s). A view or sort choice writes the whole store on the UI thread (serialised, synced, renamed) and reads
  it again first only when another process changed it; the bound is the 2 MiB limit: about 50 ms per choice at the
  limit (`FolderViews.OldFoldersMakeRoomUnderTheSizeLimit`, 50 choices in 2.6 s on the dev machine, was 7.9 s), a few ms
  for a store of a few hundred folders. A store reaches the limit only with about 2000 folders of 1 KB paths.
- Names with line breaks show on one line with `⏎` in place of each break (display only).
- Accessibility: `Accessible.role/name` on every control, list item, header, banner and dialog; full keyboard
  operation; untrusted text (file names, KIO messages) is `Text.PlainText`.
- i18n: every visible string is `qsTr()` / `tr()`; plurals use singular/plural pairs (no catalogs with numerus forms).

## Names, Unicode and case (GF-105)
- Grassfield Files follows the file system: Linux is case-sensitive, so `Report.txt` and `report.txt` are two items and renaming `a` to `A` is a real rename (macOS's default volume is case-insensitive; the Sort and the folder filter ignore case, collisions do not).
- Names that differ only by Unicode normalization (NFC "e acute" and NFD "e" + combining accent) are the same name to a person, like on macOS: the folder filter folds case and accents in both forms (`FileLogic::nameMatchesFilter`), and rename, new folder, duplicate, copy, move and drop refuse to create a second entry that is an NFC/NFD twin of an existing one (`FileLogic::sameName`, `equivalentName`; an exact match is left to the conflict handling of the file operation). The file system keeps both forms apart; Files never renames an existing file to normalise it.
- Every file name shown (views, titles, Info, menus, messages, Preview, desktop icons, Dock stacks) goes through `DisplayName.text` (QML) or `FileLogic::displayName` (C++): line breaks become the return symbol and the bidi override, embedding and isolate controls (U+202A-U+202E, U+2066-U+2069) are written out as `<U+202E>`, as Finder shows them; the marks LRM and RLM stay. `tests/shell/display_names.sh` fails when a view shows a raw name (`raw-name-ok` marks one that is never shown).

## Responsiveness and shared state (audit round 2, 2026-11)
- File system kind (FsKind, `src/fskind.h`): a `file:` URL is not a local disk. The kind of each shown folder's file system is
  found once per folder off the GUI thread (statfs and realpath on a worker, at most 8 at once, an answer kept 15 s). Only a
  local disk file system (ext4, btrfs, xfs, tmpfs, vfat, exfat, ntfs3, zfs…) is read from the GUI thread: a row's content
  type when its name leaves it open, its tags and its folder look (lgetxattr), the inotify watch of the shown folder, the
  link-into-a-staging-folder check. On NFS, SMB, sshfs and other FUSE mounts, pseudo file systems, and until the probe
  answered, rows show what the listing (KIO, out of process) knows: the type from the name, no tags, no folder look. A
  hung mount freezes neither Files nor the portal's panels.
- Compress and Expand: a cancel or a failure kills bsdtar without waiting and removes the staging item on a worker once the
  child has ended; Expand's listing is counted as it comes (any number of members, no time limit: Stop ends it).
- Worker threads (`src/workers.h`; stability audit of 2026-12-30, ST-F05): at most 32 tasks start at once, the others wait
  their turn in the order they came; a task that has run for 10 s (a long walk, a read stuck on a mount) no more counts, so
  it takes no place from the short ones, up to 256 threads in all. At quit the tasks that waited start, whatever the cap.
- Reads with a deadline (ST-F02): what one operation asks of the disk before it starts is read on a worker, not on the GUI
  thread, whatever the file system (a local path may be a share that stopped answering, or a disk that is failing): the
  destination's listing of a copy, move, paste or drop of any size, the name check of Rename, the listings of Duplicate
  and Put Back, the permissions of the card, whether a folder can be written (the rename field), a volume that left. The
  operation starts at once when the folder answered within 250 ms, as it always did; otherwise when it answers, and after
  5 s Files says "This folder is not answering." and starts nothing. What must answer at once (the card's permissions, the
  rename field) shows nothing, or that sentence, after 250 ms. A folder that has not answered is not asked again until the
  read that waits for it returns (one thread a folder, 16 at the most), so it costs the wait once.
  The same holds for what names a new item (New Folder, New File, pasted content, New Folder with Selection, Make Link:
  the names of the folder), for Put Back (the folder made again, and whether each place is free) and for the volume
  named in a job's progress and in its error. The check every operation passes first (an item that an archive is still
  being written in, looked for through links) is read on the GUI thread only when every item is in a folder known to be
  on a local disk, and otherwise on a worker waited for 250 ms: an operation on a folder that does not answer is refused
  there, with the sentence, before anything else of that folder is read. What reads the item itself on the GUI thread
  (the launch rules of Open, Open With, Run in Terminal and Always Open With, a tag, a comment, Send with LocalSend, a
  terminal in a folder, an archive to expand, the folder of a search) first asks the same way whether it answers. What a
  sheet shows while it is open (the name of a picture's copy or of an archive, a link's target) is the answer as if no
  name were taken, or nothing. An item on which a file system that is no local disk is mounted (a share in `/mnt`)
  counts by its own file system, not by its folder's: it is asked on a worker, and it is the one said not to answer.
  A write stays on the GUI thread (the rename in place, a link, a new folder, the permissions): it comes right after a
  read of the same folder that answered within its deadline, and a write left to end after "This folder is not
  answering." would change the disk with nothing to undo it by.
- Reads at selection (ST-F03): what the menus ask of the selected items (the pictures that can be rotated or converted,
  whether folders can be customized, the type and the Terminal entry of Open With) is read on the GUI thread only when
  every item is in a folder known to be on a local disk; otherwise on a worker waited for 250 ms, and an item whose folder
  is known not to be a local disk has its type from its name, unread. Without an answer the menu offers no quick action.
  The tags and the comment of the selection, whether an item may be read or written, and the type its content tells follow the same
  rule. A share too slow to say in time whether it may be written is believed to allow what the item's own permissions do.
  A worker reads the first bytes of a file before it asks for its type (`apps/filetype.h`, the Viewer's too): QMimeDatabase has
  one lock for the whole process and used to hold it while it opened the file, so a worker stopped by a dead share stopped the
  windows at their next question about any type. No code of these apps calls `mimeTypeForFile` with MatchDefault.
- A folder that is not known to be on a local disk is asked whether it answers before it is opened, opened again or expanded: KIO
  resolves its path and puts a watch on it on the GUI thread. One that answers within 250 ms opens as any other; otherwise the view
  shows no row of the folder before, and after 5 s "This folder is not answering." with Try Again. The update every 10 s asks the
  same way, so a share that is away keeps its rows and one waiting thread, and is updated once it is back.
- Files tells KDirWatch to listen on network mounts as it does on a disk (`KDIRWATCH_NFSMETHOD`, for its own process only): by
  itself KDirWatch looks at each watched folder of such a mount every five seconds, on the GUI thread, and a share that stopped
  answering held every window with nobody touching it. A value the person set is kept.
- A folder that holds the mount point of a share that does not answer (the home folder, for one in `~/Server`) stays on
  "Loading…": KIO's worker looks at each item in turn. The window can go elsewhere meanwhile.
- Thumbnails (ST-F04): a batch that gives no sign of life for 30 s (no thumbnail made or refused) is given up and the next
  one starts; its items stay without a thumbnail.
- A drop from another app (ST-F12): the files it names are asked of the documents portal without waiting on the GUI thread;
  the drop goes on when the portal has answered, or says so after 1.5 s. The same for a drop on a sidebar entry (into the
  place, on a tag, at a gap of Favorites) and into an Open or Save panel, which shows the item once the portal has named
  it: none waits for the answer.
- Copy, move, drop, Duplicate, Rename N Items and Put Back list a destination folder once (names indexed by composed form)
  and look up each item's volume once per folder; a copy, move or drop of 64 items or more does it on a worker first.
  Rename N Items treats a case-only change on a file system that ignores case (FAT, exFAT) as a rename in place, through
  a hidden name, only when the new name resolves to the item itself and no other entry is spelt that way.
- Apply to enclosed items is applied by Files itself on a worker, by descriptor, deepest items first and each folder's own
  mode last: an owner who keeps Write only (or nothing) still changes everything inside.
- The sidebar's favourites and hidden places, and the known and hidden tags, are shared by every Files process and the
  portal's panels: each change reads the settings file again first, and every process follows the file's changes.
- Paste, Move Item Here and New Folder put items in the folder the title shows (the Finder's rule): in the column view
  the last column, whichever column has the keyboard; a column's own context menu targets that column.
- The inline rename field commits on Return, Tab or a click elsewhere in the window only; the window losing its
  activation keeps it open; a field taken out of the view (its row scrolled away) cancels.
- The sidebar's model applies each change as the rows that came, went, moved or changed (no reset); the Trash's full or
  empty state comes from the `files` folders of the trashes (the home trash and `<mount point>/.Trash-<uid>` or
  `.Trash/<uid>` of every mounted local disk file system, read from `/proc/self/mountinfo`, never a network or FUSE one),
  never from a listing of the Trash nor from KIO's record (`trashrc` [Status] Empty, which only KIO writes: a trash emptied
  by gio stayed "full" there; audit 2026-11-30, 3.4). Those folders are watched (the data folder too until the home trash
  is made, so the first item another program trashes is seen at once).
- The Trash follows every change, whoever makes it (audit 2026-11-30, bug 3): one address, `trash:/` (`trash:///`, as gio
  and the Dock wrote it, is listed as `trash:/`: `NavLogic::canonicalUrl` in `main.cpp`, `FolderModel::setUrl`, Go to
  Folder and the tab's navigation; KIO keyed the two apart and announces its changes under `trash:/`); a change of a
  trash folder updates every listing of `trash:/` in the process and marks KIO's cached one (kept 3 minutes after the last
  window left it) out of date (`PlacesModel::trashChanged`, a lister of its own); any location that is not a local folder
  is listed afresh when opened (`KDirLister::Reload`: nothing watches KIO's copy of it); a folder shown inside the Trash
  asks whether it is still there after a change (`KIO::stat`) and goes to the Trash once it is gone (KIO reports the failed
  update as a cancellation only). Files starts kded6 (package `kded`) through D-Bus activation, whose `trashdirnotify`
  module tells every KDE application's listings too. In a real session the desktop's Move to Trash runs
  `grassfield-files --trash -- PATH...` (KIO's trash, no window; exit status 0, 1 on failure, 2 for a usage error;
  ADR-0022), its undo `grassfield-files --put-back -- PATH...` (the last item trashed from each path goes back there, all of them
  or none, never over an item that took the name since: `FileLogic::lastTrashedFrom`; the same exit statuses) and the Dock empties with `ktrash6 --empty`.
- Mounts: a mount or unmount anywhere (udisks2's mount points, and the mount table itself: `poll()` on
  `/proc/self/mountinfo`) asks the sidebar's folders about again (a favorite on a stick stops being dimmed once it is
  mounted), reads the trashes again and lists again a shown local folder that is the mount point, lies under it or holds
  it right inside (inotify does not see a mount). A click on a volume udiskie mounted meanwhile opens it. A folder nothing
  notifies Files about (a server, a local path on a network or FUSE mount) is updated every 10 s while it is shown and
  Files is the active application, and once when Files becomes active again; only one that was read, never after a failure or a question
  that was closed (it brought the password question back every ten seconds): the view says why, with Try Again.
- View and sort clicks are written to `files-views.json` 300 ms later, once per burst. A sort by any key but Name reads
  each item's facts once per key. Threads Files starts are joined at quit, bounded (3 s), after their walks were told to stop.

## Known limitations (honest, user-visible gaps vs macOS)
- Thumbnails come from KIO's thumbnail worker and its plugins (kio-extras: pictures, audio covers, text, OpenDocument), a
  dependency of `grassfield-desktop` since 2026-12-12 (it was optional, and a machine without it showed no thumbnail at all:
  owner report). For videos and PDFs the worker runs the programs of `/usr/share/thumbnailers`: `ffmpegthumbnailer`, a
  dependency, and `papers`, optional (Q-71: without it a PDF keeps its type's icon; Preview shows it all the same).
  `kimageformats`, a dependency too, reads HEIF (with `libheif`), AVIF, JPEG XL and RAW. A type without a plugin keeps its MIME icon. The Network place (kio-extras smb/sftp workers) lists SMB shares and what answers on
  the network; phones have their own places (Phones).
- "Use as Wallpaper" is in the menu of one picture of this computer (audit 2, A13-15; `FilesApp::isPicture`): the running shell takes it
  (`wallpaper use`, `docs/specs/security.md`) as if it had been chosen in Settings; it is not offered for a selection of several.
- Sharing is the paired devices of Connect (ADR-0103) and LocalSend (Share > Send with LocalSend…, ADR-0045 OC-13): no Mail or
  Messages. LocalSend opens its own window to pick the device; the receiving device must be running LocalSend
  (and reachable on the local network: Omarchy's firewall opens LocalSend's port 53317 on this machine). Only local files
  and folders can be sent (not the Trash, Applications, a server's items or a search of a server). Not in the File menu
  (macOS has Share… there too). The send was not run in the cloud session that built it (no LocalSend there).
- Search (ADR-0027, amendment 1) finds names through localsearch and plocate, asked together, and always completes them with
  a bounded walk of the scope (200 000 items, 2000 results, 32 levels), so a file of this minute, an accent, words in another order are
  found; contents where localsearch indexed them and in the text files of the scope, the home folder included (`rg`, the nearest files
  first, 16 MiB a file, 10 s), never in the PDF or office documents no index has read: the view says so and offers Turn On Document Search… (`DocumentIndex`: the Store's helper
  installs the package after its password question, the indexer starts, the same search runs again). A bound that stopped it is said
  (F-14). Results do not update live
  (a file created while they are shown appears at the next search). The Open and Save panels still filter their folder
  (F-14). Recents lists what `recently-used.xbel` holds (files
  opened by applications that write it), not every file opened; a recent file renamed while no Recents view is open
  leaves it (the list keeps the old path). Group By has no Date Added: Linux keeps no such date. The Dock's
  folders show the nearest one, the inode change time (docs/specs/dock.md, Known limitations); Files does not offer it yet (audit
  of 2026-12-25, E2.1). The grouped layouts
  have no reference capture (visual NOT verified).
- Tags: colour tags from the menus and named tags from Tags… (tags of other applications are shown in Get Info and the
  gallery panel, kept, searchable from the sidebar and droppable onto). The sidebar lists the tags seen in use, not an index of the disk: a tag no longer used stays until
  Remove from Sidebar. The tag search walks one folder tree with bounds (no global search, no live query: an item
  tagged by another application while the results are open appears after Reload). A tag written by another
  application shows once the folder is listed again (KIO's refresh does not always report attribute changes).
  Symbolic links, items in the Trash, remote items and filesystems without user extended attributes cannot be tagged
  (the row says why). Copies keep their tags (KIO copies extended attributes); a copy made by another tool may not.
- Quick actions: rotation covers JPEG, PNG and BMP only. A copy of an animated picture holds its first image; a photo's
  date is not kept in its copy. The gallery's preview changes in place without the macOS slide.
- Glance and Files speak on the process's own pipes: a launcher that gives a program another input leaves Glance with the folder's own
  list, and the selection does not follow (ADR-0084). Through `uwsm-app` in a real session: not verified.
- KIO's questions are Grassfield sheets since ADR-0035 step 4a (docs/specs/system-dialogs.md section 9): file-exists
  conflicts, skips, certificates, a worker's messages; a document with no application opens the Choose Application panel
  (ADR-0035 D-5, `FilesApp::chooseApplication`); Undo keeps a copy changed since it was made and says so. Paste takes items first;
  a picture or a text copied in an app becomes a new file of the folder ("Pasted picture.png", "Pasted text.txt", the desktop's
  names), the person's alone, its name ready to be typed over, taken back by Undo; the item reads Paste Picture or Paste Text.
- Terminal applications (for example `nvim.desktop`) open behind `xdg-terminal-exec`, in the session's terminal (decision F-7,
  FP-80); without it the banner says that the terminal couldn’t be started.
- Open With lists the registered applications, then Other… (the Choose Application panel, Recommended or All Applications);
  Get Info's Open with (its section header, SectionHeader, as Sharing & Permissions') ends with Other… for every document, and Change All… then makes the chosen application the default
  even when its desktop file does not list the type (gio, xdg-mime and KService honour a `[Default Applications]` entry
  either way). Change All… confirms in a sheet that never exceeds the Get Info window (it narrows, its text wraps).
- Mount, eject and removable media are implemented with Solid but not exercised (only ignored internal volumes here).
- Empty Trash and Delete Immediately are implemented with confirmations but were never run by tests (the real Trash is
  never emptied); Put Back cannot be undone (KIO keeps no undo record for restores).
- The global menu has no Help menu (there is no help content) and no Window menu of its own: tab switching is under
  View, the window actions are the shell's T0 Window menu. Info windows export no menu (the bar shows T0 there).
- Window position: a Wayland client cannot place its window, so a new window (New Window, a dragged-out tab) opens
  where the compositor puts it, centred, or one step down and to the right of the previous one (ADR-0026, the cascade); the size is remembered (never a zoomed, full-screen or tiled
  window's: `WindowFrame` asks Hyprland and the compositor plugin, since Hyprland tells every window that it is maximized), the position of the
  last close is not (ADR-0026 part 2, not built).
- View Options have no text size, grid spacing, label position nor "calculate all sizes"; a pinch on a trackpad does not change
  the icons' size (Ctrl and two fingers does). Not verified on a real trackpad.
- A tab dragged out and dropped while the pointer is outside every Files window becomes a window, also when the drag was
  cancelled there with Esc (the platform reports a cancel and a drop nobody took the same way).
- Reopen Closed Tab remembers the tabs closed in this session only (not across launches), at most 10.
- Spring-loaded folders: Space does not open the folder at once (Qt's platform drag takes the keys). Drop modifiers
  follow the Finder with Cmd as Ctrl; Cmd+Option makes a symbolic link, which, unlike an alias, does not follow a moved
  original.
- The path bar shows home-relative paths inside home, otherwise from `/` ("Computer"); long paths are clipped on the left.
- The sidebar's Trash shows `trash-full` when the trash holds items (Grassfield's symbol, whatever the icon theme).
- Accessibility tree not verified with a screen reader (no AT-SPI bus in the nested session).
- Combined PR 3–5: an alias is a symbolic link (it breaks when the original moves; Make Alias is undoable, one step per command: see the undo note below);
  the permissions of someone else's item are not changed: it is taken first (ADR-0092), one item at a time; Open with has no per-document
  choice (Linux associates applications with types: the pop-up stages Change All…); Connect to Server asks for the password on
  Grassfield's sheet (`bridges/prompter`, KioServer); a 7z under a password is neither made nor expanded (ADR-0029); the copy window shows no amounts for a
  paste (KIO::PasteJob forwards none); Empty Trash is never run by an automated test (KIO's empty-trash job empties every
  volume's trash).

## Finder grid (step 0, 2026-10-26; a measure since ADR-0068)

This grid is a measure, not a goal. It was drawn up on 2026-10-26, when the goal was parity with the Finder; ADR-0068 abolished
that goal and the cahier des charges § 6.13 replaced it (owner decision Q-66). It lists every Finder function, what Files does
today, the reference capture of the time, the Linux backend (KIO first) and what cannot be done. A row that is still open is
taken up by the plan of the audit of 2026-12-25 (its § 8.6 says by which line), for the habit it serves and in Grassfield's own
form, never for its likeness to the capture. Rows keep the words of their time; a change that settles a row updates it.

**State**: **done** (behaves like the Finder), **partial** (exists, differs), **missing**, **n/a** (no meaning on this system).
**PR**: 1 windows and tabs, 2 views and selection, 3 search, 4 Linux power, 5 finish and debts, "later" (not in the five
PRs, kept here so the list is complete), "never" (impossible or excluded, with the reason).

**References** (512 Pixels "Aqua Screenshot Library", macOS 27 Golden Gate release, 2 px per pt, listed in
the private notes of 25 October; downloaded into the git-ignored
`design/reference/macos27/`, never committed; only numbers measured on them enter the repository). Short names below are
the file names without the `27-Golden-Gate-` prefix: Finder-Home, Finder-Menu, Go-Menu, Finder-Gallery, Finder-Search,
Finder-Get-Info, Finder-Network (column view), Finder-Go-To-Folder, Finder-Connect-to-Server, Finder-Replace (conflict),
Finder-Copy (progress), Finder-Customize, Finder-Empty-Trash, Finder-Eject-Warning, Finder-Quick-Look,
Finder-Quick-Look-Markup, Applications, Applications-Utilities. "none": the library has no capture of it; the behaviour
comes from the macOS 26/27 Finder, the geometry from the macOS 26 guides in `design/reference/macos/` when the owner's
copy is present, otherwise the row says "visual NOT verified" in its PR.

**Command key.** As today (BrowserWindow.qml, `config/hypr/grassfield/forwarding.lua`): ⌘ is Ctrl, ⌥ is Alt, ⇧ is Shift,
⌃ is Super. A chord the compositor binds (`bindings.lua`) is reached through the forwarded form (⌘1…⌘4 and ⌘↑/⌘↓ are
sent by Super). Menus show the device's style (`keyboard.shortcutStyle`: symbols on a Mac keyboard, key names on a PC).
Every new chord is checked against `bindings.lua` and `forwarding.lua` in its PR.

### Windows and tabs
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-1 | New Finder Window ⌘N | done (PR 1: opens at the home folder, at the kept size) | Finder-Home | — | a new window opens one step down and to the right of the previous one: placement is the compositor's (ADR-0026) | 1 |
| FP-2 | New Tab ⌘T; the tab bar appears with the second tab | done (PR 1: at the new-window location, last) | none | — | — | 1 |
| FP-3 | View > Show/Hide Tab Bar ⇧⌘T (bar shown with one tab) | done (PR 1) | none | — | — | 1 |
| FP-4 | Tab bar look (equal-width tabs, close × on hover, + at the end, selected tab) | done (PR 1, measured on the AppKit tab bar of a macOS 26 capture; hover not measured) | none (visual NOT verified until a capture is supplied) | — | — | 1 |
| FP-5 | Close Tab ⌘W, Close Window ⇧⌘W, Close All ⌥⌘W | done (PR 1) | Finder-Menu (File) | — | — | 1 |
| FP-6 | Show Previous/Next Tab ⇧⌘[ ⇧⌘], ⌃⇥ ⌃⇧⇥ | done | none | — | — | 1 |
| FP-7 | Window > Move Tab to New Window | done (PR 1, in View: F-10) | none | — | — | 1 |
| FP-8 | Window > Merge All Windows | done (PR 1, in View: F-10) | none | — | — | 1 |
| FP-9 | Drag a tab out of the window → new window; drag tabs to reorder; drop a tab on another window's tab bar | done (PR 1) | none | Qt drag with an app-internal MIME type | the new window's position is the compositor's (ADR-0026) | 1 |
| FP-10 | Drop files on a tab: copy or move into its folder; hovering a tab during a drag switches to it (spring-loaded) | done (PR 1) | none | KIO copy/move (`FilesApp.drop`) | — | 1 |
| FP-11 | Reopen the last closed tab | done (PR 1, this session's tabs) | none (no Finder item; Safari's ⇧⌘T) | in-app stack | ⇧⌘T is Finder's Show Tab Bar, so File > Reopen Closed Tab takes ⌥⇧⌘T (decision F-2) | 1 |
| FP-12 | ⌘-double-click a folder opens it in a new tab; Open in New Tab in the menu | done (PR 1); Open in New Window beside it (E2.10) | none | — | — | 1 |
| FP-13 | The window remembers its size and position; new windows cascade | partial (PR 1: the size; the cascade since 2026-12-25, ADR-0026 amendment, `tests/shell/placement_windows.sh`; the position of the last close is not kept) | none | size: Files (QSettings); position and cascade: compositor `placement.lua` (ADR-0026) | a Wayland client cannot place its own window | 1 (size), compositor lane (position) |
| FP-14 | Each folder remembers its view settings (view, sort, grouping, icon size; View Options "Always open in…", "Use as Defaults") | done: view, sort, grouping, icon size and columns per folder, View Options and Use as Default (E2.2); "Always open in" is the view chosen in the folder | none | per-user store keyed by URL (decision F-3) | macOS keeps them in `.DS_Store` inside the folder; Files writes nothing into folders | 1 (view, sort), 2 (grouping), E2.2 (icon size, View Options) |
| FP-15 | Window menu: Minimize ⌘M, Zoom, Fill, Center, Move & Resize, Full Screen, Cycle Through Windows ⌘\`, Bring All to Front, window list | partial: the shell's T0 Window menu (menubar.md); the tab items in View (PR 1) | Finder-Menu | compositor | the window list and tab items of Finder's Window menu need the app's own Window menu: Move Tab to New Window and Merge All Windows go into the exported View menu until then (decision F-10) | 1 |
| FP-16 | Windows and tabs restored at the next launch | done (E2.4, ADR-0086: started without a place; the size, the tabs, the view) | none | `files-windows.json` in the state directory | the position is the compositor's; a start for a place shows that place only | E2.4 |

### Toolbar, sidebar and chrome
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-17 | Back/forward capsule, title, ••• Action menu, search circle | done (lot 5, F1 match) | Finder-Home | — | — | — |
| FP-18 | View switcher group (4 views; a single view popup ⌃ when the window is narrow) | done (PR 2: measured, 161 x 36; the pop-up while searching or where the title has no room) | Finder-Home, Finder-Search | — | — | 2 |
| FP-19 | Group By toolbar button (grid ⌃) | done (PR 2) | Finder-Home | FolderModel sections | — | 2 |
| FP-20 | Share button | done (ADR-0045 OC-13, ADR-0103 lot C2): a bare glyph before Tags while a paired device can take files or LocalSend is installed; its menu, which the item menu's Share… after Copy opens where that menu was (macOS 13 and later), starts with "Send to “Pixel”" for each paired device in reach, then "Send with LocalSend…" | Finder-Home | LocalSend (Omarchy's `omarchy-menu-share` invocation) | no Mail, Messages or other services; no Share… in the File menu | — |
| FP-20b | A phone's files in the sidebar | done (ADR-0103 lot C6, CN-18): under Locations, one place for each paired phone in reach whose files may be opened here, dim until it is. A click opens it (a turning arc in the row's end, up to 15 s), then the window goes there; a card is a place of its own, "SD card (Pixel)"; Eject closes them all. Title and path name the phone, never the folder of the session. `grassfield-files --phone=<id>` opens it (Quick Settings › Open Its Files). Items put in the Trash there are **not verified** with a phone | — | `org.grassfield.Connect1` (`connectdevices.cpp`), `sshfs` through KDE Connect | no phone over USB (#185) | — |
| FP-21 | Tags toolbar button (tag the selection) | done (combined PR 3–5): the colour tags and Tags… from the toolbar button; glyph measured on Finder-Search (18 pt) | Finder-Home | `user.xdg.tags` (F16) | — | 5 |
| FP-22 | Search field expands to the full width while searching | done (combined PR 3–5): the field takes the toolbar's free width while a search is shown, the title keeping its room | Finder-Gallery, Finder-Search | — | — | 3 |
| FP-23 | View > Hide/Show Toolbar ⌥⌘T, Sidebar ⌃⌘S, Path Bar ⌥⌘P, Status Bar ⌘/ (path and status bars hidden by default) | done (PR 2) except Hide Toolbar (the toolbar holds the window controls when the sidebar is hidden) | Finder-Home (no bars), Finder-Search (path bar) | QSettings | — | 2 |
| FP-24 | View > Customize Toolbar… | missing | none | — | — | later |
| FP-25 | Title menu: ⌘-click or right-click on the title lists the enclosing folders | done (PR 1) | none | `pathSegments` | — | 1 |
| FP-26 | Sidebar macOS 27: Recents at the top without a header; Favorites (Applications, Desktop, Documents, Downloads); Locations (the home folder by user name, the system disk, volumes, Network, Trash); Tags | done: Recents at the top without a header (PR 2); Favorites lists Home, Applications (the virtual `grassfield-apps:/` location), Desktop, Documents, Downloads, Pictures, Music, Videos; Locations has Computer, volumes, Network, Trash | Finder-Home, Finder-Gallery | KIO places, Solid | iCloud Drive, Shared and AirDrop: no equivalent (never) | 2 |
| FP-27 | Sidebar editing: drag a folder in to add it, Remove from Sidebar, reorder, Add to Sidebar ⌃⌘T; collapse a section on hover; Settings > Sidebar choices | partial (owner report 2026-11-07, decision F-17): Add to Sidebar ⌃⌘T (Ctrl+Super+T) in File and a folder's item menu, folders dragged between Favorites rows (insertion line), a folder of the user's moved or dragged out, Remove from Sidebar on every Favorites folder place (right click, the Menu key); tags: Remove from Sidebar, Show Hidden Tag. every place Files lists itself shown or not in its settings (E2.5). Not done: collapsing a section, files and apps in the sidebar | none | QSettings `sidebar/favorites`, `sidebar/hidden` (decision F-17) | — | owner fix |
| FP-28 | Sidebar icons in the accent colour, neutral selection with a bold label | done (lot 2) | Finder-Home | — | — | — |
| FP-29 | Eject button on volumes, Eject ⌘E; Unmount for the volumes that stay in the computer (R-6.13.11) | done, never exercised on hardware | Finder-Eject-Warning | Solid `StorageAccess::teardown` | — | 5 (tests) |
| FP-30 | Folder banner ("Folder shared with File Sharing") | n/a | Finder-Home | — | no File Sharing state to show | never |
| FP-31 | Finder Settings ⌘, (new windows show, open folders in tabs, sidebar items, show all extensions, warn before emptying the Trash, remove items from the Trash after 30 days, keep folders on top, default search scope) | done (E2.5, "Settings" below): what opens and where, the search scope, the question about an extension, the sidebar's places, the Trash after 30 days. Emptying the Trash always asks; Folders First is in View | none | QSettings | the app menu is the shell's T0 menu: Settings… is in File (decision F-10) | E2.5 |

### Views and selection
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-32 | Icon view with thumbnails, selection backdrop and name pill | done | Finder-Home | KIO thumbnails | — | — |
| FP-33 | List view: Name, Date Modified, Size, Kind; relative dates; sortable headers | done | none | — | — | — |
| FP-34 | List view: disclosure triangles (expand folders in place, ⌘→ ⌘←), resizable and reorderable columns, more columns (Date Created, Last Opened, Date Added, Tags, Comments) | **partial**: columns chosen, moved and resized per folder (plan of the Files audit, E2.1), with Date Created, Date Last Opened, Tags, Application and Comment (E2.6); folders expanded in place with the chevron or the plain Right and Left keys | none | one KDirLister per expanded folder (`ListingModel`); KFileItem times | Date Added: Linux keeps no such date; the nearest is the inode change time the Dock's folders show (E2.1) | later |
| FP-35 | Column view with a preview column; resizable columns | done (E2.9): the preview column (PR 2); each column and the preview have an edge that sets the width (section "Widths") | Finder-Network | — | — | — |
| FP-36 | Gallery view with the strip and an info panel | done (F15) | Finder-Gallery | — | — | — |
| FP-37 | Preview pane in every view, View > Show Preview ⇧⌘P (name, kind, size, Information with Show More, Tags) | done (PR 2) | Finder-Gallery | — | — | 2 |
| FP-38 | Quick actions in the pane: Rotate Left, Markup, More… | partial (PR 2, E2.7): Rotate Left, More… > Rotate Right, also in the item and File menus, with Undo; Annotate a Copy, Convert or Resize…, Create PDF | Finder-Gallery | JPEG: the EXIF orientation tag; PNG, BMP: Qt image I/O, lossless | Markup is the editor of Capture, on a copy; WebP, HEIF, GIF, TIFF: no lossless turn here | 2 |
| FP-39 | Group By (None, Name, Kind, Application, Date Last Opened, Date Added, Date Modified, Date Created, Size, Tags) and Use Groups ⌃⌘0 | done (PR 2) except Date Added | Finder-Home (button) | FolderModel sections | Date Added: see FP-34 | 2 |
| FP-40 | Sort By (Name, Kind, Date Last Opened, Date Added, Date Modified, Date Created, Size, Tags) within groups | done (PR 2, with Application) except Date Added | none | KFileItem times, tags | — | 2 |
| FP-41 | Rubber band (lasso) selection in every view | done (PR 2: icon, grouped icon, list and column views; the gallery has none, as in the Finder) | none | — | — | 2 |
| FP-42 | Spring-loaded folders during a drag (hover opens, Space opens at once) | done (PR 2) except Space | none | — | — | 2 |
| FP-43 | Return renames, ⌘O and ⌘↓ open | done (PR 2; F2 renames too) | none | — | — | 2 |
| FP-44 | Type-to-select | done | — | — | — | — |
| FP-45 | Quick Look: Space, ⌘Y, ⌥Space full screen, arrows walk the selection | done (E2.3 a, ADR-0084): Space and Ctrl+Y, the selection follows the arrows, full screen with F in Glance. Not Alt+Space: Omarchy gives it to dictation | Finder-Quick-Look, Finder-Quick-Look-Markup | `grassfield-preview --glance` | — | 2 |
| FP-46 | Recents (Go ⇧⌘F, sidebar) | done (PR 2) | Finder-Home, Go-Menu | `$XDG_DATA_HOME/recently-used.xbel` (decision F-5) | KIO's `recentlyused:/` needs the activity manager daemon, absent on Omarchy | 2 |
| FP-47 | View Options ⌘J (always open in, browse in, group/sort, icon size, grid spacing, text size, label position, show item info, show icon preview, calculate all sizes, list columns, Use as Defaults) | done in Grassfield's own form (E2.2): a popover with the order, the groups, the icons' size, the list's columns and the defaults; not grid spacing, text size, label position, item info nor "calculate all sizes" | none | per-folder store (F-3) | — | E2.2 |
| FP-86 | View Options "Use as Defaults": the shown folder's view and arrangement become those of every folder without its own | done (E2.2): "Use as Default" in View Options, "Follow the Default" to go back to it | none | QSettings `view/*` | — | E2.2 |
| FP-48 | Icon view free arrangement, Clean Up, Clean Up By, Snap to Grid | missing: always a sorted grid | none | — | free positions need a per-folder position store; not planned | later |

### File operations
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-49 | Copy, Paste, Undo/Redo, Select All | done | — | KIO, FileUndoManager | — | — |
| FP-50 | Move: Copy then ⌥⌘V (Move Item Here) | done (combined PR 3–5): Edit > Move Item Here ⌥⌘V; Cut ⌘X too (decision F-18); a cut made in another file manager pastes as a move | none | `KIO::paste` | decisions F-6, F-18 | 5 |
| FP-51 | Move to Trash ⌘⌫, Put Back, Empty Trash ⇧⌘⌫ with the confirmation | done (combined PR 3–5): ⇧⌘⌫ from any folder, confirmed, never in a dev session; never run by tests (KIO empties the trash of every mounted volume, the owner's too) | Finder-Empty-Trash | KIO trash | — | 5 |
| FP-52 | Delete Immediately ⌥⌘⌫ on any item (confirmed) | done (combined PR 3–5): ⌥⌘⌫ on any item, confirmed | none | `KIO::del` | — | 5 |
| FP-53 | Duplicate ⌘D | done | — | `KIO::copyAs` | — | — |
| FP-54 | Make Alias ⌃⌘A ("name alias"); ⌥⌘-drag makes an alias | done (combined PR 3–5): ⌃⌘A makes "name alias", a symbolic link to the item's absolute path; one Undo step for all the aliases of the command (review of PR #98) | none | symbolic link (`BatchOps`, no name ever replaced) | a macOS alias survives moves; a symbolic link does not | 4 |
| FP-55 | Show Original ⌘R | done (combined PR 3–5): ⌘R on an alias selects its original (⌘R reloads otherwise; F5 always, also with a link selected since 2026-12-24) | none | KFileItem link target | — | 4 |
| FP-56 | Inline rename | done (Return, F2) | — | `KIO::moveAs` | — | 2 |
| FP-57 | Rename multiple items (Replace Text, Add Text, Format with index, counter or date) | done (combined PR 3–5; E3.3): Replace Text, Add Text, Format, Change Case with every name shown (section "Renaming several items"), opened on Format (a name and a number) the first time, then on the kind used last; the date mark says "at" in the person's language; checked before anything is renamed (RenameLogic, and every target on the disk); local items: all renamed or none (a failure part-way puts back what was done), ONE Undo step (review of PR #98); items on a server: one KIO job each, neither all-or-nothing nor one step | none | `BatchOps` (`renameat2` without replace) for local items, `KIO::moveAs` per item for a server | a server's batch is not atomic | 4 |
| FP-58 | New Folder ⇧⌘N; New Folder with Selection ⌃⌘N | done (combined PR 3–5): ⌃⌘N moves the items into "New Folder With Items", renamed in place; a local folder: made and moved together or not at all, ONE Undo step (review of PR #98); a server's folder: two KIO jobs, two steps | none | `BatchOps` (local), `KIO::mkdir` + move (server) | a server's folder keeps two undo steps | 4 |
| FP-59 | Compress (zip) and Expand (double-click an archive) | done (combined PR 3–5): ADR-0029; opening an archive expands it next to itself; other formats and passwords: E3.5 | none | `bsdtar` (libarchive) out of process (ADR-0029) | — | 4 |
| FP-60 | Get Info ⌘I: General, More Info, Name & Extension, Comments, Open with + Change All…, Preview, Sharing & Permissions | partial (combined PR 3–5): General, tags, Customize Folder, Open with + Change All…, Sharing & Permissions editable for one's own items, Name & Extension, Comment and what the file says of itself (E2.6); Preview: missing (the card has the thumbnail; Space shows the item) | Finder-Get-Info | KIO stat, `KIO::chmod`, `KIO::chown` | Locked: no user-level lock flag (`chattr +i` needs root, never); Stationery pad: n/a | 4 (permissions), 5 (Open with) |
| FP-61 | Sharing & Permissions editable, the padlock for items you do not own | partial (combined PR 3–5): one's own items (owner, group, everyone, the group's pop-up, Apply to enclosed items…); for other items the padlock stays closed and **Take Ownership…** makes them the person's through the system's question (E3.9, ADR-0092, "Taking ownership"). The table keeps the window's one content margin; the Privilege and group cells are inline pop-ups (text and the up-down disc, no bezel). Known limit (follow-up: a small pop-up size for table cells, as Finder's): in French, beside "Lecture et écriture", the group pop-up has only a few letters at the 264-pt window (F1 gap 17), "ale…" for "alexandra" on screen, and its text is the menu size, larger than the name labels; English shows short names in full | Finder-Get-Info | unprivileged: `KIO::chmod`/`KIO::chown`; privileged: ADR-0092 (pkexec) | — | 4 |
| FP-62 | Inspector ⌥⌘I (one Info window that follows the selection) | done (E2.6): the selection card, Ctrl+Alt+I, one for each browser window | none | — | — | — |
| FP-63 | Tags… editor: named tags, Add Tags field in Info and the preview pane | done (combined PR 3–5): Tags… adds and removes named tags (a colour's name gives the colour tag); the preview pane's field (PR 2); Info keeps the colour row | Finder-Gallery, Finder-Get-Info | `user.xdg.tags` | — | 5 |
| FP-64 | Copy Path ⌥⌘C | done (combined PR 3–5): ⌥⌘C, one path per line | none | clipboard | — | 4 |
| FP-65 | Open With: the list, Other…, Change All… | done (combined PR 3–5): Other… (the Choose Application panel, ADR-0035), Change All… in Get Info (mimeapps.list) | Finder-Get-Info | KApplicationTrader, `mimeapps.list` | — | 5 |
| FP-66 | Drag modifiers: ⌥ copies, ⌘ moves, ⌥⌘ makes an alias | done (PR 2) | none | `FilesApp.drop` | ⌘ is Ctrl: Ctrl-drag moves, Alt-drag copies, Ctrl+Alt makes a link (PR 2) | 2 |
| FP-67 | File-exists sheet: Keep Both / Stop / Replace, Apply to All | done (ADR-0035 step 4a): Keep Both (the default since 2026-12-24, ADR-0035 Q18 amended) / Skip / Stop / Replace, Merge for folders, Apply to All | Finder-Replace | KIO `AskUserActionInterface` (ADR-0022) | — | 5 |
| FP-68 | Copy progress window (name, bar, "41.9 MB of 111.6 MB – About 10 seconds", ×) | done (combined PR 3–5): the copy window (measured on Finder-Copy) with the bar, amounts, time left and a stop button; a paste follows the copy or move KIO's PasteJob runs inside (`FilesApp::forwardSubjobAmounts`), so it shows amounts too; the title names the items asked for and the folder they go to ("Copying 12 items to “Docs”", `FileLogic::copyTitle`), the line says "Preparing…" and the bar sweeps while KIO has no total (it is looking through the folders to copy); the bar is the horizon line under the job's title, which names the items (the shared `ProgressBar`, owner decision Q-53), the amounts in words under it. Since the audit of 2026-12-24 the window is titled "In Progress", a Compress and an Expand have a row in it like a copy (the bar sweeps: bsdtar tells no amounts) with a working Stop (`ArchiveJob::cancel`: the child is killed and reaped, the staging item removed), and it outlives the browser windows: "Files with no window left" below | Finder-Copy | KJob speed and size signals | the progress pie on the destination icon: later | 5 |
| FP-69 | Print ⌘P | missing | none | the default application's print | — | later |
| FP-70 | Show Package Contents, Burn to Disc | n/a | — | — | no bundles or optical burning in scope | never |

### Search
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-71 | Find ⌘F; title "Searching “This Mac”"; scope bar This Mac / "folder" (Grassfield says "Home", F-14) | done (combined PR 3–5; E1.1): ⌘F searches the home folder as one types (250 ms), "Searching “Home”", the scope bar; the Open and Save panels still filter their folder | Finder-Search | ADR-0027 | — | 3 |
| FP-72 | Filters: Kind, Last opened, Last modified, Created, Name, Contents, Size, Tags (the + rows) | done (combined PR 3–5): the + rows (attribute, condition, value, unit; − removes); Contents through localsearch, or in the text files of the scope (E1.1; the home folder too since ADR-0027, amendment 2); what was not read is said in the view, with a button that installs localsearch | Finder-Search (+) | ADR-0027 | contents where localsearch indexed them, or a bounded read of the text files | 3 |
| FP-72b | The field's suggestion tokens: typing offers "Name matches", "Contents matches", Kind and date suggestions that become capsule tokens inside the field | **gap, recorded (review of PR #98)**: the same filters are all there as the + rows of the scope bar (FP-72), reached with one click and no typed syntax; the typed text is matched against names (and contents through localsearch) | Finder-Search (suggestion list) | the criteria of ADR-0027 (`SearchLogic`) | a token field is a new control of the shared UI (the field's text, the tokens, a suggestion pop-up, keyboard and VoiceOver model for deleting a token), well over the size of this PR and not verifiable here without a nested visual pass; the engine needs nothing new (a token is a criterion row) | later (own PR with `SearchField` tokens) |
| FP-73 | Saved searches (Save, a smart folder in the sidebar), New Saved Search ⌥⌘N | done (combined PR 3–5): Save (name, Add To Sidebar; one place, so no Where pop-up), saved searches in Favorites (Remove from Sidebar, Move to Trash: the file goes to the Trash, as the Finder does for a smart folder), File > New Saved Search ⌥⌘N (its search field open with the keyboard, a first Kind rule, and a sentence that says what to do) | Finder-Search (Save) | JSON saved searches (ADR-0027) | — | 3 |
| FP-74 | The path bar shows the selected result's path | done (combined PR 3–5): the path bar shows itself while searching, with the selected result's path (nothing without a selection) | Finder-Search | — | — | 3 |

### Go menu and Linux power, the macOS way
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-75 | Go menu places with Finder's shortcuts (Recents ⇧⌘F, Documents ⇧⌘O, Desktop ⇧⌘D, Downloads ⌥⌘L, Home ⇧⌘H, Computer ⇧⌘C, Network ⇧⌘K, Applications ⇧⌘A, Utilities ⇧⌘U), Recent Folders | done (combined PR 3–5): Documents ⇧⌘O, Desktop ⇧⌘D, Downloads ⌥⌘L, Computer ⇧⌘C, Network ⇧⌘K, Recent Folders (10, Clear Menu); Utilities ⇧⌘U: never (the Applications location has no category folders) | Go-Menu | — | AirDrop ⇧⌘R, iCloud ⇧⌘I, Shared ⇧⌘S: never | 4 |
| FP-76 | Go to Folder ⇧⌘G: inline completion and a "Go to:" list of matching paths | done (combined PR 3–5): the panel measured on Finder-Go-To-Folder, inline completion (Tab, →), the Go to: list listed off the GUI thread, the recent folders while empty; Return opens the typed folder itself when it exists ("/" and "~/" open the root and the home folder, not their first subfolder) and completes only a partial path (an arrow key's choice is kept); a file's path opens its folder with the file selected (as the Finder); completion of local folders only (a URL is typed whole) | Finder-Go-To-Folder | `KUrlCompletion`-like listing (own, async) | — | 4 |
| FP-77 | Connect to Server ⌘K: address field with history, Favorite Servers (+, −), Browse, Connect | done (combined PR 3–5): its own window measured on Finder-Connect-to-Server (address and history, Favorite Servers + −, Browse, Connect); no ? button (no help book) | Finder-Connect-to-Server | KIO `smb`, `sftp` (kio-extras), `ftp`, `webdav(s)` (KIO) | the password is asked on Grassfield's sheet (`bridges/prompter`); a document opens in a copy that goes back to the server at each save ("A document of a server" below, ADR-0093); `\\nas\photos`, `//nas/photos`, `cifs://`, `dav(s)://` and `ssh://` are taken too | 4 |
| FP-78 | Show hidden files ⇧⌘. | done (combined PR 3–5): Ctrl+H, shown in the menus (the same on every keyboard), and ⇧⌘., also where Shift types the dot (French: A5-35) | none | KDirLister | — | 4 |
| FP-79 | Open Terminal Here | done: an item of the folder's and the background's context menus and of the File menu, Ctrl+Alt+T, opening the selected folder, else the folder shown, in the session's default terminal (dimmed for the Trash, a search, Applications, a server or a file) | Finder-Menu | `xdg-terminal-exec` (decision F-7) | the folder goes as `--dir` (each terminal's own working-directory option; a '/' after a trailing '=' because xdg-terminal-exec 0.14 drops it; no `--dir` for a name with a line break); the default terminal is chosen in Settings > Desktop & Dock > Default Apps | 4 |
| FP-80 | Terminal applications open (Open With nvim) | done (combined PR 3–5): Terminal=true applications run behind xdg-terminal-exec | none | `xdg-terminal-exec` (F-7) | — | 5 |
| FP-81 | KIO's widget dialogs replaced by Grassfield sheets: file exists, Open With chooser, undo confirmation | done (ADR-0035 step 4a; the Choose Application panel with D-5) | Finder-Replace | `AskUserActionInterface`, `OpenWithHandlerInterface`, `FileUndoManager::UiInterface` | kiod's password dialog stays (F-9) | 5 |
| FP-82 | Network browsing | partial: `remote:/` (smb, sftp); phones have their places in the sidebar (E3.6) | Finder-Network | kio-extras, avahi | SMB discovery needs wsdd or avahi on the network | 4 |

### Desktop, accessibility and look
| # | Finder function | Files today | Reference | Linux backend | Impossible / limit | PR |
|---|---|---|---|---|---|---|
| FP-83 | Desktop items, stacks | shell desktop module (desktop.md) | Finder-Desktop-Stacks | — | outside this matrix | — |
| FP-84 | VoiceOver | Accessible roles and names set | — | AT-SPI | screen reader not verified (no AT-SPI bus in nested) | later |
| FP-85 | Window corner, shadow, traffic lights | compositor (C-1, C-3) and grassfield-ui (ADR-0015) | Finder-Home | Hyprland, plugin | — | — |

### Decisions (integrator, owner delegation D-5; those before 2026-12-01 took the macOS model first, a rule ADR-0068 abolished)
- **F-1 Command key**: the mapping above; Finder's ⌃⌘ chords become Ctrl+Super chords when `bindings.lua` leaves them free
  (⌃⌘A, ⌃⌘N, ⌃⌘S, ⌃⌘0 are free on main c687708).
- **F-2 Tabs**: ⇧⌘T shows or hides the tab bar (Finder). Reopen Closed Tab (no Finder equivalent, asked by the owner) is
  in the File menu with ⌥⇧⌘T; it reopens the location, history and view of the last tabs closed in this session (at most
  10, newest first).
- **F-3 Per-folder view settings**: a per-user store (`$XDG_STATE_HOME/grassfield/files-views.json`, 0600, at most 2000
  folders, least recently used dropped), keyed by the cleaned URL, holding the view, sort key and order, grouping and
  View Options (icon size, list columns); a folder without an entry uses the defaults (View Options, "Use as Default"). Files never writes into the
  folder (macOS's `.DS_Store`, KDE's `.directory`): it works on read-only, remote and Trash locations alike, and other
  applications never see stray files. A tag search or saved search keeps its own entry. The file joins ADR-0020's table
  of Grassfield's files with the code that writes it (PR 1, #5).
- **F-4 Return renames** (macOS), ⌘O and ⌘↓ open; F2 keeps renaming (PC keyboards).
- **F-5 Recents**: the files listed in `recently-used.xbel` (written by GTK and KDE applications and read by the shell's
  Search and Recent Items), newest first, existing local files only, at most 500; Files adds the files it opens there
  through KIO (KRecentDocument).
- **F-6 Move**: Finder has no Cut for files. Edit shows Copy and, while ⌥ is held, Paste becomes Move Item Here ⌥⌘V.
  A cut made in another file manager still pastes as a move (interop: the clipboard says so; Files shows the move in the
  paste's progress). **Amended by F-18** (owner request 2026-11-07): Files has Cut ⌘X as well.
- **F-7 Terminal**: the session's terminal is `xdg-terminal-exec` (Omarchy; the shell uses it for `Terminal=true` entries,
  ADR-0011). Files starts terminal applications and "Open Terminal Here" through it, never through KIO's konsole
  lookup; the working directory is the folder. Launches keep `launchguard.cpp`'s rules (the terminal itself is an
  application the user chose; a script runs there only through Open With > Terminal, after the downloaded-file sheet when it
  came from the Internet, amendment of 2026-11-08).
- **F-8 Archives**: Compress makes a `.zip` (Finder's Archive Utility default) and Expand reads zip, tar, tar.gz, tar.bz2,
  tar.xz, tar.zst and 7z with `bsdtar` in a child process (ADR-0029). Compress As… makes the other formats, and a zip with a password (section "Archives: formats and passwords").
- **F-9 Connect to Server**: Files asks for nothing itself; KIO's worker asks kiod's password server, whose dialog is KDE's
  (a QWidget). Restyling it needs a replacement of the password server (a new service): not done; listed as a limit.
  Recent and favourite servers are stored in Files' QSettings (no password ever).
- **F-10 App menu and Window menu**: the app menu (About, Settings…, Empty Trash…, Services, Hide) and the Window menu are
  the shell's T0 menus (menubar.md). Items only Files can run (Empty Trash, Merge All Windows, Move Tab to New Window,
  Services) are exported in Files' own menus (File, View) and context menus until the menu bar can host app-provided app
  and Window items (a menubar change, later).
- **F-11 Bars**: the path and status bars are hidden by default, as in the Finder; View shows them. The status bar
  carries job progress and notices (a search stopped early) until the progress window exists (FP-68, PR 5): from PR 2
  to PR 5 it shows itself while a job runs or a notice is up, whatever the setting, so nothing is hidden; FP-68 then
  takes the progress. Combined PR 3–5: the copy window takes KIO's jobs; the status bar still shows itself for a notice and
  while Compress or Expand runs (bsdtar's jobs are no KIO jobs). E1.1 (audit of 2026-12-25, R-6.13.3): what a search lacks is
  no longer said there but where one looks (F-14). Since 2026-12-24 Compress and Expand have their row, and their Stop, in
  the progress window too, and the status bar shows itself only until that window lists them.
- **The progress window never opens over a question**: while KIO's question waits in a browser window the work waits too, so the
  delay (`files.progressShowDelay`) starts again once it is answered (`Main.qml` `progressDelay`).
- **Where the progress window stands**: in the lower right corner of the browser window in front, without the keyboard (xdg tag `progress`,
  `gf-files-progress` in `config/hypr/grassfield/windows.lua`, `progress_place` in `placement.lua`): a copy is background work. A
  question goes to the browser window, which comes to the front with the keyboard while the progress window hides (`Main.qml`
  `placePrompt`); it comes back after the answer. Its line counts the files ("5 of 22 items"), tells a time only after 3 seconds and
  2 %, from the average since the start (`FileLogic::averageSpeed`), in hours beyond 90 minutes and never beyond a day, and says
  "Waiting for your answer" while it waits.
- **Long operations** hold back the automatic sleep (logind's lock "sleep", mode "block", `sleepblock.h`) while one runs that waits for
  nobody; never in a development session. When a question comes or an operation fails while no window of Files has the keyboard, one
  notification says it and brings the window back (`desktopnotice.h`, ADR-0074 P2), and the banner stays until it has been in front
  for its six seconds.
- **Long operations and the end of the session** (stability audit of 2026-12-30, ST-F01). A copy keeps no window that must stay
  open: closing the progress window hides it and the work goes on, so Log Out, Restart and Shut Down, which count the windows
  left, ended the session over a copy or a move half done. While an operation is listed (one that waits for an answer or for
  its turn included) Files now (1) holds a second lock of logind, "shutdown" in the mode "delay": a power-off or a restart,
  whoever asks for it, waits for logind's delay (`InhibitDelayMaxSec`, 5 s unless the computer says otherwise), which lets a
  short copy end; it refuses nothing; and (2) keeps the file `$XDG_RUNTIME_DIR/grassfield/files-work.<pid>` (`workmarker.h`),
  locked (flock) and holding the titles of what runs as the progress window words them, at most 8 lines of 240 bytes, in a folder
  of mode 0700; the file goes with the last operation. `grassfield-session-end` reads every such file whose lock is held (one
  nobody locks was left by a Files that was killed, and says nothing) and, once the windows have closed, asks before it ends the
  session: "Files is still working: Copying 3 items to “Desktop”. When it has finished, this goes on by itself.", with
  "… Anyway" (`docs/specs/notifications.md`). When it has waited for its time (295 s) and Files is still at work, it is shown
  again, with what Files does then. Dismissed, nothing is ended and the copy goes on; View > Show Transfers and the menu
  bar's In Progress item show it. Neither the lock nor the file in a development session. Not done: a journal of the operations
  a power cut or a forced end left unfinished, shown at the next start.
- **F-23 Files with no window left** (audit of 2026-12-24, T7): the last browser window closed during a copy, a move, a
  deletion or an archive used to answer KIO's questions with Stop and drop the errors. The progress window now shows at
  once (no `files.progressShowDelay`) and takes over (`Main.qml` `working`, `showProgress`, `failures`): KIO's questions come
  as its sheets (`promptWindow`), an error that no browser window is left to show is a sheet there, one at a time, the
  window growing to `files.progressAskingHeight` to hold them; it closes when the work has ended and nothing waits for an
  answer, and Files quits with it, as after its last window. Closing it with a question up gives that question its safe
  answer (Esc's); the work goes on and shows the window again when it has something to say. Files stays running until an
  archive's child is reaped and its staging item removed (`QEventLoopLocker` in `ArchiveJob` and its reaper, as KIO's jobs
  hold one). With no work running (`--info`) a question still gets its safe answer at once. `tests/unit/tst_filesbrowser.qml`,
  `tests/unit/files/tst_fileops.cpp`.
- **F-24 Opening several items, a refused name** (audit of 2026-12-24, U13): items whose default application is the same
  start it once with all of them, in order (ten pictures are one Viewer with ten files); a folder, an item on a server and a
  type with no application still open one by one; every item is decided by `LaunchGuard` first, as before. A new name that
  is refused (not allowed, taken, the job failed) is not lost: the banner says why and the field opens again on what was
  typed, the cursor at its end (`FilesApp::renameRefused`, `BrowserTab.renameRefused`). `tests/unit/files/tst_fileslaunch.cpp`,
  `tests/unit/tst_filesrename.qml`, `tests/unit/tst_filesbrowser.qml`.
- **F-13 Show Original and reload** (combined PR 3–5): ⌘R is the Finder's Show Original when one alias is selected; with
  anything else it reloads the folder, as before, and F5 always reloads (the PC habit).
- **F-14 Search scope** (combined PR 3–5; E1.1, R-6.13.4): typing in a browser window's field searches the home folder and
  says so: the scope is named "Home", the sidebar's word for it, and not a computer it never read whole. The folder the
  search started from is the other choice (none when it is the home folder itself). While results are shown and the search
  still runs, the scope bar says "Searching…" over a horizon line; an empty view says it itself. A search that could not see
  everything says what it lacks and what to do: under "No results", or on a line above the results (`SearchNotice.qml`).
  It is a search location in the tab's history refined in place; the Open and Save panels keep filtering the shown
  folder by name (a panel picks in one folder; a search in it later).
- **F-12 Names**: no Apple trademark in the UI (master-prompt §14): "This Mac" is "This Computer" (« Cet ordinateur »), as
  in the system menu's About This Computer, except as a search's scope, which is "Home" (F-14, E1.1); Quick Look is Glance; Archive Utility has no name of its own (Files expands).
- **F-15 Names in menus** (owner report 2026-11-07, "the context menu grows too wide when the file name is long"): an
  item's name inside a menu label (Compress “name”, Glance at “name”, Copy “name”) is drawn shortened in its
  middle to `menu.nameMaxWidth` (160 pt), its start, its extension and the words around it kept, as the Finder truncates long
  names in its menus; the menu keeps its usual width whatever the name (a short name: 255 pt, a 90-character one: 332 pt
  instead of `menu.maxWidth` 400). The shared `PopupMenu` row takes the name (`name`, MenuItem), so Files' item, Action and
  panel menus and the desktop's item menu share it, and the accessible name keeps the whole name; the global menu's labels
  are shortened by Files before they are sent (`BrowserWindow.menuName`). Copy Path became Copy's Option (Alt)
  alternate in the item menu, as in the Finder (its label was the widest row); Edit > Copy Path and ⌥⌘C stay.
  Tests: `tst_popupmenu.qml` (`test_aLongNameIsShortenedInTheMiddleAndTheMenuKeepsItsWidth`, `test_aLongLabelStopsTheMenuAtItsCap`),
  `tst_filesglobalmenu.qml`, `tst_iconmenu.qml`, `tst_filesbrowser.qml`.
- **F-16 Column view selection** (owner report 2026-11-07, "sometimes it goes back to the previous folder"): a column
  selects the folder its next column shows through `FolderModel.expectAlone` (one wish per listing, replaced by the next
  one, dropped by an empty URL and by any selection made in the listing), never `expect()`, whose calls build one selection
  for a drop's items: a column still listing never brings the previous folder back over the user's choice. A click that
  leaves the location as it is no longer leaves the view's "I navigated" flag set for the next location set elsewhere. A
  right click on a row of a column selects it and the next column follows, as a click does, before the menu opens.
- **F-17 Favorites editing** (owner report 2026-11-07, "there is no way to pin a folder in the sidebar Favorites, neither
  with right-click nor by drag and drop"): the Finder's model. Add to Sidebar (File menu and a folder's item menu, ⌃⌘T as
  Ctrl+Super+T, free in `bindings.lua`) adds the selected folders, or the shown folder when nothing is selected; folders
  dragged to the top or bottom quarter of a Favorites row are added where the accent insertion line shows (the middle of a
  place still moves or copies the items into it); a folder of the user's is dragged to another gap (moved) or out of the
  sidebar (removed; the folder itself is never touched); Remove from Sidebar is in the menu of every Favorites folder place
  (right click, the Menu key or Shift+F10 on the keyboard row), with Open in New Tab and Open in New Window. The user's folders are listed after
  the standard places, in their order (the standard places keep theirs: they cannot be reordered); a removed standard place
  (Home, Applications, a user folder) is hidden and comes back with Add to Sidebar of that folder. Only folders join
  (KIO says which items are, never a read on the GUI thread; a file is refused with "Only folders can be added to the
  sidebar."); Files' own lists (searches, tags, Recents) and the Locations places are never Favorites folders. A folder
  that is gone or does not answer stays listed, dimmed (asked off the GUI thread with the standard folders, DiskProbe).
  Kept in Files' QSettings (`sidebar/favorites`, `sidebar/hidden`), which the Open and Save panels read too, rather than in
  KDE's `user-places.xbel`, which holds KDE's own default places and would bring them into the sidebar. An Open or Save
  panel's sidebar shows the folders but edits nothing. Tests: `tst_navlogic.cpp` (SidebarFavorites), `tst_folderchooser.cpp`
  (SidebarFavorites, on KIO), `tst_filessidebar.qml` (menu, insertion line and drop, move and drag out, a panel edits
  nothing), `tst_filesbrowser.qml` (`test_addToSidebar`). Integrator review of c5dac3f3: items with no folder among them
  dropped at a row's edge go into that place (as a drop in its middle) instead of being refused (L4: FilesApp answers
  `sidebarDropFallback` to the sidebar that asked); File > Add to Sidebar adds nothing for a search, tag search or Recents
  location shown with nothing selected (`FilesApp.sidebarCandidate`).
- **F-18 Cut** (owner request 2026-11-07, "there is no Cut in Files", which wins over the Finder here): Cut ⌘X (Ctrl+X) in
  Edit, in the item menu before Copy ("Cut “name”", "Cut N Items") and on the keyboard, where items can be edited (a
  writable folder or a tag search; not the Trash, the Applications location or an Open or Save panel). The cut items are
  drawn faded, as hidden ones, in every view until Paste ⌘V moves them into the folder (KIO's paste: undo, the conflict
  sheets, the Copy window's progress); the clipboard is then emptied, only when it still holds that very cut (the cut
  mark and the same items: a link or a password copied while a slow move ran stays). Cut items pasted into their own
  folder stay where they are and stay cut (the Finder's Move Item Here does nothing there; KIO would refuse a move onto
  itself). Esc in a view cancels a cut Files wrote and the clipboard still holds (Files marks its cut,
  `application/x-grassfield-files-cut`, a token per cut; the clipboard is emptied, the items no longer fade), before it
  clears the selection; another file manager's cut fades its items here but is not Files' to cancel, so Esc deselects at
  once there. A new Copy replaces a cut. The clipboard
  says "cut" the KDE way (`application/x-kde-cutselection`) and the GNOME way (`x-special/gnome-copied-files` starting with
  "cut"), so Dolphin, Nautilus and the others move what Files cut, and Files moves (and fades) what they cut. The Finder's
  own way stays: after Copy, Paste is Move Item Here while Alt (Option) is held in the folder's menu (Ctrl+Alt+V; Edit >
  Move Item Here in the menu bar, which has no Option items). The folder menu and Edit say "Paste" while the clipboard holds
  no item, "Paste Item" for one. Tests: `tst_folderchooser.cpp` (CutAndPaste, on KIO: Cut
  fades and Paste moves, a GNOME cut too, Copy and Esc cancel; TheClipboardIsOnlyEverEmptiedForFilesOwnCut: newer content
  kept, another manager's cut left alone, the same folder), `tst_filelogic.cpp` (the GNOME list), `tst_filescolumns.qml`
  (a cut item is faded), `tst_filesbrowser.qml` (`test_cutAndMoveItemHere`).
- **F-19 Default applications** (owner report 2026-11-07, "there is no way to choose the default app for a file type, and
  Grassfield's apps come second when opening files"): the Finder's model. Get Info's "Open with:" pop-up lists the type's
  applications, the default marked "(default)", and Change All… makes the chosen one the type's default; the item menu's
  Open With lists the default first, marked, then the others, then Other… (the Choose Application panel); while Alt
  (Option) is held it is Always Open With, which makes the chosen application the default and opens the items (Linux has no
  per-document choice, so the default of the type, the same as Change All…). Storage: in the Grassfield session the choice
  goes to `$XDG_CONFIG_HOME/grassfield-mimeapps.list` (the session's `XDG_CURRENT_DESKTOP` is `Grassfield:Hyprland`, and the
  XDG MIME applications specification reads `<desktop>-mimeapps.list` before `mimeapps.list`), so the Omarchy session keeps
  its own defaults; elsewhere `mimeapps.list` (KApplicationTrader). Verified on this system with a scratch home (2026-11-07):
  GLib (`gio mime`), KService 6.31 (`KApplicationTrader::preferredService`, also when one cache serves both desktops and when
  the file changes, in a new process at once and in a running one within 1.5 s, which Files covers by answering its own
  choice at once), xdg-mime 1.2.1 and xdg-open (its generic path asks xdg-mime) honour the file; Qt hands documents to
  xdg-open or the OpenURI portal (not run here: no compositor). At session start, once the shell runs, `grassfield-files --seed-default-apps`
  (config/hypr/grassfield/autostart.lua) adds Grassfield's apps for their types where the user's
  `grassfield-mimeapps.list` has no entry yet and no explicit choice names another application: a type is seeded only when
  every list the XDG MIME applications specification reads after the session's own (in its order: `$XDG_CONFIG_HOME`'s
  `hyprland-mimeapps.list` and `mimeapps.list`, then each `$XDG_CONFIG_DIRS` directory's desktop lists and `mimeapps.list`,
  e.g. `/etc/xdg`, then the deprecated `$XDG_DATA_HOME/applications` and each `$XDG_DATA_DIRS/applications`; the first list
  that names the type gives its default) names no default for it, or exactly the default Omarchy ships (`$OMARCHY_PATH/default/applications/mimeapps.list` and
  Omarchy's own `hyprland-mimeapps.list`, read as data; `/usr/share/omarchy` without the variable). An application chosen earlier
  (rc6's Change All… wrote `mimeapps.list` in the Grassfield session too; xdg-mime; KDE's and GNOME's dialogs) therefore keeps
  its documents, and without Omarchy's shipped list every default the user has counts as a choice (integrator review of
  c5dac3f3, L2; the full lookup order, re-review of 771cbddc, L3: Omarchy's own copy in `/usr/share/applications`, from
  omarchy-settings, holds the stock values). Known limit, on the safe side: when Omarchy changes a stock default (Evince to
  Papers, say), a list still holding the old value counts as a choice and that type is no longer seeded. The apps: Preview for the pictures and PDF of its MimeType list, Files for folders (Memos, Settings, the Store and Activity Monitor
  open no file types); text, web pages, audio and video keep the user's editor, browser and player (Preview shows them, but
  macOS opens them in TextEdit, Safari and QuickTime Player, which Grassfield has no equivalent of). An entry of the user's
  is never replaced, other groups and lines are kept, and nothing is written outside the Grassfield session. Change All…
  writes through a link to its file; the seeding leaves a linked `grassfield-mimeapps.list` as it is. A list that is not
  valid UTF-8 is never rewritten (Change All… reports that the default couldn't be changed, the seeding skips it): its bytes
  are not Files' to re-encode. Tests: `tst_applications.cpp` (DefaultApps: the desktop names, the key file edits, the seeds never
  replacing the user's, Preview's and Files' types, the seeding of a scratch tree leaving `mimeapps.list` alone; an explicit
  choice kept and Omarchy's stock default not, the same end to end, a Latin-1 list left byte for byte),
  `tst_folderchooser.cpp` (DefaultApplications, on KIO: Change All… in the session writes the session's list and Open With
  lists it first), `tst_filesbrowser.qml` (`test_openWithListsTheDefaultFirst`).
- **F-19b Bundled apps** (ADR-0055 D-6): the same session start also seeds Sanaga (http, https, text/html, xhtml) and Grassfield Notes (Markdown) once through `DefaultApps::seedBundledApps` and a record in the state folder (the record is written before the list; a target whose Exec is a launcher is never seeded). Omarchy's stock Chromium is no choice, any other earlier choice is kept, and a later one wins whoever makes it: the user's own lists are watched after the seed (never the system's), a session-list entry that is no more ours (Change All…) is the person's choice and the seed yields, Grassfield never edits a line of the user's own lists (the real xdg-mime and gio lines survive every start), and a `user` record yields to a later value. A browser's "make default" and `omarchy default browser` work at once through the session's xdg-settings stand-in (`packaging/session-bin/xdg-settings`). Tests: `BundledApps.*` in `tests/unit/files/tst_applications.cpp`, `tests/integration/xdg_settings_standin.sh`.

### ADRs opened by this step
- ADR-0026 Files window frames: size by Files, position and cascade by the compositor (cross-module: Files and
  `config/hypr`).
- ADR-0027 Files search: backends and saved searches (cross-module: the shell's Search uses the same backends).
- ADR-0028 Privileged ownership and permission changes in Files through polkit (privileged action; opus review before
  any code); its privileged part is ADR-0092's.
- ADR-0029 Archives through `bsdtar` in a child process (a runtime dependency of the package; untrusted input).

### Not decided here
- Toolbar customization (FP-24), the Inspector (FP-62, done since in E2.6) and window
  restoration (FP-16, done since in E2.4) are outside the five PRs; they stay listed so the matrix is complete.

## Tabs and windows (Finder model)
PR 1 of the Finder parity brief (matrix rows FP-1 to FP-16, FP-25; ADR-0026).
- **Reference.** The library has no Finder tab capture. The Finder draws the AppKit tab bar, measured on a macOS 26 (Tahoe
  beta 3) Terminal capture published by 9to5Mac (2 px per pt: the 28-px lights are 14 pt; kept in the git-ignored
  `design/reference/web/`): a capsule track 27.5 tall right under the title row, 8 from the left edge, black at 0.13 on
  the white window (222/255); the selected tab a pill 2 inside the track, white at 0.76 over it (247; the 253 edge beside it
  reads as JPEG ringing, so no rim is drawn); equal-width tabs; titles about 11 pt, secondary colour for the others (`textSecondary`, which holds 4.5:1 on the track; the window's softer grey does not: 3.8 to 4.4:1); a round 28-pt + button 4.5 after the
  track and 8 from the right edge; a hairline 8 under the track. No dark capture: the dark track and pill use the
  material fill (white at 0.14). Tokens `files.tab*`, `files.springDelay`.
- **Tab bar** (`qml/TabBar.qml`, pure logic `qml/TabsLogic.js`): shown from the second tab, or with one tab while View >
  Show Tab Bar is on (Ctrl+Shift+T, `view/tabBar`; disabled with more than one tab, as in the Finder). Equal-width tabs,
  the current one the pill, titles in the caption size (current: text colour, others: secondary text, kept at A2's 4.5:1
  where the capture's lighter grey is about 3.1:1), a close button on the hovered tab (middle click closes too), a right
  click offers Close Tab, Close Other Tabs and Move Tab to New Window, and the round + opens a tab at the new-window
  location. The hairline under the toolbar shows whenever the bar does.
- **New windows and tabs** open at `FilesApp.newWindowUrl`: the home folder, or the place chosen in Files' settings ("Settings" below).
  Open in New Tab and Cmd-double-click on a folder open that folder in a new tab.
  New tabs go last.
- **One process** (F1, ADR-0086): a window opened from the Dock, the desktop, a terminal or another application is a window of the Files
  that runs, so tabs move between them, Undo, copies and closed tabs are common. With its last window closed, Files ends its copies and
  the archives it makes or expands, then stops (R-6.13.7). An undo that stopped holds it no longer: KIO forgets that job, Files ends it (`UndoTracker`, `kioprompts.cpp`).
- **The call between two starts** (`org.grassfield.Files`, `Show`; `src/filesinstance.h`) is internal to Files, not an interface for other
  applications: those have `org.freedesktop.FileManager1` (section "Show in folder"). It shows, and opens or runs nothing: `windows`,
  `select` and `info` are all it knows, `--open` and an archive to expand stay in the process that was asked, and what is no absolute
  address, or more than 1000 of them, is an error. The two do not take the same addresses, on purpose. `Show` takes those a second start of
  Files was given, servers and the Trash included, since that start has to show what the first one would have shown; a program of the
  session gains nothing by calling it, as it can start `grassfield-files` with the same address itself. `FileManager1` answers other
  applications, which speak of a file they saved here: it takes the `file:` addresses of this computer only, so that no such call makes
  Files reach a server. Tests: `tests/integration/one_files_process.sh`, `tests/unit/files/tst_filesinstance.cpp`,
  `tests/unit/files/tst_revealrequest.cpp`.
- **At the next start** (ADR-0086 B, `qml/WindowsMemory.qml`, `src/windowsstore.h`; R-6.13.10): started without a place, Files opens the
  windows it had when it stopped, with their tabs, the one shown, their views and their size. Started for a place, it shows that place; the
  windows of last time come with the first start without one. What is open is written down `files.windowsKeepDelay` (2 s) after a change, and
  a window closed is forgotten after the same time: all those a logout or Close All closes come back, one closed on its own does not, the
  last one closed does. Only the tab shown lists its folder; the others are listed when they are first looked at (`BrowserTab.asleep`). A
  folder that is gone says so in its tab; a search comes back as the folder it was made in; a password is never written. Windows that stopped
  Files while they opened are not opened again. File: `files-windows.json` in Grassfield's state directory (0600; 20 windows of 50 tabs).
- **Closing**: Ctrl+W closes the tab (the window with its last tab), Ctrl+Shift+W the window with all its tabs (File >
  Close Window, shown while there are tabs), Ctrl+Alt+W every window (File > Close All, shown with more than one window).
  Closed tabs (also those of a closed window) go on a stack of 10 for File > Reopen Closed Tab (Ctrl+Alt+Shift+T, decision
  F-2): it brings back the location, the history (Back/Forward) and the view. Ctrl+W closes the key window only: typed
  in Get Info or Customize Folder (the browser window's own windows, its transient children) it closes that window, and
  the browser stays. While one of them is the key window none of the browser's keys is live, neither its Shortcuts nor
  its global menu's keyed items (`BrowserWindow.childIsKey`); nor while a sheet of the browser is up
  (`BrowserWindow.sheetUp`), and the keys of the selection and of text editing (Delete, Ctrl+Backspace, Ctrl+D, Ctrl+C…)
  wait while a text field has the keyboard (`BrowserWindow.typing`: the rename field, the search field, a sheet's field),
  so a key typed there edits the text and never acts on the selection behind it; while the browser is the key window, Get Info and Customize
  Folder take none of its keys (Escape and Ctrl+W there are live only while that window is the key window). Qt reports a
  window and its transient children active together, and the shortcut matcher of QtQuick.Templates (loaded with
  Grassfield.Ui's controls) matches all their keys on that ground, so the key window is read from
  `FilesApp.focusWindow` (`QGuiApplication::focusWindow`), never from `active`.
- **Moving tabs** (Main.qml): View > Move Tab to New Window (and the tab menu) gives the current tab a window of its own;
  View > Merge All Windows brings every other window's tabs into this one, window by window, and closes the emptied
  windows (both are in View because the Window menu is the shell's, decision F-10). A tab keeps its state when it moves
  (location, history, view, selection, scroll position): the tab object itself changes window (`FilesApp.reparent` makes
  the new window its owner, and tabs are created from the application's context, not their window's).
- **Dragging a tab** (a platform drag of `application/x-grassfield-files-tab`, "<pid>:<tab id>"; a tab of another Files
  process, rare since ADR-0086, is refused): along its own bar the other tabs slide to open the slot under the pointer (motion token
  `motionFast`) and the drop reorders; over another window's tab bar a slot opens there and the drop moves the tab there
  (an emptied window closes); anywhere else over another window it joins that window last; over its own window outside the
  bar nothing happens; dropped outside every Files window it becomes a window (a window's only tab stays). The drag image
  is the tab itself. The platform drag runs a nested event loop inside the source tab's mouse handler and the drop arrives
  inside it, so a drop is only recorded (`Main.qml` `draggedTab`): the tab moves, and an emptied source window closes,
  once the drag has ended and its handlers have returned (`Qt.callLater` from the drag's end; a target window closed
  meanwhile is not used). A torn-off tab's window opens the same way.
- **Files dropped on a tab** (the tab's pill wears the drop ring while they are over it, `DropRing`) are moved or copied into its folder like a drop on a folder (FilesApp.drop: same file system
  moves, else copies); the source application is told "copy" (as at every drop point of Files), so it never deletes its
  files while Files still copies them. A tab hovered for `files.springDelay` (500 ms) during a file drag comes to the
  front, so the drop can also land in its view; the horizon line fills along the tab's foot meanwhile (Q-53). Search results take no drop.
- **Title menu**: a right click or Cmd-click on the window title lists the enclosing folders, the shown one first; a plain
  press still moves the window.
- **Window size** (ADR-0026 part 1): the size of the last browser window resized (in its normal state, not zoomed or full
  screen) or closed is kept (`window/width`, `window/height`) and every new window opens at it.
- Tests: `tests/unit/tst_filestabs.qml` (bar visibility, close index, slots while reordering, for an incoming and an
  outgoing tab, moves, the closed-tab stack, the drag payload, a file drop on a tab and every file drop answering Copy,
  tab drops and tear-offs applied after the drag with `Main.qml` and stand-in windows, a real tab bar's drag reporting its
  start to the manager before the platform drag runs), `tst_filesbrowser.qml` (the real windows: Ctrl+W in Get Info or
  Customize Folder closes that window alone, the browser's keys wait meanwhile), `tst_filesnav.qml` (view and sort of a folder),
  `tst_filescolumns.qml` (a real column view: a double-click opens a file, a folder only with Cmd), `tst_filesglobalmenu.qml` (Reopen Closed Tab, Show/Hide Tab Bar,
  Merge All Windows, Close Window, Sort By from the tab), `tests/unit/files/tst_folderviews.cpp` (keys, invalid fields,
  merge, round trip and order, the oldest goes when full, an unreadable or newer file is never overwritten, a missing
  version, another process's entries kept; hostile files: a FIFO, a symlink to a device, one byte over the limit,
  malformed and newer files with the choice waiting, 0600 under umask 000, a stale and a taken lock, a lock path that is a
  directory, a FIFO or a link refused at once, four processes
  writing at once, 68,000 entries under a time budget, changes that keep the mtime). Headless run of the real app (sway,
  virtual keyboard and pointer, DBusMenu calls), 2026-10-26. The tab drag between
  two windows after the deferral is verified in the nested session by the integrator (not here).

## Preview pane
PR 2 of the Finder parity brief (matrix rows FP-37, FP-38). Reference: Finder-Gallery (macOS 27, 2 px per pt).
- **Measured** (pt): the pane 250 wide on the right, its own fill (235/255, the sidebar fill), no dividing line; content 11 from
  both edges and 16.5 under the toolbar; in the gallery a 42-wide preview beside the name (the name 65 from the edge, about
  15 bold, two lines), the kind and size under it (secondary); 24 to "Information" (the section header, SectionHeader 13/600,
  docs/design-system.md section 12.21) with Show More at the right in
  the accent colour; rows every 22.75 (label secondary at the left, value at the right), a hairline between rows; 31 to
  "Tags" (the same section header); at the bottom a 70-high bar on the window background with the quick actions in three equal columns, glyphs 14
  tall at 16.5, labels 10.5 under them. Tokens `files.preview*`.
- **Where it shows** (View > Show Preview, Shift+Cmd+P; each view keeps its own setting as in the Finder): beside the icon
  and list views with a large preview at the top (`view/preview`, off by default), in the gallery with the small preview
  (`view/galleryInfo`, on), as the column view's last column on the window background (`view/columnPreview`, on). It
  shows the selected item; with nothing selected the folder; with several items their number. A hidden pane is not made
  at all, and a shown one reads the item again only when the shown or a selected row changes.
- **Information**: Created, Modified, Dimensions (pictures: read from the file's header, turned by its EXIF orientation), what the file says
  of itself (below) and the comment; Show More adds the rest of what the file says, Last opened, Size in bytes (zero and one spelt out) and Where.
- **Dimensions are never read on the GUI thread** (`FolderModel::dimensionsAt`, `src/imagesize.h`): an item's type comes
  from its name, so a FIFO named `pipe.png` or a link to `/dev/zero` named `x.png` is "a picture" to KIO, and opening it
  would never return. The row is asked only when the listing says a local regular file of an image type; a worker thread
  (one per listing, started when there is work) then walks the path from the root against the mount table before each
  `lstat` (local, removable and memory filesystems only: a network share, FUSE or a pseudo filesystem is never looked at,
  links into them included), opens only a regular file by the path the walk reached (`O_NONBLOCK`; no link followed
  anywhere in it, openat2 `RESOLVE_NO_SYMLINKS`, so a link swapped in after the walk for the file or a folder above it is
  refused wherever it leads; `O_NOFOLLOW` on the last component where openat2 answers ENOSYS, a kernel without it, or
  EPERM, a sandbox's seccomp filter; the same inode checked on the descriptor), reads the format from the content and
  at most 16 MiB. The answer arrives as the row's `dataChanged` and the pane reads it then; answers are kept per path
  for the listed time and size (at most 256). A listing destroyed during a read waits 150 ms for it, then abandons it.
- **Quick actions** (pictures Files can turn without a loss: JPEG, PNG, BMP; `imagerotate.h`; they change the file, where the
  Viewer's Rotate turns the view only and never writes, docs/specs/preview.md P11): Rotate Left, and More…
  with Rotate Right; none for a selection of more than 100 items (each is looked at on disk as the selection changes).
  The name's type only offers the action; what is done is decided by the content (`ImageRotate::methodForContent`): a
  JPEG turns through its tag whatever it is called, a real PNG or BMP is written again in that same format (Qt's reading
  of the content must agree), anything else (a GIF, TIFF or WebP named `.png`) is left byte for byte. A file over 128 MiB
  (`kMaxFileSize`: it is held in memory whole, decoded and encoded again) is refused before it is read.
  The files are read and written on a thread of their own, one batch at a time and in order; Files waits for the batch
  running when it quits. Each file is opened once without following links (`O_NOFOLLOW`) and handled through that
  descriptor. A JPEG turns through its EXIF orientation tag, changed in place (two bytes, then `fsync`), or a minimal
  EXIF segment holding only the orientation when it has none; PNG and BMP are decoded, turned and written again in their
  own lossless format through a new file renamed over the old one, keeping its group, permissions, user extended
  attributes (tags) and ACLs (a folder's default ACL is not taken), synced before the rename. A rewrite is refused, and
  the file left as it is, when it would harm it: an animated PNG, a file owned by someone else or with other names (hard
  links), one whose group, tags, ACLs or other attributes cannot be kept, a picture whose own orientation tag would no
  longer match, a file renamed, replaced or changed while it was being turned. WebP, HEIF, GIF and TIFF are not turned (a lossy
  re-encode, a lost animation, or TIFF's compression and tags, which Qt does not write back, are never risked). Markup is
  the editor of Capture, on a copy ("Annotate a Copy" below). A turn is one step of Undo ("Quick actions" below).
- Tests: `tests/unit/files/tst_imagerotate.cpp` (the EXIF table, the kinds, the minimal segment, little-endian tags,
  broken files, a JPEG without EXIF keeps its tags and mode and leaves no temporary file, an in-place change keeps the
  inode, a PNG turned pixel by pixel, links, other kinds, animated PNGs and hard-linked files refused; misnamed pictures
  by their content; the size limit), `tests/unit/files/tst_imagesize.cpp` (Dimensions: special files, a huge file, a
  header that never ends, a link swapped in after the check for the file or a folder above it, remote and FUSE mounts,
  the worker).

## Used By (R-6.14.6, ADR-0079 section 3.1)

**Used By….** A button at the end of Show Card, for an item on this computer; it opens a sheet (`apps/files/qml/UsedBySheet.qml`).

- The sheet lists the person's own processes that hold the item open, by name, with their numbers: an open file, the working
  directory, the root, the program itself, or a file mapped in memory; for a folder or a volume, anything inside it; for a file,
  any of its names (hard links, a link to it). A process of an application's systemd unit carries the application's name, and the
  program's after it when it is another one: "Foot (bash)". It is read from `/proc` on a worker thread (`UsedBy::holders`).
- Under the list it always says that what other accounts and the system have open can't be read: their processes' links are not
  readable, and no one could tell whether one of them holds the item.
- **Stop an App…**, there while something holds the item, opens the shell's Stop an App (`menubar panel forcequit`, security.md); Files
  stops nothing itself. That panel lists the apps that have a window: a process without one is closed where it was started. The
  list is read again each time the window gets the keyboard back.
- **Offered after a failure.** When an eject fails, or Move to Trash or Delete Immediately can't remove an item, the banner that
  says so gets a button, Used By…, beside Show Details, and stays until it is answered. It is there when the system says the volume is in use
  (`Solid::DeviceBusy`), or when one of the person's processes does hold the item. KIO gives no more than "could not delete", so
  a failure over an item that no process of the person holds, and a refused permission, stay a plain banner.

## Views and selection
PR 2 of the Finder parity brief (matrix rows FP-18, FP-19, FP-23, FP-39 to FP-43, FP-45, FP-46, FP-66). References:
Finder-Home and Finder-Search (toolbar), the macOS
27 Finder's behaviour where the library has no capture (grouped layouts: visual NOT verified).
- **Sort By** (View, the background menu, the Group By button; per folder, F-3): Name, Kind, Application, Date Last
  Opened, Date Modified, Date Created, Size, Tags. Date Added is not offered yet: Linux keeps no such date, and
  the nearest one is the inode change time the Dock's folders use (docs/specs/dock.md). Date Last
  Opened is the file system's access time (coarse under `relatime`, absent under `noatime`); Date Created is the birth
  time where the file system keeps one (statx), else unknown. Items without the key's value (no tag, no default
  application, an unknown date) come last in both directions; ties go by name. `FileLogic::SortKey`, `compareEntries`.
- **Group By** (View > Use Groups, Ctrl+Cmd+0, and Group By; the toolbar's Group By button; per folder): None, Name,
  Kind, Application, Date Last Opened, Date Modified, Date Created, Size, Tags. The rows are sorted group by group (the
  groups in their own order whatever the direction), then by Sort By. Groups (`FileLogic::groupOf`): Name by first letter
  (accents folded, "#" for digits and symbols, first); Kind by category from the MIME type and its ancestors (Applications,
  Archives, Documents, Folders, Images, Movies, Music, PDF Documents, Presentations, Spreadsheets, then Other); Application
  by the default application's name (folders first, Other last); dates newest first (Today, Yesterday, Previous 7 Days,
  Previous 30 Days, the months of this year, the years before; Unknown last); Size largest first (More than 1 GB, 100 MB
  to 1 GB, 1 MB to 100 MB, 100 KB to 1 MB, Less than 100 KB, Zero bytes; folders last); Tags by the first tag (colours in
  palette order, then the others; No Tags last). Shown in the icon and list views; the column view and the gallery do
  not group. The list view puts a header row above each group (`files.listGroupHeight`, estimate). The icon view shows
  each group as one row under its header, scrolled sideways by a horizontal wheel or swipe; Show All lays the group out in
  full, Show Less returns it to one row (`files.iconGroupHeight`, estimate). Keyboard: Left/Right walk the items across
  groups, Up/Down move a line or to the nearest item of the next group (`Nav.groupedIconMove`); the view scrolls as
  little as it takes to show the item (down the page, then along its line; a first line comes with its header). The
  sections are placed from the group sizes (`Nav.groupedIconTops`, `groupedIconCell`, `groupedIconCells`), so the band and
  the keyboard menu work from the same numbers; a section keeps its cells and its sideways scroll while the folder
  changes or is sorted again, and only the cells near the view are made (a group of thousands shown in full included).
  A section far from the view is an empty item of its height: its header, the DelegateModel of its rows and its views are
  made while it is near the view (and the view has a cell width), so a folder grouped by name into thousands of first
  letters does not pay one DelegateModel per group on every change of the listing. Measured offscreen (software scene
  graph, 5,000 items, `tests/unit/tst_filesgrouped.qml` checks the behaviour): 2,500 groups made in 7.5 s and 4.7 ms per
  changed row before, 1.1 s and 0.3 ms now; 27 groups of 185 made 1,908 cells (4.6 s) when the view was made before it
  had its size, 168 cells (0.4 s) now; the flat grid of the same folder 0.5 s. Not measured nested or on the reference
  hardware (L2). Every view reuses its cells (`reuseItems`: the icon grid and its sections' lines and grids, the list,
  the columns, the gallery's pages and strip): a cell scrolled out goes to the view's pool and comes back for a row
  scrolled in, so a fast scroll through a large folder makes no new cell once the pool holds a page. A cell put in the
  pool drops its row's thumbnail request, ends a rename it showed (canceled, as any field taken out of the view), a band
  started on it and a click's pending collapse; taken again, it asks its new row's thumbnail once (a cell asks nothing
  before it is complete: each cell used to ask row 0's thumbnail too while its roles were set). `tests/unit/
  tst_filesreuse.qml` scrolls 3,000 items a page at a time and checks the reuse, the names, thumbnails and requests,
  and the rename. An
  icon cell takes drops on its icon and name, like clicks; elsewhere a drop goes to the shown folder. Groups are cached
  per item and dropped item by item when an item changes, goes or is renamed (KIO reports each type it finds); at
  midnight (or the first grouping after it) the date groups are made again.
- **Large folders** (R-6.13.12): a folder of 50,000 items is at rest in less than a second in the audit's bench. KIO hands a folder
  over in batches of a few hundred items, in no order; the view draws its rows again each time the list changes. So the batches
  wait (`FolderModel::gather`) and the list is filled (`fill`) at the end of the listing, when nothing has come for 50 ms, or half a
  second after the first item that waits: the delay after which an empty view shows its wait (`files.loadingDelay`), so a folder
  being read never shows it. On a slow disk or a server the list then grows a few times a second; the wait gets longer (up to 2 s)
  when filling takes long. What changes later in a folder already read shows at once. From 256 items at once, among others already
  listed, the list is sorted once and not item by item. A sort of the whole list first makes each row's keys (its group, what it
  is sorted by, its name's collation key), compares those, and drops them after: nothing is kept per item for the next one.
  A list row makes the parts only a folder needs (chevron, drop ring, drop area, horizon line) for folders alone, its tag dots only
  for tags, and `ElidedText` looks for the control it labels only when it is cut. `tests/unit/files/tst_largefolder.cpp`,
  `tst_filesexpand.qml`.
- **Group By button** (FP-19): a 46.5 x 26 group after the view switcher (its plate nested `toolbar.buttonInset` inside), the
  groups glyph (two rules over three 5-pt squares, 18 x 17.5, rules 1.5, outlines 1) 8 from its left end and a chevron;
  its menu lists Group By, then Sort By. Disabled in the column view and the gallery. Tokens `files.group*`.
- **View switcher** (FP-18; docs/design-system.md section 12.9): a `ToolbarGroup` of four radio buttons, 128 x 26; the
  selected view shows its 28 x 22 plate, the group's divider stands between two views that are not selected; outlined glyphs
  (strokes 1.5): icons four 7-pt squares 1 apart, list three bullets of 2 with lines 13 x 1.25 every 5, columns a
  19.5 x 15 frame in three panes, gallery a 19 x 10.5 frame over five 2.75 x 2.5 cells. While the search field is open
  (Finder-Search), or where the whole switcher would leave the title less than its room (`files.toolbarTitleMinWidth`,
  estimate), it is one 46 x 26 pop-up button: the current view's glyph 10.5 from its left end, up and down chevrons, and
  View As as its menu. Tokens `toolbar.*`, the glyphs `files.view*`.
- **Rubber band** (FP-41): icon view (also grouped; from any point outside an item's icon and name, between icons
  included: an icon cell takes clicks on its icon and name only), list view (from the empty space or a row outside its
  icon and name; a click there selects the row), column view (from a column's empty space; the columns after it follow
  the new selection). Shift or Cmd add to the selection. The gallery has none (as in the Finder). A band whose press is
  taken ends there; so does a list band started on a row when that row scrolls out of the cached rows (about 20 rows
  away) while it runs.
- **Spring-loaded folders** (FP-42): a drag resting on a folder of the icon, list or column view, or on a sidebar place,
  opens it in the tab after `files.springDelay`; meanwhile the horizon line fills under the target, from empty to full over the
  delay (owner decision Q-53, docs/design-system.md sections 12.19 and 12.22: Grassfield.Ui's `HorizonProgress` `waiting`, bound to
  `BrowserTab.springWaiting` and `springTarget`): along the bottom of a list row under its name, of a column entry, of a sidebar
  place, of an icon's plate; a still full line under Reduce Motion. When a drag Files started ends without a drop (released outside the
  windows, cancelled), the tab goes back to where it was; a drop or the user's own navigation keeps it. A drag from
  another application springs too; when it leaves the window (or is cancelled over it) the window's tabs go back, and a
  drop on the window keeps them where they are, whichever view took it (`FilesApp.outsideDragEnded`). The folder opened under a resting pointer becomes the drop target at once
  (`FilesApp.refreshDrag` sends the last drag move again), so a release without moving drops into it. Space does not open
  at once: Qt's platform drag takes every key press. While a drag Files started from a view runs, the tab keeps that view
  (`BrowserTab.dragView`, `Nav.shownView`): a folder sprung open in another view of its own (or a search ending) shows in
  the dragging view until the drag ends, then in its own. Qt Quick's drag uses the item that started it after its nested
  event loop returns, so destroying the view under it would be a use-after-free (`tst_filesnav.qml` for the choice,
  `tst_filesbrowser.qml` on a real tab).
- **Drop modifiers** (FP-66, ⌘ as Ctrl, `FileLogic::dropAction`): a plain drop moves within a volume and copies across
  volumes, Option (Alt) copies, Cmd (Ctrl) moves, Cmd+Option makes a symbolic link in the target (`KIO::link`, part of
  Undo). Drags offer copy and move only: Wayland's drag and drop has no link action, so Files makes the link itself.
- **Recents** (FP-46, decision F-5): first in the sidebar without a header, Go > Recents (Shift+Cmd+F); the local
  regular files listed in `recently-used.xbel`, newest first, at most 500, read on a thread of their own and again when
  the file changes (watched with its folder, a burst read once). Sorted by Date Last Opened, newest first, until arranged
  otherwise; the time is the latest the list records for the file. The list is read only when it is a regular file of at
  most 32 MiB, bounded and to its end (`Recents::readList`: a FIFO, a device or a link to one is never opened). Read only:
  a drop there is refused (the background, its path segment and its sidebar row take no drag, as in the Finder). A recent file
  renamed or moved while a Recents view is open keeps its place under the new path (`Recents::noteRenamed`, for the
  session; an entry used after the rename is the new file at the old path); to the Trash it leaves the list.
- **Glance and Redo**: Cmd+Y opens Glance like Space (Finder's Quick Look shortcut); Redo is Shift+Cmd+Z only, as in
  the Finder (Ctrl+Y was a second Redo).
- **Bars** (FP-23, decision F-11): View > Show Path Bar (Alt+Cmd+P), Show Status Bar (Cmd+/), Hide Sidebar (Ctrl+Cmd+S, the
  lights move into the toolbar); `view/pathBar`, `view/statusBar` (off), `view/sidebar` (on). Until Files has a progress
  window (FP-68) the status bar also shows while a job runs or a notice is up. A selection says its number and what it
  weighs (R-6.13.8), there and in the preview pane (`FolderModel::selectedSizeText`: files only, "4.2 MB without the
  folders" when some are selected with them, nothing when no size is known). Hide Toolbar is not offered: the toolbar
  holds the window controls when the sidebar is hidden.
- **Return and Cmd+O** (FP-43, decision F-4): Return renames the selected item, Cmd+O and Cmd+Down open.
- The list view keeps its column widths and scrolls sideways (the header with it) when it is narrower than its columns
  (a narrow window, the preview pane).

## Settings
Files > Settings (E2.5; `qml/FilesSettings.qml`; FP-27, FP-31; cahier R-6.13.4, R-6.13.7, R-6.13.10): Ctrl+, in a browser window, File > Settings… in
the global menu, "Files Settings…" at the end of the … menu. One window for all of Files, over the browser that asked for it; asked from
another browser, it goes there. Each choice applies at once, to every window, without a button; Ctrl+W and Esc close it.
| Choice | Values (the default first) | Key |
|---|---|---|
| When Files starts, open | The Windows of Last Time (ADR-0086 B), A New Window | `windows/restore` |
| New windows and tabs open in | Home, Recents, Desktop, Documents, Downloads, Pictures, Music, Videos; the folder shown in the browser; the one chosen before | `windows/newWindow` (an address; absent: the home folder) |
| The search field looks in | Home, The Folder Shown (`BrowserTab.startScope`: a folder of this computer other than the home folder; the scope bar changes it for one search) | `search/inFolder` |
| Ask before a file's extension changes | on, off | `rename/warnExtension` |
| Show what changed in a Git project (when Git is there) | on, off | `git/shown` |
| Delete what has been in the Trash for more than 30 days | off, on | `trash/removeOld`; `trash/lastLook` (the last day it was done) |
| Sidebar | the places Files lists itself, each shown or not: Recents, Home, Applications, the user's folders that exist, Computer, Network, Trash | `sidebar/hidden` |
- With "A New Window" the windows of last time are not kept at all: the list on the disk is emptied when the choice is made.
- **An extension that changes** (`FileLogic::extensionChange`): renaming one file asks when its known extension goes, or becomes another
  one: "Change the Extension from “.txt” to “.md”?", with "Keep “.txt”" by default (Return, Esc: the new name, with the extension it had) and
  "Use “.md”". Nothing is asked for a folder, for the same extension in other letters (JPG, jpg), for another name of the same kind (jpg,
  jpeg), nor for a file without a known extension. Renaming several items never touches their extension.
- **The Trash after 30 days** (`src/trashage.h`; R-6.13.7): once a day while Files runs (20 s after its start, then when the day changes), what was
  trashed more than 30 days ago is deleted for good, on every volume that has a trash. Before the choice is kept, what is that old now is
  counted: with any, "Delete 3 Items from the Trash?" asks, Cancel by default, and Cancel leaves the choice off. An item without a day of
  deletion that can be read, or with one still to come, is never deleted. One that cannot be deleted keeps no other and is said in a banner;
  the number deleted is said in the status bar. Files closed deletes nothing: no service does it. KIO's own limit (`ktrashrc`) stays as
  the person set it: it only looks when something is trashed. A dev session has no such row and deletes nothing (ADR-0011).
- A place taken out of the sidebar here is the same as one taken out with its menu (decision F-17), and comes back here or with File > Add to
  Sidebar; the Open and Save panels have the same sidebar. The volumes are not in the list: they say what is plugged in, and Eject is there. Tags have their own menu.
- Not here: how a folder looks (View Options, Ctrl+J), the bars and the hidden files (View).

## What a file says of itself

The card and the preview pane show what the file carries (R-6.13.5, ADR-0087). The pane keeps the rows marked + for Show More; the card has them all.

| File | Rows |
|---|---|
| Photo (Exif in JPEG, PNG, WebP, HEIF, AVIF, TIFF and the raw formats built on it) | Taken, Camera, Lens +, Exposure + ("1/250 s · f/2.8 · ISO 400 · 50 mm") |
| Film | Dimensions (as it is shown, turned), Duration, Title, Artist, Album |
| Song | Duration, Title, Artist, Album |
| PDF | Pages, Title +, Author + |

- Read by one reader for the application (`FactsReader`, `FilesApp::factsOf`), away from the interface (R-6.13.12): the rows come when they are known,
  and `factsRevision` says so. Answers are kept for the state of the file that was listed (its date and size), 256 at most. A file that changes
  keeps its rows until it is read again.
- A photo is read by Files, on a thread: 4 MiB at most, no pixel decoded (`FileFacts::ofPicture`). A film or a song is read by `ffprobe`, a PDF by
  `grassfield-pdf-facts`, each inside bubblewrap with the file alone: no other file, no network, nowhere to write, 256 MiB, 8 s
  (`FileFacts::command`, `apps/confine.h`; R-6.13.6). One at a time, the item shown last first, 150 ms after the selection has stopped.
- Only a regular file of a local disk (`ImageSize::check`). A playlist is not read: it names other files. Without bubblewrap, or for a file that says
  nothing, the rows are not there.
- The date a photo was taken is its camera's: a clock without a time zone.
- Not done: these facts as columns or orders of the list (each row would start a program); pictures whose Exif is elsewhere (Canon CR3, Fujifilm RAF).
- In a development session `GRASSFIELD_PDF_FACTS` names the program that reads PDFs.

## Widths

R-6.13.9, R-6.13.10 (audit of 2026-12-25, E2.9; FP-35). The person sets the width of the sidebar, of the preview pane and of each column of the
column view by their edge (`PaneEdge.qml`).

- **The pointer**: a drag moves the edge, with the two-way cursor; a double-click gives the usual width back (the sidebar's: what its places' names ask
  for), or fits a column to the names in view.
  The grip (`files.paneEdgeGrip`) lies on one side of the edge, away from the scroll bar.
- **The keyboard**: the edge is a stop of Tab, after what it belongs to (in the column view: the edge of the column the keyboard works in). Left and Right
  move it by `files.paneEdgeStep`, Return does what the double-click does, Escape goes back to the files. A screen reader has it as a slider: "Width of the
  sidebar", with its value.
- **What is kept**: one width for the sidebar and one for the preview, for every window (`view/sidebarWidth`, `view/previewWidth` in
  `Grassfield/Files`), the preview's in the four views alike. A column keeps the width of its folder (`columnWidth` in `files-views.json`); "Use as Default" in
  View Options gives the shown folder's to the folders without their own. The widths are written when the edge is let go.
- **Bounds**: the sidebar from `files.sidebarMinWidth` until the rest of the window has the room it has in the smallest one, or to the width of its
  places' names; the preview from
  `files.previewPaneMinWidth` until the view has `files.viewMinWidth`; a column from `files.columnMinWidth` to the view's own width. In a window
  too narrow for a chosen width, the pane is narrower for that time and the choice is kept.
- The Open and Save panels keep the usual sidebar.

## Transfers

R-6.13.3, R-6.13.9, R-6.13.12 (audit of 2026-12-25, E3.2; FP-68). A transfer is a copy or a move the person started: Paste, Move Item Here, a drop, Duplicate, and Copy or
Move to the other folder. Its window (`ProgressWindow.qml`) shows it once it has run for `files.progressShowDelay`, and **View > Show Transfers** (also in the menu of
a folder's background while one runs) brings back the window when it was closed. The Trash, Compress and the rest are shown there too, without what follows: they are
short, or KIO can't stop them for a moment.

- **What it says**: what goes where and how many of the items are done, then the amounts, the speed and the time left: an average of the time the
  transfer ran (none in its first seconds, and none for the time it was paused or waited).
- **Pause and Resume**, for each transfer, also in the menu bar's In Progress item. KIO stops between two files, not in the middle of one: the file it had begun is copied to its end
  (measured: 3 GB written after the pause, for one file of 3 GB; nothing more once the file is done). So the line says "Paused after the current file". A question
  that a paused transfer has asked can be answered; the answer is given to it when it goes on.
- **One at a time**: a box under the list, shown when there are two transfers or more, off until it is chosen and then kept (`transfers/oneAtATime` in `Grassfield/Files`). The first one runs, the others
  wait for their turn. **Move Up** changes their order, **Start Now** gives one the first place, and a paused one gives its turn to the next (`transferqueue.h`). A
  transfer that waits for an answer keeps its turn.
- **The report**: a window that goes by itself says that everything went. When items were left where they were (Skip, for one or for all), a line stays: how many,
  what went, and a list to open with the name of each one and why (its name was taken, or it failed: `OperationError::shortReason`; the first 1000). Return, or a double
  click, shows the item in its folder. The browser window says it too (in its status bar, for a moment) when the window of the transfers is not in front. The report stays until it is closed, with its button or with the window. A transfer that the person stopped has none.
- **Skip for all** (`kioprompts.cpp`): KIO's own Skip All skips without a word, and one answer covers what is in the way and what fails. Files keeps the answer
  and gives it to each question itself: each item has its line in the report, and Skip for all the items whose name is taken does not hide a file that can't be read, which is
  still asked about.
- **No window, no pause**: when the last window of Files closes, a paused transfer goes on. Files would else stay in the session, unseen, for a copy that never
  ends. A transfer paused from the menu bar opens the window.

## Renaming several items

R-6.13.3, R-6.13.7, R-6.13.9 (audit of 2026-12-25, E3.3; FP-57). Rename (F2), with two items or more selected, opens a sheet (`RenameSheet.qml`).

- It opens on Format, a name and a number, then on the kind used last (`rename/mode`), with the keyboard in the field that kind asks first. A number alone is no
  name: Rename waits for the text the items share.
- **Every name is seen before it is given**: a list under the options shows each name and the one it gets, at every letter typed. An item whose new name can't be used
  has a sign, and the line under the list says why: a name that is not allowed, one that two items would share, one already taken in the folder. Rename waits until
  nothing is wrong. That line also says how many names change, and that a file with another extension may open with another application.
- **Replace Text**: in the name, the extension or both; with or without the case; as a text or as a **regular expression** (Perl's, with `\1` for what the first
  parentheses found). One that isn't complete says where it goes wrong and changes nothing. One that would look for too long is given up after 100 000 steps
  (`RenameLogic::kMatchSteps`) and says so: the window never waits for it.
- **Add Text**: before or after the name.
- **Format**: a text with an index, a counter, today's date, or the **date taken** of each picture (`2026-08-14 09.05.01`, a form that sorts as time goes; an index for
  those of the same second). The dates are read once, on a worker, with the reader of the card (section "What a file says of itself"). An item that doesn't say
  when it was taken gets the date of its last change, and the line says how many do.
- **Change Case**: all small, all capitals, each word, the first letter; in the name, the extension or both. An apostrophe is inside a word ("L’été").
- **An item can take the name another one leaves** ("Photo 1, Photo 2" numbered from 2, or two names exchanged): the renames go in the order that frees the names, and
  an exchange passes through a hidden name of its own (`RenameLogic::inOrder`). All of them or none, one step of Undo. On a server each item is renamed by itself,
  so this is refused there, and said.

## Two folders

R-6.13.13, R-6.13.9 (audit of 2026-12-25, E3.1; decision Q-70). One window shows two folders face to face. One folder stays the default form.

- **The form**: the two folders are two **tabs** shown together, a line between them. Nothing is new to learn: each keeps its own view, order, history and
  search, and the bar of the tabs names them both, in their order. There is no second toolbar, sidebar or title: they all speak of the folder that has the
  keyboard, the **current tab**. The other one is said by its tab, which keeps its outline without the fill, and by its selection, drawn as in a window that is
  not the key one. A search's scopes stay in place while the other folder has the keyboard, so that nothing moves under the pointer.
- **View > Two Folders (F3)** shows the current folder a second time beside itself, in a new tab that gets the keyboard: go elsewhere with it, and the first
  folder is still there with its selection. F3 again leaves the folder with the keyboard alone and closes the other one (File > Reopen Closed Tab brings it back).
- **Any two tabs**: a tab's menu > Show Beside the Current Tab. F3 then hides the second folder and closes nothing. A third tab shown hides them both; one of
  the two shown again brings both back. A tab closed or moved to another window leaves the other one alone.
- **From one to the other**: a click in the other folder, whatever it does there, or **F6** (Go > Other Folder), or Tab.
- **Between them**: Copy to and Move to, in the item menu with the other folder's name and in Edit, with **Shift+F5** and **Shift+F6**. The items go straight in, the
  clipboard keeps what it holds, and the keyboard stays: the new items are selected in the other folder. The checks, the questions and the one Undo step are
  those of Paste and of Move Item Here. Items that are already there, or a folder that can't be written in, are said. Dragging works as between two windows.
- **Open Beside**, in a folder's menu, a sidebar folder's menu and File: in the other folder, or in a new one beside when there is none.
- **The line** moves as the other widths do (section "Widths"): a drag, Left and Right with the keyboard, a double-click for two halves. Each folder keeps at
  least `files.twoFoldersMinWidth`. What is kept is the share of the left one, for every window (`view/leftFolderShare`).
- **The preview pane** has no room beside two folders: it is hidden meanwhile and its choice is kept. The selection card shows the same (View > Show Selection
  Card), and Files says so when the preview is asked for with its key. The column view keeps its preview column.
- **At the next start** the window comes back with its two folders (`facing` in `files-windows.json`).
- The Open and Save panels show one folder.

## Comparing two folders

R-6.13.13, R-6.13.12, R-6.13.7, R-6.13.9 (audit of 2026-12-25, E3.8). What is missing or older in one of two folders, whatever they hold, on this computer,
on a disk, on a phone or on a server.

- **View > Compare Folders… (Shift+F3)** compares the two folders shown face to face, or the two folders selected, which have it in their item menu too.
  Two that are the same, one inside the other, and lists that are not folders (Trash, Recents, Applications, a search) are refused with a sentence.
- **A window** (`CompareWindow.qml`, `src/foldercompare.h`) lists the items that are not the same: the item, the folder it is in, then what each folder has of
  it: its date and size, with **Newer** before the newer one's, or "Not there". No colour says it alone (R-6.13.14). Comparing changes nothing.
- **What is the same**: the same size, and dates at most 2 seconds apart (FAT counts in steps of two). A name written in another Unicode form (NFC, NFD: a disk
  written elsewhere) is the same name. A link is compared by where it points and never followed. A folder that only one has is one row, with how many items
  it holds and what they weigh. The trash at the top of a disk is left out; hidden items are not.
- **What can't be read is said**, and nothing of what it holds is called missing: a folder that one of them could not list is a row of its own.
- **Read files of the same size** reads both and compares every byte: the same ones are the same whatever their dates, and two of one size and one date that
  hold something else are seen. Only between folders of this computer: from a server, it would be a download of everything.
- **Show**: the differences, only what one of them has, what is newer in one, what is different, or all; each with its number.
- **Keys**: the arrows, Page Up, Page Down, Home, End; Return shows the item in its folders, face to face when both have it; Space glances at both; Esc closes.
- **It never holds the window** (R-6.13.12): both folders are listed together by KIO, then compared on a worker; the horizon line and the sentence at the foot say
  how far it is, and closing the window stops it. More than 200,000 items in one of the folders is refused, not cut short: the rest would be called missing.

## Synchronising two folders

R-6.13.3, R-6.13.7, R-6.13.8, R-6.13.9, R-6.13.12 (audit of 2026-12-25, E3.8). The window that compares two folders also brings them together. It starts at **Only compare**.

- **What they should become** is one choice: **Bring both up to date** (what is missing is copied, the older one is replaced; nothing is removed, and what differs without
  one being newer is left to the person), **Make the right one like the left one**, or the other way. The last two leave what only the other folder has, unless
  **Also remove what only “…” has** is on: it never is by itself.
- **Each row says what happens to it**, between the two folders: an arrow to the one that gets the item, a bin where it is removed, a dash when it is left alone, with its
  sentence in the tooltip and for a screen reader ("Replaced in “Backup”"). A click goes from one to the next; **Left** and **Right** move it towards a folder: the
  folder that gets it, even when what it gets is nothing.
- **Before anything is done**, the foot of the window says how many items are copied, replaced and removed, and what they weigh. When something is replaced or removed, a
  sheet says how many in which folder, how many of them are newer than what replaces them, and whether they can come back.
- **Nothing is lost** (R-6.13.7): on this computer, what is replaced or removed goes to the Trash first. One Undo brings both folders back as they were: the copies go to
  the Trash, what was there comes back. Where there is no Trash, on a server or on a phone, the sheet says that this can't be undone, and what changes there has no
  Undo step, not even its copies, which others may have changed since. There a file is written over in one go, never removed first.
- **It is a transfer** (`src/foldersync.h`): in the window of the transfers and in the menu bar, with its progress, Pause and Stop; it goes on when the window is closed,
  and what could not be copied is in its report. A name taken since the comparison is asked about, as in any copy. It stops at the first failure, and what was done
  until then can be undone. The copies come first, what is only removed goes last. Copies from a server get their download mark as others do.
- Then the folders are compared again: what is left is what was not done.
- What could not be read is never touched, and a row that can't be decided has no sign.
- A disk or a server that does not keep the dates it is given makes every copy the newer one: the next comparison says so.

## Finding duplicates

R-6.13.3, R-6.13.7, R-6.13.8, R-6.13.9, R-6.13.12 (audit of 2026-12-25, E3.8). **View > Find Duplicates…** looks in the selected folders, or in the folder shown, and in all they
hold; a selected folder also has it in its **Quick Actions**. A window lists the files that hold the same, group after group, the heaviest copies first: how many they are and
what each weighs, then each file with the folder it is in and its date.

- **The same** is every byte, whatever the names and the dates: files of one size, then of one beginning (64 KB), then read whole and compared by their digest (BLAKE2b,
  256 bits). A file that changes while it is read is left out.
- **What is looked at** (`src/duplicatelogic.h`): the files of this computer's disks, not what is on a server, even mounted: it would be a download of everything. Not the empty files, not
  the hidden ones nor what a hidden folder holds (a program looks for its own files where it put them), not through links. A file with several names (hard links) is
  one file: removing one of its names frees nothing.
- **One of each group always stays.** Each file has a box: ticked, it goes to the Trash. Nothing is ticked at first; **Tick all but the oldest of each** or **the newest**
  ticks the others (by the modification date, then the shortest path). The last one that is not ticked can't be: its box is dimmed, and says so.
- **Move to Trash** looks at the files again first: one that changed since it was read stays, and so do all those of a group whose kept file changed or went away (R-6.13.7).
  The window says how many. It is one Undo step, as any move to the Trash. The weights are what the files weigh: on a disk where copies share their blocks (btrfs), or until
  the Trash is emptied, less is freed.
- **What couldn't be read is counted** at the top of the window.
- **Keys**: the arrows, Page Up, Page Down, Home, End; Return shows the file in its folder; Space glances at the group; Delete ticks the file or no longer; Esc closes.
- **It never holds the window** (R-6.13.12): the walk and the reading are on a worker, the horizon line and the sentence at the foot say how far they are, and closing the window
  stops them. More than 500,000 files are refused: it is said, and to look in the folders inside.

## Quick actions

What can be done to the selected items without opening them, pictures most of all (`BrowserTab.quickActions`, one list for its three places): the strip under the preview
pane (the first action, then More…), the item menu's **Quick Actions** and File > Quick Actions. A picture could only be turned from the pane, so not at
all with the pane hidden, nor by someone who reads the menus (R-6.13.9). They are there when every selected item can take them, and nowhere in an Open
or Save panel, the Trash or Applications.

- **Rotate Left, Rotate Right** (JPEG, PNG, BMP): how a file is turned is in "Preview pane".
- **Undo** (R-6.13.7): a rotation is one step whatever the number of pictures. The way back is the other quarter, on the same thread: a JPEG gets its old
  orientation back, a PNG or a BMP every pixel. Undo and Redo wait while pictures are being turned. A picture that is gone or can't be turned back is
  named, and leaves the command, so that it does not stand before the commands made earlier.
- **Convert or Resize…** (every kind of picture Qt's plugins read, HEIC with libheif installed; not SVG, a drawing that may name other files): copies
  beside the originals, which are never written. A sheet asks for the format (JPEG, PNG, WebP) and the size: the same, or no side longer than 2560, 1600
  or 800 pixels; a smaller picture keeps its size. It shows the name the first copy gets, and says that the copies don't tell where or when a photo was
  taken: no Exif and no text of the original is carried, only its pixels, upright, in eight bits for each colour, and its colour space. JPEG has no transparency: white shows through.
- **Annotate a Copy** (one picture, when the editor of Capture is installed): a PNG copy beside the picture, then that copy opens in the editor
  (`docs/specs/capture-suite.md` section 2.4), where it is cropped, drawn on, written on or turned; Done writes it. The original is never opened there, so
  nothing done in the editor can harm it. The copy is no longer than 8192 pixels, what the editor can hold. It is opened as Open With opens a file, with
  the same checks (`launchguard.h`).
- **Create PDF**: one file beside the first picture, a page for each, in the order of the view. A page has the shape of its picture and its longest side is
  297 mm, so that it prints on A4 without being cut. It is named after its picture, or "Pictures". A picture that can't be read is named, and no PDF is
  made: one that lacked a page would not say so.
- **How they are made** (`picturejob.h`, `picturecopy.h`; R-6.13.6, R-6.13.12): a job of the progress window, with Stop, on its own thread. The pictures are
  read and written by a child process of Files, one for each copy, with at most 3 GB of memory, 60 seconds and no other open file than the one it writes:
  a picture that breaks its reader costs no window. The file is made without a name, then takes the first one free ("Kribi.jpg", "Kribi 2.jpg"): nothing is
  replaced and nothing half made is seen. On a disk without unnamed files (FAT, exFAT) it has a hidden name meanwhile. Measured in the bench on a photo of
  48 million pixels: 0.6 s for a JPEG of the same size, 0.5 s for a PNG of 800 pixels, 5.5 s for a PNG and 5.6 s for a WebP of the same size.
- **Undo** puts the copies in the Trash and Redo takes them out of it, as for a duplicate or an archive (R-6.13.7). What a Stop, or one picture that can't
  be read, left made is a step too.

## Actions of your own

R-6.13.3, R-6.13.6, R-6.13.9 (audit of 2026-12-25, E3.4; ADR-0088). A program or a script in `~/.local/share/grassfield/actions` is an action: Quick Actions lists it after
those of Files, in the item menu, in the preview pane's strip and in File, for the items it takes.

- **File > Quick Actions > Open Actions Folder** is always there. It makes the folder, for the person alone, with a text that explains it and holds an example.
- **What a script says of itself**, in comments (`#` or `//`) of its first 4 KiB: `grassfield-name:` (and `grassfield-name[fr]:`), `grassfield-types:` (kinds of items, separated by commas: `image/*`,
  `application/pdf`, `inode/directory`) and `grassfield-items:` (`1`, `2+`, `1-5`). Without them, the action has its file's name and takes any item. Every selected item must be
  of one of the kinds. The list follows the folder.
- **The question**: before an action runs for the first time, and each time its program has changed, a sheet says its file and what it can do. Cancel is the
  default. The answer is kept on the file itself (`user.grassfield.approved`), for that file as it is.
- **Refused, with the reason**: a program that others can change (or whose folder they can), one that is not what its name says or is for another computer, too many items for one
  start (1 MiB of names).
- **What it gets**: the items by their whole path, as its arguments; the folder shown in `GRASSFIELD_FOLDER`; the home folder as its working folder; nothing to read.
- **While it runs** it has a line in the window of the transfers, with Stop: the program and what it started are asked to end, then ended after 3 seconds. A
  failure says the last five lines it wrote. What it did is not in Undo.
- **Not there** for items on a server, in the Trash or in Applications, nor in an Open or Save panel.

## Git

R-6.13.6, R-6.13.10, R-6.13.12, R-6.13.14 (audit of 2026-12-25, E3.7; ADR-0091). In a folder of a Git project, what changed since the last commit has a sign.

| Sign | Name | Which |
|---|---|---|
| Pencil | Modified; Changes Inside for a folder | changed, or changed again after it was added |
| Plus | New | Git doesn't follow it yet; a folder all of which is new, and what it holds |
| Check mark | Ready to Commit | all that changed in it is in the next commit |
| Warning triangle | In Conflict; Conflict Inside for a folder | both sides of a merge changed it |

- **Where**: at the end of the name's room in the list and the columns; on a small plate (`files.gitPlateSize`) at the top right corner of the icon in the icons and the
  gallery. In the colour of the text, never a colour of its own. The name of the sign is its tooltip, a part of what a screen reader says of the item, and the row Git of the card and
  of the preview pane. As committed, or ignored: no sign.
- **The project**: "Branch main, 3 changes" at the left of the status bar when it is shown, and on the row Git of the card of the folder shown.
- **When**: at once in a folder of a project that is shown already, else when Git has answered. Again after a change in the folder, a commit in a terminal, and when Files comes to the front
  (`GitWatch`: one question at a time for a project). A long project is asked less often.
- **Which folders**: those of a local disk. Not a server's, a search's, nor an Open or Save panel's.
- **Git runs in the sandbox** (`GitLogic::command`), the project to read only: a repository received can name programs that Git would run. Files changes nothing in it.
- **Files Settings > Git projects**: Show what changed (on). The group is there when Git and bubblewrap are.
- **Not said**: what the person's own filters would change (Git LFS, line endings set for the account). A project Git can't read in 15 seconds, or at all, is said in
  the status bar.

## Archives as folders

R-6.13.3, R-6.13.5, R-6.13.6 (audit of 2026-12-25, E3.5; ADR-0089). Opening an archive expands it next to itself (F-8). **Open as Folder**, in its menu and in File, shows what it holds
instead: its folders are gone through as any other, in every view, and nothing is written on the disk.

- **Files Settings > Archives**: opening an archive expands it (as delivered), or shows what it holds. The menu then offers the other one.
- **Read, never changed**: what would write in an archive is dimmed. Its items are copied or dragged to a folder. The path bar follows from the folder the archive
  is in; going up from its first folder comes back there, the archive selected.
- **Opening an item** opens a copy of it, read-only, in `~/.cache/grassfield/files-copies`, for the person alone; copies of more than a day go when Files starts. A
  program, or an archive in the archive, is not opened from there: Files says to copy it first.
- **An archive that came from the Internet** gives its mark to what is copied or opened out of it, as Expand does.
- **Looked at first** (`ArchiveFolder::look`), away from the interface: KIO's worker writes a compressed tar, unpacked, in the temporary folder. More than 2 GiB, or than there is
  room for, and it isn't opened. Nor is one under a password, nor a damaged one. Each time the view says which, and what to do.
- The kinds: zip, 7z, tar and its compressed forms, those Files expands.

## Archives: formats and passwords

R-6.13.3, R-6.13.9, R-6.13.10 (audit of 2026-12-25, E3.5; ADR-0029 as amended). Compress makes a zip at once, as before. **Compress As…**, after it in the item menu and in File, asks first:

- **A name**, the usual one proposed, and **a format**: zip, 7z, tar with Zstandard, gzip or xz. A name that is taken or that can't be one is said in the sheet, which stays. The format is
  the same the next time in this window.
- **A password**, for a zip only, typed twice. It hides what the files hold, not their names: the sheet says it, that some computers
  need an application to open such a zip, and that Files doesn't keep the password.

**Expand** asks for the password of an archive that has one, again if it isn't the one; Cancel leaves nothing behind. A 7z under a password, and a damaged archive, are
said in those words. An archive under a password is not opened as a folder: the view offers to expand it. A `.rar` never is (KIO has no
worker for it): Open expands it whatever the setting says, and Open as Folder is not offered.

## Phones

R-6.13.11, R-6.13.3 (audit of 2026-12-25, E3.6). A phone, a tablet or a player plugged in with its cable has its place among Locations, before Network, with its name and a
phone's symbol (a camera's for a camera that speaks as one); it goes when it is unplugged. A click opens it: its memories, then their folders, as any other folder, in every view.
Items are copied both ways, and Glance shows them (`docs/specs/preview.md`).

- **Which ones**: those `kio-extras` can open, by MTP (Android phones and tablets, players), or by AFC for the phones that speak it, which are listed only where the
  `usbmuxd` service is installed, an optional dependency of `grassfield-desktop` (ADR-0090).
- **Its name** is the one the person gave it once it has answered; before, its model. The title, the path bar and the sidebar say the same.
- **One that gives nothing** (locked, access to its files not allowed, unplugged while it is shown) is said in one sentence with what to do, and **Try Again**, which asks once more. The
  keyboard goes back to the view.
- **No Eject**: there is nothing to unmount. Nothing can be dropped on the place itself: at its top a phone has only its memories.
- **Files never waits for it** (R-6.13.12): a child process of Files asks Solid which ones are there (`grassfield-files --list-phones`, 20 seconds at most), at the start and when a
  device comes or goes; to learn a name Solid talks to the phone, and one that hangs holds it.
- **Not live**: a phone does not tell what changes on it. Refresh, or opening the folder again, lists it afresh.

**A server whose question is closed** (its password, whether it is the right one) says "The connection was cancelled." with Try Again. The view said that the folder was empty, and the
question came back every ten seconds, with the refresh of a server's folder: one that could not be opened is asked again by the person alone.

## New files

R-6.13.7, R-6.13.9 (audit of 2026-12-25, E2.10). New File, in the menu of a folder's background, the toolbar's Action menu and File, makes a file in the
folder shown (`FilesApp::newFile`) and opens its name for editing, its extension left out:

- **Text File**: an empty "untitled.txt".
- **The person's templates**: the files of their Templates folder (`XDG_TEMPLATES_DIR` of `user-dirs.dirs`, else `~/Templates`), by name, numbers in their
  order, without their extension unless another one has the same name; at most 100. Hidden and backup files, desktop entries and folders are left out.
  The new file is a copy of the template, never a link to it; a template that is a link gives a copy of the file it leads to.
- **Open Templates Folder** makes the folder when it is missing and shows it: a file put there is in the menu at once. The entry is left out where
  `user-dirs.dirs` gives the home folder itself, the way of saying that there is none.

A name that is taken gets a number ("untitled 2.txt"); nothing is replaced, even a file that took the name meanwhile. One Undo moves the file to the Trash,
with what was written in it since, and Redo brings it back; where there is no Trash (a server, a disk in memory) Files says so and the file stays. The Templates folder is read off the GUI thread when Files starts and when it changes, and never
when a part of its path is not on a disk of this computer (`src/templates.cpp`).

**Open in New Window**, beside Open in New Tab: for one folder in the item menu and in File, and for a folder of the sidebar's Favorites.

## The card's name

One item's card has a **Name** field, extension included (R-6.13.9: the name can be changed where the item is described). Tab into it selects the name
without its extension.

- A name is given on purpose, as in the views: Return, or the keyboard going to another control of the card. Esc puts the name back; a window that is
  left keeps what is typed, a card that closes or turns to another item gives it up.
- The same checks as in the views: a taken or impossible name stays in the field with the reason under it (R-6.13.3), a new extension is asked about when
  the setting says so (`ExtensionSheet.qml`, one question for the views and the card). Undo takes it back.
- An item of a read-only folder or of the Trash shows the field read-only with the reason. No field for an application, nor for the folder a window
  shows, which is not renamed from inside.
- **A card goes with its item**: renamed or moved by Files, by Undo or by another application of KIO's, or in a folder that was, its card shows the new
  name and place and acts on them (`FilesApp::itemsMoved`, `infoAfterMove`). It used to keep the old name, and its tags and permissions failed.

## Taking ownership

R-6.13.3, R-6.13.6, R-6.13.7, R-6.13.9, R-6.13.12 (audit of 2026-12-25, E3.9; ADR-0092 has the reasons and the limits). The card of an item that belongs to someone else says so beside its
padlock, and has **Take Ownership…** (fr « Devenir propriétaire… »). So has the card of a folder of the person's when something directly in it is someone else's: a build that `sudo` left there.

- **One thing only**: the owner and the group become the person's. Permissions stay, and are then changed as those of any item of theirs. Nothing is given to someone else.
- **Where**: in the person's home folder, on a disk under `/run/media/<name>`, and in the folders of `/media`, `/mnt` and `/srv`. Elsewhere there is no button. The real place counts, not
  the path followed.
- **The sheet** says whose the item is, where it really is, that the system asks for an administrator and that Undo can't give it back. For a folder, **And everything in it** is a
  box, not ticked at first; ticked, Files counts what changes owner. It also says when anyone can write in the folder, and when the person's group has other members.
- **Refused in the sheet, with the reason**: a link, a device; an item that has other names (hard links); the home folder of anyone, a folder that holds one, or what is in someone else's; the system's folders, this
  computer's or those of a system on another disk (but for what is in its `home`), and the folders above them; what the system is using (swap, a disk image); an item with access
  rules that the card can't show (ACL); a disk that keeps no owners, or read-only. With everything in it, the first item inside that meets one of these stops it and is named, and so do
  another disk mounted inside and a folder that can't be looked into, which is to be taken first, alone.
- **The system asks**, not Files: the question is polkit's, for its own rules to answer. Files gives it the very item that the sheet showed, whatever takes its name meanwhile, and looks at
  everything once more just before. When something changed since, nothing is asked.
- **Then the card says what is**: the new owner, and what can now be done with the item; or, under the button, that nothing was changed (the question was put away, or the system
  refused), or that a part could not be. When the card is closed by then, the window says it. One change at a time, the sheet says so; it goes on when the window closes, and a card that followed its item meanwhile is told where it is.
- A file whose setuid or setgid bit slept loses it: it would run with the rights of its new owner's group.
- **A development session** asks nobody: there is no button unless `GRASSFIELD_FILES_PKEXEC` names a program to stand in (ADR-0019).

## Selection card

**Show Selection Card** (View menu and the ••• menu, Ctrl+Alt+I; fr « Afficher la fiche de la sélection ») opens one card that shows what is
selected in its window and changes with it: one item, several (their shared card), or the folder when nothing is selected.

- One for each browser window: it follows the tabs and folders of that window, stands with it and closes with it. The same command, or Ctrl+Alt+I in the
  card, closes it. The cards of Show Card (Ctrl+I) stay on their item.
- The card turns once the selection has rested for `files.cardFollowDelay`, at the same place of its page, so a row can be compared from item to item.
  The size of a folder that is left is no longer measured (`FilesApp::stopMeasuring`).
- A comment being typed is written before the card turns; one that can't be written keeps the card where it is (R-6.13.7), and so does a question.
- Opened, it gives the keyboard back to the browser window: the arrows go on through the list.

## Comments

One item's card (Show Card, Ctrl+I) has a **Comment** field under its tags: what the person writes about the item (R-6.13.10). It is kept in
the extended attribute `user.xdg.comment`, UTF-8, which other file managers read and write, so it goes with the item when it is
moved, copied, or trashed and put back.

- The field (`CardComment.qml` on the toolkit's `TextArea`) grows from `files.cardCommentHeight` to `files.cardCommentMaxHeight`, then
  scrolls. What was typed is kept when the keyboard leaves the field, with Ctrl+Return, and when the card closes. Esc puts back what the item has;
  a second Esc closes the card. The spaces and blank lines at both ends go; a blank comment is none.
- One that can't be written (too long for the volume: ext4 keeps 4 KiB with the tags; a disk that answers no) is said, and the text stays in the
  field. A read-only item, a link or a volume without attributes shows the field read-only with the reason. Items on a server or in the
  Trash have no field: the tags' line already says why. The card of several items has none either.
- The keyboard goes through the whole card, the tags' discs included, and the card scrolls to the control it reaches (`PageFlick.qml`, the
  settings' too; R-6.13.9).
- The list view has a **Comment** column (on one line; `CommentRole`), Sort By has **Comment** (items without one last, both ways), and the
  preview pane shows it. It is read only for a view that shows or sorts by it, from a local disk only (audit F2), like the tags.
- **Undo** (Ctrl+Z) covers a comment and a tag put on or taken off, one step for all the items of one action (`BatchOps::Step::Kind::Attribute`):
  each attribute goes back to its exact bytes, all or none, and only when it is still what Files wrote. One that another application changed since
  is said and left as it is.
- Not done: finding items by their comment.

## Folder colours and Customize Folder (owner request 2026-10-19; macOS 26 model)
macOS 26 colours folders (System Settings > Appearance > Folder Color: the accent or a colour) and "Customize Folder…" gives one folder its own colour and an optional symbol or emoji drawn on it; a folder follows the global colour until it has its own. Grassfield copies that model.
- **Global**: `icons.folderColor` (`theme` = the icon theme's own folder colour, the default; `accent`; `#rrggbb`), Settings > Appearance > Folder colour (Theme, Accent, eight swatches). Applies live to every folder icon Grassfield draws: Files (icon, list, column and gallery views, the column preview, Get Info) the desktop, and the folders kept in the Dock (`folderThemed` in `Dock.qml`). Search file rows use one generic document icon: there is nothing to colour there.
- **Per folder**: context menu "Customize Folder…" (fr « Personnaliser le dossier… »; also File menu, and a button in Get Info), a window with a live preview, Colour (Default = follow the global colour, Accent, the seven tag colours, or a typed `#rrggbb`), Symbol (30 suggestions, or any typed or pasted emoji or symbol; the field holds one grapheme cluster at all times, so the preview is what Done saves), Reset, Cancel, Done. Keyboard: Tab walks colour swatches, hex field, symbol grid (the focus ring is on the chosen symbol, else the first, as soon as it has the focus; arrows move it, Return/Space chooses, Delete clears), symbol field, Reset, Cancel, Done; Esc and Ctrl+W cancel, Return in the window applies. Several folders can be customised at once (the window starts from the first one). A folder's own colour wins over the global one; `theme` as the own colour keeps the theme's colour while a global colour is set.
- **Rendering** (`ui/Grassfield/Ui/FolderIcon.qml`, `FolderEffect.qml`, `FolderStyle.js`; separate from the icon modes of ADR-0014): a `TintedIcon` (mode unchanged) recoloured by one `MultiEffect` layer in default mode and, in an icon mode, by the icon shader itself on the artwork only (the system plate and its rim are not recoloured), with the same arithmetic (colorization 1: the luminance of the theme's folder, flap and shading, mapped onto the colour, alpha kept; tokens `folderIcon*`). No layer or effect exists for a folder without a colour (no extra cost). The colour step runs after the mode step, so Dark/Clear/Tinted still apply; in Tinted mode the folder colour wins for folders that have one, because the shader recolours the already tinted artwork (the plate and its rim keep the tint). A folder in a selected, focused row (an accent fill: Files list and column views) is drawn with `overAccent`, like every icon over an accent fill. The symbol is a `Text` over the effect inside a clipped box the size of the icon (a hostile value cannot draw outside it). Emoji are drawn opaque in their own colours (no alpha, no recolour; with an emoji font without colour glyphs the text fallback uses the shade below). A plain symbol is an engraved shade of the plate under it (macOS 26 model, `FolderStyle.glyphShade`): the plate's colour (the folder colour, or the theme's own folder colour) darkened in its hue (HSL lightness) until it reaches `folderIcon.glyphMinContrast` (3.0, gate A2 icons) plus `glyphContrastMargin` against the plate, with a 1 px light edge under it (`glyphHighlight`); a plate too dark for a darker symbol (black, very dark colours) gets a lightened shade instead. **The plate is computed from the raw icon, never grabbed from the visible one** (`FolderPlate`, `FolderStyle`; first a pass that grabbed the visible icon once per colour, size and mode, one 150 to 200 ms frame each time, so symbols popped in late and the "one frame" this spec claimed was false). A plate is a function of (icon file, size bucket, icon mode, mode tint, appearance, folder colour), and Qt's MultiEffect is arithmetic: the compiled shader's source says, on premultiplied colour c with alpha a, `c = (c - 0.5a)(1 + contrast) + 0.5a`, `c += brightness a`, `gray = dot(c, (0.299, 0.587, 0.114))`, `c = tint gray w + c (1 - w)` (w = colorization), `c = mix(gray, c, 1 + saturation)`, alpha x opacity. So the RAW icon's pixels under the symbol are read once per (icon file, size bucket 32/64/128/256: `folderIcon.plateBuckets`) as a grid of at most 12 x 12 samples (`FolderStyle.sampleBox`; a `Canvas` with `Canvas.Image`, CPU only, loads the icon by URL, draws it at the bucket size and reads back only the box under the symbol: 0 ms measured on the GUI thread, the icon's own decode is that of its provider: `image://icon` of Files is a synchronous pixmap provider, theme file URLs decode asynchronously; the read itself costs nothing on the GUI thread either way), by one `FolderIcon` at a time in the whole application (`FolderPlate.claim`), in an event-loop turn of its own and never from the visible icon or a layer. The plate of any combination is then computed from those samples (`FolderStyle.plateThrough`: the icon mode's stage (`IconModes.effect`) and then the folder colour's (`effect`) through `effectSamples`, each clamped to 8 bits like the layer, composited over the view behind a translucent Clear plate (`folderIcon.plateBackdropDark/Light`), reduced to the darkest and lightest quarter's mean, the mean hue and the luminance of the mode's own folder plate) and cached per full key (4096 entries at most), so 100 distinct folder colours, a new icon mode or a change of appearance cost 0.1 ms each and never another read. The model of the icon modes is a port of `shaders/icon.frag` (`FolderStyle.modeSamples`, `underlay`): the shader's recolouring of the artwork depends on the pixel alone (no plate or stroke analysis), so the model is its arithmetic, not an estimate. Dark darkens and slightly desaturates the folder and lifts its dark parts (the colour identity is kept), Clear makes it a flat ink whose opacity follows the folder's luminance, Tinted maps the luminance onto the two-tone ramp of the tint. The folder sits on the system plate (scaled by `iconMode.sysGlyphScale` about the centre together with the symbol) and the symbol's plate is the artwork over that system plate over the view behind it (`FolderStyle.underlay`: graphite, tinted, or the glass of Clear, light on a dark material, smoked on a light one or over the bare wallpaper, composited over the backdrop `folderIcon.plateBackdropDark/Light`); only Clear's artwork is translucent, so only there does the backdrop matter. The model is checked against the rendered pixels on a GPU scene graph (`tests/unit/tst_iconshader.qml` `test_folderModelMatchesTheShader`, run by `tests/visual/icon-a2.sh`: the Breeze folder (the WhiteSur one before 2026-10-21) and two synthetic folders, three modes, both appearances, window and wallpaper: at most 4/255 per channel; measured 1/255 at most for the WhiteSur folder and 0 for the flat ones; not re-run on the Breeze folder (test-icons is refused in the agent sandbox: NOT VERIFIED)). The folder-colour step (MultiEffect) is the arithmetic above on straight colour, exact for opaque pixels (the clamp differs from the layer's premultiplied one only where a pixel is translucent). The cache of raw reads evicts its least recently used quarter past 512 icons, so the icons on screen keep their plates. The software scene graph of the offscreen unit runner cannot draw the recolour or the shader, but the model is plain JavaScript and is tested there. Until the samples arrive (the next turns of the event loop, once per icon file) the symbol is drawn at once with the estimate of `FolderStyle.plateOf` (colour x `plateDefault` ...; calibrated on one icon theme, never used once the icon is read) and settles on the computed plate with a colour cross-fade of one motion token (`motionNormal`, at most 100 ms with Reduce Motion), no pop; an icon with no file to read keeps the estimate. An emoji is opaque and in its own colours and needs no plate.

  **One engraving rule per mode** (`FolderStyle.prefersLighter`, `glyphShade`): the shade is the plate's hue, darker or lighter than the plate until it reaches `glyphMinContrast` + `glyphContrastMargin` against the darkest plate (darker) or the lightest (lighter). Default, Dark and Clear engrave the darker shade (macOS 26: a debossed symbol; a Dark folder keeps its colour on the graphite plate); Tinted engraves the lighter shade when the mode's own folder plate (the theme's folder through the mode and the icon tint) has a relative luminance below `folderIcon.glyphLighterBelow` (0.25), darker otherwise, so the light appearance's dark tint plates take lighter symbols and the dark appearance's bright ones darker. The direction depends on the mode and its plate, never on the folder colour; a folder takes the other shade only when its plate cannot reach the contrast the preferred way (a black folder in Default, Dark, Clear and dark-appearance Tinted; the white folder in light-appearance Tinted; the accent folder in light-appearance Default, whose plate is darker than 0.115). Same colour, same mode, same appearance: same shade. Measured (nested, `tests/visual/folder-glyphs.sh` and `folder_glyph_contrast.py`, 12 folders x 4 icon modes x 2 appearances): 96/96 cells at 3:1 or more on Breeze (the base icon theme, 2026-10-21, min 3.28; the same on the former base theme) and 288/288 on the desktop and on the fallback theme (min 3.27); every symbol is drawn at the capture (the grab pass left the first captures after a change without symbol: it was still reading). Symbols per view (WhiteSur, 2026-10-20; not repeated on Breeze, only the 3:1 check was): Default and Clear in both appearances all darker except Black (and the accent folder in light-appearance Default); Tinted in light appearance all 12 lighter, in dark appearance all darker except Black; Dark lighter for 8 of 12, the pale Theme, Yellow, White and Lemon plates darker (a pale symbol on those plates would be under 3:1). Frame cost (`tests/visual/folder-glyph-perf.sh`, `qt.scenegraph.time.renderloop` per frame, nested, WhiteSur (the base theme then), 1000 folders, the first 100 with a symbol, 60 notches down and up): 1238 frames, none over 33 ms on the GUI thread or the render thread, with nothing customised, with one shared colour and with 100 distinct colours; CPU 3, 3 and 4 s (before, with the grab: 3, 3 and 5 s); the read itself, instrumented, costs 0 ms of canvas drawing and readback on the GUI thread (the icon decodes asynchronously, 11 to 45 ms in the background, once). The window's first population has frames over 33 ms in every run, nothing customised included: not attributable to folder icons.
- **Symbol rule** (`FolderStyleLogic::normalizeGlyph`, `FolderStyle.normalizeGlyph`): the first extended grapheme cluster of the trimmed text, by the whole of UAX #29 (GB3 to GB13: CR x LF, controls, Hangul L/V/T/LV/LVT, extending and spacing marks including Thai and Lao SARA AM, GB9b prepended characters, GB9c Indic conjuncts with the exact InCB=Extend class, `ExtPict Extend* ZWJ x ExtPict`, regional indicator pairs); a joiner with nothing to join is dropped; refused when over 16 UTF-16 units or when it holds a control, format (bidi marks, zero width space, ZWNJ), separator, lone surrogate or U+FFFD. Qt's own segmenter is not used (it cuts Indic conjuncts and emoji sequences differently from the standard). Both sides run one algorithm over one set of data: `scripts/dev/gen-glyph-tables.sh` reads Grapheme_Cluster_Break, Extended_Pictographic, Indic_Conjunct_Break, Emoji and the general category from the installed ICU (generation time only, no product code links ICU; ICU 78.3, Unicode 17.0 here) and writes `ui/Grassfield/Ui/GraphemeData.js` and `apps/files/src/graphemedata.inc`; `tests/shell/glyph_tables.sh` fails when they are stale and runs `scripts/dev/glyph-icu-compare.sh`, which compares `normalizeGlyph` and `isEmoji` with ICU's own grapheme segmenter on random sequences (0 differences over 3 x 100000 sequences for the C++ side and 30000 for `FolderStyle.js`); `tests/fixtures/glyph-vectors.json` (161 vectors: ZWJ sequences, flags, skin tones, keycaps, combining marks, Hangul, Indic, prepended characters, Thai and Lao AM, bidi, surrogates; the new ones answered by ICU) is read by the gtest and the QML test. Emoji or plain (`isEmoji`, both sides): the emoji selector U+FE0F, a keycap, or a character with the Emoji property (U+0080 and above: the ASCII digits, # and * have it but are text without a keycap), unless the text selector U+FE0E is present; so U+20000 (CJK) and U+1F130 (enclosed letter) are plain, a mahjong red dragon (U+1F004) is an emoji. Text-by-default emoji characters (an umbrella, a heart suit, an airplane) count as emoji without U+FE0E because this system's fonts draw them in colour (measured with Qt: the umbrella is coloured even with U+FE0E, so it stays an emoji). The heart suggestion carries U+FE0E so it stays an engraved symbol.
- **Storage** (`apps/files/src/folderstylelogic.h`, `folderstylestore.h`): the extended attribute `user.grassfield.folder` on the folder, a UTF-8 JSON object `{"v":1,"color":"#e5484d","glyph":"🎵"}`; `color` is `#rrggbb` (lower case), `accent` or `theme`, a missing `color` follows the global setting, a missing `glyph` draws nothing; unknown keys (a newer version) are kept on edit; an invalid field reads as missing; a value over 4096 bytes reads as empty and is never edited (a write is refused with a reason, a reset too: it would drop keys this version cannot read); an empty look removes the attribute. Same robustness rules as tags: only this attribute is read or written (tags and other applications' attributes are never touched); the write starts from a fresh checked read (`readAttr`) and a failed read (permission, I/O error, vanished folder, value that grows) aborts it with the system's reason; links are never followed or styled; only folders on this computer (not Trash, not remote).
- **Fallback store**: when the attribute cannot be written (a filesystem without user attributes: FAT/exFAT/NTFS, some network mounts; a read-only or immutable folder) the look is stored in the per-user file `folder-styles.json` next to `grassfield.json` (`$GRASSFIELD_CONFIG_HOME`, else `$XDG_CONFIG_HOME/grassfield`), `{"version":1,"serial":N,"folders":{"/abs/path":{"color":"#rrggbb","glyph":"x"}}}`, mode 0600, written atomically (`QSaveFile`), keyed by the cleaned absolute path (the attribute travels with the folder; the entry follows moves made in Files). The window tells the user ("Saved for your account only…"). An entry wins over the attribute (it is the user's explicit choice on this machine) and is dropped once the attribute can be written again. A store that cannot be parsed is never overwritten: writes that need it are refused with a reason, writes to the attribute still work. A reset on a folder whose attribute cannot be removed fails with the reason (the store cannot hide an attribute), but the entry saved for the account is dropped anyway and the message says so. At most 20000 entries (`kMaxFallbackEntries`): a file read with more keeps them all, a new entry is refused with a reason once full (a pruning of vanished folders starts, a later try may find room), nothing is evicted silently. Entries follow Files' renames and moves of the folder (rename, drag move, cut and paste, the undo and redo of a command on several items; subfolders too; folders that take each other's names keep their own look), a new folder created by Files drops an old entry at its path, and entries of folders that no longer exist are pruned by a worker thread after a write (at most once a minute, or at once when a new entry finds the store full), applied at the next write: the worker resolves each entry by its canonical path, one component at a time from the root, following a symbolic link only through components on a currently mounted local disk filesystem (ext4, btrfs, xfs, f2fs, zfs, ... from `/proc/self/mountinfo`, which never touches a mount, plus `/etc/fstab`, mount points normalised so `/backup/` is `/backup`, and the `/run/media`, `/media`, `/mnt` conventions for mount points that are not mounted); every step is checked against the mount table before it is looked at, so `~/nas -> /mnt/share` (cifs) or a link that leads there through a local folder is never statted inside the share; an entry with a component on a network, FUSE or removable filesystem, under an unplugged volume or an empty fixed mount point, or whose state cannot be told is kept. Only `ENOENT`/`ENOTDIR` mean "gone" (`EACCES`, `EIO` and the rest keep the entry: a folder under a parent the user can no longer search is not pruned), an entry under a gone folder goes with it only when it is not found itself, and the worker never runs on the GUI thread. The worker owns copies of what it reads (entries, mount table) and no pointer to the store; the store's destructor cancels it, gives it 150 ms, then abandons it, so Files exits at once even when a stat is stuck in a dead hard mount (the worker ends at its next step; tests inject a fake file system and a blocking stat). Entries follow a move to the destination KIO really used: a cut-paste only for a folder the job reported as created, a move from `copyingDone` (a Rename answer in the conflict dialog gives the new name, Skip nothing). A store whose JSON would exceed 4 MiB (the reader refuses a bigger file as broken; long paths reach it before 20000 entries) is refused on write with a reason. Moves done outside Files, and undo of a Files move, are only caught by that pruning (the look is lost, never wrongly inherited by a different folder except until the next write). Error strings of the store go through `QCoreApplication::translate` (French catalog).
- **Change detection**: the model reads a folder's look once per row, lazily (only rows the views ask for; one `lgetxattr` plus a hash lookup), and drops it when KIO reports the folder changed, after a reload, or when Files writes it (`folderStylesChanged`). KIO does not report an extended attribute change, so the model also watches the shown local folder (`QFileSystemWatcher`: inotify delivers `IN_ATTRIB` of the entries to a watch on the folder; verified by the gtest `AWatchOnTheFolderSeesAnotherToolSettingTheAttributeOfAnEntry`): 200 ms after the last event of a burst, and at the latest 500 ms after its first one (`FolderStyleLogic::debounceDelay`: a change every 50 ms in the folder does not postpone it for ever), the rows whose look was read are read again (one `lgetxattr` each) and only the changed ones are announced, so a look set by `setfattr` shows in an open window without Ctrl+R (`tests/visual/folder-colours-live.sh`). Cost: none while nothing changes in the folder. `FilesApp` watches the store file (QFileSystemWatcher on its directory) and re-reads when its stamp changes (`allFolderStylesChanged`). `serial` moves on every successful write (attribute or store), so one file is the change signal for other processes. The desktop (`shell/desktop/DesktopFiles.qml`) reads its folders' attributes with one `getfattr -h -d -e hex` process per listing change (absent `getfattr`: global colour only) and watches the store file (`FileView`), re-reading when it changes; precedence entry > attribute, same as Files. An attribute written by another tool without touching the store shows on the desktop at its next listing change.
- **Interop**: KDE stores a folder's icon in `.directory` (`Icon=folder-red`, an icon *name*, a file inside the folder); GNOME stores `metadata::custom-icon` in gvfs's metadata database. Grassfield reads and writes neither: `.directory` would cost an extra file open per folder shown, and a theme icon name (Breeze has `folder-<colour>` icons) cannot express a free colour, a symbol or the accent. Folders customised by Grassfield show their colour only in Grassfield (the attribute is ignored by Dolphin/Nautilus).
- **Measurements** (gtest `FolderStyleStore.ThousandFoldersCostLittleWithoutCustomisation`, 1000 folders created under `.dev`, this machine): reading the look of all 1000 takes 26.6 ms cold (one `lgetxattr` each, nothing customised) and 16.6 ms with 100 customised; the model only does this for the rows its delegates ask for, not for the whole folder.
- Tests: `tests/unit/files/tst_folderprune.cpp` (pruning against a fake file system and mount table: a link into a share or through a local folder to one is never statted inside it, link chains and loops, only ENOENT/ENOTDIR is gone, mount points with a trailing slash, exit while a stat is blocked, the debounce max wait), `tests/unit/files/tst_folderstyle.cpp` (format, shared symbol vectors, mount table, pruning off the GUI thread and only of local entries, cap and byte limit, paste re-key, watch premise, grapheme handling, round trip, unknown keys kept, other attributes untouched, failed read aborts the write, read-only folder uses the fallback, entry yields to the attribute, corrupt store never overwritten, links/files/missing refused, reload sees another process, performance), `tests/unit/tst_foldercolors.qml` (the plate arithmetic against the measured plates, A2 and one engraving direction per mode and appearance, one read per icon file whatever the colours, setting and per-folder precedence, stored value, getfattr and store parsers, settings key, live switch of `FolderIcon`: no layer for the theme colour), `tests/unit/tst_settingsstore.qml` parity and `tests/shell/settings_roundtrip` for `icons.folderColor`. Captures: `tests/visual/folder-colours*.sh` (not regression scenarios).
- Limits: the symbol picker is a fixed set plus a text field (no emoji panel); symbols are not translated or described beyond their own glyph for screen readers; the desktop does not show a folder's look when the path contains characters `getfattr` escapes; Search and Dock stacks are not applicable yet.

## Operations that go wrong, and Undo (audit 2 of 1.0.0-rc15)

- **One place for the words of a failure**, `apps/files/src/operationerror.h`: from KIO's error and what the operation was, a sentence that
  says what did not happen, what was kept and what to do. KIO's, bsdtar's and udisks2's own texts go to the journal, and to the sheet behind
  the banner's and the questions' Show Details; none is a message. KIO's questions give a text without its code: `recognize()` finds the
  error again in it, whatever the language. A full disk says what lacks and names no file; a file over 4 GB on FAT32, how many files
  were copied before it; a volume pulled out is the cause whatever KIO met, its unfinished file goes when the volume is back, and Try Again
  goes on.
- **Undo says what it takes back** ("Undo Copy of “x”", `undobook.h`), also in the status bar when no shown folder changed. One command,
  one step: Duplicate of several items, Compress, Expand (their result goes to the Trash) and a turned picture are commands too.
- **Replace keeps the replaced item**: it goes to the Trash first, and Undo puts it back; a copy that then fails or is stopped puts it back
  at once. Where nothing can keep it (a server, a disk without room for both) the question says that it can't be recovered, and Undo asks
  before it deletes the only one left. "Apply to All" replaces them one by one, each kept.
- **The question about a taken name** names the folder and shows both items with their date and size.
- **The Trash** shows when each item was deleted and where it was, the newest first (list, card, preview pane). Put Back asks as a copy does
  when the name is taken, and offers to make a folder that is gone. A document of the Trash is put back before it is opened, once agreed to: what
  is changed in the Trash is erased with it. A server and a phone have no Trash: the command is Delete… there, with its question.
- **A volume that goes** takes its tab back to the last folder that is not on it, else home, with a word for it; never to the folder above the
  mount point, which bears the person's name and is empty.
- **A read-only folder** has a lock after its name; a key that asks for a change there gets one sentence.
- **Archives**: a file given to Files is shown in its folder, and an archive is expanded, as a double-click does (Files is the session's
  application for them, `.rar` too). Names of a Windows zip that are not UTF-8 are read as code page 850. One part of several is refused with
  the reason. A folder whose items can't all be named is kept whole, never left in the hidden staging folder.
- Tests: `tests/unit/files/tst_operationerror.cpp`, `tst_undo.cpp`, `tst_archive.cpp`, `tests/unit/tst_fileskiosheets.qml`,
  `tst_filesbrowser.qml`, `tests/shell/placement_windows.sh`.

### A document of a server (ADR-0093)

An app that reads files of this computer gets a working copy (`serverdocuments.h`): each save goes back to the server by itself, what an app
saves beside it too, and a copy is deleted only once the server gave back what it holds and the session is over (what an app that stopped
short put aside to recover the work stays). A server that can't prove who it is (SMB, FTP, WebDAV over http) is sent nothing by itself on
another network than the one the document was opened on (`networkplace.h`): it waits, the notification says so and offers Send to nas
Anyway. What can't be sent stays, is tried again, also at the next session, and a notification says
why; its Show Document opens the folder. A connection that ended (the server restarted, the network changed) is not a server that refuses: KIO's
SFTP would go on with it, so the document is sent again at once by another connection (`anotherConnection`), and only what fails there is
told. A version someone else saved meanwhile is never written over. One password question per server
and per session of Files (`serversession.h`).
Tests: `tests/unit/files/tst_serverdocuments.cpp`; with a real SMB and a real SFTP server, on the screen of the virtual machine.

## Previous versions
Owner decision Q-129 (2026-12-26), ADR-0104; the engine and its rules are `docs/specs/backup.md` (BK15, BK16).

- **Where**: "Previous Versions…" (fr « Versions précédentes… ») in the menu of one selected item, in the menu of the folder's
  background (the folder shown: how a file deleted from it comes back) and in the File menu. Only for the home folder's items on
  this computer, never in the Trash, Applications or an Open or Save panel. The window's menus have it only once a backup is set up
  (`backup.json` lists a place and the program is installed); the File menu's is dimmed until then.
- **The window** (`VersionsWindow.qml`, `Versions.js`; one per item, a child of its browser window): the backup's date in the title style and
  when the file last changed and its size; the file's picture, or what the folder held; the dates as dashes on the horizon line
  (`HorizonPager`, the past at the start, `files.versionsDashes` at most, the line following the date shown) between Older and Newer;
  the places that have this version (and the other computer it comes from, when this one has no such backup), and one line for each place whose versions cannot be shown, with the reason. It opens on the newest
  version that is not the current one.
- **A folder**: its items, folders first, "No longer there" in words on those that are gone. A double click or Return goes into a
  folder, Back or Backspace out of it; the date changes without leaving it. The buttons act on the item picked, else on the folder.
- **Buttons**: Restore Beside (the default: a name of its own, never over anything), Replace (the current version goes to the Trash first; if
  it cannot, nothing is replaced), Restore alone where nothing of that name is there now, Glance. A line says what they will do, then what
  was done, with Show. Neither restores a version that is the current one, nor the whole home folder (Settings does).
- **Keys**: Left and Right change the date, Up and Down the item, Space glances, Return restores beside, Escape and Ctrl+W close.
- **How** (`src/itemversions.h`): Files runs `grassfield-backup` (`versions`, `list`, `fetch`, `put`) and reads its JSON; it never runs restic
  and never has the key. A request that nobody waits for any more is ended; a `put` always goes to its end, even when Files quits. The
  picture comes from the desktop's thumbnailers, in their process, for a file of at most 16 MiB (a larger one is read when Glance is asked).
- Tests: `tests/unit/tst_filesversions.qml` (the logic, the window over a stand-in, the menus' condition), `tests/unit/files/tst_itemversions.cpp`
  (the program's calls and answers over a fake program), `tests/integration/backup.sh` (the real program).
- Limits: no search in the backups by name (open the folder that held the file); a restore is not in Undo (what Replace moved is in the Trash).

## Default file manager (owner request 2026-10-20; macOS model)

macOS: the Finder is the first Dock tile, cannot be removed, and opens every folder the system opens. Grassfield Files is the same.

- **Dock:** a fixed first "Files" tile before the Apps tile (docs/specs/dock.md item 20); own icon `org.grassfield.Files` (an open folder on a forest green tile, `branding/icons/apps/`, installed in hicolor; Settings and Preview have `org.grassfield.Settings` / `org.grassfield.Preview`). The generic `system-file-manager` is never used as the Files icon: the theme that was the base until 2026-10-21 (WhiteSur) drew it as a Finder-like face, which is Apple trade dress; Breeze draws a filing cabinet.
- **Folders opened by the shell** (desktop double-click, Dock Trash, Search "Show in folder", Apps `revealExecutable`, any `gio open` / `xdg-open` of a folder) open in Grassfield Files in a REAL session (`GRASSFIELD_SESSION=1`, not dev), whatever the user's default handler is. `Apps.folderAware` / `AppLaunch.folderAwareArgv` rewrite `gio open T...` and `xdg-open T` into `bash shell/services/open-real.sh <opener> T...`, started through the app-scope launch path (`Apps.scoped`, uwsm-app): every folder target (a directory, a `file:` URL of one, `trash:/` or `trash:///`) goes to one `grassfield-files` process, every other target to the opener the shell asked for (files keep the user's default handler). Without `grassfield-files` on PATH everything goes to the opener. `gtk-launch`, `gio trash` and the like are unchanged. A dev session keeps the dev open policy (ADR-0011, `scripts/dev/open-policy.sh`).
- **"Show in folder" of other applications** (browsers, mail, chats, Flatpak applications; owner decision Q-67, ADR-0082, R-6.13.2):
  in the Grassfield session `org.freedesktop.FileManager1` is answered by `grassfield-file-manager`
  (`grassfield-file-manager.service`, held from the session's start to its end, since an open Folio window takes the name when it is
  free). `ShowItems` opens each item's folder with the item selected (one window a folder), `ShowFolders` the folders (`--folders`: a file
  among them is shown in its folder, and an archive is not expanded, as one given to Files by hand is),
  `ShowItemProperties` the cards. **It shows and never opens.** Only `file:` addresses of this computer are taken, at most 100
  addresses and 10 windows a call; when nothing can be shown the caller gets a D-Bus error, and the journal says that a call was
  refused without naming a file. Omarchy's session keeps Folio: the activation file lives in `$XDG_RUNTIME_DIR` for the length of the
  Grassfield session (`grassfield-file-manager-name.service`).
- **`grassfield-files --open LOCATION…`** (Glance's button, ADR-0083) opens each location as a double-click does: `LaunchGuard` decides
  by the content. Documents an application opens need no window of Files, which ends once KIO has handed them over
  (`FilesApp::opensWithoutWindow`); anything else, and a failure, opens the item's folder with it selected, where the sheet, the
  expansion or the message shows. A folder opens as a window.
- **`grassfield-files --select LOCATION…`** opens each location's folder with it selected. One that is not in the folder, or that is
  hidden, is said in the window's banner. The capture card's Show in Files uses it, so the file is selected and not only its folder opened;
  the shell's Search (Ctrl+Return) asks the program above.
  Their tests: `tests/unit/files/tst_revealrequest.cpp` (what a call becomes), `tests/unit/files/tst_navlogic.cpp` (`StartWindows`),
  `tests/unit/tst_filesbrowser.qml` (`test_showInFolder`), `tests/integration/show_in_folder.sh` (the program on a private bus, Folio's
  service file beside it), `tests/shell/session_services.sh` (the units).
- Tests: `tests/shell/open_real.sh` (the script with fake Files, gio and xdg-open), `tests/unit/tst_applaunch.qml` (`folderAwareArgv`), `tests/unit/tst_dockmodel.qml`.

## Share menu (ADR-0103 lot C2, Connect; ADR-0045 OC-13, LocalSend)

**Connect's devices come first** (cahier R-6.16, docs/specs/connect.md CN-9): "Send to “Pixel”" « Envoyer à « Pixel » » for each paired device in reach that takes files,
then a separator and LocalSend. Files and folders on this computer only, as for LocalSend, and up to 500 of them. `ConnectDevices`
(`src/connectdevices.cpp`) reads `org.grassfield.Connect1` `State` and follows its `Changed`; it is made when a window first asks for its Share button, and never starts the
service: with Connect off there is nothing and no Share button for it. A send is one `SendFiles` call; the progress and Stop are the menu bar's (In Progress), a refusal
is a line in the window's banner. In a development session the items are dimmed and `FilesApp::sendToDevice` refuses. Tests:
`tests/unit/files/tst_connectdevices.cpp`, `tst_filesshare.qml`, `tst_filesbrowser.qml` `test_shareSendsToAPairedDevice`.


macOS: the toolbar's Share button and the item menu's Share open the sharing services, nearby-device sharing first. Here the
second service is LocalSend, which Omarchy installs (`install/omarchy-base.packages`) and offers in its own Share menu.

- **Where:** a Share button, a bare glyph (`ViewGlyph` "share": a tray open at the top and a rising arrow) before Tags in the
  toolbar, and Share… « Partager… » after Copy / Copy Path in the item menu (and the Action menu), which opens the
  same menu (`BrowserTab.shareMenu`) where the item menu was (macOS 13 and later; `openShareMenu`, at the menu layer's
  anchor, a row selected when the item menu came from the keyboard). Its first item is "Send with LocalSend…" « Envoyer avec LocalSend… ». Both exist only while `localsend` and `systemd-run` are on
  PATH (`FilesApp.localSendAvailable`, `QStandardPaths::findExecutable`, looked up when a window opens or becomes active and
  each time a menu is built). The button is dimmed without a selection, in the Trash and in Applications; the item is
  dimmed unless every selected item is a local file or folder (`ShareLogic.canSend`: `file:///` URLs only, so no `trash:/`,
  `grassfield-apps:/`, network or search location). The Open and Save panels have no Share.
- **Send:** `ShareLogic.sendArgv` builds Omarchy's own invocation (`bin/omarchy-menu-share`): `systemd-run --user --quiet
  --collect --expand-environment=no localsend --headless send <path> ...` (a "$" in a file's name is a character), one argument per item (each once, in the selection's order), never through
  a shell. No `--` (LocalSend's command line has none, Omarchy passes the paths directly): every path is absolute, so none can
  read as an option. `FilesApp::sendWithLocalSend` checks the vector again (exactly that program and options, then paths that
  start with "/", hold no NUL and exist) and starts it detached; `GRASSFIELD_FILES_NO_LAUNCH=1` blocks it like any launch. A
  development session (`GRASSFIELD_DEV=1`) sends nothing (security review of OC-13, LOW 2): `systemd-run --user` starts
  LocalSend in the user's service manager with its environment, so it would open on the owner's real desktop with the
  files. There the item stays in the Share menu, dimmed (`ShareLogic.menuItems`, so the nested session still shows the menu
  as it is), the tab refuses with "Not sent: a development session doesn't start LocalSend (it would open on the real
  desktop)." in the banner, and `FilesApp::sendWithLocalSend` refuses the same way (`runmode::dev()`, as Preview's
  `openLink`). A refusal or a start failure shows in the window's banner. LocalSend then shows its own window: Omarchy floats and sizes it
  (`default/hypr/apps/localsend.lua`), a rule the Grassfield session loads only once the per-application rules of ADR-0045
  OC-12 port it; until then it opens where Grassfield's placement puts a new window.
- Tests: `tests/unit/tst_filesshare.qml` (URL to path, local-only selections, the vector, dimmed and never sent in a
  development session), `tests/unit/tst_filesbrowser.qml` `test_shareSendsWithLocalSend` (Share… after Copy, the Share menu
  it opens at the item menu's point, the send through the stand-in FilesApp, nothing from Applications, a development
  session's refusal in the banner, no Share without LocalSend), `tests/unit/tst_filesfinish.qml` (Share, Tags and Action in a
  row), `tests/unit/files/tst_fileops.cpp` `SendWithLocalSendRefusesOtherVectorsAndADevSession` (C++, not compiled in the
  cloud session).
  Not verified: the C++ (not compiled in the cloud session), the glyph and the menus on screen (visual NOT verified), a real
  send to a device.

## Toolbar capsules (visual audit 2026-10-25, priority 11)
The toolbar's one grammar (docs/design-system.md section 12.9; UI audit 2026-12-09, 8.2, which retired the 36-pt lifted capsules and the bare glyphs): back and forward are one `ToolbarGroup` with its divider (`NavCapsule.qml`, 64 x 26), as Settings' and the Store's; the view switcher a group of four radio buttons; Share, Tags and Action one group (`tagsGroup`); the closed search a single-button group (32 x 26) that opens to `files.searchWidth` 200 while it has the focus or text, with the shared focus ring outside it and a clear button. Every group is the flat `RimmedCapsule` (white at `toolbar.capsuleFillOpacity`, a hairline rim, no shadow; Increase Contrast draws the control outline), its buttons 32 x 26 with their plate nested 2 inside. Settings has the same back/forward group over its detail pane (history of the panes, `apps/settings/qml/NavHistory.js`, `tst_navhistory.qml`). Tests: `tst_toolbargroup.qml`, `tst_filesfinish.qml`.

Design polish step 23 (ADR-0039): A folder that has listed nothing after `files.loadingDelay` shows the shared `Spinner` and "Loading…" in its view. Files reads Increase Contrast and Text size; the path bar's segments and the preview pane's actions take the keyboard.
