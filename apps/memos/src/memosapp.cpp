#include "memosapp.h"

#include "autoappearance.h"
#include "controlsside.h"
#include "density.h"
#include "memotrash.h"
#include "printdocument.h"
#include "runmode.h"
#include "shellcall.h"
#include "shortcutstyle.h"
#include "../../../ui/i18n/translationloader.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QQuickTextDocument>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTime>
#include <QWindow>

namespace memos {

namespace {

QString configFile()
{
    return grassfield::apps::runmode::configDir() + QStringLiteral("/grassfield.json");
}

// Settings › Mouse › Middle-click paste, in the file the session's configuration reads (config/hypr/grassfield/input.lua).
QString mouseFile()
{
    return grassfield::apps::runmode::configDir() + QStringLiteral("/mouse-trackpad.lua");
}

// One key of that generated file, read as text and never run; true without it.
bool middleClickPasteIn(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() >= 64 * 1024)
        return true;
    static const QRegularExpression pair(QStringLiteral("^\\s*middle_click_paste\\s*=\\s*(true|false)\\b"), QRegularExpression::MultilineOption);
    const QRegularExpressionMatch match = pair.match(QString::fromUtf8(f.readAll()));
    return !match.hasMatch() || match.captured(1) == QLatin1String("true");
}

} // namespace

MemosApp::MemosApp(const QString &storeDir, std::function<QHash<QString, Frame>()> frames, QObject *parent)
    : QObject(parent)
    , m_store(storeDir)
    , m_frames(std::move(frames))
    , m_macDevice(grassfield::apps::macDeviceHere())
{
    m_worker = new QObject;
    m_worker->moveToThread(&m_thread);
    m_thread.setObjectName(QStringLiteral("memos-writer"));
    m_thread.start();

    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(kSaveDelayMs);
    connect(&m_saveTimer, &QTimer::timeout, this, [this] { save(); });
    // A write that failed (disk full, quota, a read-only remount) is tried again, less and less often, until one passes:
    // without this the next attempt came only with the next edit, a focus loss or Quit.
    m_retryTimer.setSingleShot(true);
    connect(&m_retryTimer, &QTimer::timeout, this, [this] {
        if (dirty() || !m_saveError.isEmpty())
            save();
    });
    // Moving a window tells the client nothing on Wayland: its position is read now and then, and written when it changed.
    m_frameTimer.setInterval(kFrameCheckMs);
    connect(&m_frameTimer, &QTimer::timeout, this, &MemosApp::refreshFrames);

    // Appearance follows grassfield.json (read only), like every Grassfield surface (Preview's rule).
    const QString file = configFile();
    const QString dir = QFileInfo(file).absolutePath();
    if (QFileInfo(dir).isDir())
        m_watcher.addPath(dir);
    if (QFileInfo::exists(file))
        m_watcher.addPath(file);
    if (QFileInfo::exists(mouseFile()))
        m_watcher.addPath(mouseFile());
    const auto reread = [this] {
        const QString f = configFile();
        if (QFileInfo::exists(f) && !m_watcher.files().contains(f))
            m_watcher.addPath(f);
        const QString mouse = mouseFile();
        if (QFileInfo::exists(mouse) && !m_watcher.files().contains(mouse))
            m_watcher.addPath(mouse);
        readAppearance();
    };
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, reread);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, reread);
    readAppearance();
    // On the wall clock's minute, as every process with "auto" (autoappearance.h armOnTheMinute; UI audit of 2026-12-12, M2).
    connect(&m_autoTimer, &QTimer::timeout, this, [this] {
        grassfield::apps::armOnTheMinute(m_autoTimer);
        if (m_autoAppearance)
            readAppearance();
    });
    grassfield::apps::armOnTheMinute(m_autoTimer);
}

MemosApp::~MemosApp()
{
    if (dirty())
        saveNow();
    m_thread.quit();
    m_thread.wait();
    delete m_worker;
}

void MemosApp::injectWriteFault(bool fault)
{
    QMetaObject::invokeMethod(m_worker, [this, fault] { m_store.injectWriteFault(fault); }, Qt::BlockingQueuedConnection);
}

void MemosApp::setWriteHook(std::function<bool()> hook)
{
    QMetaObject::invokeMethod(m_worker, [this, &hook] { m_store.setBeforeCommitHook(std::move(hook)); }, Qt::BlockingQueuedConnection);
}

QString MemosApp::failureText(WriteFailure failure)
{
    switch (failure) {
    case WriteFailure::TooLarge:
        return tr("There’s too much text to save. Shorten a memo.");
    case WriteFailure::NoSpace:
        return tr("The disk is full.");
    case WriteFailure::ReadOnly:
        return tr("The disk is read-only.");
    case WriteFailure::Denied:
        return tr("You don’t have permission to save the memos.");
    case WriteFailure::None:
    case WriteFailure::Other:
        break;
    }
    return tr("The memos couldn’t be written.");
}

