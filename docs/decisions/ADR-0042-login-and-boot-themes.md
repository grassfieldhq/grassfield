# ADR-0042 — Login and boot themes (ADR-0040 step 10, IQ-L1 C)

Status: Accepted as built (owner ratification of 2026-11-08: every Proposed ADR accepted at once for 1.0); **the SDDM theme
(section 2 and every SDDM line below) is withdrawn by owner decision Q-30 of 2026-12-10 (ADR-0071 A-13): Grassfield's login
screen is its greetd greeter only; the Plymouth theme stays.** Before:
Proposed (2026-10-31), under the owner's IQ-L1 C (« SDDM et Plymouth », 2026-10-29, with the integrator's
conditions; repeated on 2026-10-31 for the one pull request #79). Needs the opus security review before any merge, and
the owner runs every root step.

## Context

ADR-0040 (identity) gives Grassfield one look from the wallpaper to the exit. Before the session it is Omarchy's: Limine,
the disk password drawn by Plymouth (Omarchy's boot theme), SDDM (Omarchy's theme; autologin by default, the greeter only
after a log out, or on machines without autologin), then `grassfield-login` routes to the Grassfield session
(`packaging/sddm/grassfield.conf`). The owner chose IQ-L1 C: an SDDM theme in the lock screen's layout and a Plymouth theme
with the mark.

The integrator's conditions (ADR-0040 section 3, 2026-10-29), all kept here:
- its own ADR first (this one) and an opus security review;
- SDDM's own PAM service, no PAM file of ours; no change to Omarchy's Limine or disk-encryption flow beyond the theme;
- SDDM: a theme for SDDM's own greeter, not a greeter (master-prompt §4 allows "SDDM theming later");
- Plymouth is outside master-prompt §4's allowance (plymouthd runs as root in the boot image and draws the disk-password
  prompt): the owner's explicit go-ahead is needed inside this ADR. **Recorded:** the owner's « SDDM et Plymouth »
  (2026-10-29, IQ-L1 C) and, again, on 2026-10-31 (« SDDM et Plymouth », asked with the conditions: plymouthd runs as root
  in the boot image, a broken theme must never hide the disk-password prompt, every root step is the owner's command);
- every root step (install, initramfs rebuild, enabling a theme) is a command the owner runs;
- a broken theme must never hide the disk-password prompt: a tested fallback to the text prompt;
- the last identity step, after the lock steps (4a, 4b and 5 are in #79).

## Decision

### 1. What ships, and what activates it
A new package `grassfield-login-themes` (built by `packaging/arch/PKGBUILD`, depends on `grassfield-desktop`) installs two
themes and nothing else: no PAM file, no SDDM or Plymouth configuration, no hook, no service, no initramfs change.
- `/usr/share/sddm/themes/grassfield/` (`packaging/sddm/theme/`): `Main.qml`, `Strings.js` (its few words in English and
  French: the greeter loads no Grassfield catalog), `metadata.desktop`, `theme.conf`.
- `/usr/share/plymouth/themes/grassfield/` (`packaging/plymouth/`): `grassfield.plymouth` and its PNG images, rendered at
  build from SVG by `rsvg-convert` (already a makedepend).
- Licences: the theme's QML is source code (MIT, as the repository); the images drawn in `build.sh` are CC-BY-SA-4.0; the
  mark is the owner's, all rights reserved (`branding/LICENSES.md`, installed with the package).

Installing the package changes nothing on screen. The owner activates each theme with the commands of
`docs/owner-setup/login-boot-themes.md` (root), and each has its revert command there. Removing the package leaves the
active configuration pointing at a missing theme, which both programs survive (section 4); the guide says to revert
first.

### 2. The SDDM theme (a theme, not a greeter)
- SDDM's own greeter (`sddm-greeter-qt6`) runs it as the `sddm` user; authentication is SDDM's (`sddm.login(user,
  password, session)`, SDDM's own PAM service `sddm`); the theme never touches PAM, files, the network or a process. The
  password lives in one `TextInput` (`echoMode: TextInput.Password`), is handed to `sddm.login` once per Return and the
  field is cleared at once and on `loginFailed`; it is never logged, bound to anything else or stored.
- Layout: the lock screen's (ADR-0040 section 4): the default Grassfield artwork (`GrassfieldArtwork` from
  `Grassfield.Ui`, the system-wide module of `grassfield-desktop`: the greeter has no access to the user's wallpaper), the
  banded scrim, the date and clock at the top, the user's picture (SDDM's `userModel` icon, only from a folder root
  writes: AccountsService's icons or SDDM's faces, `Strings.pictureUrl`; never `~/.face.icon`, which the user controls and
  which, as a FIFO, would block the greeter for every user: opus review of c5b02369; else the initials) and name,
  the password field, the error line; the user choice when there is more than one user; Restart and Shut Down (SDDM's
  `canReboot`/`canPowerOff`) at the bottom; the session pop-up, which selects "Grassfield (uwsm)" first, as Omarchy's theme
  does (its logic: the first session whose name contains "uwsm"), else SDDM's last session.
- Tokens only: colours, sizes and fonts come from `Grassfield.Ui`'s `Tokens` (the lock screen's `lock.*` and
  `color.dark.*` values), so the login and the lock are one design.
- If the theme cannot load (a QML error, the module missing), SDDM falls back to its embedded theme (VERIFY on the owner's
  machine: SDDM 0.21's greeter loads its built-in theme when the configured one has no valid `Main.qml`; a QML error at run
  time is the case to check), so a login is always possible; and the Omarchy theme is one revert command away.

### 3. The Plymouth theme (the mark on the ground)
- Plymouth's own `two-step` module (C code shipped by Plymouth), no script: the theme is a `.plymouth` file of key-value
  settings and PNG images. The disk-password prompt, its bullets and its keyboard handling are the module's; the theme
  supplies only the background colour (the default artwork's ground, `session.ground` `#2F6D5F`), the mark (white, the
  symbolic mark `grassfield-logo-full.svg` tinted as the shell tints it, the drawing unchanged), the entry box, the bullet,
  the lock glyph, the prompt's box (transparent) and a small throbber, all drawn here. `lock.png`, `box.png`, `entry.png`
  and `bullet.png` are what two-step needs to draw at all (without one, plymouthd shows its text view: safe for the
  prompt, but the theme is dead; VERIFY with `plymouthd --debug`).
- Fallback (the condition): Plymouth itself falls back to its text splash when a theme fails to load (a missing module,
  an unreadable image), and Esc switches to the text view at any time; the disk password is also asked on the console
  when Plymouth is not running. The owner's guide makes the first boot with the theme a test of exactly that: press Esc
  at the password prompt and see the text prompt, type the password there once. VERIFY on the owner's machine (this
  container has no Plymouth, no initramfs, no LUKS).
