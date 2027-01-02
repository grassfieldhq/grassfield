#include "terminalapp.h"

#include "appscope.h"
#include "autoappearance.h"
#include "chromecaps.h"
#include "controlsside.h"
#include "density.h"
#include "links.h"
#include "printdocument.h"
#include "runmode.h"
#include "shellcall.h"
#include "shortcutstyle.h"
#include "themefile.h"

#include <QBuffer>
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QPointer>
#include <QStandardPaths>
#include <QTime>
#include <QWindow>

#include <algorithm>
#include <cstdio>
#include <ghostty/vt.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>

#include <utility>

#ifndef GRASSFIELD_TERMINAL_HELPERS_DIR
#define GRASSFIELD_TERMINAL_HELPERS_DIR "/usr/lib/grassfield/terminal"
#endif

namespace terminal {

namespace apps = grassfield::apps;

namespace {

QString configFile(const char *name)
{
    return apps::runmode::configDir() + QLatin1Char('/') + QLatin1String(name);
}

GhosttyColorRgb rgb(const QColor &c)
{
    return {uint8_t(c.red()), uint8_t(c.green()), uint8_t(c.blue())};
}

ThemeFile themeOf(const QString &path)
{
    QFile file(path);
    return !path.isEmpty() && file.size() <= kThemeFileMax && file.open(QIODevice::ReadOnly) ? readTheme(file.readAll()) : ThemeFile();
}

} // namespace

TerminalApp::TerminalApp(const Launch &launch, QObject *parent)
    : QObject(parent)
    , m_launch(launch)
    , m_settings(configFile("terminal.json"))
    , m_state(apps::runmode::stateDir() + QStringLiteral("/terminal-windows.json"))
    , m_shader(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/grassfield/terminal-shaders"), ShaderFile::installedCompiler())
    , m_scopes(QDBusConnection::sessionBus())
    , m_announcer(QDBusConnection::sessionBus())
    , m_macDevice(apps::macDeviceHere())
{
    connect(&m_settings, &TerminalSettings::changed, this, &TerminalApp::applySettings);
    applySettings();
    m_dropped.follow(qGuiApp);
    connect(&m_announcer, &Announcer::paneAsked, this, &TerminalApp::paneAsked);
    connect(qGuiApp, &QGuiApplication::focusWindowChanged, this, &TerminalApp::focusWindowChanged);

    // Appearance follows grassfield.json (read only), as every Grassfield app's.
    const auto reread = [this] {
        const QString file = configFile("grassfield.json"), folder = QFileInfo(file).absolutePath();
        if (QFileInfo(folder).isDir() && !m_watcher.directories().contains(folder))
            m_watcher.addPath(folder);
        if (QFileInfo::exists(file) && !m_watcher.files().contains(file))
            m_watcher.addPath(file);
        apps::watchCapabilities(m_watcher);
        readAppearance();
    };
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, reread);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, reread);
    reread();
    connect(&m_autoTimer, &QTimer::timeout, this, [this] {
        apps::armOnTheMinute(m_autoTimer);
        if (m_autoAppearance)
            readAppearance();
    });
    apps::armOnTheMinute(m_autoTimer);
}

TerminalApp::~TerminalApp()
{
    // Each one leaves the list as it goes.
    qDeleteAll(std::exchange(m_sessions, {})); // before what they tell their news to
}

QObject *TerminalApp::focusWindow() const
{
    return QGuiApplication::focusWindow();
}

qint64 TerminalApp::processId() const
{
    return QCoreApplication::applicationPid();
}

