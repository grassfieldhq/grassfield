# ADR-0088: Actions are programs the person puts in one folder

Status: Proposed · Date: 2026-12-25 · Decider: owner (line E3.4 of the Files plan: « Actions et scripts déclarés par l'utilisateur, revue de
sécurité »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.6, R-6.13.7, R-6.13.9, ADR-0011 (Files opens apps after a
question), ADR-0045, Files audit of 25 December 2026, E3.4 · Number: 0088

## Context

Quick Actions turn, convert and annotate pictures. Someone who wants a checksum, a watermark or an upload to their own server has no way to add it:
they open a terminal in the folder and type. The usual answers of other file managers are extensions loaded inside the application, or menus that any
installed package can add to.

Such an action is a program with the person's rights, started with a click, on files that often come from others.

## Decision

**An action is a program or a script that the person puts in `~/.local/share/grassfield/actions`.** Files reads that folder, and no other. It loads no
code in itself.

1. **Declared by its own comments**, when it is a script: `grassfield-name:` (also `grassfield-name[fr]:`), `grassfield-types:` (`image/*,
   application/pdf, inode/directory`) and `grassfield-items:` (`1`, `2+`, `1-5`), after `#` or `//`, in the first 4 KiB. Without them, the name is
   the file's and the action takes any item. There is no command line to write, so none to quote wrongly.
2. **Listed under Quick Actions**, after those of Files, when every selected item has one of its types. File > Quick Actions also opens the folder. The folder is
   made at that moment, for the person alone (0700), with a text that explains it and holds an example.
3. **It asks the first time, and each time the program has changed**: the same question as for a program that is opened, Cancel by default, with the name of the
   file and what the action can do. The answer is the approval of `launchguard`: it is bound to the file as it is (inode, time, size), so a copy, an
   archive or an update does not carry it.
4. **It is refused**, with the reason, when `launchguard` would not run it (a disguise, another computer's program, the rights of someone else, an
   Expand not done), when it belongs to another user, when others can write to it or to its folder, and when Files runs as root.
5. **What it gets**: the selected items as arguments, by their whole path, so none can be read as an option, and no shell in between. Its working folder is the
   home folder, as for any program Files starts: nothing planted beside the items is found by accident. The folder shown is in `GRASSFIELD_FOLDER`.
   Nothing on its input. Its own scope in a session.
6. **It is seen while it runs**: a line in the window of the transfers, with Stop, which ends the program and what it started in its group. When it fails, a
   sheet says so with the last lines it wrote, as plain text of a stranger. Files stays until it has ended, as for a copy.
7. **Not for** items on a server, in the Trash or in Applications, nor in an Open or Save panel.

## Set aside

- Extensions loaded in Files (a plug-in, a script engine): a fault or a bad one would hold the whole application, and see everything it holds.
- The service menus of other desktops and `/usr/share`: a package would add to this menu without the person.
- Desktop entries as declarations: their `Exec` has rules for quotes that are easily got wrong, and Files never runs one (ADR-0011).
- A sandbox for the actions: they are there to change the person's files with the person's tools. One would forbid the use, or promise what it does not hold. The question says
  what they can do instead.
- A list of actions to turn on in Settings: one more place to go, for the same consent.

## Consequences

- An action that is edited asks again. That is one press for its author, and the only sign for everyone else.
- What an action does is not in Undo. The question says it.
- The security review reads `useractions.cpp` (the folder, the declaration), `FilesApp::runUserAction` and `actionjob.cpp`.