- The mark at boot: Plymouth reads PNG images only, so the mark is rendered at build from its file (112 px, its black fill
  drawn white, the drawing unchanged), where the session's places draw the file itself at run time (the use rule proposed
  with IQ-B1: "only the file's own path, at run time"). IQ-L1 C (« a Plymouth theme with the mark ») makes the boot screen a
  place of the mark; the owner confirmed the white build-time render on 2026-10-31 (« Oui, marque blanche », legal E41), and
  `tests/ci/login_themes.py` holds that nothing but the fill changes.
- Activation is the owner's: `plymouth-set-default-theme grassfield` and Omarchy's own initramfs rebuild (the guide asks
  to read Omarchy's refresh script for the exact command on that install; VERIFY), and the revert to Omarchy's theme the
  same way.

### 4. R12 for both themes
| Risk | SDDM | Plymouth |
|---|---|---|
| Authentication | SDDM's PAM service, untouched; the theme only calls `sddm.login` | the module's prompt, handed to systemd's cryptsetup by Plymouth; the theme draws images |
| Code that runs | QML in `sddm-greeter` as the `sddm` user, no process, no network, no file | none (a config file and PNGs; no script) |
| A broken theme | SDDM's embedded theme (VERIFY) | Plymouth's text splash; Esc; the console |
| Root steps | owner only (one drop-in, written by the owner) | owner only (set the theme, rebuild the initramfs) |
| Revert | delete the drop-in | set Omarchy's theme back, rebuild |

### 5. Tests
- `tests/ci/login_themes.py` (static; `--selftest` plants mutants): the SDDM theme uses no process, network, file or log
  call (`Process`, `XMLHttpRequest`, `Qt.openUrlExternally`, `console.*` on the password, `FileView`, `Loader` of a URL
  outside the theme), hands the password only to `sddm.login` and clears it; `metadata.desktop` is a Qt 6 theme; the
  `.plymouth` file names the `two-step` module, an image directory under `/usr/share/plymouth/themes/grassfield`, the
  ground as its background, and every image it needs is in the package; no `Script` module.
- An offscreen render of `Main.qml` with a stand-in `sddm`, `userModel` and `sessionModel` (the layout, the session picked,
  the password cleared after a failed login).
- `tests/ci/qml_literals.py` scans the theme (tokens only); `grassfield-login-check` knows it (the session it selects first)
  and `tests/shell/login_session.sh` checks that; `tests/unit/tst_loginstrings.qml` checks `Strings.js` (the picture only
  from the two root-written folders, the session selected first, the initials, the words).
- After the opus review of c5b02369 (PASS, three MINORs, two NITs, all fixed): `box.png`; the static test also refuses
  every other way to the typed text (`getText`, `displayText`, a computed member, an alias of the field or of `sddm`, an
  assigned `echoMode` or `source`, key handlers) and any picture URL but `Strings.pictureUrl`'s (53 mutants); the guide
  reads `/etc/sddm.conf` last and gives a recovery that needs no theme (`plymouth.enable=0` from Limine's editor).
  Counter-review of b5ad82fa: PASS; its NITs: no walk of the object tree (`children`, `data`, `resources`,
  `activeFocusItem`, `childAt`) and no `.text` read but the field's (58 mutants), and `Strings.pictureUrl` takes SDDM's
  icon as a path or as a `file://` URL (VERIFY which one SDDM gives: either shows the picture now).
- NOT VERIFIED here (owner, real machine): the SDDM theme in `sddm-greeter-qt6` (a log out, a wrong password, Restart and
  Shut Down), its fallback; the Plymouth theme at boot with the disk password, Esc to the text prompt, the revert.

## Alternatives rejected
- A Plymouth `script` theme (more freedom, but a script that fails can leave the screen without a prompt: the module's
  prompt is safer).
- Drawing the artwork in Plymouth (no QML there; a pre-rendered picture would be a large image in the initramfs for a few
  seconds of boot): the ground and the mark only.
- Activating the themes from the package (a pacman hook or an install script): root steps are the owner's, by rule.

## Consequences
- One new package and two new directories under `packaging/` (`sddm/theme`, `plymouth`), justified by this step.
- `docs/owner-setup/login-boot-themes.md`: the owner's commands, the first-boot test and the reverts.
- Legal: `docs/legal/visual-review.md` gains the login and boot screens (the macOS login window's layout, own drawings, the
  owner's mark).

## Amendment 2026-12-10 (UI audit 2026-12-09, 10.5; owner decision Q-30)

- The SDDM theme is withdrawn (owner decision Q-30, ADR-0071 A-13); `packaging/sddm/` is gone and `grassfield-login-themes`
  holds the Plymouth theme only.
- The Plymouth theme draws from the tokens (the audit: "valeurs écrites à la main (champ 260 × 36 contre 220 × 32 au
  verrouillage), cadenas privé en trait 2, indicateur de 8 points"). `ui/tools/gen-tokens.py` writes
  `packaging/plymouth/tokens.sh` from the new `boot` group of `ui/tokens/tokens.json` (each leaf a reference to the lock
  face's or the busy form's token where one exists) and `session.ground`, `color.dark.text` and `color.dark.shadow`, as it
  writes `branding/cursors/tokens.sh` for the cursors; `build.sh` sources it and writes no size or colour of its own. The
  entry is the lock's password field (`lock.fieldWidth` × `lock.fieldHeight`, the shadow colour at `lock.fieldFillOpacity`, a
  capsule, no ring: the lock's field has none, UI audit 2026-11-05 U23); the dots a quarter of its height; the lock beside it
  the shared symbol set's `lock.svg` at the grid's regular weight (`drop.markStroke` 1.75) in the text colour; the throbber
  Grassfield's one busy form, the horizon arc (docs/design-system.md section 10): the track at `cursor.busyTrack`, a
  `control.spinnerSweep` arc `control.spinnerStroke` wide, `cursor.busyFrames` frames of one turn, as tall as the entry. The
  mark is drawn in the text colour (was pure white), unchanged otherwise. `tests/ci/login_themes.py` holds it (no colour
  literal but the two black values the seds replace, no number in an SVG attribute, the shared lock, the arc; mutants).
  Not verified here: the theme in Plymouth on real hardware (the throbber's pace is Plymouth's own; the frames were rendered
  and looked at in the container).

## Amendment, 2026-12-27: Omarchy 4.6 draws the start screen itself

Found by installing on a computer that Omarchy 4.6.3's own image had just set up. Since 4.6.0, `omarchy-settings` puts the hook `omarchy-splash` in the
boot image in Plymouth's place when sway, seatd and Quickshell are installed, and a migration brings it to computers installed earlier. Grassfield needs
Omarchy 4.6.0, so the theme of this ADR is no longer seen at start on almost any computer it supports; Plymouth still draws shutting down and
restarting. A computer installed with 4.6 also starts with systemd-boot, without Limine and without a preset for `mkinitcpio -P`, and the
installation stopped there on its last step ("No presets found").

- The installation script reads mkinitcpio's hooks. Without Plymouth among them it sets no theme and rebuilds no boot image, says that the start screen is
  Omarchy's, and does not promise a new one. Its removal only names the previous theme again.
- With Plymouth, the boot images are rebuilt with `omarchy-boot-rebuild` for the boot loader Omarchy manages, as `grassfield-update-helper startup-files`
  does; `limine-mkinitcpio` and `mkinitcpio -P` stay for the others. This replaces the choice of ADR-0043's step 7.
- The start screen of these computers is therefore Omarchy's until the owner decides otherwise (Q-142).

## Amendment, 2027-01-01: the theme seen on a screen (visual audit 2027-01)

The theme was drawn by Plymouth 26.134.222 itself for the first time, in the bench's virtual machine (`plymouthd` on its first console, the picture read
from the virtual screen).

- **The busy arc never showed (VQ-043).** The two-step module looks for the images of an animation of the end; when a theme has none it takes
  `throbber-*.png` for it and shows nothing while one waits (its `plugin.c`, `view_load_end_animation`). `grassfield.plymouth` says
  `UseEndAnimation=false` in each of the module's seven modes, so the arc turns from the first moment, and the end waits for no last turn.
- **The password's dots touched (VQ-044),** and the first stood against the capsule's round end: the module lays the images of the dots side by side. The
  image now holds `boot.bulletGap` before the dot, the room between the dots of every password field.
