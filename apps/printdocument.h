// Print… in Grassfield's own apps (owner decision Q-32, ADR-0072; docs/specs/system-dialogs.md section 7, PR6): the document
// becomes a PDF and goes to the session's Print portal (org.freedesktop.portal.Print.Print) without a token, so grassfield-portal
// opens Grassfield's print sheet on it with its preview (apps/files/qml/PrintSheet.qml), where it is printed, saved as a PDF or
// opened in the Viewer. Shared by the Viewer (apps/preview) and Memos (apps/memos). Header-only: Qt Gui and Qt DBus.
//
// What reaches the portal is a read-only descriptor of a PDF: the Viewer's own PDF file, or a private temporary file this
// process wrote (0600, removed as soon as its descriptor is handed over: the portal reads the descriptor, never a path). Never
// from a dev session (ADR-0019: the owner's real portal and printers are not a test's).
#pragma once

#include "runmode.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QLocale>
#include <QMarginsF>
#include <QPageLayout>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QTemporaryFile>
#include <QTextBlock>
#include <QTextCharFormat>
#include <QTextCursor>
#include <QTextDocument>

#include <functional>
#include <memory>
#include <utility>

#include <fcntl.h>
#include <unistd.h>

namespace grassfield::apps::printing {

// The page's margins, in millimetres: room for a printer's unprintable edge, the same on every side.
constexpr qreal kMarginMm = 18;
// The resolution the PDF is laid out at (QPdfWriter's dots per inch): a picture is drawn at its own pixels where they fit.
constexpr int kResolution = 300;
// The resolution a picture's pixels are taken at when it is smaller than the page (a screen's: 96 per inch).
constexpr int kPictureDpi = 96;

// Letter where the locale measures in US units, else A4: the paper the document is laid out on before the sheet (the sheet
// chooses the document's own paper where the printer has it, docs/specs/system-dialogs.md PR2).
inline QPageSize defaultPageSize(const QLocale &locale = QLocale())
{
    return QPageSize(locale.measurementSystem() == QLocale::ImperialUSSystem ? QPageSize::Letter : QPageSize::A4);
}

inline QPageLayout pageLayout(const QPageSize &pageSize, QPageLayout::Orientation orientation)
{
    return QPageLayout(pageSize, orientation, QMarginsF(kMarginMm, kMarginMm, kMarginMm, kMarginMm), QPageLayout::Millimeter);
}

// A size in a screen's pixels (96 per inch) as points, the paper's unit: 13 px are 9.75 points.
inline qreal pointsOfPixels(qreal pixels)
{
    return pixels * 72 / kPictureDpi;
}

// Every letter of `document` sized in points. A size in pixels (a memo's: "font-size:13px") would be taken at the printer's
// resolution, a third of its height on the screen.
inline void sizeInPoints(QTextDocument &document)
{
    if (QFont font = document.defaultFont(); font.pixelSize() > 0) {
        font.setPointSizeF(pointsOfPixels(font.pixelSize()));
        document.setDefaultFont(font);
    }
    // The same format with its size in points, and no size in pixels left beside it.
    const auto inPoints = [](QTextCharFormat format) {
        const int pixels = format.intProperty(QTextFormat::FontPixelSize);
        format.clearProperty(QTextFormat::FontPixelSize);
        if (pixels > 0)
            format.setFontPointSize(pointsOfPixels(pixels));
        return format;
    };
    struct Run {
        int from;
        int length;
        QTextCharFormat format;
    };
    QList<Run> runs; // read whole before any is changed: a change may join two of them
    QTextCursor cursor(&document);
    for (QTextBlock block = document.begin(); block.isValid(); block = block.next()) {
        for (auto it = block.begin(); !it.atEnd(); ++it) {
            const QTextFragment run = it.fragment();
            if (run.charFormat().hasProperty(QTextFormat::FontPixelSize))
                runs.append({run.position(), run.length(), inPoints(run.charFormat())});
        }
        // The paragraph's own size: the height of an empty line, a list's bullet.
        if (block.charFormat().hasProperty(QTextFormat::FontPixelSize)) {
            cursor.setPosition(block.position());
            cursor.setBlockCharFormat(inPoints(block.charFormat()));
        }
    }
    for (const Run &run : std::as_const(runs)) {
        cursor.setPosition(run.from);
        cursor.setPosition(run.from + run.length, QTextCursor::KeepAnchor);
        cursor.setCharFormat(run.format);
    }
}

// `document` laid out on pages of `pageSize` and written as a PDF to `device`, titled `title`: its text in black, whatever
// colour the app shows it in (a memo's ink, the dark appearance), its styles (bold, italic, underline, sizes, lists) kept, at the
// size it has on the screen (sizeInPoints).
// False when nothing could be written.
inline bool writeText(QIODevice *device, const QTextDocument &document, const QString &title, const QPageSize &pageSize = defaultPageSize())
{
    if (!device)
        return false;
    QPdfWriter writer(device);
    writer.setTitle(title);
    writer.setCreator(QStringLiteral("Grassfield"));
    writer.setResolution(kResolution);
    if (!writer.setPageLayout(pageLayout(pageSize, QPageLayout::Portrait)))
        return false;
    // A copy, the original its parent: a picture the copy names is asked of the original's loadResource, never read from a file
    // by the copy itself (QTextDocument loads a local file only for a document without a QTextDocument parent).
    std::unique_ptr<QTextDocument> copy(document.clone(const_cast<QTextDocument *>(&document)));
    QTextCursor all(copy.get());
    all.select(QTextCursor::Document);
    QTextCharFormat ink;
    ink.setForeground(QColor(Qt::black));
    all.mergeCharFormat(ink);
    sizeInPoints(*copy);
    copy->print(&writer);
    return true;
}

// `image` on one page of `pageSize` (landscape when it is wider than tall) as a PDF written to `device`, titled `title`: at
// its own size (its pixels at kPictureDpi) where it fits, else made smaller to fit the page, its aspect kept, at the top of
// the page and centred across it. A transparent picture prints on the paper. False when nothing could be written.
inline bool writeImage(QIODevice *device, const QImage &image, const QString &title, const QPageSize &pageSize = defaultPageSize())
{
    if (!device || image.isNull())
        return false;
    QPdfWriter writer(device);
    writer.setTitle(title);
    writer.setCreator(QStringLiteral("Grassfield"));
    writer.setResolution(kResolution);
    const auto orientation = image.width() > image.height() ? QPageLayout::Landscape : QPageLayout::Portrait;
    if (!writer.setPageLayout(pageLayout(pageSize, orientation)))
        return false;
    QPainter painter;
    if (!painter.begin(&writer))
        return false;
    const QSize area = writer.pageLayout().paintRectPixels(kResolution).size();
    const QSizeF natural = QSizeF(image.size()) * (qreal(kResolution) / kPictureDpi);
    QSizeF target = natural;
    if (target.width() > area.width() || target.height() > area.height())
        target = natural.scaled(QSizeF(area), Qt::KeepAspectRatio);
    const QRectF place(QPointF((area.width() - target.width()) / 2, 0), target);
    painter.setRenderHint(QPainter::SmoothPixmapTransform);
    painter.drawImage(place, image);
    return painter.end();
}

// The portal's call: Print(parent_window, title, fd, options) on org.freedesktop.portal.Desktop, without a parent window (the
// sheet opens on its own, centred) and without a token (the sheet shows the document's preview), not modal.
inline QDBusMessage printCall(const QString &title, const QDBusUnixFileDescriptor &fd, const QString &handleToken)
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"),
                                                       QStringLiteral("/org/freedesktop/portal/desktop"),
                                                       QStringLiteral("org.freedesktop.portal.Print"), QStringLiteral("Print"));
    call << QString() << title << QVariant::fromValue(fd)
         << QVariantMap{{QStringLiteral("handle_token"), handleToken}, {QStringLiteral("modal"), false}};
    return call;
}

