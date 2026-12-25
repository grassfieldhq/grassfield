# ADR-0085: Glance shows office documents, made into pages by LibreOffice in a sandbox

Status: Proposed · Date: 2026-12-25 · Decider: owner (decision Q-69 of 25 December 2026: « oui, avec LibreOffice, dans un processus isolé,
sans réseau, borné en temps et en mémoire, après revue de sécurité »), means by the implementer · Related: cahier des charges R-6.13.3,
R-6.13.5, R-6.13.6, ADR-0035 (6-10 and 6-20 to 6-22, the print preview's confined child), ADR-0083, ADR-0084, Files audit of 25 December 2026,
E2.3 b) and line 46 of its grid · Number: 0085

## Context

A document of a word processor, a sheet or a presentation shows its card in Glance, never its content. LibreOffice, which Omarchy installs,
reads them all and can make a PDF of one without a window. But a document received by mail is an untrusted file (R-6.13.6), and LibreOffice
is a very large reader of very old formats: a flaw in one of them would run with the user's rights, on the user's files, from a press of Space.

## Decision

**The document is read by LibreOffice inside bubblewrap, and only pages come out.** `apps/preview/src/officesandbox.cpp` says how,
`officepreview.cpp` runs it. One at a time, only for the item shown, and only once the arrows have rested on it.

1. **What it sees**: `/usr`, the fonts and LibreOffice's own configuration, read only; a home folder that is empty; the document alone, under a
   name of ours, from a descriptor Preview opened (`--ro-bind-fd`): neither its path nor its folder. No other file of the user, no bus, no
   display, no sound, no variable of the session but the language.
2. **What it can write**: one folder in memory, 256 MiB. Nothing on the disk.
3. **No network**: a network namespace with nothing in it, and only local sockets (point 6).
4. **What comes out**: the PDF on the standard output, 64 MiB at most, written by Preview in a folder of its own of the session's runtime
   directory, which goes with it. Preview then shows it as any PDF (pdfium, no JavaScript).
5. **Bounded**: 20 s, then all of it is killed; the first 50 pages, and the view says so; a document of 64 MiB at most; in a scope of the user's
   systemd, 1.5 GiB of memory without swap and 96 tasks for the whole; for each process 1 GiB of data, 20 s of processor time, no core dump;
   the first choice of the kernel when memory runs out. It dies with Glance.
6. **Fewer calls to the kernel**: a seccomp list refuses what no document needs and what the flaws of kernels are found in: other user
   namespaces and mounts, tracing another process, keys, BPF, performance counters, `userfaultfd`, `io_uring`, modules, any socket that is not
   local, typing into a terminal. No capability, no new privilege.
7. **Nothing in the document runs**: macros, Python, active content and links to other files are off in the settings LibreOffice starts with.
   **LibreOffice does not choose what reads it**: the document's first bytes must be those of its type, and the filter of that type is named.
   Left to itself, it takes noise named `.docx` for a text, and could give a document to any of the hundred or so old formats it reads.
8. **Never without it.** No bubblewrap, no scope, a kernel without user namespaces, another processor than x86-64 or ARM64: Glance shows the card
   and says why. LibreOffice is never started on a document outside the sandbox.

LibreOffice is an optional dependency: without it the card says what it is missing. A document with a password shows its card.

## Set aside

- An allow-list of calls, as for the print preview: LibreOffice is not a program we build, its list would change with each of its versions, and a
  call missing from it would be a document that no longer shows.
- `systemd-run` with its own `ProtectSystem`, `PrivateNetwork`...: a user manager cannot apply most of them, and they protect rather than hide.
- Keeping the pages from one Glance to the next: a readable copy of a document would stay after the document is gone.
- One long page for each sheet of a workbook: a sheet of 20,000 rows took 19 s and gave a page 88 points wide. The sheets come as they print.
- Keeping LibreOffice running between two documents: the second document would be read by a process the first one may have taken.

## Consequences

- About 0.7 s for a letter, 1.4 to 1.8 s for a presentation full of pictures, 2.1 s for a workbook of 5 MB (measured in the bench of the
  audit). The card shows at once, with a line and "Preparing the pages…".
- A `.doc` that is a web page, or an `.xls` that is a CSV, keeps its card: rare enough, and its application still opens it.
- A flaw in LibreOffice leaves the attacker a process with no file, no network and 20 s to live; it can still send a hostile PDF to Preview, as
  any PDF received can.
- A font the user installed for himself is seen by the sandbox (its folder, read only).
- The security review reads `officesandbox.cpp` first, and `apps/confine.cpp`, which holds what it shares with the readers of ADR-0087.
