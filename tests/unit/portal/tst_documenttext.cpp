// The reader of a file's text for Search (documenttext.h; ADR-0094 D-13, docs/specs/text-commands.md section 7): what it gives for a
// PDF, the two documents of a word processor and a text, how it says that it cannot read one, and that the process which reads is
// confined and holds the one file. The child is this binary, as grassfield-portal runs itself (tst_filechooser.cpp's main answers it).
#include <gtest/gtest.h>

#include "documenttext.h"

#include <KZip>

#include <QBuffer>
#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QTemporaryDir>
#include <QThread>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace grassfield::portal;

namespace {

struct Said {
    int code = -1;
    QStringList pages;
    QString end;
};

QStringList reader(const QString &path) { return {QStringLiteral("--document-text"), path}; }

Said readFile(const QString &path)
{
    QProcess child;
    child.start(QCoreApplication::applicationFilePath(), reader(path));
    Said said;
    if (!child.waitForFinished(20000) || child.exitStatus() != QProcess::NormalExit)
        return said;
    said.code = child.exitCode();
    said.pages = QString::fromUtf8(child.readAllStandardOutput()).split(QLatin1Char('\f'));
    said.end = said.pages.takeLast();
    return said;
}

// A PDF of one line a page ("Helvetica" is in every reader), its text as it is given: a page's content stream.
QByteArray pdf(const QList<QByteArray> &pages)
{
    QByteArray out = "%PDF-1.4\n";
    QList<qsizetype> at;
    const auto object = [&out, &at](const QByteArray &body) {
        at << out.size();
        out += QByteArray::number(at.size()) + " 0 obj\n" + body + "\nendobj\n";
    };
    QByteArray kids;
    for (qsizetype i = 0; i < pages.size(); ++i)
        kids += QByteArray::number(4 + 2 * i) + " 0 R ";
    object("<< /Type /Catalog /Pages 2 0 R >>");
    object("<< /Type /Pages /Kids [" + kids + "] /Count " + QByteArray::number(pages.size()) + " >>");
    object("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>");
    for (qsizetype i = 0; i < pages.size(); ++i) {
        object("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R >> >> /Contents "
               + QByteArray::number(5 + 2 * i) + " 0 R >>");
        const QByteArray stream = "BT /F1 12 Tf 14 TL 50 780 Td " + pages.at(i) + " ET";
        object("<< /Length " + QByteArray::number(stream.size()) + " >>\nstream\n" + stream + "\nendstream");
    }
    const qsizetype xref = out.size();
    out += "xref\n0 " + QByteArray::number(at.size() + 1) + "\n0000000000 65535 f \n";
    for (qsizetype offset : at)
        out += QByteArray::number(offset).rightJustified(10, '0') + " 00000 n \n";
    out += "trailer\n<< /Size " + QByteArray::number(at.size() + 1) + " /Root 1 0 R >>\nstartxref\n" + QByteArray::number(xref) + "\n%%EOF\n";
    return out;
}

class DocumentText : public ::testing::Test
{
protected:
    QTemporaryDir dir;

    QString write(const QString &name, const QByteArray &bytes)
    {
        const QString path = dir.filePath(name);
        QFile file(path);
        EXPECT_TRUE(file.open(QIODevice::WriteOnly));
        file.write(bytes);
        return path;
    }
    QString zip(const QString &name, const QList<QPair<QString, QByteArray>> &files)
    {
        const QString path = dir.filePath(name);
        KZip archive(path);
        EXPECT_TRUE(archive.open(QIODevice::WriteOnly));
        for (const auto &file : files)
            archive.writeFile(file.first, file.second);
        archive.close();
        return path;
    }
    QString docx(const QByteArray &body)
    {
        return zip(QStringLiteral("letter.docx"),
                   {{QStringLiteral("[Content_Types].xml"), "<Types/>"},
                    {QStringLiteral("word/document.xml"),
                     "<?xml version=\"1.0\"?><w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
                     "xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\"><w:body>"
                         + body + "</w:body></w:document>"}});
    }
    QString odt(const QByteArray &body, const QByteArray &type = "application/vnd.oasis.opendocument.text")
    {
        return zip(QStringLiteral("letter.odt"),
                   {{QStringLiteral("mimetype"), type},
                    {QStringLiteral("content.xml"),
                     "<?xml version=\"1.0\"?><office:document-content xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" "
                     "xmlns:text=\"urn:oasis:names:tc:opendocument:xmlns:text:1.0\" xmlns:table=\"urn:oasis:names:tc:opendocument:xmlns:table:1.0\">"
                     "<office:body><office:text>"
                         + body + "</office:text></office:body></office:document-content>"}});
    }
};

} // namespace

