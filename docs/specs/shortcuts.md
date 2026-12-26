# Keyboard shortcuts spec · shell-engineer · 1.0

## Purpose
One place that says how a key of the session is chosen, on any keyboard, and what the person is told of it. The actions themselves
belong to their modules (`tiling.md`, `stages.md`, `switcher.md`, `osd.md`…); the words are ADR-0098 (Super is the command key of the
applications, Super with Ctrl is the shell's) and the owner's decisions Q-83 and Q-61.

## Functional requirements
1. **KS1 A sign follows the keyboard.** A shortcut named by a sign (`-`, `=`, `+`, `/`, `,`, `[`, `]`) is on the key that carries the sign,
   with Shift where the keyboard needs it: Super+/ is Super+Shift+: on a French keyboard, Super+Shift+7 on a German one. `=` and `+` are one shortcut
   (zoom in): where neither is a key of its own, + is taken with Shift. The keypad's + and − zoom too.
2. **KS2 A place follows the hand.** The digit keys, the tiling quarters (U I J K, and L beside them) and the key above Tab are bound by
   their place, so they are the same keys on every layout. The digit is where the layout has it (0 is beside 1 on a Hungarian keyboard).
3. **KS3 One key does one thing.** Where a sign and a place meet on one key, the sign has it. The digit is then typed as everywhere on that
   keyboard, with Shift: on a French keyboard the sixth digit key is `-`, so Super+- zooms out and Super+Shift+6 is the sixth tab. Where
   another shortcut's letter is on one of the quarters' keys (BÉPO, Dvorak), the five go by the letters U, I, J, K and L.
4. **KS4 Back and Forward** are Super+[ and Super+] where these are keys of their own; else the two keys right of P (^ and $ in French), of L
   (ö and ä in German, whose + is right of P) or the first free pair.
5. **KS5 The application receives what the person means**: the digit, with Shift where the layout types digits so (Ctrl with the key
   alone would be Ctrl+é, which Qt and GTK do not take for Ctrl+2), or the keypad's digit on a layout that types it neither way. Chromium
   and the applications built on it read the place and refuse the Shift: they get the key alone (`CHROMIUM` in `forwarding.lua`, by class).
6. **KS6 Two layouts.** The shortcuts follow the layout in use, the one the menu bar names, while every layout types Latin letters
   (`input.resolve_binds_by_sym`). With a layout of another script among them, the first layout decides, always a Latin one.
7. **KS7 A letter the layout does not have** (Q on an Esperanto keyboard) goes by its place on a US keyboard.
8. **KS8 Super alone**, pressed and let go within half a second with nothing else, opens Apps; not over a full-screen window. Settings ›
   Keyboard turns it off (`super_alone = "off"`), and Sticky Keys does too: Super let go waits there for the next key, which Apps would take.
9. **KS9 The keys learnt elsewhere.** Alt+F4 closes the window, Ctrl+Alt+Delete opens "Stop an App", Super+F1 shows the shortcuts, and so does F1 on the
   desktop and in Grassfield's own windows (in any other window F1 is that application's help). Settings › Keyboard › "Shortcuts as on Windows"
   (`windows_keys = true`, off as shipped) adds Super+L (lock), D (desktop), E (Files), I (Settings), P (Settings › Displays), V (clipboard history),
   Shift+S (capture) and Super with the arrows (left, right, fill, back to the size before); Ctrl keeps the application's commands.
10. **KS10 The hardware keys.** Volume, brightness and keyboard light as in `osd.md`; Play, Pause, Next and Previous act on the player the bar shows,
    under the lock too; the microphone's key turns it off or on and says so (`osd.md` O11); the keyboard light's and the trackpad's
    keys run Omarchy's commands. **The trackpad off** (audit of 2026-12-25, A11-41): its key, Settings › Trackpad and
    Search do the same thing, by Omarchy's `omarchy-device-touchpad`; the shell follows the file that command keeps and says the change on the
    screen (`osd.md`, O13). Nobody is left without a pointer (`shell/services/Touchpad.qml`): when the last mouse goes, and when a session
    starts without one, the trackpad comes back; Settings turns it off only while something else moves the pointer; off by its key or
    by Search with no mouse, the same key or Search brings it back. **The power button** asks: Sleep (the default), Restart, Shut Down or Cancel. Nothing counts down and nothing
    happens without a choice; a second press takes the question away; under the lock the button puts the computer to sleep. (Omarchy
    has logind leave the button to the session: without this it did nothing but the long press, which cuts the power.)
