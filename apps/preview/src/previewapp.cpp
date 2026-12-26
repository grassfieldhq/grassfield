#include "previewapp.h"

#include "previewlogic.h"
#include "appscope.h"
#include "printdocument.h"
#include "runmode.h"
#include "chromecaps.h"
#include "autoappearance.h"
#include "clockhours.h"
#include "controlsside.h"
#include "density.h"
#include "../../../ui/i18n/translationloader.h"
#include "filelogic.h"
#include "imagerotate.h"
#include "shownwatch.h"

#include <QBuffer>
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDebug>
#include <QGuiApplication>
#include <QMutexLocker>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QImageReader>
#include <QImageWriter>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QPainter>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QTextDocument>
#include <QTransform>
#include <QStandardPaths>

#include <memory>

#include <fcntl.h>
#include <sys/resource.h>
#include <unistd.h>

namespace {

// A JPEG larger than this is not read whole to see whether its end is there.
constexpr qint64 kMaxCheckedJpeg = 64LL * 1024 * 1024;

QString configFile()
{
    return grassfield::apps::runmode::configDir() + QStringLiteral("/grassfield.json");
}

// One rule for sizes everywhere: Files' (units of 1000), so one file has one weight (audit of 2026-12-26, A7-05).
QString sizeText(qint64 bytes)
{
    return FileLogic::formatSize(bytes);
}

// Size of the image as displayed (EXIF rotation by 90 degrees swaps the sides); invalid when unknown.
QSize displaySize(const QImageReader &reader)
{
    QSize size = reader.size();
    if (size.isValid() && (reader.transformation() & QImageIOHandler::TransformationRotate90))
        size.transpose();
    return size;
}

// The picture a recognition hands to its tool (preview::recognitionCommand): the first frame decoded by Qt with the caps of
// the viewer, EXIF orientation applied (the boxes are then in the pixels Preview shows), scaled down to
// preview::kRecognitionMaxSide, flattened on white (a transparent pixel's colour is often black, under black text), grey,
// as a binary PGM, which tesseract (leptonica) and zbarimg read on their standard input. Empty when it cannot be decoded.
QByteArray recognitionImage(const QString &path)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize raw = reader.size();
    if (raw.isValid() && !preview::reducedSize(reader.format(), raw).isValid())
        return {};
    // Decoded at the tools' size where the format can (JPEG scales while decoding: a 48 MP photo costs a fraction of its
    // full decode, P5). The box is square: the rotation applied after it changes nothing.
    if (raw.isValid() && !reader.supportsAnimation()
        && (raw.width() > preview::kRecognitionMaxSide || raw.height() > preview::kRecognitionMaxSide))
        reader.setScaledSize(raw.scaled(preview::kRecognitionMaxSide, preview::kRecognitionMaxSide, Qt::KeepAspectRatio));
    QImage image = reader.read();
    if (image.isNull() || !preview::imageSizeAllowed(image.size()))
        return {};
    if (image.width() > preview::kRecognitionMaxSide || image.height() > preview::kRecognitionMaxSide)
        image = image.scaled(preview::kRecognitionMaxSide, preview::kRecognitionMaxSide, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    QImage flat(image.size(), QImage::Format_RGB32);
    flat.fill(Qt::white);
    {
        QPainter painter(&flat);
        painter.drawImage(0, 0, image);
    }
    QByteArray out;
    QBuffer buffer(&out);
    if (!buffer.open(QIODevice::WriteOnly) || !flat.convertToFormat(QImage::Format_Grayscale8).save(&buffer, "pgm"))
        return {};
    return out;
}

// A picture as Print lays it out: the first frame decoded by Qt with the caps of the viewer, EXIF orientation applied, at most
// kPrintMaxSide per side (a page at 300 per inch is about 3500 pixels tall: more would only weigh on the PDF). Null when it
// cannot be decoded.
constexpr int kPrintMaxSide = 4096;
QImage printImage(const QString &path)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize raw = reader.size();
    if (raw.isValid() && !preview::reducedSize(reader.format(), raw).isValid())
        return {};
    if (raw.isValid() && !reader.supportsAnimation() && (raw.width() > kPrintMaxSide || raw.height() > kPrintMaxSide))
        reader.setScaledSize(raw.scaled(kPrintMaxSide, kPrintMaxSide, Qt::KeepAspectRatio));
    QImage image = reader.read();
    if (image.isNull() || !preview::imageSizeAllowed(image.size()))
        return {};
    if (image.width() > kPrintMaxSide || image.height() > kPrintMaxSide)
        image = image.scaled(kPrintMaxSide, kPrintMaxSide, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return image;
}

// A text document that loads no resource: a Markdown document's pictures are left out of the print (the viewer shows them
// through its own checks, preview::markdownImagePath; a print never reads a file the document names).
class PrintTextDocument : public QTextDocument
{
public:
    using QTextDocument::QTextDocument;

protected:
    QVariant loadResource(int, const QUrl &) override { return {}; }
};

// The PDF a print of `path` sends (a picture or a text; a PDF goes as it is): made on a worker thread. Empty when it cannot be
// made.
QByteArray printPdf(const QString &path, preview::Kind kind, const QString &title)
{
    QByteArray out;
    QBuffer buffer(&out);
    if (!buffer.open(QIODevice::WriteOnly))
        return {};
    bool ok = false;
    if (kind == preview::Kind::Image) {
        const QImage image = printImage(path);
        ok = !image.isNull() && grassfield::apps::printing::writeImage(&buffer, image, title);
    } else if (kind == preview::Kind::Text) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            return {};
        const QByteArray bytes = file.read(preview::kMaxTextBytes + 1);
        if (!preview::textSizeAllowed(bytes.size()))
            return {};
        const QString text = preview::decodeText(bytes);
        PrintTextDocument document;
        if (preview::isMarkdown(path) && text.size() <= preview::kMaxMarkdownChars) {
            document.setDefaultFont(QFontDatabase::systemFont(QFontDatabase::GeneralFont));
            document.setMarkdown(text, QTextDocument::MarkdownFeatures(QTextDocument::MarkdownDialectGitHub | QTextDocument::MarkdownNoHTML));
        } else {
            document.setDefaultFont(QFontDatabase::systemFont(QFontDatabase::FixedFont));
            document.setPlainText(text);
        }
        ok = grassfield::apps::printing::writeText(&buffer, document, title);
    }
    return ok ? out : QByteArray();
}

QVariantMap fileEntry(const QString &path, preview::Kind kind, const PreviewApp *app)
{
    return QVariantMap{{QStringLiteral("path"), path},
                       {QStringLiteral("name"), QFileInfo(path).fileName()},
                       {QStringLiteral("url"), QUrl::fromLocalFile(path)},
                       {QStringLiteral("kind"), preview::kindName(kind)},
                       {QStringLiteral("token"), app->tokenFor(path)}};
}