TEST_F(DocumentText, APdfPageByPage)
{
    const Said said = readFile(write(QStringLiteral("lease"), pdf({"(The rent is 640 \200 a month.) Tj T* (It is due on the 5th.) Tj", "(Second page) Tj"})));
    EXPECT_EQ(said.code, 0);
    ASSERT_EQ(said.pages.size(), 2);
    EXPECT_EQ(said.pages.at(0).trimmed(), QStringLiteral("The rent is 640 € a month.\nIt is due on the 5th."));
    EXPECT_EQ(said.pages.at(1).trimmed(), QStringLiteral("Second page"));
    EXPECT_EQ(said.end, QStringLiteral("GFDT1 pdf 2 2\n"));
}

// The kind is the content's: a PDF named as a text is read as one, and something else named .pdf is not.
TEST_F(DocumentText, TheNameSaysNothing)
{
    EXPECT_TRUE(readFile(write(QStringLiteral("note.txt"), pdf({"(Hidden) Tj"}))).end.startsWith(QStringLiteral("GFDT1 pdf")));
    const Said text = readFile(write(QStringLiteral("a.pdf"), "only words"));
    EXPECT_EQ(text.end, QStringLiteral("GFDT1 text 1 1\n"));
    EXPECT_EQ(text.pages, QStringList{QStringLiteral("only words")});
}

TEST_F(DocumentText, AWordDocument)
{
    const Said said = readFile(docx("<w:p><w:pPr><w:tabs><w:tab w:val=\"left\"/></w:tabs></w:pPr><w:r><w:t>Quote </w:t></w:r><w:r><w:t>n° 12</w:t></w:r></w:p>"
                                    "<w:p><w:del><w:r><w:delText>4 000 €</w:delText></w:r></w:del><w:ins><w:r><w:t>4 500 €</w:t></w:r></w:ins>"
                                    "<w:r><w:instrText>PAGE</w:instrText><w:tab/><w:t>net</w:t><w:br/><w:t>to pay</w:t></w:r></w:p>"
                                    "<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Tiles</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>20 m²</w:t></w:r></w:p></w:tc></w:tr></w:tbl>"
                                    "<mc:AlternateContent><mc:Choice><w:p><w:r><w:t>Once</w:t></w:r></w:p></mc:Choice><mc:Fallback><w:p><w:r><w:t>Once</w:t></w:r></w:p></mc:Fallback></mc:AlternateContent>"));
    EXPECT_EQ(said.code, 0);
    ASSERT_EQ(said.pages.size(), 1);
    EXPECT_EQ(said.pages.at(0), QStringLiteral("Quote n° 12\n4 500 €\tnet\nto pay\nTiles \t20 m² \t\nOnce\n"));
    EXPECT_EQ(said.end, QStringLiteral("GFDT1 word 1 1\n"));
}

