# ADR-0086: one process holds the windows of Files, and finds them again at its next start

Status: Proposed · Date: 2026-12-25 · Decider: owner (the Files audit's line E2.4: « Fenêtres et onglets rouverts ; un seul processus pour
toutes les fenêtres »; « une copie survit toujours à la fermeture de la fenêtre, puis l'application s'arrête »), means by the implementer ·
Related: cahier des charges R-6.13.2, R-6.13.7, R-6.13.10, R-6.13.12, ADR-0019, ADR-0026, ADR-0051 D-2 (the same rule for Memos), ADR-0082,
ADR-0083, ADR-0084 · Number: 0086

## Context

Each start of Files is a process of its own: from the Dock, from a folder on the desktop, from "Show in folder". Two windows opened that way do
not know each other: a tab cannot go from one to the other, Merge All Windows leaves one out, Reopen Closed Tab forgets, each has its copies
and its Undo. Three windows as three processes take 427 MB, 335 in one (PSS, 40 files each, the audit's bench, drawn without a graphics
card). And nothing remembers what was open.

## Decision

### A. One process

1. **The first Files takes a name on the session's bus**, `org.grassfield.Files`; a later start hands over what it was asked to show, and
   leaves. The pattern is the one of Settings, the Store, Activity and Memos (`apps/files/src/filesinstance.h`): a run with its own state
   directory, or a development run, has a name of its own.
2. **`Show(as addresses, s how, s token)`**: `windows` (a window for each folder; a new window when there is no address), `select` (each item
   selected in its folder) or `info` (its card). **There is no way to open a document over the bus**: an address that comes from another
   application is shown, never opened (R-6.13.2). At most 1000 addresses, each a valid absolute one; the rest is refused with an error.
3. **`select` uses the tab that already shows the folder**, brought forward, instead of a second window on the same place.
4. **`--open`** (Glance's button, ADR-0083) is not handed over, for the reason of point 2: it stays a process that hands the document to its
   application and ends. Where it has to ask or to say something, its window is its own, and is not remembered (B).
5. **A Files that does not answer within 5 s** is not waited for: the new one runs by itself, without the name. A window always comes. When
   the first one wakes up, it shows what it was asked too.
6. **The end does not change**: with its last window closed, Files goes on until its copies are done, then stops. A start in between reaches the
   same process.
7. A terminal that closes does not take the windows opened from elsewhere with it (`SIGHUP` is ignored).

### B. The windows and tabs come back

1. **Started for itself** (the Dock, the Apps panel, without an address), Files opens the windows it had: their tabs, the one shown, each tab's
   place and view, each window's size. The order and the columns are the folder's own already. Where a window goes on the screen is the
   compositor's.
2. **Started for an address**, it shows that address only. The windows of last time wait: they come with the first start without an address,
   and nothing replaces them before. So "Show in folder" from a browser neither opens yesterday's five windows, nor forgets them.
3. **What is remembered is what was open when Files stopped.** Windows are written down 2 s after a change, and a window closed is only
   forgotten after that delay: all the windows that a logout, Close All or a crash takes together come back; a window closed on its own, while
   others stay, does not. The last window closed comes back: it is where the person was.
4. **Nothing is waited for** (R-6.13.12): the tabs behind are listed when they are first shown, and a place that is gone, or a disk that is not
   there, says so in its tab. Its existence is not checked first: on a server that does not answer, that alone would hold Files back.
5. **A search comes back as the folder it was made in**: it is not run again without being asked. A password in an address is never written.
6. **A start that fails does not repeat itself**: the file is marked while it is read back. If Files stopped before it was well, the next start
   opens the default window.
7. The file is `files-windows.json` in Grassfield's state directory, readable by the person only, 20 windows of 50 tabs at most.

## Set aside

- A service that stays for the length of the session: Files would use 200 MB with no window, to save the time of its start.
- Activation by the bus (`DBusActivatable`): the Dock, the desktop and uwsm start commands; two ways to start the same program, for no gain.
- Reopening everything at each start, even for an address: one downloaded file shown would bring all of yesterday's windows.
- The compositor's session protocol: it is not in the version of Hyprland that Omarchy ships.

## Consequences

- Tabs go from any window to any other; Undo, copies and closed tabs are common to all.
- A crash takes every window of Files. B brings them back.
- The first Files gives its environment to all the windows (a terminal's variables, if it was started there).
- A day that starts with "Show in folder" keeps nothing until Files is started for itself: the windows of the day before still wait. The price
  of point 2.
- What opens at the start (what was open, the home folder, another) becomes a setting with E2.5.