// `opened`: the only file of a folder's list whose content is read for its kind, the thousands beside it by their names.
QVariantList filesFor(const QStringList &paths, const PreviewApp *app, const QString &opened = {})
{
    QVariantList files;
    files.reserve(paths.size());
    for (const QString &p : paths)
        files.append(fileEntry(p, opened.isEmpty() || p == opened ? preview::classify(p) : preview::classifyByName(p), app));
    return files;
}

// A picture as the viewer shows it: the first frame, EXIF orientation applied, turned by `turns` more quarter turns, within the caps
// (a JPEG over them smaller). Null when it cannot be decoded.
QImage shownImage(const QString &path, int turns)
{
    if (preview::vectorTooLarge(path, QFileInfo(path).size()))
        return {};
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize raw = reader.size();
    if (raw.isValid()) {
        const QSize size = preview::reducedSize(reader.format(), raw);
        if (!size.isValid())
            return {};
        if (size != raw)
            reader.setScaledSize(size);
    }
    const QImage image = reader.read();
    if (image.isNull() || !preview::imageSizeAllowed(image.size()))
        return {};
    return turns % 4 == 0 ? image : image.transformed(QTransform().rotate(90 * (turns % 4)));
}

// `image` written whole as `format` beside `beside`, under the first free name after its own ("Photo 2.jpg"): the file's name, or ""
// (nothing is left then). The name is taken first, by an empty file nobody else can have made, and the picture replaces that file in
// one step once it is on the disk.
QString saveBeside(const QImage &image, const QByteArray &format, const QString &beside)
{
    const QFileInfo info(beside);
    const QString suffix = format == "jpeg" ? QStringLiteral("jpg") : QString::fromLatin1(format);
    for (int n = 2; n < 1000; ++n) {
        const QString path = info.absolutePath() + QLatin1Char('/') + info.completeBaseName() + QLatin1Char(' ') + QString::number(n) + QLatin1Char('.') + suffix;
        const int fd = ::open(QFile::encodeName(path).constData(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0666);
        if (fd < 0) {
            if (errno == EEXIST)
                continue;
            qWarning("preview: cannot make a file in that folder");
            return {};
        }
        ::close(fd);
        QSaveFile file(path);
        bool ok = file.open(QIODevice::WriteOnly);
        if (ok) {
            QImageWriter writer(&file, format);
            if (format != "png")
                writer.setQuality(92);
            ok = writer.write(image);
            if (!ok)
                qWarning("preview: the copy could not be written: %s", qPrintable(writer.errorString()));
        }
        if (ok && file.commit())
            return QFileInfo(path).fileName();
        file.cancelWriting();
        QFile::remove(path);
        return {};
    }
    return {};
}

} // namespace

PreviewApp::PreviewApp(const QStringList &paths, const QStringList &errors, bool glance, int startIndex, bool browsing, QObject *parent)
    : QObject(parent)
    , m_paths(paths)
    , m_errors(errors)
    , m_glance(glance)
    , m_browsing(browsing)
    , m_startIndex(qBound(0, startIndex, qMax(0, paths.size() - 1)))
{
    m_files = filesFor(paths, this);
    m_firstPath = paths.value(m_startIndex);
    m_inspectPool.setMaxThreadCount(1);
    m_editPool.setMaxThreadCount(1);
    m_snippetPool.setMaxThreadCount(1);
    readPower();
    // Appearance follows grassfield.json (read only), like every Grassfield surface.
    const QString file = configFile();
    const QString dir = QFileInfo(file).absolutePath();
    if (QFileInfo(dir).isDir())
        m_watcher.addPath(dir);
    if (QFileInfo::exists(file))
        m_watcher.addPath(file);
    // The shell's capabilities file (chromecaps.h, ADR-0015 Q4b) is watched the same way: it may not exist yet, so its directory too.
    const auto watchCapabilities = [this] {
        const QString caps = grassfield::apps::capabilitiesFile();
        if (caps.isEmpty())
            return;
        const QString capsDir = QFileInfo(caps).absolutePath();
        if (QFileInfo(capsDir).isDir() && !m_watcher.directories().contains(capsDir))
            m_watcher.addPath(capsDir);
        if (QFileInfo::exists(caps) && !m_watcher.files().contains(caps))
            m_watcher.addPath(caps);
    };
    watchCapabilities();
    const auto reread = [this, watchCapabilities] {
        const QString f = configFile();
        if (QFileInfo::exists(f) && !m_watcher.files().contains(f))
            m_watcher.addPath(f);
        watchCapabilities();
        readAppearance();
    };
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, reread);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, reread);
    readAppearance();
    // Auto appearance: the schedule is re-evaluated each minute while the setting is "auto".
    // On the wall clock's minute, as every process with "auto" (autoappearance.h armOnTheMinute; UI audit of 2026-12-12, M2).
    connect(&m_autoTimer, &QTimer::timeout, this, [this] {
        grassfield::apps::armOnTheMinute(m_autoTimer);
        if (m_autoAppearance)
            readAppearance();
    });
    grassfield::apps::armOnTheMinute(m_autoTimer);
}

PreviewApp::~PreviewApp()
{
    // The inspections and snippets still queued start nothing; the one running ends (its answer is dropped with this).
    m_inspectPool.clear();
    m_snippetPool.clear();
    m_inspectPool.waitForDone();
    m_snippetPool.waitForDone();
    m_editPool.waitForDone(); // a turn or a copy the person asked for is written, however soon the window closed
    cancelBrowse();
    // No recognition answers once the backend goes: the tools are killed, the decoders joined (each finishes its one image).
    m_decoding.clear();
    for (QProcess *process : std::as_const(m_tools)) {
        process->disconnect(this);
        process->kill();
        process->waitForFinished(1000);
        delete process;
    }
    m_tools.clear();
    for (QThread *decoder : std::as_const(m_decoders)) {
        decoder->wait();
        delete decoder;
    }
    m_decoders.clear();
}

QString PreviewApp::pathAt(int index) const
{
    const QMutexLocker lock(&m_lock);
    return index >= 0 && index < m_paths.size() ? m_paths.at(index) : QString();
}

int PreviewApp::tokenFor(const QString &path) const
{
    const QMutexLocker lock(&m_lock);
    const auto it = m_tokens.constFind(path);
    if (it != m_tokens.constEnd())
        return it.value();
    const int token = m_tokenPaths.size();
    m_tokenPaths.append(path);
    m_tokens.insert(path, token);
    return token;
}

QString PreviewApp::pathForToken(int token) const
{
    const QMutexLocker lock(&m_lock);
    return token >= 0 && token < m_tokenPaths.size() ? m_tokenPaths.at(token) : QString();
}

