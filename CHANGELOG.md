# Changelog

All notable changes of Grassfield Desktop. The version of every package, library and log line comes from the `VERSION`
file at the repository root (`scripts/dev/check-version.sh`, part of `just check`, keeps the consumers equal to it).
Format: one section per version, newest first.

## Unreleased

Dragging files from one app to another was gone through from end to end, and what failed is corrected.

- **A hidden Dock comes out for a file.** Hold a file at the Dock's edge and the Dock comes, stays while you are over it, and lets you go through an app to drop the file in its window (`docs/specs/dock.md`).
- **The first drag from the desktop works** when another app was in front. It used to fail, and the second one worked.
- **Files go into more apps.** Apps that only copy, as most GNOME apps do, refused what came from Files, the desktop and the Dock's stacks. They take it now. Another file manager copies what you drag into it, where it used to move it.
- **Terminal and Settings read the files of other apps.** Terminal could paste a number in place of the file's path, and Settings took no wallpaper from them.
- **A slow app no longer holds the Dock**, the menu bar or José while you drag from it, and a file let go early is no longer lost. When nothing can be read, a notice says so.
- **What you drag stays where you took it.** Its picture hung beside the pointer and hid what was next to it.
- **A file goes where you let it go.** A file let go at the very moment it entered a window was taken as let go in the window's middle, and a hand that stopped on a tile of the Dock got no answer.
- **In the Dock**: resting on a minimized window or on an app without an entry brings its window back; more than 32 files at once open in an app that takes them; a hand that trembles no longer holds the window back; a web address is refused
  instead of accepted for nothing; and the no-entry mark no longer shows on an open app before its window has come forward.

## 1.0.0-rc26 (release candidate, 2027-01-02)

The hills of Grassfield as a real place, and the apps that are not Grassfield's in its shapes, both asked for by the owner (Q-196, Q-197: exceptions to "no new feature before the 1.0").

- **The Grassfield wallpaper looks real.** Its four hills are now grass, trees, mist, clouds and a sky with its stars, at dawn, by day, in the evening and at night, in light and in dark. You see them on the desktop, the lock screen, the login
  screen, the screen savers and in Settings, if you had kept the Grassfield wallpaper: there is nothing to choose. A wallpaper you chose yourself stays as it is. The pictures are computed by the project from the lines of the former drawing; no
  photograph is in them (ADR-0131, `docs/specs/desktop.md`).
- **"Moving clouds" moves more than clouds.** On the lock screen, when you have turned it on, and in the Clouds screen saver, the clouds cross the sky and change shape, the mist flows between the hills, the near grass bends and, by day, the clouds' shadows cross
  the land. It stays off until you turn it on, and nothing moves on the desktop. Reduce Motion keeps it still.
- **The package is 6 MB larger**, for these pictures.
- **GTK apps look like Grassfield's own.** Apps made with GTK 3, GTK 4 and libadwaita draw their switches, boxes, sliders and scroll bars, and now their buttons, fields, menus, tabs, header bars, sidebars, tables, calendars and messages, as Grassfield's own
  do, in every accent, in light, in dark and with Increase Contrast. In a header bar the buttons are capsules as high as the window's. A button that destroys says it in red letters, and the window you are not using goes grey, as everywhere else. A selected
  row no longer turns blue under the pointer, and the progress shown in a text field no longer hides its text. Apps installed as
  Flatpak have the same look, with no permission more: GTK 3 apps, and those of GTK 4 and libadwaita on a recent runtime (GNOME 49 or later). Older
  ones, and Qt and KDE apps installed as Flatpak, keep their own (`docs/specs/system-dialogs.md` AP4, AP4c, ADR-0130).
- **Qt and KDE apps too.** Their buttons, fields, menus, tabs, sliders, lists and scroll bars have Grassfield's shapes and no longer Fusion's or Breeze's, with the keyboard's
  ring round the control, in every accent, in light, in dark and with Increase Contrast. They follow Text Size while they are open, labels and buttons
  included. A style you chose in an app stays, and an app that draws its own controls keeps them (`docs/specs/system-dialogs.md` AP6c, ADR-0129).
- **Text that was too faint reads well.** The tabs you are not on in Files and Terminal, and in the dark appearance the chosen one of a few choices side by side (in Settings, the Store, Files, the widgets and the sharing panels), now hold the contrast
  every text of Grassfield holds (`docs/specs/ui.md`, gate A2).

## 1.0.0-rc25 (release candidate, 2027-01-01)

José's face and what she does by herself, asked for by the owner (Q-192 to Q-195: an exception to "no new feature before the 1.0"), and files that come sooner in Search.

- **José has a face.** The system's AI is a woman with a headscarf. Her symbol takes the place of the word in the menu bar, with "Answer ready" beside it when an answer waits, and it marks her everywhere: Search, Help, Settings. Her portrait is
  at the head of her panel, on ndop, the cloth of the Grassfields, and of her page in Help. She looks up when you open the panel, leans her head to listen, nods when the answer is there, and is still the rest of the time; with Reduce Motion, always. She has
  her own page in Settings, José, with all that concerned her in Search; your choices are kept. An answer read aloud asks for a woman's voice, when your computer has one. She bears the
  name of a mother, and About Grassfield says so. Nothing new is read, kept or sent (Q-192, Q-195, ADR-0128, `docs/specs/jose.md`).
- **José answers, and nothing else shows.** Her panel, Search and her answers no longer name a model, a company or a program, and the choice of who answers is no longer in the conversation: it is in Settings > José, under Who Answers. This
  computer answers until you choose otherwise there. **If you had turned Claude or Codex on, choose it once in Settings**: nothing goes to either before that. One word is left, "Over the internet", under her name, when what you ask leaves your
  computer. When she can't answer, she says so with one button to Settings, and nobody answers in her place (Q-193, ADR-0123 D-13, `docs/specs/jose.md`).
- **José does the small things herself, at once.** A timer, a reminder, a task, a sum, the date, your day, what you missed, the weather, where a setting is: she reads your sentence by rules, in English and in French, without a model, and
  Undo takes it back. Several things in one sentence are done in order, and a timer can wait ("pause the timer"). What a model understood is still shown before anything happens. What she never does (delete, send by herself, touch the network or the power) she says at once. The weather is
  asked of the service of the Weather widget when you ask for it, and at no other time (Q-194, ADR-0127).
- **Her panel is made again.** A welcome with her bust and three ideas, one conversation, and one form for every answer: a few words that answer, the details, one drawing. Your day is a landscape with a hill for each event; quotes are compared,
  a bill is added up again, minutes to wait start a timer, and a passage she cites opens in Viewer at its page.