QVariantList MemosApp::open(int defaultWidth, int defaultHeight)
{
    QVariantList out;
    const OpenState state = m_store.open(defaultWidth, defaultHeight);
    m_opened = true;
    m_refusal = state == OpenState::Newer ? QStringLiteral("newer") : state == OpenState::Unreadable ? QStringLiteral("unreadable") : QString();
    emit openedChanged();
    if (m_store.readOnly())
        return out;
    m_memos = m_store.memos();
    for (Memo &m : m_memos)
        m.html = cleanHtml(m.html);
    for (const Memo &m : std::as_const(m_memos))
        out.append(toMap(m));
    m_frameTimer.start();
    if (m_store.lockDue()) {
        m_saveError = failureText(m_store.whyNot());
        m_retryTimer.start(m_retryMs);
        emit saveStateChanged();
    }
    return out;
}

QVariantMap MemosApp::createMemo(const QString &frontId, int width, int height, int step)
{
    if (!m_opened || m_store.readOnly())
        return {};
    Memo m;
    m.id = newId();
    m.color = defaultColor();
    m.width = qBound(kMinSide, width, kMaxSide);
    m.height = qBound(kMinSide, height, kMaxSide);
    m.created = m.modified = QDateTime::currentDateTimeUtc();
    // Near the memo in front, where Hyprland saw it last (Main.qml reads the frames first, refreshFrames(); its stored
    // position when the compositor does not answer).
    const int front = indexOf(frontId);
    if (front >= 0 && m_memos.at(front).hasPosition) {
        m.hasPosition = true;
        m.x = m_memos.at(front).x + step;
        m.y = m_memos.at(front).y + step;
    }
    m_memos.append(m);
    scheduleSave();
    return toMap(m);
}

void MemosApp::update(const QString &id, const QVariantMap &changes)
{
    const int i = indexOf(id);
    if (i < 0 || m_store.readOnly())
        return;
    Memo &m = m_memos[i];
    bool changed = false;
    const auto setBool = [&](const char *key, bool &field) {
        const auto it = changes.constFind(QLatin1String(key));
        if (it != changes.constEnd() && it->toBool() != field) {
            field = it->toBool();
            changed = true;
        }
    };
    const auto setSide = [&](const char *key, int &field) {
        const auto it = changes.constFind(QLatin1String(key));
        if (it == changes.constEnd())
            return;
        const int v = qBound(kMinSide, it->toInt(), kMaxSide);
        if (v != field) {
            field = v;
            changed = true;
        }
    };
    if (const auto it = changes.constFind(QStringLiteral("html")); it != changes.constEnd() && it->toString() != m.html) {
        m.html = it->toString();
        m.modified = QDateTime::currentDateTimeUtc();
        changed = true;
    }
    if (const auto it = changes.constFind(QStringLiteral("color")); it != changes.constEnd() && isColorName(it->toString())
        && it->toString() != m.color) {
        m.color = it->toString();
        changed = true;
    }
    setSide("width", m.width);
    setSide("height", m.height);
    setBool("collapsed", m.collapsed);
    setBool("translucent", m.translucent);
    if (changed)
        scheduleSave();
}

void MemosApp::remove(const QString &id)
{
    const int i = indexOf(id);
    if (i < 0)
        return;
    m_memos.removeAt(i);
    scheduleSave();
}

bool MemosApp::moveToTrash(const QString &title, const QString &text)
{
    QString folder = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    if (folder.isEmpty() || !QFileInfo(folder).isDir())
        folder = QDir::homePath();
    const bool ok = putInTrash(m_trashDir.isEmpty() ? trashDir() : m_trashDir, folder, trashFileName(title, tr("Memo")), text.toUtf8(),
                               QDateTime::currentDateTime());
    if (!ok)
        qWarning("grassfield-memos: a deleted memo could not be written to the Trash; it is kept"); // never its text (ADR-0051)
    return ok;
}

QString MemosApp::tagFor(const QString &id) const
{
    const int i = indexOf(id);
    if (i < 0)
        return {};
    const Memo &m = m_memos.at(i);
    return memoTag(m.id, m.hasPosition, m.x, m.y);
}

void MemosApp::openEmojiPanel()
{
    grassfield::apps::openEmojiPanel();
}

void MemosApp::askJose(const QString &selected) const
{
    grassfield::apps::askJoseOf(selected);
}

void MemosApp::askJoseBeside(const QString &what, const QString &selected, double x, double y, double top, bool writes) const
{
    grassfield::apps::askJoseBeside(what, selected, x, y, top, writes);
}

