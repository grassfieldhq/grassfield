# ADR-0072: Grassfield's own apps print through the Print portal

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-10 · Decider: owner (decision Q-32, 10 December: "Fichier › Imprimer… et Super+P dans la
Visionneuse et Mémos, sur la feuille d'impression recomposée"), design by the apps engineer · Related: ADR-0035 D-7 (the
Print portal and its sheet), ADR-0019 (run mode), ADR-0068 · Number: 0072 (the next free number: `docs/decisions/` ends at
ADR-0071; renumber at merge if another change took it)

## Context

Q-32 asks for File › Print… and Super+P in the Viewer (`apps/preview`) and in Memos (`apps/memos`), on the print sheet
recomposed after the UI audit of 2026-12-09 (10.4, Q-35). That sheet lives in grassfield-portal (`apps/files/qml/PrintSheet.qml`,
made by `FilePanels.qml` for `org.freedesktop.impl.portal.Print`); it already shows a document an application sends first
(Print with no token: the document's preview, Print, Save as PDF…, Open in Viewer; ADR-0035 step 6b). It talks to CUPS off the
GUI thread, keeps Last Used Settings, and confines the page renderer. Neither app prints today.

## Decision

1. **The apps are clients of the Print portal**, as any application is: they call `org.freedesktop.portal.Print.Print` on
   `org.freedesktop.portal.Desktop` (session bus) with the document as a file descriptor and no token, so xdg-desktop-portal
   hands it to grassfield-portal, whose sheet opens with the preview. No app links CUPS, embeds the sheet or talks to
   grassfield-portal directly; the sheet, its CUPS work and its security properties stay in one place.
2. **The document is a PDF**, the one kind grassfield-portal prints itself (ADR-0035 6-4): the Viewer sends a PDF file as it
   is (opened read-only); a picture and a text (Markdown rendered, its pictures left out) are made into a PDF on a worker
   thread; Memos lays the memo's own document out (its styles kept, the text in black). The PDF of a picture or a text is a
   private temporary file (0600), removed as soon as its descriptor is handed over: the portal reads the descriptor, never a
   path. Paper: Letter where the locale measures in US units, else A4, 18 mm margins; the sheet then takes the printer's.
3. **One shared header**, `apps/printdocument.h` (Qt Gui and Qt DBus, which both apps already link): the PDF writers, the
   portal call and its sending. Header-only, as `apps/shortcutstyle.h` and `apps/runmode.h`.
4. **No parent window** is passed: the apps do not export their toplevel (xdg-foreign) today, so the sheet opens on its own,
   centred, not modal over the app. Exporting it is a later change in `apps/windowchrome.h`.
5. **Dev guard** (ADR-0019): in a dev session nothing reaches the session's Print portal (the owner's real printers); the
   reason goes to the journal and the app's failure path.
6. **Keys**: Super+P, written `Meta+P` for Qt (Super reaches a Wayland client as Qt's Meta); the compositor binds no Super+P
   (`config/hypr/grassfield/bindings.lua`, `forwarding.lua`). The menu item carries the same sequence, which DBusMenu exports
   as Super+P.

## Consequences

- No new dependency, service, language or directory; QtDBus moves into Memos' core library (it was in its executable).
- A print that cannot reach the sheet: the Viewer shows an alert ("Can’t print"); Memos writes the journal only (a memo has no
  room for an alert of its own; `MemosApp.printFailed` is there for a later notice).
- The sheet is not attached to the app's window until the apps export their toplevel (decision 4).
- Evidence: `tests/unit/memos/tst_printdocument.cpp` (the PDFs, the call, the dev guard), `tests/unit/preview/tst_previewapp.cpp`
  (PrintsPicturesPdfsAndTextsOnly), `tests/unit/tst_previewviewer.qml` and `tst_memos.qml` (the menu items and Super+P). The
  path through the real frontend and grassfield-portal in a nested session is the integrator's (not verified).

## Alternatives considered

- Embedding `PrintSheet.qml` in each app with its own CUPS host: two copies of the CUPS, Last Used Settings and confinement
  work, against ADR-0035's one sheet.
- `QPrintDialog` (Qt Print Support): another toolkit's dialog, not Grassfield's sheet, and a new module.