- **She keeps what you tell her to keep**, and nothing else ("remember that my sister is called Awa"). Settings > José shows every line and forgets one or all. She also shows a setting in its place instead of describing the way, and her headscarf has six colours.
- **She comes to the text.** Select a text in Memos, Messages or Viewer: Explain and Translate stand beside it, with Correct and Softer where you can write, and a correction shows each word it changes. Her key does the same in the other apps.
- **From anywhere.** Hold her key and she rises beside the Dock to listen. Drop a file on her symbol to ask about it. Ask her to write to somebody: she prepares the message, and only your press on Send sends it, from your phone.
- **The words of a notification whose previews are off** no longer show in what José says you missed: its app is named, and nothing else.
- **The place of your weather** no longer shows in the list of programs of your computer while the weather is asked for, in the Weather widget, the World Clock and José.
- **Files come sooner in Search.** Each place shows its answers as soon as it has them: what the nightly index names first, then what was saved since, then what the files say. The list used to wait for the slowest one. Files also show while you type
  without a pause, and those that still match stay in place from one letter to the next (ADR-0027, `docs/specs/search.md`).
- **The colour of the pointer** is written down without the menu bar and the Dock waiting for the disk.

## 1.0.0-rc24 (release candidate, 2026-12-31)

The drop, asked for by the owner (Q-190, Q-191: an exception to "no new feature before the 1.0").

- **A window leaves the Dock and goes back to it as a drop.** An app started from the Dock comes out of its icon as a drop of Mist that opens into its window. Minimized or closed, the window gathers into a drop and joins the icon; brought
  back, it leaves by a thread that lets go. It says where the window comes from and where it goes. Settings › Desktop & Dock keeps the former fold as a choice: choose it again if you
  preferred it. With Reduce Motion it is a short fade; in Low Power Mode the thread is
  left out. Menus, panels and windows opened from elsewhere keep the motion they had (ADR-0126, `docs/specs/compositor.md`).
- **The “In progress” capsule opens where it is.** A click makes it fall from the menu bar and show the whole of what goes on, with its commands: a timer to pause, music, a call and its voice, a copy to stop, the next meeting to join. Charge,
  headphones and the volume pass through it for a moment. Files dropped on the menu bar wait in it, to be taken back or sent to your phone; nothing is copied, and they are forgotten when the session ends (ADR-0074, `docs/specs/menubar.md`).
- **Windows brought side by side join.** A bridge of Mist forms between them; let go, and they take the same height, move together by a small tab above them, go to the Dock together and come back together. Pull one away and it is
  free again. The tab and the Window menu also set them out in columns, around a main window or in a grid, and keep them in a mise en place. Settings › Desktop & Dock turns it off (ADR-0036 D80, `docs/specs/tiling.md` TL43, TL44).
- **A window that moves leaves nothing behind.** A thread of its shadow could stay above the place it had left (`docs/specs/compositor.md`).
- **The menus of your apps stay after many pictures.** After 256 pictures of notifications, or of icons in the menu bar, in one session, the
  small service that also carries the apps' menus could stop when the next one came, and start again. It has been so since rc16.
- **Passwords between your devices**: when you give a login another user name in Passwords, and another login is then saved under the name of before, both stay. The second one used to take the place of the first on every device. And a login that you delete no longer takes away, on
  every device, one that had just got another name.

## 1.0.0-rc23 (release candidate, 2026-12-31)

Repairs only: what the owner found while using rc22, and the passwords shared between devices when the Vault has no password.

- **Filled windows follow the Dock.** A window filled while the Dock hides no longer stays under it when you turn hiding off: it stops above the Dock at once, and takes the room back when you turn hiding on again. The same goes for tiled
  windows, and for a Dock that you move, resize or show on all displays, and for the menu bar's own hiding. A separation between two windows that you moved keeps its proportion. The Dock also takes its
  place in one step when you change its edge: it passed by its smallest size, and on a very busy computer the windows could stop there. Before, you had to move the window and fill it again
  (Q-189, ADR-0036 D79, `docs/specs/tiling.md` TL42).
- **A click in the Dock is not lost on a busy computer.** With a menu of the Dock just left, the click could bring nothing when the compositor was late: the window now comes, however late the menu is
  (`docs/specs/dock.md`).
