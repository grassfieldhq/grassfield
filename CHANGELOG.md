# Changelog

All notable changes of Grassfield Desktop. The version of every package, library and log line comes from the `VERSION`
file at the repository root (`scripts/dev/check-version.sh`, part of `just check`, keeps the consumers equal to it).
Format: one section per version, newest first.

## Unreleased

- New, Files: the card of an item that belongs to someone else, a file that `sudo` left in your folder for example, has Take Ownership…: after an administrator's password it is
  yours, with everything in it if you say so.
- Changed, Files: Apply to enclosed items no longer wakes the setuid or setgid bit of a file that its owner or its group could not run.
- New, Files: View > Compare Folders (Shift+F3) says what differs between two folders and all they hold, on this computer or on a server: what only one of them
  has, what is newer, what is different. Return shows an item in both, Space looks at both.
- New, Files: the same window synchronizes the two folders: bring both up to date, or make one like the other. Each item shows what will happen to it, and you can change it. What
  is replaced or removed goes to the Trash, and one Undo brings both folders back.
- New, Files: View > Find Duplicates… lists the files that hold the same in a folder, whatever their names. Tick the ones that go to the Trash; one of each always stays.
- New, Files: in a Git project, what is new, modified, ready to commit or in conflict has a sign, in every view, and the status bar says the branch and how many
  changes there are. Files only reads the project. Files Settings > Git projects puts it out.
- New, Files: a phone, a tablet or a player plugged in is among the locations of the sidebar, with its name. When it is locked, Files says what to do and Try Again
  asks it once more.
- Fixed, Files: closing the question of a server (its password) showed an empty folder, and the question came back every ten seconds. Files says that the connection was
  cancelled, and asks again only when you do.
- Fixed: Show Details was missing under a failure that came after the view was open.
- Fixed, Files: the title and the path bar call the network and its shares by their names, no longer "remote:" and "smb:".
- New, Files: pause a copy or a move and let it go on, in its window or from the menu bar. Several copies can go one at a time: Move Up and Start Now set
  their order. The window says the speed, and View > Show Transfers brings it back when it was closed.
- New, Files: Compress As… makes a zip, a 7z or a compressed tar, under the name you want, and a zip with a password.
- New, Files: expanding an archive under a password asks for it. Files could only say no.
- Fixed, Files: closing the last window while an archive was being made or expanded lost it without a word. Files ends it first.
- New, Glance: Space shows items that are not on this computer: a server's, a phone's, those inside an archive. A copy is made for the time of the look, 64 MB at
  most, and the card says how far it is.
- New, Glance: Space on an archive shows what it holds: its items in their folders, their sizes, and what it weighs once expanded.
- Fixed, Glance: a long text scrolls with the arrow and Page keys at once. It never had the keyboard.
- New, Files: an archive can be opened as a folder, without being expanded (Open as Folder in its menu). Items are opened, copied or dragged out of it.
  Files Settings > Archives says what opening an archive does.
- New, Files: your own actions. A script or a program in the Actions folder (File > Quick Actions > Open Actions Folder) is listed under Quick Actions
  for the items it takes. Files asks before it runs one for the first time, and when it has changed.
- New, Files: renaming several items shows every new name before anything is renamed, and marks those that can't be used. It can also replace text with a
  regular expression, in the name or the extension, change the case, and name pictures by the date they were taken. Two items can exchange their names.
- New, Files: when a copy or a move leaves items where they were, its window stays and says how many, which ones and why. Skipping all the items whose name is
  taken no longer skips, without a word, those that fail.
- New, Files: two folders face to face in one window (View > Two Folders, F3). They are two tabs shown together: each keeps its view and its selection, and
  F6 or a click goes from one to the other. A tab's menu puts any tab beside the current one, and the window comes back so at the next start.
- New, Files: Copy to and Move to the other folder (Shift+F5, Shift+F6) when two folders are shown, and Open Beside for a folder.
- New, Files: New File, in the menu of a folder's background and in File, makes an empty text file or a copy of one of your templates: the files of your
  Templates folder, which the same menu opens. Undo moves the new file to the Trash.
- New, Files: Open in New Window, beside Open in New Tab, for a folder and for a folder of the sidebar.
- New, Files: drag the edge of the sidebar, of the preview pane or of a column to set its width; a double-click gives the usual width back, or fits a column
  to its names. With the keyboard: Tab to the edge, then Left and Right.
- New, Files: Quick Actions > Convert or Resize… makes JPEG, PNG or WebP copies of the selected pictures, as large or smaller, beside the originals.
  Create PDF puts the selected pictures in one PDF, a page for each. Undo takes them back.
- New, Files: Quick Actions > Annotate a Copy makes a copy of a picture and opens it in the editor of Capture, to crop it, draw or write on it.
- New, Files: Undo and Redo work for a picture's rotation, one step for all the pictures turned at once.
- Fixed, Files: a context menu could open with one of its rows selected, Move to Trash for instance, and Return did it. It was the row that lay under the
  pointer where the menu before had been.
- Fixed, Files: in the sidebar, the ring that shows where the keyboard is was cut on its sides, and at the top for the first place. It is whole.
- Fixed, Files: the Menu key after Select All opens the menu of the selected items. In a folder just opened it opened the folder's menu, and
  the selection was lost.
- New, Files: Quick Actions in the item menu and in the File menu turn the selected pictures, with the preview pane hidden too.
- New, Files: change a file's name in its card. A name that can't be used is refused there, with the reason.
- New, Files: a card that shows whatever you select, beside the list (View > Show Selection Card, Ctrl+Alt+I). It turns with the arrows,
  shows what several items have in common, and closes with its window.
- Fixed, Files: a card goes on when its item is renamed or moved, by Files, an Undo or another application. It kept the old name, and its
  tags and permissions no longer worked.
- Fixed, Files: Esc on a question asked in a card answered it and closed the card too. It only answers now.
- Fixed, Files: on a disk that can't keep a folder's colour itself, folders renamed together keep their own, also after an Undo.
- New, Files: the card and the preview pane say what the file itself carries: the camera of a photo, its settings and the day it was taken; how
  long a film or a song lasts, its title, artist and album; how many pages a PDF has. Films, songs and PDFs are read apart from Files, by a
  program that sees nothing else.
- New, Files: write a comment about a file or folder in its card. The list can show and sort by comments, and the preview pane shows them. Other
  file managers read the same comments.
- New, Files: Undo and Redo work for tags and comments, in one step for everything that was tagged at once.
- New, Files: in its settings, what has been in the Trash for more than 30 days can be deleted by itself, once a day while Files is open. Off
  until you choose it; if there is anything that old, Files says how many items and asks first.
- New, Files: its own settings (Ctrl+, or File > Settings…). Choose what opens when Files starts and where new windows and tabs open, whether
  the search field looks in your home folder or in the folder you see, and which places the sidebar lists.
