// What Files says of an operation that failed (operationerror.h): a sentence for each cause, never KIO's own words nor an address, the
// cause found again in KIO's text whatever its language, and the names a stick refuses.
#include "kiopromptlogic.h"
#include "operationerror.h"
#include "volumelogic.h"

#include <QRegularExpression>

#include <KIO/Global>
#include <KIO/Job>
#include <KJob>

#include <gtest/gtest.h>

using namespace OperationError;

namespace
{
Place stick(const char *name = "CLE AWA")
{
    Place p;
    p.name = QString::fromLatin1(name);
    return p;
}
} // namespace

TEST(OperationErrorTest, EverySentenceIsWrittenForAPerson)
{
    static const QRegularExpression technical(QStringLiteral("://|KIO|kio|protocol|bugs\\.kde|errno|<[a-z]+>|bsdtar"));
    for (int code = KIO::ERR_CANNOT_OPEN_FOR_READING; code <= KIO::ERR_TRASH_NOT_AVAILABLE; ++code) {
        Facts f;
        f.item = QStringLiteral("film.mkv");
        f.to = stick();
        const QString s = sentence(code, f);
        if (code == KIO::ERR_USER_CANCELED || code == KIO::ERR_ABORTED) {
            EXPECT_TRUE(s.isEmpty()) << "stopped on purpose";
            continue;
        }
        EXPECT_TRUE(s.endsWith(QLatin1Char('.'))) << code << qPrintable(s);
        EXPECT_FALSE(technical.match(s).hasMatch()) << code << qPrintable(s);
    }
    EXPECT_TRUE(sentence(KJob::KilledJobError, Facts()).isEmpty());
}

TEST(OperationErrorTest, AStickTooSmallSaysWhatLacksAndNamesNoFile)
{
    Facts f;
    f.to = stick();
    f.total = 300'000'000;
    f.missing = 49'000'000;
    const QString s = sentence(KIO::ERR_DISK_FULL, f);
    EXPECT_TRUE(s.startsWith(QStringLiteral("“CLE AWA” lacks 49 MB to hold these items (300 MB in all)."))) << qPrintable(s);
    f.missing = -1;
    EXPECT_TRUE(sentence(KIO::ERR_DISK_FULL, f).contains(QStringLiteral("no room left on “CLE AWA”")));
}

TEST(OperationErrorTest, AFileTooLargeForTheStickSaysWhyAndWhatWasCopied)
{
    Facts f;
    f.item = QStringLiteral("film.mkv");
    f.to = stick();
    f.files = 5;
    f.done = 3;
    const QString s = sentence(KIO::ERR_FILE_TOO_LARGE_FOR_FAT32, f);
    EXPECT_TRUE(s.contains(QStringLiteral("“film.mkv” is larger than 4 GB")) && s.contains(QStringLiteral("“CLE AWA”"))) << qPrintable(s);
    EXPECT_TRUE(s.contains(QStringLiteral("Files copied before that: 3 of 5."))) << qPrintable(s);
    f.moving = true;
    EXPECT_TRUE(sentence(KIO::ERR_FILE_TOO_LARGE_FOR_FAT32, f).contains(QStringLiteral("the others are still in their folder")));
}

TEST(OperationErrorTest, AVolumeThatIsGoneIsTheCauseWhateverKioMet)
{
    Facts f;
    f.item = QStringLiteral("film.bin");
    f.to = stick();
    f.to.root = QStringLiteral("/run/media/nobody/CLE AWA"); // nothing is mounted there
    f.to.device = QStringLiteral("/dev/sdz1");
    ASSERT_TRUE(f.to.gone());
    const QString s = sentence(KIO::ERR_CANNOT_WRITE, f);
    EXPECT_TRUE(s.startsWith(QStringLiteral("“CLE AWA” was taken out, so the copy stopped."))) << qPrintable(s);
    EXPECT_TRUE(s.contains(QStringLiteral("originals are all still here")) && s.contains(QStringLiteral("eject it")));
    f.retry = true;
    EXPECT_TRUE(sentence(KIO::ERR_CANNOT_WRITE, f).endsWith(QStringLiteral("then press Try Again.")));
    EXPECT_FALSE(Place().gone());
}

TEST(OperationErrorTest, TheCauseIsFoundAgainInKiosText)
{
    // As KIO writes it, in the language in use.
    for (const int code : {KIO::ERR_CANNOT_WRITE, KIO::ERR_CANNOT_READ, KIO::ERR_ACCESS_DENIED, KIO::ERR_WRITE_ACCESS_DENIED, KIO::ERR_DISK_FULL, KIO::ERR_CONNECTION_BROKEN, KIO::ERR_CANNOT_DELETE}) {
        const Recognized r = recognize(KIO::buildErrorString(code, QStringLiteral("/run/media/awa/CLE AWA/film.bin")));
        EXPECT_EQ(r.error, code);
        EXPECT_EQ(r.subject, QStringLiteral("/run/media/awa/CLE AWA/film.bin"));
    }
    EXPECT_EQ(recognize(QStringLiteral("Something else entirely")).error, 0);
    EXPECT_EQ(recognize(QString()).error, 0);
}