- **Passwords between your devices, when the Vault has no password** (as Omarchy makes it). Such a Vault changes a password that holds `\` or starts with a space at the next login or before, and with a `\n` in one, two more
  passwords saved are enough for gnome-keyring to refuse the whole Vault at a login: every password in it is out of reach until its file is repaired by hand. Grassfield wrote the passwords of the shared file there as they were. It leaves these in the file now, and "Between Devices…" says how many
  there are. What the Vault made of one is no longer sent to your other devices as if you had changed it, and is put right once the Vault has a password. Two things stay: what an earlier version had already written in
  such a Vault, and what a browser saves there itself. A Vault with a password has neither defect.
- The plan of an effect asked for by the owner, for later: nothing of it is in this version (Q-190, `docs/release/goutte-plan.md`).

## 1.0.0-rc22 (release candidate, 2026-12-31)

What the owner asked for the 1.0, exceptions to "no new feature" (Q-163): José (Q-178 to Q-187), the one-time codes (Q-175), Grassfield's own typeface and symbols (Q-176, Q-177), and a question before an app with
several windows quits (Q-188). With them, the corrections of the stability audit, and those of Passwords and of the password prompts.

- **José, the system's AI, has a place of his own.** His name is in the menu bar; a click, or Super+Shift+Space, opens a panel to ask, to follow up, and to have things done. Fold it and the answer goes on. A model of this
  computer answers, or your own account at Claude or Codex once you turn it on, and the place is written under the field before you send. He keeps nothing: the conversation goes with the session, or with New Conversation
  (Q-179 to Q-182, ADR-0123, `docs/specs/jose.md`).
- **Ask José… from where you are**: in Files, Viewer, Terminal and Memos, and over the text you selected in any app. A service gets a text of yours only once you have seen it whole and chosen Send. A command that he writes is pasted, never
  run (Q-183).
- **He does things, once you have read the list**: windows, settings, a folder, a memo, a capture, a command of the menus of the app in front, and Undo All takes back what can be. A command that you keep can wait for a time or for
  a display. José can be wrong: with Claude or Codex, in Grassfield's apps and in the menus, he was turned on below the score we ask of ourselves (Q-187).
- **By voice**: hold the key, and the dictation tool you chose listens until you let go. Nothing is sent before Return. Answers can be read aloud, if you turn it on.
- **In your own things**: José can look through your memos, messages and notifications for an answer, each off until you turn it on. They go to a model of this computer only, never to a service (Q-184).
- **Ask** says what it is waiting for, answers in short, and says when a model gave nothing. It uses the account that you chose in Omarchy.
- **One-time codes in Passwords.** The app gives the code that many sites ask for after the password, in the place of an authenticator app. Add one by its key, its address or a picture of the QR code; the current code shows
  before anything is kept, to compare it or to type it on the site. An account whose password is not here can have its code too. You confirm that it is you before a code shows or is copied, as for a password (Q-175, R-6.20.10 to R-6.20.12, ADR-0125).
- **From another authenticator, and to another one.** The export code of Google Authenticator and the CSV files of other password managers bring their codes, shown line by line before anything is added. "Show the Setup Key" gives a code
  to your phone too, as a QR code and in letters. The codes stay in the Vault of this computer: they are not in the file for your other devices, nor in a file you export. Keep the recovery codes of each site in another place (R-6.20.11 to R-6.20.14).
- **Passwords between your devices**: when the work was cut short, or when a file or a keyring of an earlier day comes back, the latest password stays and the one before is in the history. "Delete", when many are gone, takes
  away those that the question counted and no other.
- **An import says what it leaves**: the passwords and the codes of the file that were not kept, before the file goes to the Trash.
- **What the apps keep in the Vault is the same at the next login**, also when the Vault has no password, as Omarchy makes it: the passkeys, the passwords of Agenda and the keys of Backups are written in a form that it reads back.
  A passkey made with rc21 could keep such a Vault from opening: sign in once after the update, restart the computer, and it opens with all that it held. Passwords says when such a Vault would change a password (one with `\`, or a
  space first), and leaves it out; so do the passwords of shares and those that come from KWallet, which stay where they were. It does not look yet at one that a browser saves there, nor at one that comes from the file shared
  with your other devices: with one of these signs, it is wrong here after the next login; the file has the right one until that login is changed here. A Vault with a password changes none.
- **Passwords** closes in good order while another program works for it. Viewer and Capture Text ask the reader of QR codes for the text alone.
- **Quitting an app that has several windows asks first**: how many will close, and their names, from Super+Q, the app's menu, the Dock's and the switcher. Return quits, Esc cancels, and a window
  alone closes at once (Q-188, R-7.8, by euxarist).
- **A password prompt always says what is asked**, whole, whatever the name of the program, the network or the device, and with larger text too: only a very long name is cut. And a name in it can no longer be
  an empty place, and the characters that show nothing are taken out of it.
- **Grassfield Sans, a typeface drawn for Grassfield**, sets everything: text, titles, the clock, the lock screen, the windows' titles, and the programs that use the system's font. It replaces Inter and
  Fraunces. It has nine weights, an italic, Greek, Cyrillic, Hebrew and Arabic, and a drawing for small text and another for large. The font you chose for Terminal and code does not change; Grassfield
  Mono is there if you want it, in Settings (Q-176, ADR-0121).
- **Grassfield Glyphs, the symbols drawn with it**, replace the former ones in the menu bar, the apps and the panels. Each has a drawing of its own for each size, so it is sharp when small. The app icons do
  not change (Q-177, ADR-0122).
- **The session stays up** (the stability audit of 30 December, 84 findings; ADR-0124). After a crash that comes from Grassfield's extension, the next session starts without it, says so, and turns it on again at a click. When the
  desktop or its security part cannot start, a notice says it, and Super+Shift+Q logs out. After several failures, safe mode offers Omarchy's own desktop. The desktop starts again by itself when it stopped hearing the
  compositor, and one that is only slow is left alone.
- **A network folder that stops answering** no longer freezes Files, Terminal or Viewer: the window says so, and the rest goes on. Log Out waits for a copy that is under way.
- **What you kept stays**: the clipboard's pinned items, and settings changed in two places at once or on a full disk. An app of Grassfield's that does not answer says so when it is opened again.
- **The Dock and the menus on a slow computer**: a click held behind a slow frame is still a click, and the menu of an app with hundreds of rows opens at once.
- **At 125 %, no menu cuts its longest line** ("Verrouil… l'écran"), and the names in Files' sidebar have even letters. In Help, every topic's name is whole.

## 1.0.0-rc21 (release candidate, 2026-12-30)

What the owner asked for the 1.0, exceptions to "no new feature" (Q-163), by Q-170, Q-171, Q-173 and Q-174, and the last corrections of the usage audit and of its security review.

- **Closing the lid is yours to choose.** Settings › Battery › When the lid is closed: sleep, or stay on, on battery and on the power adapter apart. The screen locks in every case, unless an external
  display is connected. Until you choose, the computer does what it did, and the page says what that is (Q-170, R-6.14.13).
- **Phone**, an app to dial a number: with its keys or the keyboard, or a contact by their name, and your phone places the call. The call is in the menu bar, as every other. It shows among the apps
  while Connect is on, and keeps no list of calls. Codes with `*` and `#` are typed on the phone (Q-171, ADR-0112).
- **How fast the battery charges**, in watts: "Charging: 45 W" in the battery's menu, and on the Charging row of Settings › Battery. It is the power that goes into the battery, not the charger's; a battery
  that does not say it shows nothing (Q-173, R-6.14.14).
- **Profiles.** Work, Development, Meeting and Personal, and your own: each changes Calm, the appearance, the wallpaper, the Dock and more at once, and gives everything back at its end. From Quick
  Settings, Search or Settings › Profiles; or by itself, at hours, on a network, with the camera or during a meeting, once you ask for it (R-6.18.1, ADR-0115).
- **Windows by work group.** Development, administration, communication, research, creation and leisure have each their desktop: a new window goes to its own, or Search sorts them all, once, and undoes it.
  Off at first; Settings › Windows says and changes the group of an app (R-6.18.6, ADR-0115).
- **Agenda**, the events of your calendars: add Google, iCloud, Nextcloud, Outlook, another server, an address or a file in Settings › Agenda, and choose the calendars to show. They are read every half hour and never
  changed; the passwords are in the Vault. Nothing runs until you add one (Q-174, R-6.19.1 to R-6.19.8, ADR-0113).
- **Tasks.** A widget for the desktop and the Feed, to tick, add and change them; in Search, "task call Ewa tomorrow". They stay on this computer (Q-174, R-6.19.9).
- **Widgets you can use.** The Calendar shows the busy days and opens one on a click, with its events and its tasks; its large size goes to the other months and lists what is left of today, with Join when a
  meeting starts. Battery turns Low Power Mode on and off; Weather passes from the hours to the next days; System has a large size, with the disks (Q-174, R-6.19.9).
- **Your Day**, at the top of the Feed: what goes on, what comes next, the tasks that press and the weather if you show it, in a few sentences made on this computer. A notification can say it in the
  morning, and one comes ten minutes before an event; Settings › Notifications changes both. With a model on this computer, Search sums it up when you ask (Q-174, R-6.19.10 to R-6.19.13, ADR-0116).
- **Passwords**, an app for the passwords that Sanaga keeps in the Vault, and those of the network places: search, add, change, delete, a generator, which ones are easy to guess or used for several sites, and CSV files of
  Chrome, Firefox or Bitwarden in and out. Before a password shows, is copied, changed or exported, you confirm that it is you. No network (Q-174, R-6.20.1 to R-6.20.9, ADR-0114).
- **Your passwords on your other devices**, without a server or an account: Passwords can keep those of your websites in an encrypted KeePass file too, in a folder that Nextcloud, Syncthing or a drive already carries. Another
  computer with Grassfield reads it, and so do KeePassXC, KeePassDX on Android, KeePassium and Strongbox on an iPhone. Changes go both ways, what was replaced stays in the file's history, and what other apps put in the file stays
  there. Off at first: More › Between Devices… (Q-174, R-6.20.7, ADR-0120).