void PreviewApp::cancelBrowse()
{
    m_cancel = true;
    if (m_worker) {
        // The listing checks the flag per directory entry: this returns within moments.
        m_worker->wait();
        delete m_worker;
        m_worker = nullptr;
    }
}

void PreviewApp::startBrowse(preview::BrowseKinds kinds)
{
    if (m_worker || m_paths.size() != 1)
        return;
    const QString path = m_paths.constFirst();
    m_listing = true;
    emit listingChanged();
    // Decided before the window closes: no result is applied after the application started to quit.
    connect(qApp, &QCoreApplication::aboutToQuit, this, &PreviewApp::cancelBrowse, Qt::DirectConnection);
    m_worker = QThread::create([this, path, kinds] {
        const preview::Browse browse = preview::browseFolder(path, kinds, preview::filesSortSpec(QFileInfo(path).absolutePath()), &m_cancel);
        // The entries are made off the GUI thread too.
        const QVariantList files = m_cancel ? QVariantList() : filesFor(browse.paths, this, path);
        if (!m_cancel)
            QMetaObject::invokeMethod(this, [this, browse, files] { applyBrowse(browse, files); }, Qt::QueuedConnection);
    });
    m_worker->start();
}

void PreviewApp::applyBrowse(const preview::Browse &browse, const QVariantList &files)
{
    m_listing = false;
    if (browse.paths.size() > 1) {
        m_startIndex = browse.index;
        setList(browse.paths, files);
    }
    emit listingChanged();
}

void PreviewApp::setList(const QStringList &paths, const QVariantList &files)
{
    {
        const QMutexLocker lock(&m_lock);
        m_paths = paths;
    }
    m_files = files;
    emit filesChanged();
}

