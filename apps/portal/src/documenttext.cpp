#include "documenttext.h"

#include "printpreview.h"

#include <KZip>

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QPdfDocument>
#include <QPdfSelection>
#include <QStringDecoder>
#include <QXmlStreamReader>
#include <QtEndian>

#include <fcntl.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#include <csignal>
#include <cstdlib>
#include <cstring>
#include <memory>

namespace grassfield::portal {

namespace {

constexpr rlim_t kDataBytes = rlim_t(512) << 20;
// It stops by itself before the limit on its CPU time ends it, with the pages it has read.
constexpr rlim_t kCpuSeconds = 10;
constexpr int kReadMs = 8000;
// The most that is read of a text, and that a compressed document may unfold to.
constexpr qint64 kMaxTextBytes = qint64(8) << 20;
constexpr qint64 kMaxXmlBytes = qint64(128) << 20;
constexpr qint64 kMaxManifestBytes = qint64(1) << 20;

// Words that a PDF cuts at the end of a line hold U+FFFE there (pdfium's sign for that hyphen); the other signs it gives that are no
// character go.
QString pageText(QString text)
{
    text.replace(QStringLiteral("\r\n"), QStringLiteral("\n"));
    text.replace(QStringLiteral("\ufffe\n"), QString());
    text.replace(QChar(0x02), QString());
    text.replace(QChar(0xfffe), QStringLiteral("-"));
    return text;
}

DocumentExit readPdf(QIODevice &input, const std::function<bool(const QString &)> &page, int &read, int &total)
{
    QPdfDocument document;
    document.load(&input);
    if (document.status() == QPdfDocument::Status::Loading) {
        QEventLoop loop;
        QObject::connect(&document, &QPdfDocument::statusChanged, &loop, [&loop](QPdfDocument::Status status) {
            if (status != QPdfDocument::Status::Loading)
                loop.quit();
        });
        loop.exec();
    }
    if (document.error() == QPdfDocument::Error::IncorrectPassword)
        return DocumentExit::Password;
    if (document.status() != QPdfDocument::Status::Ready || document.pageCount() <= 0)
        return DocumentExit::Damaged;
    total = document.pageCount();
    QElapsedTimer clock;
    clock.start();
    for (int i = 0; i < total && clock.elapsed() < kReadMs; ++i) {
        if (!page(pageText(document.getAllText(i).text())))
            break;
        read = i + 1;
    }
    return DocumentExit::Read;
}

// The text of a word processor's document, one line a paragraph, one line a table's row (its cells parted by tabs). What was deleted and
// kept as a change, a comment and a field's code are not its text.
bool wordText(QIODevice &xml, bool openDocument, QString &out, bool &whole)
{
    QXmlStreamReader reader(&xml);
    int row = 0;
    const auto line = [&out, &row] {
        if (row == 0)
            out += QLatin1Char('\n');
        else if (!out.endsWith(QLatin1Char(' ')) && !out.endsWith(QLatin1Char('\t')))
            out += QLatin1Char(' ');
    };
    // An OpenDocument's text is anywhere in a paragraph; a .docx says which it is (beside it: a deleted text, a field's code).
    bool taking = false;
    int paragraph = 0;
    const QLatin1StringView word("http://schemas.openxmlformats.org/wordprocessingml/2006/main");
    const QLatin1StringView strict("http://purl.oclc.org/ooxml/wordprocessingml/main");
    const QLatin1StringView text("urn:oasis:names:tc:opendocument:xmlns:text:1.0");
    const QLatin1StringView table("urn:oasis:names:tc:opendocument:xmlns:table:1.0");
    const QLatin1StringView office("urn:oasis:names:tc:opendocument:xmlns:office:1.0");
    while (!reader.atEnd()) {
        const auto token = reader.readNext();
        if (out.size() > kMaxDocumentText || reader.characterOffset() > kMaxXmlBytes) {
            whole = false;
            return true;
        }
        const auto name = reader.name();
        const auto space = reader.namespaceUri();
        const bool docx = space == word || space == strict;
        if (token == QXmlStreamReader::StartElement) {
            if (docx) {
                if (name == QLatin1String("t"))
                    taking = true;
                else if (name == QLatin1String("tab") && paragraph > 0)
                    out += QLatin1Char('\t');
                else if (name == QLatin1String("br") || name == QLatin1String("cr"))
                    line();
                else if (name == QLatin1String("p"))
                    ++paragraph;
                else if (name == QLatin1String("tr"))
                    ++row;
                else if (name == QLatin1String("pPr")) // its tab stops are not tabs
                    reader.skipCurrentElement();
            } else if (space == text) {
                if (name == QLatin1String("p") || name == QLatin1String("h"))
                    ++paragraph;
                else if (name == QLatin1String("tracked-changes"))
                    reader.skipCurrentElement();
                else if (name == QLatin1String("tab"))
                    out += QLatin1Char('\t');
                else if (name == QLatin1String("s"))
                    out += QString(qBound(1, reader.attributes().value(text, QLatin1String("c")).toInt(), 80), QLatin1Char(' '));
                else if (name == QLatin1String("line-break"))
                    line();
            } else if (name == QLatin1String("Fallback") && space == QLatin1String("http://schemas.openxmlformats.org/markup-compatibility/2006")) {
                reader.skipCurrentElement(); // the same text again, for an older program
            } else if (space == office && name == QLatin1String("annotation")) {
                reader.skipCurrentElement();
            } else if (space == table && name == QLatin1String("table-row")) {
                ++row;
            }
        } else if (token == QXmlStreamReader::EndElement) {
            if ((docx && name == QLatin1String("p")) || (space == text && (name == QLatin1String("p") || name == QLatin1String("h")))) {
                paragraph = qMax(0, paragraph - 1);
                line();
            } else if (docx && name == QLatin1String("t")) {
                taking = false;
            } else if ((docx && name == QLatin1String("tc")) || (space == table && name == QLatin1String("table-cell"))) {
                out += QLatin1Char('\t');
            } else if ((docx && name == QLatin1String("tr")) || (space == table && name == QLatin1String("table-row"))) {
                row = qMax(0, row - 1);
                line();
            }
        } else if (token == QXmlStreamReader::Characters && (openDocument ? paragraph > 0 : taking)) {
            out += reader.text();
        }
    }
    return !reader.hasError();
}

// A Word document with a password is no zip: Office and LibreOffice put its encrypted package in a file of Word 97's kind (MS-OFFCRYPTO),
// whose directory names it. The header says where that directory begins, and how long a sector is.
bool lockedWord(QIODevice &input)
{
    const QByteArray header = input.peek(52);
    if (header.size() < 52)
        return false;
    const int shift = qFromLittleEndian<quint16>(header.constData() + 30);
    const quint32 sector = qFromLittleEndian<quint32>(header.constData() + 48);
    if (shift < 9 || shift > 12 || !input.seek((qint64(sector) + 1) << shift))
        return false;
    const QByteArray directory = input.read(4096);
    const QStringView name = u"EncryptedPackage";
    return directory.contains(QByteArrayView(reinterpret_cast<const char *>(name.utf16()), name.size() * qsizetype(sizeof(char16_t))));
}

DocumentExit readWord(QIODevice &input, const std::function<bool(const QString &)> &page, int &read, int &total)
{
    KZip zip(&input);
    if (!zip.open(QIODevice::ReadOnly) || zip.directory() == nullptr)
        return DocumentExit::Damaged;
    // One of the two, at its place: a zip of anything else is not a document.
    const KArchiveFile *content = zip.directory()->file(QStringLiteral("word/document.xml"));
    const bool openDocument = content == nullptr;
    if (openDocument) {
        const KArchiveFile *type = zip.directory()->file(QStringLiteral("mimetype"));
        const std::unique_ptr<QIODevice> said(type != nullptr ? type->createDevice() : nullptr);
        if (said == nullptr || !said->read(100).startsWith("application/vnd.oasis.opendocument.text"))
            return DocumentExit::Kind;
        // With a password, its parts are still there under their names, and the manifest says how each is encrypted.
        const KArchiveFile *manifest = zip.directory()->file(QStringLiteral("META-INF/manifest.xml"));
        const std::unique_ptr<QIODevice> parts(manifest != nullptr ? manifest->createDevice() : nullptr);
        if (parts != nullptr && parts->read(kMaxManifestBytes).contains("encryption-data"))
            return DocumentExit::Password;
        content = zip.directory()->file(QStringLiteral("content.xml"));
    }
    if (content == nullptr)
        return DocumentExit::Damaged;
    // Unfolded piece by piece: what a small file unfolds to is not kept, and is bounded.
    const std::unique_ptr<QIODevice> xml(content->createDevice());
    if (xml == nullptr)
        return DocumentExit::Damaged;
    QString text;
    bool whole = true;
    if (!wordText(*xml, openDocument, text, whole))
        return DocumentExit::Damaged;
    total = whole ? 1 : 2;
    read = 1;
    page(text);
    return DocumentExit::Read;
}

DocumentExit readPlain(QIODevice &input, const std::function<bool(const QString &)> &page, int &read, int &total)
{
    QByteArray bytes = input.read(kMaxTextBytes);
    bool whole = input.atEnd();
    const auto marked = QStringConverter::encodingForData(bytes);
    // A byte 0 is in no text but a wide one, which begins with its mark.
    if (!marked.has_value() && bytes.contains('\0'))
        return DocumentExit::Kind;
    QStringDecoder decoder(marked.value_or(QStringConverter::Utf8), QStringConverter::Flag::Stateless);
    QString text = decoder(bytes);
    if (!marked.has_value() && decoder.hasError() && whole)
        text = QString::fromLatin1(bytes);
    if (text.size() > kMaxDocumentText)
        whole = false;
    total = whole ? 1 : 2;
    read = 1;
    page(text);
    return DocumentExit::Read;
}

bool writeWhole(const QByteArray &data)
{
    qsizetype at = 0;
    while (at < data.size()) {
        const ssize_t n = ::write(STDOUT_FILENO, data.constData() + at, size_t(data.size() - at));
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            return false;
        at += n;
    }
    return true;
}

// What the parent of the print preview's child does between fork and exec, done by this one before anything else: no descriptor but its
// three, no terminal, no core file, limits, the OOM killer's first choice, ended with the shell, and only the locale's variables.
void restrain()
{
    ::syscall(SYS_close_range, 3U, ~0U, 0U);
    ::setsid();
#ifndef __SANITIZE_ADDRESS__ // a sanitizer build maps terabytes of shadow memory
    const struct rlimit data = {kDataBytes, kDataBytes};
    ::setrlimit(RLIMIT_DATA, &data);
#endif
    const struct rlimit cpu = {kCpuSeconds, kCpuSeconds};
    ::setrlimit(RLIMIT_CPU, &cpu);
    const struct rlimit core = {0, 0};
    ::setrlimit(RLIMIT_CORE, &core);
    const int oom = ::open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
    if (oom >= 0) {
        ssize_t written = ::write(oom, "1000", 4);
        (void)written;
        ::close(oom);
    }
    ::prctl(PR_SET_PDEATHSIG, SIGKILL);
    const QStringList kept = rendererEnvironment();
    ::clearenv();
    for (const QString &entry : kept)
        qputenv(entry.section(QLatin1Char('='), 0, 0).toLatin1().constData(), entry.section(QLatin1Char('='), 1).toLocal8Bit());
}

} // namespace

DocumentExit readDocument(QIODevice &input, const std::function<bool(const QString &)> &page, QByteArray &kind, int &read, int &total)
{
    read = total = 0;
    // A page never holds the sign that ends it.
    const auto clean = [&page](QString text) { return page(text.replace(QLatin1Char('\f'), QLatin1Char('\n'))); };
    const QByteArray start = input.peek(1024);
    if (start.contains("%PDF-")) {
        kind = "pdf";
        return readPdf(input, clean, read, total);
    }
    if (start.startsWith("PK\x03\x04")) {
        kind = "word";
        return readWord(input, clean, read, total);
    }
    if (start.startsWith("\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"))
        return lockedWord(input) ? DocumentExit::Password : DocumentExit::Kind;
    kind = "text";
    return readPlain(input, clean, read, total);
}

bool isDocumentTextInvocation(int argc, char **argv)
{
    return argc >= 2 && std::strcmp(argv[1], "--document-text") == 0;
}

int documentTextMain(int argc, char **argv)
{
    if (argc != 3 || argv[2][0] != '/')
        return int(DocumentExit::Usage);
    restrain();
    // The one file it reads, opened before it can open none. Without waiting (a pipe with the name of a document), then only a regular one.
    const int fd = ::open(argv[2], O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY);
    struct stat info {};
    if (fd < 0 || ::fstat(fd, &info) != 0 || !S_ISREG(info.st_mode))
        return int(DocumentExit::Absent);
    // No window, no bus, no settings: Qt Core, Qt PDF, KArchive.
    int count = 1;
    QCoreApplication app(count, argv);
    // Before a byte of the file is read.
    if (!confineRenderer())
        return int(DocumentExit::Unconfined);
    QFile input;
    if (!input.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle))
        return int(DocumentExit::Absent);
    QByteArray kind;
    int read = 0, total = 0;
    qsizetype given = 0;
    bool written = true;
    const DocumentExit end = readDocument(
        input,
        [&given, &written](const QString &text) {
            const qsizetype room = kMaxDocumentText - given;
            given += text.size();
            // Never half of a character of two units.
            const qsizetype cut = text.size() > room && room > 0 && text.at(room - 1).isHighSurrogate() ? room - 1 : room;
            written = written && writeWhole((text.size() > room ? text.left(cut) : text).toUtf8() + '\f');
            return written && given < kMaxDocumentText;
        },
        kind, read, total);
    if (end != DocumentExit::Read)
        return int(end);
    return written && writeWhole("GFDT1 " + kind + ' ' + QByteArray::number(read) + ' ' + QByteArray::number(total) + '\n') ? int(DocumentExit::Read)
                                                                                                                         : int(DocumentExit::Damaged);
}

} // namespace grassfield::portal
