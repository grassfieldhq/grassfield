// The text of one file of the person's, for Search (ADR-0094 D-13, slice 5.3; docs/specs/text-commands.md section 7): run by the shell as
// "grassfield-portal --document-text <path>", an action of the person on a file that Search found.
//
// A file can come from anyone, and what reads it is large (pdfium, a zip and an XML reader): it is never read in the shell. This
// child is the print preview's (printpreview.h; ADR-0035 6-10 and 6-20 to 6-22), with the same confinement:
// - it opens the file itself, once, read-only, and only a regular one; it keeps no other descriptor than that one, its input, output and
//   error, no variable of the environment but the locale's, no terminal; at most 512 MiB of data and 10 s of CPU;
// - before it reads a byte of the file it restricts itself (confineRenderer: Landlock, then the seccomp allow-list): no other file of
//   the person's, no network, no program. When that cannot be done, it reads nothing.
//
// On its output, in UTF-8: the pages, each ended by a form feed (a file without pages is one), then "GFDT1 <kind> <pages read> <pages>".
// The kind is told by the content, never by the name.
#pragma once

#include <QByteArray>
#include <QString>

#include <functional>

class QIODevice;

namespace grassfield::portal {

// Its exits.
enum class DocumentExit {
    Read = 0,
    Damaged = 1,
    Usage = 2,
    // The kernel cannot confine it.
    Unconfined = 3,
    Password = 4,
    // Not a PDF, not a text document (.docx, .odt), not a text.
    Kind = 5,
    // No such file, or not one that can be read.
    Absent = 6,
};

// The longest text it gives, in UTF-16 units: about 700 dense pages. It stops there and says so ("pages read").
constexpr qsizetype kMaxDocumentText = 2'000'000;

bool isDocumentTextInvocation(int argc, char **argv);
int documentTextMain(int argc, char **argv);

// Reads `input` (seekable) and gives each page to `page` until it returns false; `kind` ("pdf", "word" or "text"), `read` and `total`
// (pages) say what was done. Exposed for the tests; the child calls it once it is confined.
DocumentExit readDocument(QIODevice &input, const std::function<bool(const QString &)> &page, QByteArray &kind, int &read, int &total);

} // namespace grassfield::portal
