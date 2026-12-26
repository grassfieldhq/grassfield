# ADR-0090: Google Drive in Files

Status: Rejected for now, but for `usbmuxd`, accepted (Q-72) · Date: 2026-12-26 · Decider: owner (line E3.6 of the Files plan: « `kio-gdrive` (0,5 Mo) pour Google Drive », « ADR si une dépendance
s'ajoute ») · Related: cahier des charges R-6.13.3, R-6.13.11, R-6.13.12, ADR-0020 (KIO), ADR-0027 (search), Files audit of 25 December 2026, E3.6 · Number: 0090

Nothing of it is built.

## Context

Files opens what KIO opens (ADR-0020): servers (SFTP, SMB, FTP, WebDAV), and phones since E3.6. `kio-gdrive` adds `gdrive:/`, one folder for each account.
The plan counted it for 0.5 MB. Measured on 2026-12-26 with pacman, on a system that has Files' dependencies already:

| What is installed | New packages | Size | What it brings |
|---|---|---|---|
| `kio-gdrive` | 15 | 20 MiB | the worker, KAccounts, `signond` (a service that keeps the accounts and their tokens), its sign-in window, two calendar and contact libraries |
| `kio-gdrive` and `kde-cli-tools` | 20 | 24 MiB | the same, and `kcmshell6`, without which no account can be added |
| `rclone` | 1 | 112 MiB | one program for Google Drive and many other clouds, mounted as a folder; set up in a terminal by default |

What was read in the sources of kio-gdrive 26.12.0:

- Adding an account runs `kcmshell6 kcm_kaccounts`, a settings window of KDE. Without that program it gives up without a word, and `gdrive:/` says that there is no account.
- The token is kept by `signond`, in KWallet. Grassfield's session has GNOME Keyring for the secrets of its applications.
- The files of Google's own kinds (Docs, Sheets) are links to the web: they have no size, and an application opens an exported copy.

## Options

- **A. An optional package.** `grassfield-desktop` names `kio-gdrive` and `kde-cli-tools` among its optional dependencies, with their purpose. Where they are installed, Files has a place
  "Google Drive" for each account, among Locations, and Glance shows its items as it does a server's. Where they are not, nothing changes and nothing is offered. An account is added by the
  package's own window, opened from the empty place; Files never sees a password or a token. The place has the account's address for a name, and nothing of the cloud is asked for before it is opened.
- **B. A firm dependency.** Everyone has the place. Everyone also has a service for accounts, a second store of secrets and a KDE settings window, for a cloud that many don't use.
- **C. rclone, optional.** More clouds, no service of accounts. But no window to add one, and a mount to start with each session, which Files sees as a disk.
- **D. Nothing.** The person who wants a cloud installs its own client, whose folder Files shows as any other.

## Decision

**Option D, for now** (the owner, 26 December 2026, Q-72). Nothing is declared and Files has no place for Google Drive: it would be a place where no file can be read.

The first text of this ADR proposed option A, and the owner accepted it on the same day. Building it showed what the reading had missed: the sources of the worker were read, not those of the package that asks Google for
the account's rights.

- **Google withdrew Drive from KDE's applications.** `kio-gdrive` signs in with KDE's own key. Google blocked that key for Drive in June 2024, and KDE stopped asking for it (`kaccounts-providers`,
  [commit 1652091b](https://invent.kde.org/network/kaccounts-providers/-/commit/1652091be7df65ea16e6eb6d044460c90c19b420), January 2025). The rights that `google.provider` asks for were compared between releases: Drive is
  there in 24.12.0, and gone from 25.04.0 to 26.12.0, the one Arch has. KDE's [page of KIO GDrive](https://community.kde.org/KIO_GDrive) says the same: it is "currently not possible to access Google Drive".
- **Option C has the same end.** The [documentation of rclone](https://rclone.org/drive/) says that its shared key "is being retired and will stop working during 2026": each person has to make a key of their own in Google's console.

So each way now asks the person to register an application with Google. That is no place to click on, whatever package is declared.

**`usbmuxd` is an optional dependency** of `grassfield-desktop`, with its purpose (the owner, same day, Q-72): one package, 89 KiB. The phones that speak AFC are listed only where its service runs. Android phones need nothing.

## Consequences

- E3.6 ends with the servers and the phones. The person who wants a cloud installs its own client, whose folder Files shows as any other.
- Who installs `kio-gdrive` with a key of their own finds it in Network, as any other worker of KIO.
- **To open this again**: Google gives Drive back to KDE, seen by the line `https://www.googleapis.com/auth/drive` in `/usr/share/accounts/providers/kde/google.provider`. Then option A stands as it was described above, with one
  thing learnt in the bench: outside KDE's own session the package finds no provider at all and its window offers none, unless `AG_PROVIDERS` and `AG_SERVICES` name `/usr/share/accounts/providers/kde` and
  `/usr/share/accounts/services/kde`. Files would have to give them to the worker and to the window.