- **Passkeys** in Chromium, Firefox and the browsers made from them, without an extension. Your computer keeps them in the Vault. For each new passkey and each sign-in, an alert says which site and which
  account, and you prove that it's you with your password or your fingerprint. Off until you turn it on, in Passwords, where you also see them and remove one. Keep another way to sign in to each site; a security key or your phone still work beside it (Q-174, R-6.21.1 to R-6.21.10, ADR-0117).
- **At rest, a slow computer rests.** With widgets on the desktop, the menu bar and the widgets could draw each other again without end, with nothing to draw. Now a widget is drawn when its figure changes, and nothing else is (Q-164, ADR-0006).
- **Files**: an item with a "$" in its name goes whole to LocalSend. Settings › Connect says how files go to an iPhone or to a computer of any system.
- **Wireless Display.** Show this computer's picture on a television that speaks Google Cast: as one more display, or the same picture. From Settings › Displays, Search ("Connect a Wireless Display") or Quick
  Settings; it needs one more piece of software, which Settings installs from Grassfield's package repository. A television that speaks AirPlay alone needs `doubletake` too, which Grassfield does not provide. Nothing
  searches your network until you open it, and everything goes back when you disconnect. The picture comes a moment late: right for a film or slides, not for a game. With Google Cast, all the sound of the computer goes to the
  television too (Q-174, R-6.23.1 to R-6.23.9, ADR-0118).
- **Your phone as a camera, and as a scanner.** Search "Use My Phone as a Camera" or "Scan with My Phone", or Settings › Connect: scan the code with any phone, iPhone included, and its browser becomes this computer's camera, or sends the pages of a
  document, which arrive in Downloads as one PDF or as pictures. Nothing to install on the phone, nothing leaves your network, and nothing listens the rest of the time; Connect is turned on for the firewall to let the phone in. For browsers and
  video calls to see the camera, one module is installed once: the panel gives the command (Q-174, R-6.24.1 to R-6.24.9, ADR-0119).
- **Terminal, by the keyboard**: open or copy a link that is on the screen, and move or close a tab, from the File menu or
  the command palette. Find takes accented words in capitals and small letters alike (UT-08, UT-09).
- **Connect** tells two devices of the same name apart, everywhere they are named (UC-10). A no to a pairing asked from the computer stands, in whatever order the phone's answer comes.
  On a computer that is busy starting, Settings › Connect no longer shows an error in the place of the computer's name, and an address added then no longer takes the place of the others.
- **Ask** sends nothing before the text it shows has been there for a moment: a Return pressed while a file was still being read does nothing. A question about a picture names the model that reads it.
- **Backups** say when the recovery sheet may not open a place, before that place is removed too, and tell more of the sheets that were changed by hand, so as not to write
  over them.
- **Agent Usage no longer holds the menu bar back**: the agents' programs that it asks for their limits run beside the shell, and what they take is not counted as the shell's (by euxarist).

## 1.0.0-rc20 (release candidate, 2026-12-29)

The computer and the phone, further: two things the owner asked for the 1.0, exceptions to "no new feature" (Q-163), by Q-167 and Q-168, and one correction.

- **Continue a page on your phone.** In any browser, Window › Continue on “Pixel 9”, or Super+Ctrl+B: the page opens in the phone's own browser. No extension, and what you had copied is still copied. A page that the browser says is private stays
  here. From the phone, Share › KDE Connect does the other way, as before (Q-167, ADR-0110).
- **Call from the computer.** Type a name or a number in Search, or open a conversation in Messages: your phone places the call, and you talk from here. Return calls nobody unless you asked for it ("call Ewa") or chose the row. The calls of
  WhatsApp and Telegram are answered here, and begun in their own app (Q-168, ADR-0111).
- **The menu bar stays dark in dark appearance**, whatever the wallpaper under it: a bright picture, or a slideshow, no longer turns its band light. In light appearance it follows the wallpaper as before (Q-169, by euxarist).

## 1.0.0-rc19 (release candidate, 2026-12-29)

What the measures of rc18 and a usage audit of the parts that had none taught (docs/testing/usage-audit-2026-12-29.md). No new feature (Q-163).

- **A click opens at once.** Apps' first opening after a while makes only what it shows; a full desktop is laid out without stopping the shell.
- **Terminal** asks before it stops what a window was opened for (an update, an editor), a program put aside or one in the background; Hebrew and
  Arabic letters stay in their cells; a screen reader finds each pane.
- **Backups** say what goes wrong, and where one looks: a place found damaged, a disk or a separate volume that is not saved, a place without its recovery sheet, files that
  could not be read. The sheet has the computer's name and the date in its name, is never written over another one, and gives back the key a Vault lost.
- **`grassland`** answers what a person from Fedora types, names Flathub's copy on a new computer, and undoes only the last thing done.
- **Connect** keeps the code on the screen until the phone answers, says that a transfer broke and why, and helps when no phone comes.
- **Calls: you can talk from the computer.** An iPhone that was near rang here, one could answer, and the voice stayed on the phone. The computer now opens
  the link of the calls itself as soon as the phone is there. The call shows in the menu bar with its caller, its time, Mute, Keypad, Sound and Hang Up, those
  of WhatsApp and Telegram too when the phone gives them to its hands-free equipment, as an iPhone does. One call no longer shows twice, and a sound that
  stays on the phone is said, with what to do (docs/specs/connect.md, "Calls").
- **Calls have a name.** Bluetooth says a number and nothing else: the computer now reads the phone's contacts, when its owner allows it on the phone, for the
  calls that come and those made there. They stay in memory, and go with the phone. During a call the menu bar says who it is with, beside the time.
- Settings › Connect lists the phones whose calls can come here when they are away too, and says so; it says too when a phone keeps its contacts, and where to
  allow them.
- **While a phone rings, the icons of the menu bar stay whole**: the shadow of the call hid their lower half.
- **Ask, Say and Act** say what a question needs and what is missing, show a long text whole before it is sent to a service, and never put an agent's
  request over Search.
- **Search and Files** find documents by their contents again where localsearch is installed, and it reads them on the power adapter only.
- **Layouts, keyboard and shortcuts**: a file that cannot be read is no longer written over, and Put All Back can be undone.
- **GTK, libadwaita and Qt apps** have the shell's contrast, and one title bar; symbols are drawn without a graphics driver; Settings is sharp at 125 %.
- The ten-minute check judges the start, Apps and Search by thresholds, on the power adapter and on battery (Q-166, docs/testing/gates.md).

## 1.0.0-rc18 (release candidate, 2026-12-28)

One more cause of useless work, found the day rc17 was made, and what Grassfield needs on neighbouring versions of Qt and Hyprland. No new feature (Q-163).

