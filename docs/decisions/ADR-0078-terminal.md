# ADR-0078: Grassfield Terminal on libghostty-vt, in foot's place

Status: Accepted · Date: 2026-12-25 · Decider: owner (decision Q-60 of 2026-12-25: « Lance l'App terminal avec toutes tes
suggestions... On va se passer de foot. »), design by the integrator · Related: cahier des charges § 13 (Q-60; also Q-24, Q-32,
Q-38, Q-44, Q-53), R-0.2, R-5.2.1, R-5.4.1, R-7.6, R-8.3 to R-8.6, § 10; ADR-0005 (licences), ADR-0011 (application launches),
ADR-0015 (client chrome), ADR-0019 (run mode), ADR-0020 (persisted files), ADR-0055 (the default Dock), ADR-0072 (printing),
ADR-0074 (In Progress); `docs/specs/terminal.md` · Number: 0078 (the next free number after ADR-0077)

## Context

Grassfield had no terminal of its own: Super+Return, the Dock and Files opened Omarchy's default, foot, a window without the
capsule, the toolbar, the tabs, the menus or the colours of the rest of the desktop. The owner asked whether Grassfield could
have a native terminal with Ghostty's features and the design system's form. The evaluation of 2026-12-24 answered yes, with
one condition: build an app on Ghostty's engine, not a skin on Ghostty. On 2026-12-25 the owner approved the app with all of the
evaluation's suggestions, and decided not to wait for the performance gates before replacing foot.

What was established first (Arch packages of 2026-12-24 in a scratch tree; Ghostty's source at 44d45fd, 2026-12-24):

- **Ghostty's app cannot take Grassfield's form.** Its Linux interface is GTK 4 and libadwaita: a style sheet changes colours, not
  the capsule, the toolbar, the horizon line, the menus in the global menu bar or the keyboard focus rules.
- **Its engine is a library with a stable C interface.** `libghostty-vt` 1.0 (`extra`, MIT) holds the terminal's state, the
  escape-sequence parser, the scrollback, selection, search, the keyboard, mouse, focus and paste encoders, Kitty's keyboard and
  image protocols and a render state that says which rows changed. It has no pseudo-terminal, no drawing, no fonts, no window,
  no settings and no key bindings: those are the application's. Omarchy's stable mirror has 1.0.2, Arch 1.1.0; the prototype
  passed the same 19 checks on both.
- **A Qt Quick renderer on it is fast enough to go on.** The prototype parsed 80 to 156 MiB/s, drew a flood of text at 17.8 ms a
  frame (median, software rendering), used 0.12 % of a core at rest and showed its first frame in 424 ms (median). `cat` of a
  60 MB file ran at 26 to 29 MiB/s against foot's 53. Its memory was about 200 MB (PSS) against foot's 14 MB, of which an empty
  Grassfield window is 106 MB. None of this was measured on a real GPU.
- **The default terminal is a file, not a program.** `xdg-terminal-exec` reads, for each desktop name of `XDG_CURRENT_DESKTOP`
  ("Grassfield:Hyprland"), `<desktop>-xdg-terminals.list` in the configuration directories, then in the data directories under
  `xdg-terminal-exec/`. Omarchy's stock choice is the packaged `hyprland-xdg-terminals.list` (foot); a choice made with
  `omarchy default terminal` is written to `~/.config/xdg-terminals.list`.

## Decision

### 1. An app of the family

Terminal (« Terminal » in French), `apps/terminal`, `grassfield-terminal`, `org.grassfield.Terminal`: Qt 6 Quick on
`Grassfield.Ui`, C++17, in the package `grassfield-desktop`, with the capsule, the unified toolbar, Files' tab strip, the global
menus, the shared alerts and focus rules, its own icon, and French complete. Requirements, keys, files and tests:
`docs/specs/terminal.md`.

### 2. The engine is Ghostty's library, linked and not copied

`libghostty-vt` ≥ 1.0 is linked dynamically from the system's package (soname 1): an engine fix arrives with the system's
updates. What only 1.1 has is looked up at run time, never required. Grassfield copies no Ghostty code. ghostty-qt, another
Qt interface on the same library, has no licence and none of its code or of its text is used.

Ghostty's `ghostty-terminfo` (the `xterm-ghostty` entry) and `ghostty-shell-integration` (the scripts that mark prompts, commands
and folders) are used from their own Arch packages. The bash and zsh scripts are GPL-3.0-or-later: they run in the person's
shell, are never copied into this repository (ADR-0005) and nothing links to them.

