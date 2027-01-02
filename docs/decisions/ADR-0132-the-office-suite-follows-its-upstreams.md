# ADR-0132: The office suite follows its upstream projects

Status: Accepted (asked by the owner, Q-199; the plan accepted on 2027-01-02, Grassfield PDF added the same day, Q-200) · Date: 2027-01-02 · Decider: owner (the suite, the names, the layout, what is removed, the threshold); the lead, by delegation, for the way · Related: Q-163, Q-69, ADR-0055
(bundled apps, the model), ADR-0033 (the signed channel), ADR-0094 and ADR-0123 (José), ADR-0085 (Glance and LibreOffice), `docs/release/suite-plan.md`

Security review: wanted before the first package is published (D-7). Nothing in `grassfield` changes with this decision.

## Context

Grassfield Writer, Grassfield Tables and Grassfield Presenter start from WordCraft, GridCraft and DeckCraft (Rust, egui, MIT or Apache-2.0), which share the library `craft-libs`. Three facts decide how:

- They move fast: 0.9 on 2026-10-20, 0.22 for WordCraft ten weeks later. A fork that rewrites them stops receiving their fixes, and they are alpha software whose fixes we need.
- They belong to a family we are not part of: a Discord server, a launcher, a Nightly channel, an updater, downloads from GitHub.
- Their code is free, their brand is not. `docs/brand/LICENSE-brand.txt` asks whoever publishes a modified version to remove the ArtCraft marks, and allows saying in plain text that the work is based on WordCraft by the ArtCraft team.

## Decisions

- **D-1 One repository for each app, and one for the library.** Each is a fork on GitHub, so a change can be proposed upstream. ADR-0055 D-1 applies: nothing of them is copied into `grassfield`.
- **D-2 Names.** Packages `grassfield-writer`, `grassfield-tables` and `grassfield-presenter`; application ids `org.grassfield.Writer`, `org.grassfield.Tables` and `org.grassfield.Presenter`. Crates, modules and settings keys keep their upstream names, which nobody sees and
  which every merge would touch. No ArtCraft mark is shipped; About says what the app is based on.
- **D-3 One switch, not a rewrite.** What makes an app Grassfield's is behind one Cargo feature, `grassfield`, off by default and on in our package. Without it the program is the upstream one and its own tests pass unchanged; with it, our tests say what must be absent. A file is
  deleted only when nothing else needs it: the web app, the packaging and the workflows of the other systems.
- **D-4 No connection of its own.** With the feature, the app opens no connection unless the person asks for one: no update check, no language pack, no font catalogue. Updates are Software Update's (ADR-0055 D-4). Spelling reads the dictionaries of the system (`/usr/share/hunspell`).
- **D-5 Agents are off.** The local control channel stays closed until the person opens it in the app's options, and neither the ArtCraft Launcher nor its flag can open it. José may use it later, by an ADR of its own.
- **D-6 One version of the library.** The three apps pin the same commit of `craft-libs`. They pin the upstream repository as long as we change nothing in it, and ours from the first change. What serves everyone is proposed upstream; only what is Grassfield's own stays with us.
- **D-7 Following upstream.** Their `main` is merged into ours, never rebased. A pin in the signed channel moves only after the review of its diff by an agent other than the author (ADR-0055 D-5) and after the fidelity trial has passed again. The first pin is reviewed
  whole for what reads files from elsewhere, opens a socket or starts a program.
- **D-8 Optional, and after the 1.0.** `grassfield-desktop` does not depend on them. Nothing of them enters the product before the 1.0 (Q-163), and only if the fidelity trial passes: no content lost after saving, and at least 27 documents of 30 shown as well as with LibreOffice.
- **D-9 Grassfield PDF** (Q-200) follows D-1 to D-8, from PdfCraft: package `grassfield-pdf`, application id `org.grassfield.Pdf`, after Writer. Viewer stays the application that opens a PDF and offers Edit when this one is installed. Three differences.
  Its form is Grassfield's, not Acrobat's (R-0.4; the exception of Q-199 is not for it). Its trial has 30 real PDF files, with forms, signatures and scans, compared with Viewer. Its security review is its own, before the first package: a PDF comes from
  strangers and can hold scripts, which stay off until then; a redacted passage must be gone from the file, and a signature accepted by another program.

## Considered

- **LibreOffice with another look.** It is complete and proven, and stays the office program until Writer is ready. Its toolkit does not let us give it our menus, symbols and typeface without maintaining a second interface.
- **Writing the suite ourselves.** Years of work for the file formats alone.
- **Deleting everything we do not use**, the data model and the Python cells of GridCraft included: smaller programs, but a conflict at each merge. To be looked at again if upstream stops.
- **A patch series in the package** instead of forks: nothing to run or test between two versions.

## Consequences

- The programs are large: 277 MB for WordCraft 0.22.0, with its translations and fonts. The package says its size, and the second work item of the plan measures what the feature removes.
- Each merge from upstream brings back deleted files as conflicts, which are resolved by deleting them again.
- A new feature upstream may connect somewhere. The test of D-4 runs at each merge: the app is started without a network, and no attempt to reach one is accepted.