- **A picture shown in two places is copied once.** Since rc16, a picture on the desktop that Search or an open stack of the Dock showed too was copied again
  without end, about 13 times a second on the test bench, for as long as both were on the screen (docs/specs/security-images.md).
- **Qt 6.11**: the desktop, the lists of Files and the theme of Qt's apps work there again. Nothing changes on Qt 6.12, which Omarchy has.
- **The next Hyprland**: the compositor plugin also builds against Hyprland's development branch. Nothing changes on 0.56 and 0.57.
- The order of the work until the public 1.0 says what the slow rc16 taught: every candidate is tried on battery before the next one (docs/release/1.0-plan.md).

## 1.0.0-rc17 (release candidate, 2026-12-28)

A computer in Low Power Mode was slow with rc16: one clicked and one waited, in every app (report of 2026-12-28). The session must be as smooth on
battery and in Low Power Mode as on mains (Q-164). What was found, and what changed:

- **The shell no longer has a limit on its processor.** Its unit stopped it 144 times in two minutes, 11.6 s in all; its memory ceiling is higher too
  (ADR-0006). What it starts to read your files runs apart, and gives way.
- **No blur is computed behind an app's window.** Nothing of it showed, and it was made again at every change of a browser's or a GTK app's window: about
  half of the compositor's work in the test machine (ADR-0002).
- **A busy disk no longer stops the menu bar, the Dock and the menus.** Closing a menu, a banner or Search waited for the disk (ADR-0060); so did a second
  notification or a second app opened right after the first.
- **Indexing your documents** reads your folders of documents only, not on battery, and with what nothing else wants (ADR-0048).
- **Settings rests.** The moving pictures of Mouse and Trackpad play three times and stop, a waiting wheel stops behind another window, and Sound,
  Printers and Displays ask nothing while you are elsewhere.
- **Apps open sooner**: Settings, Files, Terminal, the Store and the others are compiled in the package, not on your computer at their first opening. Apps,
  Search and the Overview stay ready ten minutes, the Open and Save panels five. The browser starts after one reading of its profiles instead of three.
- **Terminal** never waits for the disk while you type.
- In Low Power Mode the apps in the background get their speed back at once when you return to them.
- **Opening your session** asks less of the computer: the shell is ready about a quarter sooner in the test machine (ADR-0056), and what nobody looks at waits until
  the menu bar and the Dock are there. Hyprland's notice about `XDG_CURRENT_DESKTOP` no longer comes.
- **The Dock** is laid out once when a window opens, instead of three or four times, and not at all when none of its tiles changes.
- **Change User…** is in the Grassfield menu when the computer has several accounts: it locks your session, then shows the login screen (Q-165).

## 1.0.0-rc16 (release candidate, 2026-12-27)

The second, complete audit of 25 December (docs/testing/ui-audit-2026-12-25.md: 514 findings, and the state of each). The choices it took are in
the cahier des charges, section 13 (Q-84 to Q-127), and in docs/testing/decisions-2026-12-26.md for the owner.

Your work is safe:

- A document opened from a server is saved back there; when the server does not answer, the copy stays, a notice says so and the sending
  goes on later.
- Files: Undo says what it undoes and gives back what was replaced; Replace moves the former file to the Trash; the Trash says where each item
  comes from and when; errors say what happened, what was kept and what to do.
- Closing a memo puts it away, it is kept. A damaged settings file is kept and the last good one is offered.
- Updates: an older version can always install the newer one; when only Grassfield's server fails, Update Without Grassfield is offered; a failure of
  the startup files is shown, with Try Again.

Keys, windows, displays:

- Shortcuts can be changed in Settings › Keyboard; every key follows its sign on your keyboard; Super alone opens Apps; Alt+F4 closes a window;
  sticky keys, a longer delay before a held key repeats.
- An app no longer comes in front while you type. The windows of a display that is unplugged go back to it when it returns. A window that would cover
  another exactly opens beside it.
- Change User on the lock screen: another person opens their session beside yours, which stays locked.

Finding and doing:

- Help, in the Grassfield menu: twelve short pages, without a network. Search leads to them.
- Search finds a document saved a minute ago, without its accents and in any order of words; it understands everyday sentences, and offers the Store or
  the web when it finds nothing. Apps can be put in your own order and in folders.
- Timers and reminders, in words (“timer 10 min”, “remind me at 3 pm to call Awa”); the volume of each app; the world clock (off); hibernate;
  the trackpad off and on.
- Settings: snapshots, firmware, fonts, sharing the connection, colour filters, screen rotation, proxy, manual addresses, a VPN from a
  file, Japanese, Chinese and Korean input, the screen reader, permissions taken back, Restore Original Settings on each page.
- The desktop shows memory sticks, groups files by kind, and starts an app from its launcher after a question. Pictures and text can be pasted as files.
- The Viewer crops, resizes, converts, turns, copies, prints and asks a PDF's password. Capture takes a window without what covers it, copies the annotated
  picture, and its microphone can be chosen. Sharing the screen in a browser asks once.
- The Store: everyday French words, one password for several apps, where an installation stands, Stop while it downloads. Firefox, Steam, Heroic, the AUR
  and Get Flatpak are accepted on every Omarchy from 4.6.0 to 4.6.3.
- Emoji & Characters: French words, accented letters, signs and currencies; what was copied comes back.

The Store, by its categories (ADR-0107, Q-143 to Q-147):

- Discover opens on nine coloured cards, one per category, each with three of its apps, then "Recently Updated", then games. It stands on its own
  while the Grassfield catalogue is not published; with it, the catalogue's cards come first.
- The categories are in the sidebar, above "On This Computer" (Updates, Installed). The page of categories is gone. **Changed keys**: in the Store, Ctrl+1, 2
  and 3 open Discover, Updates and Installed.
- A category opens on its colour, with its name and a sentence. An app's page opens on a light band of that colour, with one filled button and four
  cards: source, version, download size, licence.
- Updates: what the system updates is on one card with one button; Check Now is beside the title.
- An installation, a removal or an update that ends well is said for a moment at the foot of the window.
- Lists of apps are lighter: icons of 48, no rules between them.
- A link keeps its last letter at every text size (“Close” lost its “e” at the largest one).

Software from the terminal, with the habits of Fedora's `dnf` (ADR-0108, Q-148 to Q-151):

- `grassland install firefox` shows the version, the size and the source of each copy, recommends one and lets you choose; it installs every package of
  Arch's and Omarchy's repositories, the apps of Flathub, and the AUR's packages once you turn the AUR on.
- `upgrade`, `remove`, `search`, `info`, `list`, `provides`, `history` and `history undo`: every command of `dnf` answers here, or says what to type instead.
  `httpd`, `golang` and 260 other names of Fedora lead to the right package.
- Beyond `dnf`: `why` a package is here, `doctor` for what is wrong, `audit` for the known flaws, `switch` an app from one source to another, `permissions`,
  `webapp`, `channel`, `export` and `import` of your software, `--json` for programs.
