# ADR-0090: Google Drive in Files

Status: Proposed · Date: 2026-12-26 · Decider: owner (line E3.6 of the Files plan: « `kio-gdrive` (0,5 Mo) pour Google Drive », « ADR si une dépendance
s'ajoute ») · Related: cahier des charges R-6.13.3, R-6.13.11, R-6.13.12, ADR-0020 (KIO), ADR-0027 (search), Files audit of 25 December 2026, E3.6 · Number: 0090

Nothing of it is built. It asks for a decision: a package that isn't ours, and a service that keeps accounts.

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
  "Google Drive" for each account, among Locations, and Glance shows its items as it does a server's. Where they are not, nothing changes and nothing is offered.
- **B. A firm dependency.** Everyone has the place. Everyone also has a service for accounts, a second store of secrets and a KDE settings window, for a cloud that many don't use.
- **C. rclone, optional.** More clouds, no service of accounts. But no window to add one, and a mount to start with each session, which Files sees as a disk.
- **D. Nothing.** The person who wants a cloud installs its own client, whose folder Files shows as any other.

## Decision (proposed)

**Option A.** It costs nothing to those who don't use it, and it is a small change: a place, its symbol, its name and its sentences, on what E3.6 built for phones (a folder of KIO that is not on this computer).

With it:

1. An account is added by the package's own window. Files opens it (Add an Account…, in the empty Google Drive place), and says when the program for it isn't there. It never sees a password or a token.
2. The place is named by the account's address, as the package gives it.
3. Nothing of the cloud is asked for before the place is opened: no thumbnail, no count, no search.
4. The search of Files stays in the folders of this computer (ADR-0027).

`usbmuxd` is asked for in the same way, as an optional dependency (one package, 89 KiB): the phones that speak AFC are listed only where its service runs. Android phones need nothing.

## Consequences

- If the answer is A: a pull request for the place and the two optional dependencies, then the owner's trial with a real account, which no session in the cloud can do.
- If it is D: E3.6 ends with the phones, and this ADR is closed as rejected.
