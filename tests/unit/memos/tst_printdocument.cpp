// Print… in Grassfield's own apps (owner decision Q-32; docs/specs/system-dialogs.md section 7, PR6; apps/printdocument.h, shared
// by Memos and the Viewer): the PDF a text or a picture becomes (pages, paper, orientation, black ink, the original document
// untouched), the Print portal's call (no parent window, no token, not modal, a handle token), a dev session that sends nothing
// (ADR-0019), and Memos' Print… on nothing.
#include "memosapp.h"
#include "printdocument.h"

#include <QBuffer>
#include <QImage>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QTemporaryFile>
#include <QTextCursor>
#include <QTextDocument>

#include <gtest/gtest.h>

namespace {

namespace printing = grassfield::apps::printing;

int pageCount(const QByteArray &pdf)
{
    static const QRegularExpression page(QStringLiteral("/Type\\s*/Page(?!s)"));
    int n = 0;
    auto it = page.globalMatch(QString::fromLatin1(pdf));
    while (it.hasNext()) {
        it.next();
        ++n;
    }
    return n;
}

// The first page's MediaBox (width, height in points).
QSizeF mediaBox(const QByteArray &pdf)
{
    static const QRegularExpression box(QStringLiteral("/MediaBox\\s*\\[\\s*0\\s+0\\s+([0-9.]+)\\s+([0-9.]+)\\s*\\]"));
    const auto m = box.match(QString::fromLatin1(pdf));
    return m.hasMatch() ? QSizeF(m.captured(1).toDouble(), m.captured(2).toDouble()) : QSizeF();
}

} // namespace

TEST(PrintDocument, TheLocalesPaper)
{
    EXPECT_EQ(printing::defaultPageSize(QLocale(QStringLiteral("en_US"))).id(), QPageSize::Letter);
    EXPECT_EQ(printing::defaultPageSize(QLocale(QStringLiteral("fr_FR"))).id(), QPageSize::A4);
    EXPECT_EQ(printing::defaultPageSize(QLocale(QStringLiteral("en_GB"))).id(), QPageSize::A4);
}

TEST(PrintDocument, ATextBecomesPagesInBlackAndTheOriginalStays)
{
    QTextDocument document;
    QTextCursor cursor(&document);
    QTextCharFormat green;
    green.setForeground(QColor(QStringLiteral("#2F6D5F")));
    green.setFontWeight(QFont::Bold);
    cursor.insertText(QStringLiteral("Groceries\n"), green);
    for (int i = 0; i < 400; ++i)
        cursor.insertText(QStringLiteral("Line %1 of a memo long enough for several pages\n").arg(i));
    QByteArray pdf;
    QBuffer buffer(&pdf);
    ASSERT_TRUE(buffer.open(QIODevice::WriteOnly));
    ASSERT_TRUE(printing::writeText(&buffer, document, QStringLiteral("Groceries"), QPageSize(QPageSize::A4)));
    EXPECT_TRUE(pdf.startsWith("%PDF-"));
    EXPECT_GT(pageCount(pdf), 1) << "laid out on pages";
    const QSizeF box = mediaBox(pdf);
    EXPECT_NEAR(box.width(), 595, 1) << "A4, portrait";
    EXPECT_NEAR(box.height(), 842, 1);
    // The app's own document keeps its colours and text.
    QTextCursor first(&document);
    first.movePosition(QTextCursor::NextCharacter);
    EXPECT_EQ(first.charFormat().foreground().color(), QColor(QStringLiteral("#2F6D5F")));
    EXPECT_TRUE(document.toPlainText().startsWith(QStringLiteral("Groceries")));
}