11. **KS11 The Desktops** are numbered as the row shows them, on the display in use: Super+Ctrl+2 goes to "Desktop 2", whatever Hyprland calls it
    (ADR-0070). Past the last Desktop, by its number or by Super+Alt+Right, there is one new Desktop, never a second empty one, as with the
    three-finger swipe. With Shift the window goes along. While the shell restarts, Hyprland's own numbers do.
12. **KS12 The list** (Super+/, and Settings › Keyboard › Keyboard Shortcuts…) shows what the compositor really has (`hyprctl binds -j`), named by the
    keys of the keyboard in use: every action once with its keys, the numbered ones as one row (Super+Ctrl+1…9), nothing that is not
    bound (dictation without Voxtype, the input sources with one layout). An application's own letters are not listed: the sheet says it in one sentence.
    The Help sheet takes the keys of its pages from the same answer (`shell/platform/SessionKeys.qml`), and so do Back and Forward in an
    application's menu in the menu bar: its own Ctrl+[ needs AltGr on many keyboards, and Alt+Left is the word before in this session.
    Super with the two keys right of P (^ and $ on a French one) goes back and forward.
13. **KS13 A held key** repeats after half a second (Omarchy ships a quarter: a slow or shaking hand doubled letters); Settings and the
    person's own `input.lua` change it. Hyprland takes at most 2000 ms, and so do the file and Settings.
14. **KS14 A slow start** loses no shortcut. Hyprland 0.57 stops a configuration that takes more than 1.5 s to read and goes on with what it read; the
    shortcuts come late in it. `config/hypr/grassfield/whole.lua`, loaded first, sees it once the reading has ended and has it read again
    (everything is in memory by then), twice at most in a row; a reading that came to its end starts the count again (`tests/shell/config_whole.sh`).
15. **KS15 The person's own shortcuts** (ADR-0097, `config/hypr/grassfield/shortcuts.lua`) are applied to the keys KS1 to KS7 chose for the keyboard in
    use, not before: a change is known by the action and the key it has there (on a French keyboard Super+Shift+: for the list of shortcuts),
    and `keys.lua` says which names are one key. The other keys of an action (a second layout's, Alt+F4, F1, the keypad's) go with the first
    one. Changing a shortcut never moves another one: the keys are chosen as if nothing had changed, then a key given to an action is
    its alone. What can change is the same list for both sheets: all but the held keys (Super+Tab…), the pointer, the runs of digits, the
    screenshots and the commands of the application in front.

## Interfaces
- `config/hypr/grassfield/keys.lua`: the choice (KS1 to KS7), used by `bindings.lua` and `forwarding.lua`. `keysigns.lua` is generated from
  xkeyboard-config by `scripts/dev/gen-key-signs.py`: the sign of each key, alone and with Shift, on every Latin layout Settings offers. A
  layout that is not in it (the person's own) has the signs Hyprland finds and the places of a US keyboard.
- `keyboard.lua` (`settings.md`, Keyboard): `desktop_keys`, `super_alone`, `windows_keys`, `repeat_rate`, `repeat_delay`, `kb_layout`, `kb_variant`.
- IPC targets the keys call: `security.md`, "IPC surface".

## Tests
`tests/shell/key_layouts.py` presses the session's binds on every layout Settings offers, as Hyprland matches them: one action per press, every
action reachable, the right digit or sign received, two layouts at once. It keeps `tests/unit/data/binds.json`, which the list's tests read
(`tst_settingsstore.qml`, `tst_shortcutlist.qml`). Also `bindings_forward.sh`, `bindings_inprocess.sh`, `session_input.sh`, `tst_shortcuts.qml`,
`tst_windowtiling.qml` (`desktopTarget`), `tst_settingskeyboard.qml`; `config_whole.sh` (KS14);
`own_shortcuts.sh` and `tst_ownshortcuts.qml` (KS15: on French, on two layouts, the two lists alike).

## Known limitations
- Fifteen variants (phonetic alphabets without Q or W, layouts for programmers or for one hand) have no key left for one action; the test names them.
- On a Hungarian, a Turkish and a French Canadian keyboard + or / is Shift with the third or fourth digit key, which takes a screenshot: = zooms in, and Super+F1 shows the list.
- An Electron application whose class is not in `CHROMIUM` receives the digit with Shift on a French keyboard, and may not take it.