void TerminalApp::readAppearance()
{
    QJsonObject root;
    if (QFile file(configFile("grassfield.json")); file.open(QIODevice::ReadOnly) && file.size() < 1024 * 1024)
        root = QJsonDocument::fromJson(file.readAll()).object();
    const auto choice = [](const QJsonObject &from, const char *key, const QStringList &names, const char *otherwise) {
        const QString value = from.value(QLatin1String(key)).toString();
        return names.contains(value) ? value : QString::fromLatin1(otherwise);
    };
    const QString setting = root.value(QLatin1String("appearance")).toString();
    m_autoAppearance = setting == QLatin1String("auto");
    const QJsonObject access = root.value(QLatin1String("accessibility")).toObject();
    const QJsonObject accent = root.value(QLatin1String("accent")).toObject();
    // Same names as ui/Grassfield/Ui/Accent.js; anything else reads as the default.
    static const QStringList accents{QStringLiteral("blue"),   QStringLiteral("purple"), QStringLiteral("pink"),  QStringLiteral("red"),
                                     QStringLiteral("orange"), QStringLiteral("yellow"), QStringLiteral("green"), QStringLiteral("graphite")};
    const QVariantMap now{
        {QStringLiteral("dark"), root.isEmpty() || apps::isDarkAppearance(setting, QTime::currentTime())},
        {QStringLiteral("reduceMotion"), access.value(QLatin1String("reduceMotion")).toBool(false)},
        {QStringLiteral("increaseContrast"), access.value(QLatin1String("increaseContrast")).toBool(false)},
        {QStringLiteral("reduceTransparency"), access.value(QLatin1String("reduceTransparency")).toBool(false)},
        {QStringLiteral("textScale"), qBound(1.0, access.value(QLatin1String("textSize")).toDouble(1), 1.3)},
        {QStringLiteral("density"), apps::densityName(root.value(QLatin1String("density")).toString())},
        {QStringLiteral("controlsSide"), apps::controlsSideName(root)},
        {QStringLiteral("accentColor"), choice(accent, "color", accents, "multicolor")},
        {QStringLiteral("accentHighlight"), choice(accent, "highlight", accents, "automatic")},
        {QStringLiteral("shortcutStyle"), apps::shortcutStyle(root.value(QLatin1String("keyboard")).toObject().value(QLatin1String("shortcutStyle")).toString(), m_macDevice)},
        {QStringLiteral("titlebarDoubleClick"),
         choice(root.value(QLatin1String("windows")).toObject(), "titlebarDoubleClick", {QStringLiteral("minimize"), QStringLiteral("none")}, "zoom")},
        {QStringLiteral("canMinimize"), apps::minimizeAvailableInFile()},
    };
    if (now == m_appearance)
        return;
    m_appearance = now;
    emit appearanceChanged();
}

// --- sessions ------------------------------------------------------------------------------------------------------------

void TerminalApp::applySettings()
{
    m_announcer.setCommands(m_settings.value(QStringLiteral("commands.notify")).toBool());
    m_announcer.setSound(m_settings.value(QStringLiteral("bell.sound")).toBool());
    m_shader.load(m_settings.value(QStringLiteral("shader.file")).toString());
    for (Session *s : std::as_const(m_sessions))
        apply(s);
}

// The process's budget for history and images, shared by the panes there are now (ST-A07).
void TerminalApp::shareMemory()
{
    for (Session *s : std::as_const(m_sessions))
        s->setMemoryShare(int(m_sessions.size()));
}

void TerminalApp::apply(Session *session) const
{
    const QString shape = m_settings.value(QStringLiteral("cursor.shape")).toString();
    session->setCursor(shape == QLatin1String("bar") ? 0 : shape == QLatin1String("underline") ? 2 : 1, m_settings.value(QStringLiteral("cursor.blinks")).toBool());
    session->setHistory(m_settings.value(QStringLiteral("history.lines")).toInt());
    session->setClipboardReadAsks(m_settings.value(QStringLiteral("clipboard.readAsks")).toBool());
}

