# ADR-0071: Grassfield's own login screen on greetd (Omarchy 4.6 and later)

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed (R12: needs the dedicated security review before merge) · Date: 2026-12-08 · Decider: owner (decision
"Écran Grassfield", 2026-12-08), design by the integrator · Related: GF-015, owner decision D-2, ADR-0042 (SDDM theme),
ADR-0062 (a session that dies at once), ADR-0068 · Number: 0071 (the next free number: `docs/decisions/` ends at ADR-0070)

## Context

Grassfield reaches its session from the login screen through `grassfield-login` (GF-015, D-2), which starts Grassfield or,
by the user's choice, Omarchy. Until Omarchy 4.5 that path is SDDM's: `/etc/sddm.conf.d/grassfield.conf` lists the entry
"Grassfield (uwsm)" first and makes it the autologin session, and Omarchy's SDDM theme logs into the first session whose name
contains "uwsm".

Omarchy 4.6.0 (tag v4.6.0) replaced SDDM with **greetd** (verified on the owner's second PC, omarchy 4.6.0-1, Hyprland
0.57.2-12: every login started Omarchy; `loginctl` showed Service=omarchy-login and no grassfield-login line was in the
journal). Omarchy 4.6's login, read from its source:

- `bin/omarchy-system-login` writes `/etc/greetd/config.toml` whole, every time it runs (first setup, `--autologin`,
  `--no-autologin`, `--from-sddm`, `--reset`): `[terminal] vt = 1, text_mode = false`; `[general] service =
  "omarchy-login"` once `/etc/pam.d/omarchy-login` exists; `[default_session] command =
  "/usr/share/omarchy/default/splash/greeter <user>"`, `user = "greeter"`; with autologin `[initial_session] command =
  "/usr/share/omarchy/default/splash/login-session"`, `user = "<user>"`. Its header says: run it again rather than edit.
- `default/splash/greeter` runs Hyprland as the greeter user (no home) on `greeter.lua`, which runs a Quickshell greeter
  (`ui/greeter.qml`, Quickshell.Services.Greetd) whose session is hard-coded to `default/splash/login-session`
  (`systemd-cat ... uwsm start -g -1 -e -D Hyprland hyprland.desktop`). There is no session choice anywhere.
- `etc/systemd/system/greetd.service.d/`: `10-omarchy-wait-drm.conf` (ExecStartPre) and `20-omarchy-shutdown-splash.conf`
  (Wants/Before). Neither touches ExecStart.
- `omarchy.desktop` moved to `/usr/share/omarchy/default/wayland-sessions/`.

greetd itself (kennylevinsen/greetd, `greetd/src/config/mod.rs`, `context.rs`, `man/greetd-1.scd`, `greetd-5.scd`,
`greetd-ipc-7.scd`): `greetd [-c|--config FILE] [--vt VT]`; without `--config` it reads `/etc/greetd/greetd.conf`, else
`/etc/greetd/config.toml`; the file is read by an ini parser that looks up known keys and ignores the others (so
`text_mode`, an Omarchy key, is harmless); `[initial_session]` runs once per boot, tracked by the runfile
`/run/greetd.run`; a greeter that ends without having scheduled a session makes greetd return an error ("greeter exited
without creating a session"), and systemd restarts it (`Restart=always`, `RestartSec=1`, `StartLimitBurst=5` in 30 s in
upstream's unit, `ExecStart=greetd`). The greeter learns the IPC socket from `GREETD_SOCK`.

So on 4.6 Grassfield's SDDM files are inert, and nothing in Omarchy's login can reach `grassfield-login`.

## Decision

The owner chose "Écran Grassfield": **Grassfield ships its own greetd greeter**, which starts `grassfield-login`; the
install sets greetd up for the greeter and for autologin; uninstall restores Omarchy's login exactly; SDDM stays supported
for Omarchy 4.5. Rejected by the owner: patching only the autologin; refusing Omarchy 4.6 in the installer.

### D-1. Never edit Omarchy's configuration; derive greetd's at every start

grassfield-desktop installs `/usr/lib/systemd/system/greetd.service.d/zz-grassfield.conf`:

```
[Service]
ExecStart=
ExecStart=/bin/sh -c 'if [ -x /usr/lib/grassfield/greetd/grassfield-greetd-start ]; then exec /usr/lib/grassfield/greetd/grassfield-greetd-start; fi; exec greetd'
```

systemd merges the drop-ins of all its directories sorted by file name (a file of the same name in `/etc` replaces one in
`/usr/lib`); `zz-` sorts after Omarchy's `10-` and `20-`, so this ExecStart is the last word and their ExecStartPre and
ordering still apply. `systemd-analyze verify` parses greetd's unit with it (tests/shell/greetd_start.sh, outside the
sandbox).