void PreviewApp::readAppearance()
{
    bool dark = true;
    bool reduce = false;
    bool contrast = false;
    qreal scale = 1;
    QString density = QStringLiteral("comfort");
    QString controlsSide = QStringLiteral("left");
    QString accent = QStringLiteral("multicolor");
    QString highlight = QStringLiteral("automatic");
    QString doubleClick = QStringLiteral("zoom");
    QString shortcutSetting;
    bool selectText = true;
    QFile f(configFile());
    if (f.open(QIODevice::ReadOnly) && f.size() < 1024 * 1024) {
        const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
        grassfield::i18n::applyRegion(root); // the dates and the numbers of the region chosen in Settings
        const QString setting = root.value(QStringLiteral("appearance")).toString();
        m_autoAppearance = setting == QLatin1String("auto");
        dark = grassfield::apps::isDarkAppearance(setting, QTime::currentTime());
        const QJsonObject a11y = root.value(QStringLiteral("accessibility")).toObject();
        reduce = a11y.value(QStringLiteral("reduceMotion")).toBool(false);
        contrast = a11y.value(QStringLiteral("increaseContrast")).toBool(false);
        scale = qBound(1.0, a11y.value(QStringLiteral("textSize")).toDouble(1), 1.3);
        density = grassfield::apps::densityName(root.value(QStringLiteral("density")).toString());
        controlsSide = grassfield::apps::controlsSideName(root);
        // The hours of every time shown (menubar.clockHours): the next text written has them.
        grassfield::apps::readClockHours(root);
        // Same rule as the compositor plugin: anything but "minimize" and "none" is the default, "zoom".
        const QString d = root.value(QStringLiteral("windows")).toObject().value(QStringLiteral("titlebarDoubleClick")).toString();
        if (d == QLatin1String("minimize") || d == QLatin1String("none"))
            doubleClick = d;
        // Accent colour: same names as ui/Grassfield/Ui/Accent.js; anything else reads as the default.
        const QString a = root.value(QStringLiteral("accent")).toObject().value(QStringLiteral("color")).toString();
        if (QStringList{QStringLiteral("blue"), QStringLiteral("purple"), QStringLiteral("pink"), QStringLiteral("red"), QStringLiteral("orange"),
                        QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")}.contains(a))
            accent = a;
        // Text highlight colour: "automatic" or one of the same names (ui/Grassfield/Ui/Accent.js highlight).
        const QString h = root.value(QStringLiteral("accent")).toObject().value(QStringLiteral("highlight")).toString();
        if (QStringList{QStringLiteral("blue"), QStringLiteral("purple"), QStringLiteral("pink"), QStringLiteral("red"), QStringLiteral("orange"),
                        QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")}.contains(h))
            highlight = h;
        shortcutSetting = root.value(QStringLiteral("keyboard")).toObject().value(QStringLiteral("shortcutStyle")).toString();
        // Select Text in Images: only an explicit false turns it off (a missing or malformed value is the default, on).
        selectText = root.value(QStringLiteral("preview")).toObject().value(QStringLiteral("textInImages")).toBool(true);
    }
    const QString shortcuts = grassfield::apps::shortcutStyle(shortcutSetting, m_macDevice);
    const bool canMinimize = grassfield::apps::minimizeAvailableInFile();
    if (dark != m_dark || reduce != m_reduceMotion || contrast != m_increaseContrast || scale != m_textScale || density != m_density || controlsSide != m_controlsSide || accent != m_accentColor
        || highlight != m_accentHighlight || doubleClick != m_titlebarDoubleClick || canMinimize != m_canMinimize || shortcuts != m_shortcutStyle
        || selectText != m_textInImages) {
        m_textInImages = selectText;
        m_accentHighlight = highlight;
        m_shortcutStyle = shortcuts;
        m_canMinimize = canMinimize;
        m_titlebarDoubleClick = doubleClick;
        m_accentColor = accent;
        m_dark = dark;
        m_reduceMotion = reduce;
        m_increaseContrast = contrast;
        m_textScale = scale;
        m_density = density;
        m_controlsSide = controlsSide;
        emit appearanceChanged();
    }
}

QVariantMap PreviewApp::inspect(int index) const
{
    return inspectPath(pathAt(index));
}

int PreviewApp::requestInspect(int index)
{
    const int request = ++m_lastInspect;
    const QString path = pathAt(index);
    m_inspectPool.start([this, request, path] {
        if (request != m_lastInspect.load())
            return; // the arrow keys went on: a newer file is asked, this one is not read
        const QVariantMap info = inspectPath(path);
        QMetaObject::invokeMethod(this, [this, request, info] { emit inspected(request, info); }, Qt::QueuedConnection);
    });
    return request;
}

QString PreviewApp::snippetFor(int index)
{
    const QString path = pathAt(index);
    if (path.isEmpty())
        return {};
    const int token = tokenFor(path);
    const auto it = m_snippets.constFind(token);
    if (it != m_snippets.constEnd())
        return *it;
    if (!m_snippetsAsked.contains(token)) {
        m_snippetsAsked.insert(token);
        m_snippetPool.start([this, token, path] {
            const QString text = preview::classify(path) == preview::Kind::Text ? preview::textSnippetOf(path) : QString();
            QMetaObject::invokeMethod(this, [this, token, text] {
                m_snippets.insert(token, text);
                m_snippetsAsked.remove(token);
                emit snippetsChanged();
            }, Qt::QueuedConnection);
        });
    }
    return {};
}

QString PreviewApp::textSnippet(int index) const
{
    const QString path = pathAt(index);
    if (path.isEmpty() || preview::classify(path) != preview::Kind::Text)
        return {};
    return preview::textSnippetOf(path);
}

QVariantMap PreviewApp::inspectFirst() const
{
    const preview::Kind kind = m_firstPath.isEmpty() ? preview::Kind::Unsupported : preview::classify(m_firstPath);
    // A picture's size comes from its header (the image branch of inspectPath). Any other kind sizes the window by its kind
    // alone: its content (a text, a Markdown document and its pictures) is read on the worker by the view.
    if (kind == preview::Kind::Image)
        return inspectPath(m_firstPath);
    const QFileInfo info(m_firstPath);
    return QVariantMap{{QStringLiteral("ok"), kind != preview::Kind::Unsupported && info.isFile() && info.isReadable()},
                       {QStringLiteral("kind"), preview::kindName(kind)},
                       {QStringLiteral("name"), info.fileName()}};
}

int PreviewApp::fitMarkdownImages(QQuickTextDocument *document, qreal maxWidth) const
{
    return document ? preview::fitMarkdownImages(document->textDocument(), maxWidth) : 0;
}

QVariantMap PreviewApp::inspectPath(const QString &path) const
{
    QVariantMap out{{QStringLiteral("ok"), false}};
    if (path.isEmpty()) {
        out[QStringLiteral("error")] = tr("There is no file to show.");
        return out;
    }
    const QFileInfo info(path);
    const preview::Kind kind = preview::classify(path);
    out[QStringLiteral("name")] = info.fileName();
    out[QStringLiteral("kind")] = preview::kindName(kind);
    out[QStringLiteral("url")] = QUrl::fromLocalFile(path);
    out[QStringLiteral("token")] = tokenFor(path);
    out[QStringLiteral("size")] = sizeText(info.size());
    out[QStringLiteral("frames")] = 1;
    out[QStringLiteral("animated")] = false;
    out[QStringLiteral("type")] = QMimeDatabase().mimeTypeForFile(path, QMimeDatabase::MatchExtension).comment();
    out[QStringLiteral("modified")] = grassfield::apps::shortDateTime(info.lastModified());
    out[QStringLiteral("folder")] = info.absolutePath();
    if (!info.isFile() || !info.isReadable()) {
        out[QStringLiteral("error")] = info.exists() ? tr("This file cannot be read.") : tr("This file can’t be found. It may have been moved or deleted.");
        return out;
    }
    if (info.size() == 0) {
        out[QStringLiteral("error")] = tr("This file is empty.");
        return out;
    }
    switch (kind) {
    case preview::Kind::Image: {
        // A vector picture's size is known only by parsing the whole document: a huge one is refused before (P4).
        if (preview::vectorTooLarge(path, info.size())) {
            out[QStringLiteral("error")] = tr("This file is too large to preview.");
            return out;
        }
        QImageReader reader(path);
        reader.setAutoTransform(true);
        if (!reader.canRead()) {
            out[QStringLiteral("error")] = tr("This picture can’t be read. The file may be damaged.");
            return out;
        }
        QSize size = displaySize(reader);
        if (!size.isValid()) {
            // Decoders refuse images over the allocation limit before they report a size: say why for PNG.
            QFile head(path);
            const QSize sniffed = head.open(QIODevice::ReadOnly) ? preview::pngSize(head.read(32)) : QSize();
            if (sniffed.isValid() && !preview::imageSizeAllowed(sniffed))
                size = sniffed;
        }
        if (!size.isValid()) {
            // A few formats only know their size after decoding; the allocation limit still applies.
            const QImage probe = reader.read();
            if (probe.isNull()) {
                // The decoder's own words go to the journal; the view says the written sentence (UI audit 2026-12-09, 10.6).
                qWarning().noquote() << "preview: decoding failed:" << reader.errorString();
                out[QStringLiteral("error")] = tr("This picture can’t be read. The file may be damaged.");
                return out;
            }
            size = probe.size();
        }
        // A JPEG over the limits is read smaller; its true size stays the one that is said.
        const QSize decoded = preview::reducedSize(reader.format(), size);
        if (!decoded.isValid()) {
            out[QStringLiteral("error")] = tr("This image is too large to preview (%1 × %2 pixels; limit %3 per side and %4 MB in memory).")
                                               .arg(size.width()).arg(size.height()).arg(preview::kMaxImageSide).arg(preview::kAllocationLimitMb);
            return out;
        }
        // QTiffHandler only knows the number of directories after the first query: ask twice.
        const int firstCount = reader.imageCount();
        const int frames = qMax(1, qMax(firstCount, reader.imageCount()));
        out[QStringLiteral("reduced")] = decoded != size;
        if (reader.format() == "jpeg" && info.size() <= kMaxCheckedJpeg) {
            QFile whole(path);
            if (whole.open(QIODevice::ReadOnly) && preview::jpegIsCut(whole.readAll()))
                out[QStringLiteral("note")] = tr("This picture is damaged: the end of the file is missing.");
        }
        out[QStringLiteral("width")] = size.width();
        out[QStringLiteral("height")] = size.height();
        out[QStringLiteral("frames")] = frames;
        out[QStringLiteral("animated")] = frames > 1 && reader.supportsAnimation();
        out[QStringLiteral("ok")] = true;
        return out;
    }
    case preview::Kind::Text: {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly)) {
            out[QStringLiteral("error")] = tr("This file cannot be read.");
            return out;
        }
        // The first part of a long text, to the end of a line, and a word about the rest.
        QByteArray data = f.read(preview::kMaxTextBytes + 1);
        if (!preview::textSizeAllowed(data.size())) {
            data.truncate(preview::kMaxTextBytes);
            if (const qsizetype line = data.lastIndexOf('\n'); line > preview::kMaxTextBytes / 2)
                data.truncate(line + 1);
            out[QStringLiteral("cut")] = true;
            out[QStringLiteral("note")] = tr("Only the beginning is shown: %1 of %2.").arg(sizeText(data.size()), sizeText(info.size()));
        }
        if (preview::looksBinary(data.left(8192))) {
            out[QStringLiteral("error")] = tr("This file is not text.");
            return out;
        }
        const QString text = preview::decodeText(data);
        out[QStringLiteral("text")] = text;
        // A Markdown document shows rendered (Quick Look), its pictures checked here and served by the image provider
        // under a token, like the files of the list; one past kMaxMarkdownChars shows its source.
        if (preview::isMarkdown(path)) {
            out[QStringLiteral("markdown")] = true;
            if (text.size() <= preview::kMaxMarkdownChars) {
                const QString folder = info.absolutePath();
                out[QStringLiteral("html")] = preview::markdownHtml(text, [this, &folder](const QString &target, QSize *size) {
                    const QString picture = preview::markdownImagePath(target, folder, size);
                    return picture.isEmpty() ? QString() : QString::number(tokenFor(picture));
                });
            }
        }
        // A long text in pieces of whole lines: the view lays out only those on screen (P7).
        if (text.size() > preview::kTextChunkChars)
            out[QStringLiteral("chunks")] = preview::textChunks(text, preview::kTextChunkChars);
        out[QStringLiteral("ok")] = true;
        return out;
    }
    case preview::Kind::Pdf:
    case preview::Kind::Audio:
    case preview::Kind::Video:
        out[QStringLiteral("ok")] = true;
        return out;
    case preview::Kind::Unsupported:
        break;
    }
    out[QStringLiteral("error")] = tr("There is no preview for this kind of file.");
    return out;
}

void PreviewApp::openInPreview(int current) const
{
    const QStringList paths = [this] {
        const QMutexLocker lock(&m_lock);
        return m_paths;
    }();
    if (paths.isEmpty())
        return;
    current = qBound(0, current, paths.size() - 1);
    // GRASSFIELD_PREVIEW_CMD (dev plumbing: honoured only in a dev session, runmode.h) may carry a --glance flag; the full
    // viewer never gets it.
    QStringList prefix = grassfield::apps::runmode::devValue("PREVIEW_CMD").split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (prefix.isEmpty())
        prefix << QCoreApplication::applicationFilePath();
    const QString program = prefix.takeFirst();
    prefix.removeAll(QStringLiteral("--glance"));
    // The folder of one file is browsed again by the viewer; several named files keep their order and the position.
    QStringList args = prefix;
    QStringList files;
    if (m_browsing) {
        files << paths.at(current);
    } else {
        files = paths;
        if (current > 0)
            args << QStringLiteral("--start") << QString::number(current);
    }
    grassfield::apps::startApplication(program, args + QStringList{QStringLiteral("--")} + files);
}

int PreviewApp::recognize(const QString &tool, int index, const QString &languages)
{
    const preview::Recognition command = preview::recognitionCommand(tool, languages);
    if (command.program.isEmpty())
        return 0;
    // Looked up at use time (ADR-0045 OC-0.3): tesseract and zbar are Omarchy base packages, either may be removed.
    const QString program = QStandardPaths::findExecutable(command.program);
    if (program.isEmpty()) {
        if (!m_missingTools.contains(command.program)) {
            m_missingTools.insert(command.program);
            qInfo("grassfield-preview: %s is not installed: no %s in images", qPrintable(command.program),
                  command.program == QLatin1String("zbarimg") ? "QR codes" : "text selection");
        }
        return 0;
    }
    preview::Recognition found = command;
    found.program = program;
    if (!command.image) {
        const int request = ++m_lastRequest;
        startTool(request, tool, found, {});
        return request;
    }
    // Only an image of the list, as a regular local file (it may have changed since the list was made).
    const QString path = pathAt(index);
    const QFileInfo info(path);
    if (path.isEmpty() || !info.isAbsolute() || !info.isFile() || preview::isSystemPath(info.canonicalFilePath())
        || preview::classify(path) != preview::Kind::Image)
        return 0;
    readPower();
    const int request = ++m_lastRequest;
    m_decoding.insert(request);
    // One decode per image for both its recognitions (P5): a picture decoded already is handed out again, and a request
    // that comes while the decode runs waits for the same one.
    for (const auto &[decodedPath, image] : std::as_const(m_decodedImages)) {
        if (decodedPath != path)
            continue;
        QMetaObject::invokeMethod(this, [this, request, tool, found, image = image] {
            if (m_decoding.remove(request))
                startTool(request, tool, found, image);
        }, Qt::QueuedConnection);
        return request;
    }
    QList<Waiting> &waiting = m_waiting[path];
    waiting.append(Waiting{request, tool, found});
    if (waiting.size() > 1)
        return request;
    // Decoding a large photograph takes a moment: never on the GUI thread. The answer is applied there, unless the requests
    // were cancelled meanwhile (or the backend went: the destructor joins this thread first).
    ++m_recognitionDecodes;
    QThread *decoder = QThread::create([this, path] {
        const QByteArray image = recognitionImage(path);
        QMetaObject::invokeMethod(this, [this, path, image] { decoded(path, image); }, Qt::QueuedConnection);
    });
    m_decoders.append(decoder);
    connect(decoder, &QThread::finished, this, [this, decoder] {
        m_decoders.removeOne(decoder);
        decoder->deleteLater();
    });
    decoder->start(QThread::LowPriority);
    return request;
}

void PreviewApp::decoded(const QString &path, const QByteArray &image)
{
    const QList<Waiting> waiting = m_waiting.take(path);
    if (!image.isEmpty()) {
        // Kept for the image shown only (its other recognition, a second look): one picture.
        m_decodedImages = {qMakePair(path, image)};
    }
    for (const Waiting &w : waiting) {
        if (!m_decoding.remove(w.request))
            continue; // cancelled meanwhile
        if (image.isEmpty())
            emit recognized(w.request, w.tool, -1, QString());
        else
            startTool(w.request, w.tool, w.command, image);
    }
}

void PreviewApp::readPower()
{
    const bool battery = preview::onBatteryIn(QStringLiteral("/sys/class/power_supply"));
    if (battery != m_onBattery) {
        m_onBattery = battery;
        emit powerChanged();
    }
}

void PreviewApp::startTool(int request, const QString &tool, const preview::Recognition &command, const QByteArray &image)
{
    auto *process = new QProcess(this);
    m_tools.insert(request, process);
    process->setProgram(command.program);
    process->setArguments(command.arguments);
    // In the background for real (P5): the lowest CPU priority, and one OpenMP thread (tesseract otherwise takes every
    // core for one page while the viewer decodes the next picture).
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("OMP_THREAD_LIMIT"), QStringLiteral("1"));
    process->setProcessEnvironment(environment);
    process->setChildProcessModifier([] { ::setpriority(PRIO_PROCESS, 0, 19); });
    process->setStandardErrorFile(QProcess::nullDevice());
    if (!command.image)
        process->setStandardInputFile(QProcess::nullDevice());
    auto output = std::make_shared<QByteArray>();
    // Answers once: the first of the end, a failure to start, the output cap and the timeout; the process is then dropped.
    const auto answer = [this, request, tool, process, output](int exitCode) {
        if (m_tools.value(request) != process)
            return;
        m_tools.remove(request);
        process->disconnect(this);
        if (process->state() != QProcess::NotRunning)
            process->kill();
        process->deleteLater();
        emit recognized(request, tool, exitCode, exitCode == -1 ? QString() : QString::fromUtf8(*output));
    };
    connect(process, &QProcess::readyReadStandardOutput, this, [process, output, answer] {
        *output += process->readAllStandardOutput();
        if (output->size() > preview::kRecognitionOutputMax)
            answer(-1);
    });
    connect(process, &QProcess::finished, this, [process, output, answer](int code, QProcess::ExitStatus status) {
        *output += process->readAllStandardOutput();
        answer(status == QProcess::NormalExit && output->size() <= preview::kRecognitionOutputMax ? code : -1);
    });
    connect(process, &QProcess::errorOccurred, this, [answer](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            answer(-1);
    });
    QTimer::singleShot(preview::kRecognitionTimeoutMs, process, [answer] { answer(-1); });
    process->start();
    // Unless it already failed to start (answered above): the picture, then the end of the input.
    if (command.image && m_tools.value(request) == process) {
        process->write(image);
        process->closeWriteChannel();
    }
}

void PreviewApp::cancelRecognition(int request)
{
    m_decoding.remove(request);
    QProcess *process = m_tools.take(request);
    if (!process)
        return;
    process->disconnect(this);
    process->kill();
    process->deleteLater();
}

// A concealed copy (a QR code's content) carries the password manager's secret marker, as Omarchy 4.0.6's omarchy-capture-qr
// copies with `wl-copy --sensitive` (pinned in docs/upstream/omarchy.lock): clipboard history does not record it.
void PreviewApp::copyText(const QString &text, bool concealed) const
{
    if (text.isEmpty())
        return;
    auto *data = new QMimeData;
    data->setText(text);
    if (concealed)
        data->setData(QStringLiteral("x-kde-passwordManagerHint"), QByteArrayLiteral("secret"));
    QGuiApplication::clipboard()->setMimeData(data);
}

bool PreviewApp::openLink(const QString &link) const
{
    if (!preview::isOpenableLink(link) || grassfield::apps::runmode::dev())
        return false;
    return grassfield::apps::startApplication(QStringLiteral("xdg-open"), {link});
}

bool PreviewApp::canPrint(int index) const
{
    const QString path = pathAt(index);
    if (path.isEmpty())
        return false;
    const preview::Kind kind = preview::classify(path);
    // Not the beginning alone of a long text: a print is the whole document.
    return kind == preview::Kind::Image || kind == preview::Kind::Pdf || (kind == preview::Kind::Text && QFileInfo(path).size() <= preview::kMaxTextBytes);
}

void PreviewApp::useAsWallpaper(int index) const
{
    const QString path = pathAt(index);
    const QStringList ipc = grassfield::apps::runmode::shellIpcArgs();
    if (ipc.isEmpty() || path.isEmpty() || !QFileInfo(path).isFile() || preview::classify(path) != preview::Kind::Image)
        return;
    // Quickshell's client, without the QS_* variables that would point it at another shell and without this app's activation token.
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    const QStringList keys = environment.keys();
    for (const QString &key : keys) {
        if (key.startsWith(QLatin1String("QS_")))
            environment.remove(key);
    }
    environment.remove(QStringLiteral("XDG_ACTIVATION_TOKEN"));
    QProcess process;
    process.setProcessEnvironment(environment);
    process.setProgram(QStringLiteral("qs"));
    process.setArguments(ipc + QStringList{QStringLiteral("wallpaper"), QStringLiteral("use"), QDir::cleanPath(path)});
    process.setStandardOutputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    process.startDetached();
}

bool PreviewApp::printFile(int index)
{
    // Only a file of the list, as a regular local file (it may have changed since the list was made).
    const QString path = pathAt(index);
    const QFileInfo info(path);
    if (path.isEmpty() || !info.isAbsolute() || !info.isFile() || preview::isSystemPath(info.canonicalFilePath()) || !canPrint(index))
        return false;
    const QString name = info.fileName();
    const auto done = [this, name](const QString &why) {
        if (!why.isEmpty())
            emit printFailed(name);
    };
    const preview::Kind kind = preview::classify(path);
    if (kind == preview::Kind::Pdf) {
        grassfield::apps::printing::sendFile(path, name, this, done);
        return true;
    }
    // A picture is decoded and a text laid out on a worker thread; the PDF is sent from this one (or not at all once the backend
    // goes: the destructor joins the worker first).
    QThread *maker = QThread::create([this, path, kind, name, done] {
        const QByteArray pdf = printPdf(path, kind, name);
        QMetaObject::invokeMethod(this, [this, pdf, name, done] {
            if (pdf.isEmpty()) {
                qWarning().noquote() << "print: the document could not be made into a PDF";
                done(QStringLiteral("the document could not be made into a PDF"));
                return;
            }
            grassfield::apps::printing::sendWritten([pdf](QIODevice *device) { return device->write(pdf) == pdf.size(); }, name, this, done);
        }, Qt::QueuedConnection);
    });
    m_decoders.append(maker);
    connect(maker, &QThread::finished, this, [this, maker] {
        m_decoders.removeOne(maker);
        maker->deleteLater();
    });
    maker->start(QThread::LowPriority);
    return true;
}

QVariantMap PreviewApp::refusal() const
{
    if (m_refusal.isEmpty())
        return {};
    const QString text = m_refusal == QLatin1String("missing") ? tr("This file can’t be found. It may have been moved or deleted.")
        : m_refusal == QLatin1String("remote")               ? tr("Only the files of this computer can be shown here.")
                                                             : tr("This is not a file that can be shown.");
    return {{QStringLiteral("title"), m_refused}, {QStringLiteral("text"), text}};
}

void PreviewApp::setRefusal(const QString &kind, const QString &name)
{
    m_refusal = kind;
    m_refused = name;
}

QString PreviewApp::actionPath(int index) const
{
    const QString path = pathAt(index);
    const QFileInfo info(path);
    return !path.isEmpty() && info.isAbsolute() && info.isFile() && !preview::isSystemPath(info.canonicalFilePath()) ? path : QString();
}

void PreviewApp::copyImage(int index, int turns)
{
    const QString path = actionPath(index);
    if (path.isEmpty() || preview::classify(path) != preview::Kind::Image)
        return;
    m_editPool.start([this, path, turns] {
        const QImage image = shownImage(path, turns);
        QMetaObject::invokeMethod(this, [this, path, image] {
            if (image.isNull()) {
                emit actionFailed(QStringLiteral("copy"), QFileInfo(path).fileName());
                return;
            }
            auto *data = new QMimeData;
            data->setImageData(image);
            data->setUrls({QUrl::fromLocalFile(path)});
            QGuiApplication::clipboard()->setMimeData(data);
            emit copied();
        }, Qt::QueuedConnection);
    });
}

bool PreviewApp::trashFile(int index)
{
    const QString path = actionPath(index);
    if (path.isEmpty())
        return false;
    if (grassfield::apps::runmode::dev()) {
        qInfo("dev guard: a file is not moved to the person's own Trash");
        return false;
    }
    if (!QFile::moveToTrash(path)) {
        emit actionFailed(QStringLiteral("trash"), QFileInfo(path).fileName());
        return false;
    }
    QStringList paths;
    {
        const QMutexLocker lock(&m_lock);
        paths = m_paths;
    }
    paths.removeAt(index);
    QVariantList files = m_files;
    files.removeAt(index);
    setList(paths, files);
    return true;
}

void PreviewApp::openWith(int index)
{
    const QString path = actionPath(index);
    if (path.isEmpty() || grassfield::apps::runmode::dev())
        return;
    const QString name = QFileInfo(path).fileName();
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_CLOEXEC | O_NOCTTY);
    if (fd < 0) {
        emit actionFailed(QStringLiteral("open"), name);
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"),
                                                       QStringLiteral("org.freedesktop.portal.OpenURI"), QStringLiteral("OpenFile"));
    call << QString() << QVariant::fromValue(QDBusUnixFileDescriptor(fd)) << QVariantMap{{QStringLiteral("ask"), true}};
    ::close(fd); // the message holds its own
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, name](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (w->isError()) {
            qWarning().noquote() << "preview: the portal did not open the file:" << w->error().name();
            emit actionFailed(QStringLiteral("open"), name);
        }
    });
}

