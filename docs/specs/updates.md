# Software Update spec · platform-engineer (client, channel), shell-engineer (pane, badge, menu, banner) · owner brief 2026-10-27
Status: step 0 (this spec and ADR-0033), revised after the first opus review (FAIL, 5 MAJOR); every owner decision of
2026-10-27 (ADR-0033 O1-O20) is included; revised again after the second review. Step 1 (built; ADR-0033 "Step 1 as
built") has the checker, the channel command and its root helper, the persistence and the container test. Step 2 (built;
ADR-0033 "Step 2 as built") has the shell service (schedule, waiter, `software-update.json`, `updates.automaticCheck`, the
shim's forward), the pane, the badges, the menu count and the notification. Measured parity and the real flows (A12) are
still open.
Decisions and evidence: `docs/decisions/ADR-0033-software-update.md` (the contract with grassfieldhq/grassfield-packages,
probes P0–P13, Q0–Q8 and R0–R5). UI names: "Updates" (fr « Mises à jour »; the Grassfield lexicon, cahier des charges
R-4.8.5 and `docs/design-system.md` section 13, lot 6 of ADR-0068; "Software Update" / « Mise à jour de logiciels » before), "Beta
Updates" (fr « Mises à jour bêta »), "Update Now" (fr « Mettre à jour maintenant »). The pane's and the notices' sentences that
named the pane say Updates or Grassfield since lot 6 ("Open Updates to try again.", "Grassfield checks again later and tells you
when it's ready.", "Updating this computer was not allowed.", "A compatible Grassfield update is expected soon. You'll be told when
it's ready."); this spec's title and its requirement text keep "Software Update" as the module's name. Kept identifiers (R-4.8.3):
the section id `software-update`, `SoftwareUpdatePage.qml`, `SoftwareUpdate` (the shell's service), `software-update.json`.

## macOS reference behavior (described in words; no Apple image committed)
- System Settings > General > Software Update. A first group has two rows, each with its value text and an info button:
  "Automatic updates" (its sheet has switches: check for updates, download, install the system, install apps, install
  security responses) and "Beta updates" (its sheet has a menu: Off, Public Beta, Developer Beta).
- Below it a status area: "Checking for updates…" with a spinner. Then either the system is up to date (the installed version
  shown) or the updates are listed: the system update with its name, a "More Info…" link to its notes, and "Update Now".
  After an update that needs it: "Restart to finish installing" with "Restart Now".
- Pending updates show a red badge on System Settings in the Dock, on the General row and the Software Update row inside
  System Settings, and a count after "System Settings…" in the Apple menu ("1 update"). A notification announces an update
  found in the background.
- With automatic checks off, opening the pane still checks.
- Measures and parity are taken in step 2 on the reference capture `General-Software-Update.png` (macOS 15; no macOS 26 or
  27 capture exists), with the method of the Settings review of 2026-10-26 and the macOS 27 panes' rows,
  groups and type. Visual NOT verified until then.

## Purpose and non-goals
Purpose: show the user, in Grassfield, that a Grassfield release (and Omarchy's) is available, with its notes; let them
start Omarchy's own update; let them choose the stable or beta channel; keep the `[grassfield]` repository working across
Omarchy's own changes.

Non-goals:
- no installation code (the install is `omarchy update`). The only Grassfield code of Software Update that runs as root
  writes pacman's configuration for `[grassfield]` and its trust: `grassfield-channel-helper` (pkexec, owner decision O1)
  and `grassfield-channel-scriptlet` (pacman's scriptlets), ADR-0033 c. (Grassfield Store's own root helper installs apps
  the user picks there: ADR-0037 b.1, which amends ADR-0033);
- no automatic download or install;
- no per-package choice, no rollback button (Omarchy's snapshots are the rollback; the System Snapshots… sheet, below in the pane,
  shows them and starts one once, owner decision Q-130, ADR-0105);
- no App Center (master-prompt §4);
- no publication of anything before the owner's decision (ADR-0033 h).

## Functional requirements
Checker (`grassfield-update-check`, a one-shot child of the shell, ADR-0033 d)
- U1. Runs as the user, never as root.
  - It writes only under `$XDG_CACHE_HOME/grassfield/`: `checkup-db/`, `health-db/` and `checkup.lock`.
  - It returns one JSON object on stdout (at most 256 KiB, `version: 1`). The shell writes it to
    `$XDG_STATE_HOME/grassfield/software-update.json` (0600, atomic, ADR-0020).
  - It holds `flock -n` on `checkup.lock`, and a second run answers `busy`. Under that lock, a `db.lck` left in its own
    database folders is stale and is removed first (Q8).
  - It is stopped after 180 s: SIGTERM, then SIGKILL 5 s later.
  - Every child runs with stdin from `/dev/null`.
- U2. States:
  - `not-set-up`: no `[grassfield]` and no `/etc/pacman.d/grassfield.conf` (never set up, or turned off). The system's
    updates are still checked and listed (Omarchy's release, the other updates), never a Grassfield release: macOS always
    offers its system updates (the integrator's decision of 2026-10-28, ADR-0033 "Step 2 as built");
  - `repair`: the file is there, the `[grassfield]` lines are not; or the lines are there twice, or without their file
    (every pacman command fails then);
  - `blocking`: two `[grassfield]`-only syncs in a row (15 minutes apart) failed while the network works, so every
    `omarchy update` fails (U22); it still lists the system's updates when they can be read without `[grassfield]` (U47);
  - `up-to-date`, `available`;
  - `failed`, with `offline` or `unavailable` and the time of the last success;
  - `update-running`: Omarchy's update lock is held (U4).
  `checking` is the shell's state while the child runs. Every result carries the channel: `stable`, `beta`, or `custom` when
  the primary Server is not `<base>/<channel>/$arch` for the current base.
- U3. Before `checkupdates`, the checker syncs `[grassfield]` alone:
  - its own minimal configuration (`[options]` plus the `Include`, no `DisableSandbox`) and its own `health-db/`;
  - under `fakeroot`, with checkupdates' flag `--disable-sandbox-filesystem` (ADR-0033 a2, Q3, R5).
  A first failure with the network up schedules a second sync 15 minutes later; a second failure in a row is `blocking`. A
  success clears the count.
  `available` lists, from one `checkupdates` run:
  - the Grassfield release (`grassfield-desktop` installed → candidate, pkgver-pkgrel) with its notes;
  - Omarchy's release (`omarchy` or `omarchy-dev`) as `omarchy-update-available` reports it;
  - the number of other package updates.
  Other `grassfield-*` packages are not listed on their own.
- U4. One check at a time. A request while one runs joins it.
  - A request while `omarchy update` holds `$XDG_RUNTIME_DIR/omarchy-update.lock` (tested with `flock -n`, released at
    once) is handed to one waiter. The waiter blocks on `flock -x -w 7200` on that file, releases it at once, then checks.
  - This covers the shim's request, which comes from inside `omarchy update` (ADR-0033 d.5, Q8).
  - The state is `update-running` meanwhile.
  - A waiter whose own answer is `update-running` again (its 2-hour wait ended with the lock held) starts the next one only
    60 s later, never in a loop. A file that still says `update-running` when the shell starts (its waiter ended with the
    session: a reboot or a log out during the update, a crash) is checked at once; the pane checks it when it opens, and
    "Check Now" is never disabled by the stored state alone.
- U5. When the Server differs from the one it last synced, the checker deletes its own `[grassfield]` database files first
  (ADR-0033 c, P7).
- U6. Notes: fetched only for an available Grassfield release; https only (`file` in the container test); at most 64 KiB,
  15 s; signature checked with `gpgv` against `/usr/share/grassfield/pacman-keyring/grassfield.gpg`. The signer is VALIDSIG's argument
  10, the primary key (argument 1 is a signing subkey, Q7). It must be in `grassfield-trusted` and not in
  `grassfield-revoked`; JSON validated (`version` 1, at most 20 releases, `en` required, at most 8000 characters a
  text, UTF-8). The notes of every release newer than the installed one are shown, newest first, `fr` when the session is
  French and present, else `en`. Anything invalid: no notes, "Release notes are not available" (fr « Les notes de version ne
  sont pas disponibles »).

When it runs (shell)
- U7. `updates.automaticCheck` (bool, default true; schema-generated, ADR-0020): 10 min after the session starts, then every
  6 h, skipped while the shell's connectivity says offline or metered, or while the computer runs on its battery at 30 % or
  less (ADR-0050 6: checked again when it is plugged in; a computer with no battery, or whose power is unknown, checks).
  The 6 hours are counted by the date, not by the time the computer was awake: the shell's timer waits 30 min at most and
  compares the date at its end, so a check that came due while the computer slept is made within 30 min of the wake, and a
  clock that was set moves nothing for longer (stability audit ST-C14; `SoftwareUpdateLogic.automaticWait`, `automaticDue`).
- U8. The pane checks when it opens (unless a check finished less than 60 s ago or one is running) and on "Check Now"
  (fr « Vérifier maintenant »), whatever U7 says.
- U9. `omarchy-shell -q omarchy.system-update refresh|clear` (called by `omarchy update`, under its lock) reaches
  Grassfield's shim. The shim only sends the shell a check request, which U4 hands to the waiter. It starts no process
  itself, since a child inheriting Omarchy's lock descriptor would keep the lock. No other IPC verb of the shim is new;
  everything else keeps failing quietly.
- U10. Settings reads `software-update.json` (bounded read) and asks the shell to check over IPC. Without a shell it runs the
  checker itself and keeps the result in memory.

Actions (never in a dev session)
- U11. "Update in Terminal…" (U28, U46: only from the pane's terminal note, chosen by the person) runs exactly
  `omarchy-launch-floating-terminal-with-presentation omarchy-update`, in Omarchy's floating terminal. Update Now never runs it
  (owner decision Q-40, U44): without the step 3 runner (U24: a build before it, or no pkexec) there is no Update Now, and the
  terminal note says why and offers Update in Terminal…. Omarchy asks "Continue with update?" there; the user can cancel.
  While the update lock is held the button is gone and the status says the update runs in the terminal. The pane checks again
  when the lock is released: 5 s after the launch it asks for a check, which finds the lock held and waits for it (U4). While
  `blocking` (U22) neither is offered, since every Omarchy update fails then.
- U12. "Beta versions of Grassfield" (a switch row, Q-40) runs `grassfield-channel-set beta` or `grassfield-channel-set stable`
  as a child process of Settings, with no terminal. The polkit dialog asks for the administrator's password; the row says
  "Waiting for permission…" meanwhile, up to 120 s. A refusal or a cancel shows one written line under the group, the
  Backend's translated reason after it ("Beta updates were not changed: not allowed: the system refused the request"; the
  sentence alone when the Backend gave no reason), with Show Details for the tool's own words (`SystemService.details`, never
  on the pane: UI audit 2026-12-09, section 10.5), and nothing is retried. The shown value is read from `/etc/pacman.d/grassfield.conf` (watched), never stored per user; the
  switch shows the old value until the file changes. Switching installs nothing (O2); the pane then checks.
- U13. "Set Up…" (`not-set-up`) runs `grassfield-channel-set stable`; "Repair…" (`repair`, `custom`) runs
  `grassfield-channel-set repair` (in `custom` it rewrites the file, U15); "Turn Off Grassfield Updates…" (`blocking`, and in the Beta Updates info sheet) runs
  `grassfield-channel-set off`. All work as U12 does.
- U14. After a Grassfield update in this session (GF-083's `updatePending`), the pane shows "Log out to finish updating
  Grassfield" with "Log Out…". When Omarchy's `~/.local/state/omarchy/reboot-required` exists or the running kernel's modules
  are gone, it shows "Restart to finish updating" with "Restart…" instead. Both use the existing session-end path: the pane
  asks first in a sheet, then Settings starts `grassfield-session-end logout|restart` (never in a dev session).

`grassfield-channel-set`, `grassfield-channel-helper`, `grassfield-channel-scriptlet` (ADR-0033 a–c; owner decision O1: polkit)
- U15. `grassfield-channel-set` (the user's command; it refuses to run as root):
  - with no argument it prints the channel (`stable`, `beta`, `off`, `repair`, `custom`);
  - `stable` and `beta` set up or switch: `pkexec grassfield-channel-helper set <channel>`, then the hook link;
  - `repair` runs the helper's `restore` in the `repair` state. In the `custom` state it runs `set <channel>` instead, the
    channel named by the Server's path (`/stable/$arch` or `/beta/$arch`), else `stable`. Then it makes the hook link;
  - `off` runs the helper's `off`, then removes the hook link;
  - `--sudo` before `stable`, `beta`, `repair` or `off` runs the same helper through `/usr/bin/sudo` in the terminal instead of
    polkit: the installation script has just asked for that password (one, not two), and it works over SSH. Not for the hold.
  Exit 0 on success; 1 on a refusal, a cancelled or refused authentication, or a failed step (the message names it).
- U16. Two root programs over one library, `grassfield-channel.sh` (opus security review).
  - `grassfield-channel-helper`, the polkit action's program, accepts exactly `set stable`, `set beta`, `restore` and `off`.
    All are refused while pacman's `db.lck` exists.
  - `grassfield-channel-scriptlet`, run only by `grassfield-desktop`'s install script, accepts exactly `remove` (`pre_remove`)
    and `upgrade` (`post_upgrade`), and does not check `db.lck` (pacman holds it).
  - Neither reads an environment variable. Under `pkexec pacman -R`, whose scriptlets inherit `PKEXEC_UID`, the removal still
    takes the section and the keys away.
  - Layout written: two lines at the end of `pacman.conf`, `[grassfield]` and `Include = /etc/pacman.d/grassfield.conf`. The
    file holds `SigLevel = Required` and the `Server` lines, the primary then the mirrors (ADR-0033 a.1, Q4, Q5).
  - Order of `set`:
    1. validate;
    2. the trust bootstrap when the pinned key's validity in pacman's keyring is not full or ultimate (trust, not presence):
       the shipped key file is checked against the pinned fingerprint, then `pacman-key --add` and `--lsign-key`;
    3. `pacman-key --populate-from /usr/share/grassfield/pacman-keyring --populate grassfield`, so a key newer than the
       pinned one is trusted too (R3);
    4. the file from the packaged template (to `.new`, then a rename);
    5. the two lines if missing (temporary file in `/etc`, rename, mode kept);
    6. fetch `[grassfield]`'s database from the lines just written (pacman's own sync, of that repository alone: a copy of
       `pacman.conf` cut to `[options]` and `[grassfield]`; at most 90 s). A repository pacman's configuration names and that
       has no database makes every `pacman -S` fail, whatever the package: right after an installation nobody could install
       an app. The files already there get the epoch as their time first, so another channel's database is never kept as
       current (P7). A failure is said and does not undo the change: the next check or update fetches it. `restore` does the
       same when the database is missing.
  - `off` and the scriptlet's `remove`: the two lines, then the file, then the synced files, then `pacman-key --delete` of every key
    in `grassfield-trusted` and of the pinned key (ADR-0033 b.8, Q6), skipping any empty fingerprint (an empty pin in
    `repository.conf` or an empty trusted list, as with the keyless keyring of U23).
  - The scriptlet's `upgrade`: when the primary Server is `<previous base>/<channel>/$arch`, it rewrites the file for that channel
    and drops the synced files; otherwise it does nothing (ADR-0033 h.3).
  - A step that fails stops the helper and leaves `pacman.conf` valid: the `[grassfield]` lines are never present without
    their file.
  - It installs no package (`grassfield-keyring` comes as a dependency of `grassfield-desktop`), uses no network but pacman's
    sync of step 6, reads no environment variable and writes nothing in a user's home.
- U17. The hook `pre-refresh-pacman` (linked by `grassfield-channel-set`, owner decision O4) adds the two lines with `sudo tee
  -a` (Omarchy's warm sudo cache) when the file exists and `pacman.conf` has no `[grassfield]` line; otherwise it does
  nothing. It never writes the file.
- U22. `blocking` (owner decision O18), only after two failures in a row (U3):
  - the pane says that Grassfield's repository cannot be used, and offers "Update Without Grassfield" when the system's
    updates could be read without it (U47), with "Turn Off Grassfield Updates…" (U13) beside it; when they could not, it says
    that this stops every system update and offers Turn Off… alone;
  - one notification per episode says the same, and its action opens the pane;
  - nothing is turned off without the user;
  - after "Turn Off…", `omarchy update` works again (ADR-0033 a2, Q1).
- U23. `grassfield-keyring` (ADR-0033 b.2, b.8):
  - its files sit in `/usr/share/grassfield/pacman-keyring/`;
  - its install script populates from there only when `grassfield.gpg` is not empty and `/etc/pacman.d/grassfield.conf`
    exists;
  - its `pre_remove` deletes the keys of its trusted list from pacman's keyring.
  After "Turn Off…", a plain `pacman-key --populate` does not trust a Grassfield key again (R2). After `pacman -Rns
  grassfield-desktop grassfield-keyring …` no `[grassfield]` line and no Grassfield key remain, and pacman works (Q6).
  **Until the owner's key exists (O11, O20) it holds no key** and trusts nothing (R1). Test keys are made per run inside
  test containers, never committed or installed elsewhere.

Badge, menu, notification (step 2)
- U18. The Dock's Settings tile shows the number of available releases (0, 1 or 2: Grassfield, Omarchy), set by the shell as
  that application's own count (ADR-0018: the count of an app that sets one wins over the notification-derived one).
- U19. The Grassfield menu's "Settings…" item shows "1 update" / "2 updates" (fr « 1 mise à jour » / « 2 mises à jour »)
  after its label. In Settings, the General row in the sidebar and the Software Update row show the same badge.
- U20. One notification per newly found version (Grassfield or Omarchy), never repeated for a version already announced
  (`software-update.json` keeps the announced versions): title "Grassfield 1.0.1 is available" (fr « Grassfield 1.0.1 est
  disponible »), a click opens Settings > General > Software Update. No banner for a check the user started.

Pane (step 2; recomposed in Grassfield's form by owner decision Q-40 and the UI audit of 2026-12-09, section 10.5)
- U21. Layout (tokens only, light and dark, keyboard, `qsTr` en and fr; a heading role only for the page's title), top to bottom:
  - what finishes the last update (U14, U29), when one is needed;
  - the status group: the status (U44: one sentence for the U2 state or the run, its detail line, the step a run is at, the
    shared indicator, one primary action, at most one other, Show Details after a failure), the terminal note when only
    Omarchy's terminal can do something (U46), and "Last checked: …" with "Check Now" (U8);
  - "What will change": "Grassfield X.Y.Z" with "Release Notes…" (the notes, U6), "Omarchy X.Y.Z" (the text "Omarchy's
    release notes are on its project page", no link opened by Grassfield), "N other updates" with "Show All…" (the list);
  - "Options", plain switch rows each with the line that says what it does: "Check for updates automatically"
    (`updates.automaticCheck`; "Grassfield tells you when it finds updates. It never downloads or installs anything by
    itself."), "Beta versions of Grassfield" (U12; locked on while a beta version is installed, with the line that says so;
    "Set up Grassfield updates first." while off; hidden in a build that cannot set updates up), and "Grassfield's own
    updates" with "Turn Off Grassfield Updates…" (U13) while they are set up;
  - the hold row (U39).
  No info buttons and no "More Info…" link. The primary action is Turn Off Grassfield Updates… while `blocking` (drawn
  destructive, never as the default), else Update Now when there is something to install and the runner is there, else the
  fix (Set Up…, Repair…); the fix stands beside Update Now as the other action. Up to date, the status's line gives the
  installed versions. Updates that are neither Grassfield's nor Omarchy's count for no badge and no notice (owner decision O3),
  but are never hidden: the sentence is then "System updates are available", they are listed ("Fixes and improvements for the
  rest of the system.") and Update Now installs them. After a check that failed, "Check Now" is the primary action and Update
  Now waits for a check that works (offline it could only ask for a password and fail); what was found stays listed. With
  Grassfield updates off (`not-set-up`), Omarchy's release and the other updates are listed with
  Update Now, Set Up… beside it, and the badge counts Omarchy's release.

Update Now without a terminal (step 3, owner decision SU-M1; ADR-0033 "Step 3")
- U24. "Update Now" starts exactly `/usr/lib/grassfield/grassfield-update-run`, detached, with no argument (Settings'
  `isLaunch`; never in a dev session); its two other forms are `--without-grassfield` (U47) and `--startup-files` (U48). It runs only when the runner, `grassfield-update-helper` and `/usr/bin/pkexec` are
  installed; otherwise U11 applies. The runner (as the user) takes Omarchy's update lock for the whole run, lists the
  migrations already pending (`omarchy-migrate --pending`) and runs `pkexec /usr/lib/grassfield/grassfield-update-helper run
  <op-id> [<migration>...]`: Grassfield's own polkit dialog (`org.grassfield.packages.update-system`, an administrator's
  password every time, never for an inactive or remote session). The helper (root) runs in a transient system service when
  systemd manages the system, so neither closing Settings nor a log out can stop pacman. Its order (ADR-0033 s3.2): the plan
  from a copy of the sync databases, the compatibility check (U27), the steps that need a person (U28), then the cache prune,
  the snapshot (every snapper configuration; none, unconfigured or failed: the update goes on, as Omarchy's does), the checked
  databases made the system's, the Arch keyring, and `pacman -Su --noconfirm --overwrite '/usr/share/omarchy/*'` with
  `OMARCHY_UPDATE_PACMAN=1` (Omarchy's guard hook). Nothing is changed before the snapshot. After the helper, the runner runs
  Omarchy's `omarchy-migrate`, `omarchy-hook post-update` and `omarchy-update-mise` as the user, without a terminal.
- U25. While it runs, the status shows the phase ("Waiting for permission…", "Preparing the update…", "Saving a snapshot of
  this computer…", "Updating the signing keys…", "Downloading updates…", "Installing updates…", "Finishing the update…"),
  "12 of 132 packages, 45%" when a count is known (else "Enter an administrator's password to start the update." while the
  dialog is up, then "You can keep working; the update goes on if you close Settings."), the step in plain words (U44), and
  one value in two shared forms, the ProgressRing beside the sentence and the ProgressBar line under it (0-5 % preparing,
  5-45 % downloading, 45-95 % installing, 95 % finishing, 96 % Omarchy's migrations, 97 % Omarchy's steps for the user;
  turning while nothing is counted). No pacman output is shown on the pane (U44: behind Show Details after a failure). The pane reads the runner's state and the helper's progress every 500 ms while the run
  goes on, and when it opens: closing Settings stops nothing, and opening it again shows the run where it is. A runner that
  ended without its last state (a log out) shows the helper while it runs; a process id reused by another process (another
  start time) is not the run. Update Now is hidden while it runs.
- U26. Before the transaction, the helper refuses with nothing changed: less than 10 GB free on `/` ("This computer needs 10
  GB of free space to update."); on battery below 50 % with no power supply online ("Connect this computer to power to
  update."); another run, or a `db.lck` a process holds ("Another update is running."); a `db.lck` no process holds, left by
  a pacman that stopped mid-way ("An earlier update stopped before it finished.", with Update in Terminal…, where pacman
  says how to clear it); Omarchy's signing key missing (U28, after the compatibility check of U27). A dismissed dialog says
  "The update was cancelled." and "Nothing was changed." (U41); a refused one says "Updating this computer was not
  allowed.". Right before the keyring step and
  again right before `pacman -Su`, the helper re-hashes the system's sync databases against the checked copies (sha256):
  another `pacman -Sy` that replaced them after the swap ends the run with exit 9, nothing installed (`synced`), and the pane
  says "Another update is running." (the runner's `busy`): the transaction never installs a plan that was not checked.
  - To read them, the helper downloads the new `grassfield-desktop` (U27) and `omarchy` (U28) alone, their dependencies left
    aside (`-Sw --nodeps --nodeps`; signature and file checked as always): pacman otherwise asks what installing that package
    alone would break, and Grassfield's compositor, Store and login themes need the desktop of exactly their own version, so
    every new Grassfield was refused there. The transaction's plan keeps every dependency check. The published betas up to
    1.0.0-rc15 have a helper without this: `grassfield-desktop` therefore also `provides` each version published before it,
    which that helper's step accepts, and `conflicts` with an older compositor, Store or login themes, so that a partial
    upgrade stays refused (`packaging/arch/PKGBUILD`, `tests/shell/update_own_release.sh`).
  - With nothing to install, the checked databases still take the place of the system's when they differ or one is missing
    (under pacman's lock, as `pacman -Sy` would leave them; no installed package is behind them): an app can then be
    installed, by the Store or a terminal. "Update, then install" was no way out before.
- U27. Compatibility (ADR-0033 s3.4). grassfield-desktop records the toolkit it was built with
  (`/usr/share/grassfield/BUILD-DEPS`: `qt6-base`, `quickshell`, `hyprland`, `aquamarine`, `kcoreaddons`). When the plan
  changes grassfield-desktop or one of them, every one installed after the transaction must match the record of the
  grassfield-desktop installed after it (the plan's, so a matching Grassfield build joins the same transaction): Qt, Hyprland,
  aquamarine and KF6 by major.minor, Quickshell by its whole version. A missing record fails closed. Otherwise nothing changes
  and the pane says "This update needs a newer version of Grassfield, which isn't available yet." and "Grassfield checks
  again later and tells you when it's ready.", with no technical step.
  A patch release of Hyprland (0.57.2 to 0.57.3) passes: holding every update of the computer, security fixes included, until Grassfield
  is rebuilt would cost more than what is lost, the title bars, which one click brings back. The way out, whoever ran the update
  (Updates, `omarchy update`, pacman; audit of 2026-12-25, A3-33):
  1. While the session goes on, the windows keep their title bars (the Hyprland that runs is the old one). When pacman's database has
     settled (U31's watch), the shell asks `grassfield-compositor-rebuild --status`. When no extension is built for the Hyprland now installed,
     a notice says it once per version: "Keep your window title bars", "Hyprland v0.57.3 was installed, and Grassfield's extension is not built
     for it yet. Click to build it now: a few minutes, in the background. Otherwise windows have no title bar after you log out.". With Settings >
     Windows > Rebuild the compositor extension on, the build starts by itself.
  2. After a login without it, the notice names the cause and builds it on a click; it is loaded into the session at once, with no log out. It
     also says how to close and minimize meanwhile (Super+W, Super+M: they need no title bar). The shell waits 3 s for the tool, then shows a
     plain notice; an answer that comes later replaces it.
     When the extension is built for this Hyprland and was left out because the compositor crashed in it (`--status` adds `reason=crashed`;
     `docs/specs/security.md`, "A compositor that crashes"), the notice is "Window extension turned off" and a click loads it into the session;
     the result says "Window extension turned on".
  3. The build has all it needs: hyprwayland-scanner and wayland-protocols come with grassfield-compositor, the compiler with Omarchy. When it
     fails all the same, the notice opens Settings > Windows, which installs the tools and tries again; no command to type.
- U28. What needs a person (ADR-0033 s3.6, the prompt table): a pending migration that names `pkexec`, `su`, `run0`, `doas`,
  `gum`, `/dev/tty` or a `sudo` by its path, or an Omarchy command that does; a pending migration that needs root (it names
  `sudo`, or a command that does, or Omarchy's `requires-sudo` header) when U32's conditions do not hold (the command files of `usr/bin/omarchy-*` and
  `usr/share/omarchy/bin/`, Omarchy 4.x's layout); a pending migration the scan cannot read (not a regular file, no command
  file to read, a new package with no migration, a migration or file name outside the scan's forms, more than 64 pending,
  a name the helper refuses); Omarchy's key missing; a package conflict or files no
  package owns (pacman stops before changing a package; a conflict pacman finds while it plans, too, Q-40). The scans read code:
  a line that is only a comment does not count (`GU_CODE_ONLY`; the first line's `#!`, Omarchy's `requires-sudo` header, a line
  after a backslash, a line with a `$(` and a comment behind code do). The update stops with nothing installed and the pane's terminal note (U46) says "This update
  runs in Omarchy's terminal." with why, and "Update in Terminal…" (U11's command). A migration that fails anyway leaves
  the update installed and says "Some of Omarchy's last steps need its terminal." with "Finish in Terminal…"
  (`omarchy-launch-floating-terminal-with-presentation omarchy-migrate`). When apps from the AUR are installed, the end says
  "Apps from the AUR are updated in Omarchy's terminal." with "Update in Terminal…". Orphans are kept (Omarchy's own
  non-interactive answer); firmware and Omarchy's channel are never touched.
- U29. The end (U14's rule, plus the run's own answer): a kernel update, Hyprland, a toolkit package of U27, Omarchy's
  `reboot-required` or a `restart-*-required` marker ask for a restart; grassfield-desktop alone asks for a log out. When the
  run ends while the window watches it, a sheet asks once: "Restart your computer to finish updating" with "Restart Later" and
  "Restart" (or "Log out to finish updating Grassfield" with "Log Out Later" and "Log Out"); Later keeps the pane's row.
  Nothing restarts by itself. When the update could not prepare the startup files (Omarchy's initramfs check), the status says
  so and offers no restart (U48). While a run goes on, the pane's Restart… and Log Out… wait for
  its end (step 4).
- U39. The update hold (ADR-0041 step 2a, SQ-3 option A, owner decision of 2026-11-08). `grassfield-desktop` depends on
  `grassfield-hold`: `depends` only, `quickshell=<the version BUILD-DEPS records, without its pkgrel>`, `qt6-base>=<major.minor>`
  and `qt6-base<<the next minor>` (`packaging/arch/hold-bounds.sh` computes them from BUILD-DEPS at build time, never typed; never
  `hyprland`, never `kcoreaddons`). pacman then refuses, on every path (a system upgrade in a terminal, Omarchy's update, Update
  Now), a transaction that moves either past them, unless the plan carries the `grassfield-desktop` built for the new toolkit.
  `grassfield-unhold` is its empty twin (`provides` and `conflicts` `grassfield-hold`, no `depends`). In Settings > Software Update
  a row "System updates Grassfield hasn't tested" shows the state `grassfield-channel-set hold-state` prints (read-only: `held`,
  `allowed`, `allowed-moved`, `none`; `none` hides the row; no answer in time keeps the last one and is asked once more): held, "Allow…" runs `grassfield-channel-set
  unhold`; allowed, "Hold Again" runs `grassfield-channel-set hold`; allowed-moved (the installed Qt or Quickshell is no longer what
  the installed Grassfield was built for, the same comparison as U27 on the build's own BUILD-DEPS), "Hold Again" is disabled and
  the row says "Your system already moved past the versions this Grassfield was built for. Holding comes back with the next
  Grassfield update." (the next build carries a hold whose bounds match). Both verbs run `grassfield-hold-helper hold|unhold`
  through its own polkit action `org.grassfield.packages.hold` (an administrator's password every time, never kept: it is a
  package transaction, SU-M1), one pacman transaction each: `pacman -S --noconfirm --ask 4 --needed --asdeps
  grassfield/<package>=<version>` (`--ask 4` answers the conflict question, so the only conflict allowed is the twin, checked
  before; the repository is named so no other one can supply the package; the version is the one read, so a database changed in
  between is not installed; `--asdeps` so `pacman -Rns grassfield-desktop` takes the pair with it), after these refusals with
  nothing changed: no `[grassfield]` section, the package not in the synced list, a conflict other than the twin (declared by
  the package or by an installed one), a plan (`pacman -S --print`) that is more than that one package (a hold the toolkit no
  longer satisfies would make pacman fetch other versions), and `db.lck`; afterwards the installed set must differ by the twin
  and nothing else, or the helper says so loudly. With the twin installed, U27 does not compare `qt6-base` and `quickshell`
  (the other three keep their comparison), so Update Now installs what pacman now lets through. The helper's other message: "pacman could not install <package>". The pane checks
  again after either. The wait is bounded (owner decision of 2026-11-08, R7-INS-03): the target for publishing a rebuild after an Omarchy move the hold
  refuses is 7 days. The clock, `holdRefusedAt` (ms) in the shell's own `software-update.json` (never in /etc, nothing root writes), starts
  at the FIRST refused update of the current toolkit move (a run that ends in exit 6; a later refusal does not move it) and is cleared
  when an update goes through (a run that installs or finds nothing to do: the hold is satisfied again by the new build, or the user
  allowed and the next run installed). Within the 7 days the refused-update sentence, in the pane and in the shell's notice, says "A
  compatible Grassfield update is expected soon. You'll be told when it's ready." with "Allow…" only in the hold's own
  row; from the 7th day on (exactly 7 days counts) it says "It's taking longer than expected. You can allow system updates Grassfield
  hasn't tested." and the pane's sentence carries "Allow…" itself (the notice's text sends the person to Updates). No record, or
  an unreadable one, is within the 7 days.
  A system update the hold refuses: the update helper reads pacman's refusal (an error that names
  `grassfield-hold` as the package requiring the broken dependency) and exits 6 (`incompatible grassfield-hold`, the U27 path)
  instead of 8, so the pane says "This update needs a newer version of Grassfield, which isn't available yet." with the sentences of the 7-day rule
  below; Update Now's end notice says the same. On Omarchy's update in a terminal pacman's own error names `grassfield-hold` and the bound. The
  daily watch job of grassfield-packages (ADR-0033 f) starts the rebuild that ends the refusal.
- U31. A toolkit replaced under the running session (ADR-0041 step 2b). Every check, in every state, lists the toolkit as
  installed (`toolkit`): each package of U27's record (`qt6-base`, `quickshell`, `hyprland`, `aquamarine`, `kcoreaddons`)
  pacman names, with its version, the time pacman installed it (`/var/lib/pacman/local/<name>-<version>/desc`,
  `%INSTALLDATE%`), the version this Grassfield was built with (`/usr/share/grassfield/BUILD-DEPS`) and whether it moved
  away from that record by U27's rule (`null` without a record, `true` when the record does not name it). A package
  installed at or after the session started (Hyprland's start, read from `HYPRLAND_INSTANCE_SIGNATURE`, so the same after a
  crash and restart of the shell; dated by U50 on the clock as it is now; a time that cannot be read counts as this session),
  whatever the record says, means the
  session runs on a file that was replaced under it: the shell posts "Log out to finish updating" once per session ("Some
  updates finish when you log out. Log out and back in to use them.", opening Software Update; no package name in a
  sentence, the journal names them) and writes U14's pending log out with its reason, so the pane shows "Log out to finish
  updating Grassfield" with "Log Out…" and the subtitle "Some of the update is used only after you log in again."; the
  log out stays due until the session ends, through a restart of the shell (re-read from the file). A package installed
  before the session started is what the session already runs on, and asks for nothing. Where the check comes from: the
  scheduled checks (U7), the check `omarchy update` asks for at its end (U9), Update Now's own, and `grassfield-pacman-watch`:
  a user path unit watches `/var/lib/pacman/local` (it changes at every transaction, readable by every user) and starts a
  oneshot service that waits 5 s for the transaction's burst to settle and asks the shell for a check (origin `system`,
  announced as a scheduled check is), so a `pacman -Syu` typed in a terminal is seen within seconds of its end. The shell's
  reloads of the session configuration (a display trial, the input files) wait while pacman holds its database lock
  (`/var/lib/pacman/db.lck`), at most 10 s, so a trial never reloads a half-written tree.
- U30. A failure before any change says "The update could not be installed. Nothing was changed." (offline, a mirror, a
  download, a plan pacman refuses or that cannot be read), with the sentence of its kind (U44); once the checked sync
  databases became the system's, it says "The update could not be installed." instead (and the terminal answer of U28 says
  "The updates were not installed."); one during the transaction "The update stopped before it finished.", and names the
  snapshot only when one was taken. Update Now stays available to try again after every outcome. What the package manager
  itself refused (`plan`, `config`, `pacman`) is not blamed on the connection and offers "Update in Terminal…", where its own
  words show.
- U47. Grassfield's server down holds back neither Omarchy's release nor a security fix.
  - The checker's `blocking` answer reads the system with a copy of `pacman.conf` less its `[grassfield]` section, as
    checkupdates does (its own databases, `fakeroot`), and lists what it finds (`systemListed`).
  - "Update Without Grassfield" runs `grassfield-update-run --without-grassfield`, the helper's `run-without-grassfield`: the
    same run, password, plan, checks and transaction, with pacman reading that copy instead. Grassfield's packages stay as they
    are, and U27 compares with their record. Offered while `blocking`, and after an Update Now that found only that server gone
    (`reason grassfield`: the copy's sync failed, then worked without it): "Only Grassfield's own server could not be reached.
    The rest can be installed without it."
  - Nothing is turned off: the next run uses the repository again.
- U48. Startup files the update could not prepare are the gravest end of all: the computer may not start again.
  - The status itself says it: "Don't restart this computer yet" with the warning symbol, Show Details, and "Try Again", which
    runs `grassfield-update-run --startup-files` (the helper's `startup-files`: Omarchy's `omarchy-boot-rebuild` when it is
    root's alone and Omarchy manages the boot loader (`omarchy-boot-backend --managed`), else `limine-mkinitcpio`, else
    `mkinitcpio -P`; no package changes). It ends in "Restart to finish updating", only when mkinitcpio said that it made an image
    and none failed, or in the same sentence.
  - It is said until the files are ready or the computer restarts, through a log out and through a later run that installs
    nothing (the helper's end of the newest run, `/run/grassfield-update/last`).
  - Meanwhile the shell's confirmations of Restart and Shut Down say so and do not count down (`Popups.confirm`).
- U49. An end that was dealt with another way is not said any more: a later check that worked and found nothing left (every
  end but an installed update's and U48's); the lock an earlier pacman had left, gone; Omarchy's pending migrations at zero
  (`grassfield-migrate-notify --pending`, asked when the pane opens, when a check ends and when the window comes back to the
  front); the apps from the AUR after an update in Omarchy's terminal (`software-update-settled` beside the run's state names
  that run).
- U50. A clock that is or was wrong is named, and nothing else is concluded from it (usage audit of 24 December, A12-07: a dead clock
  battery without a network, a clock left on local time by another system).
  - The checker dates the session's start by how long ago its compositor started (`/proc/<pid>/stat` against the time since the
    computer started, the pid from Hyprland's own `hyprland.lock`), on the clock the answer is made with, and gives it with the
    instance signature it belongs to (`toolkit.session`). U31 compares the packages' dates with that time, never with a clock that
    was corrected since; another session's reading, or none, leaves the time of the signature. The announcement keeps the signature's
    time as the session's id: it never moves.
  - A package dated more than 10 minutes later than the clock (`ahead`) was dated by another clock: nothing was replaced, nothing
    is recorded as asked for.
  - Servers that fail while the clock is more than a day before the build of the checker itself (its file's date, which is its
    package's) are `failed` with `error` `clock`, asked again 15 minutes later, never counted towards `blocking`; without a network it is
    `offline`. The pane says "The date of this computer is wrong. No secure connection works without the right date." with "Set the
    Date…" (Date & Time) in the place of Check Now; the shell posts "The date of this computer is wrong" once per session, which opens the
    same pane.
  - A last check dated later than now holds back neither the automatic check nor the pane's.
- U41. Update Now never waits without end (rc11 field report: "it spins but nothing happens"). Each wait has a bound, and
  each bound ends in a sentence with a next step; the run's state (`result`, `step`) and its log say which step stalled.
  Nothing installed and the order of the steps are unchanged; the run keeps Omarchy's update lock throughout.
  - The password request (the runner): 300 s (`AUTH_SECONDS`), long enough to notice the sheet, type a password and retry
    a wrong one. While pkexec still runs as the user and the helper made no file of the operation, nobody has answered;
    past the bound the runner stops pkexec (polkit withdraws the request) and the run is `noauth`: "No one answered the
    password request." / "Nothing was changed. Try Update Now again, or update in Omarchy's terminal." with "Update in
    Terminal…". pkexec's "No authentication agent found" (exit 127) is `noagent`: "The password request could not be
    shown." / "Nothing was changed. Log out and back in, then try Update Now again, or update in Omarchy's terminal." with
    "Update in Terminal…"; another 127 stays `denied`; 126 is `cancelled` (U26). Once pkexec runs as root (polkit said
    yes) or the helper's files appear, the runner's phase is `installing` (with `phaseAt`, when each phase began) and it
    waits for the helper, whose steps are bounded below. `omarchy-migrate --pending` and `pacman -Qqem` get 60 s each.
  - The helper's downloads, each a pacman of its own (R12 re-review of c8afad5a): the copy's `-Sy`, the downloads read for
    the checks, and before each pacman of the transaction (the keyring's `-S` and `-Su`) a download-only run of the same
    plan, `--downloadonly` added to the transaction's own targets, flags, databases and configuration. libalpm resolves
    it the same way (`--needed` and `IgnorePkg` included), fetches and checks the files (keyring and integrity), then
    returns from the commit before any hook, scriptlet or package change; it takes `db.lck` as the transaction does.
    Each is watched by a no-progress watchdog, never a wall clock, so a slow download is never cut, and it may be
    stopped at any point (nothing it does changes the system).
    No line from pacman and no byte written under its cache folders or the operation's databases for 600 s (libalpm's
    own limit ends a dead transfer after 10 s below 1 byte/s; this covers `DisableDownloadTimeout`, a key or name lookup
    that never returns): SIGINT (pacman's own interruption, which unlocks), then SIGTERM and SIGKILL 60 s apart; its
    `db.lck`, when no process holds it, is removed (nothing was changed); exit 8 `stalled download`, the run `stalled`
    with step `download`: "The download stopped making progress." / "Nothing was changed. Check that this computer is
    online, then try Update Now again." ("The updates were not installed. …" once the checked databases became the
    system's). `pacman-key --list-keys` gets 120 s (exit 8 `stalled prepare`: "The update stopped responding while it
    was getting ready." / "Nothing was changed. Try Update Now again."); `paccache` 300 s and each `snapper` call 600 s,
    after which the update goes on as after their failure. pacman's "unable to lock database" (another pacman took
    `db.lck` after the check) is exit 3, "Another update is running.", as a held `db.lck` already was (U26).
  - The transaction (the keyring's `-S` and `-Su`, from the cache the download-only run filled, each preceded again by
    the check of the sync databases): never signalled by anything of the run (a cut transaction breaks the system, and a
    pre-transaction hook may already have removed the boot images), no line buffering or preload of any kind, and no wall
    clock on the helper's unit for the same reason. Its keyring and integrity checks run again there, unwatched. Should
    its plan differ from the one just downloaded (a database changed in between), pacman downloads what is missing
    itself, unwatched: accepted, the check before it makes this rare. A transaction silent for 1800 s is written to
    `/run/grassfield-update/<op>.stalled` (`transaction`), removed when pacman prints again; meanwhile the pane says "The
    update is taking much longer than expected." / "It is still installing. Keep this computer on and connected to power,
    and don't restart it until the update ends.", with no bar, no Update Now and no Restart….
  - The pane's own bounds, for what neither program can say: a runner that wrote no state 10 s after Update Now never
    started ("The update could not start." / "Nothing was changed. Try Update Now again, or update in Omarchy's
    terminal.", "Update in Terminal…"); a runner that ended without its last state while no helper runs ended without
    saying how ("The update ended without saying how it went." / "Check for updates to see what is left to install.");
    a runner alive past the bound of its own phase is stuck: `authorizing` 360 s with no helper ("The password request is
    not responding." / "Nothing was changed. Log out and back in, then try Update Now again."), `installing` 180 s with
    no helper ("The update is not responding." / "It may still start in the background. Log out and back in, then check
    for updates before you try again.": polkit said yes, so the helper's root unit may still start, and nothing is said
    to be unchanged); `configuring` 2400 s, the sum of Omarchy's steps' limits
    and a margin ("Omarchy's last steps are not responding." / "The updates are installed. Log out and back in to
    finish."). A stuck run is still read: its end replaces the sentence. While the helper runs, only its own watchdogs
    decide. The pane never stops a process.
  - An `update-running` answer is only as good as Omarchy's lock behind it (a flock: its holder's end releases it). While
    the answer says so, the pane reads every 5 s whether a live process holds the lock, from `/proc/locks` without taking
    it (`Backend.updateLockHeld`); when none does, the answer is stale: no spinner, Update Now available, "The update has
    ended" (true wherever it ran: here or in Omarchy's terminal) / "Check for updates to see what is left to install.", and one check for that answer.
  - A power cut leaves no stale state: the runtime folder, `/run/grassfield-update` and the flocks go with it; only
    pacman's `db.lck` stays, which U26 already says ("An earlier update stopped before it finished.").
- U32. One password (owner decision SU-M2, ADR-0033 "Step 5"). When the migrations this update adds need root and nothing
  that needs a person, the update goes on. After its transaction, the helper runs those migrations (by name, the loop of
  `omarchy-migrate`) as the person, without a terminal and without a second password: each `sudo` command runs as root in its
  own transient system unit. polkit grants that only to the migrations' unit, `grassfield-update-migrate.service`, which
  runs under a group of its own (`grassfield-update`, no member) so that none of the person's other processes can reach
  into it.
  - Conditions: systemd; a person (uid 1000 or more) who is an administrator (`wheel`); no migration from before the update
    pending; the unit's group without a member or a password; Omarchy's migrations and commands folders and the sudo root's
    alone; the Omarchy version being installed one of the releases of Grassfield's reviewed list, and every migration of
    the run (every one runs in the unit) listed for that version with its closure: the migration, what it sources or runs
    under `/usr/share/omarchy` and the `omarchy-*` commands it names, transitively, all hashed into the line's sum
    (`packaging/pacman/omarchy-migrations.allow`, installed as `/usr/share/grassfield/update/omarchy-migrations.allow`,
    root's alone; generated by `scripts/dev/omarchy-migrations-allow.py` from each supported Omarchy release, the trees of
    the drift review, and reviewed with it; a migration that reaches an excluded file, a source it cannot resolve, or that
    relies on its working folder is excluded; `tests/shell/omarchy_migrations_allow.sh` fails while a supported release is
    not listed whole; a migration a reviewer holds back, `HELD`, is excluded whatever the scan says; rc7 audit R7-SEC-01 and its
    security reviews): this list is the guarantee, so a release not reviewed,
    a changed byte in a migration or in anything it reaches, or a missing list takes U28's terminal; the closure is hashed
    again in the installed tree (each file root's alone, the same Omarchy version) just before the migrations run; and a trial
    `sudo true` through the channel before any change. Otherwise U28's terminal, with nothing changed. Defence in depth
    only, never the guarantee (no word list names every way a program reads code from the home folder): U28's scan also
    refuses the unit to a run with a migration that names `omarchy-hook` (it runs `~/.config/omarchy/hooks`), `python`,
    `git`, `npm`, `npx` or `mise`, or sources or runs a script of the home folder, or an Omarchy command that does; the
    generator excludes from the list, beyond that, the migrations that reach other interpreters and package builders,
    login, interactive or `-c` shells, `eval`, input or code under a home path, the XDG folders or `/home/`; and the unit
    works from `/` (not the person's home: a `json.py` there would be imported by `python3 -c`) with `PYTHONNOUSERSITE=1`,
    `PYTHONSAFEPATH=1` and `GIT_CONFIG_GLOBAL=/dev/null`.
  - The migrations' `sudo` accepts `-n`, `-H`, `-u root`, `-v`, `-k`, `-K`, `-l`, `--` and refuses every other option or
    target, and any command that is not root's alone (it and its folders). Each root command runs from `/`, never the
    caller's folder (rc7 audit R7-SEC-01). The unit has no namespace of its own. A
    migration
    it refuses, or whose command fails, stays pending ("Some of Omarchy's last steps need its terminal.", Finish in
    Terminal…).
- U33. The end of a run the shell saw going on (step 4) is one notice whose click opens Settings > General > Software
  Update: "Restart to finish updating", "Log out to finish updating", "Some of Omarchy's last steps need its terminal",
  "Updates installed" (with "Apps from the AUR are updated in Omarchy's terminal." when some wait for it, as the pane says),
  "Don't restart this computer yet", "This update needs a newer version of Grassfield", "This update needs Omarchy's
  terminal", "The update stopped before it finished" or "The update could not be installed", each with one line saying
  what to do. What finishes the update comes first: a restart, then a log out, then the migrations, then the AUR's apps
  (the pane lists every one). A restart or a log out is not posted when Settings' window is in front, since its sheet of
  U29 asks it; every other end is (the pane may show another section, and About This Computer has no pane). Nothing for a
  run that installed nothing (up to date), a dialog cancelled or refused, or a run that had already ended when the shell
  started. GF-083's "Log out to finish updating" waits while a run goes on and is never posted after the run's restart or
  log out (a restart covers the log out, ADR-0033 s3.7); a run still going on after an hour no longer holds it, and the
  next run holds it again. The run's restart or log out also covers U31's "Log out to finish updating" for a toolkit
  replaced under the session: a later check in the same session does not post it (one update, one notice); the pane's row
  stays. The shell
  watches the runner's state in its runtime folder (made 0700 first, as the runner makes it); a dev session watches its own
  folder (ADR-0019 `UPDATE_RUN_DIR`).
- U34. Staged rollout (ADR-0050): a machine syncs `[grassfield]` from one of 20 cohort paths
  (`<base>/<channel>/cohort/<NN>/$arch`, then the plain lines), chosen from a wariness root draws once and keeps in
  `/var/lib/grassfield/rollout-wariness`. Only `grassfield-desktop`'s `post_upgrade` enrolls, and only when the verified
  database lists the marker `grassfield-rollout 1`; a listing without it gives the plain form, as before; no listing, or a
  file an administrator changed, changes nothing. The synced `[grassfield]` files are never deleted inside the transaction
  (GF-045: `yay -Sua` later in `omarchy update`); their time goes to the epoch when they must be downloaded again. Set Up…, Beta Updates and Repair…
  write the plain form (the next Grassfield upgrade enrolls again). `grassfield-channel-set` and Grassfield Store read the
  cohort form as its channel.
- U35. With the marker, the checker reads the signed `grassfield-rollout.json` (strict schema, freshness, anti-replay;
  ADR-0050 3). A newer release still being released gradually shows a row "Grassfield 1.0.1 is being released gradually."
  with "It will be offered to this computer soon." (fr « Grassfield 1.0.1 est en cours de déploiement progressif. » /
  « Elle sera bientôt proposée sur cet ordinateur. »), with no button: Update Now installs only what the database offers.
- U36. A Grassfield release the descriptor marks as a security release says "Important security update. Installed: …" in
  its row and is announced as "Important security update" (once per version, whatever a later descriptor says); one not
  yet in the database reads "Grassfield 1.0.2 is an important security update."
- U37. An installed release the descriptor withdraws, while nothing newer is offered: the status headline is
  "Grassfield 1.0.1 has been withdrawn" (never "This computer is up to date" above it) and the row under it says "A corrected
  version is on its way." / "It will be offered to this computer as soon as it's ready." A paused release shows nothing.
- U38. A descriptor that is missing, invalid, unsigned, stale or expired removes the explanation only: the database
  decides what is offered, and the check succeeds as before.

What's New (cahier des charges section 6.11; lot 6 of ADR-0068)
- U40. After an update, the first time the shell runs the new version it presents that release's signed notes once, in a
  window on the main display, as a simple alert in the one alert form (`AlertFrame`, `AlertButtons`; docs/design-system.md
  12.10 and 12.17; UI audit 2026-12-09, 5.8): the sparkle symbol (the subject's, as every alert; the Grassfield mark keeps its few places, ADR-0040 IQ-B1 B), the bold title "What's New", "Grassfield 1.0.1", three new
  things and "Continue" (fr « Quoi de neuf », « Grassfield 1.0.1 », « Continuer »). It enters as every alert, from
  `motion.alertFrom` while it fades in (a fade within `motion.reducedMax` under Reduce Motion), and leaves by a fade; it does not
  sprout (R-7.2: nothing on screen started it). Absent or invalid notes: no window.
  - The notes are the checker's (U6): verified while the release was offered, they are the `grassfield.notes` entry whose
    version is the one offered, in the last successful answer of `software-update.json` (`SoftwareUpdateLogic.lastSuccess`).
    That answer goes once the release is installed, so the shell keeps the entry in `whats-new.json` (its state folder, 0600,
    `{version: 1, seen, pending}`, read strictly: a stored entry that is not a valid release, with an `en` text of at most
    8000 characters counted in code points, as the checker counts them, is no entry). An answer that offers no Grassfield
    release keeps it; an answer that offers one replaces it with that release's notes, or with nothing when they are absent
    or invalid. The shell verifies no signature itself and the checker is not changed (R12). The trust of the signature ends
    at the state folder: any program of the user can write `whats-new.json`, so every text read from it or from the answer
    goes again through the checker's filter (control characters but the line feed, the bidirectional formatting characters,
    and the Arabic letter mark the checker leaves) and is only ever shown as plain text.
  - It shows when the version running (`VERSION`, as people read it: `1.0.1`, `1.0.0-rc10`) is the kept release's and was not
    presented yet, once the session is unlocked, no polkit or secret sheet may hold the keyboard (`SessionState.authorizing`,
    `securityKeyboard`: its window's layer takes the keyboard, and the rest of a password would reach it), and the session has
    settled (2 s after the shell starts, the lock goes or the sheet goes); never over the lock or a sheet. A rebuild of the running version (a new pkgrel) is not a new version: no window.
  - The three new things are the first three lines of the notes that say something, without a list mark (`-`, `*`, `•`, `1.`),
    each shown whole, wrapped (a line past 400 characters is cut at a word: code points, never half a pair); fewer lines, fewer things.
    When the notes have more, **Show All** (beside Continue, reached with Tab) lists every line in place and goes away; a list
    taller than half the display scrolls (the wheel, the arrows). A release's own notes keep each of these three lines to 80
    characters, in English and in French, from 1.0.0-rc16 on (`tests/ci/release_notes.py`): they read at a glance. French when the session is
    French and the release has it, else English.
  - The window: a Highland Mist panel (class panel, the alert's shadow, `radius.panel`, `panel.dialogWidth` wide) centred on
    an overlay layer that holds the keyboard while it shows; each new thing follows a short horizon line (`accentLine`,
    `window.activeLineHeight`). Continue, Return, Enter, Space on Continue, Esc and a click outside the panel all continue;
    Continue has the keyboard when it opens, its ring shows after a key only. The keyboard goes back to the window that had
    it. A screen reader reads a dialog named "What's New", described by the version, a list "New in this version" of the new
    things, and the button.
  - Motion: it opens with the sprout (R-7.2: from `motion.sproutFrom`, past its size by `motion.sproutOvershoot`, settling
    over `motion.sproutDuration` on `motion.curveSprout`) while it fades in (`motion.normal`, enter curve); it leaves with a
    fade (`motion.fast`, exit curve). Reduce Motion: no growth, fades of at most `motion.reducedMax` (R-7.3). The panel's own
    fade is the way out only: on the way in it would fade over the alert's (VQ-063). The blur is the alert's box as it is drawn.
  - Continue records the version as presented (`seen`) and drops the kept notes: it never shows again for that version.
  - No IPC function: the window adds nothing to the shell's IPC surface (docs/specs/security.md "IPC surface"); the journal
    says `whats-new: presenting <version>` and `whats-new: <version> presented`.
  - Code: `shell/whatsnew/` (`WhatsNewLogic.js`, `WhatsNew.qml`, `WhatsNewWindow.qml`, `WhatsNewPanel.qml`); tests
    `tests/unit/tst_whatsnew.qml`, the sprout's `tests/unit/tst_sprout.qml`. Not verified: the window on a compositor (no
    nested pass).

The run told in the pane (owner decision Q-40, 10 December: a Grassfield interface drives the steps, progress and errors in
place of Omarchy's terminal; R12 review: the helper and the runner changed)
- U44. The status (`apps/settings/qml/UpdateStatus.qml`) says where things stand in the voice of the shared state form
  (`docs/design-system.md` section 12.20): one sentence in sentence case, 13/600, its detail line, and while a run goes
  on the step it is at in plain words: preparing "Checking what will change, and that it works with this version of
  Grassfield."; the snapshot "If something goes wrong, this computer can start from the snapshot."; the keys "The keys that
  check where packages come from are brought up to date first."; finishing "Running the last steps, such as preparing the
  startup files."; Omarchy's migrations (the helper's `migrating`) "Running Omarchy's steps for this update."; Omarchy's
  steps for the user (the runner's `step`): "Running Omarchy's steps for your account." (`migrate`), "Running the steps you
  added to Omarchy's updates." (`hook`), "Updating your development tools." (`tools`). Its indicator: the ProgressRing while a
  run goes on, the Spinner while a check runs, else a symbol (`checkmark`, `arrow-down-circle`, `exclamationmark-triangle`,
  `wrench`, `info`); the sentence always says what the symbol shows. Update Now never opens a terminal. Every failure is a
  written sentence of the pane, by kind, never a program's words: the helper names the kind of a failure with one token
  (`reason`, the runner copies it into its state) and the pane says:
  - `servers` "The package servers could not be reached. Check that this computer is online, then try again.";
  - `dependencies` "Some updates need packages the servers don't offer yet. This usually sorts itself out within a day; try
    again later.";
  - `plan` "The package manager could not work out this update. Try again later.";
  - `download` "A package could not be downloaded. Check that this computer is online, then try again.";
  - `signature` "A package could not be verified, so nothing was installed from it. Try again later.";
  - `keyring` "The keys that verify packages could not be updated. Try again later.";
  - `space` "There isn't enough free space for the packages. Free some space, then try again.";
  - `config` "The system's package settings could not be read.";
  - `stopped` "The update was stopped before it changed anything. You can try again.";
  - `pacman`, none or an older runner's state: "Check that this computer is online, then try Update Now again.".
  The helper reads the kinds from pacman's English lines (LC_ALL=C), as it reads the conflict lines: a signature or key
  ("invalid or corrupted package", "is unknown trust", "signature from … is invalid", "could not be looked up remotely",
  "required key missing from keyring") before the free space ("not enough free disk space", "too full: ") before a download
  ("failed retrieving file", "failed to retrieve some files"); a plan refused with "could not satisfy dependencies" or "unable to
  satisfy dependency" is `dependencies`. After a failed run, Show Details reveals the programs' own text, as they wrote it, in
  the monospace face, selectable: the end of the helper's log (`/run/grassfield-update/<op>.log`) then of the runner's
  (`software-update-run.log`), at most `softwareUpdate.detailsMaxChars` characters each, from a line's start, control
  characters dropped (`SoftwareUpdateLogic.logTail`; read only when the details open; a log past Backend.readText's 4 MiB is
  read from its start). After a failed check, Show Details holds the checker's message (the journal has it too).
- U45. Cancel. While the helper prepares (its progress says `checking`: the password was given, nothing has changed), the
  status offers Cancel beside nothing else. Cancel writes an empty file, `$XDG_RUNTIME_DIR/grassfield/software-update-cancel.<op>`
  (Backend.writeText; never in a dev session), and the button reads "Cancelling…", disabled, with the step "Stopping before
  anything changes…". The helper looks for that file at the fixed points of its plan (after the preconditions, after the
  copy's sync, after the plan, after the compatibility check, and last right before the snapshot) and, finding it, ends the
  run with nothing changed (exit 8, `cancelled`); the runner then concludes `cancelled`, and the pane says nothing more (as for
  a dismissed dialog) and offers Update Now again. A run already past the last point goes on to its end, and the step says
  "It was too late to cancel: the update had started changing this computer, so it goes on to the end.". While the dialog is
  up, its own Cancel is the way; from the snapshot on there is no Cancel. The runner removes the request when the run ends, and
  any older one when it starts. The file's only effect is that stop (`docs/specs/security.md`, "Software Update's run in the
  pane").
- U46. The terminal is the exception the person chooses. When only Omarchy's terminal can do something, the status group shows
  a note (`UpdateNote.qml`: the shared state form, leading, a symbol, one sentence, why, the one button, Show Details for the
  run's text) with the button that opens it; nothing opens a terminal by itself. The steps that stay Omarchy's terminal's:
  - a migration that asks a person (U28): "One of Omarchy's steps in this update asks you questions." (`need` `migration`);
  - one that needs root this run cannot give it (U32): "One of Omarchy's steps in this update needs your password there."
    (`password`);
  - one that needs root in an Omarchy release that is not on Grassfield's reviewed list yet: "This version of Omarchy is newer than
    the ones Grassfield has checked, so its steps run where you can follow them." (`unreviewed`; the usage audit of 2026-12-24, T4:
    the pane said that a step asked questions, which nothing had shown);
  - Omarchy's signing key missing (a trust decision Omarchy asks): "Omarchy's signing key has to be added first, and you
    confirm it there." (`keyring`);
  - a package conflict or files no package owns, in the plan or the transaction: "A package conflicts with one already
    installed, and you choose what to do there." (`conflict`);
  - a migration the scan cannot read, or the runner's own refusal of the migrations already pending: "Omarchy's update asks
    them there and installs everything listed here." (`scan`, `pending`);
  each followed by "Nothing was changed." or "The updates were not installed.", with "Update in Terminal…"; a `db.lck` left by
  a pacman that stopped ("An earlier update stopped before it finished.", Update in Terminal…); migrations that failed after the
  update ("Some of Omarchy's last steps need its terminal.", "Finish in Terminal…"); apps from the AUR ("Apps from the AUR are
  updated in Omarchy's terminal.", Update in Terminal…); and a build without the update helper ("Updating here needs
  Grassfield's update helper, which isn't installed.", "Omarchy's update can install everything listed here in its terminal.
  It asks before it starts.", Update in Terminal…). Without Omarchy's launcher the note says the same with no button. While an
  update runs (one started in the terminal included) the button is gone. Settings' tool setups that only Omarchy's terminal can
  run are the same exception, in their own sheet (`docs/specs/settings.md`, "Omarchy's terminal: the exceptions").

## Refusals (what is refused, and what the user sees)
| Case | Behaviour |
|---|---|
| `grassfield-channel-set` run as root (`sudo grassfield-channel-set …`) | refused: "run it as your user; it asks for permission itself" |
| The helper started without root, with another verb or more arguments, or (pkexec verbs) while pacman's `db.lck` exists | refused, nothing changed |
| `grassfield-channel-helper` given a scriptlet verb or a hold verb, or `grassfield-channel-scriptlet` given a helper verb | refused, nothing changed (each program knows only its own verbs) |
| The polkit dialog cancelled, the password wrong, or no agent | the helper does not run; one line under the row; nothing changed |
| Unknown channel argument | refused, usage printed, nothing changed |
| A build without the pinned signing key, or whose `GRASSFIELD_REPO_BASE` is the `.invalid` placeholder (both the case until the owner provides a key and hosting) | refused: "no signing key in this build" / "no package repository in this build"; the pane hides "Set Up…", says that Grassfield's own updates are not available in this build, and still offers the system's updates (the container tests build their own `repository.conf` with a `file://` base and a throwaway key) |
| The shipped key file is not the pinned fingerprint | refused before `pacman-key` runs |
| `omarchy update` running (its lock held) | `grassfield-channel-set` refuses (and the helper while pacman runs); "Update Now" disabled; checks wait for the release (U4) |
| A package unsigned, signed by an unknown or disabled key, or changed after signing | pacman refuses it in Omarchy's terminal, nothing is upgraded (P8, P13); the next check still lists the update |
| A `[grassfield]` database unsigned, badly signed or signed by a revoked key, or a server offline with no mirror answering | pacman refuses the database (P5, P7, P8, P13, Q1) and every `omarchy update` fails; the checker reports `blocking` and offers "Turn Off…" (U22) |
| Notes unsigned, badly signed, revoked signer, over 64 KiB, not UTF-8, invalid JSON, not https | not shown (U6); the update is still offered |
| A first installation from downloaded files (`pacman -U ./…`) | not verified by pacman (`LocalFileSigLevel = Optional`, Q0); not a documented procedure. The verified one is ADR-0033 b.3a (out-of-band fingerprint, `--lsign-key`, install from the repository). The owner accepted the residual risk of the helper's bootstrap (O17). |
| A dev session | "Update Now", "Set Up…", "Repair…", "Turn Off…", the beta switch, "Log Out…" and "Restart…" log `dev guard: … suppressed` and do nothing (Settings refuses them, and its Backend again); `grassfield-channel-set` run by hand honours `GRASSFIELD_UPDATE_PKEXEC` (step 1) |
| A second check while one runs | joins the running one |
| `grassfield-update-helper` without root, with another verb, a bad operation id or migration name, more than 64 names, an operation id used before | refused (exit 2), nothing written but the reused operation's own files |
| `grassfield-update-run` as root, or with an argument | refused (exit 2) |
| Update Now while another run, an `omarchy update` or a Store operation holds Omarchy's update lock | "Another update is running.", nothing runs |
| Update Now's password request unanswered for 300 s, or no authentication agent (U41) | pkexec stopped, nothing changed; "No one answered the password request." or "The password request could not be shown.", with Update in Terminal… |
| The helper's pacman makes no progress for 600 s before its hooks (U41) | interrupted, nothing installed; "The download stopped making progress." |
| A `db.lck` no process holds (a pacman that stopped mid-way) | nothing read or changed; "An earlier update stopped before it finished." with Update in Terminal… |
| A pacman plan line the helper cannot read (a field too many) | nothing changed; "The update could not be installed. Nothing was changed." |
| An update the compatibility check refuses (U27) | nothing changed, the system's sync databases untouched; "This update needs a newer version of Grassfield…" |
| An update that needs a person (U28) | nothing installed; "Update in Terminal…" |
| A system update `grassfield-hold` refuses (U39): the update helper reads pacman's error naming it | exit 6, nothing changed; "This update needs a newer version of Grassfield…" with "Allow…" |
| `grassfield-hold-helper` with an argument, another verb (the channel verbs included), another word, no `[grassfield]` section, the package not in the synced list, a plan of more than that package, or `db.lck` | refused (exit 2 for usage, 1 otherwise), nothing changed |
| `hold` after Qt or Quickshell moved past the bounds (U39) | the pane's "Hold Again" is disabled with the reason; the helper's own plan check refuses, nothing changed |

## Acceptance criteria (each mapped to a test; level)
| Id | Criterion | Test | Level |
|---|---|---|---|
| A1 | 1.0.0 installed; 1.0.1 published → detected, then installed by `pacman -Syu` | container test (step 1) | L0 (container) |
| A2 | beta: 1.1.0beta1 detected and installed; back to stable: no downgrade, nothing listed; 1.1.0 stable → upgraded | container test | L0 |
| A3 | unsigned, foreign-key and changed packages refused, installed version unchanged | container test | L0 |
| A4 | corrupt database, offline channel: checker exits cleanly with `failed`, no crash, pacman's databases untouched | container test | L0 |
| A5 | Omarchy's `omarchy-refresh-pacman` (v4.0.4 script) overwrites `pacman.conf`: with the hook `[grassfield]` survives; without, the checker says `repair` and `grassfield-channel-set` repairs | container test | L0 |
| A6 | `grassfield-channel-set off` leaves a working pacman (no Include without its file) | container test | L0 |
| A6b | the helper, run as root in the container: every verb, the refusals (verb, `db.lck`, missing or mismatching key file), atomic writes; `grassfield-channel-set` on a recording pkexec stand-in | container test | L0 |
| A7 | channel switch fetches the new channel's database and never keeps the other one (P7 case passes) | container test; `tests/shell/channel_sync.sh` | L0 |
| A7b | layout against Omarchy's rewrites: the 3.x→4 awk, migrations 1787589206, 1788112314 (4.0.4) and 1791403252 (4.0.6) keep `[grassfield]` last (Q4, Q5) | container test | L0 |
| A7c | `blocking`: an offline or badly signed `[grassfield]` is detected by the `[grassfield]`-only sync; "Turn Off" (`off`) makes `pacman -Syu` work again; a mirror covers an offline primary (Q1, Q3) | container test | L0 |
| A7d | `off` and `pacman -Rns`: no `[grassfield]` line, no Grassfield key left, pacman works (Q6) | container test | L0 |
| A7e | host change: the scriptlet's `upgrade` rewrites a config on a previous base, leaves a custom one alone; "Repair…" in `custom` rewrites it | container test | L0 |
| A7g | the keyring: an empty one trusts nothing; after `off` a plain `pacman-key --populate` trusts nothing; `set` populates a newer key (R1–R3) | container test | L0 |
| A7h | `blocking` only after two failures in a row (fake clock) | checker tests | L0 |
| A7i | rollback by a new snapshot; a pointer moved back fails for clients already updated (R4) | grassfield-packages end-to-end | L0 |
| A7f | update lock: a request under the lock waits and checks after the release; a stale `db.lck` is removed (Q8) | checker tests | L0 |
| A8 | notes: good, rogue, changed, revoked signer, oversize, bad JSON | checker unit tests (Python, fixtures) | L0 |
| A9 | checker output parsing, states, announced versions, schedule (fake clock), dev guard of the actions | `tests/unit/tst_softwareupdate.qml`; `tests/shell/software_update_service.sh` (the service under Quickshell with a fake checker, its IPC); `tests/unit/tst_settingssoftwareupdate.qml` (the dev guard) | L0 |
| A10 | grassfield-packages' real packages: stable install, update, beta and back, bad signature, the client sees each update | grassfield-packages end-to-end (step 1b) | L0 |
| A11 | pane, badge, menu count, notification, light and dark, en and fr, keyboard | `tests/unit/tst_settingssoftwareupdate.qml`, `tst_settingsmain.qml`, `tst_dockmodel.qml`; the Backend's doors in `tests/unit/settings/tst_systemguard.cpp` and `tst_backend.cpp`; captures offscreen (nested: visual NOT verified) | L0/L1 |
| A12 | real flows: the polkit dialog of Set Up…, the beta switch and Turn Off… (cancel once, a wrong password once, then accept), Update in Terminal… in Omarchy's floating terminal | owner, real session | L2 |
| A13 | the update helper as root: usage and privilege refusals, a hostile environment dropped, up to date without touching the sync databases, a `db.lck` held (busy) or left behind (stale) before anything is read, its own lock busy, Omarchy's key missing (after an incompatible update is said so), a plan line it cannot read, pacman's lock taken for the swap and gone after it, Omarchy's 4.x layout (commands in `usr/bin`, links in `usr/share/omarchy/bin`), a migration reading `/dev/tty`, no command file to scan, a migration that is a link, more than 64 pending (the runner), an update through Omarchy's real guard hook, the compatibility check (a toolkit change refused; joined by a matching Grassfield build; major.minor; Quickshell whole; a build without a record), Omarchy's migrations (a new one that calls a `sudo` command through another; a plain one; one named pending), conflicts inside the transaction, the 16 newest operations kept; through real polkitd and pkexec (a password each time, a wrong one, a user refused); the runner as a user (its state file, migrations run as the user without a terminal, a pending one that asks, Omarchy's lock held) | `tests/integration/update_helper.sh` (throwaway Arch container) | L0 (container) |
| A14 | the pane's run: Update Now's one launch, each phase and count, the bar, the pane opened again mid-run, a runner gone with or without its helper, a reused process id, each outcome's sentence and action, the end's sheet, no restart after a failed startup image, the dev guard | `tests/unit/tst_softwareupdate.qml` (the run's logic), `tst_settingssoftwareupdate.qml`, `tst_settingsmain.qml`; the launch vectors in `tst_systemguard.cpp`, `tst_backend.cpp`; captures `software-update-run.png` | L0/L1 |
| A18 | the update hold (U39): the bounds from BUILD-DEPS (quickshell without pkgrel, Qt major.minor, an epoch kept, never hyprland or kcoreaddons, a record that cannot be bounded gives no bound); the helper's verbs and arguments; the swap against a pacman stand-in (every refusal leaves the install unstarted; `--ask 4`; explicit repository); `hold-state`; pacman's refusal read as exit 6 only when it names the hold; the pane's row, its failures, the greyed button; BUILD-DEPS, the hold's depends and the s3.4 table name the same packages; in a container: a first install pulls the hold, a refused upgrade, the update helper's exit 6, the matching build joining the transaction, `unhold` and `hold` in one transaction, a hold of another repository never taken | `tests/shell/update_hold.sh`, `tests/ci/hold_parity.py`, `tests/unit/tst_softwareupdate.qml`, `tst_settingssoftwareupdate.qml`, `tests/unit/settings/tst_systemguard.cpp`; `tests/integration/update_hold.sh` (throwaway Arch container, run bare) | L0 / L0 (container) |
| A16 | one password (U32): the migrations' sudo inside its unit (root, input, folder, status, arguments, temporary files, options, lookup; other names, verbs and operations refused) and refused everywhere else without a dialog; the person's other processes kept out of the unit's `/proc` entries; the real helper from a runner through pkexec: a non-administrator, a group with a member, an older migration pending, a rule that grants nothing or none, all to the terminal; an administrator's migration as the person with its sudo as root, `migrations ran`, its output root's; a failed sudo left pending; `gum` to the terminal; `sudo` with `omarchy-hook` to the terminal, its sudo never run (R7-SEC-01); a migration on no list, and a listed one with a changed byte, to the terminal, their sudo never run; root commands from `/`; root without a person; the unit form outside the unit | `tests/integration/update_migrate.sh` (throwaway Arch container run by systemd); the user-code scan on a fixture and on the installed Omarchy: `tests/shell/update_scan.sh` | L0 (container), L0 |
| A17 | staged rollout (U34-U38): the root enrollment (wariness drawn once, kept, a damaged one redrawn, a link refused; a link or another user's state folder refused; cohort bounds; marker present, absent, of another scheme, or no listing: pacman failing or no synced database (unchanged); plain↔cohort; a custom or administrator-changed file untouched; the synced files never deleted inside the transaction, their time set to the epoch on every change of form or cohort and a host migration (GF-045); a previous host's cohort form migrated); the descriptor's schema, bounds, freshness, anti-replay and signature; the reach formula and cohort offering; staged, withdrawn, security; the pane's rows; the battery gate; the Store's channel | `tests/shell/staged_rollout_root.sh`, `tests/shell/update_check.sh`, `tests/shell/channel_set_rule.sh`, `tests/fuzz/fuzz_helpers.py` (update-check), `tests/unit/tst_softwareupdate.qml`, `tst_settingssoftwareupdate.qml`, `tests/unit/store/tst_channel.cpp`; end to end with a publisher: NOT VERIFIED | L0 |
| A15 | real flow: Update Now with a published test channel (the dialog once, the snapshot, the progress, closing and reopening Settings mid-run, Restart Later then Restart); a toolkit update without a matching build refused; an Omarchy release with a `sudo` migration sent to the terminal | owner, real session (the integrator's L2) | L2 |
| A19 | What's New (U40): every line whole, Show All, the notes kept while offered, shown once for the version running, never over the lock or a security sheet, the stored texts filtered, absent or invalid notes not shown, French when there is French, the alert's form, words, keys, screen reader names, entrance and Reduce Motion fade; the window built, shown and gone under Quickshell, whats-new.json 0600 | `tests/unit/tst_whatsnew.qml`, `tests/unit/tst_sprout.qml` (no sprout), `tests/unit/tst_glassclasses.qml` (the alert frame); `tests/shell/whats_new_service.sh` (offscreen, a PanelWindow stand-in) | L0; the window on a compositor: not verified |
| A20 | the run told in the pane (U44-U46, owner decision Q-40): the pane's form (no info button, no link, switch rows, the heading role for its title only); each phase's sentence, the step in plain words, the count and percentage on the ring and the line; each failure kind's sentence, never the programs' words; Show Details with the end of the two logs, read only when asked; Cancel while preparing only (the request file, the wait, too late, never in a dev session); the terminal note for each need, its button, none without the launcher, none while an update runs, no Update Now without the runner; the helper's `reason`, `cancelled` and `needs conflict` in the plan, the cancel file taken only from the person, for the operation, not a link | `tests/unit/tst_softwareupdate.qml` (test_runReasonNeedAndStep, test_runCancellable, test_logTail), `tests/unit/tst_settingssoftwareupdate.qml`, `tst_settingsfinish.qml`; `tests/integration/update_helper.sh` (throwaway Arch container, run bare) | L0; the container cases: not verified on this branch |

## Interfaces / contracts (versions)
- ADR-0033 § g (the repository contract; `grassfield-notes.json` version 1).
- `grassfield-update-check` output, version 1: `{"version":1,"state":…,"channel":…,"checkedAt":…,"lastSuccessAt":…,
  "error":…,"grassfield":{"installed":…,"available":…,"notes":[…]},"omarchy":{"installed":…,"available":…},"others":N}`.
  Step 2 adds `otherPackages` (the list behind `others`), cut first when the output would pass 256 KiB (ADR-0033 d.3).
  U50 adds `error` `clock`, `ahead` on an entry of `toolkit` and `toolkit.session` (`{"id","startedAt"}` or `null`).
  ADR-0041 step 2b adds `toolkit` (U31: `{"record":bool,"packages":[{"name","installed","installedAt","built","moved"}]}`,
  one entry per tracked package pacman names), in every state that runs the checker (not in `busy` or `update-running`,
  answered before it: the shell then keeps the file's).
- `software-update.json`, version 1: the last output plus `announced` (versions already notified), `logoutPending` (U14) and
  `toolkitLogout` (U31: the pending log out is for a toolkit replaced under the session).
  State class, ADR-0020.
- `grassfield.json`: `updates.automaticCheck` (boolean, default true), schema-generated (ADR-0020).
- Step 3: `/usr/share/grassfield/BUILD-DEPS` (`<name> <version>` lines, U27); `/run/grassfield-update/<op>.progress`
  (`checking | snapshot | keyring | downloading <done> <total> | installing <done> <total> | finishing | migrating`), `<op>.exit`
  (the code, then `key value` lines: `packages`, `snapshot`, `restart`, `logout`, `bootimage`, `needs`, `incompatible`,
  `stalled`, and since Q-40 `reason <kind>` and `cancelled`), `<op>.started`, `<op>.stalled` (U41: `transaction`), `last`;
  `$XDG_RUNTIME_DIR/grassfield/software-update-run.json` (version 1: `op`, `pid`, `startTime`, `phase` (`authorizing`,
  `installing`, `configuring`, `done`), `phaseAt`, `result` (U41 adds `noauth`, `noagent`, `stalled`), `step` (`download`,
  `prepare` for `stalled`), `restart`, `snapshot`, `deferred`, since Q-40 `reason` (servers, dependencies, plan, download,
  signature, keyring, space, config, stopped, pacman), `need` (keyring, conflict, migration, scan, pending) and `userStep`
  (migrate, hook, tools: Omarchy's step for the user while `configuring`), `startedAt`, `finishedAt`; Settings reads each token
  against its list, anything else as none). Q-40's cancel request, `$XDG_RUNTIME_DIR/grassfield/software-update-cancel.<op>`
  (empty; Settings writes it, the runner removes it, the helper only looks for it). The polkit action
  `org.grassfield.packages.update-system`.
- Shell IPC: `update check` (Settings → shell). The `omarchy-shell` shim forwards `omarchy.system-update refresh|clear` to it.

## Dependencies (verified versions)
On Omarchy 4.0.4 (its `install/omarchy-base.packages`): `pacman-contrib` (`checkupdates`; P0: 1.13.1-1), `fakeroot`, `jq`,
`gum`, `uwsm`, `xdg-terminal-exec`; pacman 7.1 (P0); gnupg 2.4 (`gpgv`); curl; python; polkit (`pkexec`). `omarchy` 4.0.6
itself depends on `omarchy-keyring`, `pacman-contrib` and `fakeroot`. `pacman-contrib` and `fakeroot` are in
`grassfield-desktop`'s `depends` since step 1 (declared, not assumed); `grassfield-keyring` joined them once
grassfield-packages built it (owner decision O21; until the repository is published, a source build installs it first,
owner decision O22). Omarchy's commands used:
`omarchy-launch-floating-terminal-with-presentation`, `omarchy-update`, `omarchy-hook` (through Omarchy itself); step 3:
`omarchy-migrate`, `omarchy-hook`, `omarchy-update-mise` (run by the runner as the user). Step 3's root steps use pacman,
`pacman-key --list-keys`, `paccache` (pacman-contrib), snapper when installed, bsdtar (libarchive), `systemd-inhibit` and
`systemd-run`; `quickshell` joins the build's `makedepends` so BUILD-DEPS records it.

## Degraded behavior
- `checkupdates` missing: state `failed`/`unavailable` with "pacman-contrib is not installed"; no other effect.
- Omarchy's launcher missing (not an Omarchy system): the actions are disabled, with a sentence; the check still works.
- The runner, its helper or pkexec missing: Update Now opens Omarchy's terminal (U11).
- No systemd as the system's manager (a container): the helper runs in place, under pkexec.
- snapper missing or unconfigured: the update goes on without a snapshot, as Omarchy's does; the failure sentence then names
  none, and the pane does not promise one: "… and saves a snapshot first." is said only when `SNAPPER_CONFIGS` in
  `/etc/conf.d/snapper` names a configuration.
- No shell (Settings alone): Settings runs the checker (U10); no badge, no banner.
- Offline: automatic checks skipped; a manual check fails cleanly (U2, A4).

## Automated tests · Manual verification steps
- Step 1 container test (`tests/integration/software_update.sh [--omarchy DIR] [--omarchy-next DIR]`, which starts a
  throwaway Arch container itself and refuses to run outside one, as the ADR's probes): the A1–A7 cases with fake
  packages signed by throwaway keys made in the container, Omarchy's v4.0.4 `omarchy-refresh-pacman` and migrations (and
  4.0.6's 1791403252), the real `grassfield-channel-set`, helper, scriptlet program, policy (real polkitd and pkexec), hook
  and checker. Never on the owner's machine. The checker's own cases: `tests/shell/update_check.sh` (logic layer, stubs).
- Checker unit tests (A8), QML tests (A9), grassfield-packages end-to-end (A10).
- Step 3 container test (`tests/integration/update_helper.sh [--omarchy DIR]`, a throwaway Arch container with network:
  Arch's mirrors and keys.openpgp.org for Omarchy's public key): A13. Never on the owner's machine.
- U41 (logic layer, stubs, no root): `tests/shell/update_stall.sh` (the helper's pacman watchdog cut out of it on a stub
  pacman; the runner's bounds on a copy pointed at a scratch folder with a stub pkexec), `tests/unit/tst_softwareupdate.qml`
  (`runStall`, the new results), `tests/unit/tst_settingssoftwareupdate.qml` (what the pane says for each), `tst_backend`
  (`updateLockHeld` on a real flock). Not covered: pkexec switching to root (needs root; the runner's other sign, the
  helper's files, is tested), real pacman under SIGINT.
- Step 2a container test (`tests/integration/update_hold.sh`, a throwaway Arch container, no network beyond Arch's mirrors): A18's
  transactions with the real channel helper, update helper and `grassfield-channel-set`. Never on the owner's machine.
- Owner, real session (L2): Set Up… (Grassfield's polkit sheet), Update Now with a published test channel, Beta
  Updates on and off, an Omarchy channel change with the hook, Log Out… after an update.

## Performance (gates affected) · Accessibility · i18n
- No resident process; a check every 6 h at most in the background. `checkupdates` downloads a database only when it changed
  (Omarchy's `extra.db` is about 8.8 MB). P1 (idle CPU) is unaffected. The UI never waits on the child (U1, U4).
- Every control has a name and is reachable by keyboard (A1 gate). Notes are plain text, readable by assistive technology.
- Every string is in `qsTr` (en, fr). The release notes come in en and fr from the channel.

## Known limitations
- A `[grassfield]` that cannot sync (server down with no mirror answering, a wrong signature, a revoked key) makes every
  `omarchy update` fail, security fixes included, until it is fixed or turned off (U22). Mirrors cover outages, not a bad
  publication (Q1).
- How Landlock treats the user-side check under `fakeroot` on a real Omarchy machine is NOT VERIFIED: Docker refuses
  Landlock (R5). The check uses checkupdates' own `--disable-sandbox-filesystem`.
- A client whose two requests straddle a publication's pointer write gets a mismatched pair once; that `omarchy update` fails,
  the next one works (ADR-0033 h.2).
- The update-lock waiter and the quick test hold Omarchy's lock for microseconds. An `omarchy update` started at that very
  instant reports "already running".
- Omarchy's own channel change (`omarchy-channel-set`, through `omarchy-refresh-pacman`'s `pacman -Syyuu`) and
  `omarchy-reinstall-pkgs` (`pacman -Suu`) allow downgrades. After leaving the Grassfield beta, they replace the beta with
  the stable version at once (P11), instead of waiting for a newer stable. Omarchy's own packages behave the same way.
- Leaving the beta keeps the beta build until a stable version passes it, so stable-only fixes released meanwhile are not
  received (macOS behaves the same way).
- No automatic download or install, no install at logout: pacman's cache and the install need root, and the owner wants no
  install without the user.
- "Update Now" updates the whole system (Omarchy's update), not Grassfield alone.
- One password (U32).
  - What a migration reads from the person's own files can still steer it, as in Omarchy's terminal (ADR-0033 s5.3).
  - A migration's own `pacman -Syu` is not checked by U27, as in Omarchy's terminal; its changes give the end its restart.
  - Files a migration creates get the group `grassfield-update`.
  - A process a migration leaves running ends with the migrations' unit.
  - The channel needs systemd ≥ 254, polkit with `system_unit` and a bus that hands polkit a pidfd (dbus-broker); without
    them, the trial fails and U28's terminal follows.
  - An update over several Omarchy releases usually meets a step that asks something (`gum`) and goes to the terminal: 4.0.4 →
    4.0.6 (ADR-0033 s5.4), 4.5 → 4.6.3 and 4.6.0 → 4.6.3 do; 4.6.2 → 4.6.3 stays in the pane.
- An Omarchy release whose new migrations use `sudo` runs them without a terminal, with the password of Update Now (U32),
  when nothing in them needs a person; otherwise it goes to Omarchy's terminal (U28, ADR-0033 s3.6, s5). Omarchy 4.0.4 →
  4.0.6 still does: two of its migrations reach `gum`.
- AUR apps are not updated by Update Now (U28).
- The compatibility check covers five packages; another library Grassfield links can move unchecked.
- A package conflict is found by pacman only inside the transaction (`--print` does not check them), after the checked
  databases became the system's: nothing is installed, and Grassfield Store refuses installs until an update finishes.
- The end-of-run notice (U33) needs the shell to have seen the run going on: a run that started and ended while the shell
  was not running (a crash, a restart of the shell) is said only by the pane's row. A runner killed during the run leaves
  its state going on: no notice, and GF-083's waits an hour. A run folder removed during the session is no longer followed
  until the shell starts again (Quickshell's FileView, measured by the step 4 review).
- The transient system service, the real polkit dialog and snapper are verified only on a real machine (A15).
- A host can replay an old, validly signed database and hold back updates; pacman has no database expiry.
- One signing key (owner decision O6): if it is ever compromised, revoking it stops every client's `[grassfield]` (`blocking`)
  until the user turns it off or trusts a new key through the verified first-installation steps (ADR-0033 b.3a, b.5).
- The first `grassfield-desktop` installed is the trust anchor of the helper's bootstrap (owner decision O17). A package
  installed from a file with `pacman -U` is not verified.
- Omarchy can ship a new Hyprland before the matching plugin is published: the session runs degraded (ADR-0009) until then.
- The channel is per machine. Another user's Omarchy channel change, without their own hook, puts this machine in `repair`
  until someone runs "Repair…".
- `checkupdates` gives one message for every failure ("Cannot fetch updates"): the pane tells offline apart only through the
  shell's connectivity, not an untrusted key from a corrupt database.
- In a nested dev session the polkit agent cannot register (`docs/specs/security.md` L5); the actions are suppressed there
  anyway. In an Omarchy session the dialog is Omarchy's agent, not Grassfield's sheet.
- "Updates" (lot 6; "Software Update" before) is a descriptive name; it is on the legal review list with the pane
  (`docs/legal/d1c-review-packet.md`).
- Without a shell, Settings runs the checker itself without `--offline` (it does not know the connectivity): a failure while
  offline then counts towards `blocking` like one online.
- Measured parity with macOS is not verified: no capture of the pane is on the machine that built it.
- The restart rule (U14) is close to Omarchy's `omarchy-update-restart`, not the same. Omarchy:
  - treats the kernel as updated when no package-owned `/usr/lib/modules/*/vmlinuz` belongs to the running release
    (`pacman -Qo`);
  - restarts the services its `restart-*-required` markers name;
  - clears its markers when it reboots.
  Grassfield's pane only reads Omarchy's `reboot-required` marker and whether the running kernel's modules folder is gone (no
  pacman query). It says nothing for a replaced Hyprland or a service restart, and changes no marker.
