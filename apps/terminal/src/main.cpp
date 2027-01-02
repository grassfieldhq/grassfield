#include "globalmenu.h"
#include "dragpicture.h"
#include "inputcolors.h"
#include "inputsecrets.h"
#include "keywindow.h"
#include "launchoptions.h"
#include "runmode.h"
#include "terminalapp.h"
#include "terminalinstance.h"
#include "terminalview.h"
#include "textrender.h"
#include "translationloader.h"
#include "windowchrome.h"

#include <QDBusConnection>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QLibraryInfo>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QSocketNotifier>
#include <QUrl>

#include <csignal>
#include <cstdio>
#include <sys/socket.h>
#include <unistd.h>

#ifndef GRASSFIELD_TERMINAL_QML_DIR
#define GRASSFIELD_TERMINAL_QML_DIR "/usr/share/grassfield/terminal/qml"
#endif
#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown" // the real one comes from VERSION (cmake/GrassfieldVersion.cmake, build-direct.sh)
#endif

namespace {

// SIGTERM (the session's logout, systemd stopping the app's scope), SIGINT and SIGHUP quit through the event loop, so the windows
// to bring back are written first. The handler only writes one byte to a socket pair (async-signal-safe).
int g_signalPipe[2] = {-1, -1};

void onSignal(int)
{
    const char byte = 1;
    [[maybe_unused]] const ssize_t n = ::write(g_signalPipe[0], &byte, 1);
}

void quitOnSignals(QGuiApplication &app, QObject *root)
{
    if (::socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, g_signalPipe) != 0)
        return;
    auto *notifier = new QSocketNotifier(g_signalPipe[1], QSocketNotifier::Read, &app);
    QObject::connect(notifier, &QSocketNotifier::activated, root, [notifier, root] {
        char byte;
        [[maybe_unused]] const ssize_t n = ::read(g_signalPipe[1], &byte, 1);
        notifier->setEnabled(false);
        QMetaObject::invokeMethod(root, "sessionEnds");
        QCoreApplication::exit(0); // not quit(): it asks the windows first, and one with a running program would refuse
    });
    struct sigaction action = {};
    action.sa_handler = onSignal;
    sigemptyset(&action.sa_mask);
    action.sa_flags = SA_RESTART;
    for (const int signal : {SIGTERM, SIGINT, SIGHUP})
        ::sigaction(signal, &action, nullptr);
}

// --help, --version and a line that cannot be run: said in the terminal it was typed in, without a display.
int answer(int argc, char *argv[], const QList<QByteArray> &arguments)
{
    QCoreApplication app(argc, argv);
    grassfield::i18n::installForApplication();
    const terminal::LaunchOptions options = terminal::parseLaunchOptions(arguments); // again, in the person's language
    if (!options.error.isEmpty()) {
        std::fprintf(stderr, "grassfield-terminal: %s\n\n%s", qUtf8Printable(options.error), qUtf8Printable(terminal::launchHelp()));
        return 2;
    }
    std::printf("%s", options.help ? qUtf8Printable(terminal::launchHelp()) : "grassfield-terminal " GRASSFIELD_VERSION "\n");
    return 0;
}

// The folder of a launch: the one it names, else the one it was started in, which says nothing when it is the root (systemd) or
// the home folder (a launcher). Empty for none.
QString launchFolder(const QByteArray &asked)
{
    const QString here = QDir::currentPath();
    if (asked.isEmpty())
        return here == QLatin1String("/") || here == QDir::homePath() ? QString() : here;
    const QString folder = QDir::cleanPath(QDir(here).absoluteFilePath(QFile::decodeName(asked)));
    if (QFileInfo(folder).isDir())
        return folder;
    qWarning("grassfield-terminal: %s is not a folder; opening the home folder", asked.constData());
    return {};
}

} // namespace