TEST_F(DocumentText, AnOpenDocument)
{
    const Said said = readFile(odt("<text:tracked-changes><text:p>old words</text:p></text:tracked-changes><text:h>Lease</text:h>"
                                   "<text:p>Rent:<text:s text:c=\"2\"/><text:span>640 €</text:span><office:annotation><text:p>a remark</text:p></office:annotation> a month</text:p>"
                                   "<table:table><table:table-row><table:table-cell><text:p>Deposit</text:p></table:table-cell><table:table-cell><text:p>1 280 €</text:p></table:table-cell></table:table-row></table:table>"));
    EXPECT_EQ(said.code, 0);
    ASSERT_EQ(said.pages.size(), 1);
    EXPECT_EQ(said.pages.at(0), QStringLiteral("Lease\nRent:  640 € a month\nDeposit \t1 280 € \t\n"));
}

TEST_F(DocumentText, ATextInWhatItIsWrittenWith)
{
    EXPECT_EQ(readFile(write(QStringLiteral("a.txt"), "caf\xc3\xa9")).pages, QStringList{QStringLiteral("café")});
    EXPECT_EQ(readFile(write(QStringLiteral("b.txt"), "caf\xe9")).pages, QStringList{QStringLiteral("café")});
    EXPECT_EQ(readFile(write(QStringLiteral("c.txt"), QByteArray("\xff\xfe" "c\0a\0", 6))).pages, QStringList{QStringLiteral("ca")});
    // A form feed parts pages: one in the text is a line break.
    EXPECT_EQ(readFile(write(QStringLiteral("d.txt"), "one\ftwo")).pages, QStringList{QStringLiteral("one\ntwo")});
    EXPECT_EQ(readFile(write(QStringLiteral("e.txt"), "")).pages, QStringList{QString()});
}

TEST_F(DocumentText, WhatItCannotReadIsSaid)
{
    EXPECT_EQ(readFile(write(QStringLiteral("a.pdf"), "%PDF-1.4\nnothing")).code, int(DocumentExit::Damaged));
    EXPECT_EQ(readFile(write(QStringLiteral("a.png"), QByteArray("\x89PNG\r\n\x1a\n\0\0", 10))).code, int(DocumentExit::Kind));
    EXPECT_EQ(readFile(zip(QStringLiteral("photos.zip"), {{QStringLiteral("a.txt"), "words"}})).code, int(DocumentExit::Kind));
    EXPECT_EQ(readFile(odt("<text:p>x</text:p>", "application/vnd.oasis.opendocument.spreadsheet")).code, int(DocumentExit::Kind));
    // A password, as Office and LibreOffice write it: a file of Word 97's kind whose directory names the package, and an OpenDocument whose
    // manifest says how its parts are encrypted.
    QByteArray old = QByteArray("\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1", 8) + QByteArray(504, '\0');
    old[30] = 9;
    old[48] = 1;
    old += QByteArray(512, '\0');
    EXPECT_EQ(readFile(write(QStringLiteral("old.doc"), old + QByteArray("W\0o\0r\0d\0", 8))).code, int(DocumentExit::Kind));
    const QByteArray package = QByteArray::fromHex("45006e0063007200790070007400650064005000610063006b00610067006500");
    EXPECT_EQ(readFile(write(QStringLiteral("locked.docx"), old + QByteArray(128, '\0') + package)).code, int(DocumentExit::Password));
    EXPECT_EQ(readFile(write(QStringLiteral("cut.docx"), old.left(20))).code, int(DocumentExit::Kind));
    EXPECT_EQ(readFile(zip(QStringLiteral("locked.odt"),
                           {{QStringLiteral("mimetype"), "application/vnd.oasis.opendocument.text"},
                            {QStringLiteral("content.xml"), "\x9d\x01"},
                            {QStringLiteral("META-INF/manifest.xml"), "<manifest:file-entry><manifest:encryption-data/></manifest:file-entry>"}}))
                  .code,
              int(DocumentExit::Password));
    EXPECT_EQ(readFile(write(QStringLiteral("b.docx"), "PK\x03\x04 cut")).code, int(DocumentExit::Damaged));
    EXPECT_EQ(readFile(docx("<w:p><w:r><w:t>never closed")).code, int(DocumentExit::Damaged));
    EXPECT_EQ(readFile(dir.filePath(QStringLiteral("missing"))).code, int(DocumentExit::Absent));
    EXPECT_EQ(readFile(dir.path()).code, int(DocumentExit::Absent));
    // A pipe with the name of a document: never waited for.
    const QString pipe = dir.filePath(QStringLiteral("pipe.txt"));
    ASSERT_EQ(::mkfifo(QFile::encodeName(pipe).constData(), 0600), 0);
    EXPECT_EQ(readFile(pipe).code, int(DocumentExit::Absent));
    EXPECT_EQ(readFile(QStringLiteral("a.txt")).code, int(DocumentExit::Usage)) << "a path from the root only";
}