void PreviewApp::showInFiles(int index)
{
    const QString path = actionPath(index);
    if (!path.isEmpty() && !grassfield::apps::runmode::dev())
        grassfield::apps::startApplication(QStringLiteral("gio"), {QStringLiteral("open"), QFileInfo(path).absolutePath()});
}

bool PreviewApp::localSendAvailable() const
{
    return !QStandardPaths::findExecutable(QStringLiteral("localsend")).isEmpty() && !QStandardPaths::findExecutable(QStringLiteral("systemd-run")).isEmpty();
}

// Omarchy's invocation, as Files' Share (apps/files/qml/ShareLogic.js LOCALSEND_ARGV): the path is absolute, so it is no option.
void PreviewApp::sendWithLocalSend(int index)
{
    const QString path = actionPath(index);
    if (path.isEmpty() || !localSendAvailable() || grassfield::apps::runmode::dev())
        return;
    if (!QProcess::startDetached(QStringLiteral("systemd-run"), {QStringLiteral("--user"), QStringLiteral("--quiet"), QStringLiteral("--collect"),
                                                                 QStringLiteral("localsend"), QStringLiteral("--headless"), QStringLiteral("send"), path}))
        emit actionFailed(QStringLiteral("open"), QFileInfo(path).fileName());
}

bool PreviewApp::canRotateFile(int index) const
{
    const QString path = actionPath(index);
    if (path.isEmpty() || !QFileInfo(path).isWritable())
        return false;
    QFile file(path);
    return file.open(QIODevice::ReadOnly) && file.size() <= ImageRotate::kMaxFileSize && ImageRotate::methodForContent(file.read(64 * 1024)) != ImageRotate::Method::None
        && ImageRotate::methodFor(QMimeDatabase().mimeTypeForFile(path, QMimeDatabase::MatchExtension).name().toLatin1()) != ImageRotate::Method::None;
}