`grassfield-greetd-start` (POSIX sh, root, R12) reads the file greetd would read (`greetd.conf`, else `config.toml`) and
writes `/run/grassfield-greetd/config.toml`: the same file line for line, with exactly two values swapped:

| Omarchy's line | Grassfield's line |
|---|---|
| `[default_session] command = "/usr/share/omarchy/default/splash/greeter[ <user>]"` | `command = "/usr/lib/grassfield/greetd/greeter[ <user>]"` |
| `[initial_session] command = "/usr/share/omarchy/default/splash/login-session"` | `command = "/usr/lib/grassfield/greetd/login-session"` |

Then `exec greetd --config /run/grassfield-greetd/config.toml`. The vt, `text_mode`, the PAM service of the sessions
(`omarchy-login`: session type and desktop for logind, gnome-keyring), the greeter user, the autologin user and any key
greetd knows and Grassfield does not are Omarchy's, so whatever Omarchy changes later (autologin on or off, another user,
a new key) carries over at the next start. The runfile is greetd's own, so autologin still runs once per boot whichever
configuration greetd starts with.

Why derive rather than edit: `omarchy-system-login` owns `config.toml` and rewrites it whole; an edited file would be lost at
its next run (an Omarchy migration, `--autologin`), and restoring it at uninstall would need a copy that can be stale. A
drop-in in `/usr/lib` belongs to the package: removing the package removes it, and greetd's next start is Omarchy's to the
byte; `/run` is cleared at every boot. An administrator who wants Omarchy's login screen while Grassfield stays installed
masks the drop-in with a link of the same name to `/dev/null` in `/etc/systemd/system/greetd.service.d/` (the systemd way;
`grassfield-login-check` reports it). No `backup=` entry: nothing is in `/etc`.

Why one ExecStart wrapper rather than an `ExecStartPre=` generator: the decision "Grassfield's configuration or Omarchy's" and
the `exec greetd` that follows it are one step, so no state can leave a generated file that the start then trusts after the
generation failed; and the guard in the drop-in itself keeps greetd starting when the script is missing.

### D-2. Fail safe: Omarchy's configuration, unchanged

greetd runs exactly as `greetd.service` would (no `--config`) and the journal says why, when:

- the configuration is not one Omarchy wrote: another greeter (tuigreet, a hand edit), anything but a login name after
  Omarchy's greeter, an autologin command other than Omarchy's login-session, a section other than `terminal`, `general`,
  `default_session`, `initial_session`, a second command or section, no `vt`, or an unreadable, missing or empty file
  (Grassfield takes over only Omarchy's own login, never somebody else's choice);
- a file Grassfield's login screen needs is missing: the greeter, `login-session`, `grassfield-login`, `greeter.lua`,
  `ui/shell.qml`, or the `Hyprland` or `quickshell` command;
- `/run/grassfield-greetd` is a link, not root's, or cannot be written;
- **the login screen does not come up**: greetd was already started twice with Grassfield's login screen in the last 300 s
  (`/run/grassfield-greetd/starts`, `/proc/uptime` seconds). A greeter that dies (Hyprland cannot start, the QML does not
  load, a crash loop) ends greetd each time and systemd starts it again a second later: the third start writes
  `/run/grassfield-greetd/fallback` and from then on, until the next boot, greetd runs Omarchy's login screen. Omarchy's
  screen then still has two of systemd's five starts in 30 s. Restarts that are not failures (Omarchy's
  `omarchy-system-login-recover` after sleep, a logout: greetd keeps running and starts a new greeter itself) are far apart.

