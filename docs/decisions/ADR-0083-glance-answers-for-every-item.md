# ADR-0083: Glance answers for every item, and opens it through Files

Status: Proposed · Date: 2026-12-25 · Decider: owner (the Files audit's line E1.3 and « ouvrir avec l'application par défaut passe
par le contrôle de Fichiers »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.5, R-6.13.6, ADR-0011 (what
Files opens), ADR-0082 (`--select`), Files audit of 25 December 2026, defect 3 (E1.3) · Number: 0083 (0078, 0080 and 0081 are taken by
branches not merged yet)

## Context

R-6.13.5: Glance answers for every item, with its content; failing that, a folder's summary; failing that, its icon, its size and a
button named after the application that opens it, and that button goes through Files' check before opening.

Before this, Space did nothing on a folder, on an item of a server or of the Trash, and on an application. A document Glance cannot
read ended in "There is no preview for this kind of file." and in a button to the Viewer, which said the same.

## Decision

1. **One card in place of a view** (`apps/preview/qml/ItemCard.qml`), in Glance and in the Viewer: the item's icon, name, kind and size,
   why its content is not shown, and for a folder how many items it holds, what they weigh and the first of them. It is made of what the
   file system says; nothing is decoded for it but the pictures among a folder's first items, by the bounded decoder the thumbnails use.
2. **The button is Glance's one header button** (Ctrl+O), whose name follows the item: "Open with Viewer" while the content shows,
   "Open with <application>" for a document Glance cannot show, "Open in Files" for a folder, "Show in Files" for the rest: a program, a
   launcher, an item no application opens. The Viewer has no such button in its toolbar, so its card carries it.
3. **Glance never opens an item itself.** It runs `grassfield-files --open -- <path>`, a new option of Files: the item is opened as a
   double-click in Files opens it, so `LaunchGuard` decides, by the content, when the button is pressed. A document its application opens
   needs no window of Files. Anything else (a sheet to answer, an archive to expand, a refusal to explain) opens the item's folder with
   the item selected, and the decision is asked there. Glance reads the same `LaunchGuard` only to name its button.
4. **The application's name** comes from KService (`KApplicationTrader::preferredService`), what Files asks. The preview links
   `KF6::Service`: already a dependency of the package, and 2 ms more at the start (20.6 to 22.7 ms, seven runs each, the audit's bench).
5. **What Files hands over**: the local file of an item of the Trash (read only: its folder or its archive cannot be opened from
   there), and every local item, folders included. An item of a server is not on this computer: Files says so and what to do, until line
   E3.6. An application has no content: Space shows its card (Ctrl+I).

## Set aside

- `xdg-open` or `gio open` from Glance: beside Files' check, which R-6.13.5 forbids.
- Reading `mimeapps.list` in the preview: a second answer to "which application?", and the session's own list (F-19) to follow twice.
- Asking Files for the name (`grassfield-files --opener`): a process for a label.
- Measuring a folder with KIO in the preview: `KF6::KIOCore` and its workers in a program that starts in 0.2 s, for one sum. The preview
  walks the folder itself, by the same rules (links not followed, a file with two names counted once), within 10 s, and says
  "more than" past them.

## Consequences

- `grassfield-files --open` is a public option: it does what a double-click does, never more.
- The arrows of a Glance go through every visible item of the folder, in Files' order, no longer through the kinds it can show only.
- The desktop's Space gets the same card: it hands its items to the same program.
