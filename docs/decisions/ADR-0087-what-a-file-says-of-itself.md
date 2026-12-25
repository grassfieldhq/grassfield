# ADR-0087: What a file says of itself is read apart from Files

Status: Proposed · Date: 2026-12-25 · Decider: owner (line E2.6 of the Files plan: « Appareil photo, durée, pages, commentaires, nom et
extension »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.5, R-6.13.6, R-6.13.12, ADR-0085 (the sandbox of the
office documents), ADR-0035 (6-10, the print preview's confined child), Files audit of 25 December 2026, E2.6 · Number: 0087

## Context

The card and the preview pane say an item's kind, size and dates. They do not say what the file itself carries: the camera of a photo and the
day it was taken, how long a film or a song lasts, how many pages a PDF has. That takes a reader for each kind of file, and the files are often
received (R-6.13.6). It also happens on a mere selection, with no press of a key that says "look at this one".

## Decision

**Files reads a photo's facts itself. A film, a song and a PDF are read by a program in a sandbox.** `apps/files/src/filefacts.cpp` says what is
read and how, `factsreader.cpp` does it, one file at a time, away from the interface.

1. **Photos**: Exif is a table of numbers and short texts. Files walks it (JPEG, PNG, WebP, HEIF and AVIF, TIFF and the raw formats built on
   it), 4 MiB read at most, every place the file names checked against its size. No picture is decoded for it.
2. **Films and songs**: `ffprobe`, which comes with `ffmpeg`, already a dependency. It is told which containers it may read, by name: a playlist
   or a list of segments, which names other files or addresses, is not one of them.
3. **PDF**: `grassfield-pdf-facts`, a program of thirty lines on QtPdf, already a dependency (Preview). It prints the pages, the title and the
   author as one line of JSON. Files never loads a PDF itself.
4. **The sandbox** is the one of ADR-0085, whose shared part moves to `apps/confine.cpp`: the namespaces, the list of kernel calls, the bounds of
   the process. These two see `/usr` and the file alone, from a descriptor Files opened after its own checks. They write nowhere, not even in memory.
   256 MiB of data and 5 s of processor for each of 4 processes at most, 8 s in all, an answer of 1 MiB at most.
5. **Never without it.** No bubblewrap, a kernel without user namespaces, another processor than x86-64 or ARM64: these rows are not there.
   Nothing is said: the person asked for nothing, and the item, its thumbnail and its card are all there.
6. **What a file says is text of a stranger**: one line, 200 characters, no control character, shown as names are (`DisplayName`).
7. **Only a regular file of a local disk**, as for Dimensions (`ImageSize::check`). A share or a FUSE mount is never read for this.

## Set aside

- KFileMetaData: one more library, and its plugins read every format inside the application that asks.
- `exiv2`, `taglib`, `poppler`: the same, and each a dependency of its own.
- `kio-extras`' thumbnailer, which already opens these files: it gives a picture, not facts.
- An option of `grassfield-preview` for the PDF: that program loads QtPdf only when it shows a PDF, and brings Qt Quick with it.
- Keeping the facts on disk: they are read in less than a tenth of a second, and a list of what someone's films are is one more thing to protect.

## Consequences

- About 70 ms for a film and 20 ms for a PDF, sandbox included (measured in the bench of the audit), 150 ms after the selection has stopped.
- No column nor sort by these facts: a folder of 5,000 films would start 5,000 programs. Grouping photos by the day they were taken (E3.3)
  can use the reader of point 1, which starts none.
- Preview's sandbox of ADR-0085 keeps every option it had; one shared function writes them, so both are reviewed at once.
- The security review reads `apps/confine.cpp`, then `FileFacts::command` and `ofPicture`.
