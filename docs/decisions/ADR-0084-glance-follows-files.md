# ADR-0084: a Glance and the window of Files that opened it follow each other

Status: Proposed · Date: 2026-12-25 · Decider: owner (the Files audit's line E2.3 a: « plein écran, planche, sélection de Fichiers qui
suit »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.5, R-6.13.6, R-6.13.9, ADR-0011, ADR-0083 (Glance answers
for every item), Files audit of 25 December 2026, grid lines 48 and 49, FP-45 · Number: 0084 (0078, 0080 and 0081 are taken by
branches not merged yet)

## Context

Files started `grassfield-preview --glance` detached and forgot it. The arrows of the Glance then went through the folder while the
selection in Files stayed on the first item: closing the Glance lost the place found. The Glance listed the folder again by itself, in the
order of the global settings: not the folder's own order, nor its groups, nor the results of a search, nor the items unfolded in place.
Space on another item opened a second Glance over the first.

## Decision

1. **Files holds the Glance it opened** (`apps/files/src/glancelink.cpp`): one for all its windows, started with `--glance --follow`. Space
   and Ctrl+Y close it, as Space in the Glance does; Space on a selection of another tab shows that one in the same Glance. It closes with
   its tab: it is a look at what the tab shows, not a document.
2. **They speak on the process's own pipes**, one line of JSON at a time (`apps/glancewire.h`, one copy for the two programs). Files says
   which items the arrows go through, in the order its window shows them, and which one to show; Glance says which one it went to. No name
   on the session bus, no socket, no file: nobody else can speak on it.
3. **One item selected**: the arrows go through what the window shows around it, at most 200 items, sent again as they near an end; the
   selection of Files goes with them. **Several selected**: the arrows go through these and "n of N" counts them; the selection stays, and
   the window's keyboard goes to the item shown. More than 200: Files says how many Glance shows (R-6.13.3).
4. **The last word wins.** Files numbers its messages and Glance's reports carry the number it read last: a report older than the last item
   Files asked for is dropped. Files takes a report only of an item it gave.
5. **Neither trusts the other's paths**: Glance checks each as it checks its command line (this computer only, nothing under `/proc`, `/sys`
   or `/dev`), and still opens nothing itself (ADR-0083).
6. **Without its pipe it is the Glance of before**: the items are on the command line too. The desktop, and a launcher that keeps a
   program's input for itself, get the folder's own list.
7. **Full screen** (F, F11, a button of the header) and **the contact sheet** (G, Ctrl+Return, a button: every item of the list as a
   picture and a name) are the Glance's own, with or without Files. Esc goes back one step: from the sheet to the item, from full screen
   to the window, then closes. Space always closes.

## Set aside

- A service on the session bus: a name to own, an interface to keep, and any application could move the selection of Files.
- Glance reading the per-folder settings (`files-views.json`) to order the folder itself: a second implementation of the order, and never
  the results of a search.
- Alt+Space in Files to open in full screen: Omarchy gives that key to dictation. Space then F is as short.
- A Glance that outlives its tab: its selection and its order would point at nothing.

## Consequences

- `--follow` is not a public option (it is not in `--help`): only Files gives it.
- A Glance that crashes is said in the window of Files; nothing said so before.
- The office preview (E2.3 b) and the preview of remote items (E3.6) reach the same Glance by the same list.