Session *TerminalApp::newSession(const QString &directory, bool launched, const QString &text)
{
    Session::Request request;
    request.environment = m_launch.environment;
    // Asked with a limit on the wait (ST-A04): a folder on a server that no longer answers opens the home folder instead of
    // holding every window.
    request.directory = QFile::encodeName(folderAnswers(directory) ? directory : QDir::homePath());
    request.integration = QByteArrayLiteral("/usr/share/ghostty");
    request.helpers = QByteArrayLiteral(GRASSFIELD_TERMINAL_HELPERS_DIR);
    request.adopt = [this](pid_t pid, const std::function<void()> &done) { m_scopes.adopt(pid, done); };
    if (launched) {
        request.command = m_launch.command;
        request.hold = m_launch.hold;
    }
    auto *session = new Session(request, this);
    m_sessions << session;
    connect(session, &QObject::destroyed, this, [this](QObject *gone) {
        m_sessions.removeIf([gone](Session *s) { return static_cast<QObject *>(s) == gone; });
        shareMemory();
    });
    shareMemory();
    if (launched)
        connect(session, &Session::runningChanged, this, [this, session] {
            if (!session->running())
                m_exitCode = session->startFailed() ? 127 : session->exitCode();
        });
    connect(session, &Session::clipboardWritten, this, [](const QString &written, bool primary) {
        QClipboard *clipboard = QGuiApplication::clipboard();
        if (!primary || clipboard->supportsSelection())
            clipboard->setText(written, primary ? QClipboard::Selection : QClipboard::Clipboard);
    });
    apply(session);
    if (!m_colors.ansi.isEmpty())
        session->setColors(m_colors);
    m_announcer.watch(session);
    if (!text.isEmpty())
        session->feed(text.toUtf8() + "\x1b[0m\r\n\x1b[2m" + tr("Text from an earlier session").toUtf8() + "\x1b[0m\r\n");
    return session;
}

void TerminalApp::endSession(Session *session)
{
    if (!session)
        return;
    m_announcer.forget(session);
    session->deleteLater();
}

QString TerminalApp::shownPath(const QString &directory)
{
    const QString home = QDir::homePath();
    if (directory == home || directory.startsWith(home + QLatin1Char('/')))
        return QLatin1Char('~') + Session::cleanText(directory.mid(home.size()), 4096);
    return Session::cleanText(directory, 4096);
}

// --- colours and fonts ---------------------------------------------------------------------------------------------------

bool TerminalApp::isDark(const QString &themeFile, bool otherwise) const
{
    const QColor ground = themeOf(themeFile).background;
    if (!ground.isValid())
        return otherwise;
    const GhosttyColorRgb c = rgb(ground);
    return ghostty_color_perceived_luminance(&c) <= 0.5;
}

QVariantMap TerminalApp::setColors(const QVariantMap &own, const QString &themeFile)
{
    QVariantMap used = own;
    const ThemeFile theme = themeOf(themeFile);
    const auto put = [&used](const char *name, const QColor &color) {
        if (color.isValid())
            used.insert(QLatin1String(name), color);
    };
    SessionColors colors;
    const QVariantList ansi = own.value(QStringLiteral("ansi")).toList();
    for (const QVariant &c : ansi)
        colors.ansi << c.value<QColor>();
    if (!theme.isEmpty()) {
        put("foreground", theme.foreground);
        put("background", theme.background);
        put("cursor", theme.cursor.isValid() ? theme.cursor : theme.foreground);
        put("cursorText", theme.cursorText.isValid() ? theme.cursorText : theme.background);
        put("selection", theme.selection);
        // The theme's selection with the text's own colours, unless it says another.
        if (theme.selection.isValid())
            used.insert(QStringLiteral("selectedText"), theme.selectionText.isValid() ? theme.selectionText : QColor(Qt::transparent));
        if (!theme.palette.isEmpty() && theme.palette.lastKey() >= 16) {
            GhosttyColorRgb standard[256];
            ghostty_color_palette_default(standard);
            for (int i = int(colors.ansi.size()); i < 256; ++i)
                colors.ansi << QColor(standard[i].r, standard[i].g, standard[i].b);
        }
        for (auto i = theme.palette.cbegin(); i != theme.palette.cend(); ++i) {
            if (i.key() < colors.ansi.size())
                colors.ansi[i.key()] = i.value();
        }
    }
    colors.foreground = used.value(QStringLiteral("foreground")).value<QColor>();
    colors.background = used.value(QStringLiteral("background")).value<QColor>();
    colors.cursor = used.value(QStringLiteral("cursor")).value<QColor>();
    colors.dark = used.value(QStringLiteral("dark")).toBool();
    m_colors = colors;
    m_shader.setPalette(colors.ansi);
    for (Session *s : std::as_const(m_sessions))
        s->setColors(m_colors);
    return used;
}