TEST(OperationErrorTest, ANameTheStickRefusesIsAskedAboutInItsOwnTerms)
{
    EXPECT_EQ(refusedCharacters(QStringLiteral("100% sûr #1?.txt")), QStringLiteral("?"));
    EXPECT_EQ(refusedCharacters(QStringLiteral("10:30 a:b*?")), QStringLiteral(":*?"));
    EXPECT_EQ(acceptedName(QStringLiteral("100% sûr #1?.txt")), QStringLiteral("100% sûr #1_.txt"));
    EXPECT_EQ(refusedName(QStringLiteral("100% sûr #1?.txt"), stick()), QStringLiteral("“CLE AWA” doesn’t accept “?” in a name. Use the name “100% sûr #1_.txt” there?"));
    // KIO's message, as it comes in English and in French: the name is found by the folder.
    const QString folder = QStringLiteral("/run/media/awa/CLE AWA");
    EXPECT_EQ(nameIn(QStringLiteral("Could not create \"/run/media/awa/CLE AWA/a \"b\"?.txt\".\nThe destination filesystem (exFAT) disallows…"), folder), QStringLiteral("a \"b\"?.txt"));
    EXPECT_EQ(nameIn(QStringLiteral("Impossible de créer «\u00a0/run/media/awa/CLE AWA/sous/100% sûr #1?.txt\u00a0».\nLe système…"), folder), QStringLiteral("100% sûr #1?.txt"));
    EXPECT_EQ(nameIn(QStringLiteral("nothing of it"), folder), QString());
    EXPECT_TRUE(refusedLink(QStringLiteral("raccourci"), stick()).startsWith(QStringLiteral("“raccourci” is a link, and “CLE AWA” can’t hold links.")));
}

TEST(OperationErrorTest, AVolumeThatDoesNotOpenOrLeaveSaysWhy)
{
    EXPECT_TRUE(mountFailure(QStringLiteral("CLE"), QStringLiteral("org.freedesktop.UDisks2.Error.Failed"), QStringLiteral("Error mounting /dev/sda1: wrong fs type, bad option, bad superblock"))
                    .startsWith(QStringLiteral("“CLE” can’t be opened: it seems damaged. Nothing on it was changed.")));
    EXPECT_TRUE(mountFailure(QStringLiteral("CLE"), QStringLiteral("org.freedesktop.UDisks2.Error.NotAuthorizedDismissed"), QString()).contains(QStringLiteral("password")));
    EXPECT_TRUE(mountFailure(QString(), QString(), QStringLiteral("unknown filesystem type 'apfs'")).contains(QStringLiteral("format")));
    EXPECT_TRUE(ejectFailure(QStringLiteral("CLE"), true).contains(QStringLiteral("still in use")));
}

TEST(OperationErrorTest, OnlyAVolumesTopBearsTheVolumesName)
{
    for (const char *path : {"/", "/home", "/run/media/awa", "/run/media/awa/nothing here"})
        EXPECT_EQ(OperationError::volumeTitle(QUrl::fromLocalFile(QString::fromUtf8(path))), QString()) << path;
    EXPECT_EQ(OperationError::volumeTitle(QUrl(QStringLiteral("smb://nas/run/media/a/b"))), QString());
}

TEST(OperationErrorTest, AServerThatDoesNotAnswerIsNamedWithoutACodeOfItsKind)
{
    using KioPromptLogic::folderError;
    const QString host = QStringLiteral("pas-de-serveur.exemple");
    // kio_sftp's codes (163, 104) and libssh's words.
    EXPECT_TRUE(folderError(KIO::ERR_WORKER_DEFINED, host, QStringLiteral("Failed to resolve hostname pas-de-serveur.exemple (Name or service not known)"))
                    .startsWith(QStringLiteral("The server “pas-de-serveur.exemple” can’t be found.")));
    EXPECT_TRUE(folderError(KIO::ERR_INTERNAL, host, QStringLiteral("Connection refused")).startsWith(QStringLiteral("The server “pas-de-serveur.exemple” isn’t responding.")));
    EXPECT_EQ(folderError(KIO::ERR_INTERNAL), QStringLiteral("This folder can’t be shown.")) << "a folder of this computer";
    EXPECT_EQ(folderError(KIO::ERR_UNKNOWN_HOST), QStringLiteral("The server can’t be found."));
}