int main(int argc, char *argv[])
{
    // The session's environment, for the programs in the panes: before anything of ours is added to it.
    terminal::Launch launch;
    launch.environment = terminal::processEnvironment();
    QList<QByteArray> arguments;
    for (int i = 1; i < argc; ++i)
        arguments << QByteArray(argv[i]);
    const terminal::LaunchOptions options = terminal::parseLaunchOptions(arguments);
    argc = 1; // Qt gets none of them: it would take its own options out of a command
    argv[1] = nullptr;
    if (options.help || options.version || !options.error.isEmpty())
        return answer(argc, argv, arguments);

    // The Grassfield controls style when it is installed, the Basic style otherwise (as the other apps, GF-085).
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QStringList roots = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
        roots += qEnvironmentVariable("QML2_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
        roots << QLibraryInfo::path(QLibraryInfo::QmlImportsPath);
        bool installed = false;
        for (const QString &root : std::as_const(roots))
            installed = installed || QFileInfo::exists(root + QStringLiteral("/Grassfield/qmldir"));
        qputenv("QT_QUICK_CONTROLS_STYLE", installed ? "Grassfield" : "Basic");
        if (installed && qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_FALLBACK_STYLE"))
            qputenv("QT_QUICK_CONTROLS_FALLBACK_STYLE", "Basic");
    }

    QGuiApplication app(argc, argv);
    // The app's static text is rasterised natively (ADR-0039 Q5, step 19), as every app.
    grassfield::apps::applyTextRenderType();
    // Before any QML: no global menu item may hold Qt's first shortcut id (globalmenu.h).
    grassfield::apps::reserveFirstShortcutId(app);
    // ADR-0015: each window draws its own chrome (QML property gfChromeRole), tagged for the compositor.
    new grassfield::apps::ChromeTagger(&app);
    grassfield::i18n::installForApplication(); // English source; fr via grassfield_fr.qm
    app.setApplicationName(QStringLiteral("grassfield-terminal"));
    app.setApplicationVersion(QStringLiteral(GRASSFIELD_VERSION));
    app.setOrganizationName(QStringLiteral("Grassfield"));
    app.setDesktopFileName(options.appId.isEmpty() ? QStringLiteral("org.grassfield.Terminal") : options.appId); // Wayland app id
    // The app quits when nothing of it is left (Main.qml), not when a window closes.
    app.setQuitOnLastWindowClosed(false);

    launch.command = options.command;
    launch.title = terminal::Session::cleanText(options.title, 256);
    launch.hold = options.hold;
    launch.single = options.ownProcess();

    terminal::TerminalInstance instance;
    QDBusConnection bus = QDBusConnection::sessionBus();
    const QString folder = launchFolder(options.workingDirectory);
    if (!launch.single && bus.isConnected()) {
        const terminal::Claim claim = terminal::claimOrHandOver(bus, &instance, options.dropDown, folder, qEnvironmentVariable("XDG_ACTIVATION_TOKEN"));
        // The running Terminal says nothing (ST-A03): the person is told, within two seconds.
        if (claim == terminal::Claim::Silent)
            return grassfield::apps::secondstart::sayNotAnswering(bus, QCoreApplication::translate("SecondStart", "Terminal"), QStringLiteral("org.grassfield.Terminal"));
        if (claim == terminal::Claim::Leave)
            return 0;
    }

    terminal::TerminalView::registerType();
    // The backend outlives the engine (declared first, destroyed last).
    terminal::TerminalApp backend(launch);
    app.installEventFilter(backend.keys());

    QQmlApplicationEngine engine;
    // ADR-0039 step 17: a window keeps its key look while a shell menu holds the keyboard (keywindow.h).
    new grassfield::apps::KeyWindow(&engine);
    GrassfieldInput::keepSecrets(); // a password being typed is not the input method's (inputsecrets.h)
    GrassfieldInput::followColors(&engine);
    GrassfieldDrag::keepPicture(); // a tab held follows the pointer where it was taken (dragpicture.h)
    engine.setUiLanguage(grassfield::i18n::uiLocale().name()); // the words' language; the default locale follows the region
    // Installed Grassfield.Ui lives in the system QML directory; QML_IMPORT_PATH (the tree's ui/ in a dev session) is added
    // after it in reverse, so that its first entry is searched first (as the other apps).
    engine.addImportPath(QStringLiteral("/usr/lib/qt6/qml"));
    const QStringList devPaths = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
    for (auto it = devPaths.crbegin(); it != devPaths.crend(); ++it)
        engine.addImportPath(*it);

    QString qmlDir = qEnvironmentVariable("GRASSFIELD_TERMINAL_QML");
    if (qmlDir.isEmpty())
        qmlDir = QStringLiteral(GRASSFIELD_TERMINAL_QML_DIR);
    engine.setInitialProperties({{QStringLiteral("backend"), QVariant::fromValue(&backend)},
                                 {QStringLiteral("globalMenu"), grassfield::apps::globalMenuAvailable()}});
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl::fromLocalFile(QDir(qmlDir).absoluteFilePath(QStringLiteral("Main.qml"))));
    if (engine.rootObjects().isEmpty())
        return 1;
    QObject *root = engine.rootObjects().constFirst();
    // The registrar may appear later or restart: every window's menus follow it.
    grassfield::apps::followGlobalMenu(root, "globalMenu");
    quitOnSignals(app, root);
    backend.keys()->setAct([root](QWindow *window, const QString &action, bool repeated) {
        QVariant done;
        QMetaObject::invokeMethod(root, "act", Q_RETURN_ARG(QVariant, done), Q_ARG(QVariant, QVariant::fromValue(static_cast<QObject *>(window))), Q_ARG(QVariant, action),
                                  Q_ARG(QVariant, repeated));
        return done.toBool();
    });

    const auto open = [root](const QString &where, const QString &token) {
        // The token for Qt's next activation request, then the window.
        if (!token.isEmpty())
            qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
        QMetaObject::invokeMethod(root, "launched", Q_ARG(QVariant, where));
    };
    const auto dropDown = [root](const QString &token) {
        if (!token.isEmpty())
            qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
        QMetaObject::invokeMethod(root, "toggleDropDown");
    };
    QObject::connect(&instance, &terminal::TerminalInstance::windowRequested, root, open);
    QObject::connect(&instance, &terminal::TerminalInstance::dropDownRequested, root, dropDown);
    if (options.dropDown)
        dropDown(QString());
    else
        open(folder, QString());
    const int status = app.exec();
    return launch.single && status == 0 ? backend.exitCode() : status;
}
