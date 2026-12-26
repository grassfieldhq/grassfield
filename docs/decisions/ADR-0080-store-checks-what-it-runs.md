# ADR-0080: The Store checks what a setup really runs, and updates the system before an install that needs it

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-24 · Decider: owner (the usage audit of 24 December, T5, accepted as a whole), design by the
Settings and Store lot · Related: ADR-0037 (g, e.4, SD19, SD21, SD24, SD29), ADR-0033 (the update's runner), cahier des charges
§ 13 (a Grassfield interface drives updates and setups) · R12: the pins of the terminal's commands, and who starts the update

## Context

On Omarchy 4.6.3, the Store installed next to nothing:

- the catalog pins 43 files of Omarchy 4.0.4; 34 of them differ in 4.6.3. SD19 refuses every setup, the AUR and "Get Flatpak…"
  when any one of the 43 differs, `shell/shell.qml` included, so a change to Omarchy's desktop shell stops an AUR package;
- one waiting update of any package refuses every install from the repositories and the AUR, with "Update Now…" that opens
  Settings: the person updates there, comes back, finds the app again and starts over;
- a search made before the list of apps was there, offline or while it was downloading, said "No Results".

## Decision

1. **Pins per command.** The Store checks, for the command an operation runs, the files that command reaches, and gives those
   alone to `grassfield-store-run`. Two sources, in this order:
   - `/usr/share/grassfield/store/omarchy-setups.json`, part of the signed `grassfield-store` package: for each Omarchy release
     Grassfield supports (the drift locks: 4.0.6, 4.5.0, 4.6.3), the files each of the Store's nine commands reaches (the AUR's two,
     `omarchy-pkg-add`, the three setups' recipes) and their SHA-256. `scripts/dev/omarchy-setup-pins.py` writes it from the release's
     tree after a person read those files; `tests/shell/omarchy_setup_pins.sh` fails when a supported release is missing. The
     first release whose files all match is used: the files decide, never a version number;
   - the catalog's own pins (unchanged, in grassfield-packages), narrowed to what the command reaches: from its own file, each
     pinned script that matches its pin is read, and the pinned files it names are added (`usedPins`); a script that names
     Omarchy's folder in any other way (`"$OMARCHY_PATH"/x`, `cd "$OMARCHY_PATH"`) keeps every pin (R12 review of 2026-12-25). A script that does not
     match is kept in the list, so it refuses.
   A command neither source names, or with a file that differs from both, is refused as before (SD19's and SD21's words, exit 5).
   This replaces SD19's "the whole set": its reason was that no one had written which file a setup reaches; the list says it now.
2. **A waiting update does not stop an install by itself.** `pacman -S` with the databases the system has installs what matches
   the installed system: it is whole as long as the mirror still has those files. When Software Update knows of newer packages, the
   Store asks the mirror for every file of the plan (it did so already, SD29) and goes on only when each answers yes; one that is
   gone, or no answer, is "Update your system first". What never changes: no `-Sy`, no plan that changes an installed package, and
   nothing while `pacman -Qu` lists a package (the databases are then newer than the system: a partial upgrade).
3. **"Update, Then Install".** The sheet of an install refused for the system's age has one button for both. The Store starts
   Software Update's runner (`/usr/lib/grassfield/grassfield-update-run`, no argument, as Settings does) and reads the state it
   writes. When it ends well, the Store reads the system again, plans again and installs; an AUR app shows its sheet again, since
   the warning and the list of what is built are confirmed each time (SR16). Two password requests, both announced: the update's and
   the install's are two polkit actions, and no new one is made to join them. While it runs the app's button and the queue show
   "Updating the system first…"; closing the window keeps the Store until the install is done, as for any operation. A run that
   asks for Omarchy's terminal, or fails, installs nothing and says so, with "Open Updates". A quit of the Store in between
   loses the install, never the update (the runner owns it).
4. **What an empty search means.** "Loading apps…" while the list is being read or downloaded, "This computer is offline" and "The
   list of apps could not be downloaded" with Try Again when it is not there, "No Results for “…”" only when there is a list and
   nothing matches. The first load fetches the catalog (small) before Arch's app data, and gives the icons 20 s in all.

## Consequences

- An Omarchy release that does not touch a command's files keeps it working with no release of ours; one that does needs its drift
  review (`docs/compat.md`), then this file. grassfield-packages keeps pinning its catalog for the setups it adds; its pins of 4.0.4
  should follow the newest supported release (out of this repository).
- The root helpers, their polkit actions and `grassfield-store-run`'s checks are unchanged; the runner may now be started by the
  Store too, as the person, with nothing given to it.
- Security review (R12): the nine commands' files of 4.6.3 (they install packages by name, write Firefox's policy as root from
  Omarchy's own folder, and sync, download or build nothing, `omarchy-pkg-aur-add` excepted), `usedPins`' reading rules, and the
  Store as a second caller of the update's runner.

## Alternatives

- `pacman -Syu <app>` in one transaction, one password: a new verb of a root helper that would have to repeat the update helper's
  checks (keyring, space, plugin compatibility, snapshot, migrations). Refused: two transactions through the paths that have them.
- Waiting for a catalog that pins 4.6.3: the Store would stop at each Omarchy release until another repository publishes.