### 3. Grassfield draws the text

`TerminalView` is a scene-graph item. The rows of a pane are lists of rectangles, built again only when the engine says that a row
changed, and drawn in two calls: every ground, then every letter, line and border, so that a letter that leaves its cell is never
cut by the next one. One glyph atlas for each font and size is shared by every pane of the process, with a copy in each window's
graphics memory. Shaping is Qt's (HarfBuzz), so ligatures, emoji, Chinese, Japanese and Korean text and combining marks follow the
session's fonts; Hebrew and Arabic keep the order of the cells, as the programs of a terminal expect. Box, block, Braille and
Powerline characters are drawn by the app on the cell's pixels, so borders meet at every size and scale. Qt's own text items are
not used: a node per line of rich text cannot repaint a full screen on time.

### 4. One process for windows, one more for each command

- A launch with no command opens a window in the running Terminal (session bus name `org.grassfield.Terminal`, object
  `/org/grassfield/Terminal`: `NewWindow(directory, token)`, `ToggleDropDown(token)`). The second window costs no new process.
- **No command is ever accepted over the bus.** A launch that names a command (`-e`), an application id, a title or `--hold`
  runs in a process of its own: it inherits its launcher's environment and folder and exits with the command's status, as the
  scripts that start a terminal expect.
- Each shell is moved to a systemd scope of its own: a job that the memory guard kills takes its own shell, not every window.

### 5. The program in a pane

It runs on a pseudo-terminal of its own, with every other descriptor closed, signals at their defaults and the folder of the
pane it was opened from. `TERM` is `xterm-ghostty` where that entry is installed, `xterm-256color` otherwise; `COLORTERM` is
`truecolor`; `TERM_PROGRAM` is `grassfield-terminal`. The shell integration is injected the way each shell loads it (bash, zsh,
fish, Nushell, Elvish) and its `ssh-env` feature gives remote computers a `TERM` they know. Everything between `fork` and `exec`
is prepared before the fork.

### 6. The default terminal, at once

- The package installs `/usr/share/xdg-terminal-exec/grassfield-xdg-terminals.list`, which names `org.grassfield.Terminal.desktop`.
  It comes before Omarchy's list in the Grassfield session and is not read in the Omarchy session. Nothing is written in the
  home folder and nothing of Omarchy's changes (§ 10).
- **A person's own choice wins**: a terminal chosen in Settings › Default Apps or with `omarchy default terminal` is kept.
- Super+Return keeps going through `xdg-terminal-exec`, so it opens whatever the default is. **Super+Alt+Return** shows and hides
  the drop-down terminal, which is always Grassfield's. No rule pins or raises it (ADR-0051 D-6: never on the strength of a name
  that a client chose): the keys bring it to the display and the desktop in use.