// Too long: its start, and the end says that there was more.
TEST_F(DocumentText, ALongTextIsCutAndSaysSo)
{
    const Said said = readFile(write(QStringLiteral("long.txt"), QByteArray(int(kMaxDocumentText) + 10, 'a')));
    EXPECT_EQ(said.code, 0);
    ASSERT_EQ(said.pages.size(), 1);
    EXPECT_EQ(said.pages.at(0).size(), kMaxDocumentText);
    EXPECT_EQ(said.end, QStringLiteral("GFDT1 text 1 2\n"));
    // A small file that unfolds to far more than is ever read.
    const Said unfolded = readFile(docx("<w:p><w:r><w:t>" + QByteArray(40 << 20, 'a') + "</w:t></w:r></w:p>"));
    EXPECT_NE(unfolded.code, -1) << "it ends by itself";
    if (unfolded.code == 0)
        EXPECT_LE(unfolded.pages.at(0).size(), kMaxDocumentText);
}

// The process that reads: under the seccomp list, with no new privilege, a session of its own, and the one file open beside its input,
// output and error. Its output is not read, so it waits with the text in its hands.
TEST_F(DocumentText, TheReaderIsConfinedAndHoldsOneFile)
{
    const QString path = write(QStringLiteral("long.txt"), QByteArray(1 << 20, 'a'));
    const QString other = write(QStringLiteral("other.txt"), "theirs");
    // A descriptor that a careless parent leaves open.
    const int leaked = ::open(QFile::encodeName(other).constData(), O_RDONLY);
    ASSERT_GE(leaked, 0);
    QProcess child;
    child.start(QCoreApplication::applicationFilePath(), reader(path));
    ASSERT_TRUE(child.waitForStarted());
    const QString proc = QStringLiteral("/proc/%1/").arg(child.processId());
    QByteArray status;
    for (QDeadlineTimer wait(10000); !wait.hasExpired(); QThread::msleep(20)) {
        QFile file(proc + QStringLiteral("status"));
        if (!file.open(QIODevice::ReadOnly))
            break;
        status = file.readAll();
        if (status.contains("Seccomp:\t2") && status.contains("State:\tS"))
            break;
    }
    EXPECT_TRUE(status.contains("Seccomp:\t2")) << status.toStdString();
    EXPECT_TRUE(status.contains("NoNewPrivs:\t1"));
    EXPECT_EQ(::getsid(pid_t(child.processId())), pid_t(child.processId()));
    QStringList open;
    const QDir fds(proc + QStringLiteral("fd"));
    for (const QString &fd : fds.entryList(QDir::Files | QDir::System | QDir::Hidden | QDir::NoDotAndDotDot))
        open << QFileInfo(fds.filePath(fd)).symLinkTarget();
    EXPECT_TRUE(open.contains(path)) << open.join(QLatin1Char(' ')).toStdString();
    EXPECT_FALSE(open.contains(other));
    QFile limits(proc + QStringLiteral("limits"));
    ASSERT_TRUE(limits.open(QIODevice::ReadOnly));
    const QByteArray said = limits.readAll().simplified();
    EXPECT_TRUE(said.contains("Max cpu time 10 10 seconds")) << said.toStdString();
    EXPECT_TRUE(said.contains("Max core file size 0 0 bytes"));
    child.kill();
    child.waitForFinished();
    ::close(leaked);
}
