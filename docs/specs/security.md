# Security modules spec (lock, polkit, idle) · security-engineer · M2

Design: ADR-0010. Rules: master-prompt R12, §5.9. Gates: §10 L1–L5.

## macOS reference behavior (described in words)
- Lock screen: the wallpaper, sharp (ADR-0040 IQ-W4 A; ASSUMPTION from memory), large clock and date at the top center, user avatar (circle) and name near
  the bottom center, a rounded password field with a return arrow; wrong password → the field shakes.
  "Cancel"/"Switch user" are not shown for a single user.
  Grassfield's look since ADR-0068 lot 6 (Highland Mist, the clock in its own role): "The lock screen's look" below.
- Authorization dialog: since the UI audit of 2026-12-09 (section 10.5) the one form of every alert (Grassfield.Ui's
  AlertFrame: `panel.alertWidth`, `radius.alert`, the panel Mist, a little above the middle by `panel.dialogRaise`, the
  alert's entrance from `motion.alertFrom` in `motion.normal`, a fade under Reduce Motion, its dim on the same entrance).
  What tells it from the secret sheets is its content (R12 / ADR-0035 9-18, amended): the Grassfield lock in the symbol frame
  (the action's own icon, when it has one, on its own at the row's end, no badge), the fixed title "Authentication required",
  the request in plain words, "Enter your password to allow this.", the identity, the password field, Details (the action ID
  and the program, closed until opened), Cancel / Allow (default) as the alert's capsules.

## Functional requirements
1. SEC1 Lock engages via IPC `lock lock`, idle timeout, lid close (`lock lid`, also when logind does not suspend;
   not in clamshell mode), and before sleep (logind delay inhibitor).
2. SEC2 Only PAM success (`omarchy-lock-password`) unlocks; errors/timeouts/crashes/graceful exits stay locked.
3. SEC3 Password cleared from the field and memory after each attempt; field disabled while authenticating.
4. SEC4 Lock surface on every monitor; input never reaches other clients (ext-session-lock).
5. SEC5 Lock screen shows clock, date, avatar (the AccountsService icon, else `~/.face`: the picture Settings › Users sets
   comes first, owner decision of 2026-12-13, ADR-0077; either only as a PNG the shell made from it: security-images.md) and
   name — no notification content, no thumbnails.
6. SEC6 Polkit agent: exactly one; shows message, action ID and the requesting program as far as polkit tells it
   (see "Polkit details"; the identifiers under the sheet's Details since the UI audit of 2026-12-09); Cancel/Esc cancel;
   never auto-approve.
7. SEC7 Idle: dim → lock → displays off on the idle lock screen (DPMS); respects Wayland idle inhibitors.
8. SEC8 Fingerprint only if `/etc/pam.d/omarchy-lock-fingerprint` exists; offered at a pace that never keeps the reader busy
   for nothing, never while the displays are off ("Fingerprint pacing").
9. SEC9 Lock coverage never disappears silently: the shell restarts after any exit while the session runs, Omarchy's
   sleep-lock is skipped only while the shell runs, and a failing sleep inhibitor or watcher is reported to the user
   and retried for as long as the shell runs (GF-030, D-12).
10. SEC10 Dev and test switches (dev hooks, PAM suppression, no inhibitor) exist only in a dev session: one gate,
    `GRASSFIELD_DEV=1` and no `GRASSFIELD_SESSION=1` (SEC-03); IPC test hooks and private state are refused in a real
    session (SEC-04).
11. SEC11 Password-manager windows are hidden from screen sharing and screencopy as in the Omarchy session (SEC-01), and so are the other managers a person can install (`protected-classes.txt`).

## Acceptance criteria (gates)
| Gate | Test | Level |
|---|---|---|
| L1 | lock in nested, `kill -9` the shell → nested stays locked (screenshot), restart shell → lock re-acquired; soft reload with the marker removed or forged → still locked; a foreign locker taking over and releasing the lock → locked again by Grassfield; a graceful exit while locked (SIGTERM, `qs kill`) → still locked (`graceful-exit`, DT-21); nothing typed reaches a window (`tests/security/reload_locked.sh`, bare, outside the sandbox; `just test-security-nested`) | L1, then L2† |
| L2 | `tests/security/l2_wrong_password.sh` (nested, real PAM through the opt-in `GRASSFIELD_DEV_ALLOW_PAM=1`, owner decision D-10): 3 random wrong passwords → each "Incorrect password. Try again." (the session's one sentence for a refused password: the lock, the login screen, the polkit sheet), still locked (Hyprland `LOCK`), field empty, nothing reached the probe window. **Never more than 3 wrong attempts per run, never the right password, Return pressed at most 3 times**; a second run within 15 min is refused (faillock deny=10 shared with sudo) | L1 (owner runs it), then L2† |
| L3 | lock shown before sleep | L2† owner |
| L4 | `tests/security/lock_privacy.sh` (nested): notifications with a marker image and a window filled with the marker colour, then lock and try to open every surface over it → no marker pixel in captures of both outputs (positive control before locking); `screenshare`: a Bitwarden-class window is black in a capture (DT-05) | L1 |
| L5 | owner procedure "L5 polkit (owner, real session)" below: `pkcheck … --allow-user-interaction` (runs nothing as root) → dialog with message, action, icon; Esc/Cancel → exit 3; wrong password → "Incorrect password. Try again.", no approval | L2† owner (a nested shell cannot register an agent) |

## Dev gate (GF-AUDIT-001 SEC-03)
One rule for every dev/test switch of the shell (ADR-0019): `shell/lib/RunMode.js` `dev(GRASSFIELD_DEV, GRASSFIELD_SESSION)`
is true only for `GRASSFIELD_DEV` exactly `1` AND `GRASSFIELD_SESSION` not `1`. How it is read (slice M2, integrator
decision; `shell/services/DevGate.js`, which delegated to it since M1, is gone):
- **the security modules** (`shell/security/**`) import `RunMode.js` by a relative path (`import "../../lib/RunMode.js" as
  RunMode`) and call `RunMode.dev(Quickshell.env("GRASSFIELD_DEV"), Quickshell.env("GRASSFIELD_SESSION"))` themselves;
  they never use the `qs.lib` module or its `Mode` singleton, because a `qs/lib` directory on `QML_IMPORT_PATH` overrides
  any `qs.*` module (M1 review note 5), while a relative import cannot be replaced by any import path; a refused hook
  answers `RunMode.REFUSED`;
- **every other module** asks `qs.lib` `Mode` (`Mode.dev`, `Mode.fixtures`, `Mode.devValue(name)`, `Mode.stateDir`,
  `Mode.refused`), which `shell/lib/Mode.qml` defines from the same `RunMode.js`.

The predicate is unchanged: `tst_devgate` compares the gate with the pre-ADR predicate on 225 pairs of raw values, and
the migration was checked old against new (main's gate, the real modules) in 98 environments. The packaged session config sets
`GRASSFIELD_SESSION=1` (`config/hypr/session.lua`); the nested dev session never does (`scripts/dev/devenv.sh` unsets an
inherited one). A `GRASSFIELD_DEV=1` that leaks into a real session (environment.d, a uwsm env file, an import into the
user manager) therefore changes nothing: no dev hook answers, PAM is not suppressed (the lock can be opened), the sleep
inhibitor is taken, and the lock logs once "GRASSFIELD_DEV=1 ignored in a real session". Users: `Lock.devHooks`
(`lock status|devReload|devPauseOwnershipCheck|devForgeUnlockedAnswer|devLockView`, PAM suppression), `Idle.devHooks`
(`idle status|devSleep|devDisplayOff|devAutoSleep`, the display power-off default, no automatic sleep), `SleepInhibitor.dev` (no inhibitor in dev),
`polkit status`, and, outside the security modules, `Mode.dev` (`VisualFixtures.dev` is exactly `Mode.dev`,
`VisualFixtures.active` exactly `Mode.fixtures`), which every other IPC test hook checks (BarTone, Capabilities,
Widgets). Tests: `tests/security/tst_devgate.qml` (the gate as the security modules import it, 225 pairs against the
pre-ADR predicate), `tests/security/dev_gate.sh` (the real Lock singleton offscreen in five environments, including
`GRASSFIELD_SESSION=1` with a leaked `GRASSFIELD_DEV=1` and `GRASSFIELD_DEV_ALLOW_PAM=1`: every hook `refused`, PAM not
suppressed; `Mode.dev`, `VisualFixtures.dev` and `Widgets.devHooks` agree with the lock's gate in each; mutation: a gate
on `GRASSFIELD_DEV` alone fails it), `tests/security/ipc_inventory.sh` (the exact gates per class and per module kind,
the definitions in `RunMode.js`, `Mode.qml` and `VisualFixtures.qml`, no security module on `qs.lib`, `Mode` or a
non-relative `RunMode`, no `GRASSFIELD_DEV` read outside the gate call; its selftest: look-alike gates, a security
module on `Mode` or a local `RunMode.js`, wrong definitions in `Mode.qml` and `RunMode.js` each fail).
`ipc_inventory.sh` is a lint on the source text, comments and string contents blanked first (re-review of 2b8e13a):
`RunMode` appears only as `RunMode.<function>(...)` or a read of `RunMode.<variable>` (never bare, so no alias, no
`Object.defineProperty`/`assign` on it, no `(RunMode).x`, no spread, never `X.RunMode`; never an assignment, update,
destructuring or for-of target), `RunMode.js` is imported only by QML files and only under the name `RunMode`
(re-reviews of bf9e280 and f03d65a: `import ".../RunMode.js" as RM` then `RM.dev = ...` turned every dev hook on in a
simulated real session), read by Qt's own parsers (`qmldom` syntax trees and `qmlimportscanner`, through
`tests/ci/import_graph.py`), with import paths resolved as the engine resolves them and any `\` or `%` in them refused,
and no qmldir or second file stands in for it, `Mode.qml` or `VisualFixtures.qml`, `Quickshell` is
never written to or passed bare (`target: Quickshell` excepted), `RunMode.js` never rebinds an export or reaches its
own scope indirectly, no module uses `eval`, `Function`, `with`, escaped identifiers, `constructor`, `__proto__`,
`Qt.include` or `Qt.createQmlObject` or declares its own `Mode`/`RunMode`, a hook body that binds a gate name itself
counts as ungated,
a gate call in a security module stands only on a readonly property line or an `if (!...)` line, and Lock.qml's
leaked-value warning line is exempt only when its exact warning follows. It lists the files of shell/ from disk, hidden
ones included, and refuses any hidden path under shell/ or ui/ (re-review of e45bdf3: a glob skipped
`shell/widgets/.Evil.qml`, which a `Loader { source: ".Evil.qml" }` loaded and which turned the dev hooks on);
`tests/ci/import_graph.py` refuses them in the tracked tree and the PKGBUILD refuses them in the package. Its header
lists what it does not see: what a guard protects; a write by a name it does not model; QML outside shell/ (a shell
import that lands there is refused); a directory link under shell/ (none exists). Not done, measured: freezing `RunMode.js` (`Object.freeze(this)`
or non-writable properties in the `.pragma library` file) does not stop a write through an importer's alias, which
changes `RunMode.dev` for every importer (qs 0.3 offscreen, all three variants); the runtime is not tamper-evident, and
code that runs as the user is out of scope (next section).

## Where the shell's code comes from (GF-115, review of 360d6fa)
**Out of scope**, as for Omarchy: processes that run as the user. They can set the session's environment and run code
in it. Examples:
- `LD_PRELOAD`;
- `GTK3_MODULES`, or `GTK_PATH` with `GTK_MODULES`, once the gtk3 platform theme Omarchy's environment selects runs
  `gtk_init`;
- a planted compiled-QML cache (its location follows `XDG_CACHE_HOME`);
- a user drop-in for the unit (`~/.config/systemd/user/grassfield-shell.service.d/`);
- ptrace.

**In scope**: leaked developer search paths and accidental overrides that would replace or disable the shell's QML,
for example a `QML_IMPORT_PATH` left in the session by a development setup, or a stray Quickshell option variable.
macOS loads the lock screen only from the system, so the packaged shell does not take its code locations from the
environment:
- `packaging/systemd/grassfield-shell.service` starts `/usr/bin/qs -n -p /usr/share/grassfield/shell`. Never `-c`,
  which would also search `$XDG_CONFIG_HOME/quickshell` (GF-115).
- `UnsetEnvironment=` clears the following. systemd applies it last, over `Environment=` and the manager's environment:
  - the QML and Qt plugin search paths (`QML_IMPORT_PATH`, `QML2_IMPORT_PATH`, `QML_PLUGIN_PATH`,
    `QML_DISK_CACHE_PATH`, `QT_PLUGIN_PATH`, `QT_QPA_PLATFORM_PLUGIN_PATH`). A `qs/security/lock` directory on
    `QML_IMPORT_PATH` had replaced the whole lock screen.
  - every variable `qs --help` maps to an option (`QS_CONFIG_PATH`, `QS_CONFIG_NAME`, `QS_MANIFEST` today). The
    packaged command line needs none of them, and a stray `QS_MANIFEST` or `QS_CONFIG_NAME` made `qs -n -p` exit 108,
    so the session had no lock and no polkit agent, and the sleep-lock stand-in could not start the shell either.
  - as cheap extensions: `GTK_MODULES`, `GTK3_MODULES`, `GTK_PATH`, `GIO_EXTRA_MODULES` (GSettings loaded native code
    from it in the reviewer's probe of bf9e280), `QT_VULKAN_LIB` and `QSG_RHI_BACKEND` (the Vulkan library override
    matters only with `QSG_RHI_BACKEND=vulkan`; the shell runs on Qt's default backend). The shell needs none of them.
  - The list is not a native-loader boundary: the EGL, GBM, Mesa and Vulkan driver variables (for example
    `__EGL_VENDOR_LIBRARY_DIRS`, `LIBGL_DRIVERS_PATH`, `GBM_BACKENDS_PATH`, `VK_ICD_FILENAMES`, `VK_ADD_LAYER_PATH`)
    and `LD_LIBRARY_PATH` still reach qs, and some GPU setups need them. Whoever can set them already runs code as the
    user (out of scope, above); the list only keeps a leaked developer setting from replacing the shell's QML.
- The same variables made every `qs <subcommand> -p` exit 108, `qs ipc` included (re-review of bf9e280, M1), so a lock
  request could be defeated by the session's environment. Every installed caller of the lock clears them before it
  asks: the lock key and every other shell request of `config/hypr/grassfield/bindings.lua` (`env -u ... qs ipc`),
  the lid (`packaging/bin/grassfield-lid`) and the sleep-lock fallback (`packaging/shims/omarchy-shell`), both with
  `unset`. `tests/security/lock_request_env.sh` sets every option variable `qs --help` lists and checks that each
  caller still sends its request and that qs receives none of them; its control shows that qs's own option parsing
  refuses the request (exit 108) when the variables reach it.
- Nor can a test hook redirect a lock request (follow-up of the re-review of bf9e280). The callers' hooks are ADR-0019
  dev plumbing, honoured only in a dev session (`GRASSFIELD_DEV` exactly `1` and `GRASSFIELD_SESSION` not `1`):
  `GRASSFIELD_LID_LOCK`, `GRASSFIELD_LID_FALLBACK`, `GRASSFIELD_DRM` (a fake connected display skipped the fallback)
  and `GRASSFIELD_LID_PROC` in `grassfield-lid`, `GRASSFIELD_LID_TOOL` in the clamshell stand-in, and
  `GRASSFIELD_SHELL_DIR` in `bindings.lua` and in `packaging/session-bin/hyprland-dialog` (ADR-0035 D-3; checked by
  `tests/shell/hyprland_dialog.sh`), and `GRASSFIELD_SHELL_DIR` and `GRASSFIELD_PICKER_PEER_UNIT` in the screen-sharing
  picker stand-in `packaging/session-bin/hyprland-share-picker` (ADR-0035 D-6; `tests/shell/share_picker.sh`,
  `tests/shell/share_picker_peer.sh`). `config/hypr/session.lua` takes its modules from its own directory and
  the stand-ins from `/usr/lib/grassfield/omarchy-shims`, never from `GRASSFIELD_CONFIG_DIR` or `GRASSFIELD_SHIM_DIR`
  (another config could drop the lock key and the lid lock; another shim directory would hand Omarchy's sleep-lock
  Omarchy's own `omarchy-shell`). `lock_request_env.sh` sets hostile values in a real session (with a leaked
  `GRASSFIELD_DEV=1`, and without any run-mode variable) and checks that the installed shell is asked and no hostile
  command runs; in a dev session each hook is honoured (the controls). Not covered: a session whose own identity
  variables (`WAYLAND_DISPLAY`, `HYPRLAND_INSTANCE_SIGNATURE`, `XDG_RUNTIME_DIR`) are wrong, and `PATH`, which is
  code running as the user; the idle lock's timing comes from the user's own settings (`GRASSFIELD_CONFIG_HOME` is
  always honoured, ADR-0019), which the user may set to never lock.
- Grassfield's QML modules and Qt plugins then come from Qt's built-in locations (`/usr/lib/qt6/qml`,
  `/usr/lib/qt6/plugins`), and nothing is set in their place.
- `scripts/dev/shell-run.sh --unit-env` applies the same list, read from the unit file. Its own `QML_IMPORT_PATH` is
  then only the tree's module roots, standing in for the packaged import path.

Tests:
- **`tests/security/shell_unit_env.sh`** (data layer) checks:
  - the list, with the option variables read from the installed `qs --help`, so a new Quickshell option cannot be
    missed silently;
  - that no packaged drop-in resets it, and that `ExecStart` is the system tree.

  Its selftest fails on 11 mutations, a new option variable included.
- **`tests/security/unit_env_paths.sh`** (offscreen, the real modules) shows that each of these is real in a control
  run and gone once the unit's environment is applied:
  - a hostile `qs/security/lock` on `QML_IMPORT_PATH`, and separately on `QML2_IMPORT_PATH`, replaces the lock;
  - `QS_MANIFEST` stops the packaged command line (exit 108). With the unit's environment, it starts under each
    option variable and under all of them;
  - a native module named by `GTK3_MODULES`, or by `GTK_PATH` with `GTK_MODULES`, is loaded by the gtk3 platform
    theme.

Translations: `ui/i18n/translationloader.h` honours `GRASSFIELD_TRANSLATIONS_DIR` (ADR-0019 dev plumbing) only in a dev
session (the predicate written out until `apps/runmode.h` reaches main). Outside dev, the lock's and the polkit sheet's
strings come only from `/usr/share/grassfield/translations`. `tests/security/translations_dir.sh` checks this with a
hostile catalog: it is read in dev (the control), and ignored in a real session with a leaked `GRASSFIELD_DEV=1`,
without the variables, and for a near-miss value.

Not verified here: a full start of the shell under Omarchy's `QT_QPA_PLATFORMTHEME=gtk3` with the new list needs a
display. Offscreen, gtk3 exits 1 for lack of one, with or without the list.

## IPC surface (GF-AUDIT-001 SEC-04)
Quickshell's `IpcHandler` functions can be called by any process of the user (`qs ipc`, socket under
`$XDG_RUNTIME_DIR`; Flatpak sandboxes cannot reach it). Classes: **action** = called by Grassfield's own bindings,
gestures, screen corners or session helpers (`config/hypr/grassfield/bindings.lua`, `shell/desktop/HotCornerActions.js`,
`packaging/bin`, `packaging/shims`, `packaging/session-bin`) or by a Grassfield app through `apps/runmode.h`
`shellIpcArgs()` (`apps/*/src`), available in a real session, never returns private state;
**dev** = test hook, refused outside a dev session (the dev rule: the relative `RunMode.dev` call in the security modules,
`Mode.dev` or `VisualFixtures.dev` elsewhere; void functions do nothing, others answer `refused`); **fixtures** = dev
session AND `GRASSFIELD_VISUAL_FIXTURES=1` (`Mode.fixtures`, `VisualFixtures.active`). No function unlocks, runs a command, opens a URL, reads notification content or
approves polkit, except `update check`, which starts Grassfield's own update checker (ADR-0033 d: a one-shot child
of the shell, as the user, read-only towards pacman) and returns nothing it found. `tests/security/ipc_inventory.sh` fails when a function is missing from this table or the table names
one that does not exist, when an action has no real-session caller or is gated, and when a dev or fixtures function
does not check its gate.

`agent open` runs nothing either, but it opens a way to run something: the shell then connects to the socket of the program that asked, and
answers a closed list of tools there (`docs/specs/act.md`, ADR-0094 D-6; **dedicated review R12 required**). It answers `off` until the person turns
agents on in Settings. What changes something there waits for the person's answer to the shell's own request (section 4 of that file), and no IPC
function gives that answer in a real session.

<!-- ipc-inventory:begin -->
| Target | Functions | Class | Caller, or why it is gated |
|---|---|---|---|
| lock | lock | action | on the security instance (ADR-0041 S2, `qs ipc -p /usr/share/grassfield/shell/security.qml`): SUPER+CTRL+Q, Omarchy's sleep lock through the stand-in (`packaging/shims/omarchy-shell lock lock`), and the UI's requests (Grassfield menu, screen corner, Search) through `shell/services/LockClient.js`. Only ever locks |
| lock | changeUser | action | on the security instance: the Grassfield menu's "Change User…" through `shell/services/LockClient.js` (ADR-0096, amendment 1). Locks as `lock`, answers as it does, and once the compositor holds the lock asks for a login screen on another console, as the lock's own button. Never opens anything of this session |
| lock | lid | action | on the security instance: lid switch: `config/hypr/grassfield/system.lua` → `/usr/lib/grassfield/grassfield-lid closed` (D-4). Only ever locks; `docked` in clamshell mode |
| lock | state | action | on the security instance: `packaging/bin/grassfield-security-status`. `unlocked` or `locked` only (ADR-0010 S3; `locking` answers `locked`), never private state; read-only. The UI reads the published state file instead ("Lock state across processes") |
| lock | status, devReload, devPauseOwnershipCheck, devForgeUnlockedAnswer, devLockView | dev | `reload_locked.sh`, `l2_wrong_password.sh`; the pause widens the foreign-release window |
| idle | inhibit | action | on the security instance: the UI's lease of the applications' org.freedesktop.ScreenSaver inhibitors, which the menu bridge serves to the UI, and of Stay Awake (ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake") (`shell/services/LockClient.js`: 150 s, renewed every 60 s while one is held, 0 ends it; the security side bounds it at 150 s, `IdleModel.inhibitLeaseMs`). Only ever keeps the idle dim and lock off for one lease, as an application's own Wayland idle inhibitor does; a manual lock, the lid and the lock before sleep are unaffected; a UI that crashed cannot keep it on |
| idle | playing | action | on the security instance: the UI's lease while a player plays (MPRIS, `Media.playing`; the same 150 s, renewed every 60 s, 0 ends it, the same bound). Only ever keeps the computer from going to sleep by itself for one lease: the dim, the idle lock, the display-off lock and the displays' power-off never read it |

| idle | status, devSleep, devDisplayOff, devAutoSleep | dev | on the security instance: `reload_locked.sh`, `lock_privacy.sh`; `devAutoSleep` shortens the automatic sleep delay (the dev session never suspends) |
| saver | status, devDelay, devShow | dev | the screen saver's nested checks (ADR-0032): `devDelay` arms it after a test's delay, `devShow` shows it at once (refused while locked); off in a dev session otherwise |
| polkit | status | dev | on the security instance since ADR-0041 S3: registration state (the journal has it in a real session) |
| secrets | state | dev | on the security instance since ADR-0041 S3: the secret sheets' state (ADR-0035 D-9, step 9b): the bridge connection, the name's state, counts of the shown, held, waiting and lingering requests; never a requester or a text (`tests/security/secret_bridge.sh`) |
| safemode | status, devSet, devPress | dev | on the security instance since ADR-0041 S4: `status` returns what the safe-mode notice decides from (the looks in a row, confirmed, on screen, made, the lock and sheet inputs, the action under way and the last one that did not finish; no private state); `devSet` fakes the looks of the UI's unit (a dev session never asks systemd or reads the owner's flag); `devPress` presses Try Again or Log Out through the notice's own refusals, the actions themselves suppressed in a dev session (`tests/security/safe_mode_nested.sh`). Try Again and Log Out have no IPC function in a real session: the notice's buttons only |
| search | toggle | action | SUPER+SPACE |
| search | clipboard | action | SUPER+CTRL+V (Search in its Clipboard view, ADR-0034; again closes it; refused while locked through `show()`) |
| search | run | action | the keys the person gave a command of Search (`config/hypr/grassfield/bindings.lua`, from `shortcuts.lua`; ADR-0097, amendment of 2026-12-27; **dedicated review R12 required**). It runs a command of the catalogue by its id, as its row in Search does, and only one that has a line in the person's `shortcuts.lua`; refused while locked and under a password sheet, except a request to lock (whose key asks the security process and not this target); never a script. Any local program can call it for those commands, as it could write that file |
| search | open, close, query, status | dev | `status` returns what the user types; `query`/`open` inject a query |
| search | filter | fixtures | visual tests |
| search | detail | fixtures | visual tests: opens the detail view (command palette P11) on a level given as JSON; a text to read and copy, nothing runs from it |
| search | localModels | action | Settings > José (`apps/settings/src/backend.cpp` `askShellForModels`): the names and sizes of the models Ollama has on this computer, and which of them Say is offered with, read-only; any local program can read them from Ollama itself. It starts a look, never a question |
| search | askServices | action | Settings > José (`apps/settings/src/backend.cpp` `askShellForServices`): for each service a question can be sent to, whether it is the one that answers, whether the person's agent for it can be asked, and the account that agent says; any local program can ask the agent the same. It asks the agent how it is only when the service is chosen, and never sends a question. It answers under the lock too, and builds Search, without its window, when it is not there: nothing of it is shown |
| search | addItem, updateItem, removeItem, importFile, importResult | action | the Settings app's Links and Text Replacements panes (command palette E1b; ADR-0067 D-8; their callers land with E2 and E3, until then `tests/security/ipc_inventory.sh` lists them as pending). Any process of the user can call them, as it could write `commands.json` itself; **nothing they accept is executable**. `commands.json` (`$XDG_CONFIG_HOME/grassfield/`) has one writer, `shell/search/CommandStore.qml`, which runs every request through `CommandsFile.js`, the validator the file reader uses (a request is accepted exactly when a file holding it would be). `addItem(json)`/`updateItem(json)`: `{"list", "item"}`, the list one of `links`, `replacements`, `aiCommands` (key bindings, quick keys and favorites are not reachable over IPC), at most 64 KiB, plain JSON (no duplicate key, no integer beyond 2^53), the link allowlist of D-7 (http, https, mailto without attachment fields, local paths, `file:` with an empty or localhost host); `removeItem(id)`: a `link.`, `text.` or `ai.` id; `importFile(path)`: an absolute path, read by `shell/services/read-import.sh` (never a symbolic link in the last part of the path, a FIFO, a directory, a device, a file of another user or a file over 256 KiB; the open is checked against the path; five seconds at most; nothing is run), the content validated as a `commands.json`, only the links, replacements and AI commands whose id is new are added (what is there wins; bindings in the file are ignored); `importResult()`: the outcome of the last import (`{ok, added, skipped, ignored}` or a reason), no content. Every function answers JSON, `{"ok": true}` or `{"ok": false, "reason"}`, and answers `locked` and changes nothing while the session is locked (`SessionState.refuses`: while `SessionState.locked`, confirmed or not), `loading` before the first read, `file-invalid` while the file on disk fails validation (it is never overwritten: the store serves the last good content until the person has it kept aside, `keepAside()`, which renames it to `commands.json.invalid-<time>` and writes the last good content as a new file), `changed-on-disk` when the file was edited outside while a write ran (the write lands over the edit; the store then writes a valid edit back as the file exactly as the person saved it, or keeps an invalid one in `commands.json.invalid-<time>`; the caller asks again), `busy` with `retryAfterMs` past the rate limit (a token bucket, 10 calls at once then 5 a second, and a duty cycle: each call keeps the next away for nine times the main-thread time it took; measured with a loop of calls on a file at the 256 KiB cap, the store's work was 10.5 to 11.3 % of the shell's main thread and the event loop kept 75 of 80 beats, so the claim is about one tenth, not nothing), a lone surrogate in any string or key is refused (`surrogate`), a write that does not end is killed after 10 s (`write-timeout`), an import that finishes reading after the session locked commits nothing (`locked`), and `not-ready` from the early handler of `shell/shell.qml` before the surface exists. The file is written atomically, 0600 in a 0700 directory, through `write-private.sh` |
| deferred | release, releaseSurface, status | dev | `tests/shell/deferred_early.sh` (ADR-0056 amendments 1 and 2): with `GRASSFIELD_DEFER_HOLD=1` the on-demand surfaces stay unbuilt until `release`; `status` lists what is pending, built (`live`) and wanted |
| clipboard | status | dev | returns the clipboard history's items: titles and excerpts are what the user copied (ADR-0034); a real session's helper is reached by no IPC function |
| emoji | toggle | action | SUPER+CTRL+SPACE (Emoji & Characters, ADR-0045 OC-3; docs/specs/clipboard.md ES-1): opens the panel at the pointer (it asks Hyprland where the pointer is, `hyprctl cursorpos -j`, read only) or closes it; refused while locked through `SessionState.refuses`. It inserts nothing: only a choice in the panel does, into the window that was active when it opened |
| jose | press, release, toggle | action | SUPER+SHIFT+SPACE (ADR-0123 D-5, `docs/specs/jose.md` section 6). `press` opens José's panel, reads the selected text once and, held, opens the microphone of the person's own dictation tool when Dictation is on; `release` ends that. Nothing is sent to a model by any of them, nothing is answered to the caller, and all of them are refused while locked |
| jose | about, selected | action | Ask José… in Files, Preview, Terminal and Memos (ADR-0123 D-7, `docs/specs/jose.md` section 7; `apps/shellcall.h`). `about PATH` opens José's panel and has the confined reader read that file; `selected` opens it with the primary selection. An absolute path without a control character, or nothing. Nothing is sent to a model, nothing is answered to the caller, and both are refused while locked |
| jose | beside | action | a button of the capsule that Memos, Messages and Viewer show beside a selection (ADR-0127 D-7, `docs/specs/jose.md` section 13; `apps/shellcall.h`): `explain`, `translate`, `correct` or `soften`, and nothing else. **It asks**: the primary selection goes to the model of this computer at once, and the answer shows on the screen; to a service, only once it was shown whole and Send was pressed. Any program of the person's can call it, and learns nothing: nothing is answered. Not over a password manager; refused while locked, under a password sheet, and while something is asked already. What waits in José's panel stays |
| jose | kept, forget | action | Settings > José (`apps/settings/src/backend.cpp` `askShellForKept`): what the person told José to keep, as JSON, and one line forgotten by its number, or all of them. Any program of the person's can read them so, as it can read the file itself (`$stateDir/jose-kept.json`, 0600, not encrypted; the page says so), or take them away. Under the lock both answer `locked`, and do nothing |
| emoji | status | dev | the panel's state, counts and the last insertion's outcome (how many recents, whether a glyph waits: it tells what the user inserted) |
| page | continueOn | action | SUPER+CTRL+B (docs/specs/connect.md CN-25): asks the browser in front for its page's address and sends it to a paired device that may have files. Refused while locked. It answers nothing: neither the address nor the device. Another process of the user that calls it makes the page in front leave for a device the person paired, as the key would |
| page | status | dev | how the last sending ended, without its address |
| anr | report | action | `packaging/session-bin/hyprland-dialog`, the stand-in Hyprland runs as its "not responding" dialog (ADR-0035 D-3). Only marks an app in Force Quit and its Dock menu ("(Not Responding)"); kills nothing, answers `ok` or `refused` (the reason goes to the journal only); refuses another compositor's report, a pid of 1 or below, and a window two processes share |
| anr | status | dev | returns the marked apps' window titles |
| activity | quit | action | Activity Monitor's Quit of a process that owns windows (`apps/activity/src/actions.cpp`, through `shellIpcArgs()`; ADR-0038 AM52, AM61): closes the windows whose client is that pid, as the Dock's Quit (an xdg close: the app may ask to save); answers `ok`, `no-windows` (the app then sends SIGTERM itself) or `refused` (a pid of 1 or below); never kills, reads no title; a shell reaches its own compositor's windows only (a nested session's, the nested ones) |
| agent | open | action | `packaging/bin/grassfield-mcp`, which the person's own agent runs (ADR-0094 D-6). Answers `off` (the switch in Settings, off by default; asked first), `locked`, `refused` (an id or a socket not of the program's form: a 128-bit hex id, a 128-bit hex name in `$XDG_RUNTIME_DIR/grassfield/agent/`), `busy` (eight are open) or `accepted`; accepted, the shell connects to that socket only |
| agent | status | dev | returns the open channels and the name each program gave itself (`tests/shell/agent_link.sh`) |
| agent | tools | dev | returns the shell's list of tools and the values each takes, to compare with the program's (`tests/shell/agent_link.sh`) |
| agent | asked | dev | returns the request on the screen: the tool, the name the program gave itself and the title |
| agent | answer | dev | answers the request in the person's place, or presses Stop: **refused in a real session**, where only the person answers (ADR-0094 D-5) |
| picker | request | action | `packaging/session-bin/hyprland-share-picker`, the stand-in xdph runs as its screen-sharing picker (ADR-0035 D-6). Answers `accepted`, `busy` (one picker at a time, and none while a sheet that asks for a password has the keyboard), `locked` (refused while the session is locked, owner decision Q15) or `refused` (an id or socket not of the stand-in's form: a 128-bit hex id, a 128-bit hex name in `$XDG_RUNTIME_DIR/grassfield/picker/`); accepted, the shell connects to that socket only, shows the panel once the stand-in's window list has come, and answers one choice or a cancel there. The stand-in checks the answer again before xdph reads it (a listed window, a display Hyprland lists). The answer gives the app a token for its choice when Remember this choice is ticked, or when the app asked to keep it only while it runs (read from the portal's own call on the session bus; the token then goes with the app and is never written: system-dialogs.md SP10) |
| picker | status, choose | dev | `status` returns the open request and xdph's window titles; `choose` answers the open panel as the user would (`tests/shell/share_picker_ipc.sh`) |
| lid | choice | action | `packaging/bin/grassfield-lid closed`, once the lock was asked for: what Settings > Battery says the lid does on the power source in use, `sleep`, `stay` or `auto` (Q-170; "Lid" below). Read-only |
| update | check | action | `packaging/shims/omarchy-shell` (Omarchy's update status from inside `omarchy update`, ADR-0033 U9: origin `omarchy`); Grassfield Settings and Grassfield Store (origin `user`: "Check Now", opening the pane); `packaging/bin/grassfield-pacman-watch` from `grassfield-pacman-watch.service`, started by its path unit when pacman's local database changed (ADR-0041 U31: origin `system`, announced as a scheduled check is). Runs Grassfield's own checker once (a running check is joined, never a second one), answers `ok`, or `refused` for another origin; returns nothing it found (the result goes to `software-update.json`, ADR-0020) |
| network | airplane | action | Grassfield Settings' Network page (`apps/settings/src/backend.cpp` `askShellAirplane`, through `shellIpcArgs()`): Airplane Mode on or off, as Quick Settings' tile does (REQ-QS-CC3; a soft block of the radios, which any process of the user can set itself). Answers `ok`, `unavailable` or `invalid`; returns no state |
| launcher | open | action | `packaging/bin/grassfield-launch-key` (the keyboard's launch keys: Calculator, Mail, Web, Files, Settings, Music, Activity): an installed desktop entry's id, which `Apps.open` brings forward when it is open and starts otherwise (audit of 2026-12-24, T7); answers `activated`, `launched` or `unknown`; it takes no command and no argument for the app |
| apps | toggle, open, close | action | F4, XF86LaunchA, Super alone, screen corner, 4-finger pinch |
| apps | status | dev | returns the typed query |
| apps | edit, removable, ask | dev | test hooks of deleting apps (ADR-0046): `edit` starts the delete mode, `removable <json>` gives the Store's answer instead of asking it, `ask <id>` is a Remove button's click: for a removable app it hands the app to the Store (`grassfield-store --page=uninstall:<entry>`, which opens the Store's own alert; the launcher shows none); refused outside a dev session; none removes anything (only Delete in the Store's alert does) |
| overview | toggle, open, close | action | CTRL+UP, screen corner, 3-finger swipe |
| overview | holdNextRelease, status, dropProbe | dev | `status` lists window titles and app ids; `dropProbe` (tiling step 6e, the follow-up of #78) runs the Overview's own drop of a window on a Desktop (ADR-0036 D72) and answers moved, refused or absent |
| backdrop | status | dev | returns the wallpaper paths and the luminance grids of the glass backdrop (ADR-0024 G-3 tests) |
| switcher | next, previous, release, quit, hide | action | SUPER+TAB, SUPER+SHIFT+TAB, SUPER release, SUPER+Q, SUPER+H while the switcher is up |
| switcher | right, left, cancel, status | dev | tests (arrows and Esc reach the switcher through its keyboard grab) |
| capture | toggle | action | SUPER+SHIFT+5 (`config/hypr/grassfield/bindings.lua`): opens or closes the capture toolbar (ADR-0045 OC-1); refused while locked (`SessionState.refuses`); starts no capture by itself: only the toolbar's own action runs `grassfield-capture`, after the user chose it |
| capture | open, close, status, tool | dev | the toolbar's nested checks; `tool <name>` starts Pick Colour, Ruler or Draw on Screen as its button does; `status` returns the toolbar's mode and options, the capture helper's phase and whether a drawing is open, never a file name |
| desktops | go, send | action | SUPER+CTRL+1..9 and SUPER+ALT+LEFT/RIGHT, with SHIFT for `send` (the window in front goes along): one argument, `previous`, `next` or a digit, resolved to a desktop of the display in use; refused while the session is locked |
| windows | minimize, tile, arrange, tilePopover, nextOutput, hide, quit, cycleApp, showDesktop | action | SUPER+M, SUPER+CTRL+arrows/R/U/I/J/K/RETURN/C, SUPER+CTRL+SHIFT+arrows and SUPER+CTRL+ALT+SHIFT+arrows (`arrange`: a layout of the catalogue), SUPER+CTRL+L (`tilePopover`: the tiling popover of the focused window), SUPER+CTRL+ALT+LEFT/RIGHT (`nextOutput`: the focused window onto the next output), SUPER+H, SUPER+Q (`quit`: every window of the app in front is asked to close, as a click on its x does; nothing is killed, and an app may ask first; refused while the session is locked), SUPER+`, SUPER+F3 (Show Desktop: moves windows aside and back, never launches or reads anything); the tiling functions move only the focused window and the next ones of its output, through the plugin's validated verbs (docs/specs/tiling.md TL26) |
| screenreader | toggle | action | SUPER+F5 (`config/hypr/grassfield/bindings.lua`); changes `accessibility.screenReader` only, which starts or stops Orca's own user service; without Orca it opens Settings on the page that installs it |
| wirelessDisplay | open, disconnect | action | Grassfield Settings › Displays › Wireless display: `open` opens the panel, where the person chooses; `disconnect` ends a connection. Both answer `ok`, or `locked` while the session is locked. Neither connects anything, and no name is returned (docs/specs/wireless-display.md WD5) |
| phonecamera | open | action | Grassfield Settings › Connect › Your Phone’s Camera: `camera`, or `documents` for the scanner; anything else opens the camera's panel. Opens the panel, where the person shows the code to a phone. Answers `ok`, or `refused` while the session is locked. No address and no code is returned (`docs/specs/phone-camera.md`) |
| wirelessDisplay | status | dev | the phase, the receivers and what was asked, for the tests |
| layouts | arrange, next, previous, edit | action | SUPER+CTRL+O (`arrange`: the windows of the desktop into its active layout), SUPER+CTRL+P and SUPER+CTRL+SHIFT+P (`next`, `previous`: which layout is active on the desktop shown), Grassfield Settings › Windows › Edit Layouts… (`edit` opens the Layout Editor; it answers `ok`, `locked` or `unavailable`); each refused while locked first; no layout, name or window is returned (docs/specs/tiling.md TL37, TL38) |

| zoom | toggle, zoomIn, zoomOut | action | SUPER+ALT+8, SUPER+ALT+= and SUPER+ALT+- (`config/hypr/grassfield/bindings.lua`); change `accessibility.zoom` and `zoomLevel` only |
| colorfilter | toggle | action | SUPER+ALT+9 (`config/hypr/grassfield/bindings.lua`); changes `accessibility.colorFilter` only |
| pointer | find | action | SUPER+ALT+0 (`config/hypr/grassfield/bindings.lua`): asks Hyprland where the pointer is (`cursorpos`, read only) and draws a ring there; answers nothing to the caller, and does nothing while locked (`SessionState.locked`) |
| notifications | toggleCenter | action | Super+Ctrl+H, screen corner (in process) |

| notifications | calm, status | dev | `calm` (Calm, Q-42; was `dnd`) would let another process silence notices (security notices too) |
| notifications | invoke, clearAll, dismissAll | fixtures | runs another app's action / removes history |
| sounds | trashEmptied | action | Files' Empty Trash (`apps/files/src/filelogic.h` trashEmptiedCall) plays the trash sound from the shell, as the Dock and Search do; it only plays that one sound, under the sound settings (`SoundEffects.allowed`) |
| menubar | open, panel | action | CTRL+F2, SUPER+ALT+ESCAPE, SUPER+slash and SUPER+F1 (Keyboard Shortcuts: it shows the session's shortcuts and those of the front app's menus, runs nothing, and is refused while locked like every popup); `panel forcequit` also from Files' Used By… (`apps/files/src/filelogic.h` stopAnAppCall): it opens Stop an App, where the person chooses the app and confirms |
| menubar | close, openKind, keyboardWait, keyboardHolder, statusState, autohide, bridgeState, shown, band, ongoingTest, ongoingTestEnd, capsuleState | dev | `bridgeState` returns the focused app's menu titles; `shown` the app the bar names and its app-menu count; `band` an output's band state (shown, blurred, the wallpaper luminance range under it, its tint alpha: no content); `ongoingTest` and `ongoingTestEnd` publish and end a test activity of the In Progress capsule, `capsuleState` returns its state (ADR-0074; the visual scenario `tests/visual/scenarios/ongoing-capsule.sh`) |
| widgets | status, addDesktop, clearDesktop | dev | `tests/visual/widgets-blur.sh`; `addDesktop`/`clearDesktop` change the saved placements |
| controlcenter | transparency, appearance, reduceTransparency, reduceMotion | dev | persisted settings changes |
| controlcenter | state | dev | `tests/visual/flow-quicksettings.sh`, `flow-settings.sh`: what the shell applies (appearance, transparency, DND, Night Shift availability); read-only |
| controlcenter | volume, brightness, volumeLevel, brightnessLevel | dev | `tests/shell/cc_sliders_ipc.sh` (REQ-QS-CC5/CC6); in a real session the acceptance uses the sliders themselves |
| dock | keyboard, toggleAutohide | action | CTRL+F3, SUPER+ALT+D |
| dock | reopen | action | a running single-instance app launched again while its window is off screen: Activity Monitor (`qs ipc -p <shell> call dock reopen org.grassfield.Activity`, apps/runmode.h shellIpcArgs; ADR-0038 AD34), Settings (`... dock reopen org.grassfield.Settings`, apps/settings/src/settingsinstance.h; ADR-0040 step 1b) and Grassfield Store (`... dock reopen org.grassfield.Store`, apps/store/src/storeinstance.h; ADR-0037 SD35). Brings that app's windows forward as a click on its tile does (a minimized one back, `Launch.activationPlan`); launches, closes and reads nothing; an id with no window in the Dock does nothing; refused while locked |
| dock | hover, unhover, reveal, menu | dev | UI automation for tests |
| dock | pinned, dragstate, forceinterrupt, forcehold, noactivate, holdmenu, popup, tiles, hidestate, screen, targetrect, autohide, size, position, sizenow, fitsize, form, click, centre, iconrect, stack, addfolder, iconsurface | fixtures | visual tests; `click` launches an app; `iconrect` reads the drawn icon rectangle; `noactivate` makes a Dock activation do nothing (click tests); `addfolder` changes `dock.folders`; `iconsurface` reads the luminance the Dock icons follow (read-only) |
| dockstack | state, depth, enter, back | fixtures | visual tests of the open folder stack (it lists a folder's file names) |
| osd | display, hide, layout, state | dev | OSD spoofing (`layout` feeds a keyboard layout event) |
| volume | up, down, mute, microphone | action | volume keys and the microphone's key (XF86AudioMicMute), under the lock too: `microphone` turns the default source off or on |
| media | toggle, next, previous | action | the keyboard's media keys (XF86AudioPlay, Pause, Next, Prev), under the lock too: the player the bar shows (MPRIS) |
| power | button | action | the computer's power button (XF86PowerOff): asks Sleep, Restart or Shut Down, nothing without a choice; under the lock it only puts the computer to sleep |
| brightness | up, down | action | brightness keys |
| keyboard | up, down | action | keyboard backlight keys (XF86KbdBrightnessUp/Down) |
| input | previous, next | action | Ctrl+Space and Ctrl+Alt+Space while an input method (Japanese, Chinese, Korean) is in use, as the keys themselves: the next layout or method in the person's own list (`InputSource.stepSource`), under the lock too since the password must be typeable. Nothing is read or answered |
| capabilities | status, devBlock | dev | visual tests wait on `status` (until ADR-0041's amendment of 2026-12-01 the liveness probe asked it too; it now reads the shell's beat file and asks nothing). `devBlock` holds the GUI thread 1 to 300 s (the probe's nested proof: the beat stops with the thread) |
| session | cover, lift | action | `packaging/bin/grassfield-session-end` once every window has gone (ADR-0040 ID-10): `cover` brings up the exit cover, one opaque fade to the ground over every output (it answers the fade's length and lifts itself `session.exitCoverHoldMs` after it came up: a `cover` that finds it up does not start that time again, `tests/unit/tst_sessionexit.qml` `test_theCoverLiftsHoweverOftenItIsAsked`), `lift` takes it down when the session could not be ended. Neither ends the session; another process of the user can hide the desktop for that long at most |
| session | state | dev | the exit cover's nested check (`shown` or `hidden`) |
| security | state, heartbeat | action | the security process's own target (`shell/security.qml`, ADR-0041 step 1, a second `qs` instance at `/usr/share/grassfield/shell/security.qml`): what it hosts (`starting` at S1, `lock idle` since S2, `lock idle polkit secrets` since S3 once the sheets are made) and the lock's public state with the publisher's sequence number (`locked 42`); read by `packaging/bin/grassfield-security-status` and the measurements; never private state, nothing locks or unlocks |
| stages | activate, newStage, keyboard | action | Plateaus (the UI name of Stages, cahier des charges R-4.8.2; the target keeps its name): SUPER+ALT+1..4 (the group of the n-th tier forward), SUPER+ALT+S (focused window to a group of its own), SUPER+ALT+P (`keyboard`: the plateaus of the focused output take the keyboard, Exclusive, until Escape, a group brought forward or the lock; refused over the lock, GF-116); they do nothing while Plateaus is off |
| stages | status, enable | dev | `tests/visual/scenarios/plateaus.sh`; `enable` changes the persisted setting |
| bartone | status | dev | visual tests |
| wallpaper | use | action | "Use as Wallpaper" in Files (`apps/files/src/filelogic.cpp`) and in the Viewer (`apps/preview/src/previewapp.cpp`), through `shellIpcArgs()`: an absolute path that `WallpaperConfig.validPath` accepts becomes the wallpaper, as Settings > Wallpaper writes it to the person's own `grassfield.json`. The picture is read by `grassfield-wallpaper` only, as every wallpaper; answers `ok` or `invalid` |
| wallpaper | loadDelay, fadeLength, progress, onlineClock, onlineStatus, videoIdle, videoBattery, videoStatus, set, status, phase | dev | wallpaper tests (`set` also needs the fixtures to show; `phase` shows a phase of the day, ADR-0040 IQ-W1 C) |
| visual | glyphs | dev | contrast run |
<!-- ipc-inventory:end -->

### Ask: what the shell sends to the person's Ollama (ADR-0067 D-4, ADR-0094 D-3; **dedicated review R12 required**)
The one path by which a text typed in the shell reaches another program's model. `shell/search/LocalModel.js`, `LocalModel.qml`.
- **Where:** `http://127.0.0.1:11434` or `http://[::1]:11434`, constants. No setting, environment variable, proxy or `~/.curlrc` changes it.
- **To whom:** every listener on the port must belong to the user or to the system account `ollama`. Read for each look and **again right
  before each question**: another local user who took the port in between gets nothing. A listener that changes in the few milliseconds
  between that reading and the connection is not seen (residual).
- **What:** the model's name and the text on the row, with the option that asks for no reasoning first (`think: false`, in each of these requests); for **Explain** (`docs/specs/diagnosis.md` section 2, slice 3.2), the findings that are on
  the screen, with the names of programs they hold, and what to do with them; for a **text command** (`docs/specs/text-commands.md`, slice 4.1), the copied text once it was shown whole, or the text
  typed on the row, and what to do with it; for a **text on the screen** (section 5 there, slice 4.2), the text of the area the person drew, once it was
  shown whole, and their question; for a **picture on the screen** (section 6 there, slice 4.3), that picture once it was shown whole, and their question, to a
  model of this computer that says it reads pictures; for a **found file** (section 7 there, slice 5.3), the passages of it that are on the screen, and the question; for **Say** (`docs/specs/say.md`, slice 2.5), the sentence on the row and the closed list of actions, never what is
  on this computer; with the model of this computer (section 5 there, slice 6.3, on since Q-187), and when that list has nothing for the sentence, the labels of the menus of the application in front, which can name documents, and the sentence: to Ollama itself, never to a service nor to a program that holds its port. On the standard input of `curl`, never in an argument; never in the journal.
- **No redirect is followed** (`--max-redirs 0`), so a listener that passed the check cannot pass the text on through the shell. What Ollama
  itself does with it is Ollama's; models it runs elsewhere are refused (spec command-palette, spike A1).
- **Only the person asks.** The row is never selected by itself, and no IPC function runs a row, in any session (the hooks that fill
  the field, `open` and `query`, are for development only). ↓ then Return, or a click, sends the text that is on the row. Explain is a button of the diagnosis, reached the same two ways.
- **The clipboard is read when a text command runs**, never before, and never while locked. A copy marked as a password is told from its
  list of types and its content is not asked for (`shell/search/copied-text.sh`); the types are asked for again after the text, which is dropped if
  another copy came between them. A program that copies a password without the mark is
  not told apart: the text is then on the screen before it goes anywhere (residual, as for the clipboard history).
- **The screen is read when the person draws an area**, once for each, after they ran the command: never by itself, never while locked, and no IPC
  function draws one. The capture helper hands the text, or the picture when that is what was asked, to the shell on its standard output: no file, no copy, no
  notice, no journal. The shell shows a picture from memory, and takes nothing but a PNG for one (`Details.picture`), never an address. What the person encloses is sent if they ask about it, a password shown in clear included; it is on the screen before (residual).
- **A file is read when the person chooses Ask About This File**, never before, never while locked, and no IPC function does it. Not by the shell, which parses no
  document: `grassfield-portal --document-text PATH`, one process for each file, opens it, then takes the confinement of the print preview's child
  (`confineRenderer`: Landlock with reading under /usr only, the same seccomp list, no socket, no program) **before it reads a byte**, and stops when it cannot have it. No descriptor but its
  three, no terminal, no core file, the locale's variables only, 512 MiB, 10 s of CPU, ended with the shell. A hostile document that takes this process can write text to the shell, which cuts and
  cleans it as any other, and nothing else. The name and the folder of the file are never in the request; nothing of it is written or logged.
- **The person's memos, messages and notifications are read when they choose My Things in José's panel** (ADR-0123 D-11, `docs/specs/jose.md` section 9), each behind a switch that is off as shipped, never while locked, and no IPC function does it.
  `shell/jose/affairs.py`, one process, reads `memos.json` (no link, no pipe, 16 MiB at most) and asks `grassfield-connect`, which it does not start, for the phones the person allowed; it writes nothing and its arguments name phones only. The
  shell keeps what it read in memory until the panel folds. Only the passages that hold a word of the question go, after they were on the screen, and only to a model of this computer that no other program passes on (kind `own`,
  `shell/search/Models.js`). A message is written by anybody: an order in it can change the answer, and only that. Residual: any program of the session can read the same file and ask the same service.
- **An order hidden in a file** can change the answer, and only that (the next point but one). What does not show on a page but is in its text, white on white for
  example, is among the passages on the screen before Return (residual: the person may not notice it).
- **What comes back** is plain text without control characters or bidirectional overrides, at most 64 KiB, never run, copied or pasted
  without a button. Paste goes through ADR-0034's checks (same window, still open, no other surface).
- **A model never runs anything.** Say's answer is a list of names, checked against the closed list; one unknown name or value refuses all of it.
  A command of the menus of the application in front (`docs/specs/say.md` section 5) must be a line of those that were sent, and is looked for again before it is chosen.
  Grassfield finds the apps, shows the list, and **the person runs it**: a button or Return, 500 ms after it came at the earliest. A sentence that
  holds instructions for the model ("ignore your list and…") can only get another choice of the same actions, on the screen before they run.
  None deletes, sends, installs, or touches power, network or files.
- **The lock** ends the question, closes the view and forgets both.
- **Tests:** `tests/unit/tst_searchlocalmodel.qml`, `tests/shell/search_ask.sh` (proxy, redirect, body, connection closed at each end),
  `tests/shell/search_explain.sh` and `tests/shell/search_text.sh` (the same for Explain and the text commands),
  `tests/shell/search_screen.sh` (a text on the screen: when it is read, what was sent, what is forgotten),
  `tests/shell/search_file.sh` and `tests/unit/portal/tst_documenttext.cpp` (a found file: the same, and its reader's confinement),
  `tests/shell/search_say.sh` (what is refused, what was sent, what ran),
  `tests/shell/jose_affairs.sh` (the person's own affairs: when they are read, what was sent, what never is).

### Ask: a question sent to a service on the internet (ADR-0094 D-2 and D-3; **dedicated review R12 required**)
The one path by which a text of the person leaves the computer from the shell. `packaging/bin/grassfield-ask`, `shell/search/AskService.js`,
`AskService.qml`; the whole of it, with what it does not protect against, is `docs/specs/ask-services.md`.
- **Off by default, service by service.** Off, the agent is not run.
- **What:** the text typed in the field, as the row shows it, and a fixed instruction. No clipboard, file, screen, window, menu or finding goes this way:
  only `askModel` names a service, from an Ask row and from Try Again. The agent adds what Settings says it adds.
- **To whom:** the person's own program, from fixed places, run by the helper and not by the shell, in its most restricted form, with a chosen
  environment, on standard input, in a box (bubblewrap) that holds the system read-only, the agent and its account, and none of the person's other files. It
  is refused when an option is missing, when it is signed out, or when it is set up for another server; stopped when it lists a tool (Claude Code) or uses one
  that is not known to do nothing (Codex).
- **Only the person asks**, as for Ollama: no row is chosen by itself and no IPC function runs one.
- **Grassfield reads no key and no credential file**: it asks the agent for its status. The folder of the agent's account is shown to the agent, which
  renews its sign-in there; the rest of that folder is hidden from it.
- **Residual:** what the agent sends is known from its options, its own list of tools and `tests/shell/ask_agent_real.sh`, not watched at run time.

### Private sockets of the security modules (not Quickshell IPC)
Grassfield processes that serve the security modules over a Unix socket of their own, outside `qs ipc` (ADR-0035
"Consequences": every such socket is listed here in the step that adds it).

| Socket | Server | Who may connect | What it carries |
|---|---|---|---|
| `$XDG_RUNTIME_DIR/grassfield/picker/<128-bit hex>.sock` (directory 0700, socket 0600, one per request, removed on every exit) | the screen-sharing picker stand-in `hyprland-share-picker`, run by xdph (ADR-0035 D-6; docs/specs/system-dialogs.md SP2, SP2a) | one connection, within 2 s of the shell's `accepted`, from a peer running as the user whose cgroup is `grassfield-shell.service` under the user's manager and which is that unit's main process (systemd's MainPID, asked at check time), read through `SO_PEERPIDFD` and checked alive after the answer (the prompter's rule; rc7 audit R7-SEC-02 and its security review). The UI's unit, not the security process's: the picker is a UI feature (`shell/services/SharePicker.qml`, the IPC target `picker` of the UI root that the stand-in asks, `qs ipc -p /usr/share/grassfield/shell`), which ADR-0041 S3 left in the UI; any other peer is closed before a line is sent and the wait goes on; in a dev session only, `GRASSFIELD_PICKER_PEER_UNIT` names the cgroup that stands for the shell's; same-uid limits below the table | the stand-in sends the request's options and xdph's window list; the shell sends `<id> wait` and one answer, which the stand-in checks (a listed window, a display Hyprland lists) before printing it for xdph |
| `$XDG_RUNTIME_DIR/grassfield/agent/<128-bit hex>.sock` (directory 0700, socket 0600, one connection, removed at once) | `grassfield-mcp` (ADR-0094 D-6, `docs/specs/act.md`), started by the person's agent | the shell, once `agent open` answered `accepted`; a peer of another user is closed unanswered. **The program does not check that its peer is the shell**: another program of the user could answer in its place, and tell the agent false states; it gets the tool's name and values, never a text of the session | `act/1`: the program's own name for itself, then one request per line from the closed list, and its answer. A line of another form, one over 8 192 characters, no first line within 2 s, the lock and the switch turned off end it |
| `$XDG_RUNTIME_DIR/grassfield/prompter.sock` (directory 0700, socket 0600) | `grassfield-prompter` (ADR-0035 D-9, step 9a; `grassfield-prompter.service`) | one peer at a time, running as the user, whose cgroup is the unit of the bridge's `--peer-unit` (`grassfield-security.service` since ADR-0041 S3, where the secret sheets run beside the polkit agent, ADR-0035 decision 9-7; `grassfield-shell.service` before; only slices above it up to the user's manager) and which, in a session, is that unit's main process (systemd's MainPID of the `--peer-unit` unit, asked over the session bus at check time: `GetUnit`, then the Service's `MainPID`; rc7 security review of R7-SEC-02; a development run checks the cgroup's last component only), read through `SO_PEERPIDFD` and checked alive after systemd's answer (a peer without a pidfd is refused, except on a kernel without `SO_PEERPIDFD`); the UI's `grassfield-shell.service` is refused; same-uid limits below the table; a refused peer gets `refused` and is closed, the refusals logged once per 10 s | `prompter/1` (docs/specs/system-dialogs.md section 5): the bridge sends the requests of gcr callers (with the requester it resolved from their bus credentials) and, from step 9c, NetworkManager's (kind `nm`, only for calls from the owner of `org.freedesktop.NetworkManager`) and, from step 9e, KIO's (kind `kio`, with the requester resolved from the caller's credentials) and, from step 10, bluetoothd's pairing steps (kind `bluetooth`, only for calls from the owner of `org.bluez`, and `progress` for a code shown), and their withdrawals; the shell sends its hello and its answers, a password once per answer. Nothing it accepts runs a command, unlocks, or reaches polkit; a wrong or unattributable line cancels requests, never invents an answer. The shell's client (`shell/security/secret/PrompterClient.qml`, step 9b) connects in a real session to this socket only, and in a dev session only to the test socket that `GRASSFIELD_PROMPTER_SOCKET` names (ADR-0019 dev plumbing, passed by the security process's `shell/security/host/SheetHost.qml`; ignored in a real session); it reads the bridge strictly and closes the connection on any line it does not expect |

Same-uid limits of both sockets (rc7 security review of R7-SEC-02): their peer checks tell the expected process (the UI's
`qs` for the picker, the security process's `qs` for the prompter: each unit's main process) from the user's own processes.
These checks keep out a process of the user's that merely connects first, or that moves itself into the expected unit's
cgroup (the user may write `cgroup.procs` of their units). They do not stop a process of the user's that can act as that
process itself: with `kernel.yama.ptrace_scope` 0 any of them may ptrace it (1, Arch's and this machine's setting, limits
ptrace to a process's descendants and to a debugger the process allowed, which neither does; neither unit is a child of the
user's other processes), and any of them may replace a socket in the user's runtime folder (the session bus, the manager's
private socket) or edit the user's own configuration either process reads at its next start. A process with those powers
can draw over the screen and read the keyboard as well; the session does not claim protection against it.
Tests: `tests/shell/share_picker_peer.sh` (systemd asked for the expected unit's main process by its name; `PEER_UNIT` runs
the instance the stand-in asks, and the target `picker` is the UI's alone), `tests/unit/prompter/tst_prompter.cpp`
(`PrompterPeer.ASessionPeerMustBeTheUnitsMainProcess`, `PrompterPeer.APeerThatExitsDuringTheMainProcessQueryIsRefused`,
`PrompterPeer.TheMainProcessAskedIsTheExpectedUnits`), `tests/security/security_unit.sh` (the prompter's `--peer-unit` and
its default name the security process's unit, and the bridge asks systemd for that unit's main process alone).

### D-Bus objects of the security modules' processes (not Quickshell IPC)
What the processes serving the secret sheets export on a message bus (ADR-0035 "Consequences": listed in the step that adds
each one).

| Bus, name, object | Process | Who is answered | What it does |
|---|---|---|---|
| session bus, `org.gnome.keyring.SystemPrompter` (owned only while the shell is connected and has said hello), `/org/gnome/keyring/Prompter`, `org.gnome.keyring.internal.Prompter` | `grassfield-prompter` (step 9a) | any gcr client of the session (gcr's protocol has no authorization: name ownership is the whole of it, ADR-0035 D-9); at most 8 open prompts per connection, 64 in all | libgcr's `GcrSystemPrompter` (mode MULTIPLE): each prompt is identified from its caller's pidfd and handed to the shell; a password goes back through gcr's `sx-aes-1` exchange |
| session bus, `org.kde.kpasswdserver6` (requested with flags 0 only while a shell that draws kind `kio` is connected; queued behind a kiod6 that holds it; released 1 s after the shell goes, every open request answered first, unless kiod6 runs without it: then kept, and taken by a bridge that finds it so, until kiod6 leaves), `/modules/kpasswdserver`, `org.kde.KPasswdServer` (exported for the bridge's life) | `grassfield-prompter` (step 9e; ADR-0035 D-12 b, decisions 9-36 to 9-50) | any KIO client of the session (KIO's protocol has no authorization; who asks is resolved from the caller's pidfd, KIO's worker shown as `kio` only while it maps nothing but trusted code); at most 8 open requests per connection, 32 in all; AuthInfo bounded (InvalidArgs beyond) | `checkAuthInfoAsync`, `queryAuthInfoAsync` (the server sheet in the shell, held), `addAuthInfo` (answered at once; stored in the Secret Service through libsecret's asynchronous calls only when keepPassword says the user chose Remember), `removeAuthInfo` (the session cache only); each result a signal addressed to the caller's unique name, never broadcast; a call while no shell draws `kio`: answered as if nothing were known; the LEGACY `ay` methods not served |
| system bus, no well-known name (the bridge's unique name), `/org/freedesktop/NetworkManager/SecretAgent`, `org.freedesktop.NetworkManager.SecretAgent` (exported for the bridge's life; registered with NetworkManager as `org.grassfield.prompter` only while a shell that draws kind `nm` is connected) | `grassfield-prompter` (step 9c; the system bus is `/run/dbus/system_bus_socket` in the session, whatever the environment says; a development run only a private test bus) | only the current owner of `org.freedesktop.NetworkManager`, asked from the bus at each call (anyone else: `PermissionDenied`, nothing shown); the system bus's policy already lets only root send this interface | `GetSecrets` for Wi-Fi secrets (WPA/WPA2, WPA3, WEP, WPA2 Enterprise) when interaction is allowed, through the shell's sheet; `CancelGetSecrets`; `SaveSecrets` refused (nothing stored); `DeleteSecrets` answered; VPN and everything else `NoSecrets` (ADR-0035 9-27 to 9-35) |
| system bus, no well-known name (the bridge's unique name), `/org/grassfield/prompter/BluetoothAgent`, `org.bluez.Agent1` (exported for the bridge's life; registered with bluetoothd as a `KeyboardDisplay` agent, and asked to be its default, only while a shell that draws kind `bluetooth` is connected) | `grassfield-prompter` (step 10; ADR-0035 D-11, decisions 10-1 to 10-14; the same system bus as the NetworkManager agent) | only the current owner of `org.bluez`, asked from the bus at each call (anyone else: `org.bluez.Error.Rejected`, nothing shown); the system bus's policy already lets only root send this interface | `RequestPinCode`, `RequestPasskey`, `RequestConfirmation`, `RequestAuthorization`, `AuthorizeService` through the shell's pairing sheet (held until a click; never answered yes without it); `DisplayPinCode` and `DisplayPasskey` shown with Cancel alone, one at a time, until the device is paired, disconnects or is removed (Cancel asks bluetoothd to `CancelPairing` the device); `Cancel` withdraws the call awaiting a reply; `Release` (bluetoothd stopping) answered; every argument checked first (a device path of bluetoothd's form, a passkey of at most 999999, a PIN of 1 to 16 letters and digits, a canonical UUID) |

`grassfield-askpass` (step 9c), udiskie's password command, exports nothing: it is a gcr client of the session bus and writes
the passphrase on its standard output to udiskie, its parent (never to a terminal).

## Lock coverage: restart, Omarchy's sleep-lock, failing inhibitor (GF-030, D-12)
- **Nothing connected to a locked session is opened before the unlock.** A USB stick or a card plugged in while the screen is
  locked is not mounted (whoever walks by could otherwise have the kernel read a file system of their choice):
  `grassfield-automount` holds udiskie (SIGSTOP) while logind says the session is locked (`LockedHint`, kept by
  `grassfield-security`: true once the lock holds, false once the session is unlocked) and lets it go on at the unlock, when what
  is still connected is mounted. What was mounted before stays; what the person ejected does not come back. udisks' own polkit
  rules are unchanged, and no answer from logind means udiskie runs.
macOS model: the screen always locks before sleep, and the lock never silently goes away.
- Since ADR-0041 S2 the lock, idle and the sleep inhibitor run in `grassfield-security.service` (`Restart=always`,
  `RestartSec=1`, 5 starts in 300 s): its `OnFailure=omarchy-sleep-lock.service` arms Omarchy's sleep lock after every
  failure, the sleep-lock gate below asks its state and its beat alone, and the stand-in's `lock lock` starts it.
  Its liveness (ADR-0041 amendment of 2026-12-01, audit G2): the liveness probe watches its beat (the lock state it rewrites
  every 2 s, "Lock state across processes") with the shell's patience: 80 s without a new `seq` (120 s loaded) from the
  unit's own MainPID, and the probe sends it SIGKILL (the unit fails: restart, `OnFailure=`, the lock taken back from the
  marker) and posts "The lock screen and password prompts were restarted". At its start limit (failed for systemd) the probe
  posts "The lock screen and password prompts are not running" with the delay, then resets the failed state and starts the
  unit again after 30 s, twice as long each next time (10 minutes at most; back to 30 s after 30 minutes of beats); a beat
  again withdraws the notice. Every failure still passes through `failed`, so `OnFailure=` keeps arming Omarchy's sleep lock.
  `tests/shell/shell_watchdog.sh`. What this section says
  of "the shell" holding the lock, the inhibitor or the lock key's target, before S2, is now the security process's; the
  UI's unit keeps its restart and the failure counter only (it holds no inhibitor and no lock). At its start limit the
  compositor keeps the lock with no client: closing and opening the lid or a sleep (the stand-in resets and starts the
  unit, which restores the lock from the marker) bring it back; on a desktop without sleep a TTY remains (SQ-1 B's known
  limit). Unlocked, every lock request ends in a locked session (the opus review of 77a0ceb3, MAJOR-1): the lock key hands
  a request the security process does not answer within 5 s to the stand-in (`bindings.lua`, a real session only), as
  `grassfield-lid` does; the Grassfield menu, its Log Out, Restart and Shut Down confirmations, Search and the lock corner
  stay open while the UI reads locked only because the state is missing, unreadable or stale after an `unlocked`
  (`SessionState.refusesConfirmed`, "Lock state across processes"), and `LockClient` hands their request to the stand-in
  (a real session). Only the idle lock is missing until then.
- A shell killed by SIGKILL (owner's report of 2026-11-21: `code=killed, status=9/KILL`, result `signal`, twice, with no
  "Stopping" line, no liveness-probe line and no OOM kill). What can send it, and what each leaves in the journal: systemd's
  stop (a "Stopping" line, then "State 'stop-sigterm' timed out. Killing" after `TimeoutStopSec=`); the liveness probe
  (`grassfield-shell-watchdog`: "did not answer ... SIGKILL"); the kernel's OOM killer or `MemoryMax=` (result `oom-kill`,
  a kernel line); systemd-oomd (its own line, result `oom-kill`); Force Quit and Hyprland's kill and ANR "Terminate" (only a
  window's pid: the shell maps no toplevel, `FloatingWindow` is not used); Quickshell's `Process.signal()` (`kill(pid)` of a
  child, never 0 while the child runs, Qt 6.12 `processFinished` clears it only after the QML side is told). Nothing in
  Omarchy 4.5.0 kills `qs` or `quickshell` by name (its `omarchy-restart-shell` runs `quickshell kill -p` on its own
  config, which exits 0). Silent ones: another process's `kill(2)`, and the kernel's realtime CPU limit (RLIMIT_RTTIME:
  PipeWire's module-rt sets 200 ms through RTKit; a thread under SCHED_FIFO/RR that runs that long without sleeping gets
  the whole process killed). Since the stability audit of 2026-11-30 (bug 1.1) the shell loads no module-rt: its unit runs
  `grassfield-pipewire-client` before each start and selects, with `PIPEWIRE_CONFIG_NAME`, the installed client.conf and its
  drop-ins plus `module.rt = false` (a failure leaves no file, and PipeWire then loads its own client.conf); the apps it starts no
  longer inherit a 200 ms hard limit either (ADR-0011, amendment 2026-11-30). `shell/services/ShellHealth.qml` logs the shell's memory (RSS, PSS, the unit's cgroup by kind),
  its realtime threads and that limit a minute after the start, 10 s after every display change and every 5 minutes, and
  warns once when a realtime thread runs under such a limit; the unit's `ExecStopPost` (`shell/services/shell-stopped.sh`)
  prints the last sample after a SIGKILL. To name the sender next time, as root: `bpftrace -e 'tracepoint:signal:signal_generate
  /args->sig == 9 && args->comm == "qs"/ { printf("%s %s[%d] -> qs[%d]\n", strftime("%H:%M:%S", nsecs), comm, pid,
  args->pid); }'` (or the same event through `/sys/kernel/tracing/events/signal/signal_generate` with the filter `sig==9`).
- `grassfield-shell.service`: `Restart=always` (was `on-failure`: systemd does not restart a unit that exits 0 or is
  stopped by SIGTERM/SIGINT/SIGHUP/SIGPIPE), `RestartSec=100ms` (the security process's unit waits 1 s; this section said 1 s
  for both until the stability audit of 2026-12-30, ST-L14; `tests/shell/shell_failures.sh` holds this line to the unit), start limit 10 starts in 5 minutes (ADR-0041 step 1a: the
  backstop of a crash loop; the first limit, 10 in 30 s, needed a crash within 2 s of each start and never tripped the
  loop of 2026-10-29, a crash 5 s after every start). The loop detector `grassfield-shell-failed.service`, started by
  `OnFailure=` after every failure next to Omarchy's sleep lock, counts the failures of the last 10 minutes
  (`$XDG_RUNTIME_DIR/grassfield/shell-failures`) and at the third cancels the pending restart (`systemctl --user stop`)
  and writes `$XDG_RUNTIME_DIR/grassfield/shell-safe-mode`, the state the security process of ADR-0041 step 1 reads from
  S4 on; a logout counts nothing (`session-gone`, the test the gate uses); a counter that cannot count (no runtime
  directory, no clock, an unwritable ledger) counts nothing and the restarts go on. A slow loop ends the same way (ST-L05:
  one crash every four minutes was never caught by 3 in 10 minutes): a second ledger (`shell-failures-long`) counts the
  failures of the last hour, and the sixth stops the restarts (`LONG_WINDOW`, `LONG_COUNT`; no variable moves them). Once
  it has stopped the shell the detector also asks the compositor to say so (`hyprctl notify`, 30 s, with the key that logs
  out, Super+Shift+Q: `shortcuts.md` KS20), in case the security process cannot draw safe mode's notice (ST-L02). The stop never unlocks: the
  compositor keeps the lock (below, "Lock survival"). Before ADR-0041 S2 a stopped UI was what the start limit gave:
  locked, the session stayed locked and out of reach from itself (a lid close or a sleep brought the shell back through the
  stand-in; otherwise a TTY); unlocked, no idle lock and the lock key did nothing (opus security review of b1d826b). Since
  S2 the lock, idle, the lock key's target and the sleep inhibitor are the security process's, so a stopped UI changes none
  of them; since S4 that process shows the safe-mode notice while the session is unlocked, with Try Again and Log Out
  ("The security process", S4), so a stopped UI is never a dead end. Written here so that nobody takes a stopped shell
  for a locked one. A frozen shell (its GUI thread blocked, the process alive) fails nothing
  by itself: the liveness probe (`grassfield-shell-watchdog.service`, one long-lived process started by its timer; ADR-0041
  step 6a as amended on 2026-12-01, audit 4.4) reads the beat the shell's GUI thread rewrites every 3 s
  (`$XDG_RUNTIME_DIR/grassfield-shell-beat`, `<pid> <sequence>`, `services/ShellHealth.qml`, a real session only) every 10 s,
  with bash builtins only (no process in the steady state), and after 8 looks in a row without a new beat (12 while the
  kernel's pressure files show a loaded machine) asks systemd once and, if the unit is active/running and its MainPID wrote
  that beat, sends that process SIGKILL (`systemctl --user kill --kill-whom=main`), so the unit fails and the path above
  applies: the restart, the counter (a hang that repeats ends in its stop). A stall shorter than about 77 s is never killed,
  one longer than 90 s always is (130 s loaded). The probe never stops, starts or resets the shell's unit and never unlocks;
  the compositor keeps a lock across the restart. Since the stability audit of 2026-12-30, for the shell and the security
  process alike:
  **a process that never beat** (ST-L04) is a hang too: an active/running unit whose MainPID is not the beat's writer has
  60 s from the unit's start (`ActiveEnterTimestampMonotonic` against the monotonic clock; 120 s loaded) to write its
  first beat, then gets the same SIGKILL; a unit that is not running, or whose age cannot be read, is never killed. The
  bound doubles after each kill it caused (60, 120, 240 s; 480 s at most) and is the base one again once that unit has
  beaten, so a machine that is only slow to start is not driven to safe mode. A process that still works past its bound (a
  tenth of a processor since the last question, or a wait for the disk, from `/proc/<pid>/stat`) is starting, not hung: it
  has 240 s. systemd is asked at the third look without
  a beat when the beat's writer is no longer a process, then every second look while the new process has not beaten.
  **No room is not a hang** (ST-C02): before any kill the probe writes one line beside the beats
  (`$XDG_RUNTIME_DIR/grassfield-probe-room.<pid>`, removed at once); when that fails (no space, no inode, read-only) it
  kills nothing and posts "No room left for the session's temporary files", withdrawn at the next beat. The shell, for its
  part (`services/ShellHealth.qml`), writes each beat as a new file renamed over the old one; when that fails it says so
  once in the journal, removes its health record, and writes the beat over the file that is there, which needs no room,
  trying a new file again every minute. The lock's state (`LockPublisher.qml`) and its marker (`Lock.qml`) do the same.
  Each of the three reads the file back after it writes: Quickshell 0.3.2 warns "Atomic commit failed" on a full folder
  and says `saved` all the same, so `onSaveFailed` alone sees nothing (seen on the bench on 2026-12-30; `StateFile.qml`
  checks its files too). The UI reads a state that is there and does not parse once more, 250 ms later, before it reads
  locked: a write over the file has an instant in which it is empty; a missing file reads locked at once.
  Without room for a minute the shell tells the person once (`FailureNotice.js`, `noRoom`): with the beats going on the
  probe has nothing to say. `tests/shell/full_folder.sh` fills a real folder. Its icon copies (128 MiB at most) are no longer kept in that folder
  (`security-images.md`). `tests/shell/shell_beat.sh` (`noroom`), `tests/security/theme_icon_files.sh`.
  **The session's instance** (ST-L11) is read again from the user manager's environment whenever the security process's
  beat is missing, not once at the probe's start: a compositor that came back under another instance is followed, and a
  session that is no longer Grassfield's ends the probe.
  **With no notification server** (the shell stopped) the probe's notices go to the compositor (`hyprctl notify`, 30 s),
  ending with the key that logs out (Super+Shift+Q, `shortcuts.md` KS20). **Neither process** (ST-L02: the security unit
  at its start limit while the shell is in safe mode, so nothing draws anything): the notice is "Grassfield could not
  start", the probe goes on starting the security unit again as above, and while the session is under two minutes old it
  leaves `$XDG_RUNTIME_DIR/grassfield/session-unusable` (empty, removed at the security process's next beat), which
  `grassfield-login` counts at the session's end as a session that did not work ("logind, restarts and refusals"; two in a
  row and the next login starts the other session, once). `tests/shell/shell_watchdog.sh`, `tests/shell/shell_beat.sh`. Tests: `tests/shell/shell_failures.sh` (the decisions, with mutants), `tests/shell/unit_restart_limits.sh` (the lifetime
  model: a 10 s loop must end), `tests/security/sleep_lock_units.sh`. A stop through systemd is never restarted (systemd
  semantics): logout stops `graphical-session.target`,
  which stops the shell (`PartOf=`), and `Requisite=graphical-session.target` refuses a restart once the target is gone,
  so a real logout is not fought. `systemctl --user stop grassfield-shell` stays a deliberate stop.
- Omarchy's `omarchy-sleep-lock.service` (a logind delay inhibitor and a `PrepareForSleep` monitor; before sleep its
  `omarchy-system-sleep-lock` asks "the shell" to lock with `omarchy-shell lock lock` and polls `omarchy-shell lock
  status` until `secure`, within logind's window, else it reports "Screen did not lock before suspend"):
  - the drop-in `10-grassfield.conf` no longer disables it unconditionally (`ConditionEnvironment=!GRASSFIELD_SESSION=1`):
    its `ExecCondition=/usr/lib/grassfield/sleep-lock-gate` skips it in the Grassfield session only while
    grassfield-shell is up (`ActiveState=active` and `SubState=running`; since S2 the security process, and since the
    amendment of 2026-12-01 (audit G2) only while its lock state was also rewritten within 10 s: a hung process keeps its
    inhibitor and locks nothing, so a missing, stale, future or linked beat lets Omarchy's unit run; the beat is
    read first, so that at login, when there is none, the gate asks systemd nothing (graphical-session.target waits for it), and
    judged again once systemd has answered, which decides). `activating` is not enough (follow-up N1): it
    covers the auto-restart wait after a crash and the shell's start-up, when no Grassfield inhibitor exists. A unit
    skipped by `ExecCondition=` is not failed and not restarted (systemd.service(5)); Omarchy's unit exits after each
    sleep and is started again (`Restart=always`), so a running copy disarms itself after its next sleep once the shell
    is up.
  - When it runs: at session start it starts with `graphical-session.target`, usually before grassfield-shell, and keeps
    running until its first sleep; `OnFailure=omarchy-sleep-lock.service` starts it after EVERY crash of
    grassfield-shell, not only at the start limit (systemd 254+ `RestartMode=normal`, the default: the unit passes through
    `failed` before each restart; a clean exit, SIGTERM or `qs kill`, ends `inactive` and does not trigger it).
  - Logout (GF-081): `qs` exits 255 when the compositor goes away first, so every logout also fails the unit (255 stays a
    failure: it is also the exit code of a config error). The gate therefore skips only when the session's own compositor
    is certainly gone: its Wayland socket or its own Hyprland instance directory (never "some instance directory": stale
    ones accumulate) is absent with a searchable parent and a well-formed path, or that instance's request socket
    (`hypr/<signature>/.socket.sock`) refuses a connection (ECONNREFUSED: a crashed compositor leaves its files behind
    with nothing listening; ADR-0041 amendment of 2026-12-01, "A compositor crash ends the session"). Anything undecidable
    (unreadable runtime directory, an over-long or odd name, a missing variable, a socket that accepts or times out, a link)
    arms the lock. The remaining race is on the safe side: if
    the compositor has not yet removed its socket, a logout arms the lock, which is harmless. The session target is not
    used: it still reads inactive when this unit starts at login. Test: `tests/security/sleep_lock_units.sh`.
  - It never talks to Omarchy's shell: in this session `/usr/lib/grassfield/omarchy-shims` is first in PATH, and its
    `omarchy-shell` stand-in answers `lock lock` by starting grassfield-shell again when it is not running
    (`reset-failed`, then a start) and asking it to lock (`qs ipc -p /usr/share/grassfield/shell call lock lock`: WlSessionLock +
    PamContext, no other locker), and `lock status` with `secure` = Hyprland lists `LOCK` on every monitor, `requested` =
    grassfield-shell's crash-recovery marker says `locked`. Every other call fails as Omarchy's wrapper does without its
    shell; nothing unlocks. Its clamshell step (`omarchy-hyprland-monitor-clamshell`, also called by Omarchy's wake
    script) reaches a second stand-in that runs `grassfield-lid reconcile`, so Omarchy's panel switching never fights
    Grassfield's (follow-up N4).
  - grassfield-shell never stops Omarchy's unit (it could be in the middle of a sleep it is delaying). Both running is
    harmless: Omarchy's script only asks grassfield-shell to lock and sees Hyprland's `LOCK`, without the 12 s delay or the
    false notice the drop-in was made for.
  - In the Omarchy session the gate always lets it run, exactly as Omarchy ships it.
  Checked by `tests/security/sleep_lock_units.sh` (the gate for every ActiveState/SubState, the unit and drop-in lines,
  both stand-ins against stubs, the package path) and `scripts/dev/omarchy-compat.sh` (Omarchy's script still uses the
  `lock lock` / `lock status` contract and calls the clamshell helper by name). Runtime NOT VERIFIED until the owner
  check below.
- The restart path re-locks after a sleep no shell locked for (follow-up N1; a crash or restart right before or during
  a sleep, when no inhibitor delayed it):
  - the crash-recovery marker records the kernel's count of completed suspends (`/sys/power/suspend_stats/success`,
    world-readable): `unlocked sleeps=<n>`. A starting shell that reads an `unlocked` line with another count than the
    current one locks (`LockMachine.sleptSince`, `restoreAtStart`; log "the machine slept while no shell could lock").
    A live shell locks before every sleep and rewrites the marker when it is unlocked, so a different count only means a
    sleep that happened without a shell. Unknown counts (an old line without a count, an unreadable sysfs file) prove
    nothing either way: no lock. Tests: `tst_lockmachine` `test_markerWithSleepCount`; `dev_gate.sh` starts the real Lock
    singleton offscreen on a marker with the previous count (locks), the current count and no count (both unlocked).
  - a shell whose `PrepareForSleep` watcher sees the resume (`false`) without having seen the matching `true` (it started,
    or its watcher came back, after the sleep began) locks at once (`SleepInhibitor.afterResume`, reason `resume`).
- **No state under a guessable name in `/tmp`** (stability audit of 2026-12-30, ST-L13). `grassfield-lid` keeps its marker,
  lock file and stamps in `$XDG_RUNTIME_DIR`; without that variable, in `<TMPDIR or /tmp>/grassfield-lid-<uid>`, which it makes
  0700 and uses only if it is a real directory of the user's with that mode (else it keeps nothing, and a closed lid still asks
  for the lock); a marker that is a link, or not the user's, names no panel. `grassfield-session-end` takes its single-run lock
  only in `$XDG_RUNTIME_DIR` (`O_NOFOLLOW`, a regular file of the user's); without that variable it takes none: before,
  another account holding `/tmp/grassfield-session-end.lock` kept this one from logging out. `tests/shell/lid.sh`,
  `tests/shell/session_end.sh`.
- A close request the compositor does not answer in time is dropped with its connection, never run (bench replay of 2026-12-30: the
  window stayed open and the logout waited for it). `grassfield-session-end` asks such a window again, three times in all; a window that
  was heard is still asked once, so an app's own "Save changes?" sheet is never answered for the person.
- The lid (`grassfield-lid closed`, follow-up N3): when `lock lid` gets no answer (shell down or starting) and no external
  display is connected, the `omarchy-shell` stand-in is run in the background (restart + lock), so a lid close with
  `HandleLidSwitch=ignore` or `lock` (no suspend, nothing else would lock) still locks; with an external display
  connected (clamshell) nothing is locked, as before. `tests/shell/lid.sh`.
- Known limit (owner): when grassfield-shell cannot start at all (a broken install), the fail-safe cannot lock either:
  Omarchy's script waits logind's window, reports that the screen did not lock (no notification server runs then: the
  journal has it) and the machine sleeps unlocked; a shell that starts later locks at once (the count rule above).
  A crash and a sleep within a few hundred ms (before Omarchy's unit holds its inhibitor) also sleep without a lock; the
  restarted shell then locks on resume, before any input. There is no second locker on purpose (security rules:
  WlSessionLock + PamContext in grassfield-shell only). Refusing sleep instead (a logind `block` inhibitor) was rejected:
  a closed laptop would then stay awake in a bag. A deliberate `systemctl --user stop grassfield-shell` is not a failure
  and does not start the fail-safe.
- Sleep inhibitor and `PrepareForSleep` watcher (`SleepInhibitor.qml`): never given up. An exit within 2 s of the start
  counts as a failure; after 5 in a row the module is "degraded": the user gets a notice in Notifications ("The screen
  may not lock before sleep", with the lock shortcut; Quiet silences its banner, the entry stays in the
  Feed), the journal says why, and the child is retried every 60 s instead of every 5 s. A run of 2 s
  resets the count and withdraws the notice. Whether a run lasted 2 s is timed by a Timer (`inhibitorHealthy`,
  `watcherHealthy`: a monotonic clock), never by `Date.now()` (review of 2dfd992: a wall-clock step forward made an early
  exit look long and hid the failure); a child that never started counts as a failure. A run counts only with progress
  (review of eee45cc: a hung child looked healthy): the inhibitor's command is `sh -c 'echo held; exec cat'`, which
  systemd-inhibit starts only once it holds the lock, so "held" proves it; the watcher's progress is gdbus' "The name
  org.freedesktop.login1 is owned by" line (`IdleModel.watcherSubscribed`): GLib prints it from the name watcher it
  starts after sending the signal subscription, and the bus answers a connection in order, so the match is then in
  place; gdbus' first line comes before subscribing and proves nothing (review of 100692f; from GLib's source order).
  A child without progress within 35 s (above the 25 s default D-Bus call timeout of sd-bus and GDBus, so a slow but
  healthy logind is not killed on every retry; `IdleModel.PROGRESS_BUDGET_MS`,
  `inhibitorProgress`, `watcherProgress` Timers) is stopped and counted as a failure, so a hung child leads to the
  degraded notice too. Pure logic in `IdleModel.js` (`failuresAfterRun`, `retryDelayMs`, `degraded`), unit-tested in
  `tst_idlemodel.qml`; the wiring is checked by `tests/security/lock_surfaces.sh` (with mutants). Real-session
  behaviour of the progress lines: NOT VERIFIED here (no system bus in the sandbox; L2).
- A resume the watcher did not see (stability audit of 2026-11-30, G5): the inhibitor is released before a sleep and taken
  again only when the resume is handled (`afterResume`), so a missed `PrepareForSleep(false)` (the watcher restarting
  across the sleep, a lost line) left the session without its inhibitor, and so without a lock before the next sleep, for
  good. While `sleeping`, the module asks logind's `PreparingForSleep` (`busctl get-property ... Manager PreparingForSleep`,
  true from the delay's start until the sleep job ends) every 5 s (`IdleModel.RESUME_CHECK_MS`; a Timer does not run while
  the computer sleeps, so the first answers come within 5 s of the resume); two answers "false" in a row
  (`IdleModel.resumeReads`, `resumeMissed`: so that a signal already on its way is handled first) are the resume, and
  `afterResume` runs as if the signal had come (it locks a session found unlocked, refreshes the lock's clock, takes the
  inhibitor again). Nothing is asked while awake. While awake, a Timer checks every 60 s, without a process, that the
  inhibitor is held or being retried (`IdleModel.inhibitorMissing`) and takes it otherwise. Tests: `tst_idlemodel.qml`
  (`test_resumeMissed`, `test_resumeMissedWiring`), `tests/security/sleep_resume.sh` (the real module offscreen with a
  watcher that never sees the resume: handled once from logind's answers; nothing while logind still prepares for sleep;
  a control without the check stays asleep).
- No wall clock in `shell/security`: every delay is a Qt Timer. The lock ownership check skips Hyprland answers for
  500 ms after the compositor confirmed the lock (`Lock.qml` `secureGrace`, single-shot Timer; with `Date.now()` a clock
  step back turned the check off for as long as the step, review of 2dfd992); a Timer that is not running means no
  window, so the check stays on. The only `Date` left is the arrival time the held polkit sheet prints (`new Date()`,
  display only). `tests/security/lock_surfaces.sh` fails on any `Date.now`, `getTime`, `performance.now` or other
  `new Date(` in shell/security (comments excluded), with mutants.
- Sleep delay budget: the release timer was 4 s, below logind windows of 15 s that Omarchy ships
  (`InhibitDelayMaxSec=15`, because a lid close that reconfigures displays can take longer to lock). It is now derived
  from logind's `InhibitDelayMaxUSec` (`busctl get-property`, read once at start): window minus a fifth (at least 1 s),
  capped at 12 s, 4 s when unreadable (port of Omarchy's `omarchy-system-sleep-lock` `derive_budget_ms`, MIT). The delay
  still ends at once on a confirmed lock.

Owner check (real session, L2-12 addition): `systemctl --user kill -s SIGTERM grassfield-shell.service; sleep 3;
systemctl --user is-active grassfield-shell.service` → `active`; `systemctl --user show -P ActiveState
omarchy-sleep-lock.service` → `inactive`; `systemd-inhibit --list | grep -c Grassfield` → `1`, and no `Omarchy` line.
Fail-safe (owner, L2†, from a TTY or a terminal you can leave): `systemctl --user stop grassfield-shell.service;
systemctl --user start omarchy-sleep-lock.service` (stands in for the start-limit failure), then `systemctl suspend`
and wake: the Grassfield lock screen is shown before any content, and `journalctl --user -u omarchy-sleep-lock -b`
has no "suspending without a secure lock" line.

## Graceful exit while locked (SEC-18 / GF-029, DT-21)
Read in the sources (Quickshell v0.3.1, `quickshell-mirror/quickshell@v0.3.1`; Hyprland v0.56.2,
`hyprwm/Hyprland@v0.56.2`):
- `qs kill` sends an IPC kill: `IpcKillCommand::exec` → `EngineGeneration::quit()` → `destroy()`: the root object is
  deleted, then the JS engine is interrupted (`setInterrupted(true)`) and deleted. The Lock singleton is owned by the
  engine (registered in `SingletonRegistry`, no parent), so it is destroyed with JS interrupted: no binding of
  `Lock.qml` can run and set `WlSessionLock.locked = false` during teardown.
- `WlSessionLock` has no destructor that unlocks; its `SessionLockManager` child deletes the `QSWaylandSessionLock`,
  whose destructor sends `ext_session_lock_v1.destroy`, NOT `unlock_and_destroy` ("This will intentionally lock the
  session if the lock is destroyed without calling unlock", `src/wayland/session_lock/lock.cpp`).
- Hyprland 0.56.2 handles `destroy` like a dead client: `CSessionLock` is destroyed, the manager drops its lock state
  (lock surfaces gone, the "lockscreen app died" screen), and `PROTO::sessionLock->m_locked` stays true: only
  `unlock_and_destroy` sets it false (`src/protocols/SessionLock.cpp`). The session stays locked.
- SIGTERM: Quickshell installs crash handlers for SIGSEGV/SIGABRT/SIGFPE/SIGILL/SIGBUS/SIGTRAP only
  (`src/crash/handler.cpp`); SIGTERM's default action ends the process at once, which Hyprland sees as a dead client.
  Since ADR-0041 S2 both units set `QS_DISABLE_CRASH_HANDLER=1` (the integrator's nested run of e1a3ff4c): with the
  handler a crash 10 s or more after a start left the crashed process alive under a relaunched child, invisible to systemd
  (no restart, no `OnFailure=`); without it a crash ends the process on the signal, which Hyprland sees as a dead client
  and keeps the lock for, and which systemd counts as a failure (unlike SIGTERM, which leaves the unit inactive):
  `OnFailure=` runs, the unit restarts and the marker brings the lock back. Both units also set `LimitCORE=0` (the opus
  delta review of 122f8d67): the crash is recorded in the journal and no core file is stored, since a core of the
  security process may hold the typed password, and one of the UI the polkit and secret-sheet passwords. Exactly 0, the
  hard limit included, never `0:infinity`: a hard limit above 0 lets a same-user process raise the soft one with prlimit,
  crash the process and read the dump. The applications the shell starts (`uwsm-app --` from the Dock, Search and
  Launchpad, a scope in the shell's process tree) inherit the hard limit of 0: their crashes still give a notice, but no
  core file, a terminal opened from the Dock included (ADR-0041 S2: to revisit, by starting them through the user
  manager).
- Either way the restarted shell (`Restart=always`) finds the marker `locked` and takes the lock back.
Expected: locked in both cases. NOT VERIFIED at runtime until the nested `graceful-exit` step of
`tests/security/reload_locked.sh` runs (bare, outside the sandbox): (a) `kill -TERM`, (b) `qs kill --pid`; after each,
Hyprland lists `LOCK` on every monitor and nothing typed reaches the probe window; then the restarted shell reports
`locked`. No code change was needed for this item; if the step ever shows an unlock, the shell must refuse IPC kill
while locked (not possible in Quickshell 0.3.1) or the unit must restart it before input arrives.

## Nothing opens over the lock (GF-116, DT-08, DT-12)
macOS model: while the screen is locked only the lock screen exists; Spotlight, Mission Control, Launchpad, Control
Center, Notification Center, menus and the Dock do not open, and nothing waits behind the lock to appear at the unlock
except an authorization request. Hyprland already keeps rendering and the keyboard on the ext-session-lock surfaces; the
shell no longer relies on that alone:
- One predicate, `SessionState.refuses(surface)` (`shell/services/SessionState.qml`): true while `SessionState.locked`
  (bound in `shell.qml` to `Lock.locked`, i.e. locking, locked or authenticating; unknown states count as locked), with one
  log line `grassfield: <surface> refused: the session is locked`. Each entry point asks it first: `Popups.open` (every
  popup kind: Control Center, menu-bar menus, tray, Dock menus and stacks, About, Force Quit, confirm and notice sheets;
  `toggle`, `openCentered`, `confirm` and `notice` go through `open`), `Search.show`, `AppsController.show`,
  `Overview.show` (also its own `locked`), `Notifications.toggleCenter` / `openWidgetGallery`, `Dock.enterKeyboardMode`,
  the frozen screen (`CaptureFrozen.follow`, ADR-0066 A5: it also closes for a security sheet that may hold the keyboard) and its tools
  (`Capture.startTool`, ADR-0079 § 3.2), Draw on Screen (`CaptureDraw.begin`, ADR-0079 § 5: it too closes for such a sheet, and closing
  erases the drawing),
  the desktop's context menu and attribution card (`IconsView.openMenu` / `openAbout`), the widget menu (an Overlay
  layer with the keyboard, `DesktopWidgets` `onMenuRequested`; review of 1d2c856), and the window commands of IPC target
  `windows` (minimize, tile, arrange, tilePopover, nextOutput, hide, quit, cycleApp). The Switcher already refused
  (`Switcher.step`). Bindings, IPC calls, screen corners and gestures all end in these entry points, so all are refused.
  A security sheet that may hold the keyboard (`SessionState.securityKeyboard`) closes what holds it: Search, Apps, the Overview,
  Notification Center, the Dock's keyboard mode, the widget menu, the Plateaus' keyboard mode, the Layout Editor and the part picker;
  the menus and panels close with it too (`shell.qml`, `LockClient.sheetShown`). While a sheet is open, and until its key
  sink has gone too (`LockClient.sheetKeys`, `SessionState.sheetOpen`, a fresh state only), Search, Apps, the Overview, Notification Center,
  the menus and panels, the widget menu and the keyboard modes of the Dock and the Plateaus do not open (`SessionState.refusesUnderSheet`):
  the rest of a password is never typed in one of them. The Grassfield menu and its questions still open: they lock or end the session.
  Built in tiling step 3 (ADR-0036, `docs/specs/tiling.md` TL22-TL26, TL34): the tiling popover is popup kind `tiling`,
  opened only through `Popups.open` (services/TilingHover, on the plugin's `tile-hover` event or Super+Ctrl+L), and the
  `windows` functions `arrange`, `tilePopover` and `nextOutput` refuse first; the popover closes with every popup when the
  lock engages. Built in tiling step 4a (TL27, TL28): the Layouts section is part of the popover; the suggestions are popup
  kind `tilingSuggest`, opened only through `Popups.open` by services/TilingSuggest, whose `show` asks
  `SessionState.refuses("tiling suggestions")` first, then refuses them over the polkit sheet, a full-attention surface and
  the Dock's keyboard mode (`TilingHover.refusedBy`) and in place of any popup but the tiling popover; they close with every
  popup when the lock engages (and the suggestion is dropped: nothing reopens it after the unlock). Built in tiling step 4c
  (TL30): the shared-edge handle draws no surface; the plugin shows its cursor and takes its press only when the session
  is not locked, no foreign Exclusive layer or layer covers the point and no other window, titlebar or popup is in front
  of it (Hyprland's own pointer-focus hit test: the frontmost window under the pointer gets the click), and a drag in
  progress ends the moment the lock engages (Hyprland's session-lock event: the windows keep the boxes the motions before
  the lock reached, the handle's cursor goes, the release it owes is still cancelled); no input after the lock moves a
  window. The frame probe's loop records (the event loop's stalls and the plugin's own drag work, compositor.md FR54) follow
  its other records: kept only while a measurement records, never while locked, dropped when the lock engages.
  Built in tiling step 1 (plugin, defence in depth behind the shell's refusal): `hl.plugin.grassfield.tile` and
  `hl.plugin.grassfield.arrange` refuse while the session is locked (`tiling` notice with `reason:"locked"`, no window
  moves). Tiling step 2 adds no IPC function: the drags it tiles (Hyprland's own move, an app's toolbar or
  Super+drag) and the double-click on a resize border are pointer gestures Hyprland does not start on a locked session; the
  plugin checks the lock again when it would tile after such a release and then moves nothing. Tiling step 3:
  `hl.plugin.grassfield.move_to` refuses while the session is locked (`tiling` notice with `reason:"locked"`, no window
  moves); the `tile-hover` event and `hl.plugin.grassfield.tile_popover` (which only posts that event) change nothing by
  themselves: the shell refuses the popover (`TilingHover.show` asks `SessionState.refuses` first, and refuses it over the
  polkit sheet, a full-attention surface and the Dock's keyboard mode), and the plugin posts no hover while the session is
  locked, while another Exclusive layer than the shell's popups is mapped or while a layer covers the light (integrator
  review of 4ead6fb). Tiling step 4a: `arrange` with `zone` and `with` (a zone of the Layouts section, a pick of the
  suggestions) is refused while locked like every `arrange`; the suggestion in the `hyprctl grassfield-tiling` reply is read
  only by the shell after its own arrangement, and lists window addresses only (no titles, no contents). Tiling step 4b
  (TL29): `hl.plugin.grassfield.group_front` refuses while the session is locked (`tiling` notice with
  `reason:"locked"`, no window is raised) and for an unknown window (`reason:"invalid"`); it only changes the stacking
  order of windows already on screen (no move, no focus, no tile record). The shell sends it only through
  `Compositor.groupForward`, which asks `SessionState.refuses` first, from entry points the lock already refuses (a Dock
  click or tile, a Dock menu row, the app switcher, the Overview's choice, the menu bar's Window menu); a Dock menu row or
  Show Tile Group runs once the menu's surface is gone (`Compositor.runPendingActivation`), which refuses too when the lock
  engaged meanwhile (no Desktop switch, no restore: a restore is not refused while locked, GF-116; integrator review of
  cd74af2). lock_surfaces.sh checks these refusals and that every entry point goes through them, each with a mutation.
  No IPC function or popup kind is added; the groups the shell reads from the `hyprctl grassfield-tiling` reply are window
  addresses and group numbers only. Tiling step 6a (TL33, the Split View Desktop): `hl.plugin.grassfield.split` (Full
  Screen › Left or Right of Screen: a new Desktop shown, the window in its half) and `hl.plugin.grassfield.unsplit` (a
  Split View window's Exit Full Screen: back to its home Desktop) refuse while the session is locked (`tiling` notice with
  `reason:"locked"`, no Desktop is made or shown, no window moves) and for an unknown window, a side other than left or
  right, a window of no Split View Desktop or while the Stages strip shows (`reason:"invalid"`). The shell sends them only
  through `Compositor.split` and `Compositor.unsplit`, which ask `SessionState.refuses` first (the popover's Full Screen
  submenu and the Window menu, both refused surfaces while locked). A Split View whose picker ended without a second window
  fills through `Compositor.fillAlone` and `Compositor.tile`, which both ask `SessionState.refuses` first (integrator
  review of c7a6b6e, MAJOR 2: `tile` did not), and services/TilingSuggest computes no window to fill while locked (it
  sends the fill at the unlock). What the plugin does on its own after a member left (the other fills, an empty Split View
  Desktop shown goes back home) moves only windows of that Desktop and shows no new surface, and none of it happens behind
  the lock screen: the lock ends a pending picker, and the fill of a lone member or the end of an emptied Split View
  Desktop waits for the unlock (integrator re-review of e5bd9d2). The Split View Desktops the shell reads from the
  `hyprctl grassfield-tiling` reply are Desktop ids, output names and window addresses only. lock_surfaces.sh checks the
  four refusals and the fill path, each with a mutation; tests/shell/split_view checks them on the real singletons.
  Tiling step 6c (ADR-0036 D64-D68) adds no IPC function, verb or popup kind. The plugin's `titlebar-reveal` event carries
  an output name and a boolean only, and is never posted `true` while the session is locked (a full-screen titlebar is
  not revealed then); the shell only keeps the menu bar of that output in view with it. A click on the green light under the
  tiling popover runs `Compositor.unsplit` (which asks `SessionState.refuses` first) or Hyprland's own full-screen and Zoom
  requests, from the popover, a surface the lock closes and refuses. The plugin's gathering of a window left off every
  output after an unplug moves only that window, shows no surface, and waits for the unlock when the session is locked (as
  a Split View's settling, D55).
  Tiling step 6d (ADR-0036 D71, D72) adds no verb, event or popup kind: `hl.plugin.grassfield.unsplit` takes an optional
  second argument (desktop|fullscreen|replace, anything else `reason:"invalid"`), refused while the session is locked like
  every `unsplit` (`reason:"locked"`). The shell sends it only through `Compositor.unsplit`, which asks
  `SessionState.refuses` first, from the tiling popover and the Window menu (refused surfaces while locked). Replace Tiled
  Window's picker is the Split View picker of step 6a (its suggestion lists window addresses only). The Overview's drop rule
  only refuses drops.
  Tiling step 6e (ADR-0036 D73-D76) adds no verb, event field or popup kind: the feature `tiling-split-titles` only tells the
  shell's Overview to lay a Split View member out without a strip. A member's hidden titlebar is revealed and takes presses
  by the full-screen path (P6): never while the session is locked (`revealable()`), never under a layer popup or an Overlay
  layer, never a press of a button another device holds; its press and release are cancelled together. A member's drag by
  its revealed bar ends the moment the lock engages (the member back in its half; its release, still owed, stays
  cancelled and swaps nothing), and on another press or a pointer device gone. A window that leaves a Split View is placed
  below the menu bar only once the session is unlocked (D73 amended, review of #99). The development hook `overview dropProbe`
  (D76, the table above) answers "refused" outside development and only ever refuses or performs the Overview's own drop.
- When the lock engages each open surface closes: Popups, Search (its query is dropped), Apps, the Notification Center,
  the Overview (through its keyboard release), the Switcher, Dock keyboard mode, the desktop menu and card (the desktop
  lets the keyboard go), the widget menu. `Lock.lock()` also closes popups first.
- Polkit: a request that arrives while locked waits (macOS shows the authorization sheet after the unlock): the sheet is
  neither mapped nor given the keyboard until the lock is released (`SheetSession.locked`, which the security process binds
  from its own `Lock.locked` since ADR-0041 S3); text typed into an open sheet is dropped when
  the lock hides it. Nothing is answered meanwhile (polkit keeps the request pending; Cancel/Esc work once shown).
  A held request (it arrived, or was open, while locked, or arrived within 1 s after an unlock,
  `AuthDialogModel.heldAfterUnlockMs`, review of d8e654c) appears WITHOUT the keyboard (review of 1d2c856: keys typed right
  after the unlock, the end of the lock password or a Return, landed in its field): it says
  "This request arrived at <time>, while the screen was locked. Click the alert to answer it.", its field is empty, and
  it takes the keyboard only after a click on the sheet that comes at least 500 ms (`AuthDialogModel.heldGuardMs`) after
  it appeared (the click goes on to what it hit: the field, Cancel, Allow). Meanwhile, when it waited behind the lock or the screen
  saver, its keys go to the agent's sink (`AuthAgent.holdKeys`, `SecretAgent.holdKeys`; the audit of 2026-12-24, A10-15): Esc refuses it
  at once and every other key goes nowhere, neither to its field nor to the window underneath, which it covers. The notice goes with the
  click that gives the keyboard. Both delays are timed by Timers in the model
  (`noteUnlock`, `noteShown`; a monotonic clock), never by `Date.now()` (review of 6e24d36: a wall-clock step would stretch
  or end a hold); a click before the sheet was ever noted as shown does not count. polkit gives no program name to the agent
  (only the message, which names the program for pkexec). The screen saver holds a request the same way (ADR-0032, owner
  decision 2026-10-26: over the opaque saver an unheld sheet looked like the lock's prompt and took the keys at once): one
  that arrives while `SheetSession.saverShown` (since ADR-0041 S3 the security process's own count of the saver's idle time,
  `Idle.saverShown`, by the saver's rule `SaverModel.armed`: it reads nothing from the UI), or is open when the saver comes up
  (its field emptied), is held and says "…and waited while the screen saver was on" (or "…, while Grassfield was
  starting" when the saver counts as shown only because the security process has just started and has not seen the user
  active yet: `SheetSession.starting`, the opus delta review of S3, LOW); while the saver shows a press (any
  button) or the wheel on the sheet goes nowhere (the waking input), and when the saver ends the click guard starts over
  (`noteUncovered`), so no click in the next 500 ms gives the sheet the keyboard, whichever of the press and the saver's end
  comes first (such a click still reaches the control it hits, as after an unlock: Cancel at worst; Allow with an empty
  field does nothing). The saver keeps the keyboard meanwhile (the held sheet takes none). Fail mode: a wrong
  `saverShown` never releases a hold; a wrong false (the Binding lost) brings back a sheet that takes the keyboard over the
  saver, a wrong true holds every request and swallows every press on the sheet until the requester gives up (only the
  security host's Binding writes it, from `Idle.saverShown`; `lock_surfaces.sh` checks that it is the only writer in shell/,
  apps/ and ui/: no assignment, no other Binding or object property, no other quoted name). The count is only ever early,
  never late (the opus review of S3, MINOR-1): it leaves out the applications' ScreenSaver inhibitors (they reach the
  security process only as the UI's `idle inhibit` lease, which a lost `idle inhibit 0` or a same-user caller can keep),
  and it reads the saver as possibly shown from the process's start until the user is seen active (an input after a 1 s
  pause; Hyprland starts a new idle notification's timer from zero, so a process restarted during idle would read "no
  saver" while the UI's saver is on screen). It differs from the saver on the holding side only: while the UI is down, an
  application's inhibitor, the start, and the moment between the input that dismisses the saver and the compositor's
  activity report; `saver devShow` (dev only) is the UI's alone. Two requests close together (reviews of f513b3b and
  b5d7657): Quickshell 0.3.1 never queues; a request that arrives while one is open replaces it at once (the flow
  switches without `active` changing; the replaced one is abandoned, never answered, which fails closed), and one that
  arrives after the previous ended passes through no request. Both are held, "…right after another one": the replacing
  one with its field emptied and its guard started over, and, if the user was typing into the sheet, with the keyboard
  kept on a key sink, so the rest of a password and its Return reach neither field nor the window underneath; the next
  one within 1 s (`AuthDialogModel.afterRequest`) like one after an unlock. Whether a request is in the sheet is a flag
  (`flowShown`), never the previous flow read back (a reference to a destroyed flow reads null; review of
  9ad4307..b38618f); should Quickshell destroy the abandoned flow before it hands over the next one, the model's flow
  goes through null, the open request ends there, under the user's typing, so the sink lingers (below), and the next one
  is held as one right after another and keeps the sink (`authagent_flows.sh` test_01b). A replacement
  behind the lock or the saver keeps saying why it waited. The sink (checks of 38dbfe8 and c1ca44f): while it has the keys the sheet's field and identity
  rows are disabled (`AuthDialog.inputEnabled`; its `focusField` does nothing then) and any focus the sheet gets goes back
  to the sink (a press on one of its controls within the guard, the sheet focusing its field when it loads or after a
  failure, which a same-user process can cause by killing the helper, or the window activated with the sheet's scope
  focused, which is how a focus given while the window has no keyboard arrives), so no key reaches the held request's
  field until a click past the guard; Esc on it cancels the held request (fails closed). A request that ends while the
  sink has the keys (its requester gave up, or the request it replaced completed and Quickshell ended the current one),
  or that ends unanswered while the sheet has the keyboard (security counter-review of f9e24e1, LOW-1: its requester gave
  up, timed out or was destroyed while the user typed its password into its own field, and the rest of the password went to
  the window underneath), leaves the window mapped with the keyboard on the sink, until no key came for 1 s, at most 3 s
  (`sinkLingerMaxMs`), or a click, the lock or the saver; one that arrives meanwhile is held and keeps the sink.
  "Unanswered": the user neither sent a password nor cancelled since polkit last asked (`AuthDialogModel.answered`: set by
  `submit` and `cancel`, cleared by a failure, a new prompt or a new request, never when the request ends, so the agent
  still reads it then); a request the user answered gives the keyboard back at once (a first Esc in a field with
  text only empties it: not an answer). The linger is perceivable (LOW-3): where the sheet was, a card of the sheet's
  material says "Request cancelled" and "What you type is ignored for a moment." (fixed, translated text, nothing of the
  requester's; no control, no focus: a press on it reaches the backdrop, which ends the linger, and the keys stay on the
  sink; blurred like the sheet), only while the sink lingers (not over a held request's sheet). The sheet's blur region follows
  the sheet's entrance scale and is asked for from half its entrance fade (owner decision Q-47; UI audit of 2026-12-12, C3,
  O6), as every Mist surface that fades; the polkit and the secret sheets alike. Cut texts in the sheets and the notices are
  `ElidedText` (the whole text in a tooltip, R-8.5; T11), except the texts that come from outside the sheet, which show
  no tooltip: the caller's texts and the label of its check box, the polkit message, the secret sheet's title (it quotes an
  app's, a device's or a server's name), a network's username and an unidentified caller's executable path
  (the secret sheet's are checked by `tests/security/secret_sheets.d/sheets.qml` test_15d, which marks every outside
  field of each kind and walks the whole sheet; the polkit message by `tst_authdialog`), because the tooltip is drawn above the sheet, outside the caller's frame
  and over the field (R12 reviews of rc14); the lock's message stays a plain `Text` cut with an ellipsis, its whole
  text its accessible name (the lock draws the dark palette only and `ElidedText`'s tooltip follows the user's appearance,
  `tests/security/lock_palette.py`); their titles are at the title weight (T5). The window's `visible`
  and `takesKeys` read the base state only (`requestOpen`, `locked`, the hold, `sinkingKeys`), and `arrive` starts the
  linger from it too: through an intermediate binding (`shown`, `lingering`) a change could be read before that binding saw
  it, so the window went unmapped for a moment (a hidden PanelWindow is destroyed and made again, the compositor giving the
  keyboard to the window underneath until the new surface maps) or the linger's timers never started. `requestOpen` is the
  agent's own record of the request in the sheet, written only by `arrive` and never the model's `active`: at an end
  `arrive` first reads whether the window had the keyboard, sets the sink, then lets `requestOpen` go, and changes the hold
  after it (at an arrival it sets the hold before `requestOpen`), so the window never unmaps nor asks for the keyboard for
  a held request on the way, whichever binding sees the end first (in this Qt the agent's handler runs first, so the
  harness cannot tell the two apart: `lock_surfaces.sh` pins both). Upstream (for the upstream researcher; read in the
  0.3.1 sources, not run):
  the replaced request's flow and `AuthRequest` are overwritten without being deleted or answered (agentimpl.cpp
  initiateAuthentication), so they leak with the first helper session alive and its client waiting; a later cancel of it
  only logs a warning. Its completion can still end the current request (`isCompletedChanged` stays connected to
  `finishAuthenticationRequest`), which the linger above covers. Queuing a new request instead of replacing the open one
  upstream would remove the lever. Tests: `tst_authdialogmodel` `test_heldGuard` (with `noteUncovered`),
  `test_heldJustAfterUnlock` (real timers), `tst_authdialog` `test_11_heldNotice`, `test_heldJustAfterAnotherRequest`;
  `tests/security/authagent_flows.sh` (the real AuthAgent.qml with its Quickshell types replaced, `make_harness.py`: every
  flow order Quickshell produces, every way the focus can move while the sink holds, the linger and what ends it, with real
  key and mouse events; with `--panel`, in `FakePanel.qml`, a window made again each time it is shown and given the keyboard
  only once mapped, beside a window underneath, the end of a request under the user's typing in every order, the flow
  destroyed included (`window.qml` test_04: nothing typed after it reaches the window underneath, the window is never made
  again, the keys go there again after the linger; it fails on f9e24e1); `--mutants` brings back each defect the reviews
  found and checks it is caught: 26 mutants);
  `tests/security/lock_surfaces.sh` (wiring, the saver's Binding and that it is the only writer of `saverShown`, one place
  that gives the keyboard and three that take it
  back, three that set the hold, the stacking of the sheet and its two guards, each hold Timer used only in its own
  functions, the key sink, `typing` read first (with the end under the user's typing), the six places that release the sink,
  the places that focus the field and the sheet's disabled input, the linger's timers and its start, `visible` and
  `takesKeys` from the base state (`requestOpen`, written only by `arrive`, in its order), `answered` set and cleared only
  where it may be, the ended notice (only while lingering, fixed plain text, no input or focus), no `Date` in the hold
  functions, 57 polkit mutations). Seen on screen: NOT VERIFIED (L5; the ended notice too).
- Not refused, on purpose: the lock itself (`lock lock`, `lock lid`), volume/brightness keys and their OSD (macOS changes
  volume on the lock screen; the OSD is under the lock surface), notifications arriving (banners are under the lock surface;
  previews follow "Show previews").
- Plugin restore path (DT-12): `hl.plugin.grassfield.restore` still un-minimizes behind the lock and asks for a focus
  Hyprland refuses; the fix is a plugin work item, `docs/specs/compositor.md` "Work item GF-116".
- Fail mode: if the shell's `SessionState` wiring were missing, surfaces would open under the lock surface (Hyprland still
  shows only the lock and keeps the keyboard there); no path of this change can unlock or hide the lock.
Tests: `tests/security/lock_surfaces/shell.qml` (headless, the real Search, Apps, Notifications, Overview and Popups:
control open while unlocked, the tiling popover's own guard (refused over Search, Apps, the polkit sheet and the Dock's
keyboard mode, another window's popover closed first) and of the suggestions (refused in place of another popup and over
the same surfaces), all close at the lock, 19 popup kinds and every entry point refused
while locked, open again
after; mutants removing a refusal fail it), `tests/security/lock_surfaces.sh` (static: wiring, first-decision refusals,
close-on-lock, IPC routes, screen corners, the polkit sheet; mutation self-test). Nested (bare, outside the sandbox):
`tests/security/lock_privacy.sh` step `privacy` tries every surface over the lock and checks the captures (DT-08).

## Files opens apps the Gatekeeper way (GF-070, SEC-12, DT-10; amended 2026-11-08)
macOS model (Gatekeeper). Until 2026-11-08 Files refused every program, script and AppImage it was asked to open (GF-AUDIT-001
DT-10, commit e6e75bc3). The owner reported (2026-11-08) that no AppImage "or others" could be started from Files and that a
`.dmg` did nothing: too strict for a desktop. The rule is now Gatekeeper's (ADR-0011 amendment "Files opens apps the
Gatekeeper way"): opening a program runs it; a program that came from the Internet runs only after the user said Open in a
sheet that says where it came from; nothing is run silently because of a name. Grassfield Files decides itself, before KIO
(`KIO::OpenUrlJob::setRunExecutables(false)` stays on every job it starts; KIO's source is not on the host):
`apps/files/src/launchguard.{h,cpp}` `LaunchGuard::verdict(inspect(url))` for every item `FilesApp::open` gets (double-click,
File > Open, Ctrl+Down, the context menu; Return renames), before the scripted-test switch. It decides by content (the ELF
header, a `#!` line, the MIME type of name and content) and by the execute bit, never by the name alone:
- A desktop entry (named `*.desktop` / `*.kdelnk` / `.directory`, or of type `application/x-desktop`) is never handed to
  KIO, with or without the permission bit, wherever it is (review of a5646b8: KIO downloads a `Type=Link` target and runs
  the handler of the type the server announces, or the application in `X-KDE-LastOpenedWith`; the reviewer ran an
  attacker-chosen handler on a downloaded `.msi`). A web link (exactly one `Type=Link` and one http(s) `URL` with a host,
  like a `.webloc`) opens ITS ADDRESS in the user's default web browser (`x-scheme-handler/http(s)` preferred
  application, `ApplicationLauncherJob` with the URL), nothing else; with no default browser it is refused. Any other
  entry is refused, "app launcher": `Type=Application`, `Service`, a missing or unknown Type, an unreadable file, a link to
  a file or another scheme, and an ambiguous entry (a repeated `Type` or `URL`, also across repeated groups, or `URL` with
  `URL[$e]`: KConfig keeps the last value; or longer than the 64 KiB read). Unchanged by the amendment: a launcher that is
  not in an applications folder, run after a downloaded-file sheet, is a follow-up (KIO's Exec parsing would run it).
- A native program (`RunProgram`): an ELF file whose header says it is one (`ET_EXEC`, or `ET_DYN` with an interpreter or
  `DF_1_PIE`; a shared library or an object is a document for KIO), with or without the permission bit; AppImages (the
  "AI" 1/2 magic at offset 8 of the ELF header) are native programs. It is refused when:
  - its shown kind is a document's (`RefuseDisguised`): the MIME type Files shows for it (name first, as KIO picks the
    handler) is not Executable, Shared library, AppImage or unknown, or the types its cleaned name gives are not all of
    those, or the cleaned name's extension (after its last dot) is not plain ASCII. `LaunchGuard::cleanName` reads the name
    as the eye does: NFKC (fullwidth forms and the dots U+2024, U+FE52, U+FF0E become "."), then NFKD with every combining
    mark dropped; every format character, default-ignorable code point and blank glyph dropped (bidirectional controls, the
    braille blank U+2800, the Hangul fillers); the other full stops and dot lookalikes (U+3002, U+FF61, U+0701, U+0702,
    U+06D4, U+00B7, ...) read as "."; trailing spaces and dots removed; then NFC. A program has no business with a non-ASCII
    extension, so a lookalike letter ("pdf" with a Cyrillic er, "exe" in Cyrillic, a Greek rho) is refused without a
    confusables table (the UTS #39 skeleton would need ICU's i18n library linked directly: not done). Security reviews of
    0c51550e and 48475cf6: "Invoice.pdf " and + U+200B, "Invoice" + U+202E + "fdp.exe", a trailing U+2800, "Invoice" +
    U+2024 + "pdf", a Cyrillic er in "pdf" and trailing combining marks all ran without a sheet. A list of dot lookalikes
    can't be complete (second counter-review of fd5823de: U+A78F, U+16EB, U+1427 and U+10101, the UTS #39 lookalikes of the
    middle dot, and U+2022, U+2981, U+02D9, U+0F0B, U+2E30, U+2E3C, U+1803 and a combining dot below still ran), so the rule
    also fails closed (`LaunchGuard::documentTailAfterOtherThanDot`) for a program whose name ends in ASCII letters or digits
    (one letter at least) right after a character that is not an ASCII dot. What comes before those letters decides; a
    combining mark is judged with the character it sits on, so a decomposed "é" or "ẹ" is the letter it draws:
    - a letter of any script (U+A78F, a precomposed or decomposed dot below, an accented letter): refused only when the
      letters are a lure extension of 2 letters or more (`lureExtension`: pdf, doc, docx, xls, xlsx, ppt, pptx, odt, ods, odp,
      rtf, txt, csv, md, html, xml, json, epub, jpg, jpeg, png, gif, webp, heic, svg, mp3, mp4, mov, avi, mkv, webm, zip,
      rar, 7z, gz, tar, iso, img, dmg, pkg, deb, rpm, apk, jar, exe, msi, sh, py, js, ps, ai, kdbx, ofx, ts, qt, rm, crt, pem,
      p12, ovpn, url, kml, gpx, mbox, the long extensions
      below, desktop, backup...), or, for 3 letters or more, any user type (`userType`, from the shared MIME database:
      pictures, sounds, films and fonts; archives; PDF, PostScript, office and ebook files; shell, Python and JavaScript
      scripts; text documents such as logs, YAML, SQL and subtitles). Fourth check of fd5823de, m-b': refusing every document
      type there refused "Vidéo", "Météo" (".o"), "Démo", "Mémo" (".mo") and "Tiếng-Việt" (".t"); these run, and "Invoice" +
      U+A78F + "pdf", "Invoicẹpdf" and "photo" + U+A78F + "jpg" stay refused. Fifth check, v2: the lure list alone let
      "Photo" + U+A78F + "jfif", "Notes" + U+A78F + "log", "install" + U+A78F + "sh" and the like run; the user types close
      that. Developer types (gettext, Modelica, object files, troff, source code) are not user types, and two letters count
      only through the lure list, so "Démo", "Mémo", "Caméra" (".ra" is RealAudio), "Diégo" (".go") and "Système" (".me" is
      troff) run;
    - anything else (punctuation, a symbol, a space, a mark on no letter): refused when the letters name a document or an
      archive (1 to 5 that "x." plus them gives such a MIME type, or a long extension: torrent, sqlite, sqlite3, numbers,
      markdown, keynote, sketch, drawio, gnumeric, kdenlive, parquet, webarchive, flatpak, flatpakref, flatpakrepo), or, after a
      character outside ASCII, a lure extension ("App" + U+2981 + "desktop").
    It is read on the cleaned name and on the name as drawn: nothing folded or decomposed, so a "TM" sign stays a sign, every
    combining mark kept (third counter-review of fd5823de, m-b: the marks outside combining class 220, and "Movie" + a
    lookalike + "torrent", still ran), and the blank glyphs (the braille blank, the Hangul fillers U+3164, U+FFA0, U+115F,
    U+1160) drawn as a space, so "Invoice" + U+3164 + "pdf" reads "Invoice pdf" and is refused (fifth check, nit). So "photo.jpg", "notes.txt", "run.sh" or "setup.exe" with ELF program content,
    "Invoice" + any punctuation, symbol, mark or lookalike letter + "pdf", and "photo-jpg" never run (banner: "… it is an
    app, but its name makes it look like a document. If you trust it, rename it first."). The cost, accepted: a program named
    like "nvim-qt" or "qemu-img" (a document type after a hyphen) must be renamed to run from Files; digits only ("x86_64",
    "1.95"), a longer last word after a hyphen ("linux64", "signal-desktop", "timeshift-backup") and accented names
    ("Lecteur-vidéo", "Tiếng-Việt", "Créateur") are not affected. Every other name check (launcher, Windows, Java, AppImage, another system's app, remote) is
    made on the cleaned name too;
  - uwsm would read its path as a desktop entry (`RefuseLauncher`, `LaunchGuard::uwsmReadsAsEntry`: uwsm 0.27's MainArg takes
    an argument that ends in ".desktop" or holds ".desktop:" for an entry, so "…/Tool.desktop:run" would start the entry
    Tool.desktop beside it); `ProgramLaunch::Run::allowed` refuses such an uwsm-app command again at the start;
  - it is made for another computer (`RefuseIncompatible`: ELF class, byte order and machine against `/proc/self/exe`;
    IA-32 runs on x86-64);
  - it would run with other rights (`RefuseElevated`): setuid or setgid bit, a `security.capability` attribute, or Files
    itself running as root. Files as root starts nothing on any path (`FilesApp::refuseAsRoot` before a program, the
    Terminal, Java, the Windows handler, and Open With a program, an AppImage, a script, or a Windows or Java program;
    `Run::allowed` again at the start).
  Otherwise `LaunchGuard::plan` says what Open does first, and the sheet (`KioSheetsLogic.openProgram`, the window's sheet
  style, Return and Esc cancel) is shown when any of these holds:
  - its name can be drawn in another order (`LaunchGuard::bidiName`: LRM, RLM or ALM, an embedding, override or isolate
    control, or any strong right-to-left character, bidi class R or AL): always, approved or not, executable or not
    (`RunPlan::nameUntrusted`; macOS does not trust a name as drawn either). Fifth check of fd5823de, V1: an ELF named RLM +
    "pdf." + RLM + "Invoice" (or with ALM) is drawn "Invoice.pdf", and it ran without a sheet. The sheet writes the marks out
    ("<U+200F>pdf.<U+200F>Invoice": DisplayName.js and `FileLogic::displayName` write out LRM, RLM and ALM as they do the
    embeddings) and adds "Its name contains right-to-left text, which can change the way it is shown: it may not be what its
    name suggests." An ordinary Arabic or Hebrew program name gets this sheet on every open, never a refusal;
  - it came from the Internet: `user.xdg.origin.url` or `user.xdg.referrer.url` (what Chromium and Firefox write on a
    download; Grassfield had no quarantine mark of its own) on the file, or on a symbolic link's final target (a link follows
    its target's trust), and Files' approval `user.grassfield.approved` = `1 <inode> <mtime ns> <size>` does not name the
    file as it is now. Title "“Tool.AppImage” is an app downloaded from the Internet. Are you sure you want to open it?",
    "This app was downloaded from <host>." (the host only: no path, query or user name; a host whose labels mix scripts is
    shown in ASCII, "xn--…"). Files keeps these marks on what it makes from a downloaded file:
    - Expand of an archive that carries a download mark (the Archive Utility model; bsdtar's `--no-same-permissions` keeps
      the members' execute bits) completes only if every extracted regular file got the archive's marks, fail closed: the
      marks are written in the private staging folder before anything gets a real name, by `LaunchGuard::markTree` on a
      worker thread (`ArchiveJob::extracted`); entries are reached through descriptors (openat with O_PATH | O_NOFOLLOW, no
      link followed, nothing looked up by path twice); a file whose user bits lack read or write (0100, 0500, 0555) gets u+rw
      for the moment of the write and its mode back; a folder the user may not list or enter (0100, 0300) gets u+rx while
      its entries are walked and its mode back; there is no entry cap. One regular file left unmarked, a folder that can't
      be walked, a tree deeper than 256 folders or a cancel, and the staging folder is removed (its folders opened up
      first), nothing is kept, and a sheet says "“Kit.zip” couldn’t be expanded safely." (security review of 48475cf6:
      members of mode 0500 and 0555, members in folders of mode 0100 and 0300, and archives of more than 100000 entries were
      expanded with programs left unmarked). Until the final rename, nothing under a staging name (`.grassfield-expand-<8
      hex>`, and Compress's `.grassfield-compress-<8 hex>.zip`) is opened, run, listed or searched from Files
      (`RefuseStaging`, `LaunchGuard::insideStaging` on the item's path and on a link's target: "… can’t be opened while Files
      is still expanding or compressing it."; `FolderModel` lists nothing there, Open With refuses it, `FileSearch` skips
      it). Nor is it listed in its parent folder (hidden files shown or not), renamed, copied, cut, pasted, moved, dragged
      out, duplicated, trashed, deleted, aliased, compressed, expanded, given other permissions or dropped into
      (`FilesApp::refuseApplicationItems` with `stagingItem`: "… can’t be used while Files is still expanding or compressing
      it."; a drag's `uriList` leaves it out), so its unmarked programs can't be taken out from under the staging name (third
      counter-review of fd5823de, m-c). The staging names in use are recorded in `<state>/files-staging` (the boot, the Files
      process and its start time, the path; ADR-0020); a Files killed meanwhile leaves its line, and the next Files to start
      removes those items off the GUI thread (`ArchiveJob::sweepStaleStaging`: only an absolute path whose last name is a
      staging name, of the user's own). The registry is read whole (up to 64 MiB; a larger file is left untouched and nothing
      is recorded, swept or rewritten), the lines of live processes are never dropped, and at most 4096 lines are kept: a
      Compress or an Expand that can't record its staging name doesn't start ("… can’t be expanded here.") (m-d: the lines
      past 1 MiB were dropped on the rewrite). Every removal (a cancel, a refusal, the sweep) goes by descriptor
      (`LaunchGuard::removeTree`: openat and unlinkat, one folder descriptor open at a time and a stack of names, no link
      followed, each folder pinned with O_PATH and given u+rwx through its /proc/self/fd entry, the root included), so a tree
      deeper than PATH_MAX goes too (second counter-review of fd5823de, m2: such a tree, and a killed Files' staging folder,
      stayed behind unmarked); it climbs back through ".." only into the folder it came down from (device and inode recorded
      on the way down) and stops otherwise, so a part of the tree moved elsewhere meanwhile never makes it empty the folder
      that now holds that part (m-a: moving a/b into another folder during a removal emptied that folder);
    - a copy or move from a remote location (sftp, smb, ftp, http, a phone; `FilesApp::markRemoteCopies` on every tracked
      copy job) gets the source address, without user name or password, as its `user.xdg.origin.url`;
  - the user's execute bit is missing ("Opening it allows it to run on this computer."): Open sets u+x only (`fchmod`
    through the descriptor that was checked, mode `& 0777 | S_IXUSR`: never setuid, setgid, group or others), then checks it
    with `fstat`: a FAT, exFAT or fixed-mode NTFS mount that ignores the chmod (`Approval::ExecIgnored`) gets the copy below.
    That chmod moves the file's status time (POSIX; FAT's setattr too), so the file is inspected again after it and must be
    the same program (path, inode, modification time, size) with the status time `approve` saw right after its chmod; the
    copy is then checked against these fresh facts (second counter-review of fd5823de, R1: checked against the facts from
    before the chmod, every program on a FAT stick was refused as changed);
  - it can't run where it is (a `noexec` mount, or not executable on a read-only disk or in another user's file): Open copies
    it to `~/Applications` (made when missing; a free name "Tool 2.AppImage"; KIO's copy keeps the download marks), then
    checks that the source is still the approved file (inode, modification and status change times, size: the owner can set an
    mtime back after a same-size swap, not a ctime) and that the copy has its size (otherwise the copy
    is removed and nothing runs), allows and approves the copy and runs it ("Copy and Open").
  After Open the file is inspected again and must be the same file (path, inode, modification and status change times, size) and still a
  program; then `ProgramLaunch::approve` writes the approval (and u+x), through one `O_NOFOLLOW` descriptor, only while the
  identity matches. An approved, unchanged file never asks again; a changed one (other inode, time or size) asks again. A
  file system without user extended attributes keeps no approval and no download mark. A sheet never shows the system's
  error text: "It changed while you were deciding…", "It belongs to another user.", "Its permissions couldn’t be changed."
- The start (`ProgramLaunch::Run`): `posix_spawnp` of the program's absolute path (no shell, no argument), through the
  Dock's launch path (`grassfield::apps::scopedCommand`: `uwsm-app --` in a real session, ADR-0011), in its own session,
  every signal at its default, stdin and stdout on `/dev/null`, the home folder as its working folder (the folder apps
  started from the Dock have; macOS starts apps in "/"; never the folder it was opened from), Files' environment. Its error
  output goes to a datagram socket that Files reads for one second, 64 datagrams per wake-up at most, and closes after the
  second or at 16 KiB (later writes fail with ECONNREFUSED, never SIGPIPE, and never block the program); the child's pidfd
  tells its end and it is reaped. A
  start that fails within that second gets a plain alert (`KioPrompts::tell`): exec format ("… isn’t made for this
  computer"), a library the loader names ("A component it needs is missing on this computer (libfoo.so.1)."), an AppImage
  without FUSE (`libfuse.so.2`, "AppImages require FUSE", fusermount): `pacman -Qq fuse2` (read-only) decides between "This
  AppImage needs a system component (fuse2)." and "This AppImage couldn’t use FUSE on this computer." (no Store or Software
  Update path installs a library; never sudo); refused where it is (noexec, permission); an error code ("… quit right after
  it opened."). A crash (a signal) is grassfield-crash-watch's to tell.
- A script (`OpenScript`: executable, with a `#!` line or a script type) opens in the default text editor (text/plain's
  application, through Open With's path; none set: the Choose Application panel), as on macOS; it never runs by opening.
  Without the permission bit it is a document for KIO, as before. Open With lists "Terminal" last for one executable script on
  this computer (`applicationsFor(urls, true)`; never in Always Open With or Get Info): it runs in the session's terminal
  (`xdg-terminal-exec -- /bin/bash -c '"$1"; …omarchy-show-done…' grassfield-files <path>`, the path an argument, never
  command text; decision F-7; the script's folder is the terminal's working folder, as Terminal runs a .command file), after
  the same sheet when it came from the Internet ("… is a script downloaded from the Internet. Are you sure you want to run it
  in Terminal?") or when its name can be drawn in another order (`nameUntrusted`, every time; seventh check of fd5823de,
  m1'). A Windows or Java program's explanation sheet says it too.
- Windows programs and scripts and registry files (`WindowsFile`: `.exe`, `.com`, `.scr`, `.cpl`, `.msi`, `.lnk`, `.bat`,
  `.cmd`, `.ps1`, `.vbs`, `.vbe`, `.wsf`, `.hta`, `.reg`, by type and by name) and Java archives and Web Start files
  (`JavaProgram`: `.jar`, `.jnlp`) never run by opening: a sheet says "This file is a program for Windows; it doesn’t work
  directly on Linux." (or "This file is a Java program."). When the default application of its exact type is installed
  (Wine, Bottles: one that names the type itself, never one inherited from a parent type) or `java`/`javaws` is on the PATH,
  the sheet offers "Open with <app>" (Return and Esc cancel), with the download origin; Open checks the file again and opens
  it with that application (Java: `java -jar <path>` through the same start).
- Open With: any application may run what it is given (Wine, Bottles, java, an AppImage helper registered for
  `application/vnd.appimage`, a terminal registered for scripts), so Open With follows the open rule for programs,
  AppImages, scripts, and Windows and Java programs (`FilesApp::openWithChecked`; security review of 48475cf6, second
  counter-review of fd5823de, m3): never as root, never a remote program or a staging item (the open banners), and a
  downloaded one gets a sheet first, one per item, unless it was approved as it is now, and a program whose name can be
  drawn in another order (`nameUntrusted`) gets it every time, downloaded or not, approved or not (sixth check of
  fd5823de, m1): "Open with <app>" for a Windows or Java program; for a program or a script `KioSheetsLogic.openProgram` with the application's name ("“Tool.AppImage” is an
  app downloaded from the Internet. Are you sure you want to open it with <app>?", Return and Esc cancel). Open writes the
  approval for a Windows or Java program (only such an application runs it); for a program or a script it covers that open
  only (no execute bit, no approval: the next Open With asks again, and a double-click has its own sheet). The text editor
  Files picks for a script it opens is Files' own choice and asks nothing.
- Another system's app (`ForeignApp`: `.dmg`, `.pkg`, `.mpkg`, `application/x-apple-diskimage`): "This file contains an app
  made for another operating system, which can’t work on Linux.", with Search the Store (Grassfield Store's
  `--page=search:<the file's name without version and platform words>`) when the Store is there. The text never names that
  system (tests/ci/ui_names.py: no Apple trademark in the UI).
- Remote items (a share, sftp, a phone, the Trash): desktop entries are refused, other systems' apps explained, and Windows,
  Java and AppImage names refused with "… can’t be opened from here. Copy it to a folder on this computer first."
  (`RefuseRemoteProgram`: nothing is ever downloaded and run); everything else goes to KIO as before (which never runs a
  remote executable). A copy made by Files carries the source address as its download mark (above).
- Opened as before: folders, documents (also with the permission bit: every file of a FAT/NTFS volume has it), scripts
  without the permission bit (text, in their editor, as KIO and macOS do).
- Refusals are one banner (several: "%n items were not opened."); the journal gets one line per decision, never the file's
  contents: `grassfield-files: open <decision> (<kind>): "<name>"[ from <host>]` (decisions: refused, run, asked, approved,
  canceled, changed, explained, in the text editor, run in Terminal, failed); names and hosts have their C0, C1 and
  bidirectional control characters and quotes replaced (`LaunchGuard::logName`).
- Limits: the download mark is only as present as the browsers and Files make it: a file fetched by another tool (curl, a
  chat or mail client), extracted by another archive tool, or copied from a FAT volume (every file executable, no attribute)
  carries none, and a program there that is executable runs at once, as it would from a terminal. Between the last check and
  the exec the program is named by path (the residual race needs write access to its folder, i.e. the user's own rights).
- The Applications location (`grassfield-apps:/`, macOS: Finder's Applications) is the one place where Files starts an
  application, and it is not an exception to the rule above: its items are not files and have no path. They are the virtual
  urls `grassfield-app:/<id>` of the apps the shell's Apps grid lists (`ApplicationsLogic`); double-click, Ctrl+O/File > Open and Ctrl+Down call `FilesApp::launchApplication` instead of `FilesApp::open` (`BrowserTab.activate`/`openSelection`), so
  no `.desktop` file of a folder is ever handed to KIO and `LaunchGuard` is not bypassed for one. The id must resolve to an
  INSTALLED service in KDE's database (`KService::serviceByStorageId`); the process is started the way the shell's
  Apps grid starts an entry (`Apps.launchNow`): the service's `Exec=` split and stripped of its field codes
  (`ApplicationsLogic::launchCommand`, no URL argument, no shell), behind `xdg-terminal-exec` for `Terminal=true` (KIO's job
  would ask KDE's terminal setting, konsole, absent on Omarchy), under `uwsm-app` in a real session (`apps/appscope.h`); an
  entry with no `Exec=` is left to `KIO::ApplicationLauncherJob`. The list itself is built on a worker thread, every
  `.desktop` is opened without blocking and only if it is a regular file, and at most 5000 folders are walked. `GRASSFIELD_FILES_NO_LAUNCH` blocks it. Open With
  is not offered for these items and `FilesApp::openWith`/`applicationsFor` refuse them (a desktop entry is not a file to
  open with another app: Kdenlive was offered for `*.kdenlive`). An absolute `Icon=` of an entry is read only if it is a
  regular file within 8 MiB under the shell's allowed roots, read from the descriptor that was checked (`ApplicationsLogic::
  readIconFile`; a FIFO hung the GUI thread), and then decoded by `AppIcons` (`apps/files/src/appicons.h`) on a worker
  thread of the image://appicon provider (the theme provider image://icon stays synchronous: Qt calls an asynchronous one off the GUI thread and QIcon is not thread-safe), never on the GUI thread: only PNG (magic bytes; the header size must be within 1024 x 1024
  before the pixels are decoded; a 64 MiB allocation limit) and SVG (UTF-8, at most 512 KiB, 64 levels, 64 `<use>`, and
  nothing that names another file: no DTD, entity, processing instruction, script, foreignObject, `<image>`/`<feImage>` at all (QtSvg opens even `#name` as a file relative to the cwd), a `<use>` of an element that holds a `<use>`, `href` other than `#id`
  (a data: image included), `xml:base`, CSS `url()` other than `#id`, at-rule or escape). Every other Qt image plugin (PDF,
  TIFF, ICNS, JPEG, ...) is refused; the shell's out-of-process `image-copy.py` is not available to Files. Qt 6.11's SVG
  reader follows `<image href>` to any file and has no option against it (probed with `QtSvg::Options`: a href to a FIFO
  blocks with every option), so the document is checked before Qt sees it. A refused icon shows the generic application
  icon. The decode itself runs OUT OF PROCESS (`AppIcons::loadIsolated`): the checked bytes go to a child of the Files binary
  (`grassfield-files --decode-icon <w> <h>`, stdin to a PNG on stdout) with RLIMIT_AS 3 GiB, RLIMIT_CPU 10 s, no core file and
  PDEATHSIG; the parent only decodes the PNG its child made. A decode that has not ended after 3 s is killed (generic icon, not
  tried again in the run) so a slow icon cannot starve the others; `aboutToQuit` kills every child and waits at most 3.5 s
  for the 3 workers (a start's 2 s plus the 1 s after the kill), and joins the Applications listing thread within the same
  bound. An `atexit` hook does the same for an exit that skips `aboutToQuit`; it is registered again after the first decoder
  starts, so it runs before the statics a decode creates. That narrows the exit race without removing it; Files never calls
  `exit()`, so a normal quit goes through `aboutToQuit` (an in-process decode crashed Files at exit, SIGSEGV in QtSvg, round 4
  review). SVG work is bounded too: at most 5000 elements, and no `url()` inside a `<marker>` or `<pattern>`
  (a marker using a marker took 7.5 s at 300 x 300 vertices and over 2 minutes at 3000 x 3000). Limits that are NOT static: other
  multipliers pass the allowlist (a mask under 60 `<use>`, filters, deep gradients); only the child's 3 s deadline, 10 s CPU limit
  and memory limit bound them, by design. The child reads the icon to EOF (up to the 4 MiB cap), so icons over the 64 KiB
  pipe size decode; `tst_imageproviders.cpp` writes a 270 KB PNG and a 100 KB SVG in pieces. Of the 31518 SVG icons
  installed here the rule accepts 28128, the same as before; none of them has a `<marker>` element (the 25 marker icons of the
  review were not found under /usr/share/icons). Tests: `tst_imageproviders.cpp` (deadline, no starvation, shutdown kills the
  children, quit during a decode in a child process: normal exit code, no signal, with and without `shutdown()`),
  `tests/unit/files/tst_appicons.cpp` (FIFO named by hostile SVGs in 14 spellings, a PDF named .png, JPEG/GIF,
  an 8100 x 8100 PNG, a header claiming 20000 x 20000, valid PNG and SVG). Copy puts the entry's file on the clipboard; Cut, Rename, Trash, Paste into it and drops are refused
  with the permission message.
- Used By… (docs/specs/files.md "Used By") reads `/proc` for the processes of the account that hold an item open
  (`UsedBy::holders`): their links (`cwd`, `root`, `exe`, `fd`), `maps`, `comm` and `cgroup`. It opens none of the files, asks for no privilege,
  shows only a program's name and its number, never what else it has open, and sends no signal: stopping goes through the
  shell's Stop an App. Tests: `tests/unit/files/tst_usedby.cpp`.
- The desktop already never runs `.desktop` files (`DesktopFiles.qml`, DT-11). The shell's `gio open` / `xdg-open` paths
  (Search results, Dock stacks) hand files to their MIME handler; not changed here.
Tests: `tests/unit/files/tst_launchguard.cpp` (verdicts and plans; DT-10 on real files as amended: `t.desktop` executable
and not, `Invoice.pdf.desktop`, web links to the browser only (the review's `.msi` link with `X-KDE-LastOpenedWith`
included), repeated keys, an oversized entry, `.directory`, file links, an unreadable entry; scripts with and without the bit
to the editor or KIO; a copied `/usr/bin/true` (runs; without the bit the sheet allows it), named `photo.jpg`, `notes.txt`,
`run.sh`, `setup.exe` (refused), through a link (the target decides) and a link named `report.pdf` (refused), with another
machine (refused), setuid (refused); a downloaded fake AppImage asked about until approved, a forged approval of another
identity ignored, asked again after a change, a link to it following its trust; `.exe` by name and by content, `.jar`, an
"AppImage" that is no ELF program, `.ps1`, `.vbs`, `.reg`, `.jnlp`, `.dmg`, a folder; remote items by name; the ELF parser
on synthetic headers), `tests/unit/files/tst_programlaunch.cpp` (the failure a first second shows, the approval through one
descriptor, `~/Applications` and its free names), `tests/unit/files/tst_fileslaunch.cpp` (FilesApp::open in a scratch home
with real programs, `launch_fixture.cpp`: a native program runs in its folder without a sheet; a downloaded non-executable
fake AppImage asks, Cancel runs and changes nothing, Open allows and runs it, approved it runs without a sheet, changed it asks
again; a link follows its target's trust and one named as a document is refused; FUSE 2 missing, a missing library and
another computer's program get their alert or banner, a program that stays gets none; a script never runs by opening,
Terminal is listed for an executable script only and asks when downloaded; a remote AppImage, a `.dmg`, an `.exe` and a
`.jar` are explained and never run; after the security review of 0c51550e: a program from a downloaded zip and tar.gz asks
after Expand, a program changed while its sheet is open does not run, the copy into ~/Applications runs the copy and leaves the
original, Open With > Terminal hands the terminal the path as bash's argument, Open in the Java and Windows sheets runs
`java -jar` and the handler (recorders on the PATH), a remote copy gets its source address as its mark; the unit tests add
cleaned names, uwsm's entry names, mixed-script hosts, marks copied through no link), `tests/unit/tst_fileskiosheets.qml` (the sheets' texts and buttons; Return and Esc
cancel, only Open runs), nested `tests/apps/files_dt10.sh` (bare: pass 1 with the launch switch on, the three launchers
refused and the script stopped at the switch, nothing reaching a launch; pass 2 without it, a downloaded program's sheet
answered with Return, and the marker the launchers, the script or the program would create never appears).

## Documents of a server (ADR-0093)

Files' process that sends a server's documents back (`grassfield-files --server-documents`, `grassfield-server-documents.service`) runs
without the person, so it is bound to what the person chose:

- **To whom.** By itself it speaks only to a server that proves who it is (SFTP: the known host key; WebDAV over https: the certificate), or,
  for SMB, FTP and WebDAV over http, only while the connections in use are exactly those the document was opened over, tunnels included,
  whoever started them, each by its device and its addresses (a VPN that goes down, or stays up without an address, leaves the name to the
  network of the place; one without a device, such as IPsec by hand, is not seen): the same profile of
  NetworkManager and the same hardware address of the gateway, and for a wireless network without a key the same stay. A network that
  can't be told from another is none. Elsewhere no connection is made at all, so neither the document nor a proof of the password leaves;
  the person can send that version once from the notification, which names the server. A connection that changes on the way stops it.
- **With what.** The tries it makes by itself ask no question (KIO's `no-auth-prompt`); a server's key or certificate is accepted in Files only.
- **Until when.** The copy, private to the person, is deleted only after the server's file was read back equal, over such a network.
- **What is kept.** The record holds the address without its password, and the network as a digest.
- **What it starts.** Show Document and Open the Server start Files in a unit of its own (`systemd-run`), outside this one's limits.
- The lock that holds back the sleep during an operation (`sleepblock.h`) gives logind one general sentence: every account can read it.

Tests: `tests/unit/files/tst_serverdocuments.cpp` (stand-in servers, one of them speaking WebDAV: not one connection reaches it),
`tests/unit/files/tst_filesaway.cpp`.

## Connect (ADR-0103)

Off by default, and off it runs nothing and opens no port. On, KDE Connect's engine listens to the private networks (`grassfield-connect-helper`, ufw)
and `grassfield-connect` decides what each paired device may do: every plugin of the engine is closed unless a switch of `Policy.cpp` opens it, and a pairing needs an
answer here. The lock closes the clipboard, files and links, the session's list, the pointer and the keyboard; a password sheet (`SessionState.authorizing`) closes the
pointer and the keyboard as well; without the shell the session counts as locked. The rules, the protocol of the shell's socket, the points for the review and the tests:
`docs/specs/connect.md`, "Security (R12)".

## Passwords (ADR-0114, ADR-0120, ADR-0125; R12 review required)

`apps/passwords` reads and writes passwords of the Vault for the person. The rules are in `docs/specs/passwords.md`; what a reader of the code should hold it to:

- **What it can meet.** Three searches of the Secret Service and one filter (`passwordlogic.cpp`, `searches`, `codeSearch` and `entryOf`), before anything else sees an item: the logins of websites that Sanaga keeps, the network places, and the keys of the one-time codes. Sanaga's own secrets are out.
- **When a password leaves the Vault.** `Vault::secret` is called from four files. `passwordsapp.cpp`, `codes.cpp` and `devices.cpp`, behind `confirmed()`: polkit's `org.grassfield.passwords.reveal` (`auth_self_keep`, active session only), `org.grassfield.passwords.export` for an export,
  `org.grassfield.passwords.devices` for the password of the file between devices and `org.grassfield.passwords.setup-key` for the key of a one-time code (`auth_self`: every time; a yes to one is none to another), asked with `CheckAuthorization` for the process's own name on the system bus. `sync.cpp`, without a question once the person turned the file on (below). Any answer but a yes reads nothing. The authorization sheet of `shell/security` asks as for any other action, and nothing there changed.
- **The file between the devices** (off at first). A third action, `org.grassfield.passwords.devices` (`auth_self`: every time), turns it on and off, and shows or copies the file's password. From then on `sync.cpp` reads the passwords of the websites without a question, in the app and in
  `grassfield-passwords --sync`, and writes them only to a KDBX 4 file whose password is in the Vault, in an item no list meets. `kdbx.cpp` reads a file that comes from elsewhere: bounds before memory, codes before content, no document type; a file it does not
  understand whole is not written. A file beside it with the name of a conflict's copy may be anybody's: its key never costs more than the file's own, it is counted before it is looked at (after three runs that ended there it is left alone), and all of them have 30 s. One that is an older version of the file, put there by somebody who cannot open it, changes nothing: what it says is older, and a deletion that came after stands. The short run reads nothing in a locked or hidden session, never prompts, has no network family, no core and no swap (`grassfield-passwords-sync.service`), and logs the kind of a trouble only.
- **What a synchronisation may delete.** Only a login that the state knows on both sides, by an item with the same number and the same date of making (or the same name), and only up to the version that whoever deleted it knew, by its date or by what the recycle bin has; never for a file older than one that was seen; never without an answer when more than five are gone from the Vault, when nothing known is left in it, when a login of it is older than it was, when two or more of those that are missing were made after the last known change of the others, or when more than five that are more than half are gone from the file. The answer is for one run, and for the logins that the question counted when it was given: what else is missing by then, in a Vault or a file that was replaced meanwhile, is asked about in its turn. Two entries of one login become one, with every version in its history.
- **The one-time codes.** A key is an item of its own (schema `org.grassfield.OneTimeCode`), that Sanaga's searches and the synchronisation's do not match. `reveal` gives the digits, that are worth 30 s; only `setup-key` gives the key. No path for a password takes the item of a code (`isPassword`), the export and the check read the logins alone, and
  no addition, import or renaming writes over a key (the Vault is asked for one of these names just before), and none is kept before its address was read back (`otpAddress`). What is typed, pasted or read in a picture is bounded before it is decoded (`otp.cpp`, `otppicture.cpp`, and `otpmigration.cpp` for the export code of another app: a small reader of its fields, that refuses what it does not know); the picture is decoded in the app, by the plugins of five formats, which are the only ones that are given the file, and zbarimg reads grey points on its standard input and is asked for nothing but the text on its output (`apps/recognition.h`). qrencode gets the address the same way. Neither program is given a name or a key as an argument.
- **What the confirmation is.** A question to the person, not a barrier between programs: any program of the session can ask the Secret Service while the Vault is open.
- **Where a password goes.** The window (30 s at most, with the keyboard, session unlocked), the clipboard (marked for histories, 60 s, emptied by a lock), a CSV file asked for (mode 0600), the encrypted file between the devices. Never a log, an argument, an environment variable, a D-Bus error or a file of the app.
- **The process.** No core file, not dumpable, the class in `protected-classes.txt`, `GrassfieldInput::keepSecrets()` for its fields (the key of a code is typed in one), refused in a development run on any bus but a private test one.
- **What comes from outside** (a CSV file, the names of an item, the names in the address of a one-time code) is bounded and drawn as plain text; an address is opened only when it is `http` or `https`.

Tests: `tests/unit/passwords`, `tests/integration/passwords_vault.sh` (the real gnome-keyring), `tests/integration/passwords_kdbx.sh` (KeePassXC, pykeepass), `tests/ci/passwords_sync_off.py`, `tests/unit/tst_passwords.qml`.

## Passkeys (ADR-0117)

Off by default, and off nothing runs: a socket of systemd's waits, `/run/grassfield-passkeys/broker.sock` (0666). On, `grassfield-passkeys` (a user unit) is a FIDO2 security key for the browsers. Three things for the review:
the broker, a system service that has `/dev/uhid` from systemd and nothing else (`packaging/passkeys/grassfield-passkeys-broker@.service`), makes one device with a descriptor that is its own, passes reports of
64 bytes, never a file descriptor (`AcceptFileDescriptors=no`), and serves the person on the screen alone (`SO_PEERCRED`, logind); the polkit action `org.grassfield.passkeys.use` (`auth_self`, never kept), which the program asks about itself before each creation and each signature, and whose
answer without a question is refused; the private keys, in the Vault, read after the proof and never printed. A locked session signs nothing. The threat model, with what is not protected, is in ADR-0117; the
rules and the tests, in `docs/specs/passkeys.md`.

## The phone as a camera (ADR-0119; R12 review required)

`apps/phone-camera` opens a port to the local network while the person uses their phone as a camera or a scanner. The rules are in `docs/specs/phone-camera.md`; what a reader of the code should hold it to:

- **When it listens.** From the person's request to its end (`main.cpp`, `desk.cpp`): the shell holds its standard input, and the lock closes it (`shell/services/PhoneCamera.qml`). No unit, no autostart.
- **Where.** The private and link-local IPv4 addresses of physical cards and of the one in use (`network.cpp`), a port of Connect's range. It changes no rule of the firewall.
- **Before a request is believed.** `server.cpp` and `request.cpp` read bytes of anybody: TLS by Qt and OpenSSL, then a parser that takes `GET` and `POST` with a length, bounded in size, headers, time and connections (`bounds.h`). An address has eight connections,
  all of them thirty-two, and one that has not shown the code makes room for the next. `gate.cpp` compares the token and the session word in constant time, and ties the session to one address.
- **What is decoded.** JPEG by libjpeg through Qt, after its size and its scans were read from its head and its marks, within a time of the processor; a PDF is not opened, only recognised (`picture.cpp`, `documents.cpp`).
- **What a flaw could reach.** `sandbox.cpp`, before the first connection: Landlock and a filter of the system calls written there, no new privileges, no core, a memory limit. What stays: the system's files to read, new files in Downloads, the loopback devices to
  write, the connections that are open. **Where v4l2loopback is not installed, one of these is PipeWire's**, and through it the session's other nodes, the microphone included. The whole list is in ADR-0119, "What the program may do once it listens". A new thing that the
  program needs is opened before `confine()`, never allowed after it.
- **What the shell believes.** `shell/services/PhoneCameraLogic.js`: a line only where it is expected; names of documents, which the shell puts in the folder it gave itself and opens only as files, not links; no command. The program is killed 2 seconds after its end, and
  dies with the shell.
- **What it writes.** `documents.cpp`: names of ours, new files in Downloads, so many and no more, with room left on the disk; the certificates with their keys, 0600 in a 0700 folder (`certificate.cpp`).
- **What the certificate is worth** against somebody who takes this computer's place on the network, and what it says to who only connects: ADR-0119. The panel says to use a network one trusts.

Tests: `tests/unit/phone-camera` (hostile requests, the gate, the limits, what the confined program still reaches), `tests/integration/phone_camera.sh` (strangers and crowds of them, a second phone, what is too big or too slow, the death of the shell),
`tests/unit/tst_phonecamera.qml` (what the program may not say), `tests/shell/phone_camera.sh` (the lock, a program that stays, a link).

## Upstream base (GF-031)
Forks reviewed against Omarchy **v4.0.6** = `basecamp/omarchy@237f1b4071a0bff2296c6d740ba2b9fd695ebfa0`, the installed
package since 2026-11-03 (4.0.6-1; previously 4.0.4 = `c668141e9c42b13c80c9ca4ea108e11708c5e8a5`), and against
**v4.5.0** = `basecamp/omarchy@ac2690cd7be4f47e4a255f5e2e78d904d436b068` (tag v4.5.0, 2026-11-05; the minimum stays 4.0.6:
every fork works with both):
- v4.0.6 `currentlyLocked()` ("A property binding that missed a change notification once reported locked after an
  unlock, and a lock request before suspend then took that for done and never locked the session"): **ported** as
  `Lock.currentlyLocked()` / `Lock.currentlySecure()` (state machine storage via `LockController.currentState()`,
  `WlSessionLock.secure` read at the decision, the `verified` flag). Used by `lock()`, `restore()`, `checkStranded()` and
  the before-sleep release in `SleepInhibitor` (was the `Lock.secure` binding).
- v4.0.5 (`94a8fbc2d67eec5673c7f16b8c5e8a9c8452ffdc`) stranded-lock check skips the takeover while any other
  `quickshell|qs|hyprlock` process of the user runs (`omarchy-hyprland-session-lock-stranded "$PPID"`): **not ported**.
  Omarchy's problem is a shell that takes a live lock over and then strands it on exit; here a takeover only ever keeps
  the session locked, the ownership check re-locks after the foreign release (`foreign-restart`, ≤ 150 ms), and an exit
  is followed by a restart that restores from the marker. The process test would also block the recovery of a dead
  client's lock whenever another Quickshell instance of the user runs (the nested dev session always has one).
- Polkit: v4.0.5/4.0.6 changes are `Commons.Color` renames (Qt 6.12) only; identity selection, cancellation and the
  agent registration are unchanged; nothing to port.
- Idle (corrected by the re-pin below): v4.0.6 makes a timeout of 0 mean "action disabled" (`IdleModel.firstIdleTimeout`,
  the monitor's timeout at least 1 s), ends a running cycle when both timeouts become 0, and sets the lock timer's
  interval once per cycle instead of binding it ("a bound interval would restart a pending timer from the moment
  shell.json changes, locking early or late"). **Not applicable**: Grassfield has one timeout (`lock.idleMinutes`, 0 =
  never: `timings().enabled` false disarms the monitor, whose `onEnabledChanged` runs `update()` and stops the lock
  timer), the monitor's timeout is at least 1 s, and the bound `lockTimer.interval` is `DIM_LEAD_SECONDS` for every
  enabled setting, so a settings change never changes a pending lock timer (pinned by `tst_idlemodel.qml`
  `test_lockDelaySameForEverySetting`). A timeout change re-arms the monitor (see `rearming` in `Idle.qml`), which
  restarts the idle count: the lock comes the new timeout after the change rather than after the last input (later by the
  time already idle), and only when the setting changes without input (changing it in Settings is input).
- **4.0.4 → 4.0.6 re-pin (2026-11-03, the owner's machine on omarchy 4.0.6-1)**: the five drifted files are
  byte-identical to `237f1b40` (sha256 of the installed file = the upstream file at that revision; the 4.0.4 pins =
  `c668141e`). `plugins/lock/Service.qml`: the `currentlyLocked()` port and the stranded-lock decision above stand; its
  other changes are the `Commons.Color` qualifier and `isLocked()`/`status()` IPC reading `currentlyLocked()` (Grassfield
  has no `isLocked` IPC; `status` is a dev hook); PAM service, fingerprint and the auth flow unchanged.
  `plugins/services/idle/Service.qml`, `plugins/polkit/PolkitAgent.qml`: as above. `default/pacman/pacman-stable.conf`:
  `[omarchy]` moved first; `grassfield-channel.sh` already appends `[grassfield]` after the last repository (ADR-0033
  a.1). `bin/omarchy-update-keyring`: `pacman -Sy --needed archlinux-keyring` instead of a forced reinstall; the trusted
  Omarchy fingerprint `40DFB630FF42BCFFB047046CF0134EE680CAC571` and the keyserver trust step are unchanged;
  `grassfield-update-helper` already uses `--needed` and the same `GU_OMARCHY_FPR`. No security module change.
- **4.0.6 → 4.5.0 review (2026-11-05, `ac2690cd`; the four pinned files differ, `omarchy-hyprland-session-locked` is
  byte-identical)**. Classification for the forks and for the stand-ins Grassfield puts on PATH:
  - `shell/plugins/lock/Service.qml` → `Lock.qml`: **PORT, in part**: the fingerprint pacing ("Fingerprint pacing" below).
    Unchanged: the PAM services (`omarchy-lock-password`, `omarchy-lock-fingerprint`) and the `lock` IPC contract (`lock`
    answers `ok`, `missing-pam` or `failed`; `status` keeps `secure` and `requested` and adds `fingerprintUnavailable`, which no
    Grassfield caller reads). NONE: `IpcHandler` → `ShellIpc` (an `IpcHandler` that also answers on Omarchy's own socket,
    used only by Omarchy's `omarchy-shell` wrapper, which the Grassfield stand-in shadows), i18n and right-to-left mirroring
    (the Grassfield lock view is its own), the video wallpaper poster and the wallpaper pre-decode (the Grassfield backdrop
    is `LockStills`, ADR-0040 step 4a), the blank run-up after a resume (Omarchy's lock blanks after 5 s; Grassfield's
    display power-off is Idle's 30 s monitor). Not ported: the fprintd probe (`fprintd-list` at start and after a failed
    start, `FingerprintModel.classifyProbe`): a process the security singleton would start, beyond its building blocks; the
    backoff does its job here (no enrolment, no daemon or no reader: one attempt every 40 s at most) beside SEC8's PAM file
    test, and Grassfield has no fingerprint indicator for it to feed. The 20 s reach timeout is ported too (opus review of
    59a576f1, MINOR 1: without it a claim that never prompts kept the lock's fingerprint until a resume or an unlock). Not
    ported: the input nudge (a wake offers the reader at once), the wall-clock sleep detection (no wall clock in shell/security: logind's
    PrepareForSleep through `SleepInhibitor.afterResume`), retries after MaxTries (Grassfield keeps the reader off until
    LOCKED anew: the password after repeated wrong fingers, the macOS model), and the "fingerprint unavailable" notice on the
    lock screen (a UI addition, proposed separately).
  - `shell/plugins/services/idle/Service.qml` → `Idle.qml`: NONE (`IpcHandler` → `ShellIpc`, the `qs.Commons` import).
  - `shell/plugins/polkit/PolkitAgent.qml` → `AuthAgent.qml`: NONE (i18n, `PolkitModel.authorizationLabel(message, tr)`,
    right-to-left mirroring, `Style.duration` for the shake); identity selection, cancellation, the agent registration and
    the `/etc/pam.d/polkit-1` reading are unchanged.
  - `bin/omarchy-system-sleep-lock` → `IdleModel.js` budget, `omarchy-shell` stand-in: NONE: the failure notification's text
    goes through `omarchy-i18n` (new in 4.5); `derive_budget_ms`, `lock lock` (with `missing-pam`) and `lock status`
    (`.secure`, `.requested`) are unchanged.
  - Elsewhere (the 4.5 tree searched for lock, idle, sleep, suspend, polkit, pam, fprint and `ShellIpc`): `omarchy-apply-lock`
    writes the same two PAM files; it now keeps `omarchy-lock-fingerprint` when `fprintd-list` fails (it removes it only on
    a definitive "no fingers enrolled"), and installs with it a system-sleep hook that restarts fprintd after a resume
    (`default/systemd/system-sleep/fprintd-resume`, fprintd issue 173) and a 3 s stop timeout for fprintd; the pacing works
    with or without them (4.0.6 has neither: the 40 s cap lets fprintd exit). The fingerprint and FIDO2 setups now write
    `include system-auth` into `/etc/pam.d/polkit-1` ("Omarchy's setups and `pam_faillock`"). `omarchy-shell` calls of 4.5:
    `omarchy-system-lock` (`lock lock`, byte-identical script), `omarchy-restart-shell` (`lock status`/`lock lock`, reading
    `.secure`/`.requested`; Grassfield ships its own stand-in), `omarchy-apply-lock` (`lock status`, only for a confirmation
    line), the new `omarchy-debug-idle` (`idle status`, which the stand-in fails as Omarchy's wrapper does without its shell,
    and `lock status`): no verb the stand-in has to add. `omarchy-update-status` now sends only `omarchy.system-update
    clear` (forwarded as before). The new `omarchy-system-lid-inhibit` (logind's lid inhibitor while a USB-C or
    Unknown-connector display is in use) runs from Omarchy's lid binding and monitor watcher, which the Grassfield session
    does not load: a closed laptop on such a display can still suspend there, locked first (SleepInhibitor); outside the
    security modules.
- **4.5.0 → 4.6.3 reading (2026-12-24, from the signed packages)**: `docs/compat.md`, "Omarchy 4.6.3 supported". Nothing in
  shell/security changes; the dedicated security review of that reading is due before a release (R12).
- Pinned (GF-031 drift check): `docs/upstream/omarchy.lock` holds the sha256 of every upstream file a fork derives from
  (`plugins/lock/Service.qml` → `Lock.qml`, `plugins/services/idle/Service.qml` → `Idle.qml`,
  `plugins/polkit/PolkitAgent.qml` → `AuthAgent.qml`, `bin/omarchy-system-sleep-lock` → `IdleModel.js` budget and the
  `omarchy-shell` stand-in, `bin/omarchy-hyprland-session-locked` → the stranded-lock signal), the installed package
  (4.0.6-1) and the reviewed upstream revisions. `scripts/dev/upstream-drift.sh` (`just check-upstream`, part of
  `just check`) fails when the installed Omarchy changed or removed one of them, naming the forks to review; without
  Omarchy it says SKIP. It also fails, Omarchy or not, when a pinned fork is gone or no longer names its upstream file, and
  when a source file says "adapted from Omarchy" without being pinned, and on any read error (an unreadable fork or file of
  the scanned tree, a file that cannot be hashed). No environment variable changes what it checks (`just check` runs it
  bare); the fixture paths of its test are options (`--omarchy`, `--lock`, `--root`, `--package`; review of 395715e). After
  the review (port or reject, recorded in this section): `scripts/dev/upstream-drift.sh --update` re-pins. Test: `tests/security/upstream_drift.sh` (fixture trees:
  unchanged, edited, removed, no Omarchy, `--update`, malformed lock, lost attribution, unpinned fork; the real lock
  against the installed Omarchy).

## Fingerprint pacing (SEC8; Omarchy v4.5.0 review)
Only while `/etc/pam.d/omarchy-lock-fingerprint` exists. `Lock.qml` offers the reader through
`PamContext("omarchy-lock-fingerprint")` while LOCKED and secure; only its `PamResult.Success` unlocks
(`controller.fingerprintSucceeded`, then the release fade). The pacing decides when an attempt starts, never whether the
session unlocks, and reads nothing of the conversation but whether a line is an error (nothing of it is shown or logged).
Adapted from Omarchy v4.5.0 (its lock plugin's `Service.qml` and `FingerprintModel.js`, MIT; constants and
backoff in `LockMachine.js`):
- Reached or missed: pam_fprintd's instruction (the first line that is not an error) means the reader was reached. An
  attempt that ends without a match and without MaxTries (no finger within pam_fprintd's 30 s, a device error) is followed
  by the next after 1 s, as before, when the reader was reached and the end did not come within 2 s of the instruction (the
  `fingerprintFastEnd` Timer). Anything else is a miss (no instruction, a start that failed, a fast end), and from the second
  miss in a row the gap doubles: 2, 4, 8, 16, 32, then 40 s (`LockMachine.fingerprintRetryMs`), longer than fprintd's 30 s
  idle exit, so a daemon whose claim wedged can exit and come back clean. Before: an attempt every second for as long as the
  lock lasted, which kept fprintd busy all night with no enrolled finger, no reader or a wedged claim. The journal says once
  when three misses in a row are reached and once when the reader answers again.
- Reach timeout (opus review of 59a576f1, MINOR 1): an attempt that has not reached the reader 20 s after it started
  (`LockMachine.FINGERPRINT_REACH_TIMEOUT_MS`, the `fingerprintReach` Timer: shorter than the 25 s D-Bus method timeout of
  pam_fprintd's claim, longer than a slow device open) is aborted (never a success) and counts as a miss
  (`fingerprintReachTimedOut`). Without it, a claim that never prompts held the lock's fingerprint until a resume or an
  unlock (the password still worked).
- Displays off (Idle's `displayOff`, mirrored in `Lock.displaysOff`): no new attempt, so the reader is not held awake all
  night; an attempt already running ends under pam_fprintd's own timeout. The displays coming back on (input on the lock
  screen) offer the reader at once.
- Resume (logind's PrepareForSleep(false): `SleepInhibitor.afterResume` → `Lock.resumed()`): the misses are forgotten, an
  attempt open across the sleep is aborted (fprintd may have been restarted by Omarchy 4.5's resume hook, or its claim be
  stale; an abort never unlocks), and the reader is offered again after 1 s, once even with the displays still reported off
  (the panel may light without input). Only to a lock (`LockMachine.fingerprintOfferedOnResume`: the PAM file, not after
  MaxTries, a lock state): a resume while unlocked leaves no pass behind, so the next lock never starts an attempt with the
  displays off (opus review of 59a576f1, MINOR 2); the unlock also clears it.
- MaxTries (pam_fprintd's wrong fingers): the reader stays off until the lock is LOCKED anew (a password attempt that
  failed, a new lock) or the session unlocks; neither a wake nor a resume brings it back (as before the pacing: the
  password is needed, the macOS model).
- Timers only (no wall clock in shell/security); the sleep is logind's signal, where Omarchy looks for wall-clock gaps.
Polkit: with the reader free more often (displays off, the longer gaps), a request that arrives while locked reaches it
sooner; the rule "No device answers a request the user cannot see and answer" refuses it as soon as its PAM talks, as
before (fail closed). The other way round (opus review of 59a576f1): any process of the user can ask polkit again and again
while the session is locked; each request's pam_fprintd takes the reader, so the lock's attempts in between fail to claim it
(misses) and its fingerprint backs off to one attempt every 40 s. That denies the fingerprint only: the password still
unlocks, nothing is approved (each request is refused as soon as its PAM talks), and a resume or an unlock resets the
misses. Tests: `tst_lockmachine.qml` test_fingerprintMisses, test_fingerprintRetryMs, test_fingerprintReachTimeout,
test_fingerprintOfferedOnResume (eight mutants of the helpers caught); `lock_surfaces.sh` "fingerprint" checks (the one
unlock path, the start guard, one settle per attempt, the reach timeout, the reader reached only on a line that is not an
error, nothing of the conversation read but that or logged, the pacing never unlocks, the pause and the wake, the resume to
a lock only, MaxTries, the reset on unlock), with 25 mutations. NOT VERIFIED: a real reader
(the development machine has neither `/etc/pam.d/omarchy-lock-fingerprint` nor fprintd), a real 4.5 session, a suspend and
resume with a reader; `Lock.qml` cannot run offscreen (WlSessionLock), and the nested gates were not run for this change.

## Screen-share protection (SEC-01 / GF-028)
`config/hypr/grassfield/privacy.lua`, required by `core.lua` (real and nested session): reads Omarchy's own
`default/hypr/apps/*.lua` in an empty Lua environment where `o.window` records only rules with `no_screen_share = true`
(with their match) and every other `o.*`/`hl.*` call does nothing; `os`, `io`, `require` and the rest are absent, so
nothing else of those files runs or applies. Each recorded match becomes `hl.window_rule({ name = "gf-no-screen-share-N",
match = …, no_screen_share = true })`. With Omarchy 4.0.4/4.0.6: 1Password, Bitwarden and the Bitwarden Chromium extension
window; with 4.5.0 also 1Password 8.12's app id `com.onepassword.OnePassword`, `bitwarden` and the extension's window in any
browser and profile. A later Omarchy addition is picked up without a Grassfield change. The password managers of
`shell/services/protected-classes.txt` (Omarchy 4.5.0's three matches, each covering the 4.0.6 one it replaced, then the other managers a
person can install here: KeePassXC and KeePass, GNOME Secrets, Proton Pass, Enpass, Passwords and Keys, KWallet Manager; Grassfield Passwords; one class
regex per line) are always added (duplicates dropped), so a rule file that stops early or disappears never leaves a password
manager unprotected; when nothing at all is read, Hyprland's log says so. That file is the ONE list (R7-SEC-03 and its
security review): privacy.lua reads it from the shell's folder as `bindings.lua` finds the shell (`GRASSFIELD_SHELL_DIR` in a
dev session only, else `/usr/share/grassfield/shell`; unreadable: a built-in fallback of the same matches applies, with
a warning in the log, so a password manager stays hidden even when neither the file nor Omarchy's rules can be read; the
fallback is kept equal to the file by `tests/unit/tst_clipboard.qml`), and
the clipboard history reads it at start (`shell/services/Clipboard.qml`, `ClipboardLogic.parseProtected`; not read yet,
unreadable or a line that is not a regex: no copy is recorded); no other copy of the list exists
(`tests/unit/tst_clipboard.qml`). Tests: `tests/security/screenshare_rules.sh` (at least one rule per
Omarchy `no_screen_share` rule; every match the installed Omarchy protects is in the one list, so a new protected app fails
the test until the list follows; the list comes from the shell's folder, a real session ignores a dev folder, an unreadable
list is logged; fixture tree with a new app, a table match, an `os.execute`/`io.open` file whose calls
never run; a `1password.lua` that stops before its rule still leaves 1Password protected; nothing readable;
wiring; mutation "keep every rule" fails it), `Hyprland --verify-config` in `just check` (a misspelt key fails it), and
nested `lock_privacy.sh screenshare` (DT-05: a window with app_id `Bitwarden` is black in a `grim` capture; NOT
VERIFIED until run). The same file hides the shell's secret sheets and its authorization sheet: layer rules
`gf-no-screen-share-secret` (`^grassfield-secret$`) and `gf-no-screen-share-polkit` (`^grassfield-polkit$`), `no_screen_share`
(ADR-0035 D-9, step 9b, decision 9-22; `screenshare_rules.sh` checks both regexes against the namespaces the agents set, with
a mutation). Both layers cover the output, so a capture is black while either sheet is up (nested capture NOT VERIFIED).
Known limitation, screen recordings (ADR-0045 OC-1; opus security review of e3542510, MINOR-4): `grassfield-capture record`
runs gpu-screen-recorder with `-w <display>` or `-w WxH+X+Y`, the arguments of Omarchy's `omarchy-capture-screenrecording`,
whose own comment calls both the "kms backend"; `/usr/bin/gsr-kms-server` carries `cap_sys_admin=ep` (getcap). KMS capture
reads the display's framebuffer through DRM, not Hyprland's screencopy or toplevel export, so Hyprland's `no_screen_share`
rules are not consulted: a screen recording shows whatever is on screen, password manager windows and the authorization and
secret sheets included (a password typed in a sheet stays dots; a password a password manager reveals does not). Screenshots
(grim, screencopy), screen sharing through the portal and other apps' captures keep them black. What it means for the user:
while the menu bar shows the recording item, do not open a password manager or answer a sheet unless it may be in the
recording. The shell and the helper stop a recording when the session locks (OC-1). Possible fix, not done:
gpu-screen-recorder's portal backend (`-w portal`, which Omarchy keeps off by default for EGL failures) goes through
Hyprland and would honour the rules. Reasoned from the sources, not run here (a recording would capture the owner's live
screen): NOT VERIFIED.

## Lid, display power-off, screensaver inhibitors (D-4)
- **The order of idle, the screen saver and display-off (ADR-0040 step 5; ID-8, IQ-T4 A, IQ-T5 A).** The idle lock is
  requested at once, as before; the dim stays until that lock holds (`Idle.dimUntilLock`, at most
  `IdleModel.DIM_UNTIL_LOCK_MAX_MS`), and the lock's content starts at the dim's level (`Lock.fromDim`: a shadow layer at
  `idle.dimOpacity` over the wallpaper gives way to the scrim and the text as they fade in); a request that fails lifts the
  dim at once and is logged. A screen saver on screen when a lock starts stays until the lock holds
  (`Saver.shown`, from the state the security process publishes, whichever of SessionState's properties follows it first; at most
  `SaverModel.UNTIL_LOCK_MAX_MS`), then it is under the lock surfaces. A display
  that turns off for inactivity locks the session (`lock.requirePasswordAfterDisplayOff`, `IdleModel.requireAfterDisplayOffMs`,
  anything unknown is "immediately"): at once, the displays staying on until the lock holds (`IdleModel.displaysOff`, so the
  lock is drawn just before they go off), or after the delay without input, or never; `lock.idleMinutes` stays the
  ceiling. A lock request of any reason also abandons a password check in flight (`controller.abort()`: PAM aborted, back to
  `locked`, no failure counted; opus review of f66cf08e, MINOR 1), so a check submitted just before the lid closes cannot
  unlock after the sleep request. IQ-T5 A: `misc.lockdead_screen_delay = 5000` (`looknfeel.lua`): while a restarted shell
  takes its lock back (about 1 to 2 s) the compositor keeps the session locked and draws black; the red "lock screen died"
  screen comes only after 5 s. NOT VERIFIED (nested): the order on screen, a lock at display-off on a real display, only
  black during the delay (`reload_locked.sh`).
- Lid: one binding per name of the switch, `switch:on:Lid Switch` and the names Apple Silicon, Chromebooks and device-tree laptops give it, in `config/hypr/grassfield/system.lua` (real session only, `locked = true`) →
  `/usr/lib/grassfield/grassfield-lid closed`, which first sends `qs ipc -p /usr/share/grassfield/shell call lock lid` on every close
  (it decides nothing about locking; it only switches the laptop panel off and on for clamshell mode,
  `tests/shell/lid.sh`). Clamshell mode is a state (audit G4): every decision applies it again (`hl.monitor({ output =
  <panel>, disabled = true })`, idempotent), `system.lua` keeps the panel named by the marker off at each parse (a
  configuration reload no longer lights it) and runs `reconcile` after each reload, the monitor events settle 1.5 s before
  a decision (a display gone for a moment during a resume no longer ends clamshell mode). The lid's state is ACPI's button
  (`/proc/acpi/button/lid`); a laptop without one (Apple Silicon, Snapdragon) goes by the switch's newest event, and by logind's
  `LidClosed` for a reconcile. The panel comes back with
  `disabled = false` on its rule plus Settings > Displays' rules again, never a configuration reload. `Lock.lockOnLid()` locks at
  once, whether or not logind suspends (`HandleLidSwitchExternalPower=ignore`, a docked lid, a failed suspend), except
  in clamshell mode: a physical external output is active (`LockMachine.lidShouldLock`: `DP-n`, `HDMI-X-n`, `DVI-X-n`,
  `VGA-n`, `TV-n`, `USB-n`; the built-in panel, headless and nested outputs do not count), as macOS and Omarchy's
  `omarchy-system-lid-close` do. When logind suspends, the lock is already on its way before `PrepareForSleep`.
- The lid's choice (Settings > Battery, Q-170, cahier R-6.14.13; `energy.lidOnBattery`, `energy.lidOnPower`: `auto`, the default, `sleep` or
  `stay`). The lock does not depend on it: the lid's binding asks for it first, on every close, in the security process, which does not read
  this setting.
  - `auto`: logind alone, as before the setting: sleep on battery, and on the power adapter what `HandleLidSwitchExternalPower` says (Omarchy:
    `ignore`, so the computer stays on, locked). Settings shows it as Sleep or Stay on.
  - `stay`: while it is the choice of the power source in use, `shell/services/LidChoice.qml`, in the shell, holds logind's block on
    `handle-lid-switch` (`systemd-inhibit`, no password for a session at the computer: `org.freedesktop.login1.inhibit-handle-lid-switch`), and
    nothing otherwise. The displays go off 30 s after the lock, and the computer sleeps by itself when it would with its lid open
    (`IdleModel.sleepPrevented`): on battery after `energy.batterySleepMinutes`, on the power adapter only when `energy.preventSleep` is off.
    Held only while this person's session is the one on the screen (logind's `ActiveSession` of the seat): at the login screen and in another
    person's session it is given back, because logind would keep the block of a session nobody sees and the computer would stay on in a bag. When "On battery" alone
    says Stay on and logind leaves the computer on on the adapter, it is held on the adapter already: unplugged under a closed lid, logind looks at
    the lid at once. It fails towards logind's own rule: the block ends with the shell (`setpriv --pdeathsig`, and the end of its
    input), and logind looks at the lid again as long as it is closed, so unplugging the power adapter under a closed lid puts the computer to
    sleep when "On battery" does not say Stay on.
  - `sleep`: logind's own doing. Where its rule leaves the computer on (`ignore`, `lock`), `grassfield-lid closed` asks for sleep
    (`systemctl --no-ask-password suspend`: refused, no authorization sheet waits behind the lock), and only once the compositor says that the
    lock is on every display (the stand-in's `lock status`, waited for for 15 s): a security process that did not answer is being replaced
    then, and a computer that slept unlocked would show its session when the lid opens. The shell has 20 s to say the choice, asked again while
    it starts. Refused (a Store installation or Software Update holds the sleep), not locked yet (the lock is asked for again), or without an answer
    of the shell or to any one of logind's questions, all of it is done again every minute, until the lid opens or closes anew.
    Never when logind sleeps by itself, with an external display, with the lid open again, while a program holds `handle-lid-switch`, nor
    on a monitor event (a resume under a closed lid does not put the computer back to sleep). So an external display unplugged under a closed
    lid, on the power adapter, locks the session and leaves the computer on.
  Never in a dev session. `tests/unit/tst_lidlogic.qml`, `tests/shell/lid_choice.sh` (what is held, when, whose session is on the
  screen, and that it dies with the shell), `tests/shell/lid.sh` (when sleep is asked for).
  Hardware lid NOT VERIFIED (L2†; nested: `qs ipc call lock lid` locks, outputs WAYLAND-1 and GF-REF are not external).
- Display power-off: `Idle.qml` watches input while the lock is secured (`Lock.holding`: confirmed by the compositor,
  never while it is still being acquired; `IdleMonitor`, `respectInhibitors: false`) and after
  `IdleModel.DISPLAY_OFF_SECONDS` (30 s) without input switches the displays off through Hyprland
  (`hl.dsp.dpms({ action = "disable" })`); input or the unlock switches them on. `misc.key_press_enables_dpms` and
  `mouse_move_enables_dpms` (`looknfeel.lua`, Omarchy's values) let Hyprland itself wake the displays, so a shell that
  dies meanwhile cannot leave the screen dark. Off in the nested dev session unless `idle devDisplayOff <s>` sets it
  (`lock_privacy.sh display-off`). NOT VERIFIED on hardware (L2†).
  Every "on" is checked (audit 2.1 to 2.3, `DisplayCheck.qml`, display only: it reads no lock state and locks or unlocks
  nothing): 2 s after each "on" this module sends, each display added and each resume, Hyprland's monitors are asked for;
  a display listed off, without a mode, or (with the compositor plugin's feature `monitor-presented`: `hyprctl
  grassfield-presented`, compositor.md FR62) listed on but without a frame presented since it was turned on gets its rule
  applied again (`shell/lib/MonitorRecovery.js`: the compositor plugin's
  forced re-apply, else a DPMS cycle of that display alone; each request first looks the monitor up by its exact name, since
  Hyprland's dpms dispatcher acts on every monitor when its selector names none), checked again, at most
  `IdleModel.WAKE_RECOVERIES` (3) times, each logged; then the check gives up, says so, and lets the next "on" through
  (`unverified`: the "on only when this module had them off" guard is never left stuck). A resume is checked 2 s and 8 s
  after it. A re-apply is a full modeset of the monitor, a visible blink (the plugin's contract, compositor.md FR60): only a
  display that did not come back is ever re-applied, never one that did, at a resume either. Nothing is checked or sent
  while the displays are meant off or a sleep is under way. Limit: a display whose DisplayPort link training failed at a
  resume (it still presents frames), and, without that plugin feature, one listed on at its size whose commit failed, is not
  seen. Each request goes out in its Lua form from the first one: `Hyprland.usingLua` is false until Hyprland has answered, and
  the "on" of a process started with the displays dark was refused (VQ-061). `tests/security/display_check.sh`.
- A resume from sleep lights the lock screen (2026-11-07, the owner's rc6 report "waking from sleep is very slow"; macOS:
  waking the computer lights its displays, and without input they go off again after the lock screen's delay). Hyprland
  keeps the displays off across a suspend that started with them off (the automatic sleep always does) and the key that
  woke the computer is usually not delivered as input, so they stayed dark until a second input. `IdleModel.RESUME_WAKE_MS`
  (1.5 s, a monotonic Timer) after the sleep inhibitor's resume (`SleepInhibitor.resumed`, emitted at the end of
  `afterResume`, after its lock decision), `Idle.wakeAfterResume` re-arms the lock screen's idle monitor and the unlocked one
  (`rearmingLocked`, `rearmingInactive` for one event-loop turn): the displays come on (`updateDisplays`) and the 30 s
  countdown starts over (`Idle.armAfterResume`, one turn later, arms both again: without it the lock screen's display-off
  would stay disarmed for the session). Only when this module had turned the displays off, the session is locked and no new
  sleep is under way (`IdleModel.wakeAtResume(displayOff, Lock.locked, SleepInhibitor.sleeping)`, read when the Timer fires;
  exact values only; the Timer also stops when a sleep starts); display only: it never locks, unlocks, releases or delays a
  lock, and an unlocked session is never lit by it. `resumed` is emitted last in `afterResume`. `tst_idlemodel.qml`
  `test_wakeAtResume`, `test_resumeLightsTheLockScreenOnly`, `test_resumeArmsTheMonitorsAgain`,
  `test_resumeTimerStopsWhenSleepStarts`, `test_resumedIsEmittedLast`; `lock_privacy.sh display-off` (nested): lit after the
  resume, dark again 4 s later, kept dark by a sleep that starts before the wake. NOT VERIFIED on hardware (no suspend on the development laptop
  since 2026-10-17; owner check in the report of the fix).
- Display power-off while unlocked (2026-10-26, Settings > Lock Screen; ADR-0010 amendment of that date): a second
  `IdleMonitor` (`respectInhibitors: true`, armed only while unlocked and no ScreenSaver cookie is held,
  `IdleModel.inactiveOffArmed`) switches the displays off after `lock.displayOffBattery` / `lock.displayOffPower` minutes
  without input (the power source from UPower; 0 = never) and does not lock. The idle lock is untouched. A lock that follows
  lights the displays until it holds (the compositor confirms a lock only once it has drawn it; "on" is sent while a lock is
  being acquired even if this instance believes them on, as after a shell restart: at start, then every 2 s until it holds, at most 5 times), then they go dark again
  until input (the monitor stays armed while it is idle, `offForInactivity`); any input, an unlock without input (fingerprint)
  or a change of power source switches them on. Always off in the nested dev session (no dev hook: nothing needed one). NOT VERIFIED on hardware or in nested here
  (no compositor in the cloud container; L2†).
- Automatic sleep (2026-11-04, Settings > Energy without a battery, Battery > Options… with one; macOS 27): before this,
  nothing in Grassfield or Omarchy suspended a computer on idle (logind `IdleAction=ignore`, Omarchy's idle service never
  suspends), so a computer never slept by itself. Now, a time (below) after this module turned the
  displays off for lack of input (either monitor above) the computer sleeps, through `systemctl --no-ask-password suspend` (logind, never an authorization prompt behind the lock; an
  application's sleep block inhibitor refuses it, and the lock before sleep runs as for any sleep):
  - by the power source (owner decision Q-64 of 2026-12-24, which replaces the integrator's of 2026-11-04 that one switch rules
    both; `IdleModel.sleepPrevented`): on battery after `energy.batterySleepMinutes` without input (15 by default, 1 to 240, 0 =
    never), counted from the last input (`autoSleepDelay` takes off what the displays waited before they went off; a session this
    module had to lock first waited already: a minute); on the power adapter, or without a battery, only when
    `energy.preventSleep` is false (default true), a minute after the displays went off. A value that cannot be read, or a power
    source that is not known, keeps the computer awake;
  - only while the displays are off by this module, no input and no Wayland idle inhibitor for the delay (a third
    `IdleMonitor`, `respectInhibitors: true`, enabled only then, with a monotonic `Timer` for the delay itself), no
    ScreenSaver cookie held, and no player playing (`IdleModel.autoSleepArmed`);
  - a computer that works or plays is not inactive (audit of 2026-12-24, S2-23): what the person started goes on to its end.
    A copy, a move, a compression, an install or an update holds logind's sleep block inhibitor, which refuses the request
    (`grassfield-store-helper` and `grassfield-update-helper` for pacman, Files for its operations: `docs/specs/files.md`;
    asked again after 5 minutes). Music goes on with the displays off: the UI leases `idle playing` while an MPRIS player plays,
    which holds back this sleep only; the lock and the displays' power-off go on as without it, so music never keeps a session
    open. A film holds a Wayland or a ScreenSaver idle inhibitor, which holds all three back. Limit: a program that plays sound
    without MPRIS and without an inhibitor is not seen (a sound alone, such as a notification's, does not count);
  - only in the LOCKED state with the lock secure (`IdleModel.autoSleepAction(Lock.currentState(),
    Lock.currentlySecure())`, both read afresh: `suspend` in LOCKED and secure, `lock` in exactly UNLOCKED, `wait` in
    LOCKING, AUTHENTICATING, RELEASING, LOCKED but not verified yet, or an unknown state), read once more right before
    `systemctl` runs (review of 95dab794: `Lock.holding` included AUTHENTICATING and RELEASING and skipped the verification,
    so a fingerprint success just before the due time could start a suspend during the release fade; `tst_idlemodel`
    `test_noSuspendDuringTheReleaseFade`). A lock that settles LOCKED and secure after the due time decides again; an unlock (UNLOCKED) ends the attempt, so a fingerprint touch over the due time can never lead to the lock-first path and undo the unlock (review of 2a19231d, `IdleModel.autoSleepOnLockChange`, `test_unlockOverTheDueTimeEndsTheAttempt`). An unlocked
    session (Require password after the display turns off later than the sleep, or Never) is locked first
    (`Lock.lock("sleep")`, which lights the displays until the lock holds), and the next due time suspends: Grassfield never
    puts an unlocked, unconfirmed or opening session to sleep, even with a degraded sleep inhibitor;
  - a request that did not end in a sleep (logind refused it: a download's sleep block inhibitor; a refused lock; a wake
    without input) is asked again every `IdleModel.AUTO_SLEEP_RETRY_MS` (5 minutes, monotonic, so the time asleep does not
    count) while the displays stay off (review of 95dab794: a laptop otherwise stayed awake all night once the download
    ended); never a tight loop, and input (the displays come on) stops it (`test_autoSleepRetry`);
  - the idle lock, the display-off lock and the displays' power-off never read either key (`timings`,
    `idleArmed`, `inactiveOffArmed`, `requireAfterDisplayOffMs`, `displaysOff` do not take it; `test_lockIndependentOfSleep`).
    The one lock the setting can lead to is the lock before an automatic sleep on a session that is not locked yet, which
    only ever adds a lock: never removes, delays or skips one (`test_autoSleepOnlyAddsLocks`: the automatic sleep's code
    calls `Lock.lock("sleep")` and two read-only getters, nothing else on Lock). The displays still turn off and the session
    still locks as Lock Screen says, whatever the switch says;
  - never in the nested dev session (`RunMode.dev`): a due suspend is counted (`idle status` `autoSleepSuppressed`) and
    logged, never run; `idle devAutoSleep <1..600>` shortens the delay for a nested test.
  Real suspend NOT VERIFIED (L2†, owner).
- The lock surface (2026-10-26): `lock.showUser` false hides the picture and the name, `lock.showMessage` shows
  `lock.message` (plain text, one line stored, at most two lines drawn) above them. Display only.
- `org.freedesktop.ScreenSaver` inhibitors (GF-016 residual, done 2026-10-24; ADR-0008 and ADR-0010 amendments):
  Quickshell 0.3.1 cannot own a D-Bus name or serve methods (verified in its qmltypes: no D-Bus server type, only the
  DBusMenu client, the StatusNotifier, MPRIS and Notifications services and the Wayland `IdleInhibitor`), so the menu
  bridge serves `Inhibit`/`UnInhibit` (only those; `Lock`, `SetActive`… answer NotSupported), keeps cookies per sender
  (released by their owner or when it leaves the bus; 16 per sender, 64 senders) and sends the shell one boolean
  (`docs/specs/menu-bridge.md` MB16). `Idle.busInhibited` (from `MenuBridge.screenSaverInhibited`) then disarms the idle
  dim and idle lock only (`IdleModel.idleArmed`), as a macOS power assertion does while a video plays; a manual lock, the
  lid, the lock before sleep and the display power-off on the lock screen are unaffected. Fail closed: no bridge, a dead
  bridge, a hung bridge (the line is repeated every 20 s; 60 s without one drops "inhibited", `tests/shell/menubridge_heartbeat`),
  a client that left before the bridge watched it (watch, then `NameHasOwner`) or anything but an explicit `true` leaves
  idle locking on. Wayland-native players (mpv, Firefox, Chromium on
  Wayland) keep using the idle-inhibit protocol that `IdleMonitor { respectInhibitors: true }` honours (DT-16). Tests:
  `tests/unit/menu-bridge/tst_screensaver.cpp`, `tests/security/tst_idlemodel.qml` `test_idleArmed`,
  `tests/unit/tst_menubridge.qml` `test_screensaverLines`; `tests/integration/screensaver_inhibit.sh` (bare, private bus)
  NOT VERIFIED here (needs Unix sockets). Nested check (bare): with the nested session up, `gdbus call --address $(cat
  .dev/bus.address) …` cannot hold a cookie (it disconnects at once); use the integration test, then `qs ipc -p shell
  call idle status` shows `busInhibited`.

## Polkit details (SEC-07, D-4)
Software Update's two actions (ADR-0033 c and "Step 3"), `org.grassfield.packages.set-channel` and
`org.grassfield.packages.update-system` (Update Now, owner decision SU-M1: an administrator's password every time), are shown
as polkit gives them: their own message, and "Action: <id>" under Details; the sheet reads nothing from them. The update helper's
arguments (an operation id, migration names) say nothing a person needs to decide on.
Grassfield Store's action (ADR-0037 b.1, SD2, SD17): for `org.grassfield.store.manage-packages` only, the sheet reads polkit's
message, which polkitd expands with the helper's argument vector as pkexec reports it (`$(command_line)`), by one strict
pattern (`AuthDialogModel.storeRequestOf`: the policy's English or French message, `/usr/lib/grassfield/grassfield-store-helper`,
`install` or `remove`, a 32-digit operation id, 1 to 64 package names of ADR-0037 e.5, nothing else). It then says
"Install xterm, gimp" (or "Remove …") in place of the message, says in its own words who makes the change ("Grassfield Store
installs them with administrator rights.", or "removes"), and adds "Program: <the helper's path>" under Details, after
"Action: <id>" (the UI audit of 2026-12-09, section 10.5: identifiers behind Details, plain sentences on the sheet);
a message that does not match, or the same message for another action, is shown as polkit gives it, one capped line. The
names come from polkit, never from the program that asked. Every name is shown, none elided (the password is never asked
for a package the user cannot see): past `storeLines` (8) the message scrolls inside a bounded area (wheel, drag, its scroll
bar; Tab reaches it, then the arrow keys, Page Up/Down, Home and End), so Details and the buttons stay in the sheet;
the area takes no focus while AuthAgent keeps the keys. Unit-tested (`tst_authdialogmodel` test_storeRequestInPlainWords:
15 messages that must not be read, the other action; `tst_authdialog` test_12_storeRequestNamesPackagesAndProgram and
test_13_storeRequestNamesEveryPackage: 64 names of 128 characters, the helper's most).

Grassfield Store's session-bus name (ADR-0037 SD35, step 4): one Store per user, as Settings and Activity Monitor. The running
Store owns `org.grassfield.Store` (`.Dev` and a digest of the state directory in a dev or isolated run), object
/org/grassfield/Store, one scriptable method `Open(s page, s token)`: a second launch hands it its `--page` (printable, at most
512 characters) and its xdg-activation token (printable ASCII, at most 256) and leaves. The window checks the page again
(Main.qml's openPage: a section, a category, an app, a search, Installed, Updates, or `type:<type>` for a well-formed media
type, or `uninstall:<application entry>`); anything else keeps the page shown. It opens a page and brings the window forward,
nothing else: no plan, no install, no removal, no update (each still needs its own button and, for the system's packages, the
helper's password). `uninstall:<entry>` (the launcher's delete badge, Files' Move to Trash; ADR-0046 D1) is the same: it only
OPENS the Store's own confirmation, "Delete “App”?" with the app's Store name, icon and the packages `-Rns` takes, Cancel the
default; no path of a hand-over calls `uninstall`, so any session-bus peer, a Flatpak included, can ask and nothing is removed
until the user presses Delete in the Store (tst_storeoperations test_handOverOnlyOpensTheAlert).

Grassfield Memos' session-bus name (ADR-0051 D-2; ADR-0123 D-8, **for the dedicated security review, R12**): `org.grassfield.Memos`, object /org/grassfield/Memos,
two scriptable methods. `Activate(s token)` brings the memos forward. `NewMemo(s token, s text) → b` opens a memo that holds the text: at most 20000 characters, control characters
dropped, inserted as plain text (never read as a form, so no remote image). It only adds: no memo is read, changed, deleted or answered with, and the reply is whether the memo is there.
Any program of the session that reaches the bus can call it, as it could already open a window; a Flatpak app cannot, unless it was given that name. José writes there through
`grassfield-memos --new`, which reads the text on its standard input: the arguments of a process are read by every other one (tst_memosinstance).

Quickshell 0.3.1 `AuthFlow` (`/usr/lib/qt6/qml/Quickshell/Services/Polkit/quickshell-service-polkit.qmltypes`) exposes
`message`, `iconName`, `actionId`, `cookie`, `identities`, `selectedIdentity`, `isResponseRequired`, `inputPrompt`,
`responseVisible`, `supplementaryMessage`, `supplementaryIsError`, `isCompleted`, `isSuccessful`, `isCancelled`,
`failed`, and no subject, process id, command line or `details`. The sheet shows everything that identifies the
request: the message (polkit's text; for `pkexec` it names the program and its arguments), "Action: <id>" (under Details,
closed until opened, reached with Tab; disabled while the agent keeps the keys on its sink, as the field), the identity, and
the action's `iconName` (from the root-installed `.policy` file), drawn on its own beside the Grassfield lock, never as a
badge (the UI audit of 2026-12-09, section 10.5).
That icon describes the action, not the program that asked: polkit does not tell the agent which process requested it
through this API (`AuthDialogModel.iconName`: plain theme names only, by the one rule notification icons use,
`NotificationPrefs.safeIconName`, review of 2dfd992; `AuthAgent` shows it through the security process's lookup,
`SheetHost.themeIcon` since ADR-0041 S3: the system theme's icon only (Qt searches only directories the user cannot
change, `ui/i18n/iconsearchpaths.h`), never a copy of a user's icon (the UI's `ThemeIcons` made one before S3: it belongs
to the UI and empties a directory of its own; `tests/security/theme_icon_files.sh`, "polkit=none"); else the lock alone;
the Image loads asynchronously, review of 100692f). The secret sheets' requester icon follows the same rule. Unit-tested (`tst_authdialogmodel` `test_iconNameIsAPlainThemeName`, `tst_authdialog`
`test_10_programIconWithLockBadge`); visual NOT verified (a nested shell cannot register an agent: L5).

**One queue with the secret sheets (ADR-0035 D-9, step 9b, decision 9-15).** The polkit sheet and the secret sheets of
`shell/security/secret` share one queue (`shell/security/SheetQueue.qml`, made by `shell/security/host/SheetHost.qml` in
the security process since ADR-0041 S3, `shell.qml` before): one sheet on screen at a time,
in arrival order. While a secret sheet came first, the polkit agent hands its model no request (`AuthAgent.waiting`, the gated
`flow`): nothing of it is mapped, focused or held, and nothing is answered meanwhile. When the secret sheet is gone, the queue
tells the polkit model a sheet ended before it hands the request over, so the request arrives held ("right after another
one"), without the keyboard until a click past the guard. The polkit sheet keeps its place while it is present, its linger
included (`AuthAgent.queuePresent`), so a secret sheet never shows over it. A polkit request is never refused by the secret
sheets' bound of 8. The agent's window rules are unchanged (`tests/security/authagent_flows.sh`, `lock_surfaces.sh`);
`tests/security/secret_sheets.sh` runs both agents and the queue together with real keys.

**The capture toolbar never takes the keyboard from a sheet (opus re-review of the ADR-0045 security fixes, MINOR).** The
capture toolbar (ADR-0045 OC-1) is an Overlay layer with Exclusive keyboard, handed between displays by mapping the new
holder again (a layer mapped as Exclusive takes the keyboard; one turned Exclusive while mapped does not). Over an open
polkit or secret sheet such a mapping would take the keyboard from the sheet and send the rest of a password to the toolbar.
While `SessionState.securityKeyboard` (the polkit sheet or a secret sheet is present, or one of their key sinks still holds
the keyboard after a request ended under the user's typing: `AuthAgent.queuePresent || SecretAgent.requestActive ||
SecretAgent.sinkingKeys`, opus re-review 2, MINOR-3; since ADR-0041 S3 computed in the security process, `SheetHost.qml`,
published with the lock state and read by the UI fail closed, `LockClient.securityKeyboard`: true without a fresh state;
shell.qml's Binding) the toolbar makes nothing Exclusive: no hand-over,
no remapping, and a toolbar opened then maps without the keyboard; a hand-over under way when a sheet opens maps without it;
once the sheet is gone the display that wants the keyboard maps again as Exclusive (`CaptureToolbar.qml` `sheetOpen`,
`followKeyboard`). `lock_surfaces.sh` pins it with mutations (QML with PanelWindow cannot run offscreen). The key sinks'
linger (at most 3 s) is covered, so the rest of a password never reaches the toolbar, where Return captures. Since S3 the
UI learns of a sheet through the file's push (an inotify watch, milliseconds) and its own read every 2 s: a toolbar
hand-over in that moment could still map as Exclusive over a sheet that has just appeared (residual, as narrow as a push's
delivery). Nested: NOT VERIFIED.
The other surfaces with a keyboard of their own and a use that takes typing or keys close when `SessionState.securityKeyboard`
becomes true: Search, the Layout Editor (its changes wait), the part picker of Live Miniature, the frozen screen and Draw on
Screen. `lock_surfaces.sh` pins each.

**A device before the password (ADR-0045 OC-6, security review of the Settings setups, 2026-11-04).** Once Omarchy's
fingerprint or security key setup ran, `/etc/pam.d/polkit-1` starts with `pam_fprintd` (behind Omarchy's lid-closed gate) or
`pam_u2f` (`cue`), each `sufficient`, before `pam_unix`. Every rule below assumes that the device module announces itself
before it waits: pam_fprintd always does, pam_u2f only with `cue` (Omarchy sets it); a silent device module would defeat
them (see the residual of the next paragraph). polkit-agent-helper-1 then sends the module's lines as information or error
(`AuthFlow.supplementaryMessage`, `supplementaryIsError`: "Place your right index finger on the fingerprint reader", "Failed
to match fingerprint", "Please touch the FIDO authenticator.") and asks nothing until the module gives up (a match ends the
request: polkit allows; a timeout, too many failed matches, no reader or a closed lid lead to `pam_unix`'s password prompt).
While PAM has said something and asks nothing (`AuthDialogModel.awaitingDevice`: a flow, no response required, no answer
sent, a non-empty message), the sheet's password field takes no key (`enabled: inputEnabled && !awaitingDevice`), the line
above it says "Follow the instruction below, or wait for the password field.", and the module's own line is the feedback
under the field; when the prompt comes the field takes the keyboard back (`onAwaitingDeviceChanged` → `focusField`, which
still respects `inputEnabled` and AuthAgent's key sink). A bare "nothing asked" never disables the field: keys typed before
`pam_unix`'s first prompt are kept, so a fast typist's password is not cut short (a short one is a wrong one, which
pam_faillock counts). The last line is never cleared when the prompt arrives: pam_faillock's "account is locked" notice
comes the same way and stays readable, except after a failed attempt of the same request, where our own "Incorrect password.
Try again." comes back with the prompt and replaces it (open, final counter-review of ADR-0045 LOW-A, older than this
change: clearing `priv.error` when PAM sends a new non-empty message would keep the notice, once Quickshell 0.3.x's AuthFlow
is confirmed not to set `supplementaryMessage` itself on a failure; stock Omarchy sets pam_faillock's preauth `silent`, so
no notice is sent there). While a device is awaited the feedback line is PAM's own line, never the previous round's
"Incorrect password. Try again." (that message comes back with the next prompt; counter-review, LOW-2). Cancel works
throughout; nothing is ever approved on its own, and the one answer given on its own is a refusal: a request the user cannot
see and answer is cancelled once PAM talks without asking (next paragraph). Unit-tested (`tst_authdialogmodel`
test_awaitingDeviceOnlyWhilePamTalksAndAsksNothing, test_aLockedAccountNoticeStaysUnderThePrompt,
test_theNextRoundsDeviceInstructionIsShownNotTheOldError; `tst_authdialog` test_14_awaitingADeviceTheFieldWaits;
`mutate_authdialog.sh` D2, D3). The lock screen shows nothing of `omarchy-lock-fingerprint`'s conversation (it runs beside
the password and unlocks on a match). With a real reader and key: NOT VERIFIED here, and the nested security gates L1 to L5
were not run for this change (no nested session in the cloud session that made it). The field's fourth focus site
(`onAwaitingDeviceChanged`) gives the focus only when PAM's prompt came (`!awaitingDevice && responseRequired`, never when
the request ends) and through `focusField`, so never while the input is disabled; a focus given inside the agent's window
reaches the keyboard only while that window holds it (shown and not held, or held and clicked past its guard).
`lock_surfaces.sh` pins the site by its guard and the field's `enabled`, with mutations.

**No device answers a request the user cannot see and answer (ADR-0045 OC-6, opus security review of e3542510, MAJOR-2).**
macOS model: an authorization asked for while the screen is locked is shown after the unlock and never answered by the
unlock gesture. Quickshell (0.3.2, revision 2b4501a, read in its sources: `flow.cpp`, `agentimpl.cpp`) starts PAM the moment
polkit asks, whether or not a sheet shows the request: `PolkitAgentImpl::initiateAuthentication` activates the request at
once, `AuthFlow`'s constructor calls `setupSession()`, which runs polkit-agent-helper-1 (`polkit_agent_session_initiate`),
and a failed attempt starts it again; the QML API (`quickshell-service-polkit.qmltypes`) has no method to start, defer or
pause it, only `submit`, `cancelAuthenticationRequest` and `selectedIdentity` (which restarts it). On success the helper
reports to polkitd itself, so the agent cannot veto a match afterwards. With `pam_fprintd` or `pam_u2f` first in
`/etc/pam.d/polkit-1`, a request held behind the lock, the screen saver or another sheet would hold the reader (a request
open when the lock comes, or one that takes the reader while the lock's own attempt is not running: its retry gap, `Lock.qml`
`fingerprintRetry`, 1 s and up to 40 s while the reader is not reached, and the whole time the displays are off, "Fingerprint
pacing"), and the touch meant for the lock screen (or for the request before) would approve it unseen. So the
polkit model refuses the request Quickshell has open (`AuthDialogModel.request`, bound by the agent to `agent.flow`, also
while the sheet is handed nothing because a secret sheet came first) as soon as PAM talks without asking (`pamTalks`: no
response required and a non-empty line, a device's instruction or any other line, when in doubt no; Quickshell keeps the
last line until another comes) while it is not answerable (`refusesUnseen: !answerable && pamTalks(request)` →
`cancelAuthenticationRequest()`, polkit's "cancelled": the requester is told no, which fails closed). The cancel runs from
the event loop (`Qt.callLater(refuseUnseen)`, which checks again), never inside the binding's own change: Quickshell ends
the request inside the cancel, which changes what the binding reads; done inline, QML reported a binding loop and could keep
the binding stale, leaving the next request unguarded (found by `flows.qml` test_27, whose mock ends the request inside the
cancel as Quickshell does). `answerable` (default false) is the agent's rule: its sheet is on screen in front, that is not
locked, no screen saver, the displays on (`SheetSession.displaysOff`, bound by the security process's host from `Idle.displayOff`
in the same process since ADR-0041 S3, a Binding in shell.qml before: off for
inactivity while unlocked counts too, a reader in the power button pressed to wake the screen must not answer a sheet nobody
sees; opus re-review 2, MINOR-2), not waiting behind another sheet, in the sheet (`requestOpen`), and not held unless it is
held as "right after another one" or the user clicked past its guard (`!heldByLock || userFocused || heldWhy === "queued"`).
For a request held right after another one the click hold does not count (integrator decision after the opus re-review, the
macOS model, which accepts a touch on the authorization it shows): it keeps stray clicks and keys out of a sheet the user
sees, and a touch on the reader can then only be meant for that sheet. A request held for another reason (just after an
unlock, or after the lock or the saver) is not answerable until clicked (opus re-review 2, MINOR-1): a finger left on the
reader after unlocking would answer it, and the lock marker, readable by the user's processes, tells any of them when to
ask. Settings' Remote Login asks twice in a row (systemd `EnableUnitFiles`, then `StartUnit`) and Add Printer up to three
times (cups-pk-helper `PrinterAdd`, `PrinterSetEnabled`, `PrinterSetAcceptJobs`), each request held as "right after another
one": each is answered by a touch. An answer already sent shields nothing (a stack with `pam_unix` before a device module
goes on to the reader after a wrong password, in the same round). PAM asking for a password ends nothing: that request waits
behind the lock and is shown, held, after the unlock, as before. What the user sees: the requesting app reports that the
authorization was cancelled, as after Cancel (polkit reports it dismissed); the app can ask again once the user is at the
sheet. With a fingerprint stack this refuses every request that arrives locked, under the saver or behind a secret sheet,
because PAM reaches the reader within moments. Replaced requests (opus re-review, MAJOR-1): Quickshell's agent replaces an
open request instead of queuing it (`initiateAuthentication` pushes, then activates when the queue holds one, which it does
again after the first activation popped it) and leaves the replaced flow running with its helper, so its PAM could hold the
reader with no sheet left, for up to pam_fprintd's 30 s, keeping the lock screen's own fingerprint check from it, and the
next touch meant to unlock would approve it. The model remembers the request it saw last (`priv.seen`); a change to another
request while the previous one has not completed records the previous one (`priv.replaced`, every one still running). As
soon as one of them talks without asking (`replacedTalks`, at once if it already did), `refuseReplaced` (from the event
loop) refuses the request open now first, then every replaced one: refusing a replaced one first would complete it, and its
completion is still connected to agentimpl's `finishAuthenticationRequest`, which would end the current request unanswered
(its requester never answered). Both requesters are told no (fail closed). A replaced request that asks for a password is
left as Quickshell leaves it (nobody can type into it; its requester waits until it gives up, as before). Tests:
`tst_authdialogmodel` test_unansweredRequestRefusedWhenPamTalks, test_passwordPromptWaitsForTheUser,
test_refusedWhenItStopsBeingAnswerable; `tst_authdialog` test_15 and test_16 (`mutate_authdialog.sh` G1 to G9);
`authagent_flows.d/flows.qml` test_20 to test_34 with the real agent (the lock coming while the reader waits, a request
arriving locked, a password prompt waiting behind the lock, the saver, held just after an unlock (refused until clicked) or
right after another request (answered by the reader), Remote Login's two and Add Printer's three requests in a row each
answered by the reader, a request waiting behind a secret sheet, the request ended inside the cancel with the next one still
guarded, the reviewer's probe (locked, A, B replaces A, A then waits for the reader: B then A refused), a request replaced
while it awaited the reader, a replaced one asking for a password left, the refusals with Quickshell's end, the displays
turning off, a request held after the lock reaching the reader, a request held right after another one under the saver;
`authagent_flows.sh --mutants`: twelve mutants for this guard); `lock_surfaces.sh` pins the model's guard and the agent's
binding, with mutations. Residual (open): (1) the window between pam_fprintd starting its scan (`VerifyStart`) and the agent
receiving its "Place your finger" line is a few milliseconds of IPC; a finger already resting on the reader and matched
within it, or within the one event-loop turn before the cancel runs, would still approve; (2) a replaced request is refused
only once its PAM talks, so the same window applies to it; two overlapping requests with a device stack are both refused,
and a replaced one at a password prompt still leaks as upstream leaves it (fix upstream: queue for real); (3) both rules
assume that a device module announces itself before it waits: pam_fprintd always does (its "Place your finger" line comes
with the scan, and it has no silent mode), pam_u2f only with `cue`, which Omarchy's setup sets
(`omarchy-setup-security-fido2`). A module that waits for a device without a word (pam_u2f without `cue`, another device
module) defeats both the refusal and the replaced-request rule, since PAM then never talks without asking; such a line in
`/etc/pam.d/polkit-1` is outside what this agent can guard. Real reader and key: NOT VERIFIED.

**Omarchy's setups and `pam_faillock` (ADR-0045 OC-6, opus security review of e3542510, MINOR-5).** Read in Omarchy 4.0.6
(`/usr/share/omarchy/bin/omarchy-setup-security-fingerprint`, `omarchy-setup-security-fido2`): when `/etc/pam.d/polkit-1`
does not exist, each setup writes one of its own: the device line (`pam_fprintd` behind the lid gate, or `pam_u2f cue`), then
`auth required pam_unix.so` and `pam_unix` for account, password and session, with no `system-auth`. On this machine there is
no `/etc/pam.d/polkit-1`; polkit's stack is the vendor file `/usr/lib/pam.d/polkit-1` (`include system-auth`, which has
`pam_faillock preauth silent deny=10 unlock_time=120`, `authfail`, `authsucc`). A file in `/etc/pam.d` takes precedence over
the vendor one, so after either setup polkit loses `pam_faillock` (no 10-failure lockout on the authorization sheet, while
sudo and the lock screen keep it), `pam_systemd_home` (a systemd-homed user can no longer authorize) and `pam_env`.
`omarchy-remove-security-fingerprint` and `omarchy-remove-security-fido2` delete only their own lines and leave the file: the
loss outlives "Remove…". Grassfield writes no PAM file (OC-0.4); Settings' setup sheets for the fingerprint and the security
key say before the terminal opens that the administrator prompts' own rules may be replaced and no longer pause after repeated
wrong passwords. The owner's fix, if wanted: in `/etc/pam.d/polkit-1`, replace `auth required pam_unix.so` and the three
other `pam_unix` lines with the `include system-auth` lines of the vendor file (keeping the device lines first), or delete
the file after "Remove…". Reported upstream: not yet (owner's call). Omarchy 4.5.0's fingerprint and FIDO2 setups write
`include system-auth` for auth, account, password and session after the device line (still first, `sufficient`), so a
`/etc/pam.d/polkit-1` they create keeps `pam_faillock`; a file written by 4.0.6's setups keeps the loss until it is fixed as
above ("Upstream base", 4.5.0 review). The device-first assumptions of the two paragraphs above hold for both.

Words of the sheet (audit of 2026-12-24). Whose password: the person's own ("Enter your password to allow this.") or, when the chosen
identity is another account than the session's, "An administrator’s password is needed: Awa Ngono.", with the field named "Password of Awa
Ngono" (A1-09: in a standard account people typed their own, and each try counted against the administrator's).
`AuthDialogModel.identityIsOther` compares the identity's login name with the session's (`USER`, given by the host); display only: polkit
checks the identity it chose. pam_unix's plain "Password: " prompt gives way to that name; any other prompt is PAM's. pkexec's own
sentence for the super user, which polkit does not translate into French, is said in Grassfield's words ("Run “/usr/bin/gparted” with
administrator rights"), only for the action `org.freedesktop.policykit.exec` and that whole sentence (`execProgramOf`); the program is the
one polkit names.

A secret sheet's question asked again (A1-22). gcr asks again at once, as a new request with a warning, when the password was wrong. It
keeps the keyboard, with an empty field, only while all of this holds: the request before it was answered from its sheet with a password,
its linger still has the keys, no other request of any kind is there, and the new one is for the same password (`Prompter.sameAsked`: the
same program, identified by the bridge, the same title, message and description, and a warning). Any other request that comes then is held
as before. Return on a check box of a secret sheet is OK's, as in its fields, only while OK can be pressed (`SecretSheet.handleKey`).

## Software Update's run in the pane (owner decision Q-40; R12 review required)
Settings > Updates tells an Update Now run in its own words (docs/specs/updates.md U44-U46): progress, failures and the person's
Cancel, instead of Omarchy's terminal. The privilege path is unchanged: the runner `grassfield-update-run` (the user's),
`pkexec` and the polkit action `org.grassfield.packages.update-system` (an administrator's password every time), the root
helper `grassfield-update-helper` in its transient unit, the polkit rule and sudo of SU-M2. No new program runs as root, no
argument is added to the helper's vector, no polkit action or rule changes.
- What the helper writes for Settings, all in `/run/grassfield-update/` (root's, 0755, as before), each a fixed word or a number
  of its own making, never a program's text: the progress line gains `migrating` (Omarchy's migrations of SU-M2 run); the exit
  file gains `reason <kind>` (servers, dependencies, plan, download, signature, keyring, space, config, stopped, pacman) and
  `cancelled`; a conflict pacman finds while it plans is `needs conflict`, exit 7 (Omarchy's terminal), as the same conflict in
  the transaction. The kinds come from one-word searches on pacman's English lines (LC_ALL=C), as the conflict lines did before;
  nothing of those lines is copied.
- What the runner adds to its state (`$XDG_RUNTIME_DIR/grassfield/software-update-run.json`, the user's, 0600): `reason`,
  `need` (keyring, conflict, migration, scan, pending) and `userStep` (migrate, hook, tools; `step` is U41's stalled step), each copied only when it is one token
  of its fixed list (the exit file's `reason <kind>`, `needs <what>`), else "".
- How Settings reads them: strictly, as before (`SoftwareUpdateLogic.parseRun`, `parseProgress`): a token outside its list reads
  as none, and the pane then says its general sentence; the pane's sentences are its own (`qsTr`). Show Details reads the end of
  the helper's log (0644, as before) and of the runner's log, at most 6000 characters each, control characters dropped, shown
  as plain text, selectable, never run, parsed or linked.
- The person's Cancel, the helper's one new input. While nothing has changed, at fixed points of its plan (after the
  preconditions, after the copy's sync, after the plan, after the compatibility check, and last right before the snapshot), the
  helper asks whether `/run/user/<uid>/grassfield/software-update-cancel.<op-id>` is a regular file owned by `<uid>` in a
  folder owned by `<uid>` that is not a link, the file not a link either: one `stat -c '%u %F'` of both, which follows no link
  and leaves no window between a test and the stat, under `timeout -s KILL 2`, so a folder the person mounted (FUSE) cannot
  hold the helper and its lock at a checkpoint (security review of the UI audit's wave 7, low 3). `<uid>` is pkexec's caller, the person whose run it is (in the unit,
  the uid the instance pkexec started passed, as for SU-M2; in place, its parent's real uid), 1000 or more; for anyone else
  (root, a system user) nothing is looked for. It reads nothing from the file, writes nothing there, follows no link, and from
  the snapshot on never looks again. Its only effect is the end of the run with nothing changed (exit 8, `cancelled`), which the
  person could already get by dismissing the dialog. Only that person (and root) can write in `/run/user/<uid>` (logind's
  0700 folder); a FUSE mount there is refused to root by the kernel without `allow_other`, so the test cannot hang on it.
  Settings writes the file (Backend.writeText, never in a dev session) only while the helper prepares; the runner removes it
  when the run ends, and any older one when it starts.
- Tests: `tests/integration/update_helper.sh` (the kinds, the plan's conflict, the cancel file honoured only from the person, for
  the operation, not a link, not root's; run bare in a throwaway Arch container), `tests/unit/tst_softwareupdate.qml` (the
  strict reads, Cancel's window, the logs' end), `tests/unit/tst_settingssoftwareupdate.qml` (the pane).

## The system's snapshots (owner decision Q-130, ADR-0105; R12 review required)
New: one program that runs as root, `/usr/lib/grassfield/grassfield-snapshot-helper` (`packaging/pacman/`), and four polkit actions, one
per verb: `org.grassfield.snapshots.list`, `.create` and `.cancel` (`auth_admin_keep` in the active local session, `no` otherwise; the first implies the
other two) and `.start` (`auth_admin`: asked each time). No rule, no unit, no daemon.
- Input: its argument vector, `list`, `create`, `cancel` or `boot N` (1 to 9 digits, no leading zero); anything else is exit 2 before any
  program runs. `bash -p`, then `env -i`, as the channel helper. Settings builds the same four forms (`systemguard.h`
  `snapshotCommand`) and starts only `/usr/bin/pkexec` with them, never in a dev session.
- What it runs: `snapper` (`list`, `create`, `cleanup number`, on the `root` configuration), `bootctl` (`--print-boot-path`,
  `set-oneshot`), `systemctl is-active`, each bounded, by absolute path. No Omarchy script. It writes no file.
- What it reads: Omarchy's `state`, `entries` and `restore/journal`, as data, only when root's own, no link, and writable by no one else.
  An entry goes to `bootctl` only when it has the closed form of a file name (no slash, no leading `-` or `@`), its file is on the start-up
  partition and its snapshot is there. `list` and `cancel` also read the start-up program's variable for the next start (at most 2048 bytes),
  and only compare it with those entries: `cancel` clears nothing else.
- What the kept authorization gives a program that can drive Settings' process for those minutes: the list, a prepared start taken back, and new snapshots (each one
  pushes the oldest out: five in a row leave none from before; the residual risk). A start from an older system, which may have a flaw that
  an update repaired, is never covered by it: its own action asks each time and says what for.
- The answer goes to Settings as JSON; descriptions are shown as plain text on one line, without control or direction characters.
- Backups themselves (ADR-0104) run as the person, never as root. For the same review: the key's way from the Vault to restic
  (ADR-0104 section 4) and the server's secret key. What the rest of the session can see of them: the names of a version asked for in
  Files, in restic's arguments, and, for a program of the same person, the environment of a running restic (the S3 identifiers,
  the account of a share or a WebDAV server); never
  the backups' key, nor the folders left out. What a restore may write, and never does: ADR-0104 section 6 (`placing.h`).
  What a typed address or a cloud's name can reach: `apps/backup/src/logic.cpp` `checkServer`, `remoteSettings`; ADR-0104 section 8.
- Tests: `tests/shell/snapshot_helper.sh`, `tests/unit/settings/`, `tests/unit/tst_settingssnapshots.qml`, `tests/integration/backup_safety.sh`. **Not verified:** pkexec with the
  installed policy, systemd-boot and Limine on a real Omarchy, a start from a snapshot.

## L5 polkit (owner, real session)
Never `pkexec` a real program for this test; `pkcheck` only asks polkit whether this terminal's shell may run the action
and runs nothing as root. In a terminal of the Grassfield session:
1. `journalctl --user -u grassfield-security -b -o cat | grep -c 'authentication agent registered'` → `1` (since ADR-0041
   S3 the agent runs in the security process: one more line after each restart of that process, each after an
   `unregistered` or a crash; `journalctl --user -u grassfield-shell -b -o cat | grep -c 'grassfield-polkit'` → `0`, the UI
   holds no agent).
2. `pkcheck --action-id org.freedesktop.policykit.exec --process $$ --allow-user-interaction; echo "exit $?"`. The
   Grassfield sheet appears over a dimmed screen, in the alert's form: the lock, "Authentication required", the message,
   "User: <you>", a password field, Details (open it: "Action: org.freedesktop.policykit.exec") and Cancel / Allow. Press
   Esc → the sheet closes, `exit 3` (dismissed), nothing approved.
3. Run step 2 again; type one wrong password, Return → the sheet shakes, "Incorrect password. Try again.", the field
   is empty, nothing approved; then Cancel → `exit 3`. (One wrong attempt counts once in faillock, shared with sudo.)
4. Optional, only if the owner wants the success path: step 2 with the right password → `exit 0`; polkit may then keep
   the authorization for this shell for a few minutes (`auth_admin_keep`): close that terminal afterwards.
5. Clicking outside the sheet never cancels or approves; `journalctl --user -u grassfield-security -b -o cat | grep -i
   polkit` shows no password and no "approved" line.
6. The restart (ADR-0041 S3): run step 2, and while the sheet is open (nothing typed), in another terminal `systemctl --user
   kill -s SIGSEGV grassfield-security.service` → the sheet disappears, step 2's terminal prints `exit 1` or `exit 3` (not
   authorized or dismissed: polkitd ends the request with the agent's bus name), nothing approved; within about 2 s the
   journal shows the agent registered again, and step 2 run once more shows the sheet. A request asked during that restart
   is not authorized (no agent to ask), as while the UI restarted before S3. The session stays as it was (a lock held
   stays held: the lock's own restart rules).
7. The retry (the opus delta review of S3, MAJOR-1): after any start of the security process, `journalctl --user -u
   grassfield-security -b -o cat | grep -E 'grassfield-polkit|cannot change path'` shows "authentication agent registered"
   at once, or, when another agent still held the session (an upgrade from a UI that held it), "not registered … asking
   again (1)" to "(4)" at most per unlock period ("the last try until the next unlock") and then "authentication agent
   registered" once that agent is gone; never "cannot change path after it has been set.", and no "asking again" while
   the screen is locked.
PASS: 1–3 (and 5 to 7) as described. FAIL: any approval without the right password, a second agent, or the sheet missing.

## Lock survival (crash, reload) — fail closed
Found in R12 review: a Quickshell soft reload while locked unlocked the session when the marker was missing or not
exactly `locked`. Quickshell 0.3.1 `WlSessionLock::onReload` hands the previous instance's lock to the new
`WlSessionLock` and releases it (`realizeLockTarget` → `unlock()`) if the new `locked` is false at that moment; a
`sessionLock.locked` check in `Component.onCompleted` cannot see the handed-over lock (no manager yet).

A starting instance (session start, crash restart, soft reload) locks when ANY of these says so; only a PAM success
(`release()`) clears the carried intent and writes `unlocked`:
1. Carried intent: `PersistentProperties { reloadableId: "grassfield-lock-intent" }` (true while
   locking/locked/authenticating; the restored old value never downgrades a lock taken in `Component.onCompleted`:
   `intent = intent || controller.locked`) is declared before `WlSessionLock` in `Lock.qml`. Quickshell reloads a Singleton's
   children in declaration order (`ReloadPropagator::onReload`), so the old value is restored, and
   `WlSessionLock { locked: persist.intent || controller.locked }` re-evaluated, before `WlSessionLock::onReload`:
   the handed-over lock is kept, with no unlocked window (the new `WlSessionLock` has no Wayland lock object until its
   own reload). Verified offscreen by `tests/security/reload_order` (order, binding value, negative control,
   `Lock.qml` structure) and in nested by `reload_locked.sh` (marker removed / forged `unlocked` + reload → locked).
2. Marker, read in `Component.onCompleted` (runs before the reload pass): anything but an `unlocked` line (`unlocked`
   or `unlocked sleeps=<n>`) → lock, including an empty or unreadable marker (mode 000, a directory, I/O error) and a
   malformed line; an `unlocked sleeps=<n>` line whose count differs from the kernel's current count of completed
   suspends → lock too (the machine slept while no shell could lock, see "Lock coverage"). Only a missing file (FileView
   `FileNotFound`) counts as missing (`LockMachine.markerRead`; `tests/security/marker_read` uses the real FileView).
3. `XDG_RUNTIME_DIR` unset: no marker can prove the session unlocked → lock at start; the lock surface shows
   "Crash recovery unavailable: the lock state could not be saved." (also shown when a marker write fails; logged).
4. Stranded lock: until this instance first locks (at most 20 Hyprland monitor queries in 10 s, through
   Quickshell.Hyprland, no `hyprctl`), "LOCK" in any monitor's `solitaryBlockedBy` (the signal Omarchy's
   `omarchy-hyprland-session-locked` uses; Hyprland has no lock query) means a lock this instance did not take: a
   crashed instance whose marker was missing or forged, or a live foreign locker (Hyprland cannot tell them apart).
   It is taken over. Only ever locks. Verified in nested: forged `unlocked` + `kill -9` → restarted shell reports
   `locked` (before: `unlocked` behind Hyprland's "lockscreen app died" screen). A live foreign locker's later release
   is handled by "Lock ownership" below.
   Monitor model (review of the lock's monitor queries, Quickshell v0.3.1 source read as data): the QML
   `Hyprland.refreshMonitors()` is `refreshMonitors(false)`, which updates existing monitor objects and never creates
   one; sent before Hyprland answered Quickshell's own first query (`j/status`, whose answer starts its
   `refreshMonitors(true)`), it makes Quickshell drop that query as a duplicate, and `Hyprland.monitors` stays empty
   until a monitor event. Every lock query therefore goes through `Lock.requestMonitors()`, which sends none while the
   model is empty (`LockMachine.monitorQueryAllowed`) and logs that once (cleared when a monitor appears). An empty
   model is an unknown state (never `unlocked`): the check asks again on the next tick, and if the 20 ticks run out the
   marker decides (no takeover, fail closed as before) until monitors appear: a check that has not decided
   (`strandedUndecided`: no `locked` or `unlocked` answer yet, this shell not locked) runs once more when the model
   fills (`monitorsAdded`), so a dead client's stranded lock is taken over as soon as Quickshell's first answer arrives,
   however late (opus review of 94ab527, MINOR-1; before, an answer after the 10 s left the session behind Hyprland's
   "lockscreen app died" screen, locked but out of reach). That run only ever takes the lock over. Any lock of this
   shell (`lock()`) ends the undecided state for good, so the check never reads cached answers that show this shell's
   own lock (re-review of 1449bf3, MINOR-A: after an unlock, a stale LOCK read on a monitor plugged in would have
   re-locked the session). Residual: before this shell first locks, an undecided check re-run on a monitor plugged in
   reads the other monitors' cached answers; if a foreign locker's lock showed there and was released since, it is
   "taken over" again, i.e. an unwanted lock, never an unlock. The only other
   `Hyprland.refreshMonitors()` in the shell is Displays' handler of Hyprland events, which cannot run before
   Quickshell's first answer (Quickshell connects its event socket in that answer's callback). Tests:
   `tst_lockmachine` `test_monitorQueryAllowed`, `tests/security/lock_surfaces.sh` (the guarded call, its callers, the
   re-run on the filling, every `refreshMonitors` of shell/ and ui/ but Displays' event handler, with mutants),
   `tests/security/lock_monitor_model.sh` (the real Lock offscreen: with no Hyprland socket, Quickshell's own query is
   the only one, 20 before the fix; against a fake Hyprland that answers `j/status` after 1.2 s, the model fills and a
   stranded lock is taken over, while the code before the fix leaves the model empty; with the answer after 12.5 s,
   the takeover follows the check's "unknown" end, and none without the re-run; the fake needs Unix sockets).

A fresh session (marker absent, no carried intent, compositor not locked) starts unlocked. A removed or forged marker
cannot expose a locked session: when a lock client dies, Hyprland keeps the session locked (ext-session-lock; no input
reaches clients, verified by L1) and rule 4 takes that lock over.

## Lock ownership and foreign lockers — fail closed
Found in the R12 re-review, verified in nested (Hyprland 0.56.2, `misc.allow_session_lock_restore = true`):
- Hyprland hands a LIVE session lock to the next client that asks, at once, and sends the previous holder nothing
  (no `finished`): both clients' `WlSessionLock` report `locked` and `secure`.
- When either client then releases its lock (`unlock_and_destroy`), Hyprland unlocks the session, although the other
  client still holds a lock object that reports `secure` and gets no event either.
- Hyprland emits no IPC event for session lock or unlock (socket2 during a foreign release: no event at all).

Before the fix, a shell whose lock was taken over (or that had taken over a live foreign lock) kept reporting `locked`
after the release while input reached windows; `lock lock` answered `already-locked`, idle/sleep locks were no-ops and
the sleep delay was released on the stale `secure`.

Behavior now (`Lock.qml`, `LockMachine.ownershipAction`):
1. While this shell holds a lock the compositor confirmed (`locked`/`authenticating`/`releasing`, `WlSessionLock.secure`), it asks
   Hyprland for the real session lock state (`ownershipProbe`: one `Hyprland.refreshMonitors()` request through
   Quickshell.Hyprland, no `hyprctl` process, never while unlocked or locking) once per second, and every 100 ms while
   a takeover is suspected (`LockMachine.takeoverSuspected`, R12 review #3): no lock surface of this shell has the
   keyboard (another client's lock surface took it, or a window did after an unlock under this lock), or the lock was
   requested by a restore at start (it may be a live foreign locker's lock taken over, whose release sends no event).
   The restore ("inherited lock") suspicion ends only with `relock()` (the foreign release happened) or `release()`;
   keyboard focus proves nothing: a foreign locker taken over at start sits UNDER this lock and its release unlocks
   the session while a Grassfield surface keeps the keyboard (R12 counter-review of 620f08c, which ended it on focus
   and brought back the ~1 s window; `foreign-restart` now asserts release → fresh lock ≤ 150 ms). So a
   crash-recovery lock keeps the 100 ms check for its whole life. Memory (`probe-memory`, 10 min each, nested): no leak,
   but each answer's JS garbage made a GC sawtooth (the 452 → 477 MB rise the review saw): before, RSS 434–464 MB,
   garbage 6.5 MB/min, post-collection floor +1.5 MB; after reading monitor maps lazily (`compositorLockStateLazy`:
   one map per answer while locked instead of all), RSS 428–452 MB, garbage 4.5 MB/min (finer sampling), floor
   −4.4 MB. The remaining per-answer cost is one `lastIpcObject` conversion, the only source of the lock state that
   Quickshell.Hyprland offers.
   Also at once when a lock surface loses keyboard focus, and on every monitor answer anyone requested. Suspicion only
   ever speeds the check up; it never unlocks. No query is sent while Quickshell's monitor model is empty (see "Lock
   survival" rule 4): until it fills, nothing is verified (`verify()` leaves `secure` false, so the sleep delay waits as
   it did for a missing answer), relocked or taken over, and WlSessionLock keeps the session locked. The answer
   watcher (`monitorAnswers`) follows the live model: a monitor object created later (the model filling after the lock
   was taken, an output plugged in) gets its delegate at once, and while holding a fresh answer is asked for at once
   (`monitorsAdded`), because Quickshell fills a new monitor before it adds it to the model, so the answer that created
   it reaches no delegate. Cost of the 100 ms check (nested, `probe-cost`, three runs): +1.2 to
   +1.9 % CPU in the shell (0.8–1.0 → 2.0–2.7 %), Hyprland +0 to +0.6 % (0.3–0.4 → 0.3–0.9 %).
2. An answer reporting the session unlocked is confirmed by a second, fresh answer (answers in the first 500 ms after
   the lock was confirmed are ignored), then the shell takes a fresh lock: `lockLost()` (→ `locking`, PAM aborted,
   secret dropped), the stale lock object is released (the session is already unlocked) and a new lock is requested in
   the same event-loop turn. The carried intent and the marker stay `locked`. This `relock()` is not atomic (the release
   can reach Hyprland before the new request): its only caller is `checkOwnership()` on a confirmed answer
   (`tests/security/reload_order` checks it).
3. `lock()` while locked re-verifies (`verify()`) and answers `already-locked`; it never relocks on an earlier answer
   alone. Before R12 review #3 it relocked at once when one earlier answer said unlocked: on a stale answer the release
   unlocked a really locked session until the new lock arrived (forced baseline: keys reached a window in 12 of 12
   runs). A session found unlocked gets its fresh lock once the next answer confirms it (Quickshell has no synchronous
   Hyprland query; nested: within a few ms).
4. `Lock.secure` = holding AND (just acquired, or Hyprland reported the session locked since the last `verify()`).
   The sleep path calls `lock("sleep")`, which clears it until a fresh answer, so the sleep delay ends only on a
   confirmed lock, after the fresh lock when the session was found unlocked (`sleep-desync` step).
5. Policy for a live foreign locker (e.g. hyprlock): never adopted as Grassfield's own lock and never fought.
   - Present when the shell starts: taken over (rule 4, needed for a dead client's lock); when it releases, the
     session is re-locked by Grassfield.
   - Takes over a live Grassfield lock: left alone (coexist); the session is locked, so `lock status` stays `locked`.
     When it releases, Grassfield takes a fresh lock at once.
   - Only a Grassfield PAM success clears Grassfield's intent, so a user who unlocks a foreign locker then sees the
     Grassfield lock screen and authenticates again (fail closed).

Verified in nested by `tests/security/reload_locked.sh` steps `foreign-takeover`, `foreign-restart`, `lock-desync`
(the desync held on purpose with the dev hook `lock devPauseOwnershipCheck` as a positive control, then `lock lock`)
and `sleep-desync` (dev hook `idle devSleep`), with the fixture `tests/security/foreign_locker/ForeignLocker.qml`
(a Quickshell ext-session-lock client released over its IPC, which logs the epoch ms of its release). Forced races
(R12 review #3): `relock-confirm` (one stale "unlocked" answer forged by the dev hook `lock devForgeUnlockedAnswer`
while the session is locked, then `lock lock` while keys are typed every 4 ms: 12 runs, no relock, nothing reached the
probe window; the same step on the previous code relocked in 12 of 12 runs and keys reached the window in 12 of 12),
`foreign-gap` (foreign takeover then release while keys are typed: release → fresh lock request 9–101 ms over 15 runs
in three sessions, previously 250–1123 ms) and `probe-cost`. Keys typed after the fresh lock never reached the probe
window. The default step order runs the forced races right after `lock`: the crash steps restart the shell, which can
change the window Hyprland refocuses, and the in-window key count needs it to be the probe window.

File watching is disabled in `shell.qml` (`settings.watchFiles: false`, re-applied after every reload since
Quickshell resets it), so only an explicit `Quickshell.reload()` reloads the shell (none in production code; the dev
hook `lock devReload` needs a dev session, see "Dev gate"). Development restarts the shell with `scripts/dev/shell-run.sh`.

## logind, restarts and refusals (security-session audit, round 2)

What changed, all on the lock's side of the rule "only ever adds or keeps a lock; never unlocks, skips or delays one":

- **logind's Lock signal (SS-02).** `loginctl lock-session` / `lock-sessions` and logind.conf's lock actions
  (`HandleLidSwitch=lock`, `HandleLidSwitchExternalPower=lock`, `HandleLidSwitchDocked=lock`, `HandlePowerKey=lock`) make
  logind emit `org.freedesktop.login1.Session.Lock` on the session's object. `shell/security/idle/LogindSession.qml`
  (hosted by Idle) finds this login's session object and runs a second `gdbus monitor` on that path only; a Lock signal
  asks for `Lock.lock("logind")`. The session is found, in order, by `GetSession(XDG_SESSION_ID)` (uwsm exports it to the
  user manager), by the user's `Display` session (`/org/freedesktop/login1/user/self`), then by
  `GetSessionByPID(<compositor pid>)` (Hyprland's instance lock file); the security process itself runs in the user
  manager, outside the session's scope, so logind's "self" session cannot name it. None found: logged, tried again every
  minute. The watcher is restarted after an exit like the PrepareForSleep watcher. **Unlock is ignored** (logged): only a
  PAM success opens the lock (macOS has no remote unlock either). **LockedHint** is set with `SetLockedHint` (the
  session's owner needs no authorization): true once the compositor confirmed the lock, false once the session is
  unlocked; information for other tools (udiskie's hold, and the login screen's scripts, which show a session once it is true).
  A dev session follows nothing and sets nothing (its session is the
  owner's).
- **A session that leaves the screen locks (ADR-0096, 7).** The same `gdbus monitor` hears the session's `Active` property:
  false means that another console is shown (Ctrl+Alt+F2, a login screen, another person's session), and asks for
  `Lock.lock("off-screen")`. `Active` is read once each time the monitor begins to listen. Coming back unlocks nothing. The
  compositor takes the lock while its console is not shown, and draws the lock when it is; `login-session` and
  `grassfield-switch-user` wait for `LockedHint` before they show a session. With the keyboard (Ctrl+Alt+F1) nothing waits: who
  comes back sooner than the security process hears logind (well under a second) sees the session until the lock comes, a moment
  later; an absence that begins and ends while the process is restarting is not seen, and does not lock. While the session is off
  the screen its lock leaves the fingerprint reader alone (`Lock.offScreen`: the open attempt is dropped, the next starts when the
  session is back): the reader serves the session people see. Back on the screen, its displays light if they were off, as after a
  resume from sleep, and go off again after the lock screen's delay without input.
- **A lock with no screen (SS-08).** `Lock.engage()` asks the compositor for the lock whatever the screen count:
  ext-session-lock allows a lock with no surface, and Quickshell adds a surface to the held lock for each screen that
  appears. A request kept back until a screen existed let an output that came up meanwhile show the desktop until the retry.
- **The idle lock across a restart of the security process (SS-09).** Hyprland counts a new idle notification from zero,
  so a restart counted the idle time again (a crash at T-1 s locked at about 2T; a slow crash loop never locked). The
  process keeps `$XDG_RUNTIME_DIR/grassfield-idle-<compositor instance>`: `idle <s>` while its idle monitor reports the
  user idle (s: the `/proc/uptime` second the period began, the monitor's firing minus its timeout), `active` otherwise
  (any input, the lock, an application's inhibitor). A restarted process reads it before writing it, once
  grassfield.json is read (at most 10 s on the defaults): a period that already lasted `lock.idleMinutes` locks at once;
  a shorter one locks at its own deadline unless input comes first (the sheets' activity probe: an input after a pause of
  one second). A user who came back in the second of the restart and gave no pause of a second until the deadline is
  locked (fail closed).
- **The display-off lock across a re-arm (SS-10).** "Require password after the display turns off" starts its delay when
  the unlocked display-off monitor fires; the delay now runs to its first deadline whatever happens to that monitor: a
  change of the power source or of the setting re-arms it (Quickshell reports that as "not idle"), an application's
  inhibitor disarms it; neither is input. Only real input ends it (the monitor reporting activity while armed and not
  being re-armed, or a one-second input probe beside it), or the lock. Its interval is taken at its start.
- **A password typed while the computer goes to sleep** (SS-01's refusal) is dropped and the lock says "The computer is
  going to sleep. Try again after it wakes."; the message goes when the refusal ends. No shake: nothing was wrong with
  the password.
- **No notification daemon started by D-Bus activation (SS-05).** battery-watch, crash-watch and session-end ask the bus
  (`NameHasOwner` / `GetNameOwner`, answered by the bus itself) before notify-send or a call to the name, and send
  nothing while no server owns `org.freedesktop.Notifications` (battery and crash notices are retried; session-end's
  blocked-logout notice is not shown, nothing is ended); migrate-notify waits with `busctl --auto-start=no` and sends
  nothing when no server came. Since the UI audit of 2026-12-10 (10.6) `grassfield-capture` asks `NameHasOwner` before its
  notice (the capture is saved either way; no notice, neither through notify-send nor through gdbus) and `session.lua`'s
  notices wait for the server with `busctl --auto-start=no` (about four minutes after the first 8 s; dropped when none came). A mako or dunst that ships an activatable service would otherwise take the name the shell's
  server needs. A server that leaves between the question and notify-send is the remaining window.
- **A session that dies at once (SS-11).** `grassfield-login` runs the session as its child (TERM, HUP and INT passed on)
  and keeps `~/.local/state/grassfield/login-quick-exits`. Two exits in a row within 20 s of the start of the chosen
  session make the next login start the other session, once (said in the journal); that login sets the chosen session's
  count to one, so the login after it tries the chosen session again and one more quick exit falls back again. A session
  that lived longer clears its count; `grassfield-login set` clears both. Nothing loops by itself.
- **A compositor that crashes (ADR-0041 step 6b; stability audit of 2026-12-30, ST-L01).** Hyprland writes a report as it
  dies (`${XDG_CACHE_HOME:-~/.cache}/hyprland/hyprlandCrashReport<PID>.txt`, verified on 0.57.2). `grassfield-login` looks
  for the report of the Grassfield session it started (the PID `session.lua` leaves in `login-compositor-pid`, a report
  newer than `login-session-start`; without the PID, any newer report), when the session ends and, when it did not see
  that end, at the next start, and leaves `login-compositor-crash`: `extension` when a frame of the report's backtrace is
  in `grassfield-compositor`, else `other`. The next Grassfield session says once, in plain words, "Grassfield stopped
  unexpectedly. Your apps were closed."; after `extension` it loads no extension for that one login
  (`compositor.lua`, reason `crashed`), the shell's notice says so and turns it on again at a click
  (`grassfield-compositor-rebuild --session`), and the login after it loads it again by itself. A crash counts as a quick
  exit however long the session lived, and so does a session the liveness probe marked as never showing a desktop
  (`$XDG_RUNTIME_DIR/grassfield/session-unusable`). Only Hyprland's report is read: a compositor killed outright leaves
  none and is not told from an ordinary end.
- **A configuration Hyprland refuses (ST-L03).** Before a Grassfield session `grassfield-login` runs
  `Hyprland --verify-config` on the session's `--config` file, for at most 5 s. An error Hyprland names is kept in
  `login-config-error` and in the journal; the session starts all the same and `session.lua` says it in Grassfield's
  words, beside Hyprland's own error bar, which stays (ADR-0035, decision 3-15). A verify that cannot run, is cut off or
  gives no verdict says nothing: it never keeps a session from starting. Nor does "execution timed out": a computer too
  busy to read the files in Hyprland's 1.5 s reads them again by itself (`whole.lua`), and nothing in them is wrong.
- **What a session leaves for the next (ST-L10).** The loop detector's ledger and the safe mode state
  (`shell-failures`, `shell-safe-mode` and their `.new`) are removed when a session starts (`autostart.lua`, before the
  units): a logout and login without a reboot no longer starts with the failures of the session before.

Fluidity (same audit):

- Safe mode no longer polls systemd every 5 s (about 50,000 processes a day): it watches the loop detector's flag and its
  failure ledger in `$XDG_RUNTIME_DIR/grassfield` (the shell unit's OnFailure= counter rewrites the ledger at every
  failure: that is the signal), looks every 2 s for 30 s after a change (a unit stopped at its own start limit with no
  flag is seen then), and once a minute as a backstop. grassfield-security.service now makes that directory
  (RuntimeDirectory=, preserved) so the watch has it from the start.
- The lock's ownership probe: a lock inherited at start whose surface holds the keyboard is probed every 100 ms only while
  the displays are on; while they are off for lack of input it is probed every second, the rate of any held lock (the
  first input lights them and brings the 100 ms back). A lock surface that lost the keyboard keeps 100 ms, except while another
  console is on the screen (ADR-0096: none can have it then; back on the screen, 100 ms again). Before, a
  crash-restore kept ten Hyprland queries a second all night.
- The crash-recovery marker is still written before the lock request (a crash while the lock surfaces are created must
  find "locked" at the restart; moving it after the request would lose that lock), but costs one write instead of two
  reads and a write.
- The UI's double read of the published state and `LockClient.motion` are the UI's (shell/services, another scope).

What a real session must show (not offscreen): `loginctl lock-session` locks; `loginctl show-session -p LockedHint`
follows the lock; a lid close with `HandleLidSwitch=lock` locks; a crash of the security process 1 s before the idle
deadline locks at the deadline.

## The login screen on greetd (ADR-0071; GF-015, D-2; owner decision "Écran Grassfield", 2026-12-08)

Omarchy 4.6 and later log in through greetd, and greetd is Grassfield's only login path: SDDM (Omarchy before 4.6) was
dropped by owner decision Q-30 (ADR-0071 A-13): no SDDM theme, drop-in or session entry is shipped, the install script refuses a
login manager other than greetd unless Omarchy's own update, offered first, moves it there, and `grassfield-login-check` warns
on one ("this login screen starts Omarchy"). Nothing of Grassfield ever enables, disables or removes a login manager. On greetd
Grassfield shows its own login screen, which starts `grassfield-login`; Omarchy's configuration is never edited and comes back
exactly when grassfield-desktop is removed.

- **Start.** `/usr/lib/systemd/system/greetd.service.d/zz-grassfield.conf` (sorted after Omarchy's `10-` and `20-`
  drop-ins) resets ExecStart to `/usr/lib/grassfield/greetd/grassfield-greetd-start`, guarded by `[ -x ]` with `exec greetd`
  as the fallback. The script (root, R12) derives `/run/grassfield-greetd/config.toml` from the file greetd would read
  (`/etc/greetd/greetd.conf`, else `config.toml`), line for line, swapping only Omarchy's greeter command (same user
  argument) for `/usr/lib/grassfield/greetd/greeter` and Omarchy's autologin command for
  `/usr/lib/grassfield/greetd/login-session`, then runs `greetd --config` on it. vt, `text_mode`, the sessions' PAM service
  (`omarchy-login`), the greeter user and the autologin user are Omarchy's.
- **The allowlist** (R12 review, 2026-12-09). Only what `omarchy-system-login` writes passes: blank lines, `#` comments,
  the four section headers exactly (`[terminal]`, `[general]`, `[default_session]`, `[initial_session]`), and bare
  `key = value` lines with the keys greetd reads there (`vt`, `text_mode`; `service`; `command`, `user`), each once per
  section, with a plain value (a string without quote or backslash inside, a number, `true` or `false`).
  `[default_session]` must say `user = "greeter"`; the autologin user is a login name. A quoted or dotted key
  (`initial_session.command = …`), an inline table, an array of tables, a trailing comment, an unknown key or section, or a
  key before any section refuses the file (tests/fixtures/greetd/bad-*.toml).
- **Fail safe** (greetd runs Omarchy's configuration unchanged, one journal line says why): a configuration the allowlist
  refuses (another greeter or autologin command, anything but a login name after the greeter, no `vt`, missing, empty or
  unreadable); a missing greeter file, `grassfield-login`, `Hyprland` or
  `quickshell`; `/run/grassfield-greetd` a link, not root's or not writable; and **the third start of greetd within 300 s**
  with Grassfield's login screen (greetd ends whenever its greeter ends without a session; systemd restarts it): that start
  writes `/run/grassfield-greetd/fallback` and Omarchy's login screen is used until the next boot. Every path ends in
  `exec greetd`.
- **A login screen that hangs (stability audit of 2026-12-30, ST-L06).** The greeter leaves a watcher beside its Hyprland
  (`greeter --watch <pid>`, ended with it). Every 15 s it asks the compositor (`hyprctl --instance <its instance> layers`)
  and the UI (`quickshell ipc --pid <its quickshell> show`, answered by the thread that draws); neither question writes
  anything, and the UI still writes no file. One that answered and then does not four times in a row, or a compositor that
  answered six times while no layer of the UI was ever there and the UI never answered, ends the login screen (SIGKILL
  for its UI, which would outlive it; SIGTERM for Hyprland, SIGKILL 5 s later; one journal line): greetd ends and starts again as after any other end of its greeter, and the third
  start within 300 s still gives Omarchy's. What never answered is never judged by its silence, so a compositor that hangs
  before its first answer is still not seen.
- **The greeter.** greetd runs `greeter <user>` as the `greeter` user (no home): it validates the user (else the first
  person's account, as Omarchy's), exports the layouts (Omarchy's `default/splash/layouts` helper, else
  `/etc/vconsole.conf`; XKB name characters only), the language (next item), and runs Hyprland on
  `/usr/share/grassfield/greeter/greeter.lua`, which registers `quickshell --path /usr/share/grassfield/greeter/ui/shell.qml`
  (and the exit after it) before any setting, and applies each setting block through `pcall`: a setting this Hyprland
  refuses never costs the greeter (Hyprland 0.56.2 records an unknown key and goes on; verified). Output goes to the
  journal (`grassfield-greeter`). While Omarchy's splash hold says so (`/run/omarchy-splash-hold/adopt`), the launcher
  exports `AQ_SPLASH_ADOPT=1` as Omarchy's greeter does (no mode set again after the boot splash); it does not set
  `misc.startup_hold_layer` (absent from Hyprland 0.56.2; a hold whose layer never appears would leave the splash on
  screen), so the ground colour may show for a frame. It exports `QSG_DISTANCEFIELD_ANTIALIASING=gray`, as the session does (ADR-0003):
  without it Qt Quick gave every letter orange and blue edges (VQ-045). Test hooks (`GRASSFIELD_GREETD_*`, `GRASSFIELD_GREETER_*`) act only
  in a development process that is not root (ADR-0019); greetd's start and its greeter never read them.
- **Its language is the person's.** Omarchy keeps the system's locale in English and each person's language in a file of
  their own (`~/.config/uwsm/env.d/50-omarchy-language`), which the `greeter` user cannot read. `grassfield-login-language`
  (a user unit, run at each login and by a `.path` unit whenever that file changes, and once by the installation script)
  reads the file's `LANG` without running it and writes it, when it differs, as the account's `Language` in AccountsService (a
  person may change their own without a password). The launcher asks AccountsService for the language of each listed account
  (locale names only; it gives up at the first question left without an answer, 3 s) and exports `LANG` (the named account's,
  else `/etc/locale.conf`'s), `GRASSFIELD_GREETER_LANGUAGES` and the layouts' names in those languages
  (`GRASSFIELD_GREETER_XKBNAMES`, from xkeyboard-config's own catalogs through `shell/platform/layout-names.py`). With several
  accounts the screen changes to an account's language when it is chosen.
- **No emergency config** (R12 review, round 2). A Hyprland config that fails at its top level (a syntax error, an API a
  later Hyprland renamed) and so registers no bind gets Hyprland's emergency binds (`Config::Lua::EMERGENCY_PCALL`:
  SUPER+Q a terminal, SUPER+R `hyprland-run`): a shell as `greeter` at the login screen. Two guards: `greeter.lua` binds a
  key no keyboard sends in practice (SUPER+CTRL+ALT+SHIFT+F24, running `true`) as its first statement, so an error further
  down leaves a bind registered; and `grassfield-greetd-start` runs the installed Hyprland's `--verify-config` on
  `greeter.lua` before it chooses Grassfield's login screen (as the `greeter` user through `setpriv`, no PAM, with its own
  primary group, no new privileges and no capabilities, since `--verify-config` runs the config's top-level code; in a
  private runtime directory removed after; about 0.1 s, at most 30 s then killed): anything but "config ok" with exit 0, or no `greeter` user, starts
  Omarchy's login screen (tests/fixtures/greetd/broken-greeter-*.lua). Hyprland offers no switch that turns the emergency
  binds off (its headers name only that one code path).
- **Its form.** Dark only: the greeter user has no settings, and the lock screen draws the dark palette on the default
  artwork. **Increase Contrast and Reduce Transparency** are not read: before a login no user preference
  exists that the greeter may read (the settings are the user's own, in their home, which the `greeter` user cannot and
  must not read), and Grassfield has no machine-wide accessibility file. What the default guarantees instead: every role
  of the login screen meets A2 at default contrast over every Mist level and backdrop (`tests/visual/contrast-roles.json`,
  `just check-contrast`, each role measured over the backdrops it names). Reduce Motion is forced (the greeter cannot know
  the user's choice): every motion takes its
  Reduce Motion form, so a wrong password dims the field within 100 ms instead of shaking it (the cue that does not rely
  on colour). Highland Mist of the lock class and the lock's own face from Grassfield.Ui (`LockMist`, `LockClock`,
  `AccountPicture`, `PasswordField`, `LockMessage`, `ShakeCue`): no third copy of the lock screen. The keyboard button says
  what it changes ("Keyboard: French", a keyboard glyph before it) with the layout's name in the screen's language; without a
  translation it is the English name of `/usr/share/X11/xkb/rules/evdev.lst` (xkeyboard-config, a Hyprland dependency), and
  the code when it has none. A wrong password typed with another layout than the first also says which one is set. `GRASSFIELD_GREETER_OUTPUT` (the nested test's output) is read only in a
  development process; the launcher unsets it and `GRASSFIELD_DEV` outside one.
- **Several accounts: the account picker** (owner decision Q-31, ADR-0071 A-14; R12). A person's account is a UID in
  `/etc/login.defs`' `UID_MIN`..`UID_MAX` (1000..60000 when unset) with a shell that is not `nologin` or `false`: the
  launcher picks the default account and lists the accounts by that one rule and exports them
  (`GRASSFIELD_GREETER_ACCOUNTS`, `login:Full Name` lines, login names in its own form, at most 24). With two or more, the
  account column starts as the picker (`AccountPicker.qml`): one tile per account, the lock face's `AccountPicture` (the
  initials: the greeter user reads no picture) over the name, the full name or else the login name, on the default account.
  Keyboard first: the arrows move (in the reading order, Up and Down between wrapped rows), Return or Space chooses, Tab
  goes on to the foot; a click chooses; the tile with the keyboard shows the lock face's white ring (3 px outside, keyboard
  only); the list is named "Accounts" and each tile "Account: <name>". Choosing shows that account's face and field; Escape
  on the empty field (after a first Escape that empties it or cancels an attempt) or the foot's **Change User** (disabled while greetd checks a
  password or starts the session, as Escape is) goes back to the picker, the attempt cancelled first. `Login.user` is set only by `choose(index)`, from the validated list, while
  greetd is idle, and emptied only by `unchoose()`: greetd is only ever asked for an account the launcher listed or named.
  One account: no picker, as before. The lock screen offers "Change User" to reach this screen on another console (ADR-0096; below, "The lock screen's look").
- **Restart and Shut Down** (integrator decision, 2026-12-09, the habit of a login screen): two named buttons run the fixed
  `systemctl reboot` and `systemctl poweroff`, after two presses within `lock.powerConfirmMs` (the first arms and relabels
  the button, "Restart now?"; Escape, Tab away, a click, typing or the end of the window disarms it); only the confirmed
  press runs the argv (tests/ci/greeter_ui.py, greeter_nested.sh scenario 8). The foot buttons never take the keyboard on
  a click, and any click on the screen focuses the password field (scenario 10). Their focus ring is the lock face's white
  ring (3:1 over the Mist on any wallpaper). Busy is said once, by the field's placeholder. logind allows them without a password to an active local session
  (`org.freedesktop.login1.reboot` and `power-off`: `allow_active` yes in systemd 262.1's policy, read 2026-12-09); greetd's
  greeter session is the seat's active session. **While somebody's session is open on the computer** they are not there (ADR-0096,
  6): `49-grassfield-login-screen.rules` refuses the greeter the `-multiple-sessions` forms of reboot, power-off and halt, the
  screen asks logind's `CanPowerOff` at its start and at each `SessionNew` and `SessionRemoved`, and the foot says "A session is
  open: the computer cannot be shut down from here.". The launcher holds logind's `handle-power-key` and `handle-reboot-key`
  (`systemd-inhibit`) as long as the screen runs. No other process than these two, `hyprctl switchxkblayout all <index>`, and
  `busctl` and `gdbus` for that question.
- **Before the login screen has the console** (ADR-0096, 3): `quiet-console` turns the console's echo off, empties it and throws away
  what was typed, run by `grassfield-switch-user` before it shows a console, by the launcher and by `login-session` first of all. The
  launcher starts Hyprland only on a configuration this Hyprland loads: `grassfield-greetd-start` writes what it judged
  (`/run/grassfield-greetd/verified`: Hyprland, `greeter.lua`, pacman's database), and the launcher asks again when one changed.
- **The password** (the UI, `packaging/greetd/ui/`, Quickshell.Services.Greetd): copied once, the field emptied before
  `Greetd.createSession`; it answers the first secret prompt only and the copy is cleared at once; a failure, a greetd
  error, Escape (`cancelSession`) or a second secret prompt clears it and empties the field. Never logged or written.
  What the screen says is a sentence of its own in the StateMessage voice (UI audit 2026-12-09, 10.5; ADR-0071 A-15): a
  wrong password "Incorrect password. Try again.", as often as it is wrong (greetd has ended that attempt itself: the greeter
  does not cancel it, and an error that arrives while no attempt is under way is not said; tests/shell/greeter_conversation.sh);
  any other PAM refusal (a locked or expired account) "Signing in was refused
  for this account. Try again later, or ask the computer's administrator."; a greetd error before the session "The login
  service stopped this attempt. Try again; if it happens again, restart the computer.", after it "Your session could not
  start. …". PAM's or greetd's own words (cleaned, one paragraph, 160 characters at most) only go behind **Show Details**, a
  foot capsule under the message (Tab after the field), never in the message; PAM's information lines (a fingerprint prompt)
  are shown as PAM wrote them. Nothing is logged (no log call in the greeter, `tests/ci/greeter_ui.py`). The UI starts exactly
  `["/usr/lib/grassfield/greetd/login-session"]` (a constant). An empty account name is refused before greetd is asked.
- **The session.** `login-session` runs `/usr/lib/grassfield/grassfield-login` under `systemd-cat`
  (`grassfield-session`), for the greeter's logins and greetd's autologin alike. `grassfield-login` takes the account's home
  when `HOME` is unset; its Omarchy session on 4.6 is Omarchy's `default/splash/login-session`, then 4.6's
  `default/wayland-sessions/omarchy.desktop`, then 4.5's and the stock session files. SS-11 is unchanged.
- **Checks.** `grassfield-login-check`'s test hooks (`GRASSFIELD_LOGIN_ROOT`, the daemon's command line) act only in a
  development process that is not root; the package's scriptlet (root) always checks the real system. It follows
  `display-manager.service`: on greetd it reports the drop-in (missing or
  masked), a later drop-in that sets ExecStart, the greeter's files, whether the configuration can be taken over, this
  boot's fallback, and a greetd that was not started on Grassfield's configuration (restart once; asked of the running process,
  never of a file's date, which every update changes). `login-session` starts `grassfield-login start`; typed by a person without
  an argument (on a terminal, or inside a session) `grassfield-login` only says the choice and its usage, and a start uwsm refuses
  because a session runs counts for no quick exit (SS-11).
- **Way out when the login screen draws but cannot be used** (no fallback: greetd sees nothing wrong): Ctrl+Alt+F2 for a
  text console (systemd's on-demand getty; greetd holds only vt 1), log in, then as root a link
  `/etc/systemd/system/greetd.service.d/zz-grassfield.conf -> /dev/null` (or remove grassfield-desktop) and restart: greetd
  then shows Omarchy's login screen. `grassfield-login set omarchy` does not help there (the login screen is the issue).

Tests: `tests/shell/greetd_start.sh` (the derived file against Omarchy 4.6's own outputs, every fail-safe path, the crash
fallback, the drop-in parsed by `systemd-analyze verify`, the greeter launcher), `tests/shell/login_session.sh` (the 4.6
Omarchy session, the check on greetd, on SDDM and with no login manager), `tests/shell/public_install.sh` (greetd plans,
install, `--session`, uninstall; SDDM refused, or moved to greetd by Omarchy's update first, ADR-0071 A-13), `tests/shell/greeter_nested.sh` (the UI in the nested session against a fake greetd: never PAM, see below).
A real greetd boot on Omarchy 4.6 is the owner's check (`docs/install.md`).

## Test safety: never submit to PAM in nested
A password submitted on the lock screen is checked against the owner's real account (`omarchy-lock-password`), and a
wrong one counts a `faillock` failure shared with sudo (deny=10 → a 120 s lockout). The nested lock tests must never
cause one. R12 review #3 found 22 real submits in the logs of this tree's nested shells (2026-10-18). Root cause
(counter-review): another worktree's test (`tests/shell/overview_two_outputs.sh`, typing a tag plus Return through the
old `keys.sh`, which trusted `.dev/nested.wayland`) typed into these lock sessions after the `wayland-2` socket name
was reused; main's `dev_nested_target` guard (verified nested target for keys/pointer/shot/ipc) closes that path.
Independent guards here:
- The shell suppresses PAM in dev (see "Dev PAM suppression"): without `GRASSFIELD_DEV_ALLOW_PAM=1`, a submit is
  swallowed and logged, never reaching PAM, and the lock shows "dev: password checks disabled".
- `tests/security/reload_locked.sh` types only through `type_letters <delay> <word>`, `bg_type <word>` (fixed,
  validated arguments: `[a-z0-9]` words, a numeric delay; no option passes through) and `press_key Escape`. It
  sources `tests/security/pam_audit.sh` (read-only; finds this tree's instances by the `Launching config` line of each
  Quickshell `log.log`, since `instance.lock` is not text and `.dev/shell.log` is overwritten on restart) and, against
  a baseline taken when the run starts, scans EVERY instance log of this tree for `authenticating (submit)` (a real PAM
  call) and `dev: PAM submit suppressed` before the run and after every step; on the first new one it stops the nested
  session (`nested-down.sh`) and exits 4, loudly. The `pam-audit` step reports the run's attempts (must be 0).
  `tests/security/pam_audit.sh` alone lists every instance with an attempt (run on the 2026-10-18 logs: 20 instances,
  22 submits).
Only wrong attempts are ever used for the L2 failure path, and only by the owner with `GRASSFIELD_DEV_ALLOW_PAM=1`
(at most 3 per run; faillock deny=10).

## The lock's backdrop and data (ADR-0040 step 4a, ID-7, ID-2, ID-15; ADR-0016 section 6, W8)
Display only: nothing below can lock, unlock, delay engaging the lock or keep it from failing closed.
- **Backdrop.** The wallpaper each output shows, sharp (IQ-W4 A): the desktop records it in `wallpaper.json` `shown`
  (`WallpaperState.setShown`); `WallpaperState.lockBackdrop(output)` (`WallpaperConfig.lockBackdropOf`) gives the lock a
  picture only as a plain cache name (`<32 hex>.jpg|png`) directly in the prepared or the video folder (a video's poster),
  else the colour, else the artwork and variant the output draws (the artwork is also every picture's fallback).
  `LockStill.qml` (one per output, in `LockStills.qml`, which `Lock.qml` creates at run time, last, never as a declared
  child: a display file that fails to load costs the backdrop and the picture, never the lock) decides it while the
  session is unlocked, when the wallpaper changes: a picture is checked again by absolute path and argument vector
  (`/usr/bin/realpath -m -- <prepared> <video> <file>`: the file's real path must be a plain cache name directly in one of
  the two folders' real paths; `/usr/bin/stat --printf %f|%s --`: the raw mode, which no locale translates, a regular file
  of at most `wallpaper.lockStillMaxBytes`), one process per step and request, an answer of a superseded request dropped, then
  decoded by a hidden `Image` (`cache: true`, no `sourceSize`: the helper wrote it at the output's physical size, and a
  `sourceSize` would key Qt's pixmap cache on each window's scale; Qt's image allocation limit bounds a file that is not
  what it should be; Qt's `@2x` lookup is off for the shell, `QT_HIGHDPI_DISABLE_2X_IMAGE_LOADING=1` in its unit, so the
  decoded path is the checked one). Any failure (gone, outside the cache, too large, not decodable,
  `wallpaper.toolTimeoutMs` without an answer) gives the artwork, logged. No user original and no video decoder enters the
  module. Known limit (opus review of cbd6ef05, MINOR 1): a process of the same user writing the 0700 cache can still swap
  the file between the check and the decode, or give another image format under the cache name; bounded by the size cap,
  Qt's allocation limit and the timeout, and the lock itself is unaffected; ADR-0041 S2 narrows it.
- **Taken once.** A lock surface (`LockView`) adopts its output's backdrop when it is created, or when it is first decided
  (a hotplugged output, a wallpaper that changed just before the lock), at most `wallpaper.firstShowTimeoutMs` later, then
  the artwork; until then the surface's own colour shows: the output's ground (`Ground.of`, ID-2, ID-15), under the scrim
  and the text, which are there at once. Before the surface knows its screen that colour is the ground the compositor was last
  given (`Lock.groundOf("")`: `session.ground` without display data), never black (R12 review of the finish campaign, J6: one
  ground from boot to desktop); `takeGround()` then takes it once and ends that binding. `Lock.groundOf()` reads no display data: it gives the same
  ground for every output (`session.ground`, else `Tokens.sessionGround`), so a per-output ground is not shown before the artwork. Its `Image` asks for the url `LockStill` decoded, with the same options, so the
  pixmap cache gives it already decoded. The account's full name and picture are taken at creation too: the picture only
  when `Lock.qml`'s `avatarPreload` (the shell's PNG copy of at most 256 x 256, same options) has decoded it, else the
  initials. Once the lock shows nothing on it changes but the clock, which `SleepInhibitor.afterResume` refreshes
  (`Lock.resumed`, T-14), and the moving artwork's clouds (below).
- **The hills' pictures** (ADR-0131, owner decision Q-197; R12). The Grassfield artwork the lock and the login screen draw shows pictures of the package (`ui/Grassfield/Ui/hills/`, WebP and PNG, root's files, by fixed names:
  the record's variant passes `WallpaperConfig.lockBackdropOf` (`ART_VARIANT`), and only the eight names of `HillsSeen.js` give a file, `Hills.known`; `LockView` and the login screen take the hour through `Artwork.parse`, which reads
  anything else as the default). `LockStill` reads the output's own ahead, aside and hidden, once its backdrop is known to be the artwork, with the component and the size `LockView` draws it with; no decision waits for it and it decides
  nothing. Without it, `LockView` reads the file as it shows, which holds the security process's interface thread for one decode (69 to 109 ms in the review's measures, 262 ms cold on a loaded machine; at most 2560 x 1440, once for each
  picture and size): it can put off an output's first frame by that much, after the lock was asked for, and never keeps it from engaging. A surface that comes while the read ahead runs (an output plugged in on the lock) shows its ground
  until that read ends, its field already focused. A file that cannot be read leaves the drawn hills. `LockView` reads none while the output's own still is about to show (`pictured`). The text stays over the same scrim and the lock's
  Mist. Tests: `tests/unit/tst_hills.qml` (the eight names, and that every source in `GrassfieldHills.qml` is a file of the package).
- **The moving artwork** (ADR-0040 step 9, as the integrator decided in the review of e067f26f, after P1 measured 3.70 %
  with the clouds moving on the desktop): with `wallpaper.moving`, the Grassfield artwork's clouds (with its mist and its near grass, `shaders/hills.frag`) move on the lock screen
  only; the desktop draws them still. `LockView` takes the setting once, at creation, and
  where the desktop's clouds rest until they first move (a surface whose output is known only after its creation starts
  from that output's clouds) (`WallpaperState.motionOf`, through `LockStills` and `Lock.qml`'s `moving` and `motionOf`:
  display data, without the stills off and from 0); they move by the artwork's own `wallpaper.movingFrameMs` Timer while the
  backdrop is the artwork, not while releasing, not under Reduce Motion and not while `motionHeld`: `Lock.qml` holds them
  while the displays are off (`Lock.displaysOff`, which Idle sets from its own `displayOff` in a change handler outside
  `setDisplays`) and once the controller is unlocked, should a surface outlive the unlock (opus review of bdc11b2d). When the release fade starts they slow down
  linearly to a stop within it (`Easing.OutQuad` over `Appearance.duration(lock.fadeOutMs)`, the controller's `releaseMs`,
  from the running speed: `WallpaperConfig.lockMotionRest`, half the fade further on), and the view sets `motionRest`, which
  `Lock.qml` hands to the desktop at once (`restMotion`, in a `try`; `WallpaperState.setMotion`), so the desktop under the
  lock is the frame the lock comes to rest on. Nothing waits for it: the release stays the controller's timer, the view
  emits no new signal and calls nothing; a lock request during the fade stops the slow-down and lets them move on from
  there. A renderer without shaders, or a shader that does not load, keeps the still picture. Known limit: where the processor
  draws in the place of a graphics card (no usable driver), the layers take most of its time and the password's dots come late
  (the review measured gaps of 0.2 s, 1.3 s on a loaded machine, against 0.06 and 0.1 for the drawn clouds); no key is lost,
  and the setting is off by default. Not on the lock path (`tst_lockbackdrop.qml`: `lock()`, `engage()`, `release()`, `restore()` read none of it).
- **Mist** (ADR-0068 lot 6, over IQ-W4 A's bands): see "The lock screen's look" below and "Lock screen contrast"; A2 holds per
  band by the same argument as before: every text line lies on the near plane (`lock.mistBandAlpha`).
- Tests: `tst_wallpaper.qml` (`lockBackdropOf`, `withShown`; `motionIn`, `withMotion`, `lockMotionRest`), `tst_lockbackdrop.qml`
  (`test_theCloudsMoveOnTheLockOnly`), `test_contrast_tokens.py` (the model matches the scrim's lines,
  the clear band below the text bands), `lock_surfaces.sh` (the clock's one refresh), `tst_wallpaper.qml`
  (`lockStillReal`, `lockStillStatOk`). The pixmap cache hit was checked offscreen on Qt 6.10 by the reviewer. NOT VERIFIED
  (no Quickshell or nested session here; required before the merge): the real `Lock.qml` loading
  (`tests/security/lock_monitor_model.sh`, `dev_gate.sh`, `reload_locked.sh`), L1 to L5, a hotplugged output while
  locked, the clock after a real sleep, the A2 lock run over the new backdrops (`tests/visual/contrast.sh --surfaces lock`).


## The lock screen's look (ADR-0068 lot 6; cahier des charges § 6.8, § 5.2, R-4.4.1, R-5.3.2; docs/design-system.md sections 4, 5, 12.16)
Display only, like the backdrop above: nothing here can lock, unlock, delay engaging the lock, take a key or show anything
more before authentication (no notification, window, media or account data beyond the name and picture of SEC5). Every change
goes through the security review (R12), visual ones included.
- **Highland Mist of the lock class.** `LockView` draws the Mist itself over the sharp backdrop: the compositor draws nothing
  behind a session lock (no blur region can be asked for), so it is the Mist without blur, tint and grain kept (the Reduced
  profile of cahier § 5.2, as the app sidebars), and the backdrop stays sharp (ADR-0040 IQ-W4 A). The tint is the dark Mist's
  (the dark palette's `materialTint`, `mist.tintDark`) whatever the appearance: the lock draws the dark palette (ADR-0041 S4,
  `tests/security/lock_palette.py`), so it uses the lock class's dark density (0.42) and never its light one (0.38). Two
  reliefs (cahier § 5.2 "Profondeur"): the far plane, the lock class's density at the Mist's level
  (`Appearance.mistDensity("lock", t, true)`: `mist.classLockDark`, x`mist.levelLightScale` at Light Mist, moved by the
  transparency slider; the security host, pinned, binds neither the slider nor the level, so the real lock draws at their
  defaults, or Opaque under Reduce Transparency), over the whole surface; the near plane under the two text bands (the date and clock, the account
  column; between the band edges, bound to the two columns' geometry, the Mist thins over the whole clear part and reaches the far
  plane half way, eased at both ends, so that no edge shows; `lock.scrimFeather` is the least ramp), that
  density raised to `lock.mistBandAlpha` 0.68. Reduce Transparency: both Opaque (`mist.levelOpaque` 1, over the lock's
  own opaque backdrop: the wallpaper still, the artwork or the ground colour, never the session, `session_lock_xray` off),
  no grain.
  Increase Contrast: `mist.contrastBoost` on both (`Appearance.mistRaised`), no grain. The grain (`MistGrain`, the tile and
  shader `Material` draws, laid in window coordinates: fixed to the screen) over both planes, in the dark Mist's colour and
  strength, a child of the Mist (it fades with it). No `Material` on the lock (its colours follow the appearance), no
  effect on the backdrop. The idle dim carried over (ID-8), the fades (IQ-T2) and the field's behaviour are unchanged.
- **What the security process follows**: Reduce Transparency, Increase Contrast, Text Size and Reduce Motion (bound by
  `SecurityHost.qml`). Not the transparency slider, the Mist level or the density: the host, pinned by its hash (R12), binds
  none of `Appearance.transparency`, `mistLevel` or `density`, so the lock (and the sheets) stay at the Mist level and the
  default transparency unless Reduce Transparency is on. A host change binding them is the security review's (Known
  limitations).
- **12 or 24 h, and the name** (UI audit 2026-12-09, 5.9; R12). The lock's clock takes its 12 or 24 h from the menu bar
  clock's own setting (`menubar.clockHours`: "12", "24", or "auto", the locale's short time format, as the menu bar reads
  it): `Lock.qml` passes `Settings.menubarClockHours` (read-only, as `lock.showUser`) to `LockView.clockHours`, which gives
  it to `LockClock.hours` (`LockFace.clockFormat(localeFormat, hours)`, then `ClockHours.timeText`: Qt writes a 12-hour pattern
  without AM/PM in 24 hours, audit of January 2027, VQ-029); the lock's own form stays (no AM/PM, no leading zero). The login screen has no user settings and keeps "auto". An account without a full name shows its login name and
  the initials from it (`LockFace.accountName`, `AccountPicture.loginName`, `LockView.loginName`): `Lock.qml`'s display
  login is USER, else LOGNAME, else the `/etc/passwd` account whose home is HOME (`LockMachine.loginForHome`, read with the
  file the lock already reads); display only, never the PAM user (`loginName`, from USER, is unchanged).
- **Clock**: `ClockText` (Grassfield.Ui), the clock role (R-5.3.2, R-5.3.5): Grassfield Sans at
  `typography.clockSize` 96 (Text Size, never density) and `typography.clockWeight` 400, the optical size following the size. The
  digits are the face's tabular ones (`tnum`), in one text measured by a `FontMetrics` with the same font (R-5.3.4): the time never
  moves sideways as it changes. Palette-free: the view gives
  `colors.text`. Its accessible name is the view's "Time: %1" (the same string and context: its French stays). The date and
  the name keep the text roles. The date is at `lock.dateSize`, the type
  scale's 26 (`typography.headingSmall`; UI audit of 2026-12-12, T6, settled in the R12 review: it was 22, off the scale),
  weight 600, following Text Size like the clock; at 1.3 the date and clock stay as wide as a 1366-pixel screen at most and in the top half of a 768-pixel
  screen (`tst_lockmist.qml`, `test_theDateIsOnTheScaleAndFits`); the screen saver's date refers to it. The initials of an account picture with no photo (`lock.initialsSize` 26) are drawn
  at their own optical size too (`Appearance.axes`, R-5.3.1). `lock.clockSize` is now read by no
  surface but through the screen saver's `saver.clockSize` reference (ADR-0032), and `lock.clockWeight` (the former
  clock's 600, read by nothing) is retired (UI audit of 2026-12-09, wave 7); the SDDM greeter that drew them was dropped
  (owner decision Q-30).
- **Password field**: unchanged behaviour; corner `lock.fieldRadius` 26 (docs/design-system.md 12.16; a capsule on the 32 px
  field); the return arrow's disc at `lock.submitFillOpacity` 0.22, twice when hovered (was the glass rim's
  `material.highlightOpacity`, retired with the glass).
- **Background**: unchanged, the wallpaper the output shows ("The lock's backdrop and data"), whose fallback is the Grassfield
  artwork the output draws: with a wallpaper of the Grassfield collection (the default) the lock shows it. Open (cahier § 6.8,
  "fond issu de la collection Grassfield"): whether the lock must show a piece of the collection even when the desktop shows a
  picture of the user's own; not decided in lot 6.
- **"Change User"** (cahier § 6.8, docs/design-system.md 12.16; ADR-0096) stands at the foot when the computer has two person accounts
  or more (the login screen's rule: a user id from 1000 to 60000 and a shell that lets one in, `LockMachine.personCount`) and greetd runs
  Grassfield's login screen in this boot. It shows a login screen on another console; this session stays locked. `LockSwitchUser.qml`
  runs one fixed command, `systemctl --no-ask-password start grassfield-switch-user.service`: no state of the lock, no PAM and no
  release is touched, and a failure is said under the field. Tab reaches it from the field, Space or Return press it, any other key goes
  back to the field. The Grassfield menu has "Change User…" under the same conditions (owner decision Q-165; `changeUser` of the published
  state): it locks first, and the login screen is asked for only once the compositor holds the lock. That request is forgotten when the lock does not hold within 15 s, when
  the computer goes to sleep and when another console is on the screen, and nothing is offered in a development session
  (`tests/security/change_user.sh`). The login screen shows its account picker only with two or more person accounts too (owner decision Q-31, ADR-0071
  A-14).
- **The keyboard layout** (audit of 2026-12-24, A3-19): with two layouts or more, the code of the one in use stands at the start of the
  field ("FR", "US": the menu bar's label), and a click takes the next one, as Ctrl+Space does (the binding works while locked).
  `LockLayout.qml` asks Hyprland once per lock and at each `activelayout` event; two fixed commands; nothing shows without an answer.
- **The fingerprint reader** (A11-24) is said in the line under the field: "Or touch the fingerprint reader" while it waits (after an
  error and the Caps Lock hint), "Fingerprint not recognised. Try again, or enter your password." after a finger it did not know (a
  line of error that a new instruction follows; the text is never read), "Fingerprint not recognised. Enter your password." once three
  of them stopped it. Display only (`Lock.readerState`).
- **Waking the locked screen** (A1-14). A key pressed while the displays are off, or within `lock.wakeGraceMs` after they come on, wakes
  them and is not the password's first letter: Space, Return and the arrows go nowhere; a letter stays in the field, so a password can
  be typed blind, and leaves it when nothing follows within `lock.wakeLetterMs`. The filter only ever takes keys away; it submits
  nothing (`LockView.takesWakeKey`, `PasswordField.keyFilter`).
- **Several displays** (visual audit of January 2027, VQ-060). Each display's lock surface has its own field, and the compositor gives the
  keyboard to the surface under the pointer. What is typed follows the keyboard: when it comes to another display's view, the text leaves
  the field it was in and goes into that one, in one step, and one field alone holds it (`LockTyping.qml`, one for all the surfaces, which
  keeps the view and never the text; `PasswordField.moveTo`). Before, Return acted on an empty field, or sent the end of a password alone,
  a refused attempt. A field that takes no key gets nothing and nothing is lost; the field that takes what was typed has the focus, so
  Return is its own even when Change User had it; the key that woke the displays was seen for every display, so the next Space is the
  password's, and a letter that woke them keeps its rule on the display it goes to; a display unplugged takes what it held with it. It
  submits nothing and changes no state of the lock, and the text goes to a `PasswordField` alone (`tests/ci/greeter_ui.py` holds the two
  ends of it; `tests/security/lock_displays.sh`; seen on Hyprland 0.57.2 with two displays: half the password on each, one Return, unlocked).
- **Too many wrong passwords** (A1-03). After ten refusals in a row Omarchy's PAM stack (pam_faillock, `deny=10 unlock_time=120`)
  refuses the right password too. After a refusal the lock reads that account's own tally (`/run/faillock/<account>`, read-only) and the
  two numbers of the PAM file: locked out, the message is "Too many wrong passwords. Try again in 2 minutes.", which counts down and
  goes with the wait. The authorization sheet says the same for the person's own account; another account's tally cannot be read. It
  chooses a sentence: nothing is asked before a password is checked and none is kept from being checked (`Faillock.qml`,
  `LockMachine.lockedOutSeconds`; anything unreadable says the usual sentence).
- **The security process's other surfaces**: the authorization sheet (`AuthDialog`), the password sheets (`SecretSheet`), the
  notices that stand where they were ("Request cancelled", "Password sent") and the safe mode alert (`SafeModeCard`) are
  `Material` of the panel class with the alert elevation (docs/design-system.md 4.3, 7, 12.10), as every sheet and alert of the
  UI; the safe mode window leaves room for the alert's shadow (`SafeModeCard.shadowMargin`). No surface of the tree draws the
  former glass any more (a `Material` with no class, `glassClass`, the specular rims, `glass.menu`, `glass.contrastFrost`,
  `material.highlightOpacity*`; `tests/unit/tst_glassclasses.qml`).
- Tests: `tests/security/tst_lockmist.qml` (the Mist's expressions and levels, the floor, decoration only, the clock, no
  account switch, the other surfaces), `tests/security/lock_palette.py` (the dark Mist, its grain and ClockText palette-free;
  85 mutants), `lock_palette_render.sh` (the real surface draws the same image in both appearances),
  `tests/unit/tst_clocktext.qml`, `tst_glassclasses.qml`, `tests/visual/test_contrast_tokens.py` (the lock roles on the near
  plane at both levels and Opaque, `test_lock_mist_band_holds_the_floor`). NOT VERIFIED: the lock in a nested session and on
  hardware (L1 to L5 are unchanged by a display change but are re-run for the review), the grain's frame cost on the lock
  (P3), the measured contrast run (`tests/visual/contrast.sh --surfaces lock`, with the grain drawn).

## Known limitations
- A display that is on without a mode (Hyprland lists it at 0x0 and draws nothing on it, so it reports only `WORKSPACE`
  in `solitaryBlockedBy`) can delay the sleep-lock fallback's confirmation by about 12 s: the `omarchy-shell` stand-in's
  `lock status` stays fail-closed and wants `LOCK` on every monitor (integrator decision 2026-11-07), so Omarchy's script
  waits out its budget before the sleep, on the first sleep of a login while its unit still runs; the shell's own
  recovery (`shell/platform/Displays.qml` `checkModeless`) gives the display its mode back within seconds to a minute.
- Successful-unlock tests need the owner's password: the agent only verifies failure paths (L2 owner check).
- The security process follows Reduce Transparency, Increase Contrast, Text Size and Reduce Motion, but not the transparency
  slider, the Mist level (Settings has no control for it yet) or the density: `shell/security/host/SecurityHost.qml`, pinned by
  its hash (R12), binds none of `Appearance.transparency`, `mistLevel` or `density`, so the lock's Mist and the sheets stay at
  the Mist level and the default transparency (ADR-0068 lot 6). Binding them is a host change for the security review.
- L3 cannot be verified in nested.
- VERIFIED 2026-10-17 (nested): polkit agents register per logind session. The nested shell shares the owner's
  session, where omarchy-shell already owns the agent, so registration in nested fails with "An authentication
  agent already exists for the given subject" (confirmed). The module logs it once, shows no dialog and approves
  nothing. L5 functional checks move to L2 (owner); L1 covers the refusal path and unit tests of the dialog model.
- Nested runs must not take a real logind sleep inhibitor (it would delay the owner's real suspend): the
  inhibitor code path is disabled in a dev session (Dev gate) and verified in L2.
- Lock restore on Hyprland 0.56.2 (`misc.allow_session_lock_restore = true`, needed for crash recovery) does NOT wait
  for a live locker to exit: any client of the session can take a live lock over at once and, by releasing it, unlock
  the session (a Hyprland behavior no shell can prevent). Grassfield re-locks when the next ownership check sees the
  session unlocked: about 0.1 s later while a takeover is suspected (measured 9–101 ms from the release to the fresh
  lock request, `foreign-gap` and `foreign-restart`), up to ~1 s otherwise, during which the session is unlocked and
  `lock status` may still say `locked`. When Grassfield holds the lock, keyboard focus stays on its lock surface
  until something refocuses; when a foreign locker held it, Hyprland refocuses a window at once and keys typed within
  that ~0.1 s reach it (`foreign-gap`, keys forced with a 4 ms key delay: 3–18 bytes per run, previously 16–49 with the 1 s
  check; at human typing speed about one key). The fresh lock itself is not atomic when the stale lock object is the
  one Hyprland uses (release, then new request). Not done, on purpose: retaking the lock as soon as a foreign locker
  takes it over (it would fight the foreign locker, policy rule 5; its own release unlocks the session for an instant;
  the final relock still releases a lock Hyprland uses). Closing this window needs a compositor-side lock/unlock event
  (e.g. from `grassfield-compositor`) or `allow_session_lock_restore = false` (which breaks crash recovery):
  owner/compositor decision.
- Every lock check (the ownership timer, the keyboard-focus event, monitor answers) runs on the shell's event loop, so a
  foreign release is noticed only when that loop is free. A restarted shell's start-up holds it: in the integrator's run
  of 2026-11-04 every locked restart logged nothing for 1.2–2.1 s after its entrance, and a foreign locker that released
  ~1.5 s after the restarted shell took its lock over left the session unlocked until the fresh lock was requested
  1350 ms (1616 ms on main) after the release, with the 100 ms check in force throughout (not the 1 s one: the "every
  1000 ms" line logged at that relock came from `relock()` clearing the suspicion before the lock was lost, fixed).
  Needs a live foreign lock client at a shell restart and its release, normally the user authenticating to it, within
  those seconds. `foreign-restart` releases once the restarted shell's entrance is logged and its IPC, served on the same
  loop, answered within 500 ms five times in a row (≤ 150 ms still asserted); the slowest answer it saw (the hold's
  width) must stay ≤ 3 s (`HOLD_MAX_MS`; load-sensitive: SKIP above the core count), so the gap cannot widen unnoticed.
  Narrowing it needs a lighter start-up while locked (the entrance's first frames); Quickshell offers no check off the
  event loop.
- Keyboards that come and go (2026-10-24): when the session's only keyboard device goes away and another appears (a
  desktop's Bluetooth keyboard reconnecting at resume, on the lock screen), Quickshell ignores the keys of its re-created
  `wl_keyboard` until it gets a new `wl_keyboard.leave` and `enter`: the lock's password field (and the polkit dialog) is
  deaf, the session stays locked (fail closed, but a lock-out). grassfield-compositor announces the focus again once the
  client's new `wl_keyboard` exists, to the same session-lock surface only, also while locked (integrator decision
  2026-10-24; docs/specs/compositor.md "Keyboard focus before every key"); without the plugin the limit stays. NOT
  VERIFIED in a session without a keyboard of its own (no WAYLAND-1 output in nested: no backend input): the fix has run
  only in sessions with a keyboard. Its fallback announces before the first key of the new device, and that key can be
  lost (Qt 6.11 activates the window only after a `wl_display.sync` round trip): on the lock screen, a password without
  its first character, so one wrong password attempt. Owner check (L2, real session): with only an external keyboard,
  lock, unplug and replug the keyboard, then type the password; it must unlock at the first attempt.
  `tests/security/lock_keyboard_replaced.sh` (nested, bare) checks it in a session with no keyboard of its own and SKIPs
  otherwise: the condition depends on the parent seat at nested start and cannot be produced through scripts/nestctl. It
  SKIPs too when grassfield-compositor is not loaded (`nested-up: ... plugin none`): then the limit above applies, and
  the integrator's keyboard-less run of S2 (e1a3ff4c), without the plugin, showed exactly it (every Escape after the
  first burst lost, the field left filled; nothing reached another window, the session stayed locked), as main 8b04383c
  did. With the plugin: NOT VERIFIED.
- A foreign locker that takes over a live Grassfield lock and then dies (no release) leaves the session locked behind
  Hyprland's "lockscreen app died" screen (fail closed); Grassfield's own lock object is no longer used, so the session
  can only be unlocked after the security process restarts (its crash recovery takes the dead lock over).
- ADR-0041 S2: a Quickshell bug that takes the security process down in a loop ends at its start limit with the
  compositor's lock in place and no client: the lid or a sleep start it again, and unlocked any lock request does (the
  lock key, the lid, the Grassfield menu, Search, the lock corner, through the stand-in); a desktop without sleep needs a
  TTY once locked there. Meanwhile no idle lock runs. While it restarts the UI reads the session locked (refusals closed,
  previews hidden) for up to 5 s plus its start, and the paths that only lock stay open.
- ADR-0041 S2: a security process that hangs (alive, its event loop blocked) while the session is unlocked answers no lock
  request and systemd does not restart it: the lock key's fallback and the UI reach a stand-in that finds the unit active
  and waits, so nothing locks until it recovers (no watchdog of the security process yet; step 6a's covers the UI).
- ADR-0041 S2: an upgrade from a build before S2 runs the earlier and the new halves until both restart: a UI that finds no
  published state within 15 s restarts the security unit, and the stand-in (the lock key, the lid, a sleep) restarts a
  security process that answers `security state` with S1's `starting`; a UI still running earlier code keeps its own lock
  and idle until it restarts. `post_upgrade` asks for one log-out when the old version is 1.0.0rc7 or earlier.
- ADR-0041 S4: in safe mode Log Out cannot offer "Log Out Anyway" when an app keeps a window open (grassfield-session-end
  asks through the notification server, which is the UI's and is down): the logout stops after 15 s and the alert says to
  save and quit the apps, then log out. Same-user code can create or remove the safe-mode flag (it can call any IPC target
  too): a flag created while the UI is stopped by hand shows the alert, one removed hides it unless the unit is at its start
  limit. The alert sits at the output's exact centre. The security process follows the user's appearance (the host binds
  `Appearance.dark` to `Settings.dark`): the alert and the polkit and secret sheets draw light or dark; the lock screen stays
  dark in both (LockView's own dark palette).
- ADR-0041 S2, ADR-0040 step 4a (3): the lock's still is decoded by Qt from the path it checked (no per-process restriction
  to the JPEG plugin, no descriptor handed over); a race between the check and the decode needs code running as the user.

## The security process (ADR-0041 step 1; the owner's SQ-1 B, ADR-0010 "Separate security process")
macOS keeps loginwindow (the lock screen and authorization) apart from the Dock and the menu bar; Grassfield moves its
security modules into a second Quickshell process, `grassfield-security.service` (`qs -n -p
/usr/share/grassfield/shell/security.qml`, a root of its own next to the UI's `shell.qml`, so `qs.*` resolves from the
same directory and the modules move without moving a file), one step at a time under the opus review:
- **S1 (built):** the process and its unit run beside the UI and host nothing moved yet. `shell/security.qml` imports
  QtQuick, Quickshell and Quickshell.Io only, never reloads on a file change, and answers one IPC target, `security`
  (`state`: what it hosts, `starting` at S1; `heartbeat`: the state and a sequence number), which
  `packaging/bin/grassfield-security-status` reads. The unit clears the same environment as the UI's (GF-115),
  `Restart=always`, `RestartSec=1`, a start limit of 5 starts in 300 s, `PartOf=`/`Requisite=graphical-session.target`,
  session-only, no `NoNewPrivileges` (the helpers of S2 and S3), memory guards from the nested measurement (157 MB of
  RSS at idle, the integrator's pass of #72: `MemoryHigh=320M`, `MemoryMax=640M`; S2 measures again with the lock's
  surfaces) and `CPUQuota=150%` (the UI's unit has none since ADR-0006, amendment 2026-12-28; a quota below a whole core would throttle the lock's rendering); the
  start time to the "grassfield-security: ready" line against gate P5 is still to be measured. The status helper takes
  `--any-display` when `WAYLAND_DISPLAY` is not set, so it answers from a TTY too.
  `autostart.lua` starts it just before the shell without waiting for it. Every security module stays in the UI: nothing
  about the lock, the polkit agent, idle or sleep changes at S1. Tests: `tests/security/security_unit.sh` (static),
  `ipc_inventory.sh` (the target and its caller), `unit_restart_limits.sh`, `session_services.sh`.
- **S2 (built, ADR-0041 "S2 as built"):** the lock, idle and the sleep inhibitor run in the security process only
  (`shell/security/host/SecurityHost.qml`); the UI imports neither module and asks for every lock over IPC on the security
  instance (`shell/services/LockClient.qml`); `OnFailure=omarchy-sleep-lock.service`, the sleep-lock gate and the
  stand-in's `lock lock` key on `grassfield-security.service`; the UI reads the lock state fail closed ("Lock state across
  processes" below). The lock and idle use no UI module and only the read-only `qs.services` types `Settings`,
  `VisualFixtures`, `FixedTime` and `WallClock` (`tests/security/security_process_scan.py`); the sleep notice goes
  through the notification server's D-Bus interface (`busctl --user --auto-start=no`), the wallpaper through the lock's own
  bounded reader of `wallpaper.json`, the account picture through `services/image-copy.py file`. In the dev session
  `scripts/dev/shell-run.sh` starts it beside the UI (`.dev/security.pid`, `.dev/security.log`; `--security` restarts it
  alone).
- **S3 (built, ADR-0041 "S3 as built"):** the session's polkit agent (`AuthAgent`, its sheet `AuthDialog`), the secret
  sheets fed by `grassfield-prompter` (`SecretAgent`: gcr's prompts, NetworkManager's secrets, KIO's passwords, Bluetooth
  pairing; ADR-0035 decision 9-7: one queue with the polkit sheet, so in its process) and their one queue run in the security
  process (`shell/security/host/SheetHost.qml`, created at run time by `SecurityHost.qml` so that a sheet that cannot load
  never keeps the lock from loading: then no agent registers, polkitd answers every authorization "not authorized", and
  the bridge, with no client, releases its names so password prompts fall back to the stock prompters, SC6 of
  system-dialogs.md), drawn with `Grassfield.Ui` and `qs.security` only (no `qs.services`
  type). The sheets read the session in process: `shell/security/SheetSession.qml`, written only by the host's Bindings
  from `Lock.locked`, `Idle.displayOff` and `Idle.saverShown` (the saver's idle time counted here by the saver's rule).
  `grassfield-prompter.service` accepts a peer of `grassfield-security.service` only (`--peer-unit`; in a session only that
  unit's main process, rc7 R7-SEC-02), while the share picker's one-time socket takes the UI's `grassfield-shell.service`
  (the picker stayed in the UI; private sockets, above). The UI imports no
  security module and names none of their types (`security_process_scan.py`); what it knows of the sheets comes with the
  lock state (`authorizing`, `securityKeyboard`, below), and it closes its menus when a sheet is published open (the agent
  closed them in process before). One agent in the session: one `PolkitAgent` in the tree, in `AuthAgent.qml`, made once,
  in the security process; polkitd refuses a second registration for the session anyway. An authorization asked while the
  security process restarts finds no agent and is not authorized, and one open when it ends is ended by polkitd with the
  agent's bus name after a crash, or cancelled by Quickshell itself on a graceful stop (dismissed), never approved (as
  while the UI restarted before S3; `authagent_flows.d` test_35 for the QML side, L5 step 6). A refused registration (the
  UI's earlier agent still held the session) is asked again with a backoff (3, 6, 12 and 24 s), never in a dev session:
  Quickshell's `PolkitAgent` asks once, when it is made, and sets its path once, so `AuthAgent` holds it in a Loader and,
  while it is not registered and has no request, lets it go and makes the next one an event-loop turn later (one made in
  the same turn would find the old one still alive and stay inert); a registered agent is never let go (the opus review of
  S3, MINOR-3, and its delta review, MAJOR-1). Quickshell's registration is a synchronous D-Bus call on the security
  process's main thread (a hung polkitd stops the lock for up to 25 s), so the tries are bounded (round 2, MINOR-A): none
  while the session is locked, the displays are off or a sleep is under way (`SheetSession.sleeping`), at most four per
  unlock period, and none for the rest of the period once an attempt coincided with a stall of the event loop longer than
  1 s (a 200 ms beat on a monotonic clock); a real unlock (the session locked while the agent ran, not the end of the
  start-up probe of a stranded lock: round 3, MINOR-1) starts a new period. The one attempt at each start of the security
  process stays, whatever the session's state (an accepted residual). `authagent_flows.d` test_36 to test_46,
  `authagent_registration.sh` on the real Quickshell. The sheets also count the start-up probe of a stranded or foreign
  lock as locked (LOW-4). The
  `polkit` and `secrets` dev hooks answer on the security instance.
- **S4 (built, ADR-0041 "S4 as built"):** safe mode (`shell/security/safemode/`, made once by the host). The security process
  looks at the UI's unit every 5 s (2 s while a stop is seen or the notice is up) with one short, bounded process of fixed
  text: whether the loop detector's flag `$XDG_RUNTIME_DIR/grassfield/shell-safe-mode` exists as a plain file (never read)
  and `systemctl --user show -p ActiveState,SubState,Result grassfield-shell.service`. Safe mode is the flag with the unit
  down for good (`inactive` or `failed`), or the unit failed at its start limit (ADR-0056 D-10), two looks in a row. It
  then shows one small alert (a layer surface the compositor centres, on the overlay layer, the keyboard on demand; the
  caution symbol, fixed plain text; Try Again the default, Log Out; Return is Try Again, Esc does nothing), made by a
  LazyLoader only while the session is unlocked, no polkit or secret sheet of this process is up and the displays are on,
  and destroyed the moment a lock is asked for (`locking` counts), a sheet opens or idle turns the displays off: it is never
  drawn under or over the lock, never takes a key meant for a sheet, and the wake key finds no alert. The host binds the
  three inputs from this process's lock, sheets and idle; they read true until bound. Try Again and Log Out refuse first
  unless the alert is on screen, has been for 500 ms (the sheets' held guard: a repeated Return of the password or the wake
  key never presses a button) and nothing runs. Try Again runs `grassfield-shell-failed --try-again` as the user: the flag
  kept until the shell is confirmed active (written when missing, removed only if it is still the one noted), the ledger
  cleared, the start limit reset, the unit started and asked whether it is active with `systemctl --user`, each step
  bounded inside the caller's 40 s, so a run killed or failed at any point leaves the flag and the notice; Log Out runs
  `grassfield-session-end logout`, the menu's path. Nothing restarts the UI on its own, so nothing loops: a second loop is
  the counter's to stop and the notice comes back. **When the cause stays** (stability audit of 2026-12-30, ST-L05: both
  buttons led back to the same alert): Try Again leaves `shell-safe-mode-again` beside the flag, for the session (the
  session's start removes both), and the look tests it as it tests the flag (a plain file in a directory that is not a
  link, never read: a line `again=0|1` beside `marker=`). An alert that shows with that file there adds one sentence (the
  desktop stopped again; Omarchy can open at the next login; a report is written with `grassfield-report` from the
  Terminal, whose key the compositor binds) and a third button, Switch to Omarchy, which runs
  `/usr/lib/grassfield/grassfield-login set omarchy` as the user (bounded at 20 s; the account's own choice of session, the
  one Help and Settings make; nothing privileged, nothing ended) through the same refusals as the two others, and only
  while the look says the file is there. Once chosen the button leaves and a line says "Omarchy opens at the next login.
  Log out when you are ready."; the person then presses Log Out. Return stays Try Again; Tab reaches the three buttons. A
  session's first safe mode never offers it. A dev session never asks systemd and runs none of the actions (the dev hooks
  `safemode devSet`, `devPress`, `status` fake the looks and press the buttons). Tests: `tst_safemode.qml`,
  `safe_mode.sh` (the real controller offscreen, six mutants), `security_process_scan.py` (rule 6), `security_unit.sh`,
  `lock_surfaces.sh`, `tests/shell/shell_failures.sh` (`--try-again`), nested `safe_mode_nested.sh`. The invariant of each
  state (who locks, either process down, sleep) is the table at the end of ADR-0041 step 1.

### Lock state across processes (ADR-0041 S2; ADR-0010 risk 2)
- The security process publishes one file, `$XDG_RUNTIME_DIR/grassfield-lock-state-<compositor instance>` (the marker's
  instance id; `shell/lib/LockState.js` is the one definition): one line of JSON, `{v, state, seq, writer, displaysOff,
  motion, authorizing, securityKeyboard, refused, changeUser}`, `state` one of `unlocked`, `locking` (requested, not confirmed by the compositor)
  and `locked` (confirmed; also while a password is checked and during the release fade); since S3 `authorizing` (the polkit
  sheet or a secret sheet is open, shown or held) and `securityKeyboard` (one of them or its key sink may hold the
  keyboard), booleans, absent in a file of a security process from before S3 (read false: it hosts no sheet), any other
  type no state. `refused` counts the lock requests nobody could serve; `changeUser` says that the lock offers "Change User" (ADR-0096),
  no name and no number of accounts. Written atomically on every change (before the compositor is asked for the lock) and every 2 s with a new
  sequence number (`shell/security/lock/LockPublisher.qml`). Never private state: no name, message, attempt count, typed
  text, requester or anything a sheet shows.
- The UI (`shell/services/LockClient.qml`) watches the file and reads it every 2 s whatever the watch says; it never writes
  it, and the security process reads nothing from the UI through it (no socket, no process per beat). `SessionState.locked`,
  which every refusal reads (GF-116, "Show previews: When Unlocked", Overview, Switcher, the capture toolbar, the Dock's
  reopen), is locked unless a state is known, fresh (a new beat, by sequence or by a new writer, within 5 s of real time,
  and a synchronous read before deciding), says `unlocked`, and the compositor reports no lock (hyprland-lock-notify-v1 as the
  clipboard helper reads it, `Clipboard.helperLocked`). A security process that is stopped, restarting, failed at its start
  limit or hung writes no beat, so the UI reads locked within 5 s. The first read is no beat: a file may be the last line
  of a dead writer, so only a second, different write proves a live one (a UI started next to a dead writer's `unlocked`
  reads locked). `LockClient.displaysOff` (the screen saver's slideshow) is true without a fresh state. Since S3
  `SessionState.authorizing` (the clipboard history records nothing, the tiling popover waits) and
  `SessionState.securityKeyboard` (the capture toolbar maps nothing as Exclusive) follow `LockClient.authorizing` and
  `securityKeyboard` (`LockState.uiSheet`): the published value of a known, fresh state, true otherwise; the menus close
  when a sheet is published open in a fresh state (`LockState.sheetPublished`), never on a missing or stale one.
- Real time, not the animation clock (owner's report of 2026-11-21: "no beat from the security process for 5 s" 30 to 40 s
  after each restart of the UI and while the idle dim faded in, the security process healthy; "lock in 10 s" locked after
  17 s). A QML `Timer` follows the scene graph's animation clock, which with the threaded render loop advances one vsync per
  frame and never catches up a late frame: in a process that draws late frames a 2 s Timer fired every 8.9 s (measured
  offscreen, `tests/security/lock_beat_realtime.sh`). So the beat (`LockPublisher`), the UI's stale check and its backstop
  read (`LockClient`: a monotonic `ElapsedTimer` since the last new beat and since the last read, looked at every second on
  Quickshell's `SystemClock`, a QTimer) and the idle lock's two deadlines (`Idle.qml` `lockTimer`, `displayOffLockTimer`) run
  on `shell/security/lock/RealTimer.qml` (monotonic time, woken every second, ±0.5 s). A hung event loop still beats nothing: the UI reads
  locked within 5 to 6 s of real time, whatever either process draws.
- While the state is missing, unreadable or stale (`LockClient.down`) the UI says so and tries the unit again (stability
  audit of 2026-12-30, ST-L07 and ST-C05; the reading itself is unchanged: locked). After 8 s of it
  (`LockClient.js` `NOTICE_AFTER_MS`) the menu bar shows one status item, "Security is restarting…" (`menubar-security`,
  never hidden by crowding), with Try Now in a real session. In a real session the UI asks systemd for
  `grassfield-security.service` 15 s after the state went missing, then after twice as long each time up to 10 minutes
  (`nextRestartWait`). Only the first of these tries may be a `restart`, once per start of the UI and only while no state
  was ever read (a process hung before its first state, or one of an older build: what the UI did before); every other
  try, and every try after a Try Now, is a `start` (`restartCommand`): a stopped unit comes back, and one that still
  runs, slow or hung, is left to the probe and its longer patience, so a process that is only slow to publish is never
  killed by the UI twice. Neither resets the unit's start limit.
  Try Now (`LockClient.tryNow`, a press on the item) runs `systemctl --user reset-failed` and `restart` on the unit at
  once, what the probe's recovery does after its delay, and is away for 10 s after a press. Nothing of this writes or
  reads the lock state, and a dev session asks systemd for nothing. Tests: `tests/unit/tst_lockclientdown.qml`,
  `tests/shell/lock_client_down/`.
- `SessionState.lockConfirmed` (`LockState.uiLockConfirmed`) is true when the compositor reports a lock or the last state
  published, fresh or stale, is `locking` or `locked`; false while the UI reads locked only because the state is missing,
  unreadable or stale after an `unlocked` (the security process stopped while the session was unlocked). The paths that
  only lock or end the session ask `SessionState.refusesConfirmed` instead of `refuses`: the Grassfield menu
  (`Popups.open("system")`), a confirmation of Log Out, Restart or Shut Down (`PopupKinds.endsOrLocks`), `Search.show`
  (its Lock Screen command; the clipboard view keeps `refuses`) and the lock corner (`HotCornerActions.isBlocked`). They
  open while the lock is not confirmed, so that a lock request reaches the stand-in, and close once it is; every other
  surface keeps refusing. Refusing is right for anything that is not a lock request; never for a lock request.
- A push the UI missed is corrected by the next beat or the UI's own read (2 s); until then the compositor's signal reads
  locked once the lock is drawn, and the lock surface covers every output and holds the keyboard whatever the UI reads.
  That signal is there with the clipboard history off too (the helper always runs, ADR-0101); it is absent only while the helper is
  not running: the push and the beat alone.
- A same-user process can write the file, as it can call any IPC target: a forged `unlocked` can make the UI's own
  refusals open while the session is locked, never the session (the compositor keeps input and rendering on the lock
  surfaces). Before S3 it also reached the two security modules that stayed in the UI: the polkit agent's device rule
  (`answerable` read `SessionState.locked` and `displaysOff`) and the secret sheets' hold (the opus review of 77a0ceb3,
  MINOR-4). Closed by S3 for the lock and the displays: both run in the security process and read the lock and idle of
  that process (`SheetSession`, bound by the host from `Lock.locked` and the start-up stranded-lock probe,
  `Idle.displayOff` and `Idle.saverShown`); the file is never read there. The screen saver is the UI's: idle counts its
  idle time early and never late (above, "Nothing opens over the lock"), so neither a restart during idle nor the lease
  can open a hold; and `security_process_scan.py` holds it (no security module names `SessionState` or `LockClient`; `SheetSession`
  has no other writer). A forged `authorizing: false` can make the UI's clipboard history record or its capture toolbar
  take the keyboard while a sheet is open: same-user code, out of scope as above, and the sheet itself is unaffected.
- The UI asks for a lock with `lock lock` on the security instance (`qs ipc -p <shell dir>/security.qml`), each try
  bounded at 5 s, retried every 250 ms for 10 s while it does not answer, and in a real session hands the request once to
  the stand-in, which starts a stopped security unit. A UI that finds no published state 15 s after its start restarts the security unit (an
  upgrade from a build before S2 leaves the earlier, empty process running; or it is hung), and tries again with a wait that
  doubles ("Lock state across processes"): never in a dev session, never
  past its start limit; the restarted process takes any lock back from the marker.
- The applications' org.freedesktop.ScreenSaver inhibitors, which the menu bridge serves to the UI, reach idle as a lease:
  `idle inhibit 150`, renewed every 60 s while one is held, `0` when none (since 2026-12-25 `idle playing` the same way while a player
  plays: the automatic sleep alone); the security side bounds it at 150 s
  (`IdleModel.inhibitLeaseMs`), so a UI that crashed during a video keeps the idle lock off for one lease at most. Stay Awake
  (lot 9, ADR-0079 section 3.4) uses the same lease and nothing else; this process does not know it. What it can and cannot do to
  the lock: docs/specs/controlcenter.md, "Stay Awake", "For the R12 review".

- Tests: `tests/security/tst_lockstate.qml` with `lockstate_mutants.sh` (29 mutants since S3), `lock_client.sh` (the real
  `LockClient` offscreen, two starts next to an existing file, the sheets' fields fresh, missing and stale, 9 mutants),
  `security_process_scan.py` (through `security_unit.sh`, 53 mutants since S3), `lock_surfaces.sh` (the unconfirmed lock paths), `lock_request_env.sh` (the lock key's
  fallback), `dev_gate.sh` (the first publication); nested: `reload_locked.sh ui-crash`, `ui-down-sleep`, `ui-down-idle`.

## Implementation (M2)
| Path | Role |
|---|---|
| `shell/security/LockMachine.js` | Pure state machine `next(state, event)` and helpers (marker, holding, lid decision, initials, Caps Lock inference, clock pattern) |
| `shell/lib/RunMode.js` | The one dev rule (`dev(GRASSFIELD_DEV, GRASSFIELD_SESSION)`, `REFUSED`), imported by the security modules through a relative path, see "Dev gate" |
| `shell/security/LockController.qml` | Auth controller over an injected PAM backend: one prompt answered, 30 s timeout, secret dropped on every outcome |
| `ui/Grassfield/Ui/PasswordField.qml` | Shared password entry (Password echo, sensitive-data hints, plain-text placeholder, return arrow); moved from `shell/security/` unchanged to Grassfield.Ui (ADR-0071 amendment, R12) so the lock, the polkit and secret sheets and the greetd login screen use one field |
| `shell/security/lock/Lock.qml` | Singleton: `WlSessionLock`, `PamContext` (password; fingerprint only if its PAM file exists, paced: "Fingerprint pacing"), crash marker, IPC `lock` |
| `shell/security/lock/LockView.qml` | Lock surface (display only): the output's wallpaper, sharp (the still LockStill decoded, else its colour or `GrassfieldArtwork`), Highland Mist of the lock class in two reliefs with its grain (ADR-0068 lot 6), date, the clock (`ClockText`), avatar/initials, name, dark field, one hint line (gate A2, see Decisions; "The lock screen's look"); backdrop, name and picture taken once (ADR-0040 step 4a). Its presentation comes from Grassfield.Ui (ADR-0071 amendment): `LockMist`, `LockClock`, `AccountPicture`, `PasswordField`, `LockMessage` (`lock.messageSize`), `ShakeCue` (the wrong-password shake; under Reduce Motion a dim of the field within `motion.reducedMax`, since 2026-12-09) |
| `shell/security.qml`, `shell/security/host/SecurityHost.qml` | The security process's root (ShellRoot, one SecurityHost, the `security` target) and what it hosts: the Translator and the appearance settings the lock follows, Idle (with SleepInhibitor) and the Lock singleton (ADR-0041 S2), the sheets' session (SheetSession's Bindings) and, made at run time, SheetHost (S3) |
| `shell/security/host/SheetHost.qml`, `shell/security/SheetSession.qml` | The polkit agent, the secret agent and their one queue in the security process (ADR-0041 S3), their icon lookup (the system theme only) and what the UI may know of them (`authorizing`, `securityKeyboard`); what the sheets read of the session (locked, displays off, the saver), written only by the host from the process's own lock and idle |
| `shell/security/lock/LockPublisher.qml`, `shell/lib/LockState.js` | The lock state the UI reads: one file pushed on every change and with a heartbeat every 2 s; the format, the reader and the UI's fail-closed reading (pure, shared) |
| `shell/security/lock/LockWallpaper.qml`, `LockAvatar.qml` | The lock's own reader of `wallpaper.json` (bounded, watched) and its account picture made by `services/image-copy.py file` (display only) |
| `shell/services/LockClient.qml`, `LockClient.js` | The UI's side: reads the published state (SessionState.locked follows it), asks the security process to lock (`lock lock`), leases the screen saver inhibitors (`idle inhibit`) and says while a player plays (`idle playing`) |
| `shell/security/lock/LockStill.qml` | Per output (display only): the lock's backdrop decided while unlocked from `LockWallpaper.lockBackdrop`; a picture checked (`/usr/bin/realpath -m`: a plain cache name in the real prepared or video folder; `/usr/bin/stat %f`: a regular file of at most `wallpaper.lockStillMaxBytes`) and decoded into Qt's pixmap cache before any lock (ADR-0040 ID-7, ADR-0016 W8) |
| `shell/security/lock/LockStills.qml` | The display data the lock surfaces take (one LockStill per output, the account picture decoded ahead), created by `Lock.qml` at run time so that it can never keep the lock from loading; a `Scope`, since it draws nothing (GF-RQ-404); `tests/security/lock_stills.sh` |
| `shell/security/polkit/` | `AuthAgent` (PolkitAgent + overlay window, IPC `polkit status` on the security instance since ADR-0041 S3), `AuthDialog`, `AuthDialogModel` |
| `shell/security/lock/LockLayout.qml`, `LockSwitchUser.qml` | The keyboard layout in the field; "Change User" (ADR-0096): fixed commands, no part in locking or unlocking |
| `shell/security/Faillock.qml` | pam_faillock's count of the account, read after a refusal to choose the sentence (the lock and the authorization sheet) |
| `shell/security/idle/` | `Idle` (IdleMonitor, dim layer, idle lock, display power-off on the lock screen, IPC `idle`), `SleepInhibitor` (delay inhibitor, PrepareForSleep watcher, retry and notice, logind budget), `IdleModel.js` |
| `config/hypr/grassfield/privacy.lua` | Omarchy's `no_screen_share` rules read from Omarchy's own files (SEC-01) |
| `packaging/systemd/sleep-lock-gate` | `ExecCondition` of Omarchy's sleep-lock unit (D-12), installed to `/usr/lib/grassfield/` |
| `tests/security/tst_devgate.qml`, `dev_gate.sh` | Dev gate: predicate; real Lock singleton offscreen in five environments |
| `tests/security/ipc_inventory.sh` | IPC surface = the table above; every action has a real-session caller, every hook its gate |
| `tests/security/screenshare_rules.sh` | SEC-01 rule set against Omarchy's, fixture tree, built-in matches always applied, wiring |
| `tests/security/sleep_lock_units.sh` | GF-030/D-12: gate script per state, unit and drop-in lines, package path |
| `tests/security/lock_privacy.sh` | Nested L4 (no notification or window content on the lock), DT-05 screen share, D-4 lid lock and display off; reads GF-REF, so it restarts a shell that lacks `GRASSFIELD_DESKTOP_SCREEN=GF-REF` before its setup (the banners follow the main display, ADR-0044) |
| `tests/security/l2_wrong_password.sh` | Nested L2 with real PAM (opt-in), 3 random wrong passwords, Return ≤ 3, one run per 15 min |
| `tests/security/reload_order/` | Offscreen `qs` test of the Quickshell reload contract the lock relies on (run by `scripts/dev/test.sh`) |
| `tests/security/marker_read/` | Offscreen `qs` test: marker reads through the real FileView (missing, `unlocked`, empty, mode 000, directory) |
| `tests/security/foreign_locker/` | Nested fixture: a foreign ext-session-lock client (Quickshell), released over IPC `foreign unlock`; refuses to lock without `GRASSFIELD_FOREIGN_LOCKER=1` or on the owner's instance (`.dev/main.instance`) |
| `tests/security/reload_locked.sh` | Nested scenario: reload with marker missing/forged, `kill -9` (L1), forged marker + crash, graceful exit (SIGTERM, `qs kill`: DT-21), file watcher off, foreign locker takeover/restart (release → fresh lock ≤ 150 ms), `lock lock` and before-sleep during a desync, forced races `relock-confirm` and `foreign-gap`, `probe-cost`, `pam-audit`; `probe-memory` (10 min, explicit) |
| `tests/security/pam_audit.sh` | Read-only PAM attempt audit over every Quickshell instance log of this tree (sourced by `reload_locked.sh`) |
| `tests/security/nested_ready.sh`, `nested_ready_unit.sh` | Readiness wait of `reload_locked.sh` and `lock_privacy.sh` (bounded, `READY_SECONDS`, default 60): GF-REF listed and a lock state from the shell, before any step and after each shell restart; an empty answer is never a state, a timeout FAILs. Offline test with stub `hyprctl` and `qs` |

IPC (the `lock` and `idle` targets on the security instance since ADR-0041 S2, `qs ipc -p
/usr/share/grassfield/shell/security.qml`; `polkit` and `secrets` there too since S3; classes in "IPC surface"): `lock lock` → `ok` / `already-locked` / `refused: missing-pam`
(when already locked, the session lock is re-verified, see "Lock ownership"); `lock lid` → the same or `docked`. Dev
hooks, only in a dev session (else `refused`): `lock status` → `unlocked|locking|locked|authenticating|releasing`;
`lock devReload` → `reloading` (soft reload), `lock devPauseOwnershipCheck` → `paused` (periodic ownership check off
for 10 s), `lock devForgeUnlockedAnswer` → `forged` | `not-holding` (counts one "unlocked" answer Hyprland never gave,
as a stale answer would; only a confirmed relock can follow), `lock devLockView` → JSON {state, field: empty|filled,
message, failedAttempts, pamSuppressed} (never the text or its length), `idle devSleep before|after` → `ok`
(before-sleep / after-resume path without logind; no inhibitor in dev), `idle devDisplayOff <0..600>` → `ok`, `idle devAutoSleep <1..600>` → `ok`,
`idle status` → JSON, `polkit status` → `registered|unregistered`.

States: `unlocked -request-> locking -acquired(secure)-> locked -submit-> authenticating -success-> releasing
-released-> unlocked`; `failure|error|timeout|abort` → `locked`; a lock dropped by the compositor, or a session found
unlocked under a lock still reported secure (foreign takeover + release) → `locking` (fresh lock, re-requested every
500 ms); fingerprint success enters `releasing` from `locked`. `releasing` (ADR-0040 step 4b, IQ-T2 A): the lock's scrim
and text fade out over `lock.fadeOutMs` while the session is still locked (it counts as holding: the ownership check,
`secure` and the sleep delay work as in `locked`); `released`, sent only by the controller's own Timer armed by the PAM
success (never by the view's animation), unlocks; a lock request (any reason, `Lock.lock` → `interruptRelease`), an abort
or an error during it → `locked`, a lost lock → `locking`, and the PAM success is spent: unlocking needs a new one. No
input during `releasing` (the field is disabled, `canSubmit` false). The content fades in over `lock.fadeInMs` once a
surface shows, on the standard curve (`motion.curveStandard`; UI audit of 2026-12-12, M11: it was linear); both fades refer
to `motion.normal`, 220 ms (M11, settled by the R12 review: the 200 of ADR-0040 was off the scale; ADR-0040 amendment
2026-12-12), so the release holds the session locked 220 ms after the PAM success; the field takes input from the first frame (opacity stops no input). Reduce Motion caps both
(`Appearance.duration`). Unknown states/events never unlock (exhaustive test, and every two-event path from `locking`
or `locked`).

Decisions:
- Crash recovery marker: `$XDG_RUNTIME_DIR/grassfield-lock-<HYPRLAND_INSTANCE_SIGNATURE>` holds `locked`/`unlocked`,
  followed by ` sleeps=<n>` (the kernel's count of completed suspends) when it is readable
  (atomic, blocking write before the lock is requested, after unlock; re-read before and after each write, so a
  stale cache or a failed write is detected). See "Lock survival" for how a starting shell uses it.
- `PamContext.user` is left unset: PAM authenticates the uid running the shell, not `$USER`.
- Prompts are counted per `pamMessage` (one answer, a second prompt aborts): `responseRequired` stays true after
  `respond()` until PAM's next message (found in nested L2).
- Missing (or empty) `/etc/pam.d/omarchy-lock-password`: new locks are refused (`refused: missing-pam`, logged; any other failure to
  read it locks, `LockMachine.passwordFileThere`, and PAM reads the file itself); a lock being
  restored proceeds with a persistent "Authentication service unavailable" message (never fail open). A refusal is said on screen
  (audit of 2026-12-24, T6: Super+Ctrl+Q did nothing and said nothing): the security process counts its refusals in the lock state
  file (`refused`, a count that never changes what reads locked, `LockState.format`), and the UI, seeing the same writer's count go
  up (`LockState.newlyRefused`), posts one urgent notice, "The screen is not locked", which shows through Calm and stays; a click
  runs Omarchy's own repair, `omarchy-apply-lock`, in its terminal, where the person gives the password. The request may come from the
  key, the menu, the idle timer or a sleep: each refusal is said.
- Dev PAM suppression (defence in depth, R12 review #3 MAJOR): in a dev session (Dev gate) the lock never
  hands a password to PAM unless `GRASSFIELD_DEV_ALLOW_PAM=1` is also set (the opt-in for the L2 failure-path test).
  `Lock.qml` sets `LockController.pamSuppressed` from these at start; a suppressed `submit()` logs
  `grassfield-lock: dev: PAM submit suppressed`, clears the field and stays LOCKED (fail closed, never unlocks); the
  lock's notice line shows "dev: password checks disabled" so a dev value leaking into a real session is obvious. This
  stops a stray key that reaches the lock field in a nested test from counting a `faillock` failure against the
  owner's real account (faillock is shared with sudo). Real sessions (`GRASSFIELD_SESSION=1`, whatever
  `GRASSFIELD_DEV` says) are unchanged: `pamSuppressed` is false and authentication is normal. Unit-tested both ways (`tst_lockcontroller.qml`), structure
  checked by `tests/security/reload_order`.
- Lock before sleep: Quickshell 0.3.1 has no D-Bus/logind API, so `systemd-inhibit --what=sleep --mode=delay … sh -c
  'echo held; exec cat'`
  (stdin pipe: the inhibitor dies with the shell) plus `gdbus monitor` on `/org/freedesktop/login1` for
  `PrepareForSleep`. Both run under `setpriv --pdeathsig TERM --` (util-linux), so a shell crash (even SIGKILL) leaves
  no orphan (verified in nested: `kill -9` of the shell → its `gdbus monitor` child is gone). Released once
  `Lock.currentlySecure()` holds (a confirmed lock, re-verified with Hyprland when it was already held; see "Lock
  ownership"; read afresh, Omarchy 4.0.6 fix), or when logind's budget runs out (see "Lock coverage"); re-taken on
  resume. Skipped in a dev session (log `grassfield-idle: inhibitor skipped (dev)`). Lid close also locks by itself
  (`lock lid`, see D-4 above), before logind's `PrepareForSleep`.
- Idle: `IdleMonitor { respectInhibitors: true }`, dim at T−10 s, lock at T; Quickshell 0.3.1 keeps the timeout an
  `IdleMonitor` was enabled with, so the monitor is re-enabled on every timeout change (verified in nested).
- Lock screen contrast (gate A2, both appearances, every Mist level, any wallpaper; ADR-0068 lot 6, "The lock screen's look"):
  white text (dark palette, both appearances) with a soft shadow on the near plane of the lock's Highland Mist (the dark Mist
  tint at `lock.mistBandAlpha` 0.68 over the sharp wallpaper, under the date and clock band and under the account column; the
  far plane between them, the lock class's density `mist.classLockDark` 0.42, where no text lies; eased ramps
  over the whole clear part on the far side of each band edge, the edges bound to the two columns' geometry, so every text line lies on the near
  plane at every text scale; the whole surface on the near plane when there is no room; both Opaque, `mist.levelOpaque` 1,
  under Reduce Transparency, and raised by `mist.contrastBoost` with Increase Contrast), and a dark password field (shadow
  colour at `lock.fieldFillOpacity` 0.45, `textSecondary` placeholder centred in the field; no focus ring: the field always
  holds the keyboard on the lock and its blinking caret is the cue (UI audit 2026-11-05 U23)). The Mist alone carries the
  contrast (the shadow and the grain are decoration). Minimum over 9 worst-case wallpaper colours, at the Mist and Light Mist
  levels (`tests/visual/test_contrast_tokens.py`, "lock ..." roles): text 5.21, initials 3.38 (large), placeholder 8.56, dots
  and caret 10.69, return arrow 3.11 hovered (its disc `lock.submitFillOpacity` 0.22, twice when hovered), selected dots 6.04
  on the selection band, which is 4.23 against the field; Opaque: text 13.88; text where the grain is brightest 4.87
  (`test_lock_text_holds_under_the_grain`). `lock.mistBandAlpha` is at least the legibility floor of the lock's text over
  any wallpaper (0.64 on the dark Mist, black to white: `test_lock_mist_band_holds_the_floor`, `tst_lockmist.qml` through
  `GlassTint.legibleFloor`), with the margin the grain and the other roles need. (The SDDM greeter that kept
  the former shadow-colour scrim and its "login" roles on the "scrim" backdrop was dropped: owner decision Q-30.) Rendered at rest by
  `tests/visual/contrast.sh` (surface `lock`; not re-run since lot 6). Display only: no binding of the field's geometry, focus
  or input depends on these tokens or on an effect (the field has no layer); a missing colour, Mist or shadow token only loses
  that colour, the grain or the shadow. Checked in nested before lot 6 (2026-10-18), with the seven lock display tokens of the
  scrim then deleted from `Tokens.qml` in a throwaway copy of the tree (in `$TMPDIR`: a copy under the worktree's `.dev/`
  exceeds the 108-byte Unix socket path limit of `shell-run.sh`): the lock was acquired (`locking -> locked`), the scrim fell
  back to opaque black (opacity binding failed, default 1), the field fill, focus ring and avatar disc became transparent, the
  shadow used MultiEffect defaults, and the field showed its placeholder and blinking caret (focused); the same check of the
  Mist's tokens is NOT VERIFIED (no nested session for lot 6). The palette is read through `Appearance.darkColors`
  (= `Tokens.colorDark` outside dev) so that the dev-only glyph mask of the contrast run recolours it, and in dev the backdrop
  draws the contrast run's wallpaper override (`VisualFixtures.wallpaperFile`, always empty outside dev).
- Password selection (R12 review #3, A2 residual): macOS shows a selection in a password field (the secure field allows
  selecting the bullets; only copy and cut are disabled), drawn in the accent/highlight colour like any text selection, so
  the selection stays visible. `PasswordField` draws it as every other field of the shell does: the accent behind
  `accentText` dots (the lock passes its dark palette's `accent`/`accentText`; the polkit field uses the same defaults).
  Before: white dots on the white focus-ring band, 1.7–2.1:1. Seen in nested (`.dev/shots/lock-selection.png`, letters typed
  and Ctrl+A, never submitted).
- Password fields (GF-118). Omarchy starts an input method (fcitx5) for everybody, and Qt tells it the text of the field that has the
  focus and where the caret is, at each key: through Wayland's text input (`QT_IM_MODULES=wayland;fcitx`, `packaging/uwsm/env-grassfield`,
  which is what keeps the accents of every Qt field, usage audit A12-12) or fcitx5's own Qt plugin. **No text, no position and no
  selection of a field that holds a secret leaves its process**, whatever the module: `ui/i18n/inputsecrets.h`, one event filter on
  `QEvent::InputMethodQuery` that every program of Grassfield with a window installs before its first field (each `main()`, and the
  native part of `Grassfield.I18n` for the shell, the security process and the login screen). It answers in the field's place when the
  field's own hints say hidden or sensitive, which Qt says of every field that does not show what is typed (Qt Quick's `echoMode`,
  `QLineEdit`): an empty text, position 0, a caret rectangle that does not move (its place would tell the length), and the hints hidden, sensitive,
  no prediction, no capitals. "Hidden" is what makes fcitx5 use the layout of the keyboard alone, whatever engine is on (Japanese,
  Chinese); Qt Quick leaves it out for a field with dots, so a hint in QML does not reach it. The field stays open to the input method on
  purpose: in this session dead keys and Compose are its work, so "é" and "ê" are typed in a password as everywhere, and a field that
  refused it would lose them while Hyprland 0.57 keeps the input method of a program that is gone (A12-12).
  The filter keeps two more promises that Qt 6.12 leaves open. A field that opens again (the focus came from another control, or the
  password was being checked) says once more that it is a password, and commits it: text-input-v3 forgets it when a field closes, and
  Qt repeats a hint only when it changed, so the hints change each time (prefer Latin letters, which means nothing here). Without that,
  the lock left fcitx5 with the keyboard and its engine on after an unlock. And the letters keep their order: the keys Qt holds in its
  queue are delivered before a text the input method gives, or "mê" became "êm" behind the dots on a busy computer.
  **The security process keeps the session's input method module**, for that reason. Without it (`QT_IM_MODULES=compose`, tried on Omarchy
  4.6.3) Qt composes the accents itself, but only from the keys it gets: once a program with a text field open was gone, fcitx5 kept "^"
  and the letter after it for itself, and "mêté4ï" arrived as "mté4" six times out of six, against none of six with the module. A lock
  that loses a letter of the password keeps its person out. The login screen has no input method running beside it.
  What remains, as for every key of the session: the input method sees the keys as they are typed (it holds the keyboard and gives the
  letters back), one at a time; and through fcitx5's own Qt plugin alone (a module a person chose, a window under XWayland) the place of
  the caret still goes, asked of the field without an event.
  Assistive technologies get the field (its name, "password text", whether it has the keyboard), never its text input: Qt would send
  them what it holds when the text is set. Qt says nothing of the focus of an item they do not see, so the field says it itself
  (`Accessible.focused`, VQ-057): until then a screen reader stayed on the field before and said each letter of the password aloud.
  A secret is typed in `PasswordField.qml` (the lock, the authorization, secret, Vault and server sheets, the Wi-Fi list, the login screen),
  in the shared `Sheet.qml` and in the fields of Settings' sheets (accounts, disks, networks, VPN); each sets `ImhSensitiveData |
  ImhNoPredictiveText`, also while the text is shown (Show Password), which is how the filter knows it then.
  `tests/security/password_hints.sh` finds every QML field whose `echoMode` can be `TextInput.Password` and fails when its own block lacks
  the first two hints; `tests/security/password_input.sh` types in these fields under a compositor with text-input-v3 and reads the
  protocol (each opening too), and fails for a `main()` that makes a QML engine without the filter; `tst_kiodialogs.cpp` asks a `QLineEdit`,
  and `tst_keywindow.cpp` types keys and texts in turn.
- Untrusted strings (PAM messages, polkit message/action ID/prompt/identities, user name) use `Text.PlainText`.
  Polkit strings are also flattened to one line by `AuthDialogModel.plainLine`, the secret sheets' rule (`shell/lib/PlainLine.js`, ADR-0035 9-13:
  controls, line separators and characters drawn as an empty place → space, every invisible or reordering character removed but a joiner or a selector beside what it changes, private use → U+FFFD; the program of pkexec keeps a U+FFFD where a sign is left out, `pathLine`; length capped:
  message 400, others 200) and capped in rendered lines
  by `AuthDialog` (message 4, past which it scrolls so that none of it is cut; action ID and feedback 2, elided; at most 4 identity
  rows, more scroll), so the sheet has
  a bounded height and the real action line and Cancel/Allow always stay visible (unit test: 5000-character
  multi-line message).

`grassfield.json`: `lock.idleMinutes` (integer 0–240, default 5, 0 = never) is read through `Settings.lockIdleMinutes`
(the settings contract, `SettingsContract.normalize`). Fail closed: only an exact 0 means never. A value above 240 is
clamped to 240 (a bounded choice, like the longest "require password" delay of macOS: the lock still fires); a value below
0, a fraction that rounds to 0 (0.4), and anything that is not a number (false, "0", null, [0]) is invalid and reads as the
default 5. The shell and the Settings app read the same (`tests/fixtures/settings-vectors.json`, run through the real store
by `tests/shell/settings_vectors`), and so does a RUNNING shell after the file is edited: the store reads the last parse of
the file text, not the JSON adapter, which keeps an old value that loosely equals the new one (0 and false, 10 and "10", 1
and true; `tests/shell/settings_reload` rewrites the file under one live store). The same holds when the file is deleted
(a fresh start without a file: the document is empty, lock.idleMinutes reads 5, writes are allowed again) or emptied, and for
what the shell writes: a change made after any of these builds the file from the file on disk, or from the schema defaults
when there is none, plus the shell's own pending change, never from the JSON adapter's retained values (which once wrote the
deleted file's `"idleMinutes": 0` back). The one exception to "a running shell reads what a restart reads" is a malformed
file: the cosmetic keys keep their last good values until the file is fixed (a restart would show the defaults), but the lock
timing fails closed: `lock.*` reads the default 5 at once, as a restart does, and nothing is written while the file is
malformed. Known limit (pre-existing): there is no lock between the fresh read of the file and its atomic replacement, so an
external edit made in that instant can be lost. The file is never read without a bound: both reads (the load and the fresh
read before a write) are one script that reports a file as read only when the read ended without error and returned exactly
the size the file had (a read cut after 5 s, a failing `head`, a file swapped under the read is "incomplete": malformed, never
an empty file, whose defaults a write would put over the user's settings), and that opens only a regular file of at most 1 MiB (a symlink to /dev/zero, a FIFO, a
directory, a 300 MB file are read as malformed without being opened or read: `tests/shell/settings_bounds` measures the
shell's peak memory, +3 MB for each of them where the unbounded read cost 3.7 GB), cuts a read after 5 s (and the whole
of it, its `stat` and `realpath` included, after 15 s: a file system that never answers reads as malformed, closed, and is
read again once it answers; the poll's `stat` after 5 s; stability audit ST-C07), and reads a file
that is not readable (chmod 000) as malformed too: `lock.*` reads 5, the cosmetic keys keep their last good values, nothing
is written. A symlinked `grassfield.json` is followed (its target is read and replaced, the link stays) and a replacement
of the link by a regular file is noticed within 10 s. A failed write keeps its change pending and is retried; a file that could not be used is marked unread (its
signature never equals the one of a usable file) and the poll (a stat every 10 s) reads it again in full at once when its
signature changed, so a repaired or removed file is noticed without a watch event, and a change that waited is written then.
While its signature stays the same the full re-read backs off (10 s, 20 s, 40 s, ... capped at 5 min, `badRetryCap`; it starts
over when the signature changes or a read succeeds), so a permanently unusable file (over 1 MiB, a FIFO) costs one bounded read
per 5 min instead of one per 10 s (`tests/shell/settings_backoff`: 61 full reads over 6 s at a 100 ms poll before, 11 after).
Trade-off: a repair that changes no signature and raises no watch event (a recovered reader, a `head` that stalled or failed) is
noticed within 5 min, not 10 s; `lock.*` stays at its closed default until then. The write keeps the mode of the file it replaces (0666 minus the umask for a new one), syncs the
temporary file before the rename, and refuses a target that became a directory. Both unusable-file paths (the load and the read before a write) mark the file as unread, so
the poll reads it again whichever read found it unusable, and a change made while the file was unusable is written once the file
is removed. The read holds the text (at most 1 MiB) in a shell variable and creates no temporary file, so a full or unwritable
`$TMPDIR` cannot make every read incomplete. Behaviour change: a `grassfield.json` the user cannot write (mode 0444) is never
written, because the mode is kept and the temporary file cannot be filled: the change stays pending, is retried at the 60 s
backoff, and one warning is logged. `IdleModel.timings` is a stricter backstop: anything that is not a number,
above 240 or not whole reads 5, and only a number that is exactly 0 is never.

Known gaps: polkit `details` (program, command line, process) are not exposed by Quickshell 0.3.1 `AuthFlow`; pkexec
puts the program in `message`, which is shown, and the action's icon is shown (see "Polkit details"). Caps Lock is
inferred from typed letters (no lock-key state in Quickshell). D-Bus `org.freedesktop.ScreenSaver` inhibitors are served
by the menu bridge and hold the idle lock only (see D-4); the GTK/KDE portal `Inhibit` reaches them only when its backend
forwards to that interface (not verified). Display power-off on the
lock screen is done (30 s), not yet seen on hardware (L2†). When grassfield-shell has failed for good, the fail-safe
restarts it before sleep; a shell that cannot start at all leaves the machine to sleep unlocked (no second locker, by
the security rules; see "Lock coverage").
The marker file of a dead compositor instance stays in `$XDG_RUNTIME_DIR` until logout (a few bytes).
Lock screen contrast: the lock's error, notice, Caps Lock, typed-dots, return-arrow and focus-ring states are proven by the
token calculation only (the contrast run's nested capture is at rest: nothing is typed into the nested lock there; the
selection was only looked at, in one nested capture). The date (26 px, weight 600) is treated as normal text (4.5:1), not
large text.
`Quickshell.reload(true)` (hard reload, never called by Grassfield) while locked makes Quickshell abort
(`qFatal`: the old instance still holds the lock): the compositor keeps the session locked and the restarted shell
re-acquires it (fail closed, not graceful). The stranded-lock check cannot tell a crashed instance's lock from a live
foreign locker (e.g. hyprlock) started before the shell: Hyprland hands the live lock over at once, and the foreign
locker's later release is followed by a fresh Grassfield lock (see "Lock ownership" and Known limitations).
