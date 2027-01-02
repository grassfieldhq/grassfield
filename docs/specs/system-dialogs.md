# System dialogs spec · shell-engineer, platform-engineer, apps-engineer, security-engineer · 1.0 (ADR-0035)

Status: step 0 (docs only, owner brief 2026-10-27 « toutes les boîtes de dialogue au design Grassfield »); §6 is built
(steps 2b and 2c), §4 (step 3), §9 (step 4a in Files, step 4b in the panels), §1 (step 4b) and §2's permission alerts (step
5a; Open With is step 5b); §4b's notice is built but not active on Hyprland 0.56.2; §5's bridge (step 9a) and the shell's queue
and secret sheets for gcr's prompts (step 9b), the later steps 9c and 9e, the capture toolbar (step 10) and printing are built. Decisions and delivery order:
`docs/decisions/ADR-0035-system-dialogs.md`. Row ids (P*, H*, S*, K*, O*, T*, G*) are those of the
inventory of 27 October (every dialog of a Grassfield session, its provider and category), a private note whose results are in the ADR; Q* are the
owner's decisions recorded in the ADR.

This spec covers the surfaces Grassfield draws in place of another desktop's (category A of the inventory) and the toolkit
appearance alignment (category C). Each section follows Appendix G of the master prompt. Geometry is measured from
`design/reference/` (git-ignored, never committed) in the step that builds the surface; values here are structure, not
measurements.

