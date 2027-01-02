# ADR-0130: The Grassfield look in Flatpak applications

Status: Accepted (asked by the owner, Q-196) · Date: 2027-01-02 · Decider: owner (that it is done, and before the 1.0: an exception to Q-163); the lead, by delegation, for the way · Amends: ADR-0035 (D-8: the themes and the
libadwaita sheet reach the sandboxes too) · Related: Q-26, Q-48, Q-163, R-5.4.3, R-5.5.2, ADR-0049 (the Store), ADR-0129 (Qt and KDE), `docs/specs/system-dialogs.md` AP4c

Security review: wanted before the merge (R12). `packaging/bin/grassfield-flatpak-look` writes, as the person, in folders that applications control; the package's `pre_remove`, which root runs, asks the user manager of each open session to stop its
units. Neither the install script nor the Store changes.

## Context

GTK 3, GTK 4 and libadwaita applications wear Grassfield's shapes, colours and accent, but not those installed as Flatpak, which is how Grassfield Store installs most of them. Measured on 2027-01-02 with Flatpak 1.18.6, three applications
of Flathub, the real portal frontend and Grassfield's Settings backend:

- **GTK 3** (Meld 3.24.1) stays light in the dark appearance. GTK 3 knows the appearance by the name of the theme alone, and its sandbox has no theme of the name the portal gives.
- **GTK 4** (Volume Control 6.1) and **libadwaita** (Calculator 51.1) follow light and dark, in the toolkit's greys, shapes and window buttons.

A sandbox has its runtime at `/usr`, not the computer's. Where each toolkit looks for a theme and for the person's stylesheet, in there:

| | Theme | The person's stylesheet |
|---|---|---|
| GTK 3 | `$XDG_DATA_HOME/themes`, then `$XDG_DATA_DIRS`, which has `/usr/share/runtime/share`: Flatpak mounts the extensions of `org.gtk.Gtk3theme` in its `themes` | `$XDG_CONFIG_HOME/gtk-3.0` |
| GTK 4 | the same folders, `<theme>/gtk-4.0`; an extension brings `<theme>/gtk-3.0` only | `$XDG_CONFIG_HOME/gtk-4.0/gtk.css` |
| libadwaita | none: it has its own | the same file |

Both homes are the application's own folder, `~/.var/app/<id>/data` and `config`. The extension point `org.gtk.Gtk3theme` is in every Platform runtime of Flathub (53 on that day: GNOME's, KDE's, freedesktop's). `GTK_THEME` is out
(AP3: it forces one appearance and shuts libadwaita out).

What the sheet needs, from GTK's release notes and from one window on each runtime:

| | `var()`, `color-mix()` | `@media (prefers-color-scheme)`, `(prefers-contrast)` |
|---|---|---|
| GTK's notes | 4.15.1, 4.15.2: stable in 4.16 | 4.19.3: stable in 4.20 |
| GNOME 46, GTK 4.14.5 | no | no: "Unknown @ rule" |
| GNOME 47, 4.16.13; GNOME 48, 4.18.6 | yes | no: "Unknown @ rule" |
| GNOME 49, 4.20.4; GNOME 50, 4.22.5; GNOME 51, 4.24.2 | yes | yes, both |

## Decision

1. **GTK 3: links in Flatpak's own folder for extensions that nobody maintains.** The package has, for each of the 36 themes, `/var/lib/flatpak/extension/org.gtk.Gtk3theme.<theme>/x86_64/3.22`, a link to
   `/usr/share/themes/<theme>/gtk-3.0`. Flatpak mounts it, read-only, in every application of both installations whose runtime has the extension point. No program runs, no permission changes, and `flatpak list`, `repair` and
   `uninstall --unused` leave them alone. An application starts in 36 ms instead of 28.
2. **GTK 4 and libadwaita: through the application's own folder, by a small program.** One more extension, `org.gtk.Gtk3theme.Grassfield`, shows the `gtk-4.0` folders of the themes, and nothing else of the computer's.
   `grassfield-flatpak-look` puts in `~/.var/app/<id>` the links that lead GTK 4 to them and a `gtk.css` of one `@import`. That one goes through a link in `$XDG_RUNTIME_DIR/app/<id>`, the folder of the runtime directory that every
   sandbox sees of its own, so a new accent changes one link and no file of the home folder.