- In the terminal of a Grassfield session, a command that is not there says how to install it, and `dnf`, typed by habit, shows the same command with `grassland`.

The browser and the notebook, installed with this update:

- Sanaga 0.7.0: downloads never replace a file and can be opened from the list; a page's question stays on its tab; what is chosen in a private tab is
  forgotten with it; a copied password is a secret for clipboard histories; Find reads a whole PDF; menus in the menu bar and Grassfield's window.
- Notes 1.1.0: notes are never lost (three daily copies, a rescue screen, a sync that asks before a large loss); tables, printing, exports with their
  pictures; screen readers; menus in the menu bar and Grassfield's window.

A terminal of Grassfield's own:

- Terminal (owner decision Q-60, ADR-0102) opens where foot did: Super+Return, the Dock, Open Terminal Here in Files. Tabs, panes side by
  side (Super+D, Super+Shift+D), a search field, a command palette (Super+Shift+P) and menus in the menu bar; colours that follow Light and
  Dark; ligatures, emoji, images and links; a command's progress on its tab, on the Dock and in the menu bar, and a notification when a long one
  ends. Super+Alt+Return shows and hides a terminal that drops from the menu bar. Its windows come back after a restart.
- foot stays installed: choose it again in Settings › Default Apps. A terminal you had chosen stays yours, and a Dock you arranged yourself is
  left as it is. The Omarchy session keeps its own terminal.
- Grassfield now depends on libghostty-vt (the engine of Ghostty), ghostty-terminfo and ghostty-shell-integration, installed with this update;
  qt6-shadertools is optional, for your own shaders.
- In Settings › Appearance, the group that makes Omarchy's themes follow Light and Dark is now called Other Terminals and Developer Apps:
  Grassfield's Terminal follows by itself.

Grassfield Connect, off until you turn it on (owner decisions Q-131 to Q-139, ADR-0103):

- Settings › Connect. Pair an Android phone, a tablet or another computer over
  your own network, without an account or a cloud: its notifications show here, files and links come to Downloads and to the browser, each controls
  the other's music, its battery is shown and it can be made to ring. **Off by default**, nothing of it runs: turning it on installs KDE Connect and opens the
  firewall to private networks only, with an administrator's password; turning it off closes the firewall again. Both devices show the
  same code before they are paired, and each device has its own permissions; what would control this computer stays closed. Files, links and the
  clipboard pass only while the computer is unlocked.
- A message of the phone shows under its own app's name, "on “Pixel”", and is **answered in its notification** when the app on the
  phone takes an answer (WhatsApp, Messenger, an SMS app); dismissed here, it is dismissed there. The same field serves an application
  of this computer that offers it.
- The clipboard is shared both ways if you say so after pairing: never a password manager's copy, never while the session is locked.
- Files › Share sends files and folders to a paired device; a transfer shows in the menu bar with its progress and Stop.
- Quick Settings shows the paired devices, their battery, Make It Ring, Send Clipboard and Send Files….
- **Calls**: a phone connected in Bluetooth, Android or iPhone, shows its calls in the menu bar with Decline and Answer. Answered here, the sound comes to
  this computer, with Mute, a keypad and the choice of the output; answered on the phone, it stays there and can be moved here. What was playing
  pauses. Each phone can be switched off in Settings › Connect.
- **Between two Grassfield computers**: Continue on “Studio”, in the Window menu, offers the folder of Files, the document of the Viewer (at its page) or what plays to
  the other computer, where one click opens it. Resume Its Session…, in Quick Settings, lists what is open there by desktop; what you choose opens
  here, each thing on the desktop of the same name, and the documents are copied. Each computer says whether the other may ask, and that is off until you say so.
- **The notifications of an iPhone, with no app on it**: Settings › Connect › Add iPhone… shows this computer to it over Bluetooth and says what to do there. They
  show under their own app's name with the iPhone's own buttons. Off until you add an iPhone.
- **The messages of an iPhone**, SMS and iMessage: read and answered in Messages, and answered in their notification. Off until you allow them here and on the iPhone; meanwhile other devices see this computer as a
  hands-free kit, which an iPhone asks for. A group is read here and answered on the iPhone. An iPhone lets nobody else answer WhatsApp or Messenger: their notification opens WhatsApp Web, on the conversation when its
  number is known, or Messenger's page.
- **The files of an Android phone** in the sidebar of Files: a click opens them over your network, with its card, and Eject closes them.
- **Messages**, a new app: the SMS of an Android phone and the messages of an iPhone, read and answered here, with the names of its contacts. The phone keeps them. Off until you allow it; it shows in Apps and
  Search while Connect is on.
- **One mouse and one keyboard for two Grassfield computers**: push the pointer past the edge of the screen, and it goes to the other computer with the keyboard. Super+Shift+Esc
  brings it back. The KDE Connect app of a phone can be this computer's trackpad and keyboard. Both are off until you say so, and stop while the computer is locked.
- **Add Phone…** shows the way in three pictures: a QR code that opens KDE Connect in Google Play, F-Droid or the App Store, then what to do on the phone, which shows there as soon as it is found. Add iPhone… has its pictures too.

Search does more, on this computer and with no model (docs/specs/search.md, docs/specs/command-palette.md):

- The menus of the application in front: type “word wrap” or “export”, its commands are listed with their place and shortcut, and Return chooses
  one. Nothing of them is kept. The menu bar keeps the application's menus while Search is open.
- A sentence finds a file: “the quote of last week”, “the lease that says ten-year warranty”, “photos from yesterday”, in English and in French.
  A last row says how the sentence was read; Return on it opens Files with the same filters, each one to change. In Files, Contents in a search of
  the whole home folder reads its text files too, the nearest first, 10 seconds at most.
- A state by its name: Dark Appearance, “volume 40”, “Files left”, whatever window is in front. Undo puts back what the last command set and leaves alone
  what you changed since; Keep as a Command… gives it a name of yours, which runs it again.
- A command can have a keyboard shortcut of yours, a kept one too: Tab on it, Keyboard Shortcut…, then press the keys. The key runs it without Search.
- “Why is it slow?” measures the computer for two seconds and says what slows it down, with each measure and its limit.
- Dictation fills the field and never runs a result: only your own Return does, even when Voxtype presses Return after each sentence.
- In a session that is not in English, Settings › Keyboard says when the speech model understands English only, and sets Voxtype to your language once the
  model knows it.
- Esc on a filter chip leaves the chips and keeps what you typed; Esc in the clipboard's preview closes the preview first.

Ask your own model, with Ollama on this computer (without it, none of these rows shows; Settings › Search › Ask turns them off and chooses the model).
A row says what it sends and where, it is never selected for you, and nothing leaves the computer:

- Ask puts what you typed to the model and shows its answer beside the results as it is written, with Stop, Copy and Paste.
- Say, with a model that passed our test (Qwen 3.5 4B did; Settings says whether yours does): “work mode: dark, Calm, Files on the left” becomes a list
  of actions. You see it, Return runs it, Undo All takes it back.