- Fixed, Files: the keyboard reaches the colour tags of a card, and the card scrolls to the control it reaches.
- Fixed: Tab goes round the buttons of a question asked over a window (Delete immediately?, a password, a printer's options, in every app).
  It went to the controls of the window behind, so a question's other answer could not be reached with the keyboard.
- New, Files: a rename that changes a file's extension asks first, and keeps the extension unless you say otherwise. Its settings turn the
  question off.
- New, Files: your windows and tabs come back when you open Files again, after a logout as after closing it. "Show in folder" shows that
  folder only; your windows wait for the next time you open Files itself.
- Changed, Files: all its windows are one program, wherever they were opened from. A tab can go to any of them, Undo and Reopen Closed Tab
  know them all, and Files takes less memory. "Show in folder" uses the tab that already shows the folder instead of one more window.
- Fixed, Files: after an Undo that kept a copy changed since it was made, Files went on running without a window. It stops with its last
  window again.
- New, Glance: the pages of office documents (Word, Excel, PowerPoint, OpenDocument, RTF): the first 50, in a second or two, when
  LibreOffice is installed. The document is read apart from everything: no network, no other file, bounded in time and memory, no macro.
- New, Glance: Files and Glance follow each other. The arrows go through what the window shows, in its order, and the selection goes with
  them; select another item in Files and Glance shows it. Space again closes it.
- New, Glance: full screen (F or F11; the header leaves when nothing moves) and a contact sheet of every item (G). Esc goes back one
  step, Space always closes.
- New, Files: the icons have the size you want, from 32 to 256 pixels: Ctrl and the wheel, Ctrl++ and Ctrl+-, or the slider of the new
  View Options (Ctrl+J). Each folder keeps its size, with its view, its order, its groups and its columns; "Use as Default" gives them
  to every folder that has none of its own, "Follow the Default" takes them back.
- Changed, Files: a large folder opens several times faster, in every view (50,000 files in the list: under one second in our test
  bench, close to five before). Sorting it again takes two to five times less, and Files less memory.
- New, Files: in the list, a folder shows what it holds without leaving the one you are in: click the chevron before it, or press Right;
  Left closes it.
- Fixed, Files: an item renamed keeps its highlight. It was still selected, but nothing showed it.
- New, Files: in the list and the columns, pictures and films show their thumbnail. In the list, a folder says how many items it holds.
- New, Files: the list view's columns are yours. Choose them with a right-click on the header (Date Created, Date Last Opened, Tags and
  Application join the first three), drag a header to move its column, drag the edge between two to set their widths. Each folder keeps
  its own.
- New, Glance: it answers for every item. A folder shows how many items it holds, its size and the first of them; a document it can't
  show has its icon, its size and a button named after the application that opens it. The arrows go through everything in the folder.
- New, Files: an encrypted volume that is locked has its place in the sidebar, with a lock; a click asks for its password in the
  session's own prompt, then opens it. Before, a password mistyped when the disk was plugged left nothing to try again with.
- New, Files: every mounted volume but the system's can be unmounted (its menu in the sidebar, File > Unmount, Ctrl+E); an
  encrypted one is locked again. A volume in use is named, with what to do, in place of udisks2's English message.
- Fixed, Files: "Show in folder" from a browser, a mail or chat application opens Files with the file selected, in the Grassfield
  session (it opened Folio). The file is shown, never opened; one that is no longer there is said. Folio stays installed and keeps
  the Omarchy session. Search (Ctrl+Return) and the capture card's Show in Files select the file too.
- New, Files: a search in a folder looks inside its text files (+, then Contents), with no search index installed. PDF and office
  documents still need the index (`localsearch`), and Files says so.
- Fixed, Files and Search: a file is found whatever the search index knows of it. The index and the file name database answer
  first, then the disk completes them: a document downloaded a minute ago, or one in a folder the index skips, is there. The
  scope of a search in Files is named "Home", which is what it searches. When a search could not see everything, the view says
  so, even with the status bar hidden.
- Fixed, Files: typing a name that contains a space ("Photo 7") reaches the file; the space no longer opens Glance in the
  middle of it. Space alone still opens Glance.
- New, Files: a selection of several items says what it weighs, in the status bar and in the preview pane ("4.2 MB", or
  "4.2 MB without the folders": the content of a folder is not measured).
- New, Files: a drag of several items shows how many it carries, in every view, and a listing scrolls while files are held at
  its edge, so a drag reaches a folder that is not on screen.
- New, Files: Show Card on several items opens one card for all of them (total size, first and last dates, the tags and
  permissions they share, changed for all at once) in place of a window for each of the first ten. Fixed in the same card:
  the last tag colours are no longer cut by the window's edge.
- Changed, package: `udiskie` (removable media), `kimageformats` (HEIF, AVIF and JPEG XL pictures) and `ffmpegthumbnailer`
  (video thumbnails) are now dependencies (owner decision Q-71). `papers` is optional: it makes the thumbnails of PDFs.

- Fixed: Ctrl-Super-X starts and stops dictation again. The key's command began with a shell test in brackets, which
  Hyprland reads as window rules, so the key did nothing even with Dictation on in Settings › Keyboard.

- Fixed, changed: Chromium and Google Chrome now open with Grassfield's window controls in every profile (owner decision OD-4).
  When Chromium is closed, the Grassfield session's launcher opens the profile Chromium will use (the last one you used, not
  only the first) and sets the system (GTK) appearance and Chromium's own frame in it and in all your other profiles.
  **A custom Chromium theme or colour you chose is replaced by Grassfield's appearance.** Before each change the profile's
  `Preferences` file is copied beside it as `Preferences.grassfield-backup`: with Chromium closed, copy it back over
  `Preferences` to get your theme again (Grassfield sets its appearance again at the next launch from the session).

- New: Settings › Users (owner decision Q-59, ADR-0077). See the people who can log in to this computer, add an account
  (standard or administrator), remove one (keeping or erasing its home folder), change an account's full name, picture and
  password, and give or remove the administrator right. Changes to other accounts and to the administrator right ask for an
  administrator's password; the only administrator always keeps the right, and the account you are using or one that is
  logged in is never removed. A picture is copied as a new, small PNG, without its location or camera details. Your own name
  and picture change without a password; your own password changes with your current one, no administrator needed, and the
  Vault opens with the new one. The lock screen now shows the picture set in Users first.
  Grassfield now depends on AccountsService, installed with this update.

## 1.0.0-rc14 (release candidate, 2026-12-13)

Fixes from the owner's rc13 session (PR #66, owner decisions Q-43 to Q-45): Sanaga and Chromium no longer get a second
title bar (in the Grassfield session, the launcher unticks Chromium's "Use system title bar and borders" in the open
profile while Chromium is closed, so the capsule sits in its tab strip, Q-43); no window carries a 2 px line along its top
any more, the horizon line is the Dock's (Q-44); the menu bar shows the same band on every display as soon as one needs
it (Q-45); the desktop's name in the menu bar can be hidden (Settings › Menu Bar › Desktop Name); Files shows picture
thumbnails again (kio-extras is now a dependency); Activity's resources have a bar of their own and its column headers are
never cut; a file dragged onto a running app's Dock tile brings its windows forward to drop it into one.