QStringList TerminalApp::themeFolders()
{
    const QString config = QFileInfo(apps::runmode::configDir()).absolutePath();
    return {apps::runmode::configDir() + QStringLiteral("/terminal-themes"), config + QStringLiteral("/ghostty/themes"), QStringLiteral("/usr/share/ghostty/themes")};
}

QVariantList TerminalApp::themes() const
{
    QMap<QString, QString> files; // the person's own come before the system's of the same name
    const QStringList folders = themeFolders();
    for (const QString &folder : folders) {
        const QFileInfoList all = QDir(folder).entryInfoList(QDir::Files | QDir::Readable, QDir::Name);
        for (const QFileInfo &file : all) {
            if (!files.contains(file.fileName()) && file.size() <= kThemeFileMax)
                files.insert(file.fileName(), file.absoluteFilePath());
        }
    }
    QVariantList out;
    for (auto i = files.cbegin(); i != files.cend(); ++i)
        out << QVariantMap{{QStringLiteral("name"), Session::cleanText(i.key(), 64)}, {QStringLiteral("file"), i.value()}};
    return out;
}

bool TerminalApp::isTheme(const QString &file) const
{
    return !themeOf(file).isEmpty();
}

QStringList TerminalApp::fixedFamilies() const
{
    QStringList out;
    const QStringList all = QFontDatabase::families();
    std::copy_if(all.cbegin(), all.cend(), std::back_inserter(out),
                 [](const QString &family) { return QFontDatabase::isFixedPitch(family) && !QFontDatabase::isPrivateFamily(family); });
    return out;
}

// --- links, clipboard, print ---------------------------------------------------------------------------------------------

QString TerminalApp::followLink(const QString &address)
{
    // A development session never acts on its owner's applications (ADR-0019).
    const bool acts = !apps::runmode::dev();
    switch (linkUse(address)) {
    case LinkUse::Open:
        return acts && apps::startApplication(QStringLiteral("xdg-open"), {QString::fromLatin1(QUrl(address).toEncoded())}) ? QStringLiteral("opened") : QString();
    case LinkUse::Show: {
        QDBusMessage show = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"),
                                                           QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItems"));
        show << QStringList{QString::fromLatin1(QUrl(address).toEncoded())} << QString();
        return acts && QDBusConnection::sessionBus().send(show) ? QStringLiteral("shown") : QString();
    }
    case LinkUse::Copy:
        break;
    }
    copyText(address);
    return QStringLiteral("copied");
}

QString TerminalApp::linkText(const QString &address)
{
    return terminal::linkText(address);
}

void TerminalApp::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

bool TerminalApp::copy(Session *session, bool styled)
{
    const QString text = session ? session->selectedText() : QString();
    if (text.isEmpty())
        return false;
    auto *data = new QMimeData;
    data->setText(text);
    if (styled)
        data->setHtml(session->selectedHtml());
    QGuiApplication::clipboard()->setMimeData(data);
    return true;
}

void TerminalApp::askJose(Session *session) const
{
    if (session)
        apps::askJoseOf(session->selectedText());
}

bool TerminalApp::canPaste() const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    return data && (data->hasText() || data->hasUrls());
}