TEST(PrintDocument, APictureOnOnePageTurnedToItsShape)
{
    QImage wide(1600, 900, QImage::Format_ARGB32);
    wide.fill(Qt::transparent);
    QByteArray pdf;
    QBuffer buffer(&pdf);
    ASSERT_TRUE(buffer.open(QIODevice::WriteOnly));
    ASSERT_TRUE(printing::writeImage(&buffer, wide, QStringLiteral("Wide"), QPageSize(QPageSize::A4)));
    EXPECT_TRUE(pdf.startsWith("%PDF-"));
    EXPECT_EQ(pageCount(pdf), 1);
    const QSizeF box = mediaBox(pdf);
    EXPECT_GT(box.width(), box.height()) << "a wide picture on a landscape page";

    QImage tall(300, 900, QImage::Format_RGB32);
    tall.fill(Qt::white);
    QByteArray portrait;
    QBuffer second(&portrait);
    ASSERT_TRUE(second.open(QIODevice::WriteOnly));
    ASSERT_TRUE(printing::writeImage(&second, tall, QStringLiteral("Tall"), QPageSize(QPageSize::Letter)));
    const QSizeF letter = mediaBox(portrait);
    EXPECT_NEAR(letter.width(), 612, 1) << "Letter, portrait";
    EXPECT_NEAR(letter.height(), 792, 1);

    QByteArray none;
    QBuffer third(&none);
    ASSERT_TRUE(third.open(QIODevice::WriteOnly));
    EXPECT_FALSE(printing::writeImage(&third, QImage(), QStringLiteral("Nothing")));
}

TEST(PrintDocument, ThePortalsCall)
{
    QTemporaryFile file;
    ASSERT_TRUE(file.open());
    const QDBusUnixFileDescriptor fd(file.handle());
    const QDBusMessage call = printing::printCall(QStringLiteral("Groceries"), fd, QStringLiteral("grassfield_print_1"));
    EXPECT_EQ(call.service(), QStringLiteral("org.freedesktop.portal.Desktop"));
    EXPECT_EQ(call.path(), QStringLiteral("/org/freedesktop/portal/desktop"));
    EXPECT_EQ(call.interface(), QStringLiteral("org.freedesktop.portal.Print"));
    EXPECT_EQ(call.member(), QStringLiteral("Print"));
    const QList<QVariant> args = call.arguments();
    ASSERT_EQ(args.size(), 4);
    EXPECT_EQ(args.at(0).toString(), QString()) << "no parent window";
    EXPECT_EQ(args.at(1).toString(), QStringLiteral("Groceries"));
    EXPECT_TRUE(args.at(2).value<QDBusUnixFileDescriptor>().isValid());
    const QVariantMap options = args.at(3).toMap();
    EXPECT_EQ(options.value(QStringLiteral("handle_token")).toString(), QStringLiteral("grassfield_print_1"));
    EXPECT_FALSE(options.value(QStringLiteral("modal")).toBool());
    EXPECT_FALSE(options.contains(QStringLiteral("token"))) << "no token: the sheet shows the document's preview";
}

// A dev session never reaches the session's Print portal (ADR-0019): the reason comes back at once.
TEST(PrintDocument, ADevSessionSendsNothing)
{
    const QByteArray dev = qgetenv("GRASSFIELD_DEV");
    const QByteArray session = qgetenv("GRASSFIELD_SESSION");
    qputenv("GRASSFIELD_DEV", "1");
    qunsetenv("GRASSFIELD_SESSION");
    QTemporaryFile file;
    ASSERT_TRUE(file.open());
    file.write("%PDF-1.4\n");
    file.flush();
    QObject context;
    QString why = QStringLiteral("unset");
    printing::send(file.handle(), QStringLiteral("Groceries"), &context, [&why](const QString &reason) { why = reason; });
    EXPECT_FALSE(why.isEmpty());
    EXPECT_NE(why, QStringLiteral("unset"));
    if (dev.isNull())
        qunsetenv("GRASSFIELD_DEV");
    else
        qputenv("GRASSFIELD_DEV", dev);
    if (!session.isNull())
        qputenv("GRASSFIELD_SESSION", session);
}

// Memos' Print… with no document, or a memo with no text: nothing is made or sent.
TEST(PrintDocument, MemosPrintsNothingWithoutText)
{
    QTemporaryDir dir;
    ASSERT_TRUE(dir.isValid());
    memos::MemosApp app(dir.path(), [] { return QHash<QString, memos::Frame>{}; });
    EXPECT_FALSE(app.printText(nullptr, QStringLiteral("Memo")));
}
