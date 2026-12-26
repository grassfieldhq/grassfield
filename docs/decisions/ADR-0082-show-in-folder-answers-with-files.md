# ADR-0082: "Show in folder" answers with Files in the Grassfield session

Status: Proposed · Date: 2026-12-25 · Decider: owner (decision Q-67 of 2026-12-25: « dans une session Grassfield, Fichiers répond
seul. Folio reste installé et garde la session Omarchy »), means by the implementer · Related: cahier des charges R-6.13.2 (one file
manager answers; it shows, it never opens) and R-6.13.6 (a received file is not trusted), ADR-0035 D-4 (grassfield-portal: the D-Bus
activation followed here), ADR-0011 (what Files opens), ADR-0019 (dev sessions), Files audit of 25 December 2026, defect 2 (E1.2) ·
Number: 0082 (0078, 0080 and 0081 are taken by branches not merged yet)

## Context
Browsers, mail and chat applications, and xdg-desktop-portal for Flatpak applications, show a file in its folder by calling
`org.freedesktop.FileManager1` on the session bus: `ShowFolders`, `ShowItems`, `ShowItemProperties`, each with a list of URIs and a
startup id. Nothing in Grassfield answers. Omarchy 4.6.3's Folio does, from
`/usr/share/dbus-1/services/org.omarchy.folio.FileManager1.service` (`folio --file-manager-service`).

Seen on a private bus with Folio 0.8.7: **an open Folio window owns `org.freedesktop.FileManager1` too**, without its service. A
service that Grassfield starts on demand and that ends when idle would therefore lose the name for as long as the person keeps a
Folio window open.

## Options
1. **A second service file in `/usr/share/dbus-1/services/`.** Rejected: two files for one name, nothing says which one wins, and the
   Omarchy session would lose Folio.
2. **Remove or divert Folio's file.** Rejected: it is Omarchy's (Q-67: Folio stays installed and keeps its session).
3. **Files itself owns the name.** Rejected: every Files window opened from the Dock or a terminal is a process of its own, and none
   lives as long as the session.
4. **A small program that owns the name for the whole Grassfield session**, and a service file that exists only in that session.
   Chosen.

## Decision
1. **`grassfield-file-manager`** (`/usr/lib/grassfield/`, Qt Core and Qt D-Bus only, no window, no KIO) owns
   `org.freedesktop.FileManager1` from the session's start to its end. It checks each request and starts Files with it. It reads no
   file and never looks at the disk: the addresses come from other applications.
2. **What a request does**
   - `ShowItems`: Files opens each item's folder, the item selected; items of one folder share a window
     (`grassfield-files --select -- URL…`).
   - `ShowFolders`: Files opens each folder. An address that is a file gets Files' own "not a folder" view: it is not opened.
   - `ShowItemProperties`: the items' cards (`grassfield-files --info -- URL…`).
   - **Nothing is ever opened in an application, run or mounted.** `--select` and `--info` have no path to `FilesApp::open`.
3. **What is accepted**: `file:` addresses of this computer (no host, `localhost`, or the computer's own name), absolute, without a NUL.
   Others are left out; when nothing is left the caller gets a D-Bus error (`InvalidArgs`), which lets it fall back or say so. A
   server's address is refused: an application must not make Files connect somewhere. At most 100 addresses and 10 windows a call
   (`LimitsExceeded` beyond).
4. **How Files starts**: `systemd-run --user --collect --slice=app-graphical.slice --expand-environment=no -- grassfield-files …`, a
   unit of the user manager and not a child of the service: it has the session's environment, none of the service's restrictions, and
   it outlives it. The startup id is passed as `XDG_ACTIVATION_TOKEN` when it looks like a token.
5. **The name in the session**
   - `grassfield-file-manager.service` (`Type=dbus`, `ConditionEnvironment=GRASSFIELD_SESSION=1`, part of
     `graphical-session.target`, restarted on failure, hardened) is started by the session's autostart, without waiting for it.
   - `grassfield-file-manager-name.service` (oneshot, same conditions) writes
     `$XDG_RUNTIME_DIR/dbus-1/services/org.freedesktop.FileManager1.service` and asks the bus to read its files again
     (`ReloadConfig`); stopped with the session, it removes the file and asks again. The runtime folder is read before `/usr/share`:
     a call that comes before the program is up, or after a crash, reaches Grassfield too.
   - In the Omarchy session neither unit starts and no file is left: Folio answers as before.
   - The program does not take the name from an owner that is already there; it waits for it to be free.
6. **Development**: the program refuses to run outside a Grassfield session, except on a private test bus (ADR-0019, as
   grassfield-portal).
7. **The shell shows files the same way**: Search's and the capture card's "show in folder" use `grassfield-files --select`, so the
   file is selected there too.

## Consequences
- One more small process for the length of the session. Its cost is measured in the pull request.
- The pull request asks for a security review of the program: it answers any application of the session.
- Checked on a private bus with `dbus-broker` 37 (Arch's default) and `dbus-daemon`: the runtime file wins over Folio's, and gives
  the name back when it is removed. To be seen on a real session (audit § 9, V1).
- A window of its own at each call, even when that folder is already open in Files: each Files window is its own process. Since ADR-0086, one
  process holds them all: the tab that shows the folder is used, and a window opens only when there is none.