- The default Dock holds Terminal where foot was. A Dock that is exactly a former default follows; any other is left alone.
- foot stays installed (Omarchy's), in Apps and among Settings' choices.

### 7. What a program may do through its output

What a program prints is untrusted: it may come from a remote computer or a downloaded file.

| Request | Answer |
|---|---|
| Paste that could run by itself (several lines, or the end-of-paste sequence) into a program that did not ask for bracketed paste | an alert shows the text; Cancel is the default |
| Write the clipboard (OSC 52) | allowed for the pane that has the keyboard, up to 1 MiB; refused in the others |
| Read the clipboard (OSC 52) | refused, unless the person turned on asking; then an alert each time |
| Open a link | only on Ctrl+click or from its menu; `http`, `https` and `mailto` only; a `file` link is shown in Files, never opened; the real address is shown before |
| Notify | as plain text in Terminal's name, at most one every two seconds for a pane, and only while that pane is not looked at |
| Read a file or a shared memory for an image | temporary files made for that purpose; no other path. Shared memory never: it is told by its name alone, reading it removes it, and the name may be another program's |
| Read the window's title back | never answered |

Saving the text of the windows for the next session is off until the person turns it on; the file is private (0600) and holds
whatever the screen held.

### 8. Colours, material and the horizon line

- **An opaque ground.** Highland Mist is the only translucent material (R-5.2.1) and text on a wallpaper cannot hold A2: no
  background opacity setting.
- **Sixteen colours by appearance, from the palette** (`terminal.lightAnsi`, `terminal.darkAnsi`; the ground is every window's, `colors.windowBackground`):
  each passes D1a, and 4.5:1 on its ground except the colours that programs use as a fill, the dark set's black and the light set's two whites. The Terminal follows
  Light, Dark and Auto by itself.
- **Every pair of colours chosen by name reads.** A program that writes « white on blue » leaves the look of both to the terminal:
  when the pair is under 4.5:1, its text is moved towards white or black until it reaches it. Colours a program gives by value are
  its own and are left alone, unless Increase Contrast is on. Borders and other shapes, and a text hidden on purpose (the same
  colour twice), are never moved.
- **A theme file in Ghostty's format** can replace the colours, by the person's choice, one for light and one for dark. Only its
  colours are read.
- **The font is the session's monospaced font**, the one Omarchy's font command sets (JetBrains Mono as shipped), so no font package
  is added; a font and a size can be chosen for the Terminal alone.
- **A command's progress** (OSC 9;4) is the horizon line at the foot of its tab, with its percentage in words, on the Dock's tile
  and in In Progress (Q-53, ADR-0074). Never at the top of the window (Q-44).

### 9. Keys

A terminal's plain Ctrl keys belong to the program in it. The Terminal's own actions take Ctrl+Shift, as Ghostty does on Linux;
the habit of Super as ⌘ is kept where the desktop leaves the key free (Super+F, G, K, D, P, comma, plus, minus, 0). Super+T, W and N
are the desktop's. Every action has a name in the command palette and its keys can be changed.

### 10. Files

`terminal.json` (config: the Terminal's settings and key bindings; the Terminal is its only writer) and `terminal-windows.json`
(state, 0600: the windows to bring back), both versioned from 1 with ADR-0020's rules, whose table has their rows.

### 11. Left out, and said so

The library has no way to do these yet: moving the shell's cursor with a click at the prompt, and Ghostty's full inspector. No
background transparency (section 8), no fork of the library, no Grassfield protocol.

## Options rejected

- **Keep foot and theme it.** No tabs, panes, menus, search bar or accessibility of ours; the owner decided against it.
- **Ship Ghostty.** A second toolkit (GTK 4, libadwaita) and a form that cannot become Grassfield's.
- **The full `libghostty`.** Its embedding interface draws on macOS only and is not a stable interface on Linux.
- **VTE, Konsole's part or QTermWidget.** VTE is GTK. The two others are GPL code whose widgets are not Qt Quick, without Kitty's
  image and keyboard protocols at the level asked for.
- **A parser of our own.** Years of compatibility work that the library already has.
- **Wait for the gates before replacing foot.** This was the evaluation's advice; the owner decided to replace it now.
- **A layer-shell surface for the drop-down terminal.** A new dependency for what a window rule does.

## Consequences

- New run-time packages for `grassfield-desktop`: `libghostty-vt`, `ghostty-terminfo`, `ghostty-shell-integration` (all in `extra`);
  optional: `qt6-shadertools`, only to compile a person's own shader. `THIRD_PARTY.md` has their lines.
- A major version of the library (soname 2) needs a rebuild and a review of this ADR; until then the package's dependency keeps
  the installed one.
- The Terminal costs more memory than foot. One process for every plain window limits it; the cost is written in the spec.
- P1, P2, P3 and P5 are measured on the owner's machine before the public release (Q-60). The figures above are software
  rendering in a container and are no verdict.
- Paste, clipboard, links, notifications and command launching are security-relevant: they get a review of their own before the
  release, beside R12's list.

## NOT VERIFIED

- Any figure on a real GPU, and the Terminal under a running Hyprland: window rules, the drop-down terminal's place, the keys
  forwarded by the compositor, the clipboard with a real seat, screen readers.
- `libghostty-vt` on Omarchy's own mirror beyond the version its database lists.
