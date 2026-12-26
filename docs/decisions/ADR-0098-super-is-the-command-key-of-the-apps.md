# ADR-0098: Super is the command key of the applications, the Desktops leave Ctrl

Number: ADR-0078 until 26 December 2026 (the notes of 1.0.0-rc15 use that number)

Status: Accepted (owner, 2026-12-24: the recommendations Q-B and Q-C of the audit of 24 December, accepted as a whole) ·
Date: 2026-12-24 · Decider: owner, design by the UI engineer · Amends: ADR-0002 (Keyboard) · Related: ADR-0024 (shortcut
labels), ADR-0036 (tiling keys), ADR-0070 (named desktops), cahier des charges R-7.5, R-7.6 and § 13 (Q-83, Q-61)

## Context

The cahier keeps the Super key as the command key (R-7.6). The session honoured it for five letters only: C, V, X, A and Z
were forwarded to the application as Ctrl chords. Every other letter reached the application with Super held:

- on Hyprland 0.57.2 with Kate, Super+S typed an "s" in the document and saved nothing; Super+T put the window in the tiling
  layout, where it filled the screen;
- Ctrl+1 to Ctrl+9 and Ctrl+Left/Right belonged to the Desktops, while the menus of Files, Memos, Activity, Screenshot, Store and every browser
  advertise them. A menu row that says "Ctrl+2" changed Desktop. Word navigation existed on Alt+arrows, which nobody who comes
  from another desktop finds;
- Super+Q and Super+W did the same thing;
- nothing showed the shortcuts outside Settings.

## Decision

1. **Super with a letter is a command of the application in front.** `forwarding.lua` sends the Ctrl chord for every letter, alone
   and with Shift, except the letters of the window: Q (quit), W (close), M (minimize), H (hide). Also the comma (the
   application's settings), minus, equal and 0 (its zoom), beside the digits and arrows that were there. In a terminal, only what the terminal
   itself offers goes through, as Ctrl+Shift (copy, paste, new window, new tab, find); the other letters do nothing there, so
   Super+S never stops the output and Super+R never opens a history search by accident.
2. **Super with Ctrl is the shell.** Tiling was there already, with the clipboard history, the lock and the emoji panel. The Feed moves
   from Super+N to **Super+Ctrl+H** (its history), the floating or tiling switch from Super+T to **Super+Ctrl+G**.
3. **The Desktops leave Ctrl.** Super+Alt+Left/Right goes to the previous or next Desktop, Super+Ctrl+1 to 9 to the n-th; with
   Shift the window goes along. Ctrl+Left/Right and Ctrl+1 to 9 stay with the applications, so what a menu advertises is true. The
   habit is one switch away: Settings › Keyboard › "Change Desktop with Ctrl" (`desktop_keys = "control"` in `keyboard.lua`)
   gives those keys back to the Desktops, in addition to the new ones. Ctrl+Up stays the Overview; Files' Enclosing Folder is reached with Super+Up.
4. **Super+Q quits**: every window of the application is asked to close, as the app menu's Quit; Super+W closes one window.
5. **Alt+Tab goes by last use**: one press returns to the window used just before; held, each Tab goes further. The order is read once per hold.
6. **Super+/ shows the shortcuts**, also in the Grassfield menu: one searchable list by group, read from the bindings files themselves
   (`Grassfield.Ui/ShortcutList`, shared with Settings › Keyboard), so it cannot name a key that does something else.

**Amendment (2026-12-25, audit A3-03 to A3-08, A3-18, A3-21, A7-17, A13-03).** "By keycode, so they work on every layout" and "by their symbol,
so they are the same on every layout" were each true and together false: on a French keyboard the sixth digit key is "-", and both ran. A sign now wins
over a place, a sign that needs Shift is bound with it, and the application receives the digit as the keyboard types it (`docs/specs/shortcuts.md`,
KS1 to KS7; `keys.lua`, `keysigns.lua`). The list of shortcuts reads the compositor (`hyprctl binds -j`), not the files (it could not see the binds
made by a loop, and showed some that were not there). Super alone opens Apps, and one switch gives the keys learnt on Windows (KS8, KS9).

## Consequences

- Browsers get their tab keys (Ctrl+1 to 9) and every editor its word keys. A person who changes Desktop with Ctrl+arrows turns the
  switch on once; the release notes say it first.
- An application that uses Super itself no longer receives those chords: Memos printed with Super+P and now listens to Ctrl+P. Files' own
  Super+Ctrl chords (N, A, T, S, 0) are left free.
- `Super+T` no longer tiles: the tiling popover (Super+Ctrl+L), the Window menu and Super+Ctrl+G do.

## Evidence

`tests/shell/bindings_forward.sh` (every chord, in an application, in a terminal and with the switch on), `tests/shell/bindings_inprocess.sh`,
`tests/unit/tst_shortcutlist.qml`, `tests/unit/tst_settingskeyboard.qml`; on screen: the audit of 24 December's journeys replayed
(`docs/testing/ui-audit-2026-12-24.md`).