Every path ends in `exec greetd`: nothing in the wrapper can keep greetd from starting. A refused configuration is not
counted as a Grassfield start.

What is NOT covered: a greeter that comes up and stays up but cannot be used (draws nothing, takes no keys). greetd sees
nothing wrong, so no fallback happens. The way out is a text console (Ctrl+Alt+F2: systemd's on-demand getty on the
other consoles; greetd holds only vt 1; not verified on 4.6): log in there and mask the drop-in as above, or remove
grassfield-desktop, then restart. `grassfield-login set omarchy` does not help here, since the login screen itself is the
problem. The nested test exercises the UI on every change (tests/shell/greeter_nested.sh).

### D-3. The greeter

`/usr/lib/grassfield/greetd/greeter <user>` (bash, run by greetd as the greeter user) resolves the user as Omarchy's greeter
does (a valid, existing login name, else the first person's account), exports `GRASSFIELD_GREETER_USER`,
`GRASSFIELD_GREETER_NAME` (GECOS), the keyboard layouts (`GRASSFIELD_GREETER_XKBLAYOUT`/`XKBVARIANT`, from Omarchy's own
`default/splash/layouts` helper when it is there, which orders them for a password, else `/etc/vconsole.conf`; only XKB
name characters pass), `LANG` from `/etc/locale.conf` when greetd gave none, the XDG cache, state and data directories under
its runtime directory (no home), and execs `Hyprland --config /usr/share/grassfield/greeter/greeter.lua` under `systemd-cat`
(identifier `grassfield-greeter`). Hyprland itself, not start-hyprland (whose crash restart is a safe mode that ignores
`--config`). `greeter.lua` sets the layouts, the default artwork's ground, no animations, no update or donation windows,
and runs `quickshell --path /usr/share/grassfield/greeter/ui/shell.qml; hyprctl dispatch 'hl.dsp.exit()'`, so Hyprland ends
with the greeter.

The UI (`packaging/greetd/ui/`) authenticates through Quickshell.Services.Greetd (`Greetd.createSession`, `respond`,
`cancelSession`, `launch`; API verified in the installed `quickshell-service-greetd.qmltypes`) and has the lock screen's and
the SDDM theme's form through Grassfield.Ui, the system-wide module the SDDM theme already loads as a user with no home. Its
rules (R12):

- the typed text is copied once and the field emptied before `createSession`; the copy answers the first secret prompt only
  and is cleared at once; any failure, error, cancel or second secret prompt clears it, cancels the session and empties the
  field; nothing is logged, written or kept;
- PAM's info and error messages and greetd's errors are shown (amended by A-15: a sentence of the screen's own, their words
  behind Show Details);
- it starts exactly `["/usr/lib/grassfield/greetd/login-session"]`, a constant: never a user-controlled command. The only
  other process it runs is `hyprctl switchxkblayout all <index>` for the layout button.

`/usr/lib/grassfield/greetd/login-session` runs `grassfield-login` by its absolute path under `systemd-cat` (identifier
`grassfield-session`), as Omarchy's login-session does for its own, so the session's output goes to the journal and not
onto the console.

### D-4. grassfield-login on greetd

greetd's session worker sets `HOME`, `USER`, `SHELL`, the XDG runtime directory (pam_systemd) and, through Omarchy's PAM
service, `XDG_SESSION_TYPE=wayland` and `XDG_SESSION_DESKTOP=Hyprland` (logind's record; the Grassfield session sets its
own `XDG_SESSION_DESKTOP=Grassfield` in Hyprland's environment, config/hypr/session.lua). `grassfield-login` takes the
account's home when no `HOME` is set. Its Omarchy session is, in order: 4.6's `default/splash/login-session` (when it is
an executable file: what Omarchy's own login screen and autologin start), 4.6's
`/usr/share/omarchy/default/wayland-sessions/omarchy.desktop`, 4.5's `/usr/local/share/wayland-sessions/omarchy.desktop`,
then the stock `hyprland-uwsm.desktop`. SS-11 (ADR-0062) is unchanged.

### D-5. Install, `--session`, `--uninstall`

The install script reads `display-manager.service`'s target (`/etc/systemd/system/display-manager.service`):
`greetd.service` means greetd, anything else SDDM (as before). On greetd:

- the preflight says greetd, and whether its configuration is Omarchy's (if not, a note, not a blocker: greetd keeps it);
- the plan says the login screen comes with grassfield-desktop and that `/etc/greetd/config.toml` is never edited; the
  themes step writes no SDDM drop-in (the boot theme is unchanged); the end message says the login screen is Grassfield's;
- `--session grassfield|omarchy` is `grassfield-login set`, as on SDDM: the login screen stays Grassfield's and starts the
  chosen session;
- `--uninstall` removes the packages (the drop-in goes with grassfield-desktop) and checks that the drop-in is gone; greetd's
  next start, at the next restart, is Omarchy's own. No root command of the script names greetd or a unit: nothing is
  restarted (restarting greetd ends the session it runs).

`grassfield-login-check` follows the same detection and, on greetd, checks the drop-in, a mask, a later drop-in that sets
ExecStart, the greeter's files, whether the configuration can be taken over, this boot's fallback marker, and a greetd
that started before the drop-in was installed (restart once).

## Alternatives considered

1. **Edit `/etc/greetd/config.toml`** (swap the two commands in place, restore at uninstall). Lost at every
   `omarchy-system-login` run; the restore needs a saved copy that goes stale when Omarchy rewrites the file meanwhile; a
   failure between edit and restore leaves the user's login changed. Rejected.
2. **A drop-in with a fixed `--config` file shipped by Grassfield.** Loses Omarchy's user, autologin and PAM service, and
   every later change Omarchy makes. Rejected.
3. **`ExecStartPre=` generator + `ExecStart=greetd --config …`** (the brief's candidate). Works, but splits one decision in
   two: ExecStart would trust a file whose generation may have failed (an ExecStartPre with `-` ignores the failure; without
   `-`, a failure stops greetd: no login at all). Kept the idea (derive at every start), merged into one wrapper (D-1).
4. **Patch autologin only, keep Omarchy's greeter** (owner: rejected). A login from the greeter would still start Omarchy.
5. **Refuse Omarchy 4.6 in the installer** (owner: rejected).
6. **Make Omarchy's greeter start grassfield-login** (shadow `login-session` by PATH or bind mount). Its session path is
   absolute; changing Omarchy's files is against GF-015's rule that Omarchy is never modified. Rejected.

## Consequences

- Omarchy 4.6 machines log into Grassfield through Grassfield's own login screen; Omarchy stays one command away
  (`grassfield-login set omarchy`) and comes back exactly when the package goes.
- New root code at boot (`grassfield-greetd-start`) and a new program that handles passwords (the greeter UI): both are R12.
- The greeter depends on Grassfield.Ui, Hyprland's Lua config and Quickshell's Greetd service: a break there is caught by
  the crash fallback (D-2), not by a locked-out user.
- The boot splash's hand-off: see the amendment (A-5): the splash's mode is adopted, its last frame is not held.
- SDDM (Omarchy 4.5) is unchanged. (Superseded by A-13: SDDM was dropped, owner decision Q-30.)

## Amendment 2026-12-09 (review round 1: the R12 review and the design review both FAILED the first version)

- **A-1. An allowlist, not a pattern match** (R12, MEDIUM). D-1's derive recognised only unquoted `command =` lines and
  copied the rest, so a dotted key (`initial_session.command = "/bin/evil"`), an inline table before the sections or
  `user = "root"` in `[default_session]` passed. Now only what `omarchy-system-login` writes passes: blank lines, `#`
  comments, the four section headers exactly, and bare `key = value` lines with the keys greetd reads in that section
  (`vt`, `text_mode`; `service`; `command`, `user`), each once, with a plain value (a string without quote or backslash, a
  number, `true` or `false`). `[default_session]` must say `user = "greeter"`; the autologin user must be a login name.
  Anything else falls back to Omarchy's file unchanged (D-2). The review's cases are fixtures
  (`tests/fixtures/greetd/bad-*.toml`, 12 of them).
- **A-2. The greeter before the settings** (R12, MEDIUM). `greeter.lua` registers `hl.on("hyprland.start", …)` first and
  applies each setting block through `pcall`. Verified on Hyprland 0.56.2 with `--verify-config`: `hl.config` records an
  unknown key and goes on (it does not raise, `pcall` returns true); the order and `pcall` keep the greeter on a Hyprland
  that would raise.
- **A-3. Test hooks** (R12, LOW). `GRASSFIELD_GREETD_*`, `GRASSFIELD_GREETER_ROOT`/`DRY_RUN` and the UI's
  `GRASSFIELD_GREETER_OUTPUT` act only in a development process that is not root (ADR-0019: `GRASSFIELD_DEV=1` and
  `GRASSFIELD_SESSION` not 1); the launcher unsets them and `GRASSFIELD_DEV` otherwise. An empty account name is refused
  before greetd is asked (LOW).
- **A-4. One lock face, in Grassfield.Ui** (design, MAJOR; a cross-module move, R12). The login screen and the lock screen
  draw one lock face. Its presentation moves from `shell/security` into Grassfield.Ui: `LockMist` (Highland Mist of the
  lock class in two reliefs, its grain), `LockClock` (the date in the region's order, the clock in the heading face),
  `AccountPicture` (picture or initials), `PasswordField` (moved unchanged: the field's text discipline, where `submit()`
  copies the text once, empties the field and hands the copy over, is the same for the lock, the polkit and secret sheets
  and the login screen), `LockMessage` (the line under the field, the Caps Lock hint, `lock.messageSize`), `ShakeCue` (the
  wrong-password cue and its Reduce Motion form) and `LockFace.js` (initials, `capsLockFromKey`, `clockFormat`,
  `datePattern`). Why: a third copy of the lock screen drifts (the greeter had its own scrim, field and clock); one face
  keeps the lock and the login screen identical by construction, and Grassfield.Ui is the only module both the shell and
  the greetd greeter may import. What stays in `shell/security`: `Lock.qml`, `LockController`, `LockMachine.js`, PAM, the
  session lock, the backdrop stills, `WallClock` and every decision about the password; `LockView` keeps its layout, its
  settings for the field (colours, no ring, radius) and its text shadow, and its look is unchanged (offscreen render
  compared before and after). The greeter keeps greetd in `Login.qml`. `tests/security/lock_palette.py` follows the new
  parts and holds them palette-free.
- **A-5. The boot splash** (design). The launcher exports `AQ_SPLASH_ADOPT=1` while `/run/omarchy-splash-hold/adopt`
  exists, as Omarchy's greeter does (no mode set again after the splash). It does not set `misc.startup_hold_layer`: the
  option is not in Hyprland 0.56.2, and a hold whose layer never appears would leave the splash on screen over a working
  greeter; the ground colour may show for a frame.
- **A-6. Restart and Shut Down** (integrator decision under the cahier rule: the habit of a login screen, the lock's form).
  Two named buttons run the fixed argvs `systemctl reboot` and `systemctl poweroff`; logind allows both to the seat's
  active session (`allow_active` yes for `org.freedesktop.login1.reboot` and `power-off` in systemd 262.1; an inhibitor lock
  would ask for an administrator, which the greeter cannot give). While somebody's session is open they are not there and
  logind refuses them to the greeter (ADR-0096, 6). The UI runs no other process than these two, `hyprctl switchxkblayout all
  <index>`, and the two that ask logind about them.
- **A-7. Form details** (design). Dark only and Reduce Motion forced (the greeter user has no settings); the wrong-password
  cue that does not rely on colour is the field's shake, here in its Reduce Motion form (a dim within `motion.reducedMax`);
  the lock's Reduce Motion form gained the same dim (its shake had zero-length legs: no cue at all). The error line's size is
  one token (`lock.messageSize`) for both. The keyboard button names the layout from xkeyboard-config's `evdev.lst`
  (English names), the code when it has none.

## Amendment 2026-12-09 (review round 2: both reviews passed; the last findings)

- **A-8. No emergency config** (R12). A Hyprland config that fails at its top level and registers no bind gets Hyprland's
  emergency binds (`Config::Lua::EMERGENCY_PCALL` in `/usr/include/hyprland/src/config/lua/Emergency.hpp`: SUPER+Q a
  terminal, SUPER+R `hyprland-run`, SUPER+M exit), which would give a shell as `greeter` at the login screen. The binary
  says when: "A lua config error resulted in no binds being registered"; the headers offer no switch to turn it off.
  Two guards: `greeter.lua`'s first statement binds SUPER+CTRL+ALT+SHIFT+F24 to `true` (a bind is registered before any
  later error), and `grassfield-greetd-start` runs the installed Hyprland's `--verify-config` on `greeter.lua` before it
  chooses Grassfield's login screen: as the `greeter` user through `setpriv` (no PAM) in a private runtime directory removed
  after, about 0.1 s; anything but "config ok" with exit 0 starts Omarchy's login screen. Verified on 0.56.2: a syntax error
  and a call to a missing API both exit 1 (tests/fixtures/greetd/broken-greeter-*.lua).
- **A-9. grassfield-login-check's hooks** (R12). `GRASSFIELD_LOGIN_ROOT` and the daemon start times act only in a
  development process that is not root (A-3's rule): the root scriptlet always checks the real system.
- **A-10. The release rule is run.** Nothing in this repository runs on a tag (ci.yml does not), so `just release-check`,
  the documented gate before tagging (docs/testing/gates.md), runs `scripts/dev/check-version.sh --release` as its step 1b.
- **A-11. Restart and Shut Down ask twice** (design; the cahier rule: the habit of power actions at the foot of a login
  screen, Grassfield's form). The first press only arms the button, which then states what a second press will do
  ("Restart now?", also its accessible name, with "Press again to restart the computer."); a second press within
  `lock.powerConfirmMs` confirms, and only that confirmed press reaches the fixed `systemctl` argv. Escape, moving the
  keyboard away, a click elsewhere, typing in the field, the other button and the end of the window each disarm it; the new
  word fades in (`motion.fast`, capped at `motion.reducedMax`). The foot's capsules take the keyboard only by Tab; a click
  acts without taking the keyboard from the password field, and any click on the screen gives the keyboard back to the
  field, as on the lock. Their focus ring is the lock face's white ring at `lock.focusRingOpacity`, which holds 3:1 over the
  Mist on any wallpaper (3.48:1 at worst) where the accent ring did not (2.06:1). A stray Return is harmless and the screen
  stays keyboard-first. Busy is said once, by the field's placeholder.
- **A-12. Increase Contrast and Reduce Transparency** (accessibility under the cahier rule). Before a login no user
  preference exists that the greeter may read: the settings are the user's own, in a home the `greeter` user cannot and must
  not read, and Grassfield has no machine-wide accessibility file (a new one, written from the user's session as root, would
  be a new privileged surface for a preference the default already meets). So the greeter reads neither and guarantees the
  floor instead: every role of the login screen meets A2 at default contrast over the backdrops it names
  (`tests/visual/contrast-roles.json`, `just check-contrast`), dark only and Reduce Motion forced as before. The session
  honours the user's own settings from the first frame after login.

## Amendment 2026-12-10 (owner decisions Q-30 and Q-31, UI audit 2026-12-09; R12: needs the dedicated security review)

- **A-13. SDDM is dropped; greetd is the only login path** (owner decision Q-30: « SDDM abandonné : toutes les installations
  passent par greetd ; l'installeur bascule les anciennes »). It supersedes D-5's "anything else SDDM (as before)", the
  Decision's "SDDM stays supported for Omarchy 4.5" and ADR-0042 section 2. Removed: `packaging/sddm/` (the theme, the
  `/etc/sddm.conf.d/grassfield.conf` drop-in, the "Grassfield (uwsm)" session entry), their PKGBUILD lines and `backup=`
  entry (grassfield-login-themes keeps its name and holds the Plymouth theme only), the install script's SDDM theme step and
  `grassfield-login-check`'s SDDM checks.

  *How an install from before Omarchy 4.6 moves to greetd.* Grassfield never switches the login manager itself: enabling
  greetd and disabling SDDM is a root change of the boot path that Omarchy owns, and a half-done switch would leave a machine
  without a login screen. Omarchy 4.6's own update carries its own move from SDDM to greetd (its migration and
  `omarchy-system-login --from-sddm`, ADR-0071 Context; read from Omarchy's source by the first version of this ADR, not run
  here). So:
  1. *Install, login manager not greetd, updates waiting* (an Omarchy before 4.6 that can update): the preflight says so and
     the Omarchy update the script already offers (`offer_updates`, `omarchy-update -y`, its own question) runs first. Then
     the script reads `display-manager.service` again: greetd now, the install goes on; still not greetd, it stops before
     anything of Grassfield is installed: "restart the computer (Omarchy may finish moving its login screen to greetd at the
     next start), then run this script again" (the update is said as done, never "nothing was changed").
  2. *Install, login manager not greetd, nothing waiting*: a preflight problem with its exact fix, nothing changed, no root
     command: Omarchy before 4.6, "update Omarchy to 4.6 or newer with its own update, restart, run this again"; Omarchy 4.6 or
     later still on SDDM, "let Omarchy move its login screen to greetd with its own command (`sudo omarchy-system-login
     --from-sddm`), restart, run this again".
  3. *A machine that already runs Grassfield with SDDM* (installed before this change): the package upgrade removes the SDDM
     theme, the session entry and the drop-in (pacman deletes an unmodified backup= file the new package no longer holds and
     keeps an edited one as `.pacsave`). SDDM itself is untouched and still shows a login screen: Omarchy's own theme, which
     starts Omarchy; the theme drop-in the earlier install script wrote (`/etc/sddm.conf.d/zz-grassfield-theme.conf`) would
     make SDDM draw its built-in theme instead, so `post_upgrade` says to delete it (never deletes it: the file is not the
     package's) and `--uninstall` removes it. `grassfield-login-check` (run after every install and upgrade) warns on any login
     manager but greetd: "this login screen starts Omarchy", and how Omarchy moves to greetd. In practice Grassfield updates
     with Omarchy's own update (the [grassfield] repository is in Omarchy's pacman), so the upgrade to 4.6 and its move to
     greetd come in the same run.
  No path removes or disables a login manager; every machine keeps a login screen at every step.

  *Not verified here*: Omarchy's move itself (whether `display-manager.service` points at greetd at the end of
  `omarchy-update`, or only after a restart: the script handles both), `omarchy-system-login --from-sddm` on a real 4.6
  machine, and SDDM's built-in theme with a theme drop-in whose theme is gone. Tested in the container: the install script's
  four paths (`tests/shell/public_install.sh`, a stub `omarchy-update` that moves `display-manager.service` or not) and the
  login check on SDDM and with no login manager (`tests/shell/login_session.sh`).

- **A-14. The account picker** (owner decision Q-31: « Choix de compte sur l'écran de connexion quand il y en a plusieurs, au
  clavier »; R12). The launcher exports the person accounts, `GRASSFIELD_GREETER_ACCOUNTS` (`login:Full Name` lines): a UID in
  `/etc/login.defs`' `UID_MIN`..`UID_MAX` (1000..60000 when unset or not a number) and a shell that is not `nologin` or
  `false`, the one rule it also uses for the default account (D-3's "first person's account", which had 1000..59999 written
  in); login names in its own form only, at most 24. The UI validates the list again (`Logic.accounts`: the launcher's login
  name form, each once, names cleaned and cut to 64 characters, at most 24). With two or more the account column starts as
  `AccountPicker.qml` (a sixth file, `tests/ci/greeter_ui.py`): tiles of `AccountPicture` (initials) over the name, the
  keyboard on the default account; arrows, Return or Space, Tab, a click; Escape on the empty field or the foot's Change User
  back to it. Why the picker comes first rather than the default account's field with a switch: Q-31 asks for the choice by
  keyboard, and on a shared machine the first screen should say whose session is being opened; the default account is one
  Return away. The security rule is that the account greetd is asked for can only come from the launcher: `Login.user` is
  assigned in `choose(index)` (an index into the validated list, refused while greetd works) and `unchoose()` (after the
  attempt is cancelled), nowhere else (`greeter_ui.py`, with mutants). The UI starts no new process and reads no new file;
  the launcher's `getent passwd` read is the one it already made. Tests: `tests/unit/tst_accountpicker.qml` (tiles, names,
  keyboard, click, wrap), `tst_greeterlogic.qml` (the list's validation), `tests/shell/greetd_start.sh` (the launcher's list
  and login.defs). Not verified here: the picker in the nested session (`tests/shell/greeter_nested.sh` needs a compositor)
  and with Orca.

- **A-15. Errors in sentences** (UI audit 2026-12-09, 10.5: "l'erreur brute de greetd" on screen; the StateMessage rule of
  docs/design-system.md section 12: the host writes the sentence for the kind of failure, the raw text behind Show Details).
  `Login.qml` no longer puts greetd's or PAM's words in the message: a wrong password is "Incorrect password. Try again."; any
  other refusal PAM explains (its last error line, or a failure text that is not stock wording: `Logic.failureReason`) is
  "Signing in was refused for this account. Try again later, or ask the computer's administrator."; a greetd error is "The
  login service stopped this attempt. …" before the session was asked for and "Your session could not start. …" after
  (`launching`, set by `launchSession()`, cleared by `end()`). The words themselves go to `Login.details`, set after the
  attempt ended, shown only behind GreeterScreen's Show Details capsule. They are not written to the journal: the greeter keeps
  its rule of no log call at all (a password must never be one statement away from a log), and greetd logs its own errors in
  its journal already. `greeter_ui.py` holds both: the message is a fixed sentence (with mutants that put the raw words back),
  the details are set after `end()`.

- **A-16. The person's language, a keyboard button that says so, and an attempt that is over** (usage audit of 24 December: A1-01,
  A1-02, A10-12). (1) `LANG` from `/etc/locale.conf` alone greeted everyone in English: Omarchy 4.6 keeps that file in English
  and the language per person. The account's `Language` in AccountsService now carries it: written by the person's own session
  (`grassfield-login-language`, no privilege: AccountsService lets a person change their own), read by the launcher for the
  accounts it lists. Considered and refused: reading the person's home (the `greeter` user must not), a root helper that
  changes `/etc/locale.conf` (a password for a language, and every other program of the system would follow). (2) The layout's
  button is "Keyboard: <name>" with a glyph, the name translated by xkeyboard-config's catalogs; the launcher translates, so
  the UI still starts no process for it. (3) greetd ends a refused attempt itself; cancelling it again gave "unable to send
  message: Connection refused", shown in place of "Incorrect password". `Login.end(text, over)` no longer cancels an attempt
  that is over, and an error is said only while an attempt is under way.

- **A-17. The hour, and the way out** (January 2027, VQ-102; owner decision Q-197: the hills at the four hours on the login screen too; R12).
  The artwork is the dark set at the hour it is, by the fixed hours of the time-of-day rule (ADR-0040 section 2, `TimeOfDay.at` without a point):
  nothing but the clock is read, no time zone table and no process. The Mist takes that hour's tint (ADR-0075). Once greetd accepts the
  password, the screen fades to its ground (`Login.leaveMs`, at most `motion.reducedMax`), then the one fixed session command is asked for by
  the one timer that does it; an Escape, or any other end, stops that timer and cancels the session, as before. The held copy of the
  password is emptied before the fade. `tests/ci/greeter_ui.py` (three mutants), `tests/shell/greeter_conversation.sh` (a fake greetd).

## Not verified here (this machine runs Omarchy 4.5.0-3 with SDDM, no greetd)

A real boot of greetd with the drop-in on Omarchy 4.6: the merged unit, the derived file read by greetd 0.10.x, PAM through
`omarchy-login` for both the greeter's login and autologin, the greeter as the greeter user (seat access, Grassfield.Ui and
the French catalog readable by it), the crash fallback under systemd's real restart timing, the boot splash hand-off, and
`grassfield-login` under greetd's environment. greetd's behaviour above was read from upstream's master branch (source and
man pages), not from the exact greetd build Omarchy 4.6 installs, and Arch's own `greetd.service` could not be fetched here:
the drop-in's ExecStart and `--config` are to be confirmed there (`systemctl cat greetd`, `greetd --help`). These are the
owner's checks on the 4.6 PC
(docs/install.md, "Omarchy 4.6: check the login screen").
