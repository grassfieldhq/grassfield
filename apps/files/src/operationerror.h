#pragma once

#include <QList>
#include <QString>
#include <QUrl>

class KJob;

// The one place that turns the cause of a failed operation into what the person reads (docs/specs/ui.md, "One wording per state":
// what did not happen, what was kept, what to do). KIO's errorString(), bsdtar's lines and udisks2's messages are developers'
// texts, with addresses, protocol and tool names in them: they go to the journal and behind Show Details, never in the sentence.
// sentence(), recognize() and the words of a place are pure (tests/unit/files/tst_operationerror.cpp).
namespace OperationError
{
// Where an operation writes, or reads: the volume or the server, by the name the person knows it by.
struct Place {
    QString root; // the mount point of a volume other than the system's ("" for the system's, or a server)
    QString device;
    QString name; // "CLE AWA", "nas" ("" for a folder of the system's volume)
    bool server = false;
    // Whether the volume is mounted no more, or another one is in its place. Reads the mount table; never true for a server.
    bool gone() const;
};
// The place of `url`, read from the mount table (a local path) or from the address.
Place placeOf(const QUrl &url);
// What to call the top of a removable volume that has no label (its folder bears a number); "" for anything else.
QString volumeTitle(const QUrl &url);

struct Facts {
    QString item; // the name of the item the error is about ("" when none is known)
    Place to; // the destination ("" for an operation that has none)
    Place from;
    bool moving = false;
    qint64 missing = -1; // bytes that lack at the destination, and that the whole operation takes (-1: unknown)
    qint64 total = -1;
    int done = 0; // files written before the failure, of `files` (0: nothing to say about it)
    int files = 0;
    bool retry = false; // the question has Try Again
    bool advice = true; // false: the cause alone, whoever tells it says what comes next
    QString said; // KIO's own text: some workers give no code of the kind of their error
};

// The kind of a server's error: kio_sftp has one code for all that goes wrong before it is connected, and libssh's words after it.
int serverError(int kioError, const QString &said);
// What to say for the error KIO gave (KIO::Error); never empty but for one the person asked for (stopped, cancelled).
QString sentence(int kioError, const Facts &facts);
// A volume that could not be opened (udisks2's error name and message), and one that could not be ejected (`busy`: something uses it).
QString mountFailure(const QString &name, const QString &errorName, const QString &message);
QString ejectFailure(const QString &name, bool busy);
// The facts of a finished `job`. `to` and `from` were read when it started: afterwards the volume may be gone. `amounts`: what it told while
// it ran (a paste tells none itself: its copy does), read from the job where they are not given.
struct Amounts {
    qint64 files = 0;
    qint64 filesDone = 0;
    qint64 bytes = 0;
    qint64 bytesDone = 0;
};
Facts factsOf(const KJob *job, const Place &to, const Place &from, const Amounts &amounts = {});

// The error behind a text of KIO's, whatever its language (KIO's questions give the text alone): the KIO::Error and the item it
// names, 0 when it is none of those an operation meets.
struct Recognized {
    int error = 0;
    QString subject;
};
Recognized recognize(const QString &text);

// The characters of `name` that FAT, exFAT and NTFS refuse, each once and in the order they are met; and the name with "_" in their place.
QString refusedCharacters(const QString &name);
QString acceptedName(const QString &name);
// The question for a name the destination refuses, and for a link where none can be: KIO's own explains buttons its dialog has.
QString refusedName(const QString &name, const Place &to);
QString refusedLink(const QString &name, const Place &to);
// The name in `text`, a message about an item of the local folder `folder` ("" when the folder is not in it).
QString nameIn(const QString &text, const QString &folder);
} // namespace OperationError