## Common rules (every surface of this spec)
1. **Look.** Built on `Grassfield.Ui` only: the alert shape of `shell/overlay/Dialog.qml` (Grassfield.Ui's `AlertFrame` with
   `AlertButtons` since the UI audit of 2026-12-12, K7: icon at the top left, bold title, left-aligned message, equal-width
   capsule buttons, stacked with the default on top when they do not fit) or its sheet shape (title, content, hairline above a 64-pt footer, 24-pt
   sheet buttons at the bottom right: rounded rectangles, `Button.sheet`, as macOS 27's Print and Open sheets; ADR-0039 step 10); the frame moves into `Grassfield.Ui` (a public type, `docs/specs/ui-api.md`) in the
   first step whose surface lives outside the shell process. The panel material of ADR-0024 and the existing tokens
   (`Tokens.panelAlertWidth`, `radiusAlert`, `panelSheet*`, `radiusSheet`, `buttonHeight`, `alertButtonHeight`,
   `controlFocusOutline`). The blur behind a dialog in the shell's Overlay takes the corner the dialog draws
   (`Dialog.cornerRadius`: an alert's `radiusAlert`, a sheet's `radiusSheet`; ADR-0039 step 4). No hardcoded value; a new measured value is a new token with its source note. F1 target as ADR-0024 (geometry ±1 pt, tints ±0.1); A2 holds at every transparency ≤ 0.6
   and with Reduce Transparency (opaque tint).
2. **Appearance.** Light, dark and auto follow `appearance` live (`ui/Grassfield/Ui/AutoAppearance.js`; the C++ copy in
   `apps/autoappearance.h` for processes outside the shell); the accent follows `accent.color`; Increase Contrast and Reduce
   Motion as the rest of the shell (crossfades ≤ 100 ms).
3. **Keyboard.** Every control reachable with Tab and Shift+Tab, a visible focus ring (`Appearance.focusRingColor`), Return
   activates the default button (on a check box, a radio button or a switch too), Esc (and Cmd-.) cancels, Space activates the
   focused button; Tab goes round the surface's own controls and never reaches what is behind it. A destructive button is never
   the default; the copy/move conflict sheet of Files (section 9) follows it since 2026-12-24 (ADR-0035 Q18, amended): its
   default is Keep Both. Focus enters the surface when it maps and returns to the window that asked when it closes (the platform's
   focus-return path, ADR-0012).
   **A question that comes by itself and lets something happen** (a permission, section 2; a screen to share, section 3; a program to run or a
   server to trust, section 9; an agent's change, `docs/specs/act.md`; the clipboard for a program of the Terminal, `docs/specs/terminal.md`) follows one rule, `ui/Grassfield/Ui/AnswerGuard.qml`: Return and Space
   let it happen only on what the person reached with a key, `panel.alertArmMs` (500 ms) after; no click or key counts in the first 500 ms, nor
   within 500 ms of a key pressed meanwhile; and a key that is not the question's own (Tab, an arrow, Return, Space, Esc) was typed for another
   window, whenever it comes: the question is again as when it opened, and its 500 ms start again. Esc refuses at once, always. A modifier alone, Insert
   and Caps Lock (a screen reader's keys) are for no window. On a sheet of Files or the Terminal, Return on the sheet itself, once its 500 ms are over,
   cancels (ADR-0035, amendment of 2026-12-27).
4. **Accessibility.** `Accessible.role: Accessible.Dialog`, `Accessible.name` = the title, `Accessible.description` = the
   message; every control has a role and a name; secure fields expose no text (A1).
5. **i18n.** Every visible string in `qsTr()` (en + fr, `just check` i18n gate I1); strings that come from an application
   (titles, labels, file names, app names, purpose strings) are shown as plain text, never rich text, flattened to one line
   and capped in rendered lines, as the polkit sheet does (`shell/security/polkit/AuthDialog.qml`). The app is named by its
   desktop entry's `Name` in the UI language, its id under it when it is not installed (as the Settings privacy pane does).
6. **Over the lock.** Nothing opens while the session is locked (`SessionState.refuses(<surface>)`, security.md § Nothing
   opens over the lock), and no fallback opens a stock surface instead while locked. Each section says whether a request
   that arrives while locked waits (shown after the unlock without the keyboard until a click, the polkit hold rule) or is
   cancelled (the screen-sharing picker, owner decision Q15).
7. **Never block, never lose.** Each surface says what happens when the Grassfield surface cannot be shown: the stock
   provider where that is possible and safe (the stock dialog, the stock picker when unlocked, x-d-p-gtk's backend from a
   running portal process), otherwise a defined answer ("cancelled" or an error). A crashed portal backend is restarted by D-Bus
   activation at the next call; the frontend never falls back to `gtk` at runtime (ADR-0035 D-4). Every wait on the shell is
   bounded (its acknowledgement, its connection, its heartbeat); the user's own choice is not (an open picker or panel waits for
   the user, as the stock ones do).
8. **Dev guard.** In a dev session (ADR-0019) nothing reaches the owner's real buses or files: tests run on a private session
   bus with fake peers (fake portal frontend, fake prompter caller, fake xdph caller), never the real bus or the real
   secrets. Every new IPC function is listed in `docs/specs/security.md` § IPC surface (`tests/security/ipc_inventory.sh`).
9. **No Apple names or assets.** No Apple trademark in any string (master-prompt §14); own glyphs from `branding/`.

## 1. Open and Save panels (FileChooser; inventory P1–P3; ADR-0035 D-4; built in step 4b)

### macOS reference behavior (described in words)
- Attached to the requesting window as a sheet: a card centred over the parent, the parent dimmed and inert; with no parent
  window, a free-standing panel centred on the active display. One panel per parent; the app's other windows stay usable.
- Open panel = a Finder browser: sidebar (Favorites: Recents, Applications, Desktop, Documents, Downloads, Home; Locations;
  Tags), toolbar with Back/Forward, the view switcher (icons, list, columns, gallery), the path pop-up (the folder's name; its
  menu lists the enclosing folders), search field. Items the app cannot open are dimmed, not hidden. Footer: the app's options
  (format pop-up, check boxes) when it has any, Cancel, the default button ("Open" or the app's label).
- Folder mode: only folders can be chosen; the default button reads "Open" or the app's label ("Choose").
- Multiple selection when the app allows it (Shift/Cmd click, Cmd-A).
- Save panel: compact by default (the name, selected without its extension, and the folder, with recent places), opened up to the full
  browser (remembered per app). New Folder in the expanded panel.
  A Format pop-up when the app offers formats; changing it changes the extension. "Hide extension". Saving over an existing
  file asks "“name” already exists. Do you want to replace it?" with "A file or folder with the same name already exists in
  the folder “X”. Replacing it will overwrite its current contents.": Cancel (default) / Replace.
- Keyboard: Return = default button; Esc or Cmd-. = Cancel; Cmd-Shift-G, or typing "/" or "~", opens Go to Folder (Tab
  completes); Cmd-Up enclosing folder, Cmd-Down open; Cmd-Shift-D Desktop, Cmd-Shift-H Home, Cmd-Shift-O Documents,
  Cmd-Shift-A Applications, Cmd-Option-L Downloads; Cmd-1…4 views; Cmd-Shift-. hidden files; Space = Quick Look; type to
  select; Tab cycles name field, sidebar, list.
- Remembers the last folder and view per app; dragging a file from Finder onto the panel selects it.

### Grassfield's form (VQ-082, January 2027; the audit of 2026-12-09, section 9)
The habits above are kept; the form is the one of the print sheet (section 7) and of Settings (R-0.4, `docs/design-system.md` section 12.10):
- **Title.** The application's title at the sheet's leading edge in the window title style (15/600, `window.titleSize`); Choose Application's
  sentence is set the same way.
- **Save.** The name, the format when the application offers several, and the folder are rows of one group (`PanelGroup`, `PanelRow`: the title
  at the row's leading edge, its control at the trailing edge, no label ending in a colon). **Browse…** at the leading edge of the footer opens
  the panel up, at once at its whole size (`files.panelWidth` × `files.panelHeight`): the browser takes the place of the folder's row, and
  **Show Less**, beside New Folder, closes it.
- **Options.** What an Open panel shows, and the application's choices, start at the sheet's leading edge over the footer.

### Purpose and non-goals
Purpose: every portal Open/Save request of the Grassfield session gets this panel; the session routes GTK 3's native chooser
there too (`GTK_USE_PORTAL=1`, owner decision Q3). Non-goals: the in-process GTK 3 dialogs of Qt apps (`gtk3` theme) and
LibreOffice (ADR-0035 D-8); remote (KIO network) results; Tags editing in the Save panel before Files has tags (FP rows of the Finder parity matrix).

### Functional requirements
- FC1 `OpenFile` with `multiple`, `directory`, `filters`, `current_filter`, `choices`, `accept_label`, `current_folder`;
  returns `uris` (file://), `choices`, `current_filter`; response 0 on accept, 1 on cancel, 2 on error.
- FC2 `SaveFile` with `current_name` (name selected without extension), `current_folder`, `current_file`, filters/choices;
  the replace alert when the target exists; returns one `uri`.
- FC3 `SaveFiles` (folder choice for several `files`), returns the folder-based `uris`; the replace alert lists the clashes.
- FC4 parent: the panel is the modal child of the app's toplevel through xdg-foreign v2 + xdg-dialog v1; without a handle,
  a centred floating window above the app.
- FC5 the browser is Files': sidebar, the four views, path pop-up, search in the folder, Quick Look on Space, Go to Folder,
  hidden files, per-app last folder and view (state file listed in ADR-0020).
- FC6 Options area: each `choices` entry is a pop-up (with options) or a check box (without).
- FC7 never blocks: the UI shows within 3 s (12 s more for a panel that is made and only has to draw its first frame: a slow
  computer just after the login) or the running process forwards the request to x-d-p-gtk's backend and relays its
  answer (ADR-0035 D-4). A crash during a request ends that request with an error (response 2); the next request starts a
  fresh process through D-Bus activation.
- FC9 Files' KIO dialogs are Grassfield's in the panel too (ADR-0035 D-12, section 9 below).
- FC10 the process starts with `GTK_USE_PORTAL` and `QT_QPA_PLATFORMTHEME` cleared (its unit), so it never waits on the
  portal that waits on it.
- FC8 over the lock: no panel while locked (common rule 6); a request that arrives then waits for the unlock.

Built in step 4b (`grassfield-portal`, `apps/files/qml/FilePanel.qml`; the decisions are ADR-0035 4b-1 to 4b-18):
- FC1–FC3 as written; an Open panel's default button chooses the selection, opens a selected folder in a file panel, and
  chooses the shown folder in a folder panel; SaveFiles asks about every name that exists in the chosen folder in one alert;
  a Save name that is a folder's is refused with a message (4b-6).
- FC4: the panel carries the application's Wayland app id when the frontend names it, else Files'; the Dock, the menu bar and the
  switcher count it for the application of the window that opened it whatever that id is (docs/specs/dock.md 3b); modal (xdg-dialog) when the application asked and gave a Wayland parent,
  imported with xdg-foreign v2 through KWindowSystem (4b-3, 4b-4, 4b-13).
- FC5: the views, sidebar, path pop-up (the toolbar's folder button), search, Glance on Space, Go to Folder, hidden files and,
  per application in `portal-filechooser.json`, the last folder, the view and whether the Save panel was expanded. Items a filter refuses
  are dimmed and cannot be selected (4b-5); a panel changes no file but New Folder (Save, folder Open, SaveFiles; 4b-7).
- FC6: one filter shows no pop-up; several show "Show" (Open) or "Format" (Save, where the extension follows); each choice is
  a pop-up or a check box.
- FC7: the UI loads at the first request; no window in 3 s, a window made that has not drawn 12 s later (`setDrawDeadlineMs`), a QML
  that does not load, or no display: the call goes to x-d-p-gtk; the process quits 5 minutes after its last request (4b-11). A process whose GUI thread stops going round for 30 s is ended by its unit (`WatchdogSec=45`, "alive" every 15 s from the event loop, `apps/watchdog.h`; stability audit ST-A02: it kept its bus name, and every application's panels waited on it); the next call starts another, as after a crash (no `Restart=`: a portal that hangs at each start is not started in a loop). Its longest known wait is a panel's first load, the 15 s of this rule. A process started before the display answered does not wait that long (stability audit ST-A11): it looks for the display every 5 s and, once it answers and no request has been open for 1 s, quits as when idle, so that the next call starts one with its panels (it reads `WAYLAND_DISPLAY` from its own environment: with none there, it stays as before). The panels never read the disk on the GUI thread: a
  folder that has not answered for 1 s (5 s at most for many names; a share gone, a sleeping disk) is passed over when a
  panel opens, never hiding the application's own folder, is dimmed in the sidebar until it answers, and Save, Go to Folder
  and SaveFiles say "“name” isn't responding." there; another application's panel is never held up (4b-18).
- FC8: the compositor's session lock hides the panel and keeps the keyboard from it; a panel that first gets the keyboard
  1.5 s or more after it opened takes keys only after a click, and its footer says so (4b-8).
- FC9: Files' KIO sheets, in the panel the user last worked in.
- Keys: Return (default button; Cancel in a replace alert), Esc and Cmd-. (Cancel), Cmd-Shift-G, Cmd-L, "/" and "~" (Go to
  Folder), Cmd-[ and Cmd-] (back, forward), Cmd-Up, Cmd-Down and Cmd-O, Cmd-Shift-H, Cmd-Shift-D, Cmd-Shift-O, Cmd-Option-L,
  Cmd-1 to Cmd-4, Cmd-H and Cmd-Shift-. (hidden files), Cmd-F, Cmd-A (several items), Cmd-Shift-N, Cmd-Y and Space (Glance),
  Cmd-Shift-P (preview), typing to select (Ctrl stands for Cmd, as in Files).

### Acceptance criteria (L0 unit, L1 nested)
- A-FC1 (L0) option mapping table tested on a fake frontend (private bus): every option of FC1–FC3 in, the exact `a{sv}` out.
- A-FC2 (L1) Chromium "Open File…" and "Save Page As…" in a nested session show the Grassfield panel attached to the window
  (screenshot), Return opens, Esc cancels and the app receives the answer.
- A-FC3 (L1) the panel's first show ≤ 300 ms warm (P4-like log line: "grassfield-portal: panel shown in N ms"), ≤ 80 MB
  private memory while open (ADR-0035 decision 4b-9; the resident size reported), and the `grassfield-portal` process gone
  5 min after the last panel closed (Settings lives in the other process, `grassfield-portal-settings`: ≤ 4 MB private,
  ≤ 20 MB resident with the shared libraries, AP1, ADR-0035 decision 2b-11).
- A-FC4 (L0) fallback: a backend whose QML fails to load forwards to a fake gtk backend and relays its answer.
- A-FC6 (L0) crash: the backend killed during `OpenFile` gives the fake frontend an error within the D-Bus timeout, and the next
  `OpenFile` is answered by a newly activated process.
- A-FC7 (L0) start-up: the backend starts and answers with a frontend that never answers its `ReadAll` (no wait on itself).
- A-FC5 F1 side by side with the reference captures (open, save compact, save expanded, replace alert) in both appearances.

Step 4b: A-FC1, A-FC4, A-FC6 and A-FC7 by `tests/unit/portal/` (a fake frontend and a fake x-d-p-gtk on a private
dbus-daemon) and `tests/integration/portal_filechooser.sh` (the real binary, offscreen, and the real frontend 1.22.1 on a
private bus); the offscreen part of A-FC3 there (a warm panel shows in about 50 ms, 28 MB private, the process quits once
idle); the panel's behaviour by `tests/unit/tst_filepanel.qml`. A-FC2, the nested part of A-FC3 and A-FC5 wait for the
integrator's nested pass.

### Interfaces / contracts
- `org.freedesktop.impl.portal.FileChooser` (version as the frontend 1.22.1 expects), bus name
  `org.freedesktop.impl.portal.desktop.grassfield`, `grassfield.portal` in
  `/usr/share/grassfield/xdg/xdg-desktop-portal/portals/`.
- Per-app state: `$XDG_STATE_HOME/grassfield/portal-filechooser.json` (last folder, view, expanded), ADR-0020 row.

### Degraded behavior
Backend's `.portal` file missing when the frontend starts: the frontend's next name, `gtk`. Backend crashed: the request in
flight fails (the app gets an error), D-Bus activation starts a new process at the next call. UI failure in a running process:
forwarded to gtk. Files' KIO workers missing: local folders only, a note in the sidebar.

### Automated tests · Manual verification steps
Unit (fake frontend, fake gtk peer, scratch HOME); nested (Chromium and a GTK 4 test app, by hand);
manual: an Electron app (Obsidian) Open and Save, a Flatpak if installed.

### Performance · Accessibility · i18n
P4-like budget above; common rules 3–5; the panel's strings in the Grassfield catalogue, the app's labels and filter names as
given.

### Which callers reach the panel (audit after the rc6 bug report)
- **Report (owner, rc6):** "some save or upload windows still show Omarchy's old file dialog instead of Files". That dialog is
  GTK 3's file chooser, which x-d-p-gtk shows in the Omarchy session and which an app shows itself when it does not use the
  portal.
- **The routing is right (measured on the owner's session on 2026-11-07, read-only):** the running frontend has
  `XDG_CURRENT_DESKTOP=Grassfield:Hyprland` and the link `grassfield-portals.conf` (FileChooser `grassfield;gtk`); the owner's
  journal from 2026-10-24 to 2026-11-07 shows the backend drew 6 panels (1489 to 3364 ms from the call, the first load included)
  and forwarded none to x-d-p-gtk.
- **The shell itself**: `grassfield-portal --choose-file TITLE` asks the portal of the session for one file and prints its path: exit status 0, 1 when it failed, 2 for a wrong command, 3 when the person gave up. José's "Choose a File…" runs it (`docs/specs/jose.md` section 14). Test: `tests/unit/portal/tst_choosefile.cpp`.
- **Callers that reach the panel:** GTK 3 apps through `GtkFileChooserNative` with `GTK_USE_PORTAL=1` (present in the
  environment of the session's processes, the browser's included); GTK 4 (4.24 uses the portal by default; it has only a
  `no-portals` debug key, so `GDK_DEBUG=portals` changes nothing there any more); Chromium and Electron (the portal dialog
  whenever the frontend answers, GTK's only for a frontend older than FileChooser 3: read in Chromium's main branch on
  2026-11-07, Chromium's `select_file_dialog_linux_portal.cc`, not in Chromium 155's own source; the 155 binary has the
  portal dialog's class and no kdialog arguments); Firefox (its "auto" mode follows `GTK_USE_PORTAL`; not installed here);
  Flatpaks; apps that call the portal themselves (Omarchy's hype: `org.freedesktop.portal.FileChooser` among its binary's
  strings). The panel takes everything they pass (filters and the current one, the folder, the
  suggested name or file, several files, a folder, choices, the button's label, modality: chooserlogic, A-FC1).
- **Callers that do not, each showing GTK 3's chooser in-process:**
  - Qt apps under the session's `gtk3` platform theme (Omarchy's, kept by owner decision Q3): Qt's `QGtk3FileDialogHelper`.
    **Amended by ADR-0054 (owner decision of 2026-11-08, applied provisionally):** the Grassfield session now sets
    `QT_QPA_PLATFORMTHEME=xdgdesktopportal` and ships a platform-theme plugin keyed `grassfield` (the session's first
    `XDG_CURRENT_DESKTOP` item, lower-cased) that hands Qt's portal theme the `gtk3` theme as its base: the GTK palette, font and
    colour scheme are unchanged and `QFileDialog` goes to `QXdgDesktopPortalFileDialog`, so Qt apps show the Grassfield panels
    (`packaging/qt-platform-theme/`, `config/hypr/grassfield/qttheme.lua`). `QT_QPA_PLATFORMTHEME=xdgdesktopportal` alone is
    not the fix: its base is Qt's generic theme (Fusion, "Sans Serif 9"). The plugin is on Qt's private API and is used only
    when its stamp matches the installed Qt's major.minor; otherwise the session sets `gtk3` (not Omarchy's own theme,
    `qtengine` since 4.6) and the journal says why (`grassfield: Qt platform theme: gtk3: ...`), and those apps show GTK 3's chooser as before. Tests:
    `tests/shell/qt_platform_theme.sh`, `tests/integration/qt_platform_theme.sh` (a Qt probe on a private bus: the GTK look kept,
    the backend receives the `QFileDialog`). Nested look at scale 1.25: the integrator's pass (visual NOT verified here).
  - LibreOffice under its GTK 3 plugin (it builds `GtkFileChooserDialog` itself, with its own controls). **ADR-0054:** the Grassfield
    session sets `SAL_USE_VCLPLUGIN=qt6` (when `libvclplug_qt6lo.so` is installed; no file of the user's LibreOffice profile is
    touched), so LibreOffice runs its Qt 6 plugin, with the global menus. **Its Open and Save windows are not the panel**: LibreOffice
    adds controls of its own to `QFileDialog` (Read-only, Version, Save with password), and Qt then draws the window itself; its
    KDE 6 plugin does the same (seen with LibreOffice 26.8.3, 2026-12-26), and no setting of LibreOffice asks for the portal. What the
    session does instead: the person's folders are among that window's places (`packaging/bin/grassfield-qt-places`: Qt's own list
    in `~/.config/QtProject.conf`, written once at a login and only where there is none; `tests/shell/qt_places.sh`), and the
    installation script adds LibreOffice's language pack, whose words the window takes.
  - Chromium and Electron apps whose first portal call comes while the frontend is still starting: Chromium keeps the failure
    for the life of the process and shows GTK's dialog from then on (read in Chromium's main branch on 2026-11-07,
    `components/dbus/xdg/portal.cc`: a failed setup is never retried; not observed here, not checked in Chromium 155's source).
    At the owner's login of 2026-11-07 (the journal of that boot, monotonic times) the frontend owned its name 26 s after it
    started, waiting on x-d-p-gtk (31.1 s to 56.6 s; ADR-0041 I-4). Cause (measured 2026-11-08, fixed): not
    `GTK_USE_PORTAL` (x-d-p-gtk unsets it itself), but x-d-p-gtk's ScreenSaver proxy asking `Properties.GetAll` of
    grassfield-menu-bridge, which dropped the call and so made x-d-p-gtk wait out D-Bus's 25 s method timeout. The bridge now
    answers every call (docs/specs/menu-bridge.md MB14); `tests/integration/portal_screensaver.sh` measures the frontend's
    start with the bridge on a private bus.

### Known limitations
Not a true sheet (a modal child window dimming its parent, not a card inside it); remote locations refused (4b-10); apps that
draw their own dialog in-process are not covered (D-8). Step 4b also leaves out: the Save panel's Tags field (the panel would
tag a file the application has not written yet) and "Hide extension" (4b-6); Tab completion in Go to Folder; Cmd-Shift-A
(Files' Applications location holds launchers, which a panel shows dimmed and never chooses or starts, 4b-16); a drop on a
panel answers Copy to its source though nothing is copied (the item is only shown); the keyboard moves over dimmed items
(they are passed, never selected). Verified offscreen and on a private bus only: the parent attachment, the dimming of the
parent and the look (A-FC2, A-FC3 nested, A-FC5) are the integrator's nested pass.

## 2. Open With and permission alerts (AppChooser, Access; P4–P7; ADR-0035 D-5)

### Reference behavior
- Choose Application, in Grassfield's form (UI audit 2026-12-09, 10.4; owner decision Q-35): one list of the applications under
  a search field, the recommended ones first under a section header, every other one added by a "Show all apps" switch row;
  Return opens with the selected app. No "Always Open With" (5b-3).
- Privacy alert (TCC): the alert shape (app icon at the top left, bold title "“App” would like to access the camera.", the app's
  purpose as the message), "Don’t Allow" and "Allow" of equal width; for camera, microphone and screen recording neither is
  the default (Return does nothing until a button has focus); asked once per app and category, the answer is changeable in
  System Settings > Privacy & Security; never over the lock screen.

### Functional requirements
- OW1 `ChooseApplication(handle, app_id, parent_window, choices, options{last_choice, modal, content_type, uri, filename,
  activation_token})`: list the `choices` (desktop ids) with icon and name, `last_choice` selected; "All Applications" enables
  every application (DesktopEntries); a search field filters; "Always Open With" is not offered (ADR-0035 5b-3: the interface
  has no key for it; the frontend stops asking after the same choice three times); `UpdateChoices` refreshes the list live;
  returns `choice` and `activation_token`.
- AC1 `AccessDialog(handle, app_id, parent_window, title, subtitle, body, options{deny_label, grant_label, icon, choices})`:
  the alert with the app's icon (from `app_id`) and its name as the frontend's title gives it ("Allow Example to Use the
  Camera?"; "Allow Apps to …" when it cannot name it), title/subtitle/body as given (plain text, capped), the labels given (else "Don’t Allow"/"Allow"), `choices` as radio groups or check boxes; returns response
  0 (grant) or 1 (deny) and the choices.
- AC2 no default button on Camera and Screenshot alerts (the frontend's icon or title tells which: `camera-web-symbolic`,
  `applets-screenshooter-symbolic`); other alerts draw the grant label as the default, as the frontend's wording intends, but Return does not
  press it by itself: only once the person reached it (common rule 3).
- AC3 over the lock (ADR-0035 5a-3, replacing "refused with response 2", which the frontend keeps as "no"): an alert asked while
  the session is locked opens under the lock and waits; the lock hides it and keeps the keyboard from it; after the unlock it
  takes keys only after a click or Tab (the hold rule; Esc refuses all the same). Nothing is answered for the user.

### Acceptance criteria
- A-OW1 (L0) fake frontend: every option in, the answer out; a desktop id that is not installed is not listed.
- A-AC1 (L1) a test client asks for the camera through the real frontend in a nested session with a private permission store:
  the Grassfield alert shows; Allow stores `yes` (read back by Settings > Privacy & Security's model).
- A-AC2 F1 for the alert (both appearances, transparency 0 and 0.6, A2).

### Degraded behavior · Known limitations
As section 1 (forward to gtk). The frontend's wording is xdg-desktop-portal's ("Allow %s to Use the Camera?"), not macOS's
sentence. xdg-desktop-portal 1.22.1 sends it in English (its French catalog is empty): Grassfield gives its known wording in
Grassfield's language and its button labels as the alert's own (ADR-0035 5a-9); another version's new wording shows as it
comes until it is added.

Built in step 5a (`grassfield-portal`'s Access, `apps/files/qml/AccessAlert.qml`; the decisions are ADR-0035 5a-1 to 5a-9):
- AC1 as written: the one form of every alert (Grassfield.Ui's AlertFrame since the UI audit of 2026-12-09, section 10.5:
  `panel.alertWidth`, `radius.alert`, the panel Mist drawn over the window's paper, an application window staying opaque; the
  window is the alert: `windows.lua` gf-access-alert-frame rounds it to radius.alert (rounding 20 at rounding_power 2.6) and
  Hyprland draws its border and shadow round that corner, the frame drawing square without an edge or an entrance of its own
  (AlertFrame `windowCut`; the compositor's window animation is the entrance; UI audit of 2026-12-12, O4: a round alert in a
  window cut at 17 left transparent crescents between the alert and its shadow), the frontend's title in bold, its question, its note in the secondary
  colour, its choices (pop-ups and check boxes), "Don’t Allow" and "Allow" (or the frontend's labels) of one width; the
  application's icon from its desktop entry, the frontend's symbolic icon, in the text colour, for an application it cannot
  name; the buttons one above the other when they do not fit side by side, the default on top ("Don’t Allow" on top where
  neither is the default); one alert at a time, the others waiting in order; the frontend's own wording in Grassfield's language
  (5a-4, 5a-9).
- AC2 for the camera and screen capture (the frontend's icon names them; xdg-desktop-portal 1.22.1 asks nothing about the
  microphone); Return and Space press the button that has the keyboard, on every alert; Esc and the window closed are "Don’t Allow" (5a-6);
  the keyboard starts on the alert, never on a button, and no click, close or key but Esc answers for 500 ms each time the alert becomes the active
  window (a key meanwhile starts that time again), and what is typed for another window later answers nothing, puts the keyboard back on
  the alert and gives the choices the values the application gave (common rule 3); a choice that comes too early is not taken and leaves the others
  as they are; and an alert back after more than 1.5 s away (the lock, another window) takes
  the other keys only after a click, armed or not, Tab once it is armed, or a screen reader's press, as at a late first activation; each only ends
  the hold, and the hint that says so stands in the buttons' place meanwhile (5a-5).
- AC3 as above; a request that ends without the user's answer ends with a D-Bus error, so the frontend keeps nothing (5a-3).
  FC7's forward: an alert that has not drawn in 3 s (12 s more once its window is there), or a process without a display, goes to x-d-p-gtk's Access.
- Evidence: `tests/unit/portal/tst_access.cpp`, `tests/unit/tst_accessalert.qml`, and `tests/integration/portal_filechooser.sh`
  scenario 7: the camera asked through the real frontend on a private bus, the alert's answer back to the application and
  kept by the frontend's permission store ("yes" or "no"); A-AC1 in a nested session and A-AC2 are the integrator's.
- The same alert asks for a passkey (`apps/passkeys/qml/PasskeyAlert.qml`, `docs/specs/passkeys.md` PK14). For it, `request.glyph` shows a symbol of Grassfield.Ui's in place
  of an application's icon; `request.single` leaves one button, where there is something to read and nothing to refuse; and a word longer than the alert, as a domain can be, is cut to the next line: no end of a name is ever outside.

Built in step 5b (`grassfield-portal`'s AppChooser, Choose Application in `apps/files/qml/FilePanel.qml`; the decisions are
ADR-0035 5b-1 to 5b-7):
- OW1 (recomposed with the UI audit of 2026-12-09, 10.4, owner decision Q-35; step 5b built it as an Open panel with an
  "Enable:" pop-up, now gone): the panel titled "Choose an App", the document named over the list ("Choose an
  application to open the document “notes.txt”."); one list of the Applications location in the list view whatever Files'
  view, under the search field, with no sidebar, no Back, Forward or location pop-up, no view controls and none of their keys
  (Go to Folder, the place keys, Back, Forward, Up, Ctrl+1 to Ctrl+4); the frontend's candidates and its last choice under
  the section header "Recommended"; the "Show all apps" switch row under the list adds every other application under "Other
  apps" (FolderModel's chooser `recommendedFirst` and `groupTitles`: the location lists only what the panel takes until
  then); the last choice selected once listed; the candidates and the last choice are listed under both even when the Apps grid hides them (NoDisplay=true,
  OnlyShowIn elsewhere: Omarchy's image viewer imv is NoDisplay and the type's default, which the Open With submenu offers;
  FolderModel.chooser `listed`, 2026-10-30); Open, Return or a double-click answers the application's desktop id, Cancel or Esc answers 1; UpdateChoices
  changes the candidates of the open panel (the list follows); the search field filters the list by name. No "Always Open
  With" box (5b-3).
- A-OW1: `tests/unit/portal/tst_appchooser.cpp` (every option in, the answer and its token out, a desktop id that is not one
  never listed or answered), and `tests/integration/portal_filechooser.sh` scenario 8 through the real frontend's OpenFile: the
  panel answers the type's default application, the frontend starts it with the document and counts the choice; Cancel starts
  nothing.

Built in step 5c (Files' own Open With; ADR-0035 5c-1 to 5c-7):
- OW2 Files' Open With, in the item menu and the File menu, lists the applications for the selected files' type, then Other…
  (Other… alone when none); Other… opens the same Choose Application panel, modal over the Files window the user worked in,
  for the selection ("Choose an app to open the document “X”.", or "… the N selected documents."); the application
  chosen opens the documents; Cancel and Esc open nothing. No "Always Open With" box (5c-4).
- OW3 A document whose type has no application (KIO's question in Files): Finder's alert, "There is no app set to open
  the document “X”.", with Choose Application… (the default, Return) and Cancel (Esc); Choose Application… opens the panel,
  and the application chosen opens the document. A job that ends takes its alert or panel away. With Grassfield Store
  installed (Store step 4, 5c-3's follow-up): "Search the Store" too, Finder's App Store button, and the message "Search
  Grassfield Store for an app that opens it, or choose an app on this computer."; it opens the Store on the apps
  that open the document's type (`grassfield-store --page=type:<type>`, ADR-0037 SD34) and the document stays closed.
- The panel's line cuts a long name in its middle (its extension and the closing quote stay) and shows an address decoded,
  without its password.
- Every selected document goes to the application chosen, each as one argument (KIO starts it; no shell reads a name).
- A-OW2: `tests/unit/files/tst_applicationchooser.cpp` (Other… with two documents, one named with a shell's characters, started
  for real), `tests/unit/files/tst_kiodialogs.cpp` (a real OpenUrlJob for a type
  with no application: the alert, the panel, the chosen application started with the document; Cancel on either; a job killed
  under its panel), `tests/unit/tst_filesbrowser.qml` (Other…, the panel over the browser window), `tst_filesglobalmenu.qml`,
  `tst_fileskiosheets.qml`, `tst_filepanel.qml` (a click and a right-click on a dimmed item in each view); the look in a nested
  session is the integrator's.

## 3. Screen-sharing picker (P10; ADR-0035 D-6)

### macOS reference behavior
See ADR-0035 D-6 and the inventory: the system picker offers the entire screen or a window (hover highlights it, a click picks
it), Esc cancels; while sharing, the menu bar shows the screen-recording indicator naming the app.

### Functional requirements
- SP1 the stand-ins print exactly the grammar of ADR-0035 D-6 and nothing else on stdout; a cancel prints nothing.
- SP2 one-time channel: the stand-in creates a Unix socket with a random 128-bit name under
  `$XDG_RUNTIME_DIR/grassfield/picker/` (directory 0700, socket 0600) and a random request id, calls `picker request <id>
  <path>`, and removes the socket file on every exit. The shell answers `accepted`, `busy` or `locked` within 8 s.
- SP2c the stand-in's waits on its helpers (`qs ipc` for the request, `hyprctl -j monitors`, the unit's MainPID from
  `systemctl`) are each bounded at 8 s (`ACK_SECONDS`; stability audit of 2026-11-30, G3: 23-41 ms idle, 212 ms measured
  under load, and the first bound of 1 s cut a loaded session's shares). A wait that runs out, or a shell that hangs up or
  goes silent before any answer, still cancels (SP2b, SP5) but never silently: the user gets the notice "Screen sharing did
  not start" / "The desktop took too long to answer. Try again." (`org.freedesktop.Notifications.Notify` through
  `/usr/bin/busctl --user --auto-start=no`, never starting a server; translated in the stand-in's own catalog). The user's
  Cancel, the shell's `busy` or `locked`, and a lock seen by Hyprland or the marker stay silent.
- SP2a only the shell takes the request (rc7 audit R7-SEC-02 and its security review): a connection is taken only from a
  peer that runs as the user, in `grassfield-shell.service` under the user's own manager, only slices between, and that is
  that unit's main process as systemd says at check time (`systemctl --user show --property=MainPID`, over the manager's
  D-Bus) (`peer_ok`, the rule of `grassfield-prompter`'s socket, `bridges/prompter/src/Peer.cpp`). The UI's unit, where the
  prompter now expects the security process's (ADR-0041 S3): the picker is a UI feature (`shell/services/SharePicker.qml`,
  the target `picker` of the UI root the stand-in asks), which S3 left in the UI. The peer is read through
  `SO_PEERPIDFD`: its PID from the pidfd, its cgroup, systemd's answer, then the pidfd again (a peer that exited meanwhile is
  refused; only a kernel without `SO_PEERPIDFD` makes it read the PID of `SO_PEERCRED`). Any other connection is closed
  before a line is sent (not even the window list) and the wait goes on within SP2b's 2 s. A dev session (ADR-0019) may
  name the cgroup that stands for the shell's in `GRASSFIELD_PICKER_PEER_UNIT` (one path component, matched by the last
  component alone, as the prompter in a development run; systemd is asked for that name's main process too, which the
  tests answer with a `systemctl` of their own); a real session ignores it. Limits, same-uid: the picker cannot tell the
  shell from the user's own processes. These checks keep out a process of the user's that merely connects first, or that moves itself
  into the shell's cgroup (the user may write `cgroup.procs` of their units). They do not stop a process of the user's that
  can act as the shell itself: with `kernel.yama.ptrace_scope` 0 any of them may ptrace the shell (1, Arch's and this
  machine's setting, limits ptrace to a process's descendants and to a debugger the shell allowed, which it never does; the
  shell's unit is not a child of the user's other processes), and any of them may replace a socket in the user's runtime
  folder (the session bus, the manager's private socket) or edit the user's own configuration the shell reads at its next
  start. A process with those powers can draw over the screen and read the keyboard as well; the session does not claim
  protection against it.
  Tests: `tests/shell/share_picker_peer.sh` (the rule, by session, on socket pairs, with a case for each guard: uid, unit,
  main process, a peer gone during the check; systemd asked for the expected unit's main process by its name; `PEER_UNIT`
  the unit that runs the instance the stand-in asks), `tests/shell/share_picker.sh` (end to end).
- SP2b every wait on the shell is bounded (counter-review of PR #13): after `accepted` the stand-in waits at most 2 s for the
  connection, then removes the socket file and prints nothing (cancelled); after `accepted` the stock picker never starts.
  The shell shows its panel only once connected; a failed connection shows nothing; the panel closes when the stand-in's end
  closes. Connected, the shell writes `<id> wait` every 5 s while the panel is open, then `<id> <selection>` or `<id> cancel`
  once and closes; end of file without an answer, or 15 s without a line, is "cancelled". The user's own choice has no
  deadline.
- SP3 the stand-in validates before printing: the id; the grammar; a `window:` handle present in `XDPH_WINDOW_SHARING_LIST`; a
  `screen:`/`region:` output listed by `hyprctl -j monitors`, a region inside that output's logical size. Anything else prints
  nothing.
- SP4 one picker at a time: a request while a picker is open gets `busy` (cancelled). So does one while a sheet that asks for a password has the
  keyboard, or its keys may still come (`SessionState.securityKeyboard`).
- SP5 locked (owner decision Q15): the stand-in checks the lock itself (Hyprland's `solitaryBlockedBy` LOCK on any monitor, or
  the shell's crash-recovery marker read as the shell reads it, `shell/security/LockMachine.js`: only `unlocked` or
  `unlocked sleeps=<n>` is unlocked, and only while `<n>` is the machine's count of suspends or that count cannot be read) and
  the shell answers `locked`; either
  way the request is cancelled and no picker shows, Grassfield's or stock. Every error counts as locked: `hyprctl` failing or
  silent for 8 s (then with SP2c's notice), output that is not the expected JSON, no monitor, a marker file that exists but
  cannot be read.
- SP6 the panel: tabs "Entire Screen" (one live thumbnail per display, the display's name), "Window" (live thumbnails of the
  windows in `XDPH_WINDOW_SHARING_LIST`, grouped by app, title under each, protected windows greyed with "This window can't be
  shared"), "Selection" (crosshair, region relative to its display); the heading "An app wants to share your screen." (the
  picker cannot know which app); "Remember this choice" unticked at opening (owner decision Q14; opening it ticked when
  xdph passes `--allow-token`, as xdph intends that flag for its picker's "Allow a restore token" box, is built behind
  `SharePickerPanel.followAllowToken` = false and waits for the owner's agreement, see "After rc6" below); Cancel / Share (default once something is selected); double-click shares at
  once. The selected thumbnail wears the one selection ring outside it (Grassfield.Ui's `SelectionRing`, docs/design-system.md
  section 12.13; it was a hand-drawn ring of the selection colour touching the tile).
- SP7 keyboard: arrows move in the grid, Return shares, Esc cancels, Cmd-1/2/3 switch tabs.
- SP8 the recording indicator in the menu bar while an app shares through the portal (xdph's PipeWire streams, ADR-0035 7-9:
  Hyprland's screencast event comes from every capture, the shell's thumbnails too); its menu says what is shared (the
  picker's choice for that stream when it made one), not which app shares it.
- SP9 no acknowledgement within 8 s and the session not locked: the stand-in removes the socket file, then execs the stock
  picker (a late `accepted` finds no socket and shows nothing).

### Acceptance criteria
- A-SP1 (L0) the stand-in's output for each choice parsed by a copy of xdph 1.4.1's parser (`ScreencopyShared.cpp:70-125`)
  gives the intended selection; malformed, foreign-handle, unknown-output and out-of-bounds answers print nothing.
- A-SP2 (L0) channel: a second request while one is open gets `busy`; a shell that closes the socket without an answer gives
  "cancelled"; after `accepted`, killing the shell never starts the stock picker; a wrong id is ignored.
- A-SP2b (L0) bounds: `accepted` and no connection → nothing printed within 2.5 s, socket file gone, no stock picker; a late
  `accepted` after the stand-in fell back → the fake shell's connection fails and no panel is shown; a connected fake shell
  that stops writing → nothing printed within 15.5 s; the fake shell's panel closes when the stand-in exits.
- A-SP3 (L0) locked: with a fake `hyprctl` reporting LOCK, failing, hanging, printing garbage or listing no monitor, and with an
  unreadable marker, the stand-in prints nothing and starts nothing; only the hang posts SP2c's notice.
- A-SP2c (L0, G3) a shell that answers in 2.5 s and a `hyprctl` that answers in 2.5 s still give Grassfield's picker and the
  share; a wait past the bound, an `accepted` with no connection, a refused peer, a shell that hangs up or goes silent each
  post the notice once (English, and French under `GRASSFIELD_LANG=fr`); the user's Cancel, `busy`, `locked` and a lock
  post none (`tests/shell/share_picker.sh`).
- A-SP4 (L1) Chromium "Share screen" in a nested session: the panel shows, a window share streams that window (screenshot of
  the receiving tab), the indicator appears and goes away when the share stops.
- A-SP5 (L1) two displays: a `region:` selection on the second display streams the selected area (coordinates relative to
  that display).
- A-SP6 (L1) shell stopped, session unlocked: the stock picker opens.

### Built in step 7a (ADR-0035 7-1 to 7-8)
- **Stand-ins:**
  - `packaging/session-bin/hyprland-share-picker` (`python3 -I`) and `hyprland-preview-share-picker`, Omarchy's name, which runs it with `--stock-name`.
  - `env-grassfield` puts that directory first in the systemd user manager's PATH, where xdph runs.
- **Shell:**
  - `shell/services/SharePicker.{qml,js}`: IPC target `picker` (`request`, plus the dev hooks `status` and `choose`).
  - `shell/overlay/SharePickerPanel.qml`: popup kind `sharePicker`.
- **The channel as built (SP2, SP2b):**
  - The stand-in's first line on the socket is `<id> list <json>` (since the rc6 fix below, after `<id> options {"allowToken": …}`): xdph's windows as `{handle, class, title, address}`. The address is Hyprland's, in hex, or `""`. The titles never go into a command line (7-2).
  - The shell opens the panel when that line arrives, at most 2 s after `accepted`; otherwise it closes the connection and shows nothing.
  - The shell's answer is `<id> <flags>/screen:<output>` or `<id> <flags>/window:<handle>`.
  - Lines with another id are ignored. A line longer than 4096 bytes, or one that is not ASCII, cancels.
  - `request` answers `refused` to an id that is not 128-bit lowercase hex, or a socket that is not `<128-bit hex>.sock` directly in `$XDG_RUNTIME_DIR/grassfield/picker/`. The stand-in, which always uses that form, then treats it like a missing shell.
- **The panel (SP6, SP7):**
  - "Share Your Screen", "An app wants to share your screen. Choose what it can see.", and Entire Screen / Window as a segmented control.
  - A grid of live thumbnails, three to a row, two rows before it scrolls.
  - Windows are grouped by app name, then sorted by title. A window without an address, or one the shell does not know, shows its app's icon.
  - Remember this choice is unticked at every opening (owner decision Q14; the amendment below, which opens it as xdph's
    `--allow-token` says, is built behind `SharePickerPanel.followAllowToken` = false and waits for the owner's agreement).
  - Cancel and Share. Share is dimmed until a tile is chosen; nothing is selected at first (7-3).
  - Arrows move in the grid, Return shares, Esc cancels, Cmd-1 and Cmd-2 switch the tabs, and a double-click shares.
  - Nothing answers keys or clicks for `panel.alertArmMs` after the panel shows, or after the last key pressed meanwhile (7-8);
    Esc and Cancel always cancel.
  - What is typed for another window later counts for nothing either (common rule 3): a key that is not the panel's own (Tab, an arrow, Return, Space, Esc, Cmd-1 to Cmd-3), or a Return or a Space
    within `panel.alertArmMs` of the key that moved the choice or the focus, starts that time again. The panel is then as when it opened: nothing chosen,
    Remember this choice unticked, the focus on its tiles. The box follows the same rule: a Space right after the Tab that reached it ticks nothing.
- **Cancelled:**
  - when another popup takes the panel's place or a click lands outside it (7-5);
  - when the session locks;
  - when a sheet that asks for a password takes the keyboard: the app can ask again;
  - when the stand-in's end closes (it gave up, or xdph ended: the stand-in notices xdph's end of stdout closing).
- **Not in 7a:** Selection, the recording indicator and the greying of protected windows came in step 7b, below.
- **Tests:**
  - `tests/shell/share_picker.sh`: A-SP1, A-SP2, A-SP2b and A-SP3 against fakes, with a copy of xdph 1.4.1's parser.
  - `tests/shell/share_picker_ipc.sh`: the stand-in and the real service under Quickshell, offscreen, for busy, the wait lines, the stand-in's end, another popup, the lock and refused forms; case 13: a failed connection (no socket file, a refused one, a stand-in that gave up because the shell's answer took over 1 s) does not stop the next request from showing its panel, and no request's socket is left once it ended; cases 1 and 2: the panel (loaded as the Overlay loads it) opens with Remember this choice unticked and unarmed, and is armed after `panel.alertArmMs` with Remember still unticked, though xdph passed `--allow-token` (review of PR #83, MINOR 1).
  - `tests/shell/share_picker_panel`: the panel with real keys and clicks: what is typed for another window shares nothing, chooses nothing and ticks nothing; a
    password sheet takes the panel away.
  - `tests/unit/tst_sharepicker.qml`.
  - A-SP4 to A-SP6 (nested, Chromium) are the integrator's.

### Built in step 7b (ADR-0035 7-9 to 7-14)
- **Selection (SP6):** a third tab (Cmd-3).
  - The chosen display's live preview, with a display chooser when there are several; a drag on it marks the area.
  - The area must be at least `panel.sharePickerMinArea` either way, and its size shows under the preview ("640 × 360 on DP-1").
  - The answer is `<flags>/region:<display>@x,y,w,h` in that display's logical pixels. An area past the display is never answered, by the shell or by the stand-in.
- **Windows that hide from capture (SP6):** Hyprland's effective `no_screen_share`, asked with `hyprctl -j getprop` for every listed window when the panel opens (16 at a time, 1 s each at most). Such a window is greyed with "This window can't be shared" and never answered; no window is answered before Hyprland's answers have come. A query that cannot run greys none (Hyprland still blacks such a window out: 7-13).
- **The recording indicator (SP8):** a status item, `screen-share`, while xdph has a stream (a PipeWire video node named `xdg-desktop-portal-hyprland`); it never gives way when the status area is crowded.
  - Its menu has one row per share, named by what the picker chose for it ("Entire screen: DP-1", "Window: …", "Part of DP-1"), best effort: one new stream and one choice answered in the last 3 s. Otherwise "Screen or window" (a share an app restored with its token, or two at once).
  - Then "To stop sharing, use the app that shares."
  - While the bar is away (over a full-screen window, or on the desktop with a bar that hides there) the indicator stays in view: its glyph on its own capsule of the band's glass at the bar's right inset, coming as the bar leaves and going as it comes back (7-14). It takes no click; the top edge brings the bar back.
- **Tests:**
  - `tst_sharepicker.qml`.
  - `share_picker_ipc.sh`, cases 9-12 (11 with a private PipeWire and a stream made as xdph makes it, `share_picker_ipc.d/fake-xdph-stream.c`; 12 with the getprop answers held by gate files).
  - `share_picker_nested.sh`, check 5.
  - `tst_barhide.qml`: the indicator while the bar is away (7-14).
  - The indicator in a real share (Chromium) is the integrator's.

### One choice for one share (audit of 2026-12-26, A11-05; URR-044, URR-045)

- SP10 an app that asks to keep its choice only while it runs (the portal's persist_mode 1: every browser and every app made
  with a browser's engine) gets xdph's token with the answer, though Remember this choice is not ticked: the answer has the `r`
  flag. The browser shows its own preview with the first capture and gives the token back when the page starts: the picker opens
  once, and the page has the picture at once. The token goes with the app; nothing is written in the permission store, and
  Settings > Privacy > Screen Sharing lists nothing. The menu bar shows every share as before (SP8).
- SP10a an app that asks for more (persist_mode 2, OBS's way) gets the token only from the box, which still opens unticked (Q14).
  So does any app whose mode is not known for certain: the mode not read, or two apps waiting for a choice at once.
- SP10c the panel says so before the choice is given: under the box, "This app can share your choice again without asking until you quit
  it." (`SharePicker.keptUntilQuit`), which is also the description of Share for a screen reader. An app of SP10a is told nothing: there
  the box decides.
- SP10b choosing another screen from the browser's own dialog opens the picker again: the browser asks without the token.
- How the mode is known: xdph gives its picker neither the app nor the mode. `shell/services/SharePicker.qml` keeps
  `busctl --user monitor` running, narrowed to the portal's `SelectSources` call to xdph and to xdph's own answers
  (`SharePicker.js portalAsks`): at the moment of the answer, the only call xdph has not answered is the one the picker is for
  (`untilItQuits`). It reads nothing else of the bus, dies with the shell and is started again 30 s after it ends.
- **What was seen** (2026-12-26, Chromium 159, xdg-desktop-portal 1.22.1, xdph 1.5.0, Hyprland 0.57, a page that calls
  `getDisplayMedia`, in a virtual machine without a graphics card). Before: Share in the browser's dialog closes the first
  capture, starts the page's stream, and opens the picker a second time behind it; until that second answer the page has a stream
  without one picture, which is the white preview of URR-045. After: one picker, and the page's first pictures within seconds.
- **Still to be seen on real hardware**: Google Meet itself (an account), and a capture that goes through a graphics card's
  buffers. The five steps for the owner are in `docs/testing/user-reported-regressions.md`, URR-045.
- **Tests:** `tst_sharepicker.qml` (`test_aChoiceKeptUntilTheAppQuits`); `share_picker_ipc.sh`, case 2b (the sentence).

### The share already chosen: a wireless display (ADR-0118)

- SP11 The person chooses a television and what it shows in Grassfield's own panel (`docs/specs/wireless-display.md`). The program that sends the picture then asks the portal for the screen as any app does, and the picker
  answers for them, without opening, when all of this holds:
  - the panel gave leave at that click, for one display and one process (`SharePicker.allowOnce`), 10 s ago at most;
  - one call only waits at xdph, read from the bus as for SP10. What waits: a call of the ScreenCast portal to xdph (its name, or the connection that owns it) that has no answer yet. xdph gone or started again, nothing
    waits; a call that is 20 s old with no picker open does not count any more;
  - the owner of `org.freedesktop.portal.Desktop` sent it, and its session's path, which the portal makes from the bus name of the program that asks, names a connection of our process or of one that our process started
    (`shell/services/portal-caller.sh`: the bus says the process, the kernel its parent);
  - the display is there and the session is not locked.
- SP11a The answer is the display, without the `r` flag, and the leave ends with it. The menu bar shows the share as every other (SP8).
- SP11b Every other call opens the picker as for any app, with nothing chosen beforehand: a call of another program, several calls that wait, a caller that is not known within 2.5 s. The leave stays for the request it was
  given for, until its 10 s are over; it ends with a call that waits alone and whose caller is not known. While the display is being connected, from the click to the picture and as long as
  a code is typed (`SharePicker.connecting`), one sentence of the picker says that the wireless display being connected asks, that this is not its
  request, or that it may not be. The picker does not name the program: a program of this computer can give itself any app id.
- SP11c Our program never gets a lasting answer, whoever gives it: while it runs, "Remember this choice" is there, and the `r` flag given, only for a request known to be another program's (`SharePicker.program`).
- **Tests:** `tst_sharepicker.qml` (`test_theShareAlreadyChosen`, `test_whatWaitsAtXdph`); `share_picker_leave.sh` (a private bus with a pretend portal and a pretend xdph: another program before, with and after ours, a call
  that goes elsewhere, xdph started again, a lasting choice asked for).

### After rc6: a browser asked several times for one share (the box ticked beforehand: declined by the owner on 2026-11-08)

Owner decision of 2026-11-08: Q14 stays as answered (the box opens unticked). The flag below stays false. The second picker is
gone all the same since SP10 above, which leaves the box alone.
- **Report (owner, rc6):** "when I select the screen to share, the selection prompt comes back several times before it finally
  takes; in Google Meet the preview shows white".
- **Cause:** Chromium's WebRTC capturer (Chrome, Chromium, Electron) captures twice for one share: once for its own picker's
  preview, then again when the page gets the stream, the second time with the restore token the first one got
  (persist_mode 1, kept by the frontend only while the browser runs, for that browser's connection). xdph 1.4.1 gives a token
  only when the picker's answer has the `r` flag (`Screencopy.cpp` onStart, `selection.allowToken`), and the Grassfield panel
  opened with Remember this choice unticked every time (Q14): no token, so every capture of the browser ran the picker again.
  Measured with the real xdg-desktop-portal 1.22.1 and xdph 1.4.1 against the nested session
  (`tests/integration/screencast_restore.sh`, case 1: two picker runs; case 2, with `r`: one).
- **Proposed decision, pending the owner (would amend Q14; until then `followAllowToken` is false and a browser still asks
  twice; macOS model: one choice per share, which the app keeps while it shares; lasting access is listed in
  Settings > Privacy > Screen Sharing, where it is removed):** Remember this choice opens as xdph's `--allow-token` says (xdph's
  `allow_token_by_default`, the default it gives its picker's box): ticked with Omarchy's `xdph.conf`. In the Omarchy session
  that file names `hyprland-preview-share-picker`; it and xdph's stock `hyprland-share-picker` both have an "Allow a restore
  token" box (their binaries' strings). The user may untick it for one share (a browser then asks twice, as before). The
  alternatives: always answering `r` and dropping the box (no way to
  refuse a lasting token), or keeping it unticked (the bug).
- **As built:** the stand-in sends `<id> options {"allowToken": true|false}` (from `--allow-token`) before the list line; the
  shell keeps it for that request (`SharePicker.allowToken`, `SharePicker.js parseOptions`; an older stand-in sends no such line
  and the box opens unticked; an older shell ignores the line). The panel opens Remember this choice from it only while
  `SharePickerPanel.followAllowToken` is true; it is false until the owner agrees, so the box opens unticked.
- **White preview:** not reproduced. A capture streams pictures only while its display draws: frames come with damage, and a
  capture of a display that does not draw streams none (measured: the nested window's output while hidden; the headless
  output with a window drawing streams real pictures, case 2). With one picker per share the browser's stream starts as soon as
  the user shares, instead of after a second picker that blocks xdph's main loop meanwhile (upstream). Owner check below.
- **Tests:** `tst_sharepicker.qml` (parseOptions); `share_picker.sh` (the options line, with and without `--allow-token`);
  `share_picker_ipc.sh` cases 1 and 2 (opens unticked with `--allow-token` while followAllowToken is false, unticked without); `share_picker_nested.sh` check 1
  (the nested shell got `--allow-token`; its guard now lists every display's Quickshell instances: Quickshell 0.3.2's
  `list -p` shows only the caller's display, so the guard refused every run from the main session); `screencast_restore.sh`
  (nested, the real frontend and xdph: the browser's second capture without a picker, pictures not blank, persist_mode 0,
  and persist_mode 2 from a host app the portal cannot name, whose token is stored under the app id ""; each run checked
  isolated from the machine: WirePlumber's "policy" profile, no X display, no system bus, no X11 bell, JACK or realtime module,
  GStreamer limited to four plugins, then no device, audio node or host module in the private PipeWire graph and no sound,
  camera or media device open; every process it starts is stopped on exit, Ctrl-C and SIGTERM). Settings:
  `tst_systembus.cpp` (privacyState lists an unnamed app's grant under ""), `tst_settingsprivacy.qml` (Other Apps listed,
  selected and removed by token; no switch for ""), `settings_dbus.sh` (the same over D-Bus, with Delete). The panel's look
  is not in a nested screenshot (grim did not show it on either output while the test held it
  open): visual NOT verified; its state (unticked, unarmed, then armed) is read by the probe in `share_picker_ipc.sh`.
- **Owner check (NOT VERIFIED here: needs the real browser):** in Chromium, Google Meet > Present > Entire screen: while
  followAllowToken is false the picker still shows twice (tick Remember this choice to make it show once); Share starts the
  presentation and Meet's preview shows the screen. Once the owner agrees and the flag is true, the picker shows once with
  the box ticked.

### Known limitations
A browser's token lasts while the browser runs; an app that asks for a lasting one (persist_mode 2: OBS) keeps the choice across
its launches while Remember this choice is ticked, because xdph passes the picker neither the app nor the mode it asked
(`tests/integration/screencast_restore.sh` case 4); Settings > Privacy > Screen Sharing lists such apps and removes them. A host
app the portal cannot name (xdg-desktop-portal 1.22 names a host app after its `app-*.scope` or `app-*.service` unit when a
desktop entry of that name exists, `src/xdp-app-info-host.c`; otherwise its id is "") has its token kept under the app id "",
measured in case 4: Settings lists those as "Other Apps" and removes them by token (review of the rc6 fix, MINOR 3: it used to
drop them, leaving a lasting grant out of sight); the raw key of an entry is never shown.
A user `xdph.conf` naming another picker is respected; xdph blocks its main loop while any picker runs (upstream), for up to
4 s when the shell dies before connecting and 15 s when it hangs after; the picker and the indicator cannot name the
requesting app. A shell that hangs with its panel open leaves the panel drawn: the stand-in gives up after 15 s, and if the
app asks again the stock picker opens beside the frozen panel (only the stock picker can answer). The indicator shows shares
made through the portal only: a recorder that captures without it (wf-recorder, OBS's own Wayland capture) is not shown
(7-9), and any PipeWire client can light it by naming a video node after xdph (nothing is shared then). An area is drawn on a
preview: about 3 logical pixels of a 1920-pixel display per preview pixel (7-10). A row of the indicator's menu can name another
app's choice when an app restores a share with its token within 3 s of the picker answering a different app that has not
started its stream yet (7-12). While the bar is away the indicator's capsule is drawn on the display, so a share of that
display shows it (7-14).

## 4. Not responding (H1; ADR-0035 D-3; built in step 3)

### macOS reference behavior
No alert. After a few seconds without event processing the pointer becomes the wait cursor over the app's windows; the app's
Dock menu shows "App Not Responding" and Force Quit in place of Quit; Force Quit Applications lists the app with
"(Not Responding)" in red; the system never kills an app on its own.

### Functional requirements
- NR1 the `hyprland-dialog` stand-in (`packaging/session-bin/hyprland-dialog`) takes only Hyprland's exact ANR call in en_US
  or fr_FR (`--title T --text X --buttons B`), tries every " - " split of "{title} - {class}" against Hyprland's client
  list, and with exactly one (split, client pid above 1) match reports (its own pid, that pid, "c:" class, "t:" title, "i:"
  Hyprland instance) to `anr report` and then `exec`s `sleep infinity` (same pid, silent, nothing forked) until Hyprland
  kills it; every other call, and every case below, `exec`s the stock dialog with the same arguments.
- NR1b the shell accepts a report only for a pid above 1, a class, its own Hyprland instance, and a window that no other pid
  it knows shares class and live title with (ADR-0035 decision 3-1); otherwise it answers `refused` (the reason goes to the
  journal) and the stand-in runs the stock dialog. An untitled window ("(unknown)" / "(inconnu)" in Hyprland's text) is
  matched by its empty title and reported with it.
- NR2 the shell marks that pid as not responding while one of its stand-ins lives: Stop an App (Force Quit before lot 6;
  cahier R-4.8.5: its button and the Dock's item say Stop, fr « Arrêter ») lists the app with "(Not
  Responding)" (destructive colour); the selection follows a window, not a row: the user's choice is kept, and before the
  user moves it the panel selects the first such app and never moves away from the app shown; the app's Dock menu starts with a disabled "App Not Responding" item and offers "Force
  Quit" in place of "Quit", for the marked processes only (Option + Force Quit: all of the app's); the app menu keeps "Quit"
  (owner decision Q16). At the confirmation a pid that no longer owns a window of the chosen class (pid reuse) is not
  killed, and a notice says "The app had already quit."; the others are.
- NR3 the mark clears within 1 s of the stand-in's end (the app answered, closed, or was killed): the shell waits for the
  stand-ins with one util-linux `waitpid` (pidfds, no polling; `kill -0` every 250 ms only where waitpid is missing)
  (adr/shell-core-ADR-0035-waitpid.md, `tests/shell/not_responding_wait`).
- NR4 no alert, no sound, no focus change. `misc.anr_missed_pings = 3` (about 4.5 s).

### Acceptance criteria
- A-NR1 (L0, `tests/shell/hyprland_dialog.sh`) the stand-in with fake `qs`, `hyprctl` and stock dialog: en and fr texts
  parsed, titles with " - ", a leading "-" or a newline, a class with " - "; ambiguous (two processes, an app named to
  match another split), other-locale, malformed, refused, unanswered (10-s deadline, ADR-0035 decision 3-16: a slow shell
  under load is waited for, no shell ends the call at once) calls exec the stock dialog with the
  same pid and arguments; spawned by a double fork as Hyprland spawns it, the pipe stays open after "ok" and ends when the
  stand-in is killed; the texts match the installed Hyprland. (L0, `tests/shell/anr_ipc.sh`) the stand-in through the real `qs ipc` to
  the real service in an offscreen Quickshell: marked, cleared within 1 s, the shell's own refusals, a rename that lifts an
  ambiguity.
- A-NR3 (L0, `tests/unit/tst_notresponding.qml`) two processes of one app with the same class and title: refused; a pid
  reused between mark and confirmation: Force Quit refuses.
- A-NR2 (L1, `tests/shell/anr_nested.sh`) a foot window stopped with SIGSTOP in a nested session is marked within 12 s and no
  stock dialog opens; SIGCONT clears the mark, and so does killing the stopped app.

### Known limitations
No wait cursor (Hyprland only tints the window); the ANR state is known only through Hyprland's dialog call. A shell restarted
while an app hangs loses the mark until the app answers or closes (Hyprland runs its dialog once per hang); Force Quit still
lists the app. A Hyprland release that changes the texts makes the stand-in fall back to the stock dialog, and so does an app
without an app id (class "(unknown)") or a window that cannot be told apart. A nested Hyprland that crashes while an app hangs
leaves the stand-in waiting (it holds nothing) until logout; the real session's unit takes it down with Hyprland.

## 4b. Hyprland's config errors (H8, H9; ADR-0035 D-2; the notice built in step 3, not active on Hyprland 0.56.2)

### macOS reference behavior
macOS has no user-edited compositor configuration; a setting that cannot be applied is reported in words in a notification,
never as a red bar over the screen.

### Functional requirements
- CE1 Hyprland's error bar stays on: no Grassfield file sets `debug.suppress_errors` (ADR-0035 decision 3-15). Under the Lua
  config of Hyprland 0.56.2 `hyprctl configerrors` is empty (measured: every dispatch is an `eval`, which clears the
  errors, and the shell dispatches at start and after each reload), so the shell has no source to show them instead.
- CE2 the shell reads `hyprctl -j configerrors` when it starts and after every `configreloaded` event; each new non-empty
  set of errors posts one notice "Some settings could not be applied" whose body lists the first three lines as text, then
  "and N more"; the same set after a reload posts nothing; a reload that leaves no error withdraws the notice. No terminal,
  no journal (decision 3-6); the shell logs the count, never the lines. On 0.56.2 the answer is always empty and no notice
  shows. The query is stopped after 5 s and its answer is read up to 256 KiB (stability audit ST-C07, ST-C13;
  `ConfigErrors.js` `bounded`, `tests/shell/tool_bounds`): a compositor that does not answer, or answers without end, changes
  nothing and is asked again at the next reload.

### Acceptance criteria
- A-CE1 (L0, `tests/unit/tst_configerrors.qml`, `tests/shell/config_errors.sh`) Hyprland's reply parsed (none: `[""]`),
  anything else ignored; one notice per new set, withdrawn when empty, three lines shown as text ("<eof>" kept); a reload
  during a read is read once more.
- A-CE2 (L0, `tests/shell/session_input.sh`) no Grassfield config file sets `suppress_errors`. (L1, integrator) a broken
  config line in the nested session shows Hyprland's bar.

### Known limitations
Hyprland's bar, not a Grassfield notice, shows config errors on 0.56.2 (CE1); its runtime Lua errors (a binding's callback
that fails) and its other toasts stay Hyprland's too (ADR-0035 D-2).

## 5. Password prompts (gcr, udiskie, NetworkManager, KIO; S1–S4, S6, S8, K1; ADR-0035 D-9, D-12; owner decisions Q1, Q10–Q12)
Needs the amendment of the security rule (text in ADR-0035 D-9, owner decision Q12): applied in step 9a (the project's working rules,
master-prompt R12, ADR-0010 "Amendment 2026-10-31"), in force from the integrator's merge of the step 9a pull request, with the owner's agreement on that step; R12 applies (opus
PASS, fail closed where a secret is involved, nothing logged). Step 9a builds the bridge, its socket protocol (below) and
its unit; step 9b the shell's queue and secret sheets for gcr's `password` and `confirm` prompts (ADR-0035 "Delivered in
step 9b", decisions 9-15 to 9-22); step 9c udiskie's helper and the NetworkManager agent (planned as 9d, merged into 9c by
this step's brief; ADR-0035 "Delivered in step 9c", decisions 9-25 to 9-35); step 9e KIO's password server (ADR-0035
"Delivered in step 9e", decisions 9-36 to 9-50).
From 9b the shell connects in the session: gcr's prompts (gnome-keyring, pinentry-gnome3, gcr-ssh-agent) are drawn by the
shell; from 9c also an encrypted removable disk's password (udiskie) and NetworkManager's Wi-Fi secrets; from 9e the
passwords of network locations that KIO asks for (Files, the D-4 panel, any KF6 app); from step 10 BlueZ's pairing steps (section 8),
in the same queue and sheet.

### macOS reference behavior
System-modal alert centred on the active display, above every window, never on the lock screen: the requesting app's icon,
bold title, a message naming the requesting app ("“App” wants to use your confidential information stored in “item” in your
keychain."), a secure password field, a check box where relevant ("Remember this password in my keychain"), buttons "Deny"
and "Allow" (default) or "Cancel"/"OK". A wrong password shakes the alert and clears the field. Not visible to screenshots or
screen sharing. It does not look like the administrator authorization dialog. Encrypted disk: "Enter a password to unlock the
disk “Name”." with "Remember this password in my keychain", Cancel / Unlock. Server: "Enter your name and password for the
server “X”." with "Remember this password in my keychain", Cancel / Connect.

### Functional requirements
- SC1 `grassfield-prompter` (C++/Qt 6 and libgcr-4) owns `org.gnome.keyring.SystemPrompter` while the shell is connected
  (requested without `ALLOW_REPLACEMENT`, so nobody can take it away; queued behind a stock gcr-prompter that still holds it,
  which frees it 10 s after its last prompt); libgcr runs `BeginPrompting`/`PerformPrompt`/`StopPrompting` and the `sx-aes-1`
  exchange.
- SC2 (built in step 9b: `shell/security/SheetQueue.qml`, ADR-0035 9-15) one queue in the shell for every secret sheet and the polkit sheet: one sheet on screen at a time, in arrival order; a new
  request never takes the keyboard from the sheet on screen (the polkit sheet's `WlrKeyboardFocus.Exclusive` stays where it is,
  `shell/security/polkit/AuthAgent.qml:241`) and is shown only after that sheet is answered or cancelled; a request withdrawn by
  its caller (`StopPrompting`, `CancelGetSecrets`, BlueZ `Cancel`, the KIO client gone) leaves the queue unseen; at most 8
  secret requests wait, the 9th secret request is answered "cancelled" (the bridge never sends a 9th: an application's
  request past its share waits in the bridge, section 5 "Rules"); a polkit request always queues, whatever the count.
- SC3 look and identity: a secret sheet is not the authorization sheet: no lock-and-shield glyph, never the title
  "Authentication required"; a fixed top row with the requester's icon and name that only the bridge fills, from the pidfd of
  `GetConnectionCredentials` (`ProcessFD` → PID → `/proc/<pid>/exe`, the pidfd checked alive after the read; trusted only when
  the executable and its parent directories are root-owned and not writable by the user, mapped only to a root-owned desktop
  entry; "Vault" for gnome-keyring (fr « Coffre »; the Grassfield lexicon, cahier R-4.8.5, lot 6 of ADR-0068: "Keyring" /
  « Trousseau » before; the role stays `keyring`, R-4.8.3; "Vault" being Grassfield's word, the vault's sheet says so in a
  plain line under the title, "Asked by your Vault, the password store of this session.",
  which no app can write: an app's own line quotes its name, "Asked by the app “<name>”." (security review of the UI audit's
  wave 7, low 1: an app named after the vault's sentence once got the vault's exact line), and the program the bridge resolved, gnome-keyring, the name its own text uses, is
  under the sheet's Details since the UI audit of 2026-12-09, section 10.5; "Requested by gnome-keyring" before), "GnuPG" for
  gpg-agent, "SSH" for gcr-ssh-agent, "KIO" for KIO's worker executable
  `/usr/lib/kf6/kioworker` (role `kio`, step 9e, only while every file it maps executable is trusted: security review of
  step 9e, MINOR-2), each only for a process in the bridge's own mount and user namespaces (as an app's row: the
  integrator's review of PR #95); "Disks" for udiskie's helper `grassfield-askpass` in any namespaces (udiskie's unit runs
  it in its own, decision 9-26 amended); anything
  else, or no `ProcessFD`, "Unidentified program" and the path); then the caller's `title`, `message`, `description`
  as plain text, flattened (no character that draws nothing or an empty place: ADR-0035 9-13, amended on 2026-12-31) and capped, in the
  secondary style, framed and introduced as the caller's; the sheet's own title is never cut, a name in it is cut
  past two lines as drawn, there and in the line that introduces the caller's text, and its own quotation marks are apostrophes
  (`SecretSheetModel.titleName`); only when the sheet is taller than the screen the caller's text loses lines, its description's first and no more than it takes, so that the title and the buttons stay in sight; `warning` in red in that
  frame (step 9b, decision 9-18: under the field it read as the sheet's own error); a secure field (`password-new`: New and
  Verify fields and a strength bar from the length, decision 9-17); `choice-label` as a check box; the buttons are always
  Grassfield's "Cancel" and "OK", never the caller's `continue-label` / `cancel-label` (step 9b, decision 9-16); a `confirm`
  prompt has no field. Built in step 9b as an alert (`shell/security/secret/SecretSheet.qml`, decision 9-18), since the UI
  audit of 2026-12-09 (section 10.5) the one form of every alert (Grassfield.Ui's AlertFrame, shared with the authorization
  sheet, which keeps its own content: the lock and its fixed title; decision 9-18 amended): its fields one style and one height
  (`panel.alertFieldHeight`), its buttons stacked, the default on top, when they do not fit, the program behind the plain
  "Asked by …" line under Details, a little above the middle, the alert's entrance with its dim. A
  confirmation is always shown held, no key answering it before a click past the guard (decision 9-23); Return in New moves
  on to Verify, and an empty new password is sent only from OK (decision 9-24).
- SC3b the row names the program whose process opened the bus connection, not proof of whose code is asking (opus review
  of step 9a, MINOR-2; ADR-0035 9-4, 9-14): "Vault", "GnuPG" and "SSH" can be made to ask by any program of the user,
  with text of its own. Under such a row (`onBehalf`) the caller's text is shown as unverified text from another program
  (the secondary style, introduced as such, for example "Another app sent this message:"), never as the Vault's,
  GnuPG's or SSH's own words, never in the title's place, and nothing in the sheet vouches for it.
- SC4 (built in step 9b: `shell/security/secret/SecretAgent.qml`, decisions 9-19, 9-22) security rules of the polkit sheet: nothing over the lock (a request that arrives while locked waits and is shown after
  the unlock without the keyboard until a click 500 ms after it appears); the field is cleared after each answer and on close;
  `ImhSensitiveData`: the input method is told neither its text nor the caret's place, and uses the layout of the keyboard alone (security.md, "Password fields"); Esc and Cancel answer "no"; the shell never logs any field. The surface's layer namespace
  `grassfield-secret` is hidden from screen sharing by a session layer rule (`no_screen_share`, accepted for layers by Hyprland
  0.56.2, `src/desktop/rule/layerRule/LayerRuleEffectContainer.cpp:23`).
- SC5 socket protocol (bridge ↔ shell): one JSON object per line, versioned (`prompter/1`); the bridge accepts only the shell
  (uid and cgroup checked). What can be wiped: the shell clears the field and drops its references and sends the password once;
  the QML strings the JavaScript engine made cannot be zeroed and may stay in the shell's heap until reused (known limitation,
  as for the polkit sheet today); the bridge reads the password into a buffer it zeroes after handing it to libgcr or to the
  D-Bus reply.
- SC6 fallback: shell not connected → the bridge releases the name (the stock gcr-prompter is activated for the next prompt) and
  unregisters its NetworkManager agent (built in step 9c: registered only while a shell that draws kind `nm` is connected,
  and again when NetworkManager comes back on the bus, decision 9-27); it takes them again when the shell reconnects; a
  request in flight when the shell disconnects is answered "no" (gcr: cancelled; NetworkManager: `NoSecrets`; KIO: its
  AuthInfo unmodified, then `org.kde.kpasswdserver6` is released 1 s later, step 9e, decisions 9-36, 9-37).
  The bridge itself (stability audit 2026-12-30): a bridge that found no system bus at its start (the bus was itself starting
  again) looks for it after 5 s, twice as long each time, every 5 minutes at the slowest; once it is there the bridge exits 1,
  as it does when that connection closes, and its unit starts it again with the NetworkManager and Bluetooth agents (ST-B10:
  they were missing for the rest of the session). A bridge whose thread stops going round is ended and started again by its
  unit (`WatchdogSec=60`; ST-B03): it says "alive" from its event loop every 20 s (`apps/watchdog.h`), so 40 s without a
  turn end it; its longest known waits there are the greeting of a bus it connects to (GDBus's 25 s) and calls of 1 and 2 s.
- SC7 udiskie (built in step 9c: `bridges/prompter/src/askpass.cpp`, decisions 9-25, 9-26): `grassfield-automount.service`
  runs udiskie (through `packaging/bin/grassfield-automount`, which holds it while the session is locked) with `--password-prompt "/usr/lib/grassfield/grassfield-askpass udiskie {device_presentation}"`;
  `grassfield-askpass udiskie <device>` opens a gcr prompt (title "Encrypted Disk", message "Enter a password to unlock the
  disk “%1”." with the device flattened; French with the system catalog), prints the password and a newline on stdout
  straight from gcr's secure memory, exit 0; cancel or a prompt that ends without an answer: no output, exit 1 (udiskie then
  leaves the disk locked); wrong arguments or stdout a terminal: exit 2 before asking; no prompt possible: exit 3. No
  "Remember this password" check box: udiskie's command interface cannot carry the choice back (its cache follows its own
  configuration). The bridge names the helper `disk` ("Disks"), on someone's behalf: any program can run it with a disk name
  of its own (SC3b). Files uses the same command for a locked volume clicked in its sidebar (Files audit, E1.4): it runs
  `udiskie-mount --quiet --recursive --password-prompt "…"`, whose standard output goes to `/dev/null` and whose error lines are all it
  reads. The passphrase goes from the helper to udiskie, never to Files.
- SC8 NetworkManager (built in step 9c: `bridges/prompter/src/NmAgent.{h,cpp}`, `NmSecrets.{h,cpp}`, decisions 9-27 to 9-35):
  the bridge's secret agent answers `GetSecrets` for `802-11-wireless-security` (WPA/WPA2 `psk`, WPA3 `psk`, WEP
  `wep-key<wep-tx-keyidx>`) and `802-1x` (the password, an EAP method that takes a name and a password, the connection's
  username shown read-only: NetworkManager keeps only secrets from an agent's reply, opus review of step 9c) of a Wi-Fi connection, when
  the flags allow interaction, with the sheet's Wi-Fi alert ("The Wi-Fi network “%1” requires a WPA2 password." / "… a WPA3
  password." / "… a WEP password." / "… requires WPA2 enterprise credentials.", "Asked by this computer’s network service."
  (NetworkManager under Details), "Username: …"
  for enterprise (read-only), Show password (never selectable or copyable, 9-34), Cancel / Join; the sentence takes up to three
  lines), and after a refused password (`REQUEST_NEW`: the prompt's `retry`) "The password was not accepted. Type it again.", or
  for enterprise "The network’s server could not be verified, or it refused this account." (audit 2, A2a-01 and A2a-07), always
  held until a click
  past the guard (9-28); Join answers the secrets, Cancel
  `UserCanceled`; `CancelGetSecrets` closes it (shown or queued, `AgentCanceled`); a request unanswered after 110 s is
  withdrawn (`NoSecrets`, NetworkManager stops waiting at 120 s); `SaveSecrets` is refused (`Failed`: nothing is stored in
  Grassfield, so NetworkManager asks another agent) and `DeleteSecrets` succeeds; NetworkManager keeps system-owned secrets as
  the connection says. It accepts calls only from the current owner of `org.freedesktop.NetworkManager` on the system bus,
  asked when each call arrives; other callers get `PermissionDenied` and no sheet. Without interaction allowed, for VPN, wired
  802.1X, EAP-TLS, LEAP, OWE, an enterprise connection without a stored username: `NoSecrets` without a sheet. VPN: NetworkManager shows no VPN dialog itself (an agent like
  nm-applet runs the VPN plugin's auth dialog, which this one does not), so a VPN that needs secrets at connect time fails,
  as it does today.
- SC9 KIO network passwords (ADR-0035 D-12 b; built in step 9e: `bridges/prompter/src/KioServer.{h,cpp}`, `KioAuth.{h,cpp}`,
  decisions 9-36 to 9-50): the bridge serves `org.kde.KPasswdServer` at `/modules/kpasswdserver` (`checkAuthInfoAsync`,
  `queryAuthInfoAsync`, `addAuthInfo`, `removeAuthInfo`, the two result signals; KIO's types, its AuthInfo
  `(ysssssssssbbbba{s(siv)})` read with bounds; the LEGACY `ay` methods not served) and holds `org.kde.kpasswdserver6`
  (flags 0: queued behind kiod6 when kiod6 holds it, replaced by nobody) only while a shell that draws kind `kio` is
  connected, or while kiod6 runs without it (9-36); it keeps kpasswdserver's rules (sequence numbers, the session cache and
  its quirks, one prompt per window and per server, checks that wait for a query of their server, the user's Cancel kept, a
  changed name moving its entry) and shows the server sheet: "Enter your name and password for this server.", the server
  on a line of its own under it, always whole (a host name only, 9-42; since 2026-12-25: cut at the end of the title, two sheets could
  not be told apart), who asked from the caller's credentials ("Asked by the file service for an app." for KIO's worker, KIO under
  Details, running only
  trusted code, an app's name, or an unidentified program and its executable, 9-43), the realm framed as the server's
  unverified words, the name field (read-only or absent as the caller says; a field of its own, unlike a network's read-only
  username), the password field (no Show password), Remember this password (offered when the caller offers it; off at first,
  on when the keyring already holds one, 9-41), a line under it when the keyring that would keep it has no password ("Your
  vault has no password: a password remembered here is stored unencrypted on this computer.", lot 6; known only for
  gnome-keyring, 9-45), Cancel / Connect (a password, and a name when asked, 9-47); after a failed login "The name or
  password was not accepted. Try again." (the worker's own message never shown, 9-40); always held until a click past the
  guard (9-38). Remembered passwords go to the Secret Service through libsecret (schema `org.grassfield.NetworkPassword`,
  9-44), never through KWallet's API, only when the user ticked Remember; in the Grassfield session the Secret Service stays
  gnome-keyring's (ADR-0035 Q17-b); bridge down or no shell → D-Bus activation starts kiod6 (KDE's dialog, as before),
  except after kiod6 started while the bridge held the name: kiod6 never takes it then (it registers its names only when it
  starts), so the bridge keeps it and answers "nothing" at once until kiod6 leaves the bus (9-36, security review of step
  9e, MINOR-1).
- SC9b results go to the caller only (counter-review of PR #13, minor; built in step 9e): kpasswdserver broadcasts
  `checkAuthInfoAsyncResult` and `queryAuthInfoAsyncResult`, credentials included, to every listener on the session bus (KIO
  `src/core/org.kde.KPasswdServer.xml:4-15`, `src/kpasswdserver/kpasswdserver.cpp:330, 852, 883`); the bridge sends each
  result as a signal addressed to the caller's unique name (`g_dbus_connection_emit_signal` with a destination, after the
  method reply that gave the requestId), which KIO's real client receives unchanged (`tests/security/kio_passwd.sh`). A
  cached credential goes only to the connection that asks; any same-user process can still ask for one by its URL, as with
  kpasswdserver today (upstream protocol, known limitation). Addressing keeps results from match rules and eavesdropping,
  not from a bus monitor: a same-user process that calls `BecomeMonitor` (the session bus allows it to any connection of
  its user) sees every message, a targeted result and its password included, as it sees every other secret on the session
  bus (the reviewer's probe; known limitation, security review of step 9e, NIT-1).
- SC9c never blocks on itself (counter-review of PR #13, minor; built in step 9e): storing into a locked keyring makes
  gnome-keyring ask through gcr's prompter, which is the bridge. The bridge therefore stores with libsecret's asynchronous
  calls (`secret_password_storev_binary` with a callback on its GLib main context), answers `addAuthInfo` at once, looks
  remembered passwords up asynchronously too (a check unlocks the keyring when an item is there; a query searches without
  unlocking), and makes no synchronous call that can cause a prompt; the unlock prompt then takes its turn in the queue
  (`kio_passwd.sh`: addAuthInfo answered in milliseconds with the keyring locked, the unlock prompt in the shell, other
  calls answered meanwhile). A call that may hold one of gnome-keyring's unlock prompts is never cancelled while that
  Secret Service runs (gnome-keyring 51.1 aborts when an unlock prompt waiting behind another is dismissed); a store holds
  one of 8 places for at most 120 s; the stores and searches sent to a Secret Service that leaves the bus end at once
  (ADR-0035 9-50). A password that a keyring without a password would change (`apps/vaulttext.h`, `docs/specs/passwords.md`)
  is not stored: it stays in the session's cache, while its window lives when it has one.
- SC10 the Secret Service handover (ADR-0035 D-12, owner decision Q17-b, step 2c; `grassfield-secrets-handover`, a user unit
  the session starts before the shell). Nothing for the user to do. At the session's start a ksecretd left over from an
  earlier session that still holds `org.freedesktop.secrets` is made to quit, so apps opened from the Dock find the keychain;
  the shell waits for that at most 10 s. Once per user, everything KWallet holds is copied into the keychain: the passwords
  that libsecret clients (Chromium, git helpers) saved while it held that name, and KWallet's own entries, which QtKeychain
  apps now look up in the keychain (ADR-0035 decision 2c-10); never over an item the keychain already holds (of two items
  with the same attributes, the most recently changed; never an empty value, nor, when the keychain has no password, one
  that its text file would change: `apps/vaulttext.h`, `docs/specs/passwords.md`). KWallet keeps its copies. A user whose own
  `kwalletrc` gives the Secret Service back to KWallet is left alone. KWallet asks for its password only when something must
  move and the wallet is locked (its own dialog, K2), the keychain only when it is locked or does not exist yet, and the
  handover asks at most once, ever (decision 2c-9). The notices name the Vault (design-system section 13; the UI audit of
  2026-12-09, section 10.5). When something moved, one notice: "Saved passwords moved to your Vault" / "Passwords that apps
  had saved elsewhere on this computer are now in your Vault, with your other saved passwords." A refused or unanswered
  question ends it for good, with one notice: "Saved passwords not moved to your Vault" / "Passwords that apps had saved
  elsewhere on this computer stay where they were, outside your Vault. Apps that used them may ask you to sign in again." An
  error after a question ends it for good too ("incomplete"), with one notice: "Saved passwords not all moved" / "The move to
  your Vault stopped part way. Passwords already moved stay in your Vault; the others stay where they were. Apps that used
  them may ask you to sign in again." A peer that is not the expected program, or an error before any question, leaves
  everything as it was, says nothing, and the handover runs again at the next session.
  No item, label or value is logged; the helper is not dumpable and its unit allows no core file and no swap. Code quality:
  `just check-tidy` covers the compositor only; the helper is built with `-Wall -Wextra` (no warning), its tests run under
  ASan and UBSan, and a one-off clang-tidy run with the compositor's checks (`clang-analyzer-*`, `bugprone-*`,
  `performance-*`; 2026-10-27, LLVM 23.1) found no analyzer finding; the two findings worth a change were fixed (sizes
  narrowed to int, a const local that blocked a move), and what remains is Qt's own idiom (static `QStringLiteral`
  constants, `S_IW*` bit masks, a `QDBusArgument` operator returning its argument, an enum's base type).

### prompter/1 protocol (bridge and shell; built in step 9a, ADR-0035 decisions 9-1 to 9-13; kind nm and role disk in step 9c, 9-26 and 9-33; kind kio and role kio in step 9e, 9-38 to 9-47; kind bluetooth and message progress in step 10, 10-5)
Transport: the Unix stream socket `$XDG_RUNTIME_DIR/grassfield/prompter.sock` (directory 0700, socket 0600), served by
`grassfield-prompter`; UTF-8 JSON, one object per line, ended by a line feed. The bridge accepts one peer at a time, only
one that runs as the user and whose cgroup is the unit named by the bridge's `--peer-unit` (`grassfield-security.service`
since ADR-0041 S3, where the sheets run beside the polkit agent; `grassfield-shell.service` before) and which, in a session,
is that unit's main process as systemd says at check time (rc7 audit R7-SEC-02; docs/specs/security.md, private sockets),
read race-free through `SO_PEERPIDFD` on Linux 6.5 and later. A refused peer gets `{"type":"error","code":"refused"}`, a
second shell `{"type":"error","code":"busy"}`, and the connection is closed. Nothing secret flows from the bridge to the
shell; the shell sends a password once, in its answer, and the bridge decodes it straight into gcr's secure memory.

Bridge to shell:
- `{"v":"prompter/1","type":"hello","bridge":"<version>","kinds":["password","confirm"],"max":8}`: first line, at once; `kinds`
  goes on with `"nm"` when the bridge's NetworkManager agent runs (it has a system bus, step 9c), `"kio"` when its KIO
  password server runs (step 9e) and `"bluetooth"` when its BlueZ pairing agent runs (it has a system bus, step 10).
- `{"type":"name","state":"released"|"queued"|"owned"}`: after the shell's hello and at every change of
  `org.gnome.keyring.SystemPrompter`'s ownership (queued: another process holds it, usually the stock gcr-prompter for 10 s
  after its last prompt; the bridge gets it when that process lets it go).
- `{"type":"prompt","id":"p<N>","kind":"password"|"confirm","requester":{...},"texts":{...},"choice":{...}|null,
  "passwordNew":bool,"strength":bool}`:
  - `id`: `p` and a decimal number, never reused while the bridge runs;
  - `requester`: `role` (`app`, `keyring`, `gnupg`, `ssh`, `disk`, `kio` or `unidentified`), `name` (the desktop entry's
    unlocalised `Name` for `app`, empty otherwise: the shell names `keyring` "Vault", `gnupg` "GnuPG", `ssh` "SSH", `disk`
    "Disks", `kio` "KIO" and `unidentified` "Unidentified program" in its own translated words), `desktopId` and `icon` (the
    entry's, for `app`), `path` (the caller's executable when known, shown in the secondary style for `unidentified`),
    `identified` (true for `app`, `keyring`, `gnupg`, `ssh`, `disk`, `kio`), `onBehalf` (true for `keyring`, `gnupg`, `ssh`,
    `disk` and `kio`: these programs
    ask for others and any program of the user can make them ask, so the caller's text under the row is another program's
    unverified text, SC3b; `disk` is `/usr/lib/grassfield/grassfield-askpass`, udiskie's password command, step 9c). Only the bridge fills it, from the caller's bus credentials (SC3); it names the program whose process
    opened the connection: an `app` row only for a process that is not traced and runs nothing but trusted code;
  - `texts`: `title`, `message`, `description`, `warning`, `continue`, `cancel`: the caller's own text, plain, on one line,
    capped (title 128, message 256, description 1024, warning 256, buttons 32 UTF-16 code units, an ellipsis when cut);
    empty when the caller set none (the shell then uses its own words, "OK" and "Cancel");
  - `choice`: the check box (`label`, capped at 128, and `chosen`, its initial state) or null when there is none;
  - `passwordNew`: a new password (New and Verify fields); `strength`: show the strength meter (both only for `password`).
- `{"type":"prompt","id":"p<N>","kind":"nm","network":{"ssid":"...","security":"wpa"|"wpa3"|"wep"|"enterprise",
  "identity":"..."}}` (step 9c): a NetworkManager request, sent only for a call whose sender is the current owner of
  `org.freedesktop.NetworkManager` on the system bus, so it carries no requester object (the shell draws its own row:
  "Wi-Fi", "Asked by this computer’s network service."); `ssid` the connection's SSID, plain, at most 64 UTF-16 code units, never empty,
  shown only as a quoted field of the sheet's sentence; `security` WPA/WPA2 Personal, WPA3 Personal, WEP or WPA2 Enterprise;
  `identity` the connection's own username for `enterprise`, never empty there (a connection without one is not asked),
  shown read-only (NetworkManager keeps only secrets from an agent's reply), empty otherwise.
- `{"type":"prompt","id":"p<N>","kind":"kio","requester":{...},"server":"<host>[:<port>]","login":{"name":"...",
  "nameMode":"edit"|"fixed"|"none","realm":"...","retry":bool,"remember":"none"|"off"|"on",
  "keyring":"protected"|"unprotected"|"unknown"}}` (step 9e): a KIO request; `requester` as a gcr prompt's (resolved from
  the caller's credentials; KIO's worker is `kio`); `server` the URL's host in its ASCII form, lower case, letters, digits,
  '-', '_' and dots, or an IPv6 address in brackets, and its port: never free text (the shell refuses anything else);
  `name` the name field's first text (the caller's user name, else the remembered one), at most 256 UTF-16 code units;
  `nameMode` editable, shown only (the caller's readOnly) or absent (`hide-username-line`, then `name` is empty); `realm`
  the server's own words, plain, at most 256 units, shown framed as unverified; `retry` the worker says the last name and
  password failed (its message itself is never sent); `remember` "Remember this password" not offered, off or on at first;
  `keyring` the protection of the keyring that would keep a remembered password ("unknown" when `remember` is "none").
- `{"type":"prompt","id":"p<N>","kind":"bluetooth","device":{"name":"...","address":"XX:XX:XX:XX:XX:XX","icon":"..."},
  "pairing":{"mode":"pin"|"passkey"|"display-pin"|"display-passkey"|"confirm"|"authorize"|"authorize-service","code":"...",
  "entered":0-6,"service":"...","uuid":"..."}}` (step 10): a BlueZ pairing step, sent only for a call whose sender is the
  current owner of `org.bluez` on the system bus, so it carries no requester object (the shell draws its own row, role
  `bluetooth`); `name` the device's Alias (else its Name, else its address), plain, at most 64 UTF-16 code units, never
  empty, shown only as a quoted field of the sheet's sentence; `address` the device's, upper-case hexadecimal, from the
  object path bluetoothd gave; `icon` one of "", `keyboard`, `mouse`, `gamecontroller`, `headphones`, `speaker`, `phone`,
  `laptop`, `display`, `printer`, `camera` (each a Grassfield glyph); `mode` the Agent1 method: `pin` (RequestPinCode) and
  `passkey` (RequestPasskey) ask for a code, `display-pin` (DisplayPinCode) and `display-passkey` (DisplayPasskey) show one to
  type on the device, `confirm` (RequestConfirmation) shows one to compare, `authorize` (RequestAuthorization) and
  `authorize-service` (AuthorizeService) ask to allow an incoming pairing or service; `code` the passkey as 6 digits for
  `display-passkey` and `confirm`, the PIN (1 to 16 ASCII letters and digits) for `display-pin`, "" otherwise; `entered` the
  digits typed on the device for `display-passkey` (0 to 6), 0 otherwise; `service` (`audio`, `remote-control`, `headset`,
  `hands-free`, `file-transfer`, `object-push`, `network`, `input`, `phonebook`, `messages`, `serial`, `dial-up` or `other`)
  and `uuid` (canonical, lower case) for `authorize-service`, "" otherwise.
- `{"type":"progress","id":"p<N>","entered":0-6}` (step 10): the digits typed on the device changed for a `display-passkey`
  request the shell holds; the shell updates that request and nothing else. One for an id the shell does not hold is ignored
  (it crossed the shell's answer); one for an id it holds that shows no passkey closes the connection.
- `{"type":"cancel","id":"p<N>"}`: the request is withdrawn (its caller stopped prompting or left the bus, NetworkManager
  cancelled it or left the bus, bluetoothd cancelled it, left the bus or reported the device paired, its answer's time ran
  out, or the bridge cancelled it after a wrong answer): the shell removes its sheet, shown or still queued, and does not
  answer it.
- `{"type":"error","code":"<code>","message":"<text>"}`: `refused`, `busy`, `version`, `bad-line`, `too-long`,
  `unknown-type`, `bad-answer`.

Shell to bridge (at most 16 KiB per line):
- `{"v":"prompter/1","type":"hello","shell":"<version>","kinds":[...]}`: the first line, once; `kinds` lists what the
  shell draws. The bridge asks for the name only after it, and sends only requests of a listed kind (another kind is
  answered "cancelled" to its caller without reaching the shell).
- `{"type":"answer","id":"p<N>","result":"ok"|"cancel"|"refused","password":"...","choice":true|false,"identity":"..."}`:
  `password` only for a `password`, `nm` or `kio` request answered `ok` (at most 4096 bytes of UTF-8 after decoding; an empty
  one is a password for gcr, never for `nm` or `kio`); `choice` only when the prompt had a check box (never for `nm`; for
  `kio`, Remember this password, only when offered); `identity` only for a `kio` request of `nameMode` "edit" answered `ok`
  (not empty, at most 1024 bytes), never for `nm` (NetworkManager keeps only secrets: an `nm` answer with a name cancels its
  request). `refused` is the shell's own refusal (beyond its bound of 8, or without a queue) and carries nothing: gcr gets
  "cancelled", NetworkManager `NoSecrets`, never the user's `UserCanceled` (opus review of step 9c), KIO's client its
  AuthInfo unmodified with no cancelled entry kept (only the user's Cancel leaves one; ADR-0035 9-37), bluetoothd `Rejected`.
  A `kio` cancellation carries nothing. An `nm` or `kio` answer that breaks these rules cancels its request (NetworkManager
  gets `NoSecrets`; KIO's client its AuthInfo unmodified). A `bluetooth` answer (step 10): `ok` with `password` the PIN (1 to
  16 ASCII letters and digits) for `pin` or the passkey (exactly 6 ASCII digits) for `passkey`, with nothing for `confirm`,
  `authorize` and `authorize-service`; never `ok` for `display-pin` or `display-passkey` (only `cancel`); `cancel` carries
  nothing (bluetoothd gets `Canceled` for a code or a comparison, `Rejected` for an authorization: Decline; for a code shown
  the bridge asks bluetoothd to `CancelPairing`); one that breaks these rules cancels its request (`Rejected`).

The shell's reading (step 9b, decision 9-20; `shell/security/secret/Prompter.js`): exactly these messages with exactly
these keys and types, texts within the caps above, a requester consistent with its role, only the kinds of its hello;
anything else, a line over 16384 UTF-16 code units, a duplicate id or a prompt before the bridge's hello closes the
connection; an `error` before the bridge's hello is its refusal (logged); a `cancel` for an id the shell does not hold is
ignored. The shell answers each request once, only an id it holds, an "ok" only for the request on screen with the keyboard;
an empty password only for a new one. It holds at most 8 secret requests (shown or waiting) and answers a ninth "cancelled"
at once. After a lost connection it tries again after 1 s, doubling to 30 s, reset by the bridge's next hello.

Rules (fail closed: no answer is ever invented):
- At most 8 requests outstanding, in lanes (audit B-05, `src/Requests.h`): NetworkManager and BlueZ keep two places each,
  so the applications' gcr prompts and KIO sheets hold at most four together, and one bus connection at most two.
  NetworkManager's and BlueZ's requests past their share are answered at once (`NoSecrets`, `Rejected`) and never wait.
- The applications' queue (B-05 amended, owner decision 2026-11-22, "File d'attente": queued, as the stock gcr prompter
  and macOS do, instead of cancelled). A gcr prompt or a KIO query past the applications' share waits in the bridge for a
  place: at most 16 waiting in all and 6 for one bus connection (gnome-keyring asks over one connection for every
  application: its 8 open gcr prompts fit, 2 shown and 6 waiting); beyond either bound it is answered "cancelled" at once
  (KIO: nothing), fail closed and logged. A waiting request holds no place (NetworkManager's and BlueZ's stay theirs) and
  nothing of it reaches the shell, neither its text nor its id, before its turn; the bridge's journal gets its id, its
  kind and the counts (a KIO query's line also names the requester's role and path, as for any KIO query), never its
  text, and an answer or an invalid line the shell sends for a waiting id is ignored (never a cancellation: it was never
  sent). When a place frees it goes at once to the waiting request of the connection whose turn is the oldest (its last
  turn, or when it began to wait: a new connection ranks after every connection already waiting), then the oldest
  request, never past a connection's two, so one connection, or a program that keeps opening new ones, cannot starve the
  others; a newer request never passes a waiting one that could take the place. The request is sent in the next main
  loop turn, then shown as any other (the caller identified then). A waiting request
  that its caller withdraws (`StopPrompting`, the caller gone, the KIO client gone) or that is still waiting when the
  shell goes ends unseen; one that waited 110 s (the bridge's longest answer time, NetworkManager's) is answered
  "cancelled" (KIO: nothing, no cancelled entry kept). The lock changes nothing in the bridge: the shell keeps holding
  what it gets while the session is locked (SC4), so no place frees through the user then and waiting requests still
  end after 110 s. Known limits: the applications behind gnome-keyring share its connection's turn and bounds (the bridge
  sees one caller); a program that fills the queue's 16 places from several connections makes the next application
  request answer "cancelled" at once until one frees, as every request past the share did before. At most 64
  gcr prompts open, at most 8 for one bus connection: a connection's ninth `BeginPrompting` is answered
  `org.freedesktop.DBus.Error.LimitsExceeded` and never reaches gcr; a `PerformPrompt` of the wrong shape is answered
  `org.freedesktop.DBus.Error.InvalidArgs`. A connection's count follows what gcr holds (opus counter-review of step 9a,
  MINOR-A and MINOR-B): a `BeginPrompting` counts with the prompter's interface named only, a prompt stops counting when
  gcr ends it (its `PromptDone` to the caller, the caller's error to its `PromptReady`, the caller leaving the bus), and
  every count goes when the prompter's name leaves the bridge; when the shell goes, the bridge closes every open gcr prompt
  in the next main loop turn (its callers cancelled already, on seeing the name go; never from inside gcr's own callbacks,
  opus final check of step 9a), so neither gcr nor the count keeps them.
- A peer whose pidfd the kernel will not give is refused, except on a kernel without `SO_PEERPIDFD` (ENOPROTOOPT); in a
  session only slices may lie between `user@<uid>.service` and the `--peer-unit` unit (the security process's since
  ADR-0041 S3), and the peer must be that unit's main process (rc7 audit R7-SEC-02). Refused connections are logged once
  per 10 s, with the count of the others.
- An answer to an id that is not outstanding is ignored. A wrong answer to an outstanding id (an unknown key, a password
  where none is asked or missing for `ok`, a choice where none was shown, a password over 4096 bytes) cancels that request
  (`cancel` to the shell, "cancelled" to the caller).
- A line that cannot be attributed (not one flat JSON object of strings, booleans, null and arrays of strings; over
  16 KiB; an answer without a usable id; anything before hello; another protocol version) closes the connection: every
  outstanding request is cancelled and the name is released until the shell connects again. The ninth unknown or repeated
  message of a connection closes it too.
- When the shell disconnects, every outstanding request is answered "cancelled" and the name is released; the stock
  gcr-prompter is then activated for the next prompt, as before step 9.
- Kind `nm` (Wi-Fi and 802.1X secrets) is built in step 9c, `kio` (a server's name and password) in step 9e and `bluetooth`
  (pairing, with its `progress` message) in step 10; each adds its own prompt and answer fields within `prompter/1`. A change to the fields of
  an existing kind is `prompter/2`; a new value of a field (the role `disk`, step 9c) is not: bridge and shell ship together,
  and a shell that does not know it closes the connection (9-26).
- NetworkManager's, KIO's and bluetoothd's requests share the ids and the bound of 8 with gcr's, in the lanes of the
  Rules above: the 8 count the requests the shell holds (a waiting one holds none). A NetworkManager or bluetoothd request
  that finds no place left to it (the 8 held, or only the other daemon's two kept) is refused at once and never waits
  (NetworkManager: `NoSecrets`; bluetoothd: `Rejected`); an application's (gcr, KIO) past the applications' four waits
  in the bridge and is refused (gcr: cancelled; KIO: its AuthInfo unmodified) only past the queue's bounds or its 110 s.
  So the applications, their queue included, never take NetworkManager's or bluetoothd's two places: with four gcr prompts
  shown and others waiting, two Wi-Fi requests (or two pairing steps) are still shown, a third is refused at once, and a
  place either frees while it holds fewer than two stays free for it, never given to a waiting application's
  (`nm_agent.sh` section 10, `bluez_agent.sh` section 9).

### Acceptance criteria
- A-SC1 (L0) a fake gcr client on a private bus gets the password through the exchange; a fake process queued on the name never
  receives a prompt while the bridge holds it; with the shell disconnected, the fake stock prompter is activated.
- A-SC2 (L0) queue: with the polkit sheet open and its field focused, a gcr request arrives: the polkit sheet keeps the keyboard,
  the gcr sheet shows only after the polkit answer; a withdrawn request never shows.
- A-SC3 (L0) identity: a caller whose text says "Authentication required" still gets the secret sheet's header with its resolved
  executable; the sheet never shows the polkit glyph.
- A-SC3b (L0) identity sources: a fake caller that exits and whose PID is reused before the read, a caller run from the home
  directory, and a bus that gives no `ProcessFD` all show "Unidentified program"; a polkit request arriving with 8 secret
  requests waiting is queued, not refused.
- A-SC4 (L0) a fake NetworkManager on a private system-style bus asks for a PSK and receives the typed secret; a VPN request
  gets "no secrets"; a call from another sender gets an error and no sheet.
- A-SC5 (L0) a fake KIO client asks `queryAuthInfoAsync` and receives the typed credentials; "Remember" writes to a fake Secret
  Service, never to a KWallet name.
- A-SC5b (L0) a second fake client listening to the bridge's signals never receives another client's result; with the fake
  Secret Service's collection locked, "Remember" raises an unlock prompt in the queue after the server sheet and nothing
  hangs (the bridge answers other calls meanwhile).
- A-SC6 (L0) mutants: removing the uid/cgroup check, the lock refusal, the queue's focus rule, the caller checks or the buffer
  zeroing fails a test.
- A-SC7 (L1) nested: pinentry-gnome3 with a throwaway GNUPGHOME and key asks through the Grassfield sheet (screenshot, "visual
  NOT verified" otherwise); udiskie with a loop-mounted LUKS image and an sftp location are the owner's L2 checks.
- A-SC8 opus PASS.
- Step 9a covers the bridge's part of A-SC1 (a real libgcr-4 client and pinentry-gnome3 get their password through the
  exchange; a process queued on the name, even asking to replace its owner, receives no call; with the shell disconnected
  the name is released), A-SC3 and A-SC3b for the requester the bridge sends (a caller that names another connection in
  its own properties, a caller that exits, an executable the user can write: `tests/unit/prompter`,
  `tests/security/prompter_bridge.sh`), the bound of 8 of A-SC2 and A-SC6's mutants of the bridge (the uid and cgroup check,
  the caller checks, the bound); the sheets, the queue's keyboard rule and the polkit sheet's place in the queue are step
  9b's. The buffer wiping of A-SC6 had no test in step 9a (the integrator's review of PR #94); since the review of PR #95
  the line handling is `takeLines` (`Protocol.h`), unit-tested, and `prompter_bridge.sh --mutants` kills its two wipes
  (`lines-not-wiped`, `rest-not-wiped`), with the name taken before the hello, the answer without a shell, the pidfd's
  re-check and the known callers' namespaces; `tests/fuzz/prompter_protocol.sh` fuzzes the same reading.
- Step 9b covers A-SC2 (`tests/security/secret_sheets.sh`: the polkit sheet keeps the keyboard while a gcr request arrives,
  which shows after, held, and the reverse; a withdrawn request never shows; the ninth cancelled), A-SC3 for the sheet (a
  caller whose text says "Authentication required" gets the secret sheet's title with the bridge's requester, no lock or shield
  glyph), A-SC3b's polkit request queued behind 8 secret requests, A-SC6's mutants of the shell (the queue's focus rule, the
  lock refusal, the click guard, the hold after a wait, an "ok" without the keyboard, the bound, the caller's text or labels in
  the sheet's places, the client's strictness and its single answer: `secret_sheets.sh --mutants`,
  `secret_bridge.sh --mutants`), and A-SC1 through the shell (`tests/security/secret_bridge.sh`: the real bridge on a private
  bus, the shell's real client in Quickshell, libgcr's client gets the password the shell answered).
- A-SC7 nested scenario for step 9b (owner approval: `just nested-up`, `just shot`): with the nested session up, build the
  bridge (`bridges/prompter/build-direct.sh`), start it as a development run on the nested session's private bus
  (`env DBUS_SESSION_BUS_ADDRESS=$(cat .dev/bus.address) GF_TEST_BUS=1 GF_TEST_BUS_DIR=/tmp GRASSFIELD_DEV=1
  .dev/build/grassfield-prompter --socket .dev/run/prompter.sock --peer-unit <the last component of the dev shell's cgroup>`),
  restart the dev shell with `GRASSFIELD_PROMPTER_SOCKET=$PWD/.dev/run/prompter.sock scripts/dev/shell-run.sh` (since
  ADR-0041 S3 the sheets run in the dev security process, which that run restarts with the socket; the `--peer-unit` is
  the last component of its cgroup), check
  that `tests/visual/ipc.sh secrets state` (the dev hook, nested environment) says `ready owned`, then ask with libgcr's test client on that
  bus (`python3 -I tests/fixtures/prompter-client.py password --title "Unlock the login keyring" --choice "Remember"`, same
  environment as the bridge): `just shot secret-sheet` (the alert, its requester row, the framed caller text), type a
  password and Return (the client prints it), then `pkexec --help`-safe polkit with a gcr request arriving meanwhile (the
  polkit sheet keeps the keyboard; the secret sheet shows after, held). Visual NOT verified in step 9b.
- Step 9c covers A-SC4 (`tests/security/nm_agent.sh`: the real bridge on a private "system" bus with a fake NetworkManager:
  WPA2, WPA3, WEP and enterprise secrets typed in a fake shell reach it; flags without interaction, VPN, EAP-TLS and a wired
  connection get `NoSecrets` without a sheet; a caller that does not own `org.freedesktop.NetworkManager` gets
  `PermissionDenied` and nothing is shown, its `CancelGetSecrets` cancels nothing; `CancelGetSecrets` withdraws the sheet;
  the shell's departure unregisters, its return registers, a restarted NetworkManager is registered with again; the bound of
  8 shared with gcr (lanes and the applications' queue, section 5); the 110-s withdrawal; `--mutants`: the sender check,
  the unregistering, the VPN and interaction refusals, the cancellation, the kinds gate, the user's cancel, the name check, the timeout, `SaveSecrets`, the
  re-registration), the Wi-Fi sheet (`tests/security/secret_sheets.sh`: held, Join's length rule, Show password,
  enterprise, NetworkManager's cancel while typed into, the queue with polkit and gcr, the lock hiding the shown password;
  mutants), the shell's real client end to end (`tests/security/secret_bridge.sh` e2e with the fake NetworkManager) and SC7
  for the helper (`tests/security/askpass.sh`: through the real bridge, the passphrase printed once with a newline, exit 0;
  Cancel and the shell's departure exit 1 with nothing printed; wrong arguments and a terminal exit 2; French; the stock
  prompter's stand-in by D-Bus activation when no bridge holds the name; the disk role when the helper is the installed
  root-owned file; mutants).
- A-SC7 nested scenario for step 9c (owner approval: `just nested-up`, `just shot`): as for step 9b, with a second private
  dbus-daemon as the "system" bus (the session bus's test configuration with `<type>system</type>` and its own socket under
  `/tmp`, as `tests/security/nm_agent.sh` writes it) and the fake NetworkManager on it (`env DBUS_SYSTEM_BUS_ADDRESS=<that
  bus> GF_TEST_BUS_DIR=/tmp python3 -I tests/fixtures/fake-networkmanager.py --log /tmp/nm.log --commands /tmp/nm.cmd`), the
  bridge started with the same `DBUS_SYSTEM_BUS_ADDRESS`; once `/tmp/nm.log` says `#register`, `echo 'get w1
  802-11-wireless-security 0x1 ssid=Café' >/tmp/nm.cmd`: `just shot wifi-sheet` (the Wi-Fi glyph, the sentence with the SSID,
  "Asked by this computer’s network service.", held), click past the guard, type a password, tick Show password (`just shot
  wifi-sheet-shown`), Return (`/tmp/nm.log` gets the psk); then `.dev/build/grassfield-askpass udiskie /dev/sdz1 >/tmp/disk.out`
  on the nested session's bus: `just shot disk-sheet` (the drive glyph, "Disks asks for a password", the helper's text framed
  as another program's). Visual NOT verified in step 9c; a real NetworkManager, a real udiskie with a LUKS image and the
  helper's identification inside udiskie's sandbox (`PrivateUsers=self`) are the owner's L2 checks.
- Step 9e covers A-SC5 and A-SC5b (`tests/security/kio_passwd.sh`, on a private session bus: KIO's REAL client,
  `KPasswdServerClient` of the installed KF6 KIOCore (`tests/fixtures/kio-passwd-client.cpp`), gets the name and password
  typed in a fake shell, the anonymous field turned false; addAuthInfo then a check answered from the session's cache; with
  Remember the password is in the REAL gnome-keyring (a throwaway keyring) under its attributes, never in KWallet, and a
  check gets it from there once the session's entry is removed; a query after a failed login says retry, ticks Remember and
  fills the name from the keyring; the user's Cancel kept; a second listener hears none of the bridge's results (it hears
  the broadcasts of kiod6's stand-in, the control); a stranger shown as an unidentified program; KIO's real ftp worker
  (`/usr/lib/kf6/kioworker` with `kio_ftp`, `tests/fixtures/kio-stat.cpp` and `ftp-login-server.py`) shown as `kio`, its
  login reaching the test server, its own addAuthInfo remembering it, a second job without a sheet; addAuthInfo answered at
  once with the keyring locked, the keyring's unlock prompt in the shell after the server sheet while other calls are
  answered, the password stored once unlocked; "unprotected" for Omarchy's plain-text keyring, "protected" for a keyring
  with a password, "unknown" for a fake Secret Service; one caller's ninth request and the shell's ninth (seven gcr prompts
  and a KIO sheet) answered "nothing" at once; wrong answers; the shell's refusal (no cancelled entry); a changed name and
  the old URL's next query; no name field; `<NoAuthPrompt>`; the caller leaving; the shell leaving (the client answered, the
  name released, kiod6's stand-in activated); no shell or a shell without kind `kio`: the name not held, kiod6's stand-in
  activated or keeping it; KDE's real kiod6 started while the bridge holds the name (kept with no shell and a check
  answered at once, taken by a bridge started then, released when kiod6 goes); a worker plugin of the user's run by
  the real kioworker shown as an unidentified program; the keychain's calls (a remembered entry in memory only while its
  window lives, gnome-keyring up when a check's caller leaves while its unlock prompt waits behind a store's, a store's
  place freed after its time, gnome-keyring killed: the waiting stores end); oversized AuthInfo and the LEGACY method
  refused; no test password in the bridge's output;
  `--mutants`: 14 of the server, among them a broadcast result, a requester trusted without its credentials, a synchronous
  store, Remember ignored and the kinds gate, and 6 of the cache key and the cache against the unit tests, all caught), the
  server sheet (`tests/security/secret_sheets.sh`: held, Connect's rule, Remember and the keyring's line, a fixed name, the
  realm framed, retry, an unidentified requester, a free-text server refused; mutants) and the shell's real client end to
  end (`tests/security/secret_bridge.sh`).
- A-SC7 nested scenario for step 9e (owner approval: `just nested-up`, `just shot`): as for step 9b, with the bridge started
  on the nested session's private bus (`--socket .dev/run/prompter.sock`) and the dev shell restarted on it; once
  `tests/visual/ipc.sh secrets state` says `ready owned`, build KIO's client (the `g++` line of `tests/security/kio_passwd.sh`)
  and run it on that bus (`env DBUS_SESSION_BUS_ADDRESS=$(cat .dev/bus.address) .dev/build/kio-passwd-client`), typing
  `query sftp://files.example/home - - keep skipcache`: `just shot server-sheet` (the globe glyph, "Enter your name and
  password for this server." with "files.example" under it, "Asked by the file service for an app.", Remember, held), click past the guard, type a
  name and a password, `just shot server-sheet-typed`, Connect (the client prints them); then the same query with
  `Login_failed` as its third field: `just shot server-sheet-retry` (the retry line); with a keyring without a password as
  the nested bus's Secret Service (gnome-keyring started on that bus in a scratch home holding Omarchy's plain-text
  `Default_keyring`): `just shot server-sheet-keyring` (the line under Remember). Visual NOT verified in step 9e; KIO's sftp
  and smb workers against real servers, a real gnome-keyring unlock prompt on screen and Files opening a network location
  are the owner's L2 checks.
- A-SC9 (L0) the handover against fakes on a private bus (`tests/integration/secrets_handover.sh`): the items move once and
  an item the keychain holds is kept; KWallet's own entries (stored as kwalletd 6.29 stores them) move too, and so does an
  older entry KWallet lists only once open; nothing is final from a locked listing that lists nothing; an empty value is
  not copied, nor one with a line break into a keychain without a password; a refused or unanswered question creates nothing, ends the handover for good with its notice, and the next
  login asks nothing; a missing default keychain is created; a leftover ksecretd quits, or gets SIGTERM, before readiness;
  a holder that is another program, or a Secret Service that is not gnome-keyring, is left alone and nothing is read or
  written; both notices in English and French; of two items with the same attributes only the newest moves; the user's own
  `kwalletrc` keeps KWallet and nothing is done; a dev run on any bus but a private test bus is refused; in a user namespace
  like `PrivateUsers=self` no peer is identified and nothing is done (why the unit has no namespace option, checked
  statically); the helper is not dumpable; with the real gnome-keyring as the keychain, what moved is read back through
  libsecret; the real ksecretd quits when asked; no item, label or value in any output. Opus PASS (secret path).

### Known limitations
Name ownership is the only authorization (upstream design): a same-user process can still show a fake stock prompt through
gcr-prompter while the bridge is down, and one that holds or is queued for `org.gnome.keyring.SystemPrompter` when the
shell goes gets the next prompts (the bridge releases the name then, by design: never blocking); a same-user process that
owns the name before the bridge asks for it keeps it (the bridge says "queued" and logs who holds it). The socket's
checks stop other processes of the user from passing for the client (the security process since ADR-0041 S3, the shell
before), not same-user code that sets out to: the user owns their systemd manager's cgroups and can move a process into
the client's unit, and the client's own children stay in its cgroup; since rc7 (R7-SEC-02) a session's peer must also be
the unit's main process, so neither passes any more, but a same-user process that can act as the client itself (ptrace,
a replaced socket or configuration: security.md, same-uid limits) is out of scope as for every Grassfield socket; on a
kernel without `SO_PEERPIDFD` at all (before 6.5) the cgroup is read through the PID `SO_PEERCRED` gives, and a peer that
exits and whose PID the unit's new main process reuses in between would pass (later kernels refuse such a peer). An
interpreter or a launcher that runs other code is shown as "Unidentified program" with its path even when the code it runs is an app (9-4). The requester row
names the program whose process opened the bus connection, not proof of whose code is asking (opus review of step 9a,
MINOR-2; ADR-0035 9-14): "GnuPG", "Vault" and "SSH" can be driven by any program of the user (`gpg-connect-agent`'s
`GET_PASSPHRASE` with its own description, `pinentry-gnome3` run directly, `ssh-add`, an app asking gnome-keyring to
unlock), hence SC3b; a process can connect to the bus, then fork and exec a trusted program while its child speaks on the
connection, or, as the ancestor of a trusted program, ptrace it, change its code and detach; an app's row is refused to a
traced process and to one that maps code from untrusted files (`LD_PRELOAD`, `LD_LIBRARY_PATH`, a library replaced
since it was loaded), which also leaves an app unidentified after an upgrade of its libraries until it restarts. The
mapped files are compared by device and inode with the files their paths name, and only for a process in the bridge's
own mount and user namespaces (opus counter-review of step 9a, MINOR-C: a user namespace lets a process bind-mount its
own file over a trusted path; the known callers need those namespaces too since the integrator's review of PR #95, so a
known program run in a sandbox of its own shows as "Unidentified program", save "Disks", decision 9-26 amended); a trusted app that runs code of the user's through its own scripting maps no untrusted
file (`emacs --batch -l`, `nvim -l`, an app's plugin interpreter) and still gets the app's row. The gcr
protocol is unauthenticated: its exchange protects the
password on the bus from passive listeners only (`gcr/gcr-secret-exchange.c`); the requester shown is the D-Bus caller (gnome-keyring or gpg-agent for most prompts,
with the original app named only when the caller's text names it); copies of the password may stay in the shell's heap (SC5);
remembered network passwords are as safe as the keyring that holds them (Omarchy's default keyring is unencrypted; the
sheet says so only for gnome-keyring, whose file format tells, ADR-0035 9-45); a
same-user process can ask the bridge for a cached network password by its URL, as it can ask kpasswdserver today (SC9b),
and can make KIO's worker ask for a server of its own choosing (the row says "KIO" only while the worker runs nothing but
trusted code, and the server is the host the request names, never proof of where anything connects, 9-42, 9-43); step
9e: a kiod6 started while no shell drew the sheet (a shell restart, a KF6 app's SSL check that started kiod6 for its other
names) keeps `org.kde.kpasswdserver6` for the session, and KIO asks in KDE's dialog until kiod6 exits (the journal says
the bridge is queued, 9-36); a kiod6 started while the bridge held the name never takes it, so with no shell KIO's
requests get "nothing" at once until kiod6 exits, never KDE's dialog (9-36); for 1 s after the shell goes, KIO requests
get "nothing" (9-37); gnome-keyring 51.1 itself aborts when a client dismisses an unlock prompt waiting behind another,
and its queue of unlock prompts stalls after a dismissal (the bridge never dismisses one; a store whose prompt stalls
gives its place up after 120 s, 9-50); a KIO request is held until a click, even right after the user's own click on a
network location (9-38); the sheet
has no domain field (a domain the caller sent goes back unchanged) and no anonymous option, and an account with an empty
password cannot be entered (9-47); an entry of the session cache tied to a window id lives while a bus connection that tied it
is on the bus, and at most 15 min after its last use (9-39 as amended, B-04): a password not remembered is asked again after
KIO's worker exits; KIO's workers other than ftp, a real Files window and a real keyring prompt on screen are not verified; GDBus
marshals copies of a KIO password into the messages it reads and writes and frees them unwiped (9-49); VPN
secrets are not asked (SC8); the shell's sheets (step 9b): copies of a typed password stay in the shell's heap until reused
(the field's text, the JavaScript string handed to the model, the answer's JSON line and the socket's write buffer; none can
be zeroed, SC5, as the polkit sheet's); the shell reads whatever serves `$XDG_RUNTIME_DIR/grassfield/prompter.sock`: a
same-user process can stop the bridge and bind that path (the same-user stance of every Grassfield socket), and Quickshell's
line reader then keeps a line without a line feed from that server in memory until one comes (the 16384 cap is checked per
line, once a line ends); `JSON.parse` keeps the last of two equal
keys (the bridge's Qt writer never repeats one; every value's type is still checked); a wrong password makes gcr's caller
ask again as a new request, which appears after "Password sent", held, and needs a click (macOS shakes the same alert); a
polkit request that waited behind a secret sheet says it arrived "right after another one" at the time it got its turn
(decision 9-15), and a newer polkit request takes the place of a waiting one (Quickshell keeps one); a polkit request that
arrives during the key sink's linger after an earlier one keeps that one's place, so it is shown, held, before a secret request
queued meanwhile (opus review of step 9b, NIT-1); a shared or captured
output is black while a secret or authorization sheet is up (the layer covers the output, decision 9-22); the strength meter
reads the length only (decision 9-17); the nested scenario (A-SC7) and the sheet's look are not verified; step 9c:
"Disks" names `grassfield-askpass`, which any program of the user can run with a disk name and a passphrase destination of
its own (the text under the row is shown as unverified, SC3b); with `LD_PRELOAD`, or its executable remapped to the
helper's in namespaces of its own, such a program chooses the whole text under the row (title, message and description),
not only the disk name (decision 9-26, amended after the integrator's review of PR #96), and a passphrase udiskie refuses is not asked again (udiskie
2.7.0 reports the failure, which `--no-notify` hides; the disk stays locked until it is plugged in again); the helper's
identification inside udiskie's sandbox (`PrivateUsers=self`) relies on the bridge reading `/proc/<pid>/exe` across that
user namespace, checked here with the installed helper in a user and mount namespace that `unshare` makes, not under
systemd's own sandbox; the NetworkManager agent stores no secret: a connection whose secrets
are agent-owned (`psk-flags=1`, as some editors make them) is asked for its password at every connection, and its
`SaveSecrets` is refused so that another agent may store them; system-owned secrets the agent returns are kept by
NetworkManager only when the user has its `settings.modify.system` (or `modify.own`) permission without authentication
(NetworkManager discards them otherwise and the connection fails: NOT VERIFIED on the owner's polkit rules); VPN, wired
802.1X, EAP-TLS (a certificate's password), LEAP and a PIN are not asked (`NoSecrets`); an enterprise network's username
cannot be changed from the sheet (NetworkManager keeps only secrets from an agent's reply: it is changed where the connection
is edited, as on GNOME; a connection without one is not asked); NetworkManager sends the connection's current system-owned
secrets (the old password of a network asked again) inside `GetSecrets`' connection argument to a user with the modify
permission, and that copy stays in GDBus's buffers of the call until it is answered (never read, forwarded or logged by
the bridge); an SSID is shown as the connection
holds it, flattened, so two networks with look-alike names look alike (macOS shows the name too); a WPA2 password of 64
characters that are not hexadecimal is refused by NetworkManager, not by the sheet; NetworkManager stops waiting at 120 s,
so a Wi-Fi sheet left unanswered is withdrawn at 110 s; GDBus marshals a copy of a Wi-Fi secret into the reply it writes and
frees it unwiped (the bridge is not dumpable and has no core file and no swap); a real NetworkManager and the Wi-Fi alert's
look are not verified; the session's `kwalletrc` (ADR-0035 Q17-b, `packaging/xdg-config/kwalletrc`) keeps KWallet's `ksecretd` off
the Secret Service; a user `kwalletrc` that turns the key back on wins. The handover (SC10, step 2c) moves what
KWallet holds into the keychain, and makes a leftover ksecretd quit; what remains: a Chromium that made a new key before the
handover keeps it, and what it saved under the old key stays unreadable (the handover never overwrites); an app opened
while the handover waits for the answer to KWallet's password question, or an app of Open at Login (started alongside the
shell), can still find nothing in the keychain, and Chromium then makes a new key; a user who refuses the question keeps
their passwords in KWallet only (asked once, ever); a locked wallet that ksecretd has never listed waits, unasked, until a
KWallet client opens it; KWallet's question is KDE's dialog (K2); the values cross the user's own session bus in plain
Secret Service sessions (ADR-0035 decision 2c-4).

## 6. Toolkit appearance (category C; ADR-0035 D-8)

### macOS reference behavior
Every app follows the system appearance (Light, Dark, Auto) and the accent colour live; Increase Contrast and Reduce Motion
apply to every app.

### Functional requirements
- AP1 `grassfield-portal-settings` (no window, QtCore + QtDBus, started with the session) serves
  `org.freedesktop.impl.portal.Settings` (`Read`, `ReadAll` with the namespace filter, the `SettingChanged` signal, property
  `version` 1; the frontend's `ReadOne` is its `Read`) for `org.freedesktop.appearance` (`color-scheme` u: 1 dark, 2 light;
  `accent-color` (ddd) sRGB, the accent of the current appearance; `contrast` u: 1 when Increase Contrast; `reduced-motion`
  u: 1 when Reduce Motion) and `org.gnome.desktop.interface` (`gtk-theme`, `color-scheme` `prefer-dark`/`prefer-light`,
  `enable-animations`), from the Grassfield settings file, watched (its nearest existing parent while its directory does not
  exist yet) and read as ADR-0020 §2 requires: never without a bound (a FIFO, a device or a directory is never read, at most
  1 MiB, read whole), on a worker thread, one read at a time: a read that hangs is not waited for (ADR-0020's 5 s cut, logged
  once) and is given up then: a later change of the file gets a read of its own beside it (at most three given-up reads wait at
  once; one that answers after a later read changes nothing; stability audit ST-A10), the calls are answered at once with the last settings all along, and the start waits 3 s at most for the first read;
  a malformed or unreadable file keeps the last good settings (defaults only at start); a missing file means the schema's
  defaults. `auto` follows `AutoAppearance`'s schedule: the clock is checked again every minute as the shell does, the file
  never (ADR-0035 decision 2b-8). A key it does not own answers `org.freedesktop.portal.Error.NotFound` (the frontend then
  asks x-d-p-gtk). Only the keys whose value changed are signalled; once its bus name is owned it signals every value once
  (decision 2b-9); it answers x-d-p-gtk's `SettingChanged` (by its bus name) for a key it owns and a value other than its own
  with its own value (decision 2b-13). A dev run refuses any bus but a private test bus. Budget: ≤ 4 MB private and ≤ 20 MB
  resident memory, no CPU while nothing changes but a clock check a minute under `auto` (decision 2b-11).
- AP1c (UI audit of 2026-12-09, sections 9 and 10.5) it also serves `org.gnome.desktop.wm.preferences` `button-layout` from
  `windows.controlsSide` (`close,minimize,maximize:` on the left, the default; `:close,minimize,maximize` on the right: the
  capsule's own order on either side, R-4.1.5, R-4.1.6; any other value keeps the left) for GTK 3, GTK 4, libadwaita and the
  browsers through GTK, and `org.gnome.desktop.interface` `text-scaling-factor` (d) from `accessibility.textSize`, kept within
  1 to 1.3 (Text Size). It keeps the link of the libadwaita sheet (AP4b) on the accent: `$RUNTIME_DIRECTORY/gtk.css`, its unit's
  `RuntimeDirectory=grassfield-libadwaita`, a symbolic link to `/usr/share/themes/Grassfield-<accent>/gtk-4.0/libadwaita.css`,
  made beside it and renamed into place, never over a file that is not a link (`src/libadwaitasheet.h`); without
  `RUNTIME_DIRECTORY` (a run outside the unit) nothing is written.
- AP1b its unit has `Restart=on-failure` (`RestartSec=1`; counter-review of PR #13): a crashed backend is back within about a
  second, so live changes resume without waiting for a read. The frontend's proxy is bound to the bus name, not to the process,
  and follows its new owner (xdg-desktop-portal 1.22.1 `src/settings.c:333-339`, `G_DBUS_PROXY_FLAGS_NONE`; GLib 2.90.1
  `gio/gdbusproxy.c:1704-1734`: signals subscribed by name, `NameOwnerChanged` tracked).
- AP2 the session's `hyprland-portals.conf` (under `/usr/share/grassfield/xdg/xdg-desktop-portal/`) lists only
  `org.freedesktop.impl.portal.Settings=grassfield-settings;gtk` (`grassfield-settings.portal`, bus name
  `org.freedesktop.impl.portal.desktop.grassfield_settings`); every other interface keeps the stock file's routing.
- AP2b the backend's unit clears `GTK_USE_PORTAL` and `QT_QPA_PLATFORMTHEME`, and `grassfield-shell.service` clears
  `GTK_USE_PORTAL`, so neither waits on the portal at start (ADR-0035 D-4); the shell gives `GTK_USE_PORTAL=1` back to every
  app it starts when `env-grassfield` recorded `GRASSFIELD_APPS_GTK_USE_PORTAL=1` (`Mode.appsGtkPortal`, decision 2b-12).
  `autostart.lua` starts the backend without waiting for it, and its unit gives a start 30 s (5 s until the stability audit
  of 2026-11-30, G5: a busy login timed out a backend that was only slow, and the frontend left it out for the session); the
  frontend's unit wants the backend and starts after it (packaged drop-in, decision 2b-14), since the frontend makes its
  backend proxies once, when it starts, and the drop-in first waits, 20 s at most, while the backend is still activating (a
  restart after a failed start, which no start job orders); a backend that runs, is skipped or gave up is not waited for.
- AP3 `env-grassfield`, when the routing file is readable: `/usr/share/grassfield/xdg` first in `XDG_DATA_DIRS` (once, the
  list or its default kept), `GTK_USE_PORTAL=1`, and `portals` added once to `GDK_DEBUG` (plain GTK 4 apps outside a sandbox
  read the portal only with it; decision 2b-1); never `GTK_THEME`.
- AP4 (owner decision Q7, decision 2b-2) `/usr/share/themes/Grassfield-<accent>[-hc][-dark]/` with `gtk-3.0/gtk.css` and
  `gtk-4.0/gtk.css` (36 themes: nine accents, two appearances, Increase Contrast), generated at build time from
  `ui/tokens/tokens.json`, each `@import`ing GTK's built-in stylesheet (GTK 3: Adwaita, or HighContrast with `-hc`; GTK 4:
  Default, or Default-hc) and setting only Grassfield's colours where that stylesheet draws its accent, with the shell's
  colour roles (decision 2b-5): the GTK 4 focus ring opaque (`control.focusOutlineOpacity`, decision 2b-15), hover, pressed
  and border shades as the shell's overlays; no CSS colour function. MIT, no copy of Adwaita. `gtk-theme` names the matching one.
  Every theme, `-hc` included (UI audit of 2026-12-12, A2: Increase Contrast keeps the grounds, as the Grassfield apps do), also
  lays the vegetal grounds (owner decision Q-48: the window, views and lists `windowBackground`, the Grassfield apps' ground;
  cards, boxed lists, menus and popovers `groupFill`; header bars `titlebar.background*`, text `text`; `tests/ci/gtk_themes.py`
  checks them and 7:1 for the text) and the other widgets as the apps draw them (Q-196, 2027-01-02; `widgets_css`, `surfaces_css`,
  `leftovers_css`, their colours in `surface_colours`), the same in GTK 3, GTK 4 and the libadwaita sheet:
  - a button is the control fill without an edge, with the hover and pressed overlays; the default one is the selection with its text colour,
    a button that destroys keeps the neutral fill under a label in `danger`; buttons, fields and lists joined side by side share their
    inner corners, with a line between them;
    In libadwaita an ordinary button keeps the library's fill, a tenth of its text (one step darker in light): the sheet outranks the
    applications' own stylesheets, and a fill of its own would erase the colours they give their buttons;
  - a field is `fieldFill` (light; the control fill in dark) at `radius.control`, with an edge in the light appearance;
  - a menu is at `radius.menu` with rows at `radius.highlight` in the accent and its text colour, and a chosen row wears the check alone; a
    popover is at `radius.popover`;
  - in a header bar a button is a capsule as high as a toolbar's (`toolbar.groupButton`), buttons side by side share one, and so does a
    choice of pages; a title and its second line never make the bar higher;
  - tabs are Files' strip: a capsule track, the current one a lighter pill; at a side, the rows of a sidebar. The other tabs' text is
    `textSecondary`, as in Files;
  - a choice among a few is the segmented control;
  - sidebars, the headers of a table, the calendar, cards, bars, separators, messages over a page, toasts and banners take the grounds, the
    row heights, the radii and the separators of the apps;
  - a window that is not active selects in `inactiveSelection`, and what is on in it (a switch, a box, a slider, the default button) goes grey
    with its mark in the ink.
  - where two of these meet, the text keeps 4.5:1 and the state still shows: a default button deep in a header bar or in a group there is in
    the accent, a button on a selected row stands on the window's ground, a stepper at its limit is dimmed, a header bar in GTK 3's selection
    mode keeps its ground (GTK's is blue), and over a picture (`.osd`, `.app-notification`) buttons and fields are the dark appearance's, on
    opaque grounds, in a window that is not active too (`over_css`).
  With Increase Contrast the same widgets have an edge of `material.borderOpacity`, and the softer text is the ink (GTK's own high-contrast
  fields, buttons, tabs and menus, kept until 2027-01-02, are retired).
  Every theme, `-hc` included, draws the shapes of the controls as the apps' components of `Grassfield.Ui` do (Q-26, Q-53, R-5.4.3; design system
  12.7, 12.22; `controls_css`, 2027-01-02): the switch (`control.toggle*`, its knob a rounded bar, outlined when it holds
  less than `control.knobMinContrast` on its fill), the check box and the radio button (`control.checkBoxSize`,
  `checkRadius`, the apps' own checkmark and minus, the dot), the slider (the horizon line `horizon.thickness` and the knob
  `control.sliderKnob*`), progress and level bars (the line, rounded where it ends), the scroll bar (`control.scrollbar*`) and the tooltip. A
  switch and a slider answer over `density.minHit`. What is off has an edge of 3:1 (`control.offEdgeOpacity`);
  the `-hc` themes strengthen it, the line's track (`horizon.trackOpacity`) and the scroll bar, and outline what is on and every knob, as the
  apps do (2027-01-02: GTK 3's own high-contrast controls, kept until then, are retired); what is disabled
  fades to `material.disabledOpacity`; on a selected row and over a picture the same controls take the colour of its text. The keyboard ring is drawn
  once, on the box or the slider's knob in GTK 4 and libadwaita; GTK 3 keeps its own place for it (a switch's knob, a slider's line). A selected row keeps Grassfield's colour under the pointer and with the focus. The progress of a field is the line under it, never over its text.
  Every theme draws the keyboard focus ring `control.focusOutline` wide at `control.focusGap` off the shape (R-8.3).
- AP4a every theme ships the variant files GTK looks for: GTK 4.24 picks `gtk.css`, `gtk-dark.css`, `gtk-hc.css` or
  `gtk-hc-dark.css` by the interface's colour scheme and contrast and falls back to its own Default stylesheet when the file is
  missing; GTK 3 loads `gtk-dark.css` for an app that prefers dark. Each variant file imports the `gtk.css` of the theme of the
  same accent that says what the variant asks for (GTK 3 keeps the theme's contrast; a dark theme's `gtk-hc.css` stays dark, because GTK
  4.20 to 4.22 ask for that one in the dark appearance too). The title buttons of GTK 3 header bars and
  GTK 4 window controls are the capsule (R-4.1.3): one 26 px group, the three symbols of the shared geometry
  (`window.capsuleGlyph*`, SVG files under `gtk-3.0/assets`, which GTK 3 needs: it reads no `data:` URL; `data:` URLs in GTK 4;
  1x and 2x) in the colour of each state, GTK's own icons hidden, Terre with a white symbol and the accent under the pointer, the
  pressed disc darkened by `window.capsulePressedShade`. GTK 3's stylesheet holds only properties GTK 3 reads. What draws the
  title buttons, or a close button, from the icon theme instead (browsers, GTK's close buttons on tabs, bars and dialogs) gets the
  same three symbols: `window-close-symbolic`, `window-minimize-symbolic`, `window-maximize-symbolic` and
  `window-restore-symbolic` (the zoom square) in `branding/icons/theme/scalable/actions`, filled outlines of the shared geometry
  that GTK recolours (`ui/tools/gen-gtk-themes.py --icons`), in the first layer of `grassfield-icons`
  (`packaging/arch/icons-compose.py`), ahead of every other theme's chevrons or dots (`tests/ci/gtk_themes.py`,
  `tests/shell/icon_theme.sh`, `tests/shell/icons_compose.sh`).
- AP4b (owner decision Q-26) the libadwaita sheet: `Grassfield-<accent>/gtk-4.0/libadwaita.css`, one per accent, generated with the
  themes: libadwaita's named colours for both appearances (`@media (prefers-color-scheme: dark)`: accent and its text colour,
  4.5:1 or more, the accent as text where it holds 4.5:1 on the grounds, else the text colour, given to libadwaita's `--accent-color` (1.6 and
  later read no `accent_color`); progress bars, sliders, level bars and selected tabs in `accentLine`, except where libadwaita has a
  colour of its own, over a picture or for an error, a warning or a success; the focus it draws on another widget than the focused
  one (a list's field, a slider's knob, a tab) in the ring's colour, at full strength; window, view, header bar,
  sidebars, cards, popovers, dialogs), the radii by role (window `radius.sheet`, controls, cards `radius.group`, popovers, menus
  and their rows, alerts), selected text in the accent, links blue, the focus ring and the capsule (Increase Contrast: its outline
  doubled), and the controls and widgets of AP4, libadwaita's own among them (toggle groups, view switcher, tab bar, toasts, banners, alerts),
  with their Increase Contrast values. libadwaita's accent is the selection and its text colour, as on a selected row of the apps.
  The sheet lies over plain GTK 4 apps too, and over the theme, whatever the specificity. The theme follows its name and the sheet the
  appearance the app asks for, so the two differ in an app that forces one: the theme hands the sheet all its colours and images as CSS
  variables (`--theme-*`, `theme_gives`), and the sheet takes its own only where there is none (libadwaita apps, and GTK 4 ones without the
  theme). It also says that GTK 4's header bar has no padding. A header bar keeps libadwaita's own metrics, and the margins of the capsules in
  it follow (the sheet took the bar's padding away until 2027-01-02, and the buttons filled the bar). The session links
  `$XDG_CONFIG_HOME/gtk-4.0/gtk.css` to `$XDG_RUNTIME_DIR/grassfield-libadwaita/gtk.css` (`grassfield-portal-config`, in the
  Grassfield session only; a `gtk.css` of the user's, file or link, is kept; a link of ours into an older runtime directory is
  replaced), and the backend points that one at the accent's sheet (AP1c). Outside the session the link dangles and GTK skips it
  without a word: the Omarchy session is left as it is. Never `GTK_THEME`. GTK reads the user's stylesheet once per process: a
  running libadwaita app takes a new accent when it restarts; the appearance follows at once.
- AP4c (owner decision Q-196, ADR-0130) the same look in the GTK apps of Flatpak, whichever installation they are in, without a
  permission more and without a Flatpak override: what an app may do, and what the Store says of it, stay its author's.
  - GTK 3: the package has one unmaintained extension of Flatpak's system installation for each theme,
    `/var/lib/flatpak/extension/org.gtk.Gtk3theme.<theme>/x86_64/3.22`, a link to `/usr/share/themes/<theme>/gtk-3.0`. Flatpak shows
    it, read-only, in every app whose runtime has the extension point `org.gtk.Gtk3theme` (GNOME's, KDE's and freedesktop's all
    do); the app finds there the theme the portal names, and follows it live. In every session, Omarchy's too, where nothing names it.
  - GTK 4 and libadwaita read a theme and the user's stylesheet in the app's own folder only. One more extension,
    `org.gtk.Gtk3theme.Grassfield`, shows the themes' `gtk-4.0` folders (`/usr/share/grassfield/flatpak-themes`), and
    `grassfield-flatpak-look` (`packaging/bin`, no privilege, runs no program) leads each app to them: links
    `~/.var/app/<id>/data/themes/Grassfield-*`, a file `~/.var/app/<id>/config/gtk-4.0/gtk.css` of one `@import`, and the link it goes
    through, `$XDG_RUNTIME_DIR/app/<id>/grassfield-gtk4`, to the folder of the current accent (each sandbox sees that folder of its own).
  - From GTK 4.20 on (GNOME runtimes 49 and later), the app's own GTK or its runtime's. The sheet keeps its dark and its Increase Contrast
    colours in `@media` blocks, which GTK reads since 4.20 (`var()` and `color-mix()` since 4.16): before, its light colours would stay
    in the dark appearance. An app on an older GTK 4 gets neither the sheet nor the themes: it keeps the toolkit's look and follows light and
    dark. GTK 3 apps have the whole look on the old runtimes too (seen on GNOME 46 and 51).
  - For the length of the session: `grassfield-flatpak-look-session.service` places it at the start and takes it away at the end, so
    the Omarchy session finds the apps as they were. `grassfield-flatpak-look.path` starts the program again when Flatpak installs, updates or removes
    an app, when an app gets its data folder, and when the accent changes. A running app takes a new accent when it restarts; the appearance follows at once.
  - What is the person's is kept: a `gtk.css` that is not word for word ours (also an empty one, which leaves that app its own look), a
    theme folder that is a link, every Flatpak override, and the theme or stylesheet these overrides bring. Our `gtk.css` deleted by the person is not put back.
    An app whose files cannot be written (a full disk) is left as it was, and gets the look at the next run. One run at a time: `off` ends the one under way.
    `/usr/lib/grassfield/grassfield-flatpak-look off` takes everything away and keeps it away (`~/.config/grassfield/flatpak-look.off`); `on` brings it back.
  - The package's removal stops the units of the open sessions first, which takes it away. An app that is uninstalled loses our files; its data stays.
  - Out of reach: Qt and KDE apps keep their runtime's style (Breeze), light or dark as they start, without Grassfield's palette, accent or colour
    schemes: the session's platform theme and style are programs built against the system's Qt. Some of KDE's apps mix the two appearances when it
    changes while they are open, until they restart, with or without Grassfield. An app started before the program has run for it has its own look until it
    restarts: opened in the same second as it is installed, or the first start after it changed its name. After a power cut our files stay until the end of the next Grassfield session; in an Omarchy session
    before that, a GTK 4 app looks as it did and prints one line on its standard error (the import finds nothing).
- AP5 a change of appearance, accent, contrast or motion in Settings or Quick Settings reaches running GTK 3 (with the
  variable), GTK 4 (with `GDK_DEBUG=portals`), libadwaita, Qt (`gtk3` theme), Chromium, Electron and Firefox within 1 s; the
  side of the window controls and Text Size reach GTK 3, GTK 4, libadwaita and the browsers through GTK the same way.
- AP6 Qt apps under the session's portal theme (ADR-0054) take Grassfield's palette from the platform-theme plugin, made from the
  tokens for the portal's appearance and accent and followed at each change: window and views `windowBackground` (Q-48), text,
  buttons the control fill, placeholder, links blue, the accent's selection (`inactiveSelection` in a window that is not active),
  the `Accent` role; menus and tool tips are on `groupFill`; no widget class keeps a palette of the gtk3 base. With Increase Contrast the placeholder takes the text
  colour, the borders their stronger opacity, and Qt is told that high contrast is asked for (GF-RQ-104).
- AP6b Text Size (Accessibility > Display) reaches Qt apps from elsewhere: the theme's fonts are the base theme's multiplied by the
  portal's `text-scaling-factor` (GTK and Electron read it themselves, Qt does not), at the start and live (a theme change, then an
  application font change, so what is on screen follows, the labels and buttons of a Qt Widgets app too: a widget class has a font
  of its own only where it differs from the application's); a value that is no text size is 1. `tests/shell/qt_text_size.sh`.
- AP6a KDE apps under the same theme take Grassfield's KDE colour scheme for what they draw with KColorScheme (view and header
  grounds, link, negative, neutral and positive text, focus and hover, the selection of a window that is not active): the plugin
  names `/usr/share/grassfield/color-schemes/Grassfield-<accent>[-hc][-dark].colors` (`ui/tools/gen-kde-colors.py`, the GTK
  themes' names and roles, every text role 4.5:1 on its grounds) in the application property `KDE_COLOR_SCHEME_PATH`, which
  KColorScheme reads before any file and which keeps KDE's colour scheme manager from applying Breeze. It changes the property
  with the portal's appearance, accent and contrast, before the new palette reaches the widgets, and names it again at once
  when KDE's manager empties it (at each change of Qt's colour scheme or contrast): a running KDE app follows live, with no
  Breeze in between. A scheme the user chose in an app's own menu (their `kdeglobals`, `[UiSettings] ColorScheme`) stays;
  no file of the user's is read or written; outside the session the plugin is not loaded and KDE apps keep KDE's colours.
  Schemes not installed: one warning on the app's stderr, KDE's colours.
- AP6c Qt Widgets and KDE apps of the session draw their controls in the shapes of Grassfield.Ui (ADR-0129, owner decision Q-196), by a Qt
  style with the key `grassfield` (`packaging/qt-platform-theme/style/`, over Qt's Fusion; its values are written from the tokens in
  `QtStyleTokens.hpp`): buttons, check boxes, radio buttons, fields, sliders, dials, progress bars and scroll bars, tabs, menus and menu bars, lists, trees and their
  headers, group boxes, tool and status bars, tool tips; the focus ring 3 px outside the control, for the keyboard only (R-8.3), in a panel
  that closes by itself as in a window, and nearer to the control where the window ends before it. A control the app paints itself has the ring inside, and a list or a tree also on its current row
  when that row is not the only one chosen. The access letters are underlined while Alt is held, in the window that has the keyboard and its
  open menus. The colours are those of the palette the app gives each control, so AP6, AP6a and a colour of the app's own hold; appearance, accent, Increase Contrast, Reduce
  Motion (Qt 6.12) and Text Size are followed live. The platform theme names the style to Qt, with Fusion behind it; KDE apps, which ask
  KDE, read its name in `/usr/share/grassfield/xdg-config/kdeglobals` (`[KDE] widgetStyle=grassfield`), which only the Grassfield session has in
  its `XDG_CONFIG_DIRS`. Whatever the user chose wins: an app's own style setting, their `~/.config/kdeglobals`, `-style`,
  `QT_STYLE_OVERRIDE`. No file of the user's is written. Style missing, or built for a later Qt: Fusion (Breeze in a KDE app where it is
  installed), without a message. The shell, the lock screen and the login screen do not load it.

### Acceptance criteria
- A-AP1 (L0) the real xdg-desktop-portal 1.22.1 on a private bus, the session's routing directory first in its
  `XDG_DATA_DIRS` (a copy of the package's), the Grassfield backend D-Bus-activated and a stand-in for x-d-p-gtk: `ReadAll`
  returns Grassfield's values first and the stand-in's for the rest (`font-name`); the namespace filter holds; every other
  interface keeps the stock routing; a settings-file change reaches a client as `SettingChanged`, for the changed keys only;
  after the stand-in signals a dconf change of `gtk-theme` and `color-scheme`, the client ends with Grassfield's values
  (`tests/integration/portal_settings.sh` 1, 2). (L0, unit) a FIFO, a device symlink, a directory, a file over 1 MiB and an
  unreadable file are never read, and they and a malformed file keep the last good settings.
- A-AP2 (L0) on a headless Weston with the session's variables: a GTK 3 app, a GTK 4 app and a libadwaita app take the
  Grassfield theme, colour scheme, contrast and accent from the portal and follow a change within 1 s; a GTK 4 app without
  `GDK_DEBUG=portals` does not (control) (scenario 7). (L1, the integrator) a nested Grassfield session: the same apps and a
  Qt `gtk3` one switch with Settings (screenshots).
- A-AP3 (L0) the themes' colour pairs (WCAG 2.x) for the nine accents in both appearances: selected and highlighted text
  4.5:1, links 4.5:1, the focus ring and the thin marks 3:1 (`accentLine`, the shell's horizon line; 4.5:1 for yellow and
  green in light) against the Grassfield window and GTK's own window and view backgrounds (`tests/ci/gtk_themes.py`); the 36 themes rendered with GTK 3 and GTK 4 leave none of GTK's blue and
  show their own colours, against GTK's four stylesheets as controls (`tests/integration/gtk_themes.sh`).
  GTK's sheets hold their blue as literal colours, and a selector more precise than the theme's keeps it: the selected row of the list
  that has the keyboard, the selected text of a text view or a number field, a selected row under the pointer stayed blue (visual audit of
  January 2027, VQ-041). The theme says those selectors again in its colours, by what they draw (`gen-gtk-themes.py` `PRECISE`), and a
  selected row of a window that is not active in `inactiveSelection`; `tests/integration/gtk_blue.py` reads the sheets of the installed
  GTK and refuses a blue left out.
- A-AP3b (L0) the shapes of the controls: each size in the three stylesheets is the token's, the marks are the apps' symbols, the edge of
  what is off, the line, the knob and the marks hold 3:1, and the text of the buttons, fields, tabs, lists and messages 4.5:1, in every accent and
  appearance, with Increase Contrast too; what a GTK 4 theme gives is exactly what the sheet asks for (`tests/ci/gtk_themes.py`). Drawn by GTK 3, GTK 4 and libadwaita in
  light, in dark and with Increase Contrast, the switch, its knob, the boxes, the slider, the lines and the scroll bar measure the tokens to the pixel, and a switch
  answers over `density.minHit` and not outside it; a button in a header bar is as high as a toolbar's and the capsule its own height; a button, a field, a selected row, the tabs and a choice
  among a few have the same colours in the three toolkits (an ordinary button in GTK 3 and 4 alone: libadwaita keeps its own fill); what a
  header bar, a selected row or a picture does to the buttons and fields on it is measured too, and a measure that stops before its end
  fails; an app of GTK 4 that asks for the light appearance under the dark theme keeps the theme's colours; GTK's own switch fails the same measure (`tests/integration/gtk_controls.sh`).
- A-AP3a (L0) the 36 KDE colour schemes: the tokens' colours, every text role 4.5:1 on its set's grounds, the selection's text on
  the selection, Increase Contrast's secondary text and frame contrast, no Breeze colour, the plugin's lookup and the
  PKGBUILD's install agree (`tests/ci/kde_colors.py`). (L0) on a scratch Xvfb under Qt's portal theme with KDE's colour scheme
  manager running, through the real frontend and Settings backend: KColorScheme gives the scheme of the portal's settings,
  follows a change live (no Breeze at any palette change), the -hc scheme with Increase Contrast; a user's chosen scheme stays
  and their `kdeglobals` is unchanged, none is written; Hyprland first gives KDE's own colours; missing schemes warn
  (`tests/integration/qt_platform_theme.sh` K, KWrite and KCalc captured in light and dark with `GRASSFIELD_CAPTURE_DIR`).
- A-AP3c (L0) the widget style: no size, opacity or colour written in its sources, every text 4.5:1 and every mark, ring and line 3:1 on the window's, a group's and a
  sidebar's ground in every accent and both appearances, the names that lead to it agree (`tests/ci/qt_style_tokens.py`). Drawn by a Qt Widgets app in light, in
  dark and with Increase Contrast at 1, 1.25 and 2, the controls measure the tokens, each side on a device pixel, and Fusion fails the same measure; French;
  right to left, the lines, thumbs, scroll bars and names on their side, and each thumb where it answers the pointer; a name on several lines whole in its row;
  the accent found again from a KDE colour scheme's selection; each change of the portal's gives the picture of a fresh start; the ring for Tab and not for a
  click, in a panel, in a control the app paints and on a row, and back where the panel was opened from; the access letters shown and taken back; the session's style, the user's, the
  one of an app outside the session, the three fallbacks, and a KDE app in each of these cases, with nothing written in its home (`tests/integration/qt_controls.sh`).
- A-AP3d (L0) Flatpak apps: the PKGBUILD's 37 extensions; the files of AP4c for an app of each installation, and none for an app whose GTK 4 is
  older than 4.20, outside the Grassfield session, or without Flatpak; a second start changes nothing, not an inode; another accent changes the runtime
  directory alone; the end of the session leaves the home folder as it was, also after a power cut; the person's `gtk.css`, themes and overrides are kept, and a
  deleted `gtk.css` stays deleted; `off` and `on`; the package's removal asks the open sessions first; links planted by an app lead nowhere; nothing is missed
  while the program runs (`tests/shell/flatpak_look.sh`). In a real sandbox, offline (SKIP without flatpak or user namespaces): the themes where GTK 3
  looks, the sheet where the `@import` leads, the themes where GTK 4 looks, all read-only; no permission more; the app still starts with the person's overrides
  of `xdg-data/themes` and `xdg-config/gtk-4.0` (`tests/integration/flatpak_look.sh`). By hand, 2027-01-02, on a headless Sway with the real
  frontend and backend: Meld (GTK 3), Volume Control (GTK 4) and Calculator (libadwaita) from Flathub, in light and in dark, with and without Increase
  Contrast; a window of the usual controls on the GNOME runtimes 49, 50 and 51 (GTK 4, libadwaita) and on 46 and 51 (GTK 3); what each GTK 4 from GNOME 46 to
  51 reads of the sheet's CSS (ADR-0130).
- A-AP4 (L0) crash: the backend killed, the next read through the real frontend activates it again and returns Grassfield's
  values, and the new process signals the next change; with a frontend that never answers, the backend still starts (no GUI,
  no wait) (scenarios 3, 5); a backend whose activation fails when the frontend starts is left out by that frontend for good
  (scenario 4b), so the frontend's unit starts after the backend (static check of the drop-in).
- A-AP5 (L0) crash without a read: the backend killed, the settings file changed while it is down, then the backend started
  with no read (as systemd's `Restart=on-failure` starts it): the change reaches the client (scenario 3); after a restart
  the apps keep their state (scenario 7). systemd's restart itself is not run in the container (no user manager): the unit's
  lines are checked statically; (L2) on the reference machine, `systemctl --user kill -s KILL grassfield-portal-settings`
  then a change in Settings.

### Degraded behavior
Backend absent or crashed: x-d-p-gtk's values (the user's dconf, Omarchy's theme) until systemd restarts it (about 1 s) or
D-Bus activation starts it at the next read; a change made meanwhile is delivered when it starts. A backend that keeps
failing stops after 5 starts in a minute, and the frontend answers from x-d-p-gtk until a later read or the next login. GTK
theme missing: GTK falls back to its default theme. Routing file unreadable: `env-grassfield` sets nothing, and the session
behaves as before step 2b. A `hyprland-portals.conf` of the administrator's (`/etc/xdg-desktop-portal`) wins over the
session's: the apps then take x-d-p-gtk's values. The user's (`~/.config/xdg-desktop-portal`) does not, in the Grassfield
session: the frontend reads one configuration per directory (for each item of `XDG_CURRENT_DESKTOP` in order,
`<item>-portals.conf`, else `portals.conf`), the user's directory first. Omarchy 4.5.0's migration 1788261467 writes
`~/.config/xdg-desktop-portal/hyprland-portals.conf` (`default=hyprland;gtk`, `Secret=gnome-keyring`) on every machine it
updates, and no system-wide file of ours can come before it. So the session's `XDG_CURRENT_DESKTOP` is `Grassfield:Hyprland`
(`config/hypr/session.lua`) and the frontend's unit runs `grassfield-portal-config`, which links the user's
`grassfield-portals.conf` to the session's routing (only a link of ours; a file of the user's, and Omarchy's file, are left
alone); the session's file carries Omarchy's `Secret` line. The frontend's environment, so that of the applications it
launches, is not changed. The Omarchy session is unchanged (tests/integration/portal_settings.sh, scenario 4c, with its controls).

### Known limitations
x-d-p-gtk's own remaining dialogs (its file chooser until step 4, print until step 6, account) and apps that read dconf
directly follow the user's GTK theme, not the Grassfield appearance; GTK 3 and GTK 4 apps that open a file or link through
the portal may meet x-d-p-gtk's app chooser where the portal asks (step 5 replaces it); libadwaita snaps the accent to its
nine accents; the text highlight setting (`accent.highlight`)
does not reach GTK apps, whose selected text uses the accent (decision 2b-6); Qt 5 apps keep Qt 5's own look (ADR-0054,
amendment of 2026-12-29), and a Qt 6 app that names its own style, paints a control itself or gives it a style sheet keeps that; KDE's QML
apps (Kirigami) take the colours and the style's buttons, fields, sliders and tabs, but draw their menus, tool tips, switches, group boxes and list rows
themselves; after x-d-p-gtk signals a dconf change, apps see its value for
an instant before Grassfield's (decision 2b-13); outside a header bar a button or a field keeps the toolkit's height, 34 px, because apps
lay their windows out for it; GTK 3's calendar has no way to mark today; a joined field's focus ring passes under its neighbour; the round boxes
of GTK's selection mode keep the toolkit's drawing; a Flatpak app on a GTK 4
older than 4.20 (GNOME runtimes 48 and before) keeps the toolkit's look, and Qt and KDE apps in a sandbox keep Breeze (AP4c); an app that draws its own controls keeps them; an app started with its own
`GTK_THEME` keeps it, and in a plain GTK 4 one what is in the header bar then has other margins than it should; on the owner's GTK 4.22 plain GTK 4 apps do not read `accent-color` (the Grassfield theme carries the
accent). Code quality: `just check-tidy` covers the compositor only; a one-off clang-tidy run with its checks over the
backend left only Qt's idiom.

## 7. Print sheet (Print portal; P11; ADR-0035 D-7, owner decisions Q6, Q-32 and Q-35)

### Grassfield's print sheet (recomposed after the UI audit of 2026-12-09, section 10.4)
The habit kept: Print… opens a sheet on the document's window, with the document's pages on the left when the application sent
them, the settings beside them, Return to print and Esc to cancel. The form is Grassfield's own (cahier des charges § 2,
owner decision Q-35, `docs/design-system.md` sections 12.9, 12.10 and 13):
- **Surface.** Highland Mist of the panel class (`Material { mistClass: "panel" }`) at the sheet's radius (`radius.sheet`, the
  window's own corner); the window is clear under it so that the compositor's blur shows through. The compositor draws the
  shadow. The sheet is at the session's transparency and level, Reduce Transparency included (`FilesApp.mistTransparency`,
  `mistLevel`, read by `apps/mist.h`), though the other windows of grassfield-portal are opaque; its groups are on the opaque group fill. What lies behind it
  is unknown to that process: the tint is the one that keeps its text legible over black and over white.
- **Title.** The sheet's title (the application's, else "Print") at the top of the settings in the window title style
  (15/600, `window.titleSize`); a heading role is never used on a sheet (`docs/design-system.md` sections 5 and 12.10).
- **Grouped rows**, the form of Settings' groups (a caption in the headline style over rows on the group fill, `radius.group`,
  a hairline between rows, the title at the row's leading edge and its control at its trailing edge; `files.printRowHeight`
  and `files.printRowInset` refer to Settings' rows). No right-aligned label form, no label ending in a colon:
  - the printer's group (no caption: its one row names it): **Printer** (CUPS's printers, the default first, then
    **Add a printer…**, which opens Settings > Printers), the shared `Spinner` in the row while the printers are looked for
    and while the chosen one's options are read; **Same settings as last time**, a switch row shown once something was
    printed (grassfield-portal's Last Used Settings: the last print's two sides, colour, collation and printer options; on
    when the sheet opens on them, off for the printer's own defaults). There is no presets menu;
  - **Copies and pages**: Copies; Pages (All pages, Current page and Selection when the application has them, Some pages);
    for Some pages, a **Page numbers** row under it with the field ("1-3, 5"), Print dimmed until the numbers read;
  - **Layout**: Orientation (Portrait, Landscape) and Scale (not for a document sent first: it is laid out already), **Both
    sides** (Off, Flip on the long edge, Flip on the short edge) and **Colour** (Colour, Black and white) when the printer has
    them;
  - **Paper**: Paper size, then the printer's own **Paper source**, **Paper type** and **Quality** when it reports them. The sizes, the
    paper types, the trays and the output bins have our own words ("A4 (210 × 297 mm)", "Plain paper", "Main tray":
    `print::mediaDisplayName`, `PrintSheet.valueLabel`), the usual sizes first (`print::mediaRank`); CUPS's text, in English, stays for
    what only the printer names. **Some pages** gives its field the keyboard, and the row says what to type while Print waits;
  - **Output**: the printer's own **Output tray** and **Finishing**, when it reports them (the group is hidden otherwise).
  No disclosure sections: a printer's options are rows like the others.
- **Footer** (a hairline over `panel.sheetFooterHeight`): **Open in Viewer** at the leading edge; **Save as PDF…**, Cancel and
  Print (the default) at the trailing edge. All plain buttons; there is no "PDF" pull-down. The settings column grows when
  the footer's buttons need it (French, R-8.5).
- **Preview** (a document sent first only): the page on the left in `files.printPreviewWidth`, the shared `StateMessage` with
  its `Spinner` ("Preparing preview…") until a page is drawn, "No preview" when it cannot be; under it the page arrows, the
  toolbar's back and forward chevrons in one `ToolbarGroup`, and "n of N". Page Up and Page Down turn the pages too.
- **Short screens.** The sheet never grows past its screen less `files.printScreenRoom` (1366 × 768 included): the title and
  the groups scroll above the footer, and the control that takes the keyboard is scrolled into view.
- **Words** (`docs/design-system.md` section 13, sentence case): "No printers available", "Printers aren’t responding",
  "Looking for printers…", "Preparing preview…", "No preview". A list's words fit `files.printFieldWidth` in French too
  (`tst_printsheet`; « Les imprimantes ne réponden… » until 2027-01-01, VQ-040).

### Functional requirements
- PR1 `PreparePrint`: the sheet without preview (the document is not sent yet), every option the destination reports through
  CUPS (`cupsCopyDestInfo`), defaults from the destination; returns GTK's `settings` and `page-setup` keys and a token valid
  for the matching `Print` call.
- PR2 `Print` with a valid token: submits the document fd to the chosen CUPS destination with the chosen options, no UI; without
  a token: the full sheet with the preview of the document (Qt PDF for PDF, the first page of PostScript as an image when it can
  be rendered, else "No preview"; step 6b sends a document that is not a PDF to x-d-p-gtk instead, ADR-0035 6-12).
- PR3 "Save as PDF…" opens the D-4 save panel and writes the document there (PDF input) instead of printing.
- PR4 no printer: the sheet says "No printers available" with "Add Printer…" (opens Settings > Printers).
- PR5 never blocks: CUPS calls run off the UI thread with deadlines (a dead network printer never freezes the sheet); the UI
  falls back to forwarding the call to x-d-p-gtk as D-4.
- PR6 Grassfield's own apps print (owner decision Q-32, ADR-0072): File > Print… (Super+P) in the Viewer and in Memos makes the
  document a PDF and sends it to the session's Print portal without a token, so the sheet above opens with its preview
  (`apps/printdocument.h`; `docs/specs/preview.md`, `docs/specs/memos.md`).

### Acceptance criteria
- A-PR1 (L0) a fake CUPS (a scratch `cupsd` with a file-backed queue, or a mocked libcups seam) gets the job with the chosen
  options; option mapping tested in both directions with GTK's key names.
- A-PR2 (L1) evince with `GTK_USE_PORTAL=1` in a nested session prints a test page to a file-backed queue through the
  Grassfield sheet (screenshot).
- A-PR3 captures of the recomposed sheet in light and dark, at 1x and 1.25, with French and at 1366 × 768 (Q-35: captures at
  every change).

### Built in step 6a (ADR-0035 6-1 to 6-9)
- PR1 done without Presets and the printer's own options (6b): Printer (the application's last printer, else the default; Add
  Printer… last), Copies (up to what the printer takes), Pages (All Pages; Current Page and Selection when the application has
  them; a range typed "1-3, 5", Print dimmed until it reads), Paper Size (the printer's, its default first shown, 6-8),
  Orientation, Scale, and Two-Sided (Off, Long-Edge Binding, Short-Edge Binding) and Colour (Colour, Black & White) when the
  printer has them; another printer chosen dims Print until its options are read. The answer: GTK's settings (strings, with
  one copy: GTK 3 would render the copies itself) and page setup (doubles, no PPD name), and a token good once, for its
  application, for five minutes, that keeps the backend running while it lives (6-4, 6-5).
- PR2 with a token done: the job, named after the application, carries the copies, collation, paper, two sides and colour,
  never the pages, scale or orientation GTK already applied (6-4); only a PDF, sent as one, at most 2 GiB; a job the printer
  refuses is response 2. Without a token: x-d-p-gtk's dialog (6b).
- PR3 done: Save as PDF… (a plain button beside Cancel and Print since the recomposition; 6-3) opens D-4's Save panel through FileChooser with the application's name for the file;
  Cancel there brings the sheet back, under the application's id. Only a PDF, at most 2 GiB, is written, only in the folder the
  Save panel's answer named (resolved then), never through a link: the folder opened with `O_NOFOLLOW` all the way from "/", a
  temporary file made there with `O_EXCL | O_NOFOLLOW`, synced and renamed over the name (a link at the name is replaced; a file
  that may not be written stays) (6-3). The application never gets the path (its `output-uri` is `file:///dev/null`).
- PR4 done: "No printers available" (or "Printers aren’t responding"), Add a printer… opens Settings > Printers, Print dimmed,
  Save as PDF… and Open in Viewer kept.
- PR5 done: CUPS's calls run on threads of their own with deadlines (listing 3 s and its own 2, a printer's options 8 s and 2,
  a job's connection 10 s and 30 s without progress, from its first request) and libcups' cancel flag; a sheet that cannot show sends the call to
  x-d-p-gtk (RequestHost).
- A-PR1: `tests/unit/portal/tst_printlogic.cpp` (both directions with GTK's names and types; the CUPS options; what reaches
  CUPS: PWG paper names, the document's type, the job's name), `tests/unit/portal/tst_print.cpp` (the D-Bus interface with
  fakes: tokens, Save as PDF through the Save panel and never through a link, no printer, another printer, the forward; the
  writer: links at the name and in the folder's path, a failed last step, the size limit, permissions kept),
  `tests/integration/print_cups.sh` (libcups against a scratch cupsd: printers, options, a job with its options kept on it, a
  printer language refused before any job). A-PR2 without the nested session: `portal_filechooser.sh` scenario 9 (the real frontend, the sheet's test answer, the
  job in the scratch scheduler with its copies); evince in a nested session is the integrator's. A-PR3: the integrator's.
- `tests/unit/tst_printsheet.qml`: the sheet's form (the Mist panel class at the session's transparency, the title style, the groups, no right-aligned
  label, no colon), its states, keys, Save as PDF… and the late-keyboard hold.

### Built in step 6b (ADR-0035 6-10 to 6-30)
- PR2 without a token done: Print with no sheet before it (libportal's callers) opens the sheet with the document's preview on
  the left, one page at a time with the page arrows and "1 of N", and Page Up / Page Down (6-14); Orientation and Scale are not offered (the
  document is laid out), Pages is All Pages or a range, which the printer applies (`page-ranges`), and the paper of the
  document's first page is chosen where the printer has it (6-13). The document is kept in an unlinked private file on disk
  (the user's cache folder), within one 2 GiB budget for every document waiting (6-11, 6-21), and its pages are drawn by a
  confined child of grassfield-portal (Qt PDF; Landlock: reading under /usr only; a measured seccomp allow-list: no socket,
  program, process, lock, ioctl, nor any act on another process; setsid, the locale's variables only, 512 MiB, one child at a
  time, one thread when it confines itself; an unlisted call answers ENOSYS; raw pixels read back; no preview when the
  confinement cannot be installed) (6-10, 6-20, 6-25 to 6-27). The same confinement holds the reader of a found file for Search
  (`--document-text`, `docs/specs/text-commands.md` section 7), which the shell starts and which knows nothing of printing. The sheet may print as soon as the document is kept, its preview
  coming apart, and the document's own paper chosen with the first printer's options, or suggested when its size comes after
  them (6-13, 6-28). Print sends the job at once from that file and the sheet goes (6-15); a document that is not a PDF goes to
  x-d-p-gtk as it came, or fails when it came on a pipe, as does one whose sheet does not show in time once part of a pipe was
  read (6-12, 6-24); one the full budget refuses goes to x-d-p-gtk as it came when it is a file (6-28).
- PR3 done (6-16; the "PDF" pull-down of step 6b became two plain buttons with the recomposition): Save as PDF… (6-3's Save
  panel and writer) and Open in Viewer: a private copy in `$XDG_CACHE_HOME/grassfield/preview` (a name within 255 bytes; the
  copies older than a day, or beyond 16, removed), written as Save as PDF writes, opened in the Viewer started as the Dock
  starts an application (`systemd-run --expand-environment=no`) (6-17, 6-22). In both flows.
- PR1 done with Last Used Settings (6-18; shown since the recomposition as the switch row "Same settings as last time"
  instead of a Presets menu): one for every printer, kept in grassfield-portal's state when Print sends a job (two sides,
  colour, collation and the printer's own options, never the copies, pages, paper, orientation or scale), the sheet opening on
  them when there are some; and with a printer's own options (6-19): Paper source, Paper type and Quality as rows of the Paper
  group, Output tray and Finishing as rows of the Output group (step 6b's "Media & Quality" and "Printer Options" disclosure
  sections are gone), only what the printer reports with two values or more, its defaults first (the user's lpoptions, else
  the queue's), each value sent as CUPS takes it, only one the printer listed and only when the queue would not apply it by
  itself (the user's lpoptions value goes; 6-23); the standard finishings named in the UI language.
- A-PR1 extended: `tst_printlogic.cpp` (options, page ranges, Open in Viewer, presets and their JSON, file names within 255
  bytes), `tst_print.cpp` (the confinement against the security review's probes, the child's environment and session, the
  private file and its budget, the pages drawn by the child, a document sent first through the D-Bus interface, one that is not
  a PDF, one on a pipe never sent on truncated, Open in Viewer and its copies' bounds, Last Used Settings, a printer's
  options), `print_cups.sh` (the scratch scheduler reports the queue's
  own options with their names and defaults, and keeps them on the job), `tst_printsheet.qml` (Same settings as last time, the
  printer's options in the Paper and Output groups, Save as PDF… and Open in Viewer, the preview and its pages). A-PR2 without the nested session: `portal_filechooser.sh` scenario 9b (Print with
  no token through the real frontend: the sheet, the backend's child counting the pages, the job in the scratch scheduler with
  the document as sent). Evince or a libportal application in a nested session, and A-PR3, are the integrator's.

### Known limitations
Only portal clients get it (Chromium's and Firefox's own previews, LibreOffice, Electron and Qt apps keep their dialogs); no
preview when the app asks for settings before it renders (the portal sends the document later); printer setup stays in
Settings. Step 6b: no named presets, no pages per sheet, page order or odd and even pages, and a PPD's vendor options with no IPP name are not shown (the printer's defaults apply);
a document sent first that is not a PDF gets x-d-p-gtk's dialog; the preview needs Landlock (a kernel from 5.13 with Landlock
enabled, as Arch's is) and x86_64 or aarch64 (the allow-list is measured on x86_64 only), else it says "No preview" and the
document still prints; the child can still learn a path's metadata (whether a file exists, its size, times and mode; never its
contents: Landlock does not cover stat); Open in Viewer's copies stay in the user's cache folder for up to a day (16 at most), where an
application allowed to read that folder can read them; a finishing that is neither standard nor named by CUPS is shown as its
keyword in English words. When the sheet cannot show and PreparePrint goes to x-d-p-gtk,
a GTK 3 application asking for n copies gets n × n (GTK renders the n copies its answer names and x-d-p-gtk's job asks for n
again): upstream's behaviour, relayed unchanged (ADR-0035 6-4). Save as PDF goes to the folder the Save panel's answer named as
it resolves a moment later: an application that can write in the folder above can swap the chosen folder for a link in that
moment (6-3). A raw print queue passes a document's bytes to the device as they are (6-4). The recomposed sheet's Mist and
its blur behind the window are not verified in a nested session yet (the compositor blurs a translucent client window by its
global `decoration.blur`; a session that turns it off shows the Mist's tint without blur).

## 8. Bluetooth pairing (BlueZ Agent1; inventory O7; ADR-0035 D-11, owner decision Q9; built in step 10, decisions 10-1 to 10-16)
A security module (the secret sheets fed by grassfield-prompter, "BlueZ pairing" in the amended rule, owner decision Q12): R12
applies (opus PASS, fail closed, nothing logged). From step 10 a pairing step that needs the user (a code to type, show or
compare, an incoming pairing or service) is drawn by the shell's secret sheet, in the one queue (section 5, SC2).

### macOS reference behavior
Pairing a keyboard shows "Connection Request from “Name”" with the code to type on the device or to compare, Cancel / Connect;
a device that asks for a PIN gets a PIN field; an incoming request from an unknown device asks before anything connects;
nothing is accepted silently.

### Functional requirements (as built in step 10)
- BT1 (decisions 10-1, 10-2) the bridge (`bridges/prompter/src/BtAgent.{h,cpp}`, `BtPairing.{h,cpp}`) registers
  `org.bluez.Agent1` at `/org/grassfield/prompter/BluetoothAgent` as a `KeyboardDisplay` agent and asks to be the default
  (`RegisterAgent`, `RequestDefaultAgent`) while a shell whose hello lists `bluetooth` is connected, unregisters when it goes,
  registers again when `org.bluez` gets a new owner; the system bus as in SC8 (the fixed socket in the session). Omarchy's
  `bt-agent` does not run in the Grassfield session: `packaging/systemd/bt-agent.service.d/10-grassfield.conf`
  (`ConditionEnvironment=!GRASSFIELD_SESSION=1`, and `PartOf=graphical-session.target` so that one an Omarchy session started
  stops with it even when the user manager stays), installed to `/usr/lib/systemd/user/bt-agent.service.d/`, and
  `grassfield-prompter.service` stops one still running before it starts (opus review of step 10, MAJOR). BlueZ's check
  (10-1): with no agent at all (the shell not connected) bluetoothd makes the adapter non-bondable and refuses every step that
  needs an agent; nothing is accepted silently, so `bt-agent` is not kept as a fallback (it would accept incoming pairings
  without asking exactly then).
- BT2 (10-4 to 10-7, 10-10, 10-11) each Agent1 method is one form of the secret sheet: the device's glyph, "The Bluetooth
  device “Name” asks to connect" (the UI audit of 2026-12-09, section 10.5; "Connection Request from “Name”" before), "Device
  address: <address>" (kept on the sheet: a device names itself, its address tells two apart), then Grassfield's sentence:
  - `RequestPinCode`: "Enter the device’s PIN code.", a PIN field (1 to 16 letters and digits), Cancel / Connect;
  - `RequestPasskey`: "Enter the code shown on the device.", a code field (6 digits), Cancel / Connect;
  - `DisplayPinCode`, `DisplayPasskey`: "Type this code on the device, then press Return on it.", the code large, for a
    passkey "Digits typed on the device: N of 6" updated on each `DisplayPasskey` of the same code without touching the
    keyboard (10-8); Cancel alone, which asks bluetoothd to `CancelPairing` the device; bluetoothd gets its reply at once
    (it hands a PIN to the controller only then) and the sheet goes when bluetoothd leaves, when the device is reported
    paired, disconnects or is removed, when another code is shown (one at a time), or after 55 s (10-6, 10-16);
  - `RequestConfirmation`: "Connect only if the device shows the same code.", the passkey as 6 digits, Cancel / Connect;
  - `RequestAuthorization`: "The device wants to pair with this computer.", Decline / Connect;
  - `AuthorizeService`: "The device wants to use <profile> on this computer." (audio streaming, media remote control, headset
    audio, hands-free calling, file transfer, sending files, network sharing, keyboard or mouse input, phonebook access,
    message access, a serial port, dial-up networking; otherwise "a Bluetooth service" with its UUID), Decline / Connect.
  Every pairing step is held until a click past the guard (10-7): no key answers an authorization or a comparison, nothing
  typed elsewhere reaches a code field. bluetoothd gets the code or an empty reply on Connect, `org.bluez.Error.Canceled` on
  the user's Cancel of a code or a comparison, `org.bluez.Error.Rejected` on Decline and on every other end (the shell gone or
  refusing, a wrong answer, the bound of 8, bluetoothd's departure, no answer within 55 s, under bluetoothd's own 60 s);
  `Cancel` from bluetoothd withdraws its call still waiting for a reply (shown or queued), never a code shown (10-4);
  `Release` (bluetoothd stopping) is answered. A code sent lingers as "Code
  sent" (10-13).
- BT3 (10-9) the device is named by its `Alias` from `org.bluez.Device1` (else its `Name`, else its address), read
  asynchronously from the same owner of `org.bluez` (2 s at most), plain text flattened and capped at 64 UTF-16 code units,
  shown only as a quoted field of Grassfield's sentence; its address (the object path's) is shown under the title so
  look-alike names can be told apart; its `Icon` only as one of a fixed list of glyphs, else the Bluetooth glyph.
- BT4 (10-3) the agent accepts calls only from the current owner of `org.bluez` on the system bus, asked when each call
  arrives; other callers get `org.bluez.Error.Rejected` and no sheet; a stranger's `Cancel` cancels nothing. Every argument is
  checked before anything is shown (a device path of bluetoothd's form, a passkey of at most 999999, a PIN to show of 1 to 16
  letters and digits, a canonical UUID): anything else is Rejected without a sheet. Its sheets go through the same queue and
  bound of 8 as the other secret sheets (section 5, SC2, and its lanes: bluetoothd keeps two places, which waiting
  application requests never take; a pairing step that finds no place left to it is Rejected at once, never queued).
- BT5 (10-12) Settings' Bluetooth pane (PR #8) owns discovery and the adapter's state and is unchanged: its `Pair()`, made
  without an agent of its own, asks the default agent, the bridge, so a pairing that needs a code or a comparison shows the
  sheet; a device that needs neither pairs without one.

### Acceptance criteria
- A-BT1 (L0) a fake BlueZ on a private system-style bus drives every method; mutants removing the "no automatic yes" rule or
  the caller check fail. Step 10: `tests/security/bluez_agent.sh` (a fake bluetoothd, `tests/fixtures/fake-bluez.py`, serving
  AgentManager1 and Device1 objects as BlueZ 5.87 does; a fake shell; an attacker; Settings' Pair() through `dbus-send`; the
  shared bound with libgcr's clients, the applications' queue included; a bridge with a short answer time; `--mutants`), `tests/unit/prompter/tst_prompter.cpp`
  (the argument checks, the device's name, the passkey's form, the prompt and progress lines; plain and ASan/UBSan),
  `tests/security/tst_prompter.qml` and `tst_secretsheetmodel.qml` (the kind read strictly, the answers, the sheet's words and
  rules), `tests/security/secret_sheets.sh` (the real agent and sheet: held, no key answers, Decline, the code rules, a code
  shown with Cancel alone following its progress without touching the keyboard; mutants), `tests/security/secret_bridge.sh`
  (the shell's real client against a fake bridge and, end to end, the real bridge with the fake bluetoothd).
- A-BT2 (L2, owner) pairing a keyboard that needs a passkey and a phone that compares a code; opus PASS before merge.
- A-BT3 (L1) nested scenario for step 10 (owner approval: `just nested-up`, `just shot`): as for step 9c (section 5, A-SC7), a
  second private dbus-daemon as the "system" bus (the session bus's test configuration with `<type>system</type>` and its own
  socket under `/tmp`, as `tests/security/bluez_agent.sh` writes it) and the fake bluetoothd on it (`env
  DBUS_SYSTEM_BUS_ADDRESS=<that bus> GF_TEST_BUS_DIR=/tmp python3 -I tests/fixtures/fake-bluez.py --log /tmp/bz.log --commands
  /tmp/bz.cmd`), the bridge started with the same `DBUS_SYSTEM_BUS_ADDRESS`, the dev shell restarted on its socket; once
  `/tmp/bz.log` says `#default`, `echo 'device AA_BB_CC_DD_EE_01 alias=Desk-Keyboard icon=input-keyboard' >/tmp/bz.cmd`, then
  `echo 'confirm c1 AA_BB_CC_DD_EE_01 42' >/tmp/bz.cmd`: `just shot pairing-confirm` (the keyboard glyph, "The Bluetooth device
  “Desk-Keyboard” asks to connect", the address, 000042, held), click past the guard, Connect (`/tmp/bz.log` gets `c1 ok`); `echo
  'passkey c2 AA_BB_CC_DD_EE_01' >/tmp/bz.cmd`: `just shot pairing-passkey`, type six digits, Return (`c2 ok <number>`); `echo
  'display-passkey AA_BB_CC_DD_EE_01 123456 0' >/tmp/bz.cmd` then the same line with 1, 2 and 3 typed: `just shot
  pairing-display` (Cancel alone, "Digits typed on the device: 3 of 6"; the keyboard stays where it was), `echo 'paired
  AA_BB_CC_DD_EE_01' >/tmp/bz.cmd` (the sheet goes); `echo 'service c3 AA_BB_CC_DD_EE_01
  0000110b-0000-1000-8000-00805f9b34fb' >/tmp/bz.cmd`: `just shot pairing-service` (Decline / Connect, "audio streaming").
  Visual NOT verified in step 10; a real bluetoothd with a real keyboard and a real phone are the owner's L2 checks (A-BT2).

### Known limitations
Agent precedence with another agent that also asks to be the default is BlueZ's (the last one to ask wins,
`src/agent.c:139-154`): a program of the user that registers its own agent and asks to be the default (`bluetoothctl`'s
`default-agent`) takes the pairings until the bridge registers again (the shell's next connection, or bluetoothd's restart);
an application with an agent of its own gets its own pairings (BlueZ's design). Legacy devices with fixed PINs need the user
to know the PIN. While the shell is not connected bluetoothd has no agent in the Grassfield session: a pairing started then
from Settings works only for a device without keys or a screen and is not kept as a bond, and an incoming one is refused
(10-1); with `AlwaysPairable = true` in `/etc/bluetooth/main.conf` (not BlueZ's default; Omarchy 4.0.4 does not set it; on
the owner's machine UNVERIFIED) the adapter stays bondable without an agent, with the NoInputNoOutput capability, and the
kernel itself would then accept an incoming Just Works pairing while the shell is not connected (`hci_event.c:5393-5394`):
`grassfield-login-check` (after every install and upgrade) warns then, and Grassfield never changes the file (10-15).
Omarchy's `bt-agent.service` does not stop with its session by itself (no `PartOf=`): Grassfield's drop-in adds it, and the
bridge's unit stops a bt-agent still running before it starts (10-1 amended; checked under a systemd 262 user manager in a
container, not on the owner's machine). bluetoothd hands the PIN of `DisplayPinCode` to the controller whatever the
agent answers (`src/device.c:7609-7618`): the sheet cannot refuse such a pairing, only not show the code (the device then
times out). The user's Cancel of a code shown stops a pairing Settings started (`CancelPairing`); one the device started ends
at its own time limit. One code is shown at a time: a newer one (another device) withdraws it (10-16). A device in range
names itself (look-alike names: the address under the title tells them apart); a
service bluetoothd does not name is shown by its UUID. A code sheet left open is withdrawn after 55 s (bluetoothd stops
waiting at 60 s). GDBus marshals a copy of a PIN into the reply it writes and frees it unwiped (10-14). Real devices, the
nested scenario and the sheets' look are not verified (A-BT2, A-BT3).

## 9. KIO's dialogs in Files and the panel (inventory K3–K7, K9; ADR-0035 D-12 a, owner decision Q11; built in step 4a for Files)

### macOS reference behavior
Finder's own alerts: "An item named “X” already exists in this location. Do you want to replace it with the one you're
moving?" ("An older item named…" or "A newer item named…" when the dates tell) with Keep Both / Stop / Replace, Skip and
"Apply to All" for several items; "The operation can't be completed because you don't have permission…" with Skip / Stop;
the certificate sheet ("… can't verify the identity of the server “X”", Show Certificate, Cancel / Continue); Open With >
Other… opens the Choose Application panel. No progress window opens for Undo.

### Functional requirements
- KD1 Files (and, from step 4b, `grassfield-portal`) sets Grassfield's UI delegate, KIO's own `KIO::JobUiDelegate` class with
  Grassfield's KIO delegate extensions as its children, on every job it starts, and makes it KIO's default delegate factory
  while it runs (ADR-0035 4a-2: KIO gives its own sub-jobs and Undo's jobs a default delegate of their own, which
  `KIO::delegateExtension` reads before the parent's, `src/core/jobuidelegatefactory.h:102-126`; KIO's factory comes back when
  Files' prompts go):
  - `AskUserActionInterface`: rename/overwrite (Replace / Skip at the leading edge, Replace drawn as a destructive choice; Stop / Keep Both at the
    trailing edge; without Keep Both, Skip takes its place; "Merge" for a folder onto a folder, Apply to All for several items; Keep Both names the new item as KIO does,
    `KFileUtils::suggestName`; Resume / Start Over / Stop for a copy that stopped part way), skip (Try Again, or Rename for characters the destination refuses, Stop, and for several
    items Skip and Apply to All; one item that can't be retried: OK), the permanent deletions KIO asks about (a plain move to the Trash is not asked), `requestUserMessageBox` as a sheet
    with the worker's buttons (Show Details for its details), `askIgnoreSslErrors` as the certificate sheet (Show Certificate
    lists the chain as text: subject, issuer, validity, SHA-256, the problems found): Cancel is the default button (Return
    and Esc cancel); Continue accepts for 30 minutes, KIO's "Current Session only"; a permanent rule ("Forever") only when
    the user ticks "Always trust “host”", shown with the certificate and unticked at every opening (ADR-0035 4a-6);
  - `OpenWithHandlerInterface`: Finder's alert for a type with no application, then the Choose Application panel (section 2,
    OW3; 4a-5, 5c-3);
  - `UntrustedProgramHandlerInterface`: refuses with a notice (Files' `LaunchGuard` decides first and never hands an
    executable to KIO: Files runs programs itself, after its own checks and sheet, `docs/specs/security.md` § Files opens
    apps the Gatekeeper way; this is the second guard).
    `OpenOrExecuteFileInterface` has no installed header in KIO 6.31: Files never enables the job option that asks it (4a-4).
- KD2 every answer is the KIO answer the widget dialog gives for the same choice (`RenameDialog_Result`, `SkipDialog_Result`,
  `KIO::WorkerBase::ButtonCode`), so jobs behave exactly as before.
- KD3 the sheets show in the Files window the user last worked in when the question came, one at a time, and stay there
  until answered (in another window if that one closes); a question waits while another sheet or a menu of that window is
  open (Go to Folder, a confirmation, a context or toolbar menu) and keeps its choices; while shown it keeps the keyboard;
  a question whose job ends goes away unanswered; keyboard as common rule 3 (4a-9).
- KD4 errors and warnings KIO shows by itself (where KIO turns its automatic handling on) are notice sheets; Undo reports its
  errors on the window's error line, keeps a copy changed since it was made and says so (4a-11); no job of Files opens
  KIO's progress window (4a-12).
- KD5 Paste is offered for items only: text or an image on the clipboard is not pasted (4a-14).
- KD6 Return never takes a warning's action or a deletion (Cancel, or the secondary action where there is no Cancel,
  4a-17); in the copy/move conflict sheet Return keeps both items, or skips the item where no other name is possible, and stops
  where only Replace is left (Merge onto a folder, whose items are asked about one by one by the same rule; Resume for a copy
  that stopped part way): no item is lost by habit, and the sheet says what becomes of a replaced item: to the Trash, from which Undo brings it back, or gone where nothing can keep it (ADR-0035 Q18,
  amended on 2026-12-24); a question takes no input for the double-click interval after it shows, a key's auto-repeat answers nothing,
  and a question opens with the keyboard on the sheet,
  not on a button clicked before (4a-18); a question that lets a program run or trusts a server (a program to open, a certificate, a worker's
  warning) follows common rule 3's AnswerGuard too, "Always trust" included, which is unticked again when a key was typed for another window;
  a long text scrolls inside the sheet, the buttons stay on screen (4a-19); names
  inside KIO's texts show their direction controls (4a-20).

### Acceptance criteria
- A-KD1 (L0) every choice of the conflict, skip and message sheets gives the KIO answer the widget dialog gives
  (`tests/unit/files/tst_kioprompts.cpp`, table test); real KIO copy and move jobs through KIO's file worker in a scratch home,
  answered as the sheets answer, do what that answer says (Replace, Keep Both, Stop, Skip with Apply to All asked once, a
  folder copied and a folder moved onto a folder merged, a file onto a folder never "Merge", a sheet's reply, a withdrawn
  question; `tests/unit/files/tst_kiodialogs.cpp`); the sheets' texts, buttons and replies (`tests/unit/tst_fileskiosheets.qml`);
  the window that shows a question, a question that waits for Go to Folder and for a menu, a sheet that takes the
  keyboard back, and the safe answer with no window (`tests/unit/tst_filesbrowser.qml`).
- A-KD5 (L0) Return on a warning and on a deletion cancels (or gives the secondary action); a double click and a repeated
  Return answer one question only; Return is the default button's after a Tab in the last question; a 200-line message
  keeps the buttons inside the window; direction controls in KIO's texts show as <U+XXXX> (`tst_fileskiosheets.qml`,
  `tst_kioprompts.cpp`).
- A-KD2 (L0) no widget is created by those jobs, KIO's own jobs resolve Grassfield's extensions, an error KIO reports itself
  is a notice, Undo of a changed copy keeps it, a job KIO tracks makes no progress window, only items are pastable, and
  Files' sources hold no KIO or Qt widget dialog, set no other delegate, never use KIO's paste test and never enable "open
  or execute" (`tst_kiodialogs.cpp`).
- A-KD4 (L0) certificate: Return and Esc cancel; Continue answers KIO's follow-up with "Current Session only" (30 minutes),
  and with "Forever" only when "Always trust" was ticked, also when the follow-up comes late; never after Cancel or after
  another question (`tst_kioprompts.cpp`, `tst_kiodialogs.cpp`, `tst_fileskiosheets.qml`).
- A-KD3 F1 against Finder's conflict alert and certificate sheet captures.

### Known limitations
- KF6 apps other than Files keep KIO's own dialogs (inventory K8, themed by D-8); network passwords are section 5's (SC9).
- While a sheet is open, the window's menu commands and keys stay live (as with Files' other sheets, Go to Folder and the
  deletion confirmations); macOS disables them under a sheet.
- The certificate path is tested on KIO's answers (table, extension and sheet), not against a live https server with a bad
  certificate.
- A worker's message box whose job's delegate is deleted before the user answers goes unanswered, and KIO's notification
  queue then waits for it, holding the later message boxes of Files' workers (`usernotificationhandler.cpp:43-54`); KIO's
  own widget handler behaves the same way.


## 10. Screenshots and screen recording (inventory O1, O2, P8; ADR-0035 D-10, owner decision Q4; built in step 8; the toolbar and recording: ADR-0045 OC-1)

### Habit kept (cahier des charges R-0.4)
Shift-Super-3 captures the screen and Shift-Super-4 an area or a window; Shift-Super-5 opens a capture toolbar near the bottom
of the screen, over the Dock, to choose what is made and of what, the options and the action; Esc closes it, from a control of the bar too (an open Options menu first), Return captures. A
recording shows a stop item in the menu bar until it is stopped. The forms and the words are Grassfield's (SC7, SC9; UI audit
of 2026-12-09, 5.8: the toolbar recomposed, owner decision Q-35).

### Functional requirements
- SC1 Shift-Cmd-3 captures every display, one picture each, as macOS does (8-4). Shift-Cmd-4 and Print capture a
  selection (the numeric keypad's 3 and 4 work as the top row's, NumLock on or off: keycodes 89 and 83, `system.lua`): a crosshair over the live screen in Grassfield's colours (`capture.*`: an even veil; the window or display
  under the pointer outlined).
  - A drag captures that area.
  - A click captures the window drawn on top under the pointer (on a workspace with a fullscreen or zoomed window, that
    window or one pinned over it), or the display under it when no window is there (the Desktop, the menu bar, the Dock).
  - Esc, or a second press while the crosshair shows, cancels without saving; only this helper's crosshair is cancelled.
- SC2 Each file is saved where Destination says (SC11; by default the Screenshots folder in the Pictures folder, not the Desktop:
  owner 2026-11-07) as macOS names it, translated (the next display's " (2)"), and never overwrites a file; the folder never
  shows a picture being written. The keys follow the toolbar's Destination (`capture.location`). The user's folders are
  xdg-user-dir's, never the home folder.
- SC3 The focused display's picture, or the selection, is copied to the clipboard as PNG.
- SC4 A notice shows the picture, as the shell's ordinary banner (then in the Notification Center). A click or its "Open in
  Preview" button opens the capture's pictures in Grassfield's Preview for 2 minutes; then the notice goes. The next capture
  closes it first, so no picture shows the notice of the one before.
- SC5 No Omarchy command or shortcut is named, and no tensaku. Only the real session runs the capture keys and the stop key;
  the nested session never captures the owner's screen (the toolbar opens there, and runs no helper unless a dev session
  names one, `GRASSFIELD_CAPTURE_HELPER`, ADR-0019).

### Capture toolbar
- SC6 Shift-Super-5 (`config/hypr/grassfield/bindings.lua`, the shell's `capture toggle`; the numeric keypad's 5 too, NumLock on
  or off: keycode 84) opens the toolbar on the focused display; again, it closes. It is a shell layer surface (`grassfield-capture`, `shell/capture/CaptureToolbar.qml`) over the
  whole display that holds the keyboard (exclusive, as Search) and swallows the clicks around the bar; opening it closes
  Overview, Apps, Search and the app switcher (ExclusiveSurfaces) and an open menu; the key focus returns to the window that
  had it when it closes. It never opens while the session is locked (`SessionState.refuses("capture")`) and closes when the
  session locks.
- SC7 Layout, Grassfield's own bar (UI audit of 2026-12-09, 5.8: the former bar repeated another system's layout and labels word
  for word; owner decision Q-35; R-0.4): a floating plate of Highland Mist (the panel class, `docs/design-system.md` § 4.3) with
  the floating corner (`capture.toolbarRadius`, ref `radius.panel` 18: not a capsule), `capture.toolbarHeight` 50 (a toolbar
  group with `capture.toolbarPadding` = `spacing.md` above and below and at the ends), centred `capture.toolbarBottomGap`
  (`spacing.xl`) above the Dock's band (or the display's bottom edge). It is built of the toolbar's one grammar
  (`docs/design-system.md` § 12.9: `ToolbarGroup`, groups `capture.toolbarGroupGap` = `spacing.md` apart), named "Capture"
  for a screen reader (Q-25):
  - **Close**: a single-button group with the one close symbol (`CloseGlyph` through `ToolButton`'s `close-glyph`, R-4.9.2);
  - **what is made**: a group of two radio buttons, "Picture" and "Video" (captions), shown only with the recorder (SC17);
    Video is disabled while a recording runs;
  - **of what**: a group of four radio buttons with their glyphs, named for a screen reader and in their tooltips: "Whole
    Screen" (`capture-screen`), "One Window" (`capture-window`), "An Area" (`capture-selection`), "Text in an Area"
    (`capture-text`). All four stay whatever the kind, so the bar keeps its width and nothing moves under the pointer when
    the kind changes: a video is of the whole screen or an area, so One Window and Text in an Area are disabled for a video,
    and both video areas while a recording runs;
  - **the tools** (ADR-0079 § 3.2 and § 5; `docs/specs/capture-suite.md` § 3.1 and § 3.5): a group of three buttons, Pick Colour
    (`eyedropper`), Ruler (`ruler`) and Draw on Screen (`draw-screen`), named for a screen reader and in their tooltips. Each closes the
    toolbar and starts; the first two are disabled while the helper is not idle;
  - **Options**: a single-button group, its caption and a chevron (`capture.toolbarChevronSize`), pressed in while its menu
    is open;
  - the action, Capture or Record (the shared primary `Button`, a push button on the groups' middle line).
  The kind and the area are one mode (`CaptureModel.modeFor`, `kindOf`, `areaOf`, `areasFor`): Picture with the four areas
  are the modes `screen`, `window`, `selection`, `text`; Video with Whole Screen and An Area are `recordScreen` and
  `recordSelection`. Changing the kind keeps the area where the new kind offers it, else takes An Area. A selected button
  shows its group's plate; hover, pressed and disabled are the shared controls'; Increase Contrast outlines them and raises
  the Mist; Reduce Transparency makes it opaque; the bar does not move (Reduce Motion has nothing to change).
- SC8 Keys: Esc closes (an open Options menu first), Return and Enter run the action, Left and Right choose the previous or
  next mode, in the bar's order (a picture of each area, then a video of each). A click on a kind or an area chooses the mode
  they make; the mode is kept (`capture.mode`) and the toolbar opens in it next time.
- SC8a The modes act on the toolbar's own surface (the design review of OC-1, H1; `CaptureToolbar.qml`, the
  pure decisions in `CaptureModel.js`):
  - Capture and Record Selected Portion: as soon as the mode is chosen a frame shows on the toolbar's display, the rest of the
    display dimmed (`capture.frameVeil` around it, black at 45 percent: the helper's crosshair keeps `capture.veil`, `capture.border` and `capture.borderWidth` on it), with eight handles (discs of
    `capture.handleSize`, taken in a `capture.handleHitSize` square, the corners first). A drag on a handle resizes the frame
    (past the opposite edge it turns over), inside it moves it, outside it draws a new one; it stays on the display and at
    least `capture.frameMinSize` each way. While dragging, the size readout (W × H of the picture, in pixels: the logical size
    at the output's real scale: Hyprland's monitor scale, 1.25 gives 1145 × 630 for a 916 × 504 frame, never the layer
    surface's integer ratio) shows beside the pointer on a small Mist plate (`capture.readout*`). The pointer is a crosshair
    outside the frame, a move pointer inside, a resize pointer on a handle. The frame opens on the display's last one
    (`capture.lastSelection`, per display name, brought back on the display), else a centred frame half the display each way (from the screen's own logical size: the toolbar's window is 0x0, then 100x100, while it maps).
    Capture, Record and Return act on its geometry.
  - Capture Selected Window: the window under the pointer is tinted with the accent (`capture.windowHighlightOpacity`, its
    corner the window's own superellipse, `capture.windowHighlightRadius` at `capture.windowHighlightPower`): the window drawn on top there among the shown Desktop's windows of
    the platform's window list (`Compositor.windowsOn`), the most recently focused one in Hyprland's focus order (`focusHistoryID`, re-read when the toolbar opens; Hyprland raises the window it focuses, and its order covers XWayland windows, which have no foreign-toplevel handle for the shell's own recency), a full-screen window hiding those
    activated before it, clipped to the display. A click captures that window; a click where no window is does nothing; Esc
    closes. Every display's surface takes the pointer in this mode (input only; the bar stays on the toolbar's display, the keyboard
    follows the pointer's display: a layer with Exclusive keyboard keeps the pointer on its own display in the compositor). The pointer over a display is the camera of Grassfield's cursor theme, drawn by the plugin (docs/specs/capture-suite.md C2b; the crosshair without it); the bar keeps the arrow. Return and Capture take the window under the
    pointer, else the helper's crosshair (the fallback).
  - Capture and Record Entire Screen: a click on any display captures or records that display (every display's surface takes
    the pointer, the keyboard following the pointer's display as in Capture Selected Window); the Capture button still captures every display, Record the toolbar's display.
  - The geometry goes to the helper as `--geometry "X,Y WxH"` (the compositor's logical coordinates, whole numbers) and the
    display clicked as `--output NAME`; the helper refuses (exit 2, nothing captured) a geometry that is not wholly on one
    enabled display or has no size. Its crosshair stays only as the fallback when the surface has no geometry to give.
- SC9 Options (the shared `PopupMenu` with section headers and check marks, opened above the button, inside the toolbar's
  surface), in Grassfield's words (UI audit 5.8: the former rows were another system's, word for word): Destination
  (Screenshots, Desktop, Documents, Clipboard, Viewer; a video lists Videos, Desktop, Documents and Viewer: Screenshots and
  Videos are one choice, the default place, named after its folder; then the person's own folder by its name once there is one,
  and Other Folder…, which closes the toolbar, asks for a folder in the session's own panel (`grassfield-screenshot
  --choose-folder`) and opens it again with the choice: `capture.folder`, and `capture.location` "folder"; a folder that is not
  there falls back to the default place, nothing is lost), Delay (None, 3 Seconds, 5 Seconds, 10 Seconds),
  Microphone for a video (None, the default input by its name and, with several inputs, each of them by its name; one that is not
  connected is the default one), then Options: Show a Thumbnail Afterwards, Keep the Last
  Area (the area modes), Include the Pointer, Hide Icons on the Desktop, Calm While Recording (a video) and, for a picture of
  an area, the action Capture the Last Area Again (ADR-0066 A8; unavailable while Keep the Last Area is off). French: Destination,
  Délai, Microphone, Options; « Afficher une vignette ensuite », « Garder la dernière zone », « Inclure le pointeur »,
  « Masquer les icônes du bureau », « Calme pendant l’enregistrement », « Capturer à nouveau la dernière zone ». Capture Text has Options only (its text goes to the clipboard: no Destination, Delay or pointer). A choice is saved at once
  (`capture.location`, `capture.timer`, `capture.microphone`, `capture.showPointer`, `capture.showThumbnail`,
  `capture.rememberSelection`, `capture.hideDesktopIcons`, `capture.recordCalm`). Hide Icons on the Desktop hides the desktop icons while
  the toolbar is open, for 2 s after it started the helper and while the helper's phase is not idle. Under a recording, the option Calm While Recording
  silences notification banners while it runs, while the screen is being filmed: a runtime fact only (the notification
  service's silence is the person's own Calm, as saved, or a recording with `capture.recordCalm` on, `CaptureFile.recordingCalm`; no allowed app breaks it). Nothing is saved and
  `calm.on` is never written, so a crash, a restart or a log out cannot leave anything on, and the user's own choice is never
  overwritten. The notifications are held as under Calm (kept in the Feed, critical ones still shown); the
  menu bar's and Quick Settings' Calm indicators follow the person's own setting only. A shot started by a key (Shift-Super-3 or 4) with Hide Icons on the Desktop
  on is acknowledged to the helper only once the icons' surface has presented two frames since they were hidden, or after 400 ms. The toolbar's mode Capture Text (after Selected Portion) draws the same frame and
  runs `grassfield-capture text --geometry`; Shift-Super-2 and the keypad's 2 run `grassfield-capture text` (ADR-0066 A4).
  Options also offers **Freeze the Screen First** (« Figer l’écran d’abord », `capture.freeze`) for a picture of an area or a
  window: SC9a. It is unavailable while a Delay is set. For a video it offers **Show Clicks** (« Montrer les clics »,
  `capture.showClicks`), only with the compositor extension: `docs/specs/capture-suite.md` § 3.4.
- SC9a The frozen screen (ADR-0066 A5 and A6; as built in `docs/specs/capture-suite.md` § 3.1, "The frozen screen, as built").
  With the option on and no Delay, the toolbar draws no frame and tints no window: Capture runs `selection --freeze` or
  `window --freeze`, the helper grabs every display, and the choice is made on the pictures, with the loupe. Shift-Super-4
  and Print do the same (the plain `selection`, without another option): a second press, or Esc, cancels; without a shell to
  show the pictures they use the live crosshair of SC1. It never opens under the lock or while a security sheet may hold the
  keyboard, and both close it.
- SC10 The action hides the toolbar first, then (once its surface has given the keyboard back and gone,
  `focusReturn.releaseHoldMs` and a moment for the window's focus to return) runs `grassfield-capture` with the mode and the
  options (`shell/capture/CaptureModel.js` helperArgs): `screen [--output <the display clicked>] | window --geometry <the
  window> | selection --geometry <the frame>` with `--save`, `--timer`, `--pointer`; `record screen --output <the display
  clicked, else the toolbar's> | record selection --geometry <the frame>` with `--mic` too. Without a geometry the window mode
  is the helper's crosshair over the windows only (slurp -r). In a real session the helper runs in its own
  scope (uwsm-app, as the Dock starts apps), never in the shell's unit (its CPU and memory limits, its restarts).
- SC11 Destination (`capture.location`; owner 2026-11-07: screenshots no longer land on the Desktop by default): Screenshots, the
  default (a folder of that name in xdg-user-dir's Pictures, named in the session's language when it is made, « Captures
  d’écran » in French, on first use; a folder already there under any of its names, English or a translation, is used as it
  is, so that changing the session's language never starts a second folder; something else of that name, a
  link included, sends the pictures to the Pictures folder itself; copied; the notice names the folder); the Desktop (copied,
  the notice); Documents (xdg-user-dir's, never the home folder; copied; the notice says Documents); Clipboard (the focused
  display's picture or the choice, copied as PNG; no file and no notice, as macOS); Preview (opened in Preview at once, no
  notice; the file is kept in the Screenshots folder, since Preview cannot save a document). The older key `capture.saveTo`
  (before 1.0.0-rc7) is read only while `capture.location` is absent: its Documents, Clipboard and Preview stay chosen, and
  its Desktop moves to the Screenshots folder, because every file the shell created held that old default and it cannot be
  told from a choice (`shell/store/CaptureLocation.js`, `grassfield-capture` stored_location). A file the shell reads as its
  defaults (a key twice in one object, an integer beyond 2^53, an integer-like key: `JsonSafety.js`) reads as the defaults in
  the helper too (`settings_group`), so the keys and the toolbar never disagree on Destination.
- SC12 Timer: after the choice (the window clicked, the area dragged), the helper counts down; the shell shows the seconds
  left on a plate of Mist (`capture.countdownSize`, the panel class of the OSD, ADR-0068 lot 4, `grassfield-capture-countdown`, no keyboard, clicks pass
  through) centred on what will be captured, and drops it when the time is up; the picture or the recording waits half a
  second more, so the plate is in none (Hyprland draws the plate's layer without a fade, `windows.lua`). Ctrl-Super-Esc or
  the session locking cancels a countdown: nothing is captured. The key is written under the plate ("Super+Ctrl+Esc to cancel", in
  the device's style of shortcuts; audit of 2026-12-26, A11-46).

### Screen recording
- SC13 Record Entire Screen records the display clicked, else the toolbar's display; Record Selected Portion the toolbar's
  frame (a frame that is a whole display is recorded as that display, an area as `WxH+X+Y`), with gpu-screen-recorder and the
  backend arguments of Omarchy's `omarchy-capture-screenrecording` (pinned): `-w <display> -s <its size, 4K at most>` or
  `-w WxH+X+Y`, `-k auto -f 60 -fm cfr -fallback-cpu-encoding yes`, `-cursor yes|no` (Include the Pointer), and the
  microphone as `-a default_input -ac aac` when chosen (or `-a <node name>`, an input chosen by its name and connected). The desktop's sound is never recorded (macOS).
- SC14 The movie is written to a hidden file of the helper's in the destination (by default the Videos folder, xdg-user-dir's
  VIDEOS; the Desktop, Documents; the clipboard is not offered and means the Videos folder) and then takes the name "Screen
  Recording <date> at <time>.mp4" (the start time, « Enregistrement de l’écran … à … » in French), never replacing a file; a
  notice "Screen Recording", "Saved to Videos." (the folder by its name; "Saved to the Desktop.", "Saved to Documents.") with
  "Open" follows, whose click plays it in Preview; with Destination Viewer it opens in Preview at once. A
  recorder that writes nothing leaves no file, and a notice says so: "The recording could not start. The graphics driver may not
  allow it: see Graphics in Settings, About." when it ended by itself at once (nothing was recorded, nothing is lost; audit of
  2026-12-26, A4-39), else that the recording could not be saved. The floating thumbnail shows its first frame, "Recording", its
  length and its folder (docs/specs/capture-suite.md § 3.2).
- SC15 While it records, the menu bar shows a stop item at the left of the system items (`record-stop` and the elapsed time,
  m:ss, then h:mm:ss; never hidden when the bar is crowded, as a privacy indicator); a click stops the recording, and so does
  Ctrl-Super-Esc (`config/hypr/grassfield/system.lua`, `grassfield-capture stop`).
- SC15a Nothing is captured or recorded behind the lock (the security review of OC-1, MEDIUM), by three independent paths:
  - the shell stops the helper whenever the session is locked and the helper's state is not idle (`CaptureFile.stopNeeded`),
    on either change: the lock coming while a capture runs, and a capture becoming active while locked (a recording whose
    helper was slow to start after Record, a shell restarted under the lock that reads the state late), and asks again every
    2 s while that stays true; a recording writes its state ("starting") the moment its helper begins, before anything slow;
  - the helper reads the lock itself (`session_locked`): the shell's crash-recovery marker
    (`$XDG_RUNTIME_DIR/grassfield-lock-<instance>`, "locked" from the moment a lock is asked for until the unlock, also while the
    shell restarts; the reader the omarchy-shell stand-in uses) and Hyprland's displays blocked by "LOCK"; it refuses to start
    the recorder, and to take a picture, when either says locked (at its start and again just before the recorder or grim);
  - while recording, the helper reads the marker every 0.5 s and ends the recording itself (SIGINT to its recorder, the movie
    saved) when the session locks, with or without a shell.
- SC16 `stop` reads the helper's private state (`$XDG_RUNTIME_DIR/grassfield/capture-state.json`, 0600 in the 0700 folder,
  written by rename; the shell watches it: `shell/services/CaptureState.qml`) and sends SIGINT to the recorder that helper
  started, recognised by its pid, its start time and its parent (the helper, by its own pid and start time), held by a pidfd;
  never a process found by its name. A recorder still running 10 s later is killed. A state whose helper is gone (nobody
  holds the capture lock) is set back to idle. One recording or countdown runs at a time (the lock); a second is refused.
- SC17 Without gpu-screen-recorder (an Omarchy base package) the two Record buttons and their group are not shown, and the
  helper refuses `record` (exit 3) without running anything.

### Acceptance criteria
- A-SC1 (L0) `tests/shell/capture.sh`, with fakes that answer as the real tools do (slurp 1.5.0: the smallest box for a
  click, a click outside every box cancelled; notify-send's output ending before it does, under its own name in /proc):
  every display for the screen, the focused one first; a drag, a click on a window, on a window behind a larger one in
  front (opened without the focus), with the pointer unread or gone from slurp's box, with a hand that moved a pixel, on a
  pinned Picture-in-Picture window over the focused one, on a fullscreen window and the windows pinned or opened over it,
  on a display only, and outside every display, with fixtures that carry every field Hyprland gives, in its stacking
  order; the windows then the displays as slurp's boxes, in the veil's colour; the last capture's notice closed before the
  next, the crosshair not waiting for it, the picture waiting; SIGTERM while the notice waits; Esc and a
  second press (only this helper's slurp); slurp's colours equal to the tokens; the names in English and French and
  " (2)"; every name a capture can take in the next 30 s already there (a picture, a link out of the home folder, a
  dangling link): the next free ones taken, nothing overwritten or followed; no hidden file left; the Desktop's fallbacks, and one that cannot be written (no traceback); the clipboard; the
  notice's arguments; a click opening Preview 40 times out of 40, its button, no click, the bounded wait (notify-send
  closing its notice), gdbus without notify-send (a PATH of the fakes only, so the machine's own notify-send is never
  reached); Preview through `uwsm-app`; failures leave no file.
- A-SC2 (L0) `tests/shell/session_services.sh`: Shift-Super-3, Shift-Super-4 and Print call `grassfield-capture`, never
  `omarchy-capture`; Shift-Super-5 opens the shell's toolbar; Ctrl-Super-Esc runs `grassfield-capture stop`.
- A-SC3 (L2, owner) in the real session: Shift-Cmd-3 and Shift-Cmd-4 with a drag and a click on a window; the file on the
  Desktop and in the clipboard; the notice and Preview.
- A-SC4 (L0) `tests/shell/capture.sh` (`capture.d/options.py`, ADR-0045 OC-1): the toolbar's argv only (anything else is the
  usage, nothing run); the window mode (slurp -r over the windows only; a click outside every window, Esc); the pointer;
  Destination Screenshots, Documents (and xdg-user-dir answering the home folder), Clipboard (no file, no notice), Preview
  (opened at once, kept in the Screenshots folder); a recording's default place (the Videos folder), the clipboard meaning it;
  (`capture.d/check.py`) the keys following `capture.location`, the Screenshots folder made in Pictures, its French name, an
  English one kept, a file or a link in its place, the older `capture.saveTo`;
  the timer's state (countdown, until, where, private), the picture after it and the plate's half second, a stop during it;
  a recording of a display (Omarchy's arguments, the hidden file, the state naming the helper's child), of a display above
  4K, with the microphone and the pointer into Documents, of an area, of a display clicked; a second recording refused; stop
  (SIGINT, the movie named, no hidden file), SIGTERM to the helper while recording (saved), a recorder ignoring SIGINT
  (killed), failing (no file, the notice), missing (exit 3, nothing run); SIGTERM during the countdown; stop never
  signalling a process named like the recorder whose start time or parent differs, nor a left-over state; the names and
  notices in French. The toolbar's geometry (H1): `--geometry` in slurp's form only (whole numbers, a positive size; 14
  malformed forms refused, nothing run), wholly on one display (across two, past an edge, left of every display, below one:
  refused, only Hyprland's displays read), for a frame and a window clicked (no crosshair), for a recording's frame (an area,
  a whole display by name); `--output` of a display clicked (that display only; one that is not there: nothing). The lock: the
  shell's marker saying locked refuses a recording and a picture; Hyprland's LOCK does too; the marker written during a
  recording ends it (SIGINT, the movie saved) without any shell; during a recording's countdown nothing is recorded; a
  recording's state says "starting" before the helper reads Hyprland's displays.
- A-SC5 (L0) `tests/unit/tst_capturemodel.qml` and `tst_capturefile.qml`: the modes and their order, the mode the toolbar
  opens in, the arrows, the helper's argv for every mode and option (with a geometry and a display clicked), the Options
  menu's rows and checks per mode, a choice as the setting it changes; the frame's default, clamp, handles and their hit
  test, resize (turning over, the minimum, the display's edges), move, a new frame drawn, the readout in pixels, the
  geometry text, the remembered frames (per display, 16 at most, within the settings contract's pattern), the window under
  the pointer (activation order, full screen), the clip to the display, the capture.* colours as QML reads them; the state
  file's path (dev and session), its reading (every malformed field refused, "starting"), the seconds left, the elapsed time,
  where the countdown plate goes, and the stop under the lock in both orders (a state that appears after the lock is stopped).
- A-SC6 (L1, nested, NOT VERIFIED in the cloud session that built it) the toolbar on the focused display, its glass, states
  and the Options menu above it; Esc, Return, the arrows; refused while locked; the frame (veil, handles, resize, move, draw,
  readout, reopened on the last frame), the window highlight and its click, a click on each of two displays; the countdown
  plate with a fake helper (`GRASSFIELD_CAPTURE_HELPER`) writing a countdown state; the menu bar's stop item with a recording
  state, and its stop when the session locks after the state appeared.
- A-SC7 (L2, owner) in the real session: every mode and option once, a recording of a display and of an area with and
  without the microphone, its stop from the menu bar, from Ctrl-Super-Esc and by locking; the files, the notices, Preview.

### Known limitations
A picture over 8 MiB shows Preview's icon in the notice, not the picture (8-3). A click on a window captures the window's
own box, without Grassfield's title bar; a click on the title bar itself captures the window behind it or the display
(8-5). Without notify-send (libnotify is optional), the last capture's notice is not closed before the next. While the crosshair shows, slurp outlines the smallest box under the pointer,
which can be a window behind a larger one; the picture is the window drawn on top under the pointer, as Hyprland draws them. The notification settings list the helper under its translated
name ("Screenshot", « Capture d’écran »), so a change of language starts it over.

The capture toolbar and recording (ADR-0045 OC-1) differ from macOS 27 here:
- The frame of the Selected Portion modes is drawn on the toolbar's display only (to frame another display, open the toolbar
  there); the readout shows only while dragging; the handles, the veil, the readout and the highlight are estimates of macOS
  27's (`capture.*`), not measurements.
- Capture Selected Window captures the window clicked by itself, as one sees it alone (audit of 2026-12-26, A11-18 and A4-37):
  its content comes from `grim -T` with its foreign-toplevel identifier (Hyprland's `stableId`; the toolbar passes its address as
  `--window`), so whatever covers it is left out; the title bar the plugin draws above it is read from the screen, the window
  brought in front for that moment when something covers the bar (what was in front is in front again after it); its round
  corners are clear, and its shadow is not in the picture. A click on a window with the crosshair (Super+Shift+4) takes the very
  same picture: the crosshair's boxes hold the title bar too. A window gone meanwhile falls back to its box as it is on screen. "On top" is the most
  recently focused window in Hyprland's focus order, not its stacking order (the shell's window list has no stacking): a
  window raised without being focused, or a pinned one, may lose to another. A window's geometry is the window data the shell last read (read again
  when the toolbar opens and when the mode is chosen): a window that moved meanwhile is tinted where it was.
- In the Entire Screen modes nothing marks the display under the pointer before the click.
- Destination has no Mail or Messages.
- Destination Viewer keeps the file in the Screenshots folder (Preview cannot save a document); macOS keeps it unsaved in Preview.
- A stored `capture.saveTo` of Desktop from before 1.0.0-rc7 moves to the Screenshots folder even if it was chosen: it cannot
  be told from the default every file the shell created held. Choosing Desktop again keeps it (`capture.location`).
- Recordings are MP4 (gpu-screen-recorder's container, as Omarchy's), not MOV; no mouse clicks
  shown. gpu-screen-recorder's `-cursor` option and its exit on SIGINT are taken from its documented behaviour and Omarchy's
  use, not run in the cloud session that built this (no recorder there): NOT VERIFIED until the owner's session.
- Include the Pointer off: on a GPU where Hyprland draws the pointer in software, grim's picture holds the pointer all the
  same (Omarchy's screenshot forces hardware cursors around grim; Grassfield's helper changes no compositor setting).
- Esc does not cancel the countdown (the plate takes no keyboard, so that the window being captured stays the key window);
  Ctrl-Super-Esc does. The countdown is not shown while another recording runs (one state at a time); the timer still runs.
- Under the lock, a picture or a recording is refused by the helper only from the moment the shell's marker says "locked" or
  Hyprland reports the lock; between the lock key and the marker's write (the shell writes it synchronously when the lock is
  asked for) a capture that was already past its last check can still be taken. While recording, the session locking is seen
  within 0.5 s (the marker's poll) or at once by the shell, whichever comes first: up to that the recording runs on.
- The glyphs, the bar's height and padding and the countdown plate are estimates (`capture.*`
  tokens), not measurements of macOS 27; NOT VERIFIED on screen (no nested capture was taken by the cloud session that built
  them).

## Request lifetime additions (2026-11 audit, SP-16, SP-18)

- A request whose frontend leaves the bus (xdg-desktop-portal stopped or crashed) ends: `RequestHost` watches the unique name
  of every caller (`QDBusServiceWatcher`); its open panels go, a forwarded one is closed at x-d-p-gtk.
- Print with a ticket: a request closed (or its frontend gone) while Save as PDF writes, Open in Preview copies or the CUPS
  job is sent stops that work: the writer removes its temporary file, Preview does not open, the CUPS job stops at its next
  step and a job already created is cancelled in the queue (`PrintSystem::submit` returns its stop). The CUPS cancel flag is
  an atomic int (`printsystem.cpp`).
- The application's desktop entry (its name and icon) is read on a worker thread at the request's start (ksycoca is per
  thread; a stale one is rebuilt there, never on the GUI thread inside the 3-s first-frame deadline); Access, AppChooser and
  FileChooser make their window once it is known (`RequestHost::whenAppKnown`); `appName` answers only from what was read.