void PreviewApp::rotateFile(int index, bool clockwise)
{
    const QString path = actionPath(index);
    if (path.isEmpty())
        return;
    m_editPool.start([this, path, clockwise] {
        const QString why = ImageRotate::rotate(path, QMimeDatabase().mimeTypeForFile(path, QMimeDatabase::MatchExtension).name().toLatin1(), clockwise);
        QMetaObject::invokeMethod(this, [this, path, why] {
            // What was decoded of the picture before is not it any more.
            m_decodedImages.removeIf([&path](const auto &kept) { return kept.first == path; });
            emit rotated(path, why);
            if (!why.isEmpty()) {
                qWarning().noquote() << "preview: not turned:" << why;
                emit actionFailed(QStringLiteral("rotate"), QFileInfo(path).fileName());
            }
        }, Qt::QueuedConnection);
    });
}

QStringList PreviewApp::imageFormats() const
{
    QStringList out;
    const QList<QByteArray> writable = QImageWriter::supportedImageFormats();
    for (const char *format : {"jpeg", "png", "webp"}) {
        if (writable.contains(format))
            out << QString::fromLatin1(format);
    }
    return out;
}

void PreviewApp::saveCopy(int index, const QVariantMap &options)
{
    const QString path = actionPath(index);
    const QByteArray format = options.value(QStringLiteral("format")).toString().toLatin1();
    if (path.isEmpty() || preview::classify(path) != preview::Kind::Image || !imageFormats().contains(QString::fromLatin1(format)))
        return;
    m_editPool.start([this, path, options, format] {
        const QString name = [&] {
            QImage image = shownImage(path, options.value(QStringLiteral("turns")).toInt());
            const QRect part(options.value(QStringLiteral("x")).toInt(), options.value(QStringLiteral("y")).toInt(), options.value(QStringLiteral("w")).toInt(),
                             options.value(QStringLiteral("h")).toInt());
            if (!part.isEmpty())
                image = image.copy(part.intersected(image.rect()));
            const int width = options.value(QStringLiteral("width")).toInt();
            if (width > 0 && width != image.width() && !image.isNull()) {
                const QSize size(width, qMax(1, qRound(double(image.height()) * width / image.width())));
                if (!preview::imageSizeAllowed(size))
                    return QString();
                image = image.scaled(size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            }
            if (image.isNull())
                return QString();
            // A JPEG has no transparency: on white, as paper.
            if (format == "jpeg" && image.hasAlphaChannel()) {
                QImage flat(image.size(), QImage::Format_RGB32);
                flat.fill(Qt::white);
                QPainter painter(&flat);
                painter.drawImage(0, 0, image);
                painter.end();
                image = flat;
            }
            return saveBeside(image, format, path);
        }();
        QMetaObject::invokeMethod(this, [this, path, name] {
            if (name.isEmpty()) {
                emit actionFailed(QStringLiteral("save"), QFileInfo(path).fileName());
                return;
            }
            QStringList paths;
            {
                const QMutexLocker lock(&m_lock);
                paths = m_paths;
            }
            const int at = int(paths.indexOf(path)) + 1;
            const QString made = QFileInfo(path).absolutePath() + QLatin1Char('/') + name;
            paths.insert(at, made);
            QVariantList files = m_files;
            files.insert(at, fileEntry(made, preview::Kind::Image, this));
            setList(paths, files);
            emit saved(name, at);
        }, Qt::QueuedConnection);
    });
}

void PreviewApp::keepAwake(QWindow *window, bool on)
{
    if (window && !m_watched.contains(window)) {
        m_watched.insert(window);
        connect(window, &QObject::destroyed, this, [this, window] {
            m_watched.remove(window);
            m_awakeShown = false;
            applyAwake();
        });
        new grassfield::apps::ShownWatch(window, [this](bool shown) {
            m_awakeShown = shown;
            applyAwake();
        });
    }
    m_awakeWanted = on;
    applyAwake();
}

void PreviewApp::applyAwake()
{
    const bool on = m_awakeWanted && m_awakeShown;
    if (on == (m_awakeCookie != 0) || m_awakeCookie < 0) // while the answer is on its way, it decides
        return;
    const auto call = [](const QString &method) {
        return QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/org/freedesktop/ScreenSaver"),
                                              QStringLiteral("org.freedesktop.ScreenSaver"), method);
    };
    if (!on) {
        QDBusMessage release = call(QStringLiteral("UnInhibit"));
        release << quint32(m_awakeCookie);
        m_awakeCookie = 0;
        QDBusConnection::sessionBus().asyncCall(release);
        return;
    }
    QDBusMessage ask = call(QStringLiteral("Inhibit"));
    ask << QStringLiteral("org.grassfield.Preview") << tr("A film or a slideshow is playing");
    m_awakeCookie = -1;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(ask), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<quint32> reply = *w;
        // Without the service (another session) nothing is held: the next change asks again.
        m_awakeCookie = reply.isError() ? 0 : qint64(reply.value());
        if (m_awakeCookie != 0)
            applyAwake(); // stopped meanwhile
    });
}