- Summarize, improve, translate or explain a copied text, shown whole first; a copied password is never read. Explain says in words why the computer
  is slow. Ask about a part of the screen that you draw around, or about a file that was found (a PDF,
  a Word or OpenDocument text, a plain text): the answer names its passages and their page. A small model can be wrong: check the passage under it.

Ask Claude or Codex, with the Claude Code or the Codex and the account you already have. Each is off until you turn it on in Settings › Search:

- A row of its own says “Sent to Anthropic, with Claude” or “Sent to OpenAI, with Codex”. It sends what you typed when you choose it, and nothing else of
  the computer; Settings says which account is used and what the program adds by itself.
- The program gets no tool, no file and no command of your computer. Codex answers all at once, at the end.
- Settings says it when Claude Code or Codex was installed with mise or asdf, which Search can't start, and what to do.
- Fixed: Settings › Search showed neither your models nor these services unless Search had just been used.

Your own agent, such as Claude Code or Codex, can use this desktop, off until you turn it on in Settings › Privacy & Security › Agents, which gives the
line to paste for each agent:

- It reads the appearance, the volume, Calm, Night Light and whether Wi-Fi is on. What it reads goes to whoever runs its model. It never gets a network's
  name, a window's title, a file or the screen.
- It can also set the appearance, the sound, the media, Calm, Night Light and the place of a window, and list which apps have one: Grassfield asks you
  first, once or until the agent ends, and In Progress then shows it with Stop.

Your own window layouts, everyday tools and tools to present (ADR-0079):

- New: your own window layouts (ADR-0079, lot 8). The Layout Editor draws zones on the display itself, up to eight in a layout:
  split a zone, merge two, move a divider, all from the pointer or the keyboard. It opens from the layout menu of a window's
  zoom button, the Window menu, Search and Settings › Windows. Your layouts come first wherever layouts are offered. Each desktop has
  an active layout: Super+Ctrl+O arranges its windows in it, Super+Ctrl+P goes to the next one. While you drag a window, hold Shift to
  see that layout's zones and drop the window in one, or in two neighbours at once; or rest it under the menu bar to bring down a
  strip of layouts and drop it in any of their zones. Both can be turned off in Settings › Windows. When a display comes back, on the
  same port or another one, its desktops return to it and their tiled windows take their places again.
- New: everyday tools, built in (ADR-0079, lot 9). Quick Settings has Stay Awake: the displays stay on and the session does not lock
  by itself for 30 minutes, 1 hour, 2 hours or until you turn it off; the menu bar shows it while it is on, and it ends on a lock
  or at a low battery warning. In Search's Clipboard view, Paste As pastes a copied text on one line, in upper or lower case, as
  Markdown or as indented JSON. Settings › Displays sets the contrast and the input source of an external display that answers for them.
  In Files, Used By, in Show Card, names the apps that hold an item open. Screen Capture can freeze the screen first, with a magnifier to choose to the pixel;
  Pick Colour copies the colour under the pointer, and Ruler measures what is on the screen.
- New: window tools (ADR-0079, lot 10). Keep on Top, in the Window menu and the menu of a window's zoom button, keeps a window above
  the others of its desktop, but never above a full-screen one. Live Miniature, in the same menus, is a small floating picture of a
  window, or of a part of it, that follows it: drag it anywhere, change its size with the wheel, click it to bring the window forward. Up
  to three at once; none for a window hidden from captures, and none while the session is locked. Mise en place saves the apps on
  your desktops with the place of each window, under a name, and opens them again from Search or the Overview: the windows already
  open go back to their places, the missing apps start. It keeps no title, document or address, and opens nothing at login.
- New: tools to present and to teach (ADR-0079, lot 11). Shake the pointer, or press Super+Alt+0, and a ring closes on it. Show Clicks
  opens a ring at each click, in a recording or all the time. Both are in Settings › Accessibility › Display. Draw on Screen, from the
  capture toolbar or Search, puts a pen, an arrow, a rectangle and a highlighter over the screen, live or frozen; Esc erases it all, and
  nothing is saved unless you capture the screen.
- New: your own keyboard (ADR-0079, lot 12). In Settings › Keyboard, press the keys you want for a shortcut: the sheet hears them itself.
  The captures' keys can be changed too, and Lock Screen, Stop an App and the end of a recording always keep their own. Swap Caps Lock with Ctrl or Esc, and
  Alt with Super; the pane names your Compose key and shows how to type é, œ or ñ with it. The list of Super+/
  shows the shortcuts of the app in front beside Grassfield's.

A backup of your files:

- Backups (owner decision Q-129, ADR-0104). Grassfield saves your home folder every hour, once you have chosen where: a
  folder, an external disk, a folder shared by Windows or a network drive, Nextcloud or another WebDAV server, a cloud you have
  set up in rclone, or a server (S3 or SFTP). Backups are encrypted before they leave this computer; the key stays in
  the Vault, and a recovery sheet, which Grassfield asks you to save first, opens them on any other computer. Kept: every hour
  of the last day, then a week of days, five weeks and twelve months, or everything until the space runs out. Everything works without a connection from a folder or a
  disk. Grassfield now depends on restic, installed with this update; shared folders, WebDAV and clouds also need rclone, which
  Settings offers to install. Set them up in Settings › General › Backups, which also
  restores the whole home folder, in a new folder or in place.
- System Snapshots… in Settings › General › Updates, and in Backups (owner decision Q-130, ADR-0105). The snapshots Omarchy keeps of the system,
  with an administrator's password: see them, make one, and restart from one where the computer starts with systemd-boot (with
  Limine, choose it in the start-up menu). While the computer runs from a snapshot, both pages say so and open Omarchy's own
  restore. Snapshots hold none of your files and are not a backup.
- Previous Versions… in Files, on a file, a folder or the folder shown. The dates of the backups are dashes on the horizon
  line; the version comes back beside the current one, or in its place with the current one in the Trash first. A file deleted
  from a folder is found in that folder's previous versions.

Files and Glance, after their audit (docs/testing/files-audit-2026-12-25.md, ADR-0082 to ADR-0092):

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
- New, Files: the progress window counts the items done, beside what goes where, and its report says in a few words why each item stayed.
- Fixed, Files: the question about an item that fails said "Nothing was copied" after others had been.
- Fixed, Files: a turned picture that is no longer there does not keep Undo from the changes made before it.
- Fixed, Files: a list sorted by something that has no column shows it in the place of Kind only while it is; the folder keeps its own columns.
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

Fixed: the default button of the shell's alerts (Log Out, Empty Trash, a notice) has the keyboard, so that Return presses it; Settings ›
General › Software Update asks the running shell to check, as it was meant to; the menu bar no longer drops the date before other items; the
single Dock follows the display in use; notifications lead to their window; widgets keep their place when the display changes; the zoom
follows the keyboard; Settings opens with half as much to read; the apps of GTK 4 start several times faster on a slow computer; a capsule
of In Progress at the right edge of the menu bar is drawn at a fractional scale; French says one word for one thing, in every app. 470
findings in all.

