# ADR-0097: Keys that are the person's own: shortcuts, sticky keys, input methods

Status: Accepted (2026-12-26, by the lead's delegation, to be confirmed by the owner; built, not published yet) · Number: ADR-0083 until 26 December 2026 · Date: 2026-12-25 · Decider: owner (the second audit of 1.0.0-rc15, A2a-30, A8-18 and A12-01), design by the Settings
lot · Related: ADR-0002 (the bindings), ADR-0007 (the plugin's events), ADR-0031 (the files Settings writes for the session), ADR-0045
(Omarchy's capabilities), ADR-0098 · Touches `config/hypr/grassfield/`, the compositor plugin, the shell's bar and Settings

## Context

Three things a person could not do with their keyboard, though the session had nearly all it takes: change a shortcut (the list was
read-only, and the way was to write Lua), type a shortcut with one finger ("Sticky Keys: not available yet", while xkb's latches do
it), and write Japanese, Chinese or Korean (Omarchy installs the engines and runs fcitx5; Grassfield offered only keyboard layouts of
those names, which write no kanji, and Omarchy's own switch and sign belong to its shell, which does not run here).

## Decision

1. **One's own shortcuts: `shortcuts.lua`,** beside `keyboard.lua`, written by Settings > Keyboard > Keyboard Shortcuts. One line for each
   shortcut that is not Grassfield's any more: the action, the keys it had, the keys it has (none: switched off).
   `config/hypr/grassfield/shortcuts.lua` reads it as text; nothing in it can run, and only keys can come from it. `bind()` of
   `bindings.lua` and `forwarding.lua` ask it for each bind. A line acts only when both the action and its first keys are a bind's, so
   a line of another version changes nothing. A key given to an action is that action's alone, over the ones of the application in
   front and over any new default. The same rules are in `ui/Grassfield/Ui/OwnShortcuts.js`, which writes the file and gives the list in
   Settings, from the binds the compositor really has (`hyprctl binds -j`); the shell's sheet (Super+/) and menus show the keys as they
   are.
   - The keys are ticked (Super, Ctrl, Alt, Shift) and the last one typed alone. Hyprland takes most shortcuts before an application sees
     them, so one that is in use could not be read; a key map that would hold them back could stay stuck if Settings ended; and ticking
     is what a person who types with one finger can do.
   - Super, or Ctrl and Alt together, or a function key. A conflict is said before anything is written; the action that had the keys is
     left without, visibly. Copy, Paste and the other commands of the applications, the switchers and the Desktops' numbers keep theirs.
2. **Sticky Keys: an xkb option of Grassfield,** `grassfield:sticky_keys`, in an extension folder of xkeyboard-config
   (`/usr/share/xkeyboard-config.d/grassfield`, read by libxkbcommon 1.13 after whatever rules are in use, Omarchy's in `/etc/xkb`
   included). It changes what the modifier keys do by what they type, so it is the same on every layout, AltGr included.
   `sticky_keys` in `keyboard.lua` has `input.lua` add it to the options in use, only where the definition is installed. The compositor
   plugin says which keys hold (`keys-held`, FR63; it reads the modifiers, never a key), and the menu bar shows them, with a lock on
   those that stay. Slow Keys and Bounce Keys need a filter in the compositor and are still said to be missing.
3. **Input methods: Omarchy's, beside the layouts.** The + of Input Sources offers its five (`omarchy-setup-input`, in Omarchy's terminal,
   since it installs packages). fcitx5's own profile says which ones there are: the shell and Settings read it, `bindings.lua` too, to
   bind Ctrl+Space even with one layout. The keys and the Input menu go through the layouts, then the methods. Which one is on comes
   from Omarchy's reader of fcitx5 (`default/input-methods/indicator.py`), started only while there is a method: fcitx5 sends no signal
   for it. Settings takes one out through fcitx5's controller, two exact calls (`isInputMethodCall`).

## Consequences

- A session without any of the three runs nothing more than before: no process, no option, no event.
- Undo: delete `shortcuts.lua` (or Put All Back); switch Sticky Keys off; Remove in Input Sources (the packages stay installed).
- Super+I, which Omarchy's command names at its end, is the application's here (ADR-0098): the sheet says Ctrl+Space before the terminal opens.
- A new action of Grassfield can be changed as soon as its description is in a group of `Bindings.js`; one bound without `bind()`, or whose
  keys must stay, goes in `OwnShortcuts.FIXED`.