QString TerminalApp::clipboardText(Session *into) const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    if (!data)
        return {};
    const QList<QUrl> urls = data->hasUrls() ? data->urls() : QList<QUrl>();
    const bool files = !urls.isEmpty() && std::all_of(urls.cbegin(), urls.cend(), [](const QUrl &u) { return u.isLocalFile(); });
    return files ? quoted(urls, into) : data->text();
}

QString TerminalApp::quotedPath(const QString &path, const QString &shell)
{
    // What no shell reads in any way of its own stays as it is.
    const bool plain = !path.isEmpty() && std::all_of(path.cbegin(), path.cend(), [](QChar c) {
        return c.unicode() < 0x80 ? c.isLetterOrNumber() || QStringLiteral("/._-+,:@%").contains(c) : c.isLetterOrNumber();
    });
    if (plain && !path.startsWith(QLatin1Char('-')))
        return path;
    const QChar quote = QLatin1Char('\''), slash = QLatin1Char('\\'), twice = QLatin1Char('"');
    const bool nu = shell == QLatin1String("nu"), elvish = shell == QLatin1String("elvish");
    const QChar around = nu && path.contains(quote) ? twice : quote;
    QString out(around);
    for (const QChar c : path) {
        if (around == twice)
            out += c == slash || c == twice ? QString(slash) + c : QString(c);
        else if (elvish)
            out += c == quote ? QString(2, quote) : QString(c);
        else if (!nu && (c == quote || c == slash)) // sh, bash, zsh, and fish, which reads \' and \\ between the quotes too
            out += QString(quote) + slash + c + quote;
        else
            out += c;
    }
    return out + around;
}

QString TerminalApp::quoted(const QList<QUrl> &urls, Session *into) const
{
    const QString shell = into ? into->frontProgram() : QString();
    QStringList out;
    for (const QUrl &url : urls)
        out << quotedPath(url.isLocalFile() ? url.toLocalFile() : url.toString(QUrl::FullyEncoded), shell);
    return out.join(QLatin1Char(' '));
}

void TerminalApp::dropFiles(const QList<QUrl> &urls, Session *into, QObject *pane)
{
    m_dropped.with(urls, [this, session = QPointer<Session>(into), target = QPointer<QObject>(pane)](const QList<QUrl> &files) {
        // The pane or its program may have ended while the portal answered.
        if (session && target)
            QMetaObject::invokeMethod(target, "dropRead", Q_ARG(QString, quoted(files, session)));
    });
}

QString TerminalApp::paste(Session *session, const QString &text, bool sure)
{
    if (!session)
        return {};
    switch (session->paste(text, sure)) {
    case Session::Paste::Sent:
        return QStringLiteral("sent");
    case Session::Paste::Asks:
        return QStringLiteral("asks");
    case Session::Paste::Nothing:
        break;
    }
    return {};
}

bool TerminalApp::printText(Session *session)
{
    if (!session)
        return false;
    // What is printed is bounded (ST-A07): a history of a million lines laid out on pages would take the memory of every pane
    // with it. The end is what a person prints; a selection chooses anything else.
    bool cut = false, more = false;
    QString text = printedText(session->hasSelection() ? session->selectedText() : session->plainText(kPrintLines, &more), &cut);
    if (text.isEmpty())
        return false;
    if (cut || more)
        emit failed(tr("Only the last %L1 lines are printed.").arg(kPrintLines));
    const QString title = session->title();
    const apps::printing::Done done = [this](const QString &why) {
        if (!why.isEmpty())
            emit failed(tr("The text couldn’t be printed."));
    };
    // Laid out and written as a PDF off the interface's thread, as Preview does; sent to the portal from this one (or not at all
    // once the backend goes: the pool waits for its job first).
    m_printer.start([this, text, title, done] {
        const QByteArray pdf = printedPdf(text, title);
        QMetaObject::invokeMethod(this, [this, pdf, title, done] {
            if (pdf.isEmpty()) {
                qWarning("grassfield-terminal: the text could not be made into a PDF");
                done(QStringLiteral("the document could not be made into a PDF"));
                return;
            }
            apps::printing::sendWritten([pdf](QIODevice *device) { return device->write(pdf) == pdf.size(); }, title, this, done);
        }, Qt::QueuedConnection);
    });
    return true;
}