Requests that were open when the audits ended:

- The mark of Grassfield is new: “Horizon”, two hills above a line, in the menu bar, About, Software Update and the boot screen (#98).
- Fixed: on a computer installed with Omarchy 4.6.3, the installation of Grassfield stopped on its last step, the start screen. Omarchy draws that
  screen itself there: it is left as it is.
- Fixed: on Qt 6.11 the administrator password sheet and the other secret sheets load. Their Details disclosure set two screen-reader
  properties that Qt added in 6.12, which stopped the whole sheet, so every authorization was refused there (#129).
- Memos: the first memo of a new computer opens tall enough for its picture and its words together (#104).
- The menu bar has one margin, 12 px, at both ends (#119).
- Emoji & Characters also inserts in foot and Chromium when the clipboard helper cannot run: the emoji is pasted with Ctrl+V, never with
  Shift+Insert (#114).
- In the Overview and in Plateaus a window keeps its corners under its title bar, and a translucent window no longer shows a darker strip
  there (#109).
- A secondary click on the line that separates the Dock's tiles opens the Dock's own menu: hide it automatically, choose its edge, open
  its settings on that display (#95).
- In Apps, an app's menu also shows its program in Files, and the Menu key or Shift+F10 opens it on a search's first answer too (#100).
- Picking a window to capture shows a camera of Grassfield's own as the pointer, in the person's pointer colours and size; the toolbar keeps
  the arrow, and a display to capture shows the crosshair (#110).
- Settings › Mouse has Middle-click paste, on by default. Off, the middle button no longer pastes the last selected text in any app (#115).
- **A window launched from the Dock grows out of its tile**, with the compositor plugin; any other new window fades in at its size, and
  under Reduce Motion every one does (decision Q-54, ADR-0078, #132).
- **System Stats, an option of the menu bar** (Settings › Menu Bar, off at first): the processor's load as a small graph with its figure. A click
  shows the processor, an NVIDIA graphics card, the memory, the network and the disks, each with its graph, then the busiest processes, sorted
  by the column you choose, and a button to Activity. Nothing is read while it is off (ADR-0106, #125).
- **Agent Usage, an option of the menu bar** (Settings › Menu Bar, off at first): the limits, the balance and the spend of your AI coding
  subscriptions, from Omarchy's agents. The gauge gets an exclamation when a limit is nearly out; a click lists the subscriptions, each with
  a button that opens its agent. Each service is asked for its limits only while the item is on, never while the session is locked (ADR-0106, #116).

Your data and your rights (ADR-0109):

- What Grassfield sends, to whom, and what it keeps on your computer is written in one page, in English and French: `PRIVACY.md`, and Settings › Privacy &
  Security › What Grassfield Sends and Keeps.
- Album covers from the Internet can be turned off, on the same page of Settings.
- The words of a notification that comes from your phone are no longer written to the disk: after the next login the Feed shows the app and the
  phone only. What an earlier version had written is taken out at the first login.
- The logo may be redistributed, unmodified, with Grassfield (`TRADEMARKS.md`). Each package now carries the text of every licence it needs, and
  `THIRD_PARTY.md` names every file adapted from Omarchy.

Security and privacy (three rounds of an independent review; every point of high, medium and low severity is repaired): SECURITY.md and
docs/specs/security.md say what holds now.

Thank you to euxarist, whose requests are in this version: #95, #100, #101 and #110 to #134.

## 1.0.0-rc15 (release candidate, 2026-12-25)

The usage audit of 24 December (docs/testing/ui-audit-2026-12-24.md, owner decisions Q-61 to Q-65 and Q-83). What changes under your hands first:

- **Changed keys** (ADR-0098). Super with a letter is the command of the app in front, for every letter: Super+S saves, Super+N, T, F, P,
  O and R do what the app's own menu says. Super+Q quits the app. Ctrl+← and Ctrl+→ move by word again and Ctrl+1 to 9 go to the apps:
  desktops are on **Super+Alt+← and →** and **Super+Ctrl+1 to 9** (Settings › Keyboard › Change Desktop with Ctrl gives the former keys
  back). Alt+Tab goes by last use; tiling is on Super+Ctrl+G, the Feed on Super+Ctrl+H.
- **Super+/** opens the list of every shortcut, with a search; it is in the Grassfield menu too.
- A text file opens in a graphical editor by default; the terminal editor stays in Open With.
- Reduce Transparency is fully opaque.
- On battery, a laptop sleeps after 15 minutes without input; never on mains.

Nothing you do is lost:

- The Feed: a card names its app and a click opens it, even a card of the past; a bell before the clock says something came and went
  unseen; Undo (Ctrl+Z) brings back what Clear All took away; the same alert repeated is one banner.
- The desktop: Ctrl+Z, or the first row of its menu, takes back a rename, a Move to Trash, a new folder, a copy, a link or an archive.
- Files: when a name is taken, Keep Both is the default; the progress window outlives the last window, with its questions and its
  errors; an archive can be stopped; several pictures open in one Viewer; a refused name stays in the field; F5 reloads.
- Memos: a deleted memo's text goes to the Trash. Activity says what Stop loses, and opens on the apps.
- Named desktops keep their name with nothing on them, and at the next login. A hidden window comes back to its own desktop.
- When the session cannot be locked, a notice says so and repairs it in one click (it was silent).

Finding and going:

- Search and Settings share one vocabulary: accents, hyphens and one wrong letter no longer matter, synonyms work, and an action that
  turns something off is never the first answer. An open app comes forward instead of opening twice.
- A window opened from the desktop has the keyboard at once, and so has an open window that takes the file in a tab.
- The notices about updates and the compositor extension, and the key names of the desktop's menu, are in your language.
- Networks: a captive portal opens its sign-in page; hidden and 802.1X networks have their form; disconnecting is a button.
- Displays can be turned off or show what another one shows.
- The Store checks only what a setup runs, offers Update Then Install, and says why a search is empty. Updates support Omarchy 4.6.3.

What you see:

- Soft window shadows with no flat band; the default hills without a crease; the Dock's horizon line always readable; no band on the lock
  screen; the Overview keeps every title bar's background and covers a full-screen window.
- Every text has its context menu; a menu taller than its window scrolls; every Quick Settings toggle has its name; the menu bar's Desktop
  menu does something.
- Settings' segmented choices keep their selection; sidebars fit the names, at every text size; the focus ring is whole.
- **Sanaga and Notes wear Grassfield's look**: the window capsule, the font, the symbols, and their menus in the menu bar.

Security (an independent review of these changes, no critical or high finding; its five points and the three of its counter-review are fixed):

- A laptop undocked with its lid closed always asks for the lock, even while Hyprland does not answer; the lid of Apple Silicon, Chromebook
  and Snapdragon laptops asks for it too.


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
