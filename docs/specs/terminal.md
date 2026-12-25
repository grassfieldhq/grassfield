# Terminal spec · apps-engineer · owner decision Q-60 (2026-12-25)
Decision record: `docs/decisions/ADR-0078-terminal.md`. The app is "Terminal" in English and French; internal names
`apps/terminal`, `grassfield-terminal`, `org.grassfield.Terminal`. Its engine is Ghostty's library `libghostty-vt`; Ghostty is
named in `THIRD_PARTY.md` and in this file, never in the interface (R-4.8.5, `docs/design-system.md` section 13).

Words of the interface: window, tab (« onglet »), pane (« volet »: one part of a split tab), command, prompt (« invite »),
"drop-down terminal" (« terminal déroulant »).

## Requirements
| # | Requirement | Status |
|---|---|---|
| **Window** | | |
| TM1 | The window has the capsule, the unified toolbar (52) and an opaque ground (`terminal.light.background`, `terminal.dark.background`; R-5.2.1). Title: what the program calls itself, else the command that runs, else the folder's name; the folder is the subtitle. The toolbar holds New Tab, Split, Find. No line along the top (Q-44) | to build |
| TM2 | Tabs: Files' strip (`files.tabHeight`), shown from two tabs on; drag to reorder, middle click or × closes, double click on the strip's empty part opens one. A tab says its title, a counter for a bell it has not shown yet, and its command's progress as the horizon line at its foot | to build |
| TM3 | Panes: a tab splits right or down as often as its size allows; each pane is a program of its own. Move between panes by direction, drag or keys to resize, equalize, zoom one pane over the tab and back. The pane with the keyboard has the full cursor; the others a hollow cursor and a veil (never the veil alone, R-8.4) | to build |
| TM4 | Closing asks only when a program other than the shell runs in what would close: it names it. Return cancels nothing that runs (Close is never the default) | to build |
| TM5 | Drop-down terminal: Super+Alt+Return shows it under the menu bar of the active display, on every desktop, and hides it; its panes keep running. It hides when another window takes the keyboard if that is chosen | to build |
| TM6 | Windows come back: the end of the session, a crash or a lost compositor leave the windows, tabs, panes and folders to reopen at the next launch; closing them does not. The text of the panes comes back only with "Bring back the text too" (off) | to build |
| **Text** | | |
| TM7 | The grid: 24-bit colours, bold, italic, faint, the five underlines with their colour, overline, strikethrough, blink (steady under Reduce Motion), reverse, invisible; ligatures; emoji and double-width characters; combining marks; borders that meet (box, block, Braille, Powerline drawn on the cell's pixels) at every size and scale. Hebrew and Arabic keep the order of the cells | drawing built, `tst_draw.cpp`, `tst_view.cpp` (software and OpenGL) |
| TM8 | The session's monospaced font by default, at the size of the settings; Bigger, Smaller and Actual Size act on the pane; Text Size (accessibility) multiplies | to build |
| TM9 | Images in Kitty's graphics protocol, with their place, cropping, layers, Unicode placeholders and removal | built, `tst_view.cpp` |
| TM10 | Cursor: block, bar, underline; the program's own choice wins; blinking off by default and under Reduce Motion, and for ten seconds after the last key only | to build |
| TM11 | The sixteen colours follow the appearance by themselves; two colours chosen by name read at 4.5:1 at least on one another, those given by value only under Increase Contrast, which raises the faint text too; a theme file in Ghostty's format can replace them (light and dark each); programs that ask are told of light and dark | to build |
| **Keyboard and mouse** | | |
| TM12 | Every key as the program asked for it: legacy, `modifyOtherKeys`, Kitty's keyboard protocol with releases; dead keys, Compose and input methods with their text shown at the cursor | built, `tst_input.cpp`, `tst_view.cpp`; input methods on a real seat not verified |
| TM13 | Mouse reports for programs that ask, in every format; Shift gives the mouse back to the selection; the wheel moves the history, or the program's own view on the alternate screen; smooth scrolling keeps its fractions | built, `tst_input.cpp`, `tst_view.cpp`; a touchpad not verified |
| TM14 | Selection: drag, by word, by line, rectangle with Alt, extended with Shift+click or Shift+arrows, scrolls at the edges; the middle button pastes it. Copy keeps soft-wrapped lines whole; Copy with Colors adds the styled form | to build |
| TM15 | Drop: files become quoted paths, text is pasted under TM22's rule; the pane wears the drop ring | to build |
| TM16 | Links (OSC 8 and addresses in the text): Ctrl shows them underlined with their real address; Ctrl+click opens | to build |
| **Finding and doing** | | |
| TM17 | Find: the toolbar's field searches the whole history, says "3 of 12", Return and Shift+Return move, Esc ends and gives the keyboard back | to build |
| TM18 | Command palette: every action by its name with its keys; typing narrows; Return runs | to build |
| TM19 | With the shell's marks: Previous Prompt, Next Prompt, Select Command Output (of the prompt at hand); Clear removes the history too | to build |
| TM20 | A command longer than 10 s that ends while its pane is not looked at says so in a notification with its name and result; its progress shows on the tab, on the Dock's tile and in In Progress (ADR-0074) | to build |
| TM21 | Bell: the counter on the tab and the Dock's attention; the sound only if chosen, never during Calm (Q-28, Q-38) | to build |
| **Safety** (ADR-0078 section 7) | | |
| TM22 | A paste that could run by itself shows its text in an alert first; Cancel is the default | to build |
| TM23 | A program may write the clipboard from the pane that has the keyboard, up to 1 MiB; it may read it only if the setting lets it ask, with an alert each time | to build |
| TM24 | Links: only `http`, `https`, `mailto` open; `file` is shown in Files; anything else is copied, not opened | to build |
| TM25 | No command over the session bus; a launch with a command has its own process and exits with that command's status | to build |
| **Settings** | | |
| TM26 | A settings window (Ctrl+, or File › Settings…): text, colours, cursor, history, behaviour, drop-down terminal, keys. Every change shows at once. Every action's keys can be changed, removed and restored; a key used twice is said | to build |
| TM27 | A shader file (GLSL, the Shadertoy form Ghostty takes) can filter the panes; off by default; it moves only while the window has the keyboard, never under Reduce Motion; needs `qt6-shadertools`, and says so when it is missing | to build |
| TM28 | Print… (Q-32, ADR-0072): the selection, else the whole history, in black on white | to build |
| **System** | | |
| TM29 | The default terminal of the Grassfield session (ADR-0078 section 6): Super+Return, the Dock, Files' New Terminal at Folder, Omarchy's launchers; a person's own choice wins | to build |
| TM30 | Global menus File, Edit, View, Panes while the registrar exists; every action has its key without them | to build |
| TM31 | Screen readers: the pane is a terminal text with its caret and its new lines announced; every control named; the whole app by keyboard | to build |
| TM32 | A pane whose program cannot start says why in words and offers to try again; a program that a signal ended, or that failed in its first second before any prompt, leaves its text on screen with the reason, until a key closes it; so does every program of a pane opened with `--hold`. The others close their pane | to build |

## Keys
Ctrl alone belongs to the program in the pane, and so do Alt+digits and Alt+arrows. The Terminal's own keys are below; every one
can be changed (TM26). The Super column is the habit of Super as ⌘, where the desktop leaves the key to the app; Super+C, Super+V
and Super+1 to 9 are sent by the desktop as the keys of the first column (`config/hypr/grassfield/forwarding.lua`).

| Action | Keys | With Super |
|---|---|---|
| New Window | Ctrl+Shift+N | |
| New Tab | Ctrl+Shift+T | |
| Close Pane (the tab with the last pane, the window with the last tab) | Ctrl+Shift+W | |
| Quit | Ctrl+Shift+Q | |
| Split Right, Split Down | Ctrl+Shift+O, Ctrl+Shift+E | Super+D, Super+Shift+D |
| Go to the pane on the left, right, above, below | Ctrl+Alt+arrows | |
| Resize the pane | Ctrl+Alt+Shift+arrows | |
| Zoom Pane | Ctrl+Shift+Return | |
| Previous Tab, Next Tab | Ctrl+PageUp, Ctrl+PageDown; Ctrl+Shift+Tab, Ctrl+Tab | |
| Tab 1 to 8, last tab | Ctrl+1 to 8, Ctrl+9 (only while there are tabs to go to) | Super+1 to 9 |
| Move Tab Left, Move Tab Right | Ctrl+Shift+PageUp, Ctrl+Shift+PageDown | |
| Copy, Paste | Ctrl+Shift+C, Ctrl+Shift+V; Ctrl+Insert, Shift+Insert | Super+C, Super+V |
| Select All | Ctrl+Shift+A | |
| Find; Next, Previous match | Ctrl+Shift+F; Ctrl+Shift+G, Ctrl+Shift+H | Super+F; Super+G, Super+Shift+G |
| Command Palette | Ctrl+Shift+P | Super+Shift+P |
| Previous Prompt, Next Prompt | Ctrl+Shift+Up, Ctrl+Shift+Down | |
| Clear | Ctrl+Shift+K | Super+K |
| Scroll a page, to the top, to the bottom | Shift+PageUp, Shift+PageDown, Shift+Home, Shift+End | |
| Bigger, Smaller, Actual Size | Ctrl+=, Ctrl+-, Ctrl+0 | Super+=, Super+-, Super+0 |
| Print… | | Super+P |
| Settings… | Ctrl+, | Super+, |
| Show or hide the drop-down terminal, from anywhere | | Super+Alt+Return |

## Interfaces
- **Command line**: `grassfield-terminal [--working-directory=DIR] [--app-id=ID] [--title=TITLE] [--hold] [--drop-down] [-e COMMAND
  [ARGUMENT…]]`. Everything after `-e` is the command, passed as it is, never through a shell. The desktop entry has the
  `X-TerminalArg…` keys of `xdg-terminal-exec` for each option.
- **Session bus**: `org.grassfield.Terminal` (`.Dev` and a digest in dev or isolated runs), object `/org/grassfield/Terminal`,
  methods `NewWindow(s directory, s token)` and `ToggleDropDown(s token)`. A directory that is not an existing absolute path is
  refused with an error; there is no method that takes a command.
- **Settings**: `terminal.json` beside `grassfield.json` (ADR-0020), version 1, written by the Terminal only, atomically. Unknown
  keys are kept; a value out of range reads as the nearest one, any other bad value as its default; a file that is not version 1
  or not JSON is left untouched and the settings window says so.
- **State**: `$XDG_STATE_HOME/grassfield/terminal-windows.json`, version 1, 0600: the windows to bring back (TM6).
- **Reads** `grassfield.json` (appearance, accessibility, density, controls side, accent, shortcut style); never writes it.
- **The program in the pane** gets `TERM=xterm-ghostty` (or `xterm-256color` without that entry), `COLORTERM=truecolor`,
  `TERM_PROGRAM=grassfield-terminal`, `TERM_PROGRAM_VERSION`, and the variables of the shell integration scripts; `VTE_VERSION`,
  `WINDOWID` and the launcher's own activation token are removed.
- **Session bus, called**: `org.freedesktop.Notifications.Notify` (TM20, TM21), `org.freedesktop.FileManager1.ShowItems` (TM24),
  systemd's user manager `StartTransientUnit` (the shell's scope), the Print portal (TM28).
- **Window rules**: `config/hypr/grassfield/windows.lua` knows the window by its toplevel tag `terminal` (whatever its application id, so a
  launch with `--app-id` keeps the Terminal's own chrome) and the drop-down terminal by `terminal-dropdown`.

## Tests
- `tests/unit/terminal/tst_*.cpp` (gtest, plain and with the sanitizers; `apps/terminal/build-direct.sh --tests`): command line,
  environment and shell integration (with the real bash, zsh and fish when installed), pseudo-terminal, session, keys, colours,
  glyph atlas, row geometry, links, settings, saved windows.
- `tests/unit/tst_terminal*.qml`: tabs, splits, find, command palette, paste alert, settings and menus with a fake backend.

## NOT VERIFIED
- Everything that needs a running Hyprland or a real GPU: the drop-down terminal's place, the tag rules, forwarded keys, the
  clipboard with a real seat, gates P1, P2, P3.
- Orca reading a pane.