void MemosApp::refreshFrames()
{
    if (!m_frames) {
        QMetaObject::invokeMethod(this, [this] { emit framesRead(); }, Qt::QueuedConnection);
        return;
    }
    if (m_readingFrames)
        return; // the read on its way answers this call too
    m_readingFrames = true;
    QMetaObject::invokeMethod(
        m_worker,
        [this] {
            const QHash<QString, Frame> frames = m_frames();
            QMetaObject::invokeMethod(
                this,
                [this, frames] {
                    m_readingFrames = false;
                    if (applyFrames(frames))
                        scheduleSave();
                    emit framesRead();
                },
                Qt::QueuedConnection);
        },
        Qt::QueuedConnection);
}

void MemosApp::retag(QObject *window, const QString &tag)
{
    if (auto *w = qobject_cast<QWindow *>(window)) {
        w->setProperty("gfChromeRole", tag);
        emit retagRequested(w, tag);
    }
}

bool MemosApp::applyFrames(const QHash<QString, Frame> &frames)
{
    bool changed = false;
    for (Memo &m : m_memos) {
        const auto it = frames.constFind(m.id);
        if (it == frames.constEnd())
            continue; // not mapped now, or the compositor did not answer: the stored position stays
        if (!m.hasPosition || m.x != it->x || m.y != it->y) {
            m.hasPosition = true;
            m.x = it->x;
            m.y = it->y;
            changed = true;
        }
    }
    return changed;
}

MemosApp::WriteResult MemosApp::write(QList<Memo> snapshot, quint64 generation)
{
    WriteResult r;
    r.generation = generation;
    // The positions as Hyprland sees them now go into this write (a window the compositor does not report keeps its own).
    if (m_frames) {
        r.frames = m_frames();
        for (Memo &m : snapshot) {
            const auto it = r.frames.constFind(m.id);
            if (it != r.frames.constEnd()) {
                m.hasPosition = true;
                m.x = it->x;
                m.y = it->y;
            }
        }
    }
    r.ok = m_store.save(snapshot);
    r.failure = r.ok ? WriteFailure::None : m_store.writeFailure();
    return r;
}

void MemosApp::save()
{
    m_saveTimer.stop();
    if (!m_opened || m_store.readOnly())
        return;
    // The windows push the text they still hold (their short pause), synchronously: the snapshot below has it.
    emit aboutToSave();
    m_saveTimer.stop();
    if (m_writing) {
        m_saveAgain = true; // after the write on its way, with the memos as they are then
        return;
    }
    m_writing = true;
    const QList<Memo> snapshot = m_memos; // shared, copied on the worker's first change
    const quint64 generation = m_changeGen;
    const quint64 sequence = ++m_writeSeq;
    QMetaObject::invokeMethod(
        m_worker,
        [this, snapshot, generation, sequence] {
            const WriteResult r = write(snapshot, generation);
            QMetaObject::invokeMethod(
                this,
                [this, r, sequence] {
                    m_writing = false;
                    finishWrite(r, sequence);
                    if (m_saveAgain) {
                        m_saveAgain = false;
                        save();
                    }
                },
                Qt::QueuedConnection);
        },
        Qt::QueuedConnection);
}

bool MemosApp::saveNow()
{
    m_saveTimer.stop();
    if (!m_opened || m_store.readOnly())
        return false;
    emit aboutToSave();
    m_saveTimer.stop();
    const QList<Memo> snapshot = m_memos;
    const quint64 generation = m_changeGen;
    const quint64 sequence = ++m_writeSeq;
    WriteResult r;
    // After any write already on the worker (the queue keeps the order), then this one; the caller waits (Quit, SIGTERM).
    QMetaObject::invokeMethod(m_worker, [this, &r, &snapshot, generation] { r = write(snapshot, generation); }, Qt::BlockingQueuedConnection);
    finishWrite(r, sequence);
    return r.ok || !dirty();
}

void MemosApp::finishWrite(const WriteResult &r, quint64 sequence)
{
    // A write that ended before a later one was reported (an asynchronous one overtaken by saveNow()) changes nothing.
    if (sequence < m_handledSeq)
        return;
    m_handledSeq = sequence;
    const bool wasDirty = dirty();
    const QString wasError = m_saveError;
    applyFrames(r.frames); // already in the file
    if (r.ok) {
        m_savedGen = qMax(m_savedGen, r.generation);
        m_retryTimer.stop();
        m_retryMs = kRetryMinMs;
        m_saveError.clear();
    } else {
        m_saveError = failureText(r.failure);
        // Still dirty: the next try comes by itself, each time twice as late, up to kRetryMaxMs. Too much text is not
        // retried as it is: the next edit (which may shorten a memo) tries again.
        if (r.failure != WriteFailure::TooLarge) {
            m_retryTimer.start(m_retryMs);
            m_retryMs = qMin(m_retryMs * 2, kRetryMaxMs);
        }
    }
    if (wasDirty != dirty() || wasError != m_saveError)
        emit saveStateChanged();
    emit saved(r.ok);
}