3. **For the length of the session.** A unit puts it there at the start and takes it away at the end: the same applications, in the Omarchy session of the same account, are as they were. A path unit follows the installations and the accent.
4. **The sheet and the themes together, or neither.** The sheet alone breaks a plain GTK 4 application (seen: invisible check marks, a stretched switch).
5. **From GTK 4.20 on.** The sheet keeps its dark and its Increase Contrast colours in `@media` blocks. An older GTK skips them and keeps the light ones in the dark appearance (seen on GNOME 48). The program reads the version from the name
   of the library, the application's own first, then its runtime's, and an older one gets nothing: a whole look that is the toolkit's is better than half of ours.
6. **The person's files and choices win.** A `gtk.css` that is not ours word for word stays and is the one that is worn; ours, deleted, does not come back; a theme of the same name stays; Flatpak's overrides are neither written nor
   read. `grassfield-flatpak-look off` takes everything away for good, `on` brings it back.
7. **Real files and folders, not links, where Flatpak may mount.** A person's override such as `xdg-config/gtk-4.0` makes Flatpak mount there, and bubblewrap 0.13.1 refuses to mount over a link: the application would not start.

## What changes on a computer

- The package: 37 links under `/var/lib/flatpak/extension`, `/usr/share/grassfield/flatpak-themes` (hard links to the themes, no second copy), one program and three user units. On a computer without Flatpak none of them does anything.
- During a Grassfield session, for each GTK 4 application: one file of two lines and 36 links in its folder, and one link in the runtime directory. Its permissions, and what the Store says of them, are the same.
- Taken back: at the end of each session; by `off`; by the package's removal, which stops the units of the open sessions first. After a power cut the files of the last session stay until the end of the next one; they are harmless without the link
  (one line on the application's standard error, its own look).

## What an application can do with it

The folders are the application's, so it may plant links there. The program opens every folder by its descriptor and without following a link, makes its file under another name and links it into place, reads at most 4 KB of a file, runs no
program and has no network. What an application can reach that way is its own look. The unit that runs again and again may write in `~/.var/app` and the runtime directory alone; the one of the session's start, which may have to make
`~/.var/app`, in the home folder.

## Considered

- **A Flatpak override** (`xdg-config/gtk-4.0:ro`, `~/.themes:ro`), what most guides say. For every application at once, it is one more permission for each of them, shown by the Store, and one file with the person's own overrides, which we would have to merge and take
  back. An override shipped by the package has no folder to go to, and the system's does not apply to the person's installation as such.
- **`GTK_THEME`** in an override: AP3, and a wrong appearance at each change.
- **Themes on Flathub**: published, signed and updated apart from the tokens, one for each accent and appearance, and for GTK 3 alone.
- **Grassfield Store dresses what it installs**: not what a terminal or another store installs, and nothing of the accent.
- **The whole of `/usr/share/themes` as the extension**: every sandbox would see which themes the person has.

## Qt and KDE applications

Nothing is installed for them. Measured with KCalc 26.12 on the KDE 6.11 runtime: Breeze, light or dark from the portal as it starts. Grassfield's platform theme and style (ADR-0129) are programs built against the system's Qt; a sandbox needs them built for its own
runtime, as `org.kde.KStyle.*` extensions, one for each version of it, and a colour scheme would have to be written in the person's `kdeglobals`. That is work for after the 1.0. KCalc mixes the two appearances when it changes
while it is open, and did before this decision.

## Consequences

- Applications on GNOME runtimes 48 and before keep the toolkit's look, until their authors move to a newer one. Flathub marks these runtimes as no longer supported.
- What the themes say in `@media`, and any later CSS, sets the oldest GTK 4 that may have them (`GTK4_MINOR`).
- On GTK 4.20 to 4.22 a plain GTK 4 application asks for the variant `hc` with Increase Contrast, never `hc-dark` (GTK looks at `gtk-application-prefer-dark-theme` there, and at the appearance since 4.24). `gtk-hc.css` of a dark theme has to give that
  theme's own colours, or the application is light in the dark appearance. These versions live on in Flatpak's runtimes after the computer has left them.
- The folder for extensions that nobody maintains is in Flatpak's code ("unmaintained", `common/flatpak-dir-utils.c`), not in its manual: it may go without a word. `tests/integration/flatpak_look.sh` starts a real sandbox and would say so; the
  applications would then have their own look again.