// Always on Qt Quick's image reader thread: a TextEdit's rich-text picture (a Markdown document's) asks a plain provider on
// the window's thread (measured 2026-11-22, Qt 6.12: "requestImage on GUI thread"; with this flag, on a worker). The Image
// items that use it already load asynchronously, so for them nothing changes.
PreviewImageProvider::PreviewImageProvider(const PreviewApp *app)
    : QQuickImageProvider(QQuickImageProvider::Image, QQmlImageProviderBase::ForceAsynchronousImageLoading)
    , m_app(app)
{
}

QImage PreviewImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    // A picture of a Markdown document: "fit/<w>x<h>/<token>", decoded at that size (at most kMarkdownImageMaxSide per side;
    // where the format scales while decoding, never at the file's size), whatever size the rich text asks for.
    if (id.startsWith(QLatin1String("fit/"))) {
        static const QRegularExpression fit(QStringLiteral("^fit/(\\d{1,5})x(\\d{1,5})/(\\d{1,9})$"));
        const QRegularExpressionMatch m = fit.match(id);
        if (!m.hasMatch())
            return {};
        const QSize box(m.captured(1).toInt(), m.captured(2).toInt());
        if (box.isEmpty() || box.width() > preview::kMarkdownImageMaxSide || box.height() > preview::kMarkdownImageMaxSide)
            return {};
        const QString path = m_app->pathForToken(m.captured(3).toInt());
        if (path.isEmpty() || preview::vectorTooLarge(path, QFileInfo(path).size()))
            return {};
        QImageReader reader(path);
        reader.setAutoTransform(true);
        if (!reader.canRead())
            return {};
        const QSize native = displaySize(reader);
        if (!native.isValid() || !preview::imageSizeAllowed(native))
            return {};
        const QSize raw = reader.size();
        if (raw.isValid() && (native.width() > box.width() || native.height() > box.height())) {
            QSize stored = box;
            if (reader.transformation() & QImageIOHandler::TransformationRotate90)
                stored.transpose();
            reader.setScaledSize(raw.scaled(stored, Qt::KeepAspectRatio));
        }
        QImage image = reader.read();
        if (image.isNull() || !preview::imageSizeAllowed(image.size()))
            return {};
        if (image.width() > box.width() || image.height() > box.height())
            image = image.scaled(box, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size)
            *size = image.size();
        return image;
    }
    const int slash = id.indexOf(QLatin1Char('/'));
    const bool thumbnail = id.startsWith(QLatin1String("thumb/"));
    bool okFrame = false;
    bool okIndex = false;
    const int frame = thumbnail ? 0 : id.left(slash).toInt(&okFrame);
    // The last part is the file's token, not its place in the list: the folder listing moves the opened file to another
    // index, and the same file must keep the same URL (no second decode, no cached picture under another file's name).
    // (A thumbnail asked again after a turn has "?<n>" after it, only so that no cached picture answers.)
    const int token = id.mid(slash + 1).section(QLatin1Char('?'), 0, 0).toInt(&okIndex);
    if (slash < 0 || (!thumbnail && !okFrame) || !okIndex || frame < 0 || token < 0)
        return {};
    const QString path = m_app->pathForToken(token);
    if (path.isEmpty() || preview::vectorTooLarge(path, QFileInfo(path).size()))
        return {};
    QImageReader reader(path);
    reader.setAutoTransform(true);
    if (!reader.canRead() || (frame > 0 && !reader.jumpToImage(frame)))
        return {};
    const QSize native = displaySize(reader);
    if (native.isValid()) {
        const QSize decoded = preview::reducedSize(reader.format(), reader.size());
        if (!decoded.isValid())
            return {};
        if (decoded != reader.size())
            reader.setScaledSize(decoded);
    }
    // A thumbnail is decoded at its size where the format can (JPEG scales while decoding): a folder of large photos
    // stays cheap. The scaled size is for the stored (not yet rotated) image; the rotation keeps the aspect ratio.
    if (thumbnail && requestedSize.isValid() && !reader.supportsAnimation()) {
        const QSize raw = reader.size();
        if (raw.isValid() && (raw.width() > requestedSize.width() || raw.height() > requestedSize.height())) {
            const bool turned = reader.transformation() & QImageIOHandler::TransformationRotate90;
            QSize box = requestedSize;
            if (turned)
                box.transpose();
            reader.setScaledSize(raw.scaled(box, Qt::KeepAspectRatio));
        }
    }
    QImage image = reader.read();
    if (image.isNull() || !preview::imageSizeAllowed(image.size()))
        return {};
    if (size)
        *size = thumbnail && native.isValid() ? native : image.size();
    if (requestedSize.isValid() && (requestedSize.width() < image.width() || requestedSize.height() < image.height()))
        image = image.scaled(requestedSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return image;
}