The December finish campaign (PR #92, PRs #67 to #91, the UI audit of 12 December and owner decisions Q-46 to Q-58):
- Hover shows at once and fades out (Q-46); a Mist surface's blur switches on and off mid-fade, never at an edge (Q-47);
  every tooltip waits 500 ms (Q-56). Everything lands on one device pixel grid (ADR-0073), with redrawn shadows and seams
  and an inactive-window shadow from the plugin (ADR-0076).
- Third-party windows take Grassfield's window and group backgrounds (Q-48); symbols come in 16, 20 and 24 only (Q-49);
  the Store uses the common 13 px body (Q-50); line heights and type roles follow one scale.
- New: the In Progress capsule in the menu bar, which comes forward only at the moments that matter (an end, a failure, a
  timer, an incoming call; nothing during Calm but a call Calm lets through) (Q-51, ADR-0074); the Mist and the shadows
  follow the wallpaper's time of day (Q-52, ADR-0075); the horizon line becomes the form of every progress and wait
  (Q-53); windows, menus and folders grow from where they come from, Sprout (Q-54), with a fade under Reduce Motion; small
  Highlands scenes in empty states (Q-55); a third Dock form, Open air, with the icons alone on the wallpaper (Q-58).
- One component per role across the apps; the Wi-Fi glyph redrawn at 16.

Lock screen (PR #74 and #90, R12 review for rc14): its ground, its fades on the motion scale with their Reduce Motion
form, its line heights and its date on the type scale; the lock's message no longer takes the user's palette.

Fixes before release (PR #94, the check of PR #92 and the R12 review owed for #74 and #90):
- The In Progress capsule now follows its item in the menu bar while it is shown: when the item's word changes as the
  activity ends, or the items beside it come and go, the capsule stays under it; it also appears under it, where the first one of a session showed at the bar's
  left edge.
- The lock shows the session's ground, never black, on a screen it has not yet identified; the polkit and password sheets no
  longer show a tooltip over the sheet for the requesting program's own text.
- What's New and the Apps panel lost two references in the merge of the campaign (What's New's appearance, the Apps
  scroll bar): both work again.

## 1.0.0-rc13 (release candidate, 2026-12-11)

The remediation of the UI audit of 2026-12-09 (`docs/testing/ui-audit-2026-12-09.md`, PR #64), with the owner's decisions
Q-20 to Q-42 (`docs/cahier-des-charges.md` § 13); `docs/design-system.md` § 14 and § 16.3 record each lot.

Grassfield's signatures hold on screen: the Dock's horizon line, the capsule's own symbols and one close glyph, Fraunces
headings, the menu bar's forms (transparent by default, Q-19). Every token source now names a Grassfield role, none a macOS
measurement. The app switcher, the volume and brightness display, the capture bar, Search, the Store, What's New, Weather
and Calendar take their recomposed forms; Settings rows share one anatomy; Activity gathers its side windows as views of
its main window: Processes, Performance, App History (Q-41); Memos get six papers drawn from the palette (Q-33, existing
memos migrate). Motion has one scale: every panel enters with a slight overshoot (Q-23) and leaves by its own exit, menus
fade out in the shell, and each has its Reduce Motion form. Keyboard and text: one focus ring with its gap, the menu bar
and toolbars reachable from the keyboard, long labels elided instead of overflowing, Text Size checked at 1366 x 768 in
French. Removed: Dock magnification and dead tokens and components. Do Not Disturb and Focus are one mode, Calm, with its
schedules and exceptions (Q-42); Calm also mutes apps' alert sounds (Q-28). New: a discreet notification sound with its
switch in Settings › Sound (Q-38), a visual alert in Accessibility, off by default (Q-27), File › Print… and Super+P in
the Viewer and Memos (Q-32), F4 for the Apps panel (Q-36), and a personal Hyprland file,
`~/.config/grassfield/hypr/user.lua`, announced at first start (Q-39). GTK 3 and 4 apps, libadwaita apps (a sheet generated
from the tokens, Q-26), Qt and KDE apps follow Grassfield's colours, and the cursors are redrawn.

Security surfaces and login (R12 review for rc13): polkit requests, the secret sheets and safe mode share one alert form,
and an app's name is quoted in its request. Software Update runs its steps in the Settings pane, with written reasons and
a Cancel before any change, and never opens a terminal by itself (Q-40, docs/specs/updates.md U44 to U46); the bounded
waits of rc12 stay. The login screen offers an account picker, from the keyboard, when the machine has several accounts
(Q-31). SDDM is no longer supported (Q-30): on Omarchy before 4.6, the install script offers Omarchy's own update first,
which moves the login screen to greetd, and changes nothing of Grassfield if the login manager is still not greetd; a
machine that stays on SDDM starts Omarchy at login, and `grassfield-login-check` says how to move to greetd.

Fixes found before release in a nested check of PR #64 (PR #65). Control Center: the brightness and volume sliders are back on every opening. From the second opening on they were
missing. The panels (Control Center, Notification Center and the menu bar's popovers) also leave by their own exit
without the shell logging binding loops any more; the motion is the same (220 ms, menus 120 ms, a fade under Reduce
Motion).

The shell no longer crashes when the window suggestions of a Split View (or the share picker) close, for instance when the
screen locks while they are open: a popup that fades out keeps its surface a moment longer, so its live window thumbnails
are freed before the surface goes.

## 1.0.0-rc12 (release candidate, 2026-12-10)

Window controls on Omarchy 4.6 (ADR-0015 amendment 2026-12-09): Omarchy 4.6 puts every Chromium and Google Chrome profile
on "Use system title bar and borders", and Grassfield then gave those windows no controls at all. Grassfield now reads which
frame the browser itself asks for: on the system title bar it gets Grassfield's capsule (close, minimize, zoom at the top
left), on its own frame it keeps its own controls in the tab strip. After switching the option, close and reopen the
browser window: Chromium does not tell Grassfield about the switch for a window that is already open. Chromium's Picture in
picture window no longer shows Grassfield's controls on top of its own. Omarchy 4.6 also hides the close, minimize and zoom
buttons of GTK apps (Files from GNOME, Document Viewer) and of Chromium's own frame; in the Grassfield session they are always shown on the left now, and the Omarchy session keeps its
own setting.

Software Update (docs/specs/updates.md U41; R12: update helper, flagged for the security review): Update Now can no longer
spin without end. The password request is bounded at five minutes: no answer says "No one answered the password
request.", and a session with no authentication agent says "The password request could not be shown.", each with Update
in Terminal…; a dismissed request now says "The update was cancelled.". The update helper downloads each update in a
pacman run of its own (download only, the same plan) before installing it from the cache: a download that makes no
progress for ten minutes (no line, no byte written) is interrupted with nothing installed ("The download stopped making
progress."), while a slow download that keeps going is never cut, and the installation itself is never interrupted: one
silent for thirty minutes is said ("The update is taking much longer than expected.", with no restart offered). pacman-key, paccache, snapper, Omarchy's pending-migration reader and pacman's local query have time
limits, and pacman's "unable to lock database" says "Another update is running.". Settings says when a run never started,
ended without its outcome, or stays stuck in a phase past its bound, and no longer waits on an "update running" answer
whose lock no live process holds.

## 1.0.0-rc11 (release candidate, 2026-12-09)

Login on Omarchy 4.6 and later (ADR-0071, owner decision "Écran Grassfield"; R12 security review): Omarchy 4.6 replaced
SDDM with greetd, and every login started Omarchy. Grassfield now has its own login screen on greetd, in Grassfield's form,
which starts `grassfield-login` (Grassfield, or Omarchy by your choice); Omarchy's autologin starts it too. Omarchy's greetd
configuration is never edited: Grassfield derives its own from it at each start of greetd, keeping Omarchy's user, autologin
and PAM service, and falls back to Omarchy's login screen whenever its own cannot be used (a configuration Omarchy did not
write, a missing file, a login screen that does not come up three times in five minutes). Removing grassfield-desktop
restores Omarchy's login exactly. `grassfield-login set omarchy` starts Omarchy 4.6's own session. The install script
detects greetd or SDDM and says what it does for each, in English and French; `grassfield-login-check` checks the greetd
path. SDDM (Omarchy 4.5) is unchanged.

The login screen wears the lock screen's face, now one set of parts in Grassfield.Ui (the Mist of the lock class, the
clock, the account picture, the password field, the message line): the lock screen looks exactly as before. It has a
readable keyboard layout name, and Restart and Shut Down, which ask for a second press. A configuration that does not load
on the installed Hyprland is never started (Omarchy's login screen comes up instead). Lock screen: with Reduce Motion, a
wrong password now dims the field for a moment instead of showing no cue at all.

## 1.0.0-rc10 (release candidate, 2026-12-03)

The direction change (ADR-0068, lots 0 to 7 of the cahier des charges, PR #56): Grassfield keeps the habits people know
(a global menu bar, a floating Dock at the bottom, window controls at the top left, Super as the command key, keyboard
search, floating-first windows) and gives every form its own shape (`docs/cahier-des-charges.md`,
`docs/design-system.md`).

Material: Highland Mist replaces the glass on every surface, the lock screen included: a vegetal tint at a density per
class, a grain fixed to the screen, a dew rim and a matt edge, at three levels (Opaque, Mist, Light Mist). Shadows come
from the Grassfield scale, by elevation.

Windows: the controls are one monochrome capsule (close, minimize, zoom), on the left by default or on the right; resting
on zoom or pressing it opens the layout menu (halves, quarters, full screen, floating, send to a desktop). The active
window carries a 2 px horizon line. Minimizing folds the window into a band that travels to the Dock; restoring plays it
back. A window opens with the sprout.

Dock: two forms, the Horizon line (the default) and the Mist shelf; line indicators whose length says how many windows an
app has; a Mist veil behind the hovered icon; attention that pulses instead of hopping; folders in a Mist panel. No
magnification, bounce, puff, fan or dot.

Desktops: desktops can be named and renamed in place; the name shows in the menu bar, the menus and the Dock, which can
show the current desktop's windows only. The Overview opens with a staggered motion. Stages is now Plateaus: window groups
on tiers in depth, each with its name.

Type, colour and words: Inter for text, Fraunces for headings (packaged with the UI module); palette v2 with vegetal
grounds; symbols on a 24-unit grid; no font alias carries another platform's name; the Grassfield lexicon (Le Fil /
The Feed, Silence / Quiet, Calme / Calm, Bureaux nommés / Named desktops, Plateaux / Plateaus, Regard / Glance...).

Surfaces: Quick Settings is one Mist panel of tiles; Le Fil has its own head and collapsed groups; the Apps panel holds
its search field under a Fraunces heading; Search has Inter group headers; What's New presents the signed notes of an
update once it is installed.

Security (R12): the lock screen, the polkit agent and the secret sheets moved to the Mist and the lexicon without a
change to their flows; an independent review found no code defect there. Its fixes: What's New waits while a polkit or
secret sheet may hold the keyboard, the notes it keeps are filtered again as the checker filters them, and the vault's
sheet names the program that asks ("Requested by gnome-keyring"). No pinned file changed.

Gates: D1a passes (`docs/testing/runs/20261203T005853Z-d1a.md`); D1b (people, blind) and D1c (legal review) are run
before this candidate is published (`docs/testing/d1-protocol.md`, `docs/legal/d1c-review-packet.md`). CI's check and
test jobs pass on the merged tree.

## 1.0.0-rc9 (release candidate, 2026-11-21)

The system audit of 1.0.0-rc8, fluidity, Hyprland 0.57 and the owner's diagnostic report (PR #52, ADR-0058 to ADR-0065).

Fluidity: keys and gestures reach the shell inside the plugin, with no process per key, and Overview and Apps follow the
fingers (ADR-0058). Animations keep their velocity when retargeted, Overview and Stages thumbnails repaint only what
changed, the Dock magnifies by transforms, shadows and glyphs need no extra layer, and settings changes re-evaluate only
their readers.

Hyprland 0.57: the plugin builds and passes its tests against Hyprland 0.56.2 and 0.57.2, so an updated system keeps
the full window controls instead of the reduced mode.

Security: no unlock between the lock for sleep and the sleep, logind's Lock signal is followed for this session, idle
and display-off locks survive a restart of the shell, and the security deadlines run on monotonic time (ADR-0065). A
login session that dies at once falls back to the other session, once per streak (ADR-0062).
System updates and the Store refuse packages signed with an expired or revoked key, the update checks its databases
again before upgrading, and a Store install survives a logout.

Data and apps: Memos never quits with unsaved text and says when it cannot save, a desktop rename never replaces a file,
Files no longer blocks on slow drives and its window keys wait for text fields and sheets (ADR-0063), the clipboard
keeps its selection when the shell restarts (ADR-0064), Dock pins survive a reorder, and Displays in Settings never
overlap or drift apart.

From the owner's diagnostic report: the menu bridge's unit no longer hides `/proc` (the global menu is back for every
app), a false "locked" reading no longer follows each shell restart, and display probes are not repeated at every
change. `grassfield-report` shows memory per unit and process, who stopped a unit, Quickshell's own logs and this user's
recent crashes, over the whole session.

CI and gates: `.github/workflows/ci.yml` runs `just check` and `just test` in an Arch container, and gate P3 is measured
from presentation timestamps against the output's refresh rate.

Integrator follow-ups at the merge: the lock client's stale-never mutant runs again, a titlebar touch that never ended
is dropped when its id comes down again, a kept plugin verdict is trusted only when it names the vetted build, and the
report's crash list keeps only this user's newest crashes.

## 1.0.0-rc8 (release candidate, 2026-11-13)

Bundled apps, safe mode, the Qt panels and the rc7 follow-ups.

Bundled apps (PR #38, ADR-0055): Sanaga is the default web browser of the Grassfield session and Grassfield Notes the
built-in Notes app (Dock, Apps, default `.md` handler), as separate signed packages updated by Software Update. Chromium
stays installed and selectable, a choice of the user always wins, and the Omarchy session keeps its own defaults.
Chromium and Google Chrome are changed only in the Grassfield session, and fresh profiles open with the traffic lights
(PR #23).

Safe mode (ADR-0041): the lock, idle and the sleep inhibitor run only in the security process, a crash ends it with no
core file, and a lock is confirmed on its ground (S2, PR #32). The polkit agent and the secret sheets run only there too
(S3, PR #36). After repeated shell failures a centred alert offers Try Again or Log Out, follows the light or dark
appearance, is never shown over the lock, and Try Again keeps the flag until the shell is confirmed active (S4, PRs #45
and #47). The rc7 security lows are closed: reviewed migrations only, the prompter and the share picker accept only the
main process of their unit, one password-manager list, no serials (PR #26).

Open and Save (PR #25, ADR-0054): Qt apps use Grassfield's panels through a grassfield platform-theme plugin, and
LibreOffice runs its Qt 6 plugin.

Files (PR #29, ADR-0011): launchers never run, and a program or script downloaded from the Internet, or one with a
disguised name, asks before it opens.

Windows (grassfield-compositor): every window has its controls, and a frameless window draws its own bar only with a
frame of its own (PR #33). A tab dragged out of Chrome follows the pointer: the plugin serves xdg_toplevel_drag_v1 (PR
#28, ADR-0036 amendment). A password manager's window stays black in every capture with the plugin loaded (PR #34).

Shell: the UI is loaded by file: URLs so Qt's disk cache works, two invisible surfaces are deferred and the restart delay
is 100 ms (PR #37, ADR-0056). Search, Apps, Overview, the OSD and the switcher are built right after the shell starts,
and early requests are replayed (PR #42). A running app can be dragged out of the Dock, and apps are identified by their
resolved entry id (PR #24). The menu bar's keyboard walk keeps the keyboard through a menu swap (PR #22). Every D-Bus call
of the menu bridge gets a reply, which ends the portal's 25 s start at login (PR #20). Icon modes reach their A2 floor in
every cell with no exemption (PR #30), and accent text on glass reaches 4.5:1 (PR #31).

Updates (PR #21, ADR-0041 option A): the hold pair. Qt and Quickshell are held at the versions this Grassfield was built
for, so a system update waits for a tested toolkit. Settings > Software Update has Allow… and Hold Again.

Store (PR #50, ADR-0046): grassfield-store-run follows the helper's deny list again: the session's runtime and
Grassfield's optional dependencies are protected, Omarchy's optional preinstalls can be removed unless HoldPkg names them,
and when the optional dependencies cannot be read nothing is run.

Installer: Omarchy development builds at or above the tested floor 4.0.0.r7608 are recognized, an older one is refused with
a fix in English and French (PRs #17, #46, contributed by 3j27). The installer offers the pending updates and the
uninstall leaves a stock system (PR #43).

Also: docker test containers go through one guarded wrapper (PRs #27, #48), ADR and ledger updates (PRs #18, #19, #39), and
test fixes (PRs #35, #40, #44, #49, #51).

## 1.0.0-rc7 (release candidate, 2026-11-07)

The owner's rc6 report, on two machines.

Displays (PR #10): a display that comes back from sleep without a mode is reloaded until it has one (Omarchy's
recovery, inside the shell). A resume lights the lock screen's displays, as macOS does (security module, display only).
"Use as" is on every display, and the menu bar can be dragged in Arrange (ADR-0044 A-2). Panels below 150 ppi offer their
native resolution.

Shell (PR #13): the menu bar band takes the wallpaper under it as its backdrop on every display. The Wallpaper pane
names the displays a choice changes. Screenshots go to Pictures/Screenshots (one folder in any language) and recordings
to Videos, and the keys follow the toolbar's Save to. The numeric keypad has the capture keys, and there is an optional
Screen Capture menu bar item.

Files (PR #14): Favorites take the user's folders. Cut and Paste move items, with the Finder's Move Item Here. The
clipboard is emptied only while it holds that cut. The Columns view's selection no longer goes back, and item menus
shorten long names. Default apps of the Grassfield session live in grassfield-mimeapps.list: they are seeded only where
no list names an explicit choice, and set with Change All…. The desktop's Paste Item moves a cut without ever replacing a
file (PR #12).

Windows (PR #15, grassfield-compositor): a window moved to another display fits its work area. The title bar drag
follows the pointer, and the menu bar fills at once. Windows are held below a remapped menu bar. One title bar per window
comes from the decoration the client negotiated (P9, ADR-0015 amendment). A machine-wide Chromium and Google Chrome
policy keeps their GTK window buttons under Omarchy's colour policy.

Screen sharing and dialogs (PR #16): the share picker receives xdph's --allow-token. Opening "Remember this choice" from
it (so a browser asks once) is built but held off until the owner agrees to amend Q14. Settings > Privacy > Screen
Sharing lists and removes grants under the empty app id (Other Apps). The callers that bypass the Open and Save panels
(Qt under the gtk3 theme, LibreOffice, Chromium started before the portal) are documented.

Also: the Settings singleton mirrors keyboard.dictation, and settings_vectors reads displays.main (PR #11).

## 1.0.0-rc6 (release candidate, 2026-11-06)

The UI audit of 2026-11-05 (docs/audits): the notification banners move as one stack (no jump after an exit, the blur
under them follows), alerts and countdowns translated in their handlers, French alerts and toolbars that fit, lighter
placeholders, rounded artwork, selection states and the 1.25 scale. The ideas retained from Project Luma (ADR-0047 to
ADR-0053): audio routing to headphones and an original MIT sound set with Sound Effects; lower CPU and IO weights for the
apps you cannot see on battery (`grassfield-energy`); Flatpak permissions in the Store, with an update that asks for more
held from Update All; staged rollout cohorts (inactive until the signed database lists its marker); Memos; ongoing
activities in the menu bar; the diagnostic report, search file ranking and a notice for a never-seen display combination.
The Store reads repository.conf through its fixture in dev sessions.

## 1.0.0-rc5 (release candidate, 2026-11-05)

Omarchy 4.5.0 support, beside 4.0.6: the lock's fingerprint pacing (Omarchy 4.5's backoff, no attempt with the displays
off, a 20 s reach timeout), Software Update's keyring refresh and kernel restart rule, the portal routing kept against 4.5's
hyprland-portals.conf (the session is Grassfield:Hyprland and links its own grassfield-portals.conf), owed.service kept out of
the Grassfield session, Dictation on 4.5's commands, hibernation's disk check, the herdr theme sync stopped, and a drift
lock per Omarchy version.

## 1.0.0-rc4 (release candidate, 2026-11-05)

Omarchy's capabilities in the Grassfield session (ADR-0045): the screenshot and recording toolbar (Super+Shift+5), text and
QR codes in images (Preview, Glance), Emoji & Symbols, external display brightness over DDC/CI, the Settings setups through
the system services (Dictation, Fingerprint & Key, Remote Login, Disk Encryption, Hibernation on Battery and Energy, Share
Network), terminal themes that follow the appearance, per-app rules, LocalSend in Files and a Weather widget. The polkit
sheet waits for a fingerprint or a security key, and refuses a request nobody can see once a device prompt starts.

## 1.0.0-rc3 (release candidate, 2026-11-05)

The owner's report from a second machine (a desktop PC with several disks and displays), on the beta channel: uninstalling
apps from the launcher and Files with the Store's own confirmation (ADR-0046); the main display and a wallpaper per display
(ADR-0044); the desktop menu on every display; Files' disks, mouse back and forward, Columns drags and copy progress; the
Input menu and Ctrl+Space; the Energy pane and prevent-sleep (ADR-0010 amendment); the Dock click that minimizes; traffic
lights in GTK apps and browsers that draw their own title bar.

## 1.0.0-rc2 (release candidate, 2026-11-04)

The first signed build published at packages.grassfield.site, on the beta channel (ADR-0033, owner decision of 2026-11-04):
the window corners follow one measured radius, the dark rim and smaller refinements since rc1. A prerelease build sets Software
Update up on beta; the public install script defaults to beta.

## 1.0.0-rc1 (release candidate, 2026-10-23)

First candidate of 1.0.0, the first version with a changelog. It is the state after the independent audit GF-AUDIT-001
(verdict RELEASE BLOCKED at 0.4.0-12) and its remediation: the open items and the gates that still need an owner run
are listed in the maintainers' private remediation plan.

What the candidate is: a desktop session for Omarchy (Hyprland, Quickshell): the shell (menu bar with global menus,
Dock, Overview, Apps, Search, notifications, Quick Settings, lock, idle, polkit agent), the compositor plugin
(titlebars, minimize with the Genie animation, appmenu protocol, Overview, tiling), the menu bridge, the apps (Settings,
Files, Preview, wallpaper helper), the design system, the cursor theme and the icon theme package.

Release engineering of this candidate: one version source (`VERSION`); `just release-check` (a clean build of a
`git archive` of HEAD, `just check` with clang-tidy, `just test`, coverage, gitleaks, the plugin build against the
installed and, when given, rc-channel Hyprland headers); gate tooling under `scripts/gates/` (P1 idle CPU, P2 memory,
P3 frame pacing, P5 session start from the journal, Q3 gcov coverage); PKGBUILD that builds from a snapshot of HEAD;
corrected licence notices.

Known limitations of the 1.0 line are in the release notes and in `docs/audits/final-1.0/16-final-release-verdict.md`.

The history below is summarised from `git log` (merge commits excluded), grouped by the Conventional Commit type and
scope of each commit.

1194 commits (merges excluded), 2026-10-17 to 2026-10-23: 364 docs, 341 fix, 224 feat, 191 test, 23 chore, 16 perf, 10 build, 9 style, 6 i18n, 4 refactor, 4 wip.

### Features, by area

#### ui (29)

- add grassfield-ui tokens, appearance and frosted material
- add Icon, PopupMenu, Slider, Toggle, Button, Tooltip and gaussian Material shadow
- add lock screen, idle dim and polkit tokens
- add Files app tokens
- add preview tokens and monospace family
- swatch rows in PopupMenu
- TintedIcon with default, dark, clear and tinted modes; icons.mode and icons.tint settings; call sites move to TintedIcon
- add TintedIcon, IconEffect, IconModes and the Settings icon picker
- tune icon modes on the first third-party pack (hue-keeping dark, tinted ramp, A2 contrast), fixed-size effect texture, tint caption
- Quick Settings keyboard model, capsule weights, tokens, Notifications footer
- folder colour pipeline, icons.folderColor setting and folder style store
- icon appearance modes drawn by a plate-detecting shader
- Dark keeps saturated plates brighter; full-bleed logo fixture, A2 rule margin and documented limits
- robust plate detection for the icon shader (ring probes, dominant colour cluster), no-plate context, rim scaled with size
- plain icon when the shader fails to load (logged once); schema patterns end anchored like ECMA
- every icon sits on a system plate in Clear and Tinted, desktop styled for the wallpaper, plain-icon fallback at its own size
- Dark gets the system plate for plate-less icons, steeper glyph separation, A2 watchdog with retry
- folder symbol plate modelled on the current icon shader per mode, LRU plate cache, symbol follows the folder onto the system plate
- rim fully opaque over the bare wallpaper; A2 exemptions 12 to 5 with measured values and the measurement limit stated
- single-pass icon shader with a system plate for every icon (ADR-0014)
- tune the system-plate shader, accent rows, A2 for every mode
- contrast-preserving fixed recolour (lightness of luminance, affine Dark), Files rows over accent, internal-contrast A2
- linear-light recolour maps, Clear ink solved for contrast, unit test of internal contrast
- accent colour tokens and live Appearance resolution (accent.color)
- distinct green accent, apps use the tree's Grassfield.Ui in dev, accent-live capture script
- Inter dynamic tracking token and Appearance.tracking() for the shared Ui text
- dark monochrome glyphs stand out from the plate (Dark lift, Tinted ramp, Clear ink floor); internal-contrast tiers re-set to the measured trade
- an icon that is already a rounded square is not put inside the system plate again
- remove the edge highlight of the icon modes (owner decision 2026-10-23)

#### compositor (24)

- add gfc/1 protocol and titlebar layout core
- add grassfield-compositor plugin with titlebars and gfc/1 IPC
- dragging a maximized titlebar un-zooms the window under the pointer
- minimize and restore with a Scale animation, config verb
- validate and track appmenu registrations
- org_kde_kwin_appmenu_manager global (feature appmenu)
- pid of the registering client in gfc/1 appmenu events
- event throttle and log limiter core (FR24)
- overview v2 request parsing and animation math
- overview v2 live window transforms
- desktop focus policy (desktop-focus capability)
- advertise desktop-focus-v2 and relax the overview chrome rule
- Stages prototype behind a feature flag (M5 spike)
- cursor-refresh verb redraws a still pointer at its new size
- log the Dock rectangle the shell sends with each minimize
- overview-focus restores the keyboard after the Overview (0.8.0-ovfocus)
- genie mesh math, minimize effect setting and feature (core)
- draw the Genie minimize effect on a deformed mesh
- the keyboard back after an unlock, refusal reasons named, one shared focus; plugin 0.8.2
- macOS 26 titlebar geometry (32-px bar, 14-px lights, 23-px pitch)
- hover glyphs on the traffic lights
- bar and content join square; grey lights on inactive windows
- pointer focus on shell layers that appear under a resting pointer
- window tiling by dragging to the screen edges, corners and menu bar (macOS 15+), tile verb

#### dock (19)

- glass shelf (translucent tint, rim) and theme Trash icons
- launch bounce, notification badges, drag to reorder/remove with poof, file drops on app tiles, recent apps, minimize-into-app setting
- icon menu with Options submenu, tail and window commands; Open at Login
- resolve the real type of dropped folders and extensionless files at drop time
- tiles glide between sections instead of jumping, bounce lands, spec cleanup
- fixed Files tile before the Apps tile, new default pins, old default list migrated
- macOS launch and activation rules
- hold a Dock icon about half a second to open its menu, badge not clipped by the press dim
- smootherstep magnification, time-based smoothing, auto-hide state machine, headless feel test
- wire smoothed magnification, hover hold, tooltip dwell and the auto-hide machine into the Dock
- the app's windows at the top of its Dock menu
- Option variants in the Dock menu (Force Quit, Hide Others)
- attention requests bounce the app's Dock icon (urgent event)
- Trash menu with Open and Empty Trash… (isolated Trash in dev)
- Animate opening applications, Show indicators, dock toggleAutohide
- dock.size, the Size setting (tile size 32-96, default 48), live
- dock.position, the Dock on the left, bottom or right edge
- one Dock across displays, resize by dragging the separator
- badge, progress bar and attention set by the application itself (ADR-0018)

#### config (18)

- add nested dev session, Grassfield Lua config and dev scripts
- load grassfield-compositor at nested startup when built
- add real session entry config with guarded Omarchy include
- add grassfield.json v1 schema, defaults and stdlib validator
- add dock.magnificationEnabled to the schema
- bind menu bar/Dock keyboard access, Notification Center, Force Quit and hardware keys
- expose lock.idleMinutes through Settings
- add trackpad gestures for Spaces and Overview
- add hotCorners to the grassfield.json v1 schema (default none)
- bind SUPER+M minimize and SUPER+H hide to shell IPC
- float and center the Glance window
- select the Grassfield cursor theme for the session
- F4, XF86LaunchA and a four-finger pinch open Apps (macOS 26); pkgrel 3
- corner radius 26 for Grassfield windows, 12 for third-party windows
- wallpaper.source online and wallpaper.online.provider (ADR-0016 O2/O3)
- radius 20 for Grassfield windows through a rule, default 12
- radius 26 for Grassfield windows again, through the global value
- Super+Alt+D turns Dock hiding on or off (macOS Option-Command-D); focus_on_activate stays on

#### shell (15)

- add menu bar, dock and wallpaper on frosted material with platform capability detection
- persist Settings, add services and compositor actions
- menu bar menus, status items, Control Center and dialogs
- wire the security modules and enable Lock Screen
- T0 app menu with File and Window menus, minimize and hot corners
- launch grassfield-settings from the Grassfield menu
- notify when Glance (grassfield-preview) is missing
- allow the appmenu plugin verb
- dev sessions launch apps with isolated XDG config/cache/state homes
- apps started by the shell get XCURSOR_SIZE and HYPRCURSOR_SIZE of the chosen pointer size
- fixed Apps tile as the first Dock tile (macOS 26 Launchpad/Apps), spec for F4 and pinch
- shell, Settings, Files and Preview follow accent.color live
- folders opened by a real session open in Grassfield Files
- Window > Fill, Center, Move & Resize, tiling keys and settings (macOS 15+ window tiling)
- log 'grassfield-shell: usable' once every bar and Dock drew a frame (gate P5)

#### menubar (14)

- clock opens Notification Center, DND moon and Control Center toggle
- applications' own menus from the menu bridge (T1/T2)
- transparent by default with a Show menu bar background setting; reference insets, regular titles, capsule highlight (F1 gap 3); Dock magnification off by default (gap 4)
- adaptive foreground model (luminance to light/dark tone with hysteresis, per output), tokens, A2 roles and tests
- name the Stages front app while Hyprland has no active window
- the bar slides over full-screen windows on the overlay layer and reveals at the top edge
- Automatically hide and show the menu bar setting (Always, On Desktop Only, In Full Screen Only, Never)
- press, drag, release on a title chooses a menu row (macOS), PopupMenu pointer relay API
- third-party status items (StatusNotifierItem tray) with their DBusMenu
- Now Playing status item with the Quick Settings module as popover
- Search status item
- crowding hides status items that would collide with the menus
- Recent Items in the Grassfield menu (macOS Apple menu): applications, documents, Clear Menu
- the menu bar of an output that is not the active one is dimmed (macOS, several displays)

#### settings (12)

- add notifications.dnd/previews, notification and OSD tokens
- grassfield-settings v1 app with Store logic, tokens and lint/test coverage
- opaque menus, wrapped values, plural-safe minutes; add settings spec
- Show items on the desktop control in Desktop & Dock
- pointer.size key, Accessibility > Pointer pane, live setcursor from the shell
- pointer follows the slider drag (shape toggle), Pointer spec
- pointer outline and fill colour keys with shared PointerColors logic
- Accessibility pointer outline and fill colour wells, preview and Reset Colour
- "Minimize windows using" Genie or Scale (dock.minimizeEffect)
- Accent colour row, specs, unit/contrast/e2e tests
- own names for the minimize animation (Minimize animation: Funnel / Shrink)
- Size slider and Position on screen in Desktop & Dock

#### packaging (12)

- add session entry, shell user unit and local PKGBUILD
- build and install Grassfield Settings in the desktop package
- build and install Grassfield Files (KIO) in the desktop package
- hardened grassfield-menu-bridge user unit, started before apps
- split icon package for the first third-party pack (since dropped), session icon files, pkgrel 4 (ADR-0017 I2)
- perceptual Apple-artwork detector for the icon-pack guard (work in progress)
- curated Apple-artwork blocklist, parallel detector, alias removal in the icon-pack guard
- session fontconfig preferring Inter, selected through FONTCONFIG_FILE
- GTK font defaults in the session dconf profile (Inter 10, grayscale, slight)
- icon theme composer and Apple-logo removal list
- split package grassfield-icons (composed MacTahoe + Pebble theme), grassfield-desktop depends on it
- final Apple-logo list from the by-eye sweep, signature guard, alias-only drops

#### files (9)

- KIO-backed launcher, folder and places models, file operations
- QML browser with icon, list and column views, tabs and sidebar
- Space and the item menu start Glance
- gallery view
- tag storage in user.xdg.tags
- colour tags in every view, Get Info and the sidebar, with tag search
- Customize Folder window, folder icons in every Files view, desktop folder looks, fr strings
- Customize Folder window fixes, File menu item, capture scripts, specs and fr strings
- grassfield-files --info shows only the Get Info window of each location

#### desktop (8)

- add desktop.showIcons setting and desktop icon tokens
- pure grid, rename, positions and URI logic for desktop icons
- desktop icons surface with selection, rename, menus, drag and drop and Dock Trash drop
- Space on a desktop icon toggles Glance
- click-to-focus desktop keyboard model (ADR-0012), grabbed popup menu, in-surface rename with A2 field colours
- Esc closes Glance, spec and ADR-0012 acceptance evidence, safe-mode section replaced
- follow the compositor desktop-focus policy
- the desktop's context menus follow macOS

#### wallpaper (8)

- contract keys, WallpaperConfig rules, stores and unit tests (ADR-0016 W1)
- grassfield-wallpaper helper (prepare, thumb, list) with gtest and ASan (ADR-0016 W2)
- picture and folder wallpapers on the desktop with crossfade, per-output prepare, state files (ADR-0016 W3, W4)
- Settings > Wallpaper pane with picture, folder and colour choices, French strings, e2e script (ADR-0016 W5)
- percentile tone and automatic frosted band for the menu bar, A2 generated wallpapers, specs and packaging (ADR-0016 W6)
- one two-slot model for the artwork, colours and pictures; slot probes for every kind transition
- online daily picture service, Settings section and About This Wallpaper (ADR-0016 O2/O3)
- online dev clock, disclosure reveal, 3-line tile label, visual tests and specs (ADR-0016 O1-O3)

#### overview (7)

- layout algorithm with tests and overview tokens
- Overview surface, Spaces bar, IPC target and platform helpers
- release keyboard before focusing, balanced row packing, event refresh
- balanced capture profile, spec notes and S4 results
- v2 shell side, real windows transformed by the compositor
- close focus through the plugin overview_focus verb, checked shell fallback, one selection across outputs
- full-width Desktops band, names under thumbnails, add button 18 from the edge, ring and name on the window active at open

#### dev (5)

- private D-Bus bus option for the nested shell; notifications and OSD specs
- fixed clock and wallpaper override hooks for visual tests
- visual fixtures and glyph-mask hooks for the visual suite
- --render-timing option for nested-up.sh and shell-run.sh (QSG_RENDER_TIMING set inside the script)
- provision the composed grassfield-icons theme (just icons), devenv.sh uses it when present

#### notifications (4)

- add body sanitizer and history model with unit tests
- add notification server, banners, history and Notification Center
- macOS 26 column of floating glass cards with per-card blur regions; specs, contrast regions, detail scenario
- macOS 26 clear model, no permanent Clear All pill

#### apps (4)

- paged Apps overlay with search, folders and persisted layout
- spec, backdrop dim for folders, cheaper per-keystroke rebuild
- application menus in the global menu bar (T1)
- floating launcher panel with category chips

#### widgets (4)

- widgets/1 registry, placements, grid and calendar logic with tokens and tests
- host, built-in widgets, Center widgets area, gallery and desktop layer
- separate keyboard-capable desktop menu window, active timer, qmlformat, widgets spec
- the gallery is a glass panel anchored bottom-left with its own blur region (F2c)

#### preview (4)

- add Preview viewer and Glance mode
- list the folder of a single opened file in the Files sort order
- macOS 26 browsing, floating toolbar capsules, thumbnail sidebar, info, slideshow, Glance arrows
- show the opened file at once, list its folder in a worker thread

#### icons (4)

- Breeze/Adwaita as the base for the plate measurements (wrapper theme, A2 fixtures, theme folder plate)
- Grassfield's own device glyphs shadow the Apple device pictures of Breeze and Adwaita (E27); executable shell tests
- icon modes apply from iconMode.minSize (24 px): smaller icons draw the Default artwork; A2 limits scoped and measured, per-mode N tiers, robust Files-row statistic, plate-less sample glyph
- Grassfield's apps, the Apps tile and the system tools take their icons from the pack

#### branding (3)

- add original symbolic icon set and provenance list
- Grassfield cursor sources and build script
- own org.grassfield.* app icons (Files folder, Settings, Preview), no Finder-like generic icon

#### search (3)

- add Search window with app, calculator, conversion, command, file and recent providers
- dev knobs for the files provider, tighter fuzzy matching and spec notes
- filter chips under the field and a No Results notice (F2c)

#### security (3)

- add session lock with PAM state machine and crash recovery
- add polkit authentication agent and dialog
- add idle dim and lock, and the lock-before-sleep inhibitor

#### platform (2)

- plugin minimize/restore with the Dock rectangle, push titlebar settings
- validated focusWindow(address) helper

#### i18n (2)

- Grassfield.I18n Translator module and catalog loading in shell and apps
- French catalog, lupdate/lrelease scripts and check-i18n gate (I1)

#### session (2)

- grassfield-icons wrapper theme and Qt session environment (ADR-0017 I1)
- locked dconf profile for the icon theme (ADR-0017 I3)

#### osd (1)

- add volume and brightness OSD with real-change IPC

#### controlcenter (1)

- connectivity, sound, now playing and brightness tiles with dev guards

#### menu-bridge (1)

- grassfield-menu-bridge daemon (C++/Qt, menu/1 socket)

#### quicksettings (1)

- floating glass modules on a 4-column grid, detail module, per-module blur regions

#### switcher (1)

- app switcher surface (SUPER+TAB, MRU apps, quick switch, key map release detection), tokens, spec, tests, fr strings

#### cursors (1)

- regenerate the cursor theme for the pointer colours at runtime

#### wallpaper-tool (1)

- fetch commons and latest (ADR-0016 O1)

#### wallpapers (1)

- the attribution links the licence and the source page

#### bridge (1)

- LauncherEntry badges, progress and urgent forwarded to the shell (ADR-0018)

### Fixes, by area

dock 29, shell 27, compositor 27, files 23, settings 19, ui 19, desktop 19, overview 15, packaging 15, dev 14, notifications 12, apps 12, preview 10, config 9, security 8, lock 8, platform 7, cursors 7, menubar 6, menu-bridge 6, wallpaper 6, search 4, widgets 4, i18n 4, pointer 4, switcher 3, controlcenter 2, store 2, visual 2, a2 2, overlay 2, forcequit 1, launchpad 1, test 1, autostart 1, quicksettings 1, branding 1, tokens 1, placement 1, bindings 1, glance 1, tests 1, wallpapers 1, wallpaper-tool 1, menus 1.

### Performance

- notifications: mirror center/banner keys so Notify no longer scans the models
- overview: bounded layout with direct row packing and timing tests
- notifications: drop stored rank/groupCount, O(1) group bookkeeping and ListView sections
- notifications: O(dropped) prune on insert, defer dismissing evicted notifications
- notifications: feed the Center only displayed rows, header inside the row delegate
- search: cache normalized fields and avoid localeCompare when ranking
- apps: keep one persistent cell per item so a search keystroke only moves cells
- apps: window cell slots, per-cell selection flag, char-mask ranking prefilter; Up reaches folder title
- files: compare only the active sort key while listing
- widgets: per-widget layer surfaces, hide when covered, shared System sampler, no gauge animation
- files: cache the selection's tag state; test(widgets): duplicate-uid parse checked by growth ratio
- apps: virtualised AppsGrid with pooled cells, panel perf harness
- lock: read one monitor map per answer while locked
- ui: plate analysis once per icon texture (icon_analysis.frag into a 2x1 texture), not 16 probes and a clustering per pixel
- ui: icon effects sample the Image texture; Apps frame analysis and Search transparency scripts
- compositor: damage the funnel band by band, not its whole bounding box