// Why a print could not start, as the app says it: "" when it started.
using Done = std::function<void(const QString &why)>;

// Sends the PDF that `fd` reads (from its start; the descriptor is duplicated, the caller keeps and closes its own) to the
// session's Print portal on `bus`; `done` follows on `context`'s thread with "" once the portal took it (its sheet then
// answers the user), or the reason (also in the journal) when it did not: no portal on the bus, a refused call, a dev session.
inline void send(int fd, const QString &title, QObject *context, const Done &done, QDBusConnection bus = QDBusConnection::sessionBus())
{
    const auto fail = [&done](const QString &why) {
        qWarning().noquote() << "print:" << why;
        if (done)
            done(why);
    };
    if (runmode::dev()) {
        fail(QStringLiteral("a dev session sends nothing to the session's Print portal (ADR-0019)"));
        return;
    }
    if (fd < 0 || lseek(fd, 0, SEEK_SET) < 0) {
        fail(QStringLiteral("the document cannot be read"));
        return;
    }
    if (!bus.isConnected()) {
        fail(QStringLiteral("no session bus"));
        return;
    }
    const QDBusUnixFileDescriptor descriptor(fd);
    if (!descriptor.isValid()) {
        fail(QStringLiteral("the document's descriptor cannot be passed on"));
        return;
    }
    static int requests = 0;
    const QString token = QStringLiteral("grassfield_print_%1_%2").arg(QCoreApplication::applicationPid()).arg(++requests);
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(printCall(title, descriptor, token)), context);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, context, [done](QDBusPendingCallWatcher *w) {
        const QDBusPendingReply<QDBusObjectPath> reply = *w;
        w->deleteLater();
        if (reply.isError()) {
            qWarning().noquote() << "print: the Print portal refused the document:" << reply.error().name() << reply.error().message();
            if (done)
                done(reply.error().name());
            return;
        }
        if (done)
            done(QString());
    });
}

// Sends the PDF file at `path` (the Viewer's own document), opened read-only.
inline void sendFile(const QString &path, const QString &title, QObject *context, const Done &done)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_CLOEXEC | O_NOCTTY);
    if (fd < 0) {
        qWarning().noquote() << "print: the document cannot be opened";
        if (done)
            done(QStringLiteral("the document cannot be opened"));
        return;
    }
    send(fd, title, context, done);
    ::close(fd);
}

// A PDF made by `write` (writeText, writeImage) in a private temporary file, then sent: the file is removed once its
// descriptor is handed over.
inline void sendWritten(const std::function<bool(QIODevice *)> &write, const QString &title, QObject *context, const Done &done)
{
    QTemporaryFile file(QDir::tempPath() + QStringLiteral("/grassfield-print-XXXXXX.pdf"));
    if (!file.open() || !write(&file) || !file.flush()) {
        qWarning().noquote() << "print: the document could not be made into a PDF";
        if (done)
            done(QStringLiteral("the document could not be made into a PDF"));
        return;
    }
    send(file.handle(), title, context, done);
}

} // namespace grassfield::apps::printing