void MemosApp::scheduleSave()
{
    const bool wasDirty = dirty();
    ++m_changeGen;
    m_saveTimer.start();
    if (!wasDirty)
        emit saveStateChanged();
}

void MemosApp::quit()
{
    QCoreApplication::quit();
}

QString MemosApp::clipboardText(bool selection) const
{
    const QClipboard *clipboard = QGuiApplication::clipboard();
    if (!clipboard || (selection && !clipboard->supportsSelection()))
        return {};
    return clipboard->text(selection ? QClipboard::Selection : QClipboard::Clipboard);
}

QVariantList MemosApp::current() const
{
    QVariantList out;
    for (const Memo &m : m_memos)
        out.append(toMap(m));
    return out;
}

bool MemosApp::printText(QQuickTextDocument *document, const QString &title)
{
    QTextDocument *text = document ? document->textDocument() : nullptr;
    if (!text || text->toPlainText().trimmed().isEmpty())
        return false;
    grassfield::apps::printing::sendWritten([text, title](QIODevice *device) { return grassfield::apps::printing::writeText(device, *text, title); },
                                            title, this, [this](const QString &why) {
                                                if (!why.isEmpty())
                                                    emit printFailed();
                                            });
    return true;
}

QString MemosApp::firstLine(const QString &html) const
{
    return memos::firstLine(html);
}

int MemosApp::indexOf(const QString &id) const
{
    for (int i = 0; i < m_memos.size(); ++i) {
        if (m_memos.at(i).id == id)
            return i;
    }
    return -1;
}

QVariantMap MemosApp::toMap(const Memo &m) const
{
    return {{QStringLiteral("id"), m.id},
            {QStringLiteral("color"), m.color},
            {QStringLiteral("html"), m.html},
            {QStringLiteral("width"), m.width},
            {QStringLiteral("height"), m.height},
            {QStringLiteral("collapsed"), m.collapsed},
            {QStringLiteral("translucent"), m.translucent},
            {QStringLiteral("tag"), memoTag(m.id, m.hasPosition, m.x, m.y)}};
}

void MemosApp::readAppearance()
{
    bool dark = true;
    bool reduce = false;
    bool contrast = false;
    bool opaque = false;
    qreal scale = 1;
    QString density = QStringLiteral("comfort");
    QString controlsSide = QStringLiteral("left");
    QString accent = QStringLiteral("multicolor");
    QString highlight = QStringLiteral("automatic");
    QString shortcutSetting;
    const bool middlePaste = middleClickPasteIn(mouseFile());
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
        opaque = a11y.value(QStringLiteral("reduceTransparency")).toBool(false);
        scale = qBound(1.0, a11y.value(QStringLiteral("textSize")).toDouble(1), 1.3);
        density = grassfield::apps::densityName(root.value(QStringLiteral("density")).toString());
        controlsSide = grassfield::apps::controlsSideName(root);
        // Same names as ui/Grassfield/Ui/Accent.js; anything else reads as the default.
        const QStringList names{QStringLiteral("blue"), QStringLiteral("purple"), QStringLiteral("pink"), QStringLiteral("red"),
                                QStringLiteral("orange"), QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")};
        const QJsonObject accentObject = root.value(QStringLiteral("accent")).toObject();
        if (names.contains(accentObject.value(QStringLiteral("color")).toString()))
            accent = accentObject.value(QStringLiteral("color")).toString();
        if (names.contains(accentObject.value(QStringLiteral("highlight")).toString()))
            highlight = accentObject.value(QStringLiteral("highlight")).toString();
        shortcutSetting = root.value(QStringLiteral("keyboard")).toObject().value(QStringLiteral("shortcutStyle")).toString();
    }
    const QString shortcuts = grassfield::apps::shortcutStyle(shortcutSetting, m_macDevice);
    if (dark != m_dark || reduce != m_reduceMotion || contrast != m_increaseContrast || opaque != m_reduceTransparency || scale != m_textScale || density != m_density || controlsSide != m_controlsSide || accent != m_accentColor
        || highlight != m_accentHighlight || shortcuts != m_shortcutStyle || middlePaste != m_middleClickPaste) {
        m_dark = dark;
        m_reduceMotion = reduce;
        m_increaseContrast = contrast;
        m_reduceTransparency = opaque;
        m_textScale = scale;
        m_density = density;
        m_controlsSide = controlsSide;
        m_accentColor = accent;
        m_accentHighlight = highlight;
        m_shortcutStyle = shortcuts;
        m_middleClickPaste = middlePaste;
        emit appearanceChanged();
    }
}

} // namespace memos