QString TerminalApp::printedText(QString text, bool *cut)
{
    while (!text.isEmpty() && text.back().isSpace())
        text.chop(1);
    // The last kPrintLines lines: found from the end.
    qsizetype from = text.size();
    for (int lines = 0; lines < kPrintLines && from > 0; ++lines)
        from = text.lastIndexOf(QLatin1Char('\n'), from - 1);
    if (cut)
        *cut = from > 0;
    return from > 0 ? text.mid(from + 1) : text;
}

QByteArray TerminalApp::printedPdf(const QString &text, const QString &title)
{
    QTextDocument document;
    QFont font(QStringLiteral("monospace"));
    font.setStyleHint(QFont::Monospace);
    font.setPointSizeF(9); // eighty columns on A4 between the margins
    document.setDefaultFont(font);
    document.setPlainText(text);
    QByteArray pdf;
    QBuffer buffer(&pdf);
    return buffer.open(QIODevice::WriteOnly) && apps::printing::writeText(&buffer, document, title) ? pdf : QByteArray();
}

// --- the windows to bring back -------------------------------------------------------------------------------------------

QVariantList TerminalApp::savedWindows()
{
    const QVariantList windows = m_launch.single ? QVariantList() : m_state.load();
    // Every folder a pane comes back in is asked about now, together (ST-A04): when a server does not answer, the panes wait for it
    // once (newSession), not one after the other.
    std::function<void(const QVariant &)> ask = [&ask](const QVariant &value) {
        if (value.typeId() == QMetaType::QVariantList) {
            for (const QVariant &v : value.toList())
                ask(v);
        } else if (value.typeId() == QMetaType::QVariantMap) {
            const QVariantMap map = value.toMap();
            for (auto i = map.cbegin(); i != map.cend(); ++i) {
                if (i.key() == QLatin1String("directory"))
                    folderAnswers(i.value().toString(), 0);
                else
                    ask(i.value());
            }
        }
    };
    ask(windows);
    return windows;
}

void TerminalApp::saveWindows(const QVariantList &windows)
{
    if (!m_launch.single)
        m_state.save(windows);
}

QString TerminalApp::heldText(Session *session) const
{
    const bool kept = session && m_settings.value(QStringLiteral("history.bringBackText")).toBool();
    // Asked of every pane each time the windows are written down: only the end of the history is read (ST-A07).
    return kept ? QString::fromUtf8(session->styledText(WindowState::kTextMax, WindowState::kTextRows)) : QString();
}

bool TerminalApp::sessionEnding()
{
    // It locks this file for as long as it runs. The kernel's list says so without a lock of ours, which would make a Log Out that
    // starts at that moment give up.
    const QByteArray folder = qEnvironmentVariableIsEmpty("XDG_RUNTIME_DIR") ? QByteArrayLiteral("/tmp") : qgetenv("XDG_RUNTIME_DIR");
    struct stat file = {};
    if (::stat((folder + "/grassfield-session-end.lock").constData(), &file) != 0)
        return false;
    char place[64];
    std::snprintf(place, sizeof place, "%02x:%02x:%llu", major(file.st_dev), minor(file.st_dev), static_cast<unsigned long long>(file.st_ino));
    QFile locks(QStringLiteral("/proc/locks"));
    if (!locks.open(QIODevice::ReadOnly))
        return false;
    const QList<QByteArray> lines = locks.readAll().split('\n'); // "1: FLOCK  ADVISORY  WRITE 812 00:1a:57 0 EOF"
    return std::any_of(lines.cbegin(), lines.cend(), [&place](const QByteArray &line) {
        const QList<QByteArray> words = line.simplified().split(' ');
        return words.value(1) == "FLOCK" && words.value(5) == place;
    });
}

} // namespace terminal
