# Terminal spec · apps-engineer · owner decision Q-60 (2026-12-25)
Decision record: `docs/decisions/ADR-0102-terminal.md`. The app is "Terminal" in English and French; internal names
`apps/terminal`, `grassfield-terminal`, `org.grassfield.Terminal`. Its engine is Ghostty's library `libghostty-vt`; Ghostty is
named in `THIRD_PARTY.md` and in this file, never in the interface (R-4.8.5, `docs/design-system.md` section 13).

Words of the interface: window, tab (« onglet »), pane (« volet »: one part of a split tab), command, prompt (« invite »),
"drop-down terminal" (« terminal déroulant »).

## Requirements
| # | Requirement | Status |
|---|---|---|
| **Window** | | |
| TM1 | The window has the capsule, the unified toolbar (52) and an opaque ground (`colors.windowBackground`; R-5.2.1). Title: the name the person gave the tab, else what the program calls itself, else the command that runs, else the folder's name; the folder is the subtitle. The toolbar holds New Tab (until there are tabs, whose strip has it), Split Right, Split Down and Find; in a narrow window the open Find field takes their room. No line along the top (Q-44) | built, `tst_terminalwindow.qml` |
| TM2 | Tabs: a strip in the form of Files' (`terminal.tab*`), shown from two tabs on; drag to reorder, onto another window to move there, out of the window to make one of its own; middle click or × closes; its menu and the command palette rename it. A tab says its title, a counter for a bell it has not shown yet, and its command's progress as the horizon line at its foot with its percentage; a window with one tab shows that progress in its toolbar | built, `tst_terminallogic.qml`, `tst_terminalwindow.qml`; the drag with a real pointer on Xvfb |
| TM3 | Panes: a tab splits right or down as often as its size allows; each pane is a program of its own. Move between panes by direction, drag or keys to resize, equalize, zoom one pane over the tab and back; meanwhile a button of the toolbar, in the place of the two Split buttons, shows all the panes again. The pane with the keyboard has the full cursor; the others a hollow cursor and a shade of `colors.fill` at `terminal.veilOpacity` over an unchanged text, which keeps its contrast (never the shade alone, R-8.4) | built, `tst_terminallogic.qml`, `tst_terminalwindow.qml`, `tst_view.cpp` |
| TM4 | Closing asks only when a program other than the shell runs in what would close: it names it. That is the program in front, else the first one put aside (Ctrl+Z) or in the background (`&`): a process group of the shell's session that is stopped, or that still has the terminal as its input, output or error. A prompt's helper, which has let go of the terminal or left its session, is none. The program that a pane was opened for (`-e`: an editor opened from Files, Omarchy's update) is asked about too, unless it only shows something and loses nothing: the short list `SHOW_ONLY` of `ui/Grassfield/Ui/TerminalJobs.js`. A pane whose program has ended asks nothing. Return never stops what runs (Cancel is the default). Log Out, Restart and Shut Down name the commands of the open windows themselves (`ConfirmDialog.qml`), by the same file: the Terminal does not ask again then | built, `tst_terminaljobs.qml`, `tst_terminalwindow.qml`, `tst_session.cpp` (bash; zsh and fish not verified) |
| TM5 | Drop-down terminal: Super+Alt+Return shows it under the menu bar of the display in use, on the desktop in use, 80 % of the free width and the height of the settings; the same keys hide it, and its panes keep running. Open but without the keyboard, the keys bring it to the display and the desktop in use. It hides when another window takes the keyboard if that is chosen. No rule pins or raises it (ADR-0051 D-6). It is not among the windows brought back. Known limit: a command in the hidden drop-down terminal is not named by Log Out | built, `tst_terminalwindow.qml`, `terminal_rules.sh`; its place under a running Hyprland not verified |
| TM6 | Windows come back: the end of the session, a crash or a lost compositor leave the windows, tabs, panes, folders and sizes to reopen at the next launch; a window that a person closes, Quit included, does not come back. Log Out, Restart and Shut Down close every window too, and that is no person closing it: the app sees the lock of `grassfield-session-end` and keeps what was open when it began. A window whose return brought the app down twice stays away. The text of the panes comes back, under a line that says so, only with "Bring back the text too" (off); it is then written every minute and at the end of the session (the last 20,000 rows are read for it). The folder written for a pane is the one its shell reported, or its process's, with no look at the disk; the disk is asked when a pane opens there, for 2 s at most and for all the panes to bring back at once, and a folder that does not answer (a server that is gone) opens the home folder (stability audit ST-A04) | built, `tst_app.cpp`, `tst_terminalwindow.qml`, `terminal_ends.sh` |
| **Text** | | |
| TM7 | The grid: 24-bit colours, bold, italic, faint, the five underlines with their colour, overline, strikethrough, blink (steady under Reduce Motion), reverse, invisible; ligatures; emoji and double-width characters; combining marks; borders that meet (box, block, Braille, Powerline drawn on the cell's pixels) at every size and scale. Hebrew and Arabic keep the order of the cells, each letter in its own | built, `tst_draw.cpp`, `tst_view.cpp` (software and OpenGL) |
| TM8 | The session's monospaced font by default, at the size of the settings; Bigger, Smaller and Actual Size act on the pane; Text Size (accessibility) multiplies | built, `tst_terminalwindow.qml` |
| TM9 | Images in Kitty's graphics protocol, with their place, cropping, layers, Unicode placeholders and removal; sent in the sequence (not by a file or a shared memory, TM33); at most 1024 places drawn at once | built, `tst_view.cpp` |
| TM10 | Cursor: block, bar, underline; the program's own choice wins; blinking off by default and under Reduce Motion, and for ten seconds after the last key only | built, `tst_draw.cpp`, `tst_view.cpp` |
| TM11 | The sixteen colours (`terminal.lightAnsi`, `terminal.darkAnsi`) follow the appearance by themselves; two colours chosen by name read at 4.5:1 at least on one another, those given by value only under Increase Contrast, which raises the faint text too; a theme file in Ghostty's format can replace them (light and dark each); programs that ask are told of light and dark | built, `test_contrast_tokens.py`, `tst_draw.cpp`, `tst_session.cpp`, `tst_app.cpp` |
| **Keyboard and mouse** | | |
| TM12 | Every key as the program asked for it: legacy, `modifyOtherKeys`, Kitty's keyboard protocol with releases; dead keys, Compose and input methods with their text shown at the cursor | built, `tst_input.cpp`, `tst_view.cpp`; input methods on a real seat not verified |
| TM13 | Mouse reports for programs that ask, in every format; Shift gives the mouse back to the selection; the wheel moves the history, or the program's own view on the alternate screen; smooth scrolling keeps its fractions | built, `tst_input.cpp`, `tst_view.cpp`; a touchpad not verified |
| TM14 | Selection: drag, by word, by line, rectangle with Alt, extended with Shift+click or Shift+arrows, scrolls at the edges; the middle button pastes it. Copy keeps soft-wrapped lines whole; Copy with Colours adds the styled form | built, `tst_view.cpp`, `tst_session.cpp` |
| TM15 | Drop: files become paths quoted by the rules of the shell in front (sh, bash, zsh, fish, Elvish, Nushell), text is pasted under TM22's rule; the pane wears the drop ring. The files of another app are asked of the documents portal, without waiting for it (`apps/droppedfiles.h`, `docs/specs/files.md`): its key is never pasted in place of a path, and a drop that names nothing says so | built, `tst_app.cpp` |
| TM16 | Links (OSC 8 and addresses in the text): Ctrl shows them underlined with their real address; Ctrl+click opens; the pane's menu says the address above Open Link. The end of the host is never what is cut, and a name put before the host is left out. By the keyboard, Open Link… and Copy Link… of the command palette list the addresses in the view, the most recent first, each as it would be opened; Return takes one | built, `tst_input.cpp`, `tst_view.cpp`, `tst_terminalwindow.qml` |
| **Finding and doing** | | |
| TM17 | Find: the toolbar's field searches the whole history and selects the most recent match at once, says "1 of 3"; Return goes to older ones, Shift+Return to newer ones, Esc ends and gives the keyboard back. Case does not count, with or without accents: « été » finds « ÉTÉ » | built, `tst_session.cpp`, `tst_terminalwindow.qml` |
| TM18 | Command palette: every action that can be done now, by its name with its keys; typing narrows; Return runs | built, `tst_terminallogic.qml`, `tst_terminalwindow.qml` |
| TM19 | With the shell's marks: Previous Prompt, Next Prompt, Select Command Output (of the command at the top of the view, else of the last one); Clear removes the history too | built, `tst_session.cpp` |
| TM20 | A command longer than 10 s that ends while its pane is not looked at says so in a notification with its name and result; its progress shows on the tab, on the Dock's tile and in In Progress (ADR-0074) | built, `tst_app.cpp`, `tst_terminalwindow.qml`; the Dock's tile and the capsule not seen in a session |
| TM21 | Bell: the counter on the tab and the Dock's attention; the sound only if chosen, never during Calm (Q-28, Q-38) | built, `tst_session.cpp`, `tst_terminalwindow.qml`; the sound not heard |
| **Safety** (ADR-0102 section 7) | | |
| TM22 | A paste that could run by itself shows its text in an alert first; Cancel is the default. What was pasted is brought into view, as what is typed | built, `tst_session.cpp`, `tst_terminalwindow.qml` |
| TM23 | A program may write the clipboard from the pane that has the keyboard, up to 1 MiB; it may read it only if the setting lets it ask, with an alert each time, whose Allow follows the rule of a question that comes by itself (`AnswerGuard`: `docs/specs/system-dialogs.md`, common rule 3) | built, `tst_session.cpp`, `tst_terminalwindow.qml` |
| TM24 | Links: only `http`, `https`, `mailto` open; `file` is shown in Files; anything else is copied, not opened | built, `tst_input.cpp`, `tst_app.cpp` |
| TM34 | While a program reads a line that it does not show (a password), the input method is told that it is one and what is being composed is not drawn | built, `tst_view.cpp`; an input method on a real seat not verified |
| TM25 | No command over the session bus; a launch with a command has its own process and exits with that command's status | built, `tst_launch.cpp`, `tst_app.cpp` |
| TM33 | What a program prints costs a bounded time and memory: one command read off the screen each time the engine is held, at most 1 MiB of answers waiting for a program that does not read them, and nothing left unread goes to the program that Run Again starts. It can name no file and no shared memory for an image. A PNG is measured before it is decoded: one whose pixels a screen could not keep (256 MiB) is not decoded (ST-A08). Every pane is one process, so the panes share what they may keep (stability audit ST-A07): 1 GiB of history and 512 MiB of images a screen, divided equally between the panes open (at most 512 MiB and 256 MiB a pane, as before, and never under 32 MiB each); a pane whose share goes down loses its oldest history first | built, `tst_session.cpp` |
| **Settings** | | |
| TM26 | A settings window (Ctrl+, or File › Settings…): text, colours, cursor, history, behaviour, drop-down terminal, shader, keys. Every change shows at once. Fonts, themes and commands are chosen by typing. Every action's keys can be changed, removed and restored; keys that another action has are said, and pressing them again takes them from it | built, `tst_app.cpp`, `tst_terminallogic.qml`, `tst_terminalwindow.qml` |
| TM27 | A shader file (GLSL, the Shadertoy form Ghostty takes: `mainImage`, at most 1 MiB) can filter the panes; off by default; read again when the file changes; it moves only while the pane has the keyboard, never under Reduce Motion; needs `qt6-shadertools` and the graphics card, and says in words what is missing or the first error | built, `tst_app.cpp`, a run under OpenGL |
| TM28 | Print… (Q-32, ADR-0072): the selection, else the history, in black on white, through the Print portal. At most the last 20,000 lines are printed, and a notice says so when there were more ("Only the last 20,000 lines are printed."); the pages are made on a worker thread (stability audit ST-A07) | built, `tst_app.cpp`; the portal's sheet not verified |
| **System** | | |
| TM29 | The default terminal of the Grassfield session (ADR-0102 section 6): Super+Return, the Dock, Files' Open Terminal Here, Omarchy's launchers; a person's own choice wins | built, `terminal_rules.sh` (with the real `xdg-terminal-exec`), `bundled_apps.sh`, `dock_pinned_migration` |
| TM30 | Global menus File, Edit, View, Panes while the registrar exists; every action has its key without them, or its line in the command palette; so has what the menus of the right button do to a link or a tab | built, `tst_terminalwindow.qml`; the exported menus read over D-Bus, not seen in the menu bar |
| TM35 | Ask José… (Edit, and the command palette; ADR-0123 D-7): about what is selected, else about what the last command said. She runs nothing here: a command she writes is pasted without its last line break (`docs/specs/jose.md` section 7) | built, `tst_terminalwindow.qml`, `tests/shell/jose_apps.sh`; not seen in a session |
| TM31 | Screen readers: the pane is a terminal text, found from its window and named as its title, with its caret and its new lines announced; every control named; the whole app by keyboard | built, `tst_view.cpp` (Speech), the accessibility tree read on a running app; Orca not verified |
| TM32 | A pane whose program cannot start says why in words and offers to try again; a program that a signal ended, or that failed in its first second before any prompt, leaves its text on screen with the reason, until a key closes it (Tab goes to the button that runs it again); so does every program of a pane opened with `--hold`. The others close their pane | built, `tst_session.cpp`, `tst_view.cpp`, `tst_terminalwindow.qml` |

## Keys
Ctrl alone belongs to the program in the pane, and so do Alt+digits and Alt+arrows. The Terminal's own keys are below; every one
can be changed (TM26). Super is the command key (ADR-0098, ADR-0102 section 9): the desktop sends Super+C, V, T, N, F, 1 to 9, =, - and
0 as the keys of the first column, and the other letters and the comma with Super held (`config/hypr/grassfield/forwarding.lua`,
`tests/shell/bindings_forward.sh`). Super+W closes the window and Super+Q quits, from the desktop, after the question of TM4. F1 is the program's.

| Action | Keys | With Super |
|---|---|---|
| New Window | Ctrl+Shift+N | Super+N |
| New Tab | Ctrl+Shift+T | Super+T |
| Close Pane (the tab with the last pane, the window with the last tab) | Ctrl+Shift+W | |
| Quit | Ctrl+Shift+Q | |
| Split Right, Split Down | Ctrl+Shift+O, Ctrl+Shift+E | Super+D, Super+Shift+D |
| Go to the pane on the left, right, above, below | Ctrl+Alt+arrows | |
| Resize the pane | Ctrl+Alt+Shift+arrows | |
| Zoom Pane | Ctrl+Shift+Return | |
| Previous Tab, Next Tab | Ctrl+PageUp, Ctrl+PageDown; Ctrl+Shift+Tab, Ctrl+Tab | |
| Tab 1 to 8, last tab | Ctrl+1 to 8, Ctrl+9 (only while there are tabs to go to) | Super+1 to 9 |
| Move Tab Left, Move Tab Right | Ctrl+Shift+PageUp, Ctrl+Shift+PageDown | |
| Rename Tab…, Move Tab to New Window, Close Tab, Close Other Tabs; Open Link…, Copy Link… | none to begin with: the command palette | |
| Copy, Paste | Ctrl+Shift+C, Ctrl+Shift+V; Ctrl+Insert, Shift+Insert | Super+C, Super+V |
| Select All | Ctrl+Shift+A | Super+A |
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
  refused with an error (asked of the disk for 2 s at most); there is no method that takes a command. A running Terminal that says nothing for 2 s is not waited for (stability audit ST-A03, `apps/secondstart.h`): when it was started less than 20 s ago it is still starting and the launch leaves, its request queued; otherwise the launch shows a notification, "Terminal is not answering" with how to stop it (Stop an App), and ends with status 1. It never opens a second Terminal.
- **Settings**: `terminal.json` beside `grassfield.json` (ADR-0020), version 1, written by the Terminal only, atomically. Unknown
  keys are kept; a value out of range reads as the nearest one, any other bad value as its default; a file that is not version 1
  or not JSON is left untouched and the settings window says so with its place; out of one that cannot be read, Restore Original
  Settings moves it aside (`terminal.json.corrupt-<date>`) and starts from the defaults.
- **State**: `$XDG_STATE_HOME/grassfield/terminal-windows.json`, version 1, 0600: the windows to bring back (TM6).
- **Reads** `grassfield.json` (appearance, accessibility, density, controls side, accent, shortcut style); never writes it.
- **The program in the pane** gets `TERM=xterm-ghostty` (or `xterm-256color` without that entry), `COLORTERM=truecolor`,
  `TERM_PROGRAM=grassfield-terminal`, `TERM_PROGRAM_VERSION`, and the variables of the shell integration scripts; `VTE_VERSION`,
  `WINDOWID` and the launcher's own activation token are removed.
- **Session bus, called**: `org.freedesktop.Notifications.Notify` (TM20, TM21), `org.freedesktop.FileManager1.ShowItems` (TM24),
  systemd's user manager `StartTransientUnit` (the shell's scope), the Print portal (TM28).
- **Window rules** (`tests/shell/terminal_rules.sh`, `client_chrome_rules.sh`): `config/hypr/grassfield/windows.lua` knows the window by
  its toplevel tag `terminal`, and its settings window by `terminal-settings` (whatever their application id, so a launch with
  `--app-id` keeps the Terminal's own chrome);
  `placement.lua` places the drop-down terminal, whose tag is `terminal-dropdown-<percent>` and whose application id is the Terminal's.
- **Shaders** (TM27): `qsb` of the installed Qt, run with an argument list and stopped after 20 s; its results are kept in
  `$XDG_CACHE_HOME/grassfield/terminal-shaders/`, the last 16. Inputs: `iResolution`, `iTime`, `iTimeDelta`, `iFrame`, `iFrameRate`,
  `iMouse` (still), `iDate`, `iChannel0` (the pane), and the cursor and colours that Ghostty adds.

## Tests
- `tests/unit/terminal/tst_*.cpp` (gtest, plain and with the sanitizers; `apps/terminal/build-direct.sh --tests`): command line,
  environment and shell integration (with the real bash, zsh and fish when installed), pseudo-terminal, session, keys, colours,
  glyph atlas, row geometry, links, settings, saved windows, shaders.
- `tests/unit/tst_terminaljobs.qml` (what closing would stop), `tst_terminallogic.qml` (splits, tabs, actions, matching) and `tst_terminalwindow.qml` (tabs, panes, find, command
  palette, alerts, drop-down terminal, windows that come back, settings and menus) with a fake backend.
- `tests/integration/terminal_ends.sh`: the real app without a display: a signal with a program running and with a drop-down terminal,
  the end of the drop-down terminal's last pane.
- `tests/shell/terminal_rules.sh`: the window rules, the drop-down terminal's place (`lua/dropdown_harness.lua`) and the default terminal
  under the real `xdg-terminal-exec`.

## Form
The strip draws Files' tabs again (`apps/files/qml/TabBar.qml`) with its own tokens, because a tab here also carries a progress and a counter:
one strip in `Grassfield.Ui` for both apps is left to a change of its own. Captures: light, dark, French, scale 1.25,
Increase Contrast, Reduce Motion and Reduce Transparency, 1366 wide, from the real app on Xvfb (2026-12-25).

## Cost
Measured on the real app on Xvfb, in a container with four cores and no graphics card (2026-12-25): software rendering, whose own
memory is in these figures. They are no verdict on P1 to P5.

| What | Measured |
|---|---|
| From the launch to the program's first line | 366 to 386 ms (873 ms the first time) |
| `cat` of 60 MiB of plain text | 64 MiB/s |
| CPU with one idle window, 15 s | under 0.1 % |
| Memory (PSS), one window | 172 MiB |
| Memory (PSS), four windows in the one process | 273 MiB |

## NOT VERIFIED
- Everything that needs a running Hyprland or a real GPU: the drop-down terminal's place, the tag rules, forwarded keys, the
  clipboard with a real seat, gates P1, P2, P3.
- Orca reading a pane.
- Quoted paths in Elvish and Nushell (written from their documentation; sh, bash, zsh and fish are run by `tst_app.cpp`).

## Known limits
- Find: the library's search folds the letters A to Z and no other. A word with one or two other letters is looked for in every mixture of
  their cases; with three or more, as it is typed, in lower case, in capitals, and with a capital at its start or at each word's. A word
  with such letters is chosen once the whole history was read (0.3 s for 12,000 lines full of them, against 5 ms, on a virtual machine).
  Accents count: « ete » does not find « été ».
- A program that a shell's start-up file puts in the background, with the terminal still as its input or output, is asked about at each
  close, as one that the person put there: nothing tells them apart.
- A program that runs in the hidden drop-down terminal is not asked about at Log Out: a hidden window is not among those that
  `grassfield-session-end` waits for.
- Omarchy's own commands to log out or restart do not take that lock: the windows they close count as closed by the person.
- The library takes more than its share of time for a file with tens of thousands of image places (measured: 4.5 s for 32,000 with
  1.1.0): the window waits meanwhile.
