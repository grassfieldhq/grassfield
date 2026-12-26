# ADR-0093: A document of a server is worked on in a copy that goes back by itself

Status: Proposed · Date: 2026-12-26 · Decider: owner (the second audit of 1.0.0-rc15, S2-16), design by the Files operations lot ·
Related: ADR-0011 (what Files opens), ADR-0035 (no KDE dialog in the session), ADR-0074 (what asks for attention) · Touches Files, one
session unit, the package

## Context

A person opens `rapport.odt` on a server in Files, writes, saves, closes. Most apps read files of this computer only, so KIO started them
through `kioexec`, on a copy in its cache. After each save a KDE window asked whether to send the changes; "Yes" then failed (the file
exists on SMB, "cancelled" on SFTP), and the copy was deleted with the app: the work was nowhere (seen on the screen, twice on SMB and
once on SFTP).

The package now depends on `kio-fuse`, which gives an app a path that is the server's. It repairs the usual case, not the promise that
what was written is never lost: an app that closes its file without asking for it to be written (`fsync`) is told that all is well, the
failure to send goes to a log, and the bytes live in a nameless temporary file of that process; and where a place can't be mounted
KIO still falls back to `kioexec`.

## Decision

1. **Files makes the copy, and Files sends it back.** Opening a document of a server (`ServerDocuments::isOnServer`) with an app that does
   not read addresses itself downloads it into a folder of its own, `~/.local/share/grassfield/server-documents/<id>/`, under its own
   name, private to the person, and opens that. An app that says it reads that kind of address (`X-KDE-Protocols`: a player) gets the address, so
   that a film plays at once. `kioexec` is never reached from Files.
2. **Each save goes back a moment later, without a question.** One process, `grassfield-files --server-documents`
   (`grassfield-server-documents.service`), watches the copies and sends what changed. It is not Files' window: closing Files changes nothing.
   Files starts it when it opens such a document, the session starts it when an earlier one left something to send, and it ends when no
   copy is left. What an app saves beside the document ("Save As", "Export") goes to the document's folder on the server.
3. **Nothing is deleted before the server gave it back.** After each save the server's file is read again and compared (SHA-256), and the
   record beside the folder keeps the digest. A copy goes only when that is what it holds and the session it was opened in is over. Where a
   place may be written and not read, the length it reports is all the proof there is. A copy that
   can't be sent is tried again (15 s, then longer, at most every 5 minutes), also after a restart, and a notification says once why, and offers
   Show Document (its folder) and Try Again. A folder in which an app that stopped short left something newer than the documents, to
   recover the work, is kept.
4. **Nobody's work is written over.** When the server's file is not the one that was read (its size or its time changed), this version is
   saved beside it, "rapport (my version of 2026-12-26 10-30-05).odt", and both are said.
5. **No question by itself.** Only a save, or Try Again, may bring the server's password question; the automatic tries carry KIO's `no-auth-prompt`. What only Files can
   ask (whether an unknown server is the right one, a certificate), and a password that lacks once the server is back (SMB says "denied"),
   is said in the notification, whose button opens the server in Files; the next try then goes through.

6. **A server that can't prove who it is gets nothing by itself on another network.** SFTP has the server's key and WebDAV over https its
   certificate; with SMB, FTP and WebDAV over http any computer of the network may answer for the server's name. For those, Files keeps
   with the copy the network the document was opened on (`networkplace.h`: a digest of the connection's profile in NetworkManager and of
   its gateway's hardware address; for a wireless network without a key, of that very stay as well), and the document goes by itself only
   while every connection in use was in use then. Elsewhere nothing is sent and the server is not even asked: a notification says that
   the document waits, and Send to "nas" Anyway sends that version once. Its copy then stays until its own network has given it back.
   Coming back is noticed at once (NetworkManager's signal). Opening the document again in Files, once nothing of it waits, makes the
   present network its own.

## Consequences

- A router replaced, a cable instead of the wireless network, a VPN switched on: another network, and one press on Send. A question too
  many was preferred to a document given to the wrong computer.
- Each save is read back: twice the traffic of the save.

- A large document is downloaded whole before it opens, with its progress and Stop, as `kioexec` did.
- The app's title shows a path of this computer. Its "recent files" list does too: the document opened from there after the session is over
  is not found, and Files opens it again from the server.
- Programs are still refused: the copy is looked at again by its content before it is opened (`LaunchGuard`).
- `kio-fuse` stays a dependency for what is not opened by Files (another KDE app, a portal's document).

## Undo

Remove the unit and `serverdocuments.*`, and hand the address to `KIO::OpenUrlJob` again: `kio-fuse` then carries the usual case.
