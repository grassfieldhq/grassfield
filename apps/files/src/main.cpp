#include <QApplication>
#include "runmode.h"
#include <QCommandLineParser>
#include <QDir>
#include <QEventLoopLocker>
#include <QFileInfo>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <memory>

#include "translationloader.h"
#include "applicationslogic.h"
#include "archivelogic.h"
#include "filelogic.h"
#include "filesapp.h"
#include "filesinstance.h"
#include "globalmenu.h"
#include "dragpicture.h"
#include "inputcolors.h"
#include "inputsecrets.h"
#include "keywindow.h"
#include "shownwindows.h"
#include "windowchrome.h"
#include "appicons.h"
#include "imageproviders.h"
#include "navlogic.h"
#include "serverdocuments.h"
#include "serverdocumentsmain.h"
#include "phones.h"
#include "picturecopy.h"
#include "searchcommand.h"
#include "textrender.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>

#include <KIO/CopyJob>
#include <KIO/ListJob>
#include <KIO/RestoreJob>

#include <algorithm>
#include <csignal>
#include <cstdio>

#ifndef GRASSFIELD_FILES_QML_DIR
#define GRASSFIELD_FILES_QML_DIR "/usr/share/grassfield/files/qml"
#endif
#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown" // the real one comes from VERSION (cmake/GrassfieldVersion.cmake, build-direct.sh)
#endif

int main(int argc, char *argv[])
{
    // The icon decoder child (AppIcons::loadIsolated runs this binary): decode stdin to a PNG on stdout and nothing else.
    if (AppIcons::isDecodeChildInvocation(argc, argv))
        return AppIcons::decodeChildMain(argc, argv);
    // The child that makes a copy of a picture, or a PDF of pictures (PictureJob runs this binary).
    if (PictureCopy::isChildInvocation(argc, argv))
        return PictureCopy::childMain(argc, argv);
    // The child that lists the phones plugged in (Phones runs this binary).
    if (Phones::isChildInvocation(argc, argv))
        return Phones::childMain(argc, argv);
    // Session start (config/hypr/grassfield/autostart.lua; decision F-19 of docs/specs/files.md): Grassfield's apps become the
    // Grassfield session's defaults for their types where the user's grassfield-mimeapps.list has no entry yet; nothing else
    // runs, no window. Only in that session: elsewhere the name is not in XDG_CURRENT_DESKTOP and nothing is written.
    if (argc == 2 && qstrcmp(argv[1], "--seed-default-apps") == 0) {
        QCoreApplication core(argc, argv);
        if (DefaultApps::grassfieldDesktop(qEnvironmentVariable("XDG_CURRENT_DESKTOP"))) {
            QStringList dirs;
            for (const QString &data : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation))
                dirs << data + QStringLiteral("/applications");
            // Omarchy's shipped defaults, read as data (an explicit choice of the user's is told from them: seedsAllowed).
            const QString omarchy = qEnvironmentVariableIsEmpty("OMARCHY_PATH") ? QStringLiteral("/usr/share/omarchy") : qEnvironmentVariable("OMARCHY_PATH");
            // Every list the lookup reads after the session's own, in the specification's order ($XDG_CONFIG_HOME,
            // $XDG_CONFIG_DIRS, then the data directories' applications/): a choice in any of them is kept.
            QStringList desktops;
            for (const QString &name : qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(QLatin1Char(':'), Qt::SkipEmptyParts))
                desktops << name.toLower();
            const QStringList lists = DefaultApps::lookupLists(QStandardPaths::standardLocations(QStandardPaths::GenericConfigLocation),
                                                               QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation), desktops);
            DefaultApps::seedSessionDefaults(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation), dirs, omarchy, lists);
            // Sanaga and Notes (ADR-0055 D-6): once, and a later choice of the person's always wins.
            DefaultApps::seedBundledApps(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation),
                                         grassfield::apps::runmode::stateDir() + QStringLiteral("/default-apps.state"), dirs, omarchy, lists);
        }
        return 0;
    }
    // The desktop's Move to Trash (ADR-0022: the desktop's file operations are Files operations): KIO's trash, which keeps
    // KIO's record of the Trash and tells every open listing of it (gio trash did neither; audit 2026-11-30, 3.2). One process
    // per operation, no window, nothing asked: `--trash -- PATH...` (absolute paths). Exit status 0 when every item went to
    // the Trash, 1 when the job failed (its error on stderr), 2 for a usage error.
    if (argc >= 2 && qstrcmp(argv[1], "--trash") == 0) {
        QCoreApplication core(argc, argv);
        QStringList paths = core.arguments().mid(2);
        if (!paths.isEmpty() && paths.constFirst() == QLatin1String("--"))
            paths.removeFirst();
        QList<QUrl> urls;
        for (const QString &path : std::as_const(paths)) {
            if (!path.startsWith(QLatin1Char('/'))) {
                std::fprintf(stderr, "grassfield-files: --trash takes absolute paths\n");
                return 2;
            }
            urls << QUrl::fromLocalFile(path);
        }
        if (urls.isEmpty()) {
            std::fprintf(stderr, "usage: grassfield-files --trash -- PATH...\n");
            return 2;
        }
        KIO::CopyJob *job = KIO::trash(urls, KIO::HideProgressInfo);
        job->setUiDelegate(nullptr);
        if (!job->exec()) {
            std::fprintf(stderr, "grassfield-files: %s\n", qUtf8Printable(job->errorString()));
            return 1;
        }
        return 0;
    }
    // The undo of the desktop's Move to Trash: `--put-back -- PATH...`, the paths they were trashed from. The last item trashed from
    // each path goes back there, all of them or none, and never over an item that took the name since (KIO's error). Same exit
    // statuses as --trash.
    if (argc >= 2 && qstrcmp(argv[1], "--put-back") == 0) {
        QCoreApplication core(argc, argv);
        QStringList paths = core.arguments().mid(2);
        if (!paths.isEmpty() && paths.constFirst() == QLatin1String("--"))
            paths.removeFirst();
        if (paths.isEmpty() || std::any_of(paths.cbegin(), paths.cend(), [](const QString &path) { return !path.startsWith(QLatin1Char('/')); })) {
            std::fprintf(stderr, "usage: grassfield-files --put-back -- PATH...   (absolute paths)\n");
            return 2;
        }
        QList<FileLogic::TrashedItem> items;
        KIO::ListJob *list = KIO::listDir(QUrl(QStringLiteral("trash:/")), KIO::HideProgressInfo);
        list->setUiDelegate(nullptr);
        // kio_trash gives an item's original path and its deletion date in the two extra fields of an entry.
        QObject::connect(list, &KIO::ListJob::entries, list, [&items](KIO::Job *, const KIO::UDSEntryList &entries) {
            for (const KIO::UDSEntry &entry : entries) {
                const QString url = entry.stringValue(KIO::UDSEntry::UDS_URL);
                items << FileLogic::TrashedItem{url.isEmpty() ? QUrl(QStringLiteral("trash:/") + entry.stringValue(KIO::UDSEntry::UDS_NAME)) : QUrl(url),
                                                entry.stringValue(KIO::UDSEntry::UDS_EXTRA), entry.stringValue(KIO::UDSEntry::UDS_EXTRA + 1)};
            }
        });
        if (!list->exec()) {
            std::fprintf(stderr, "grassfield-files: %s\n", qUtf8Printable(list->errorString()));
            return 1;
        }
        const QList<QUrl> back = FileLogic::lastTrashedFrom(items, paths);
        if (back.isEmpty()) {
            std::fprintf(stderr, "grassfield-files: not in the Trash any more\n");
            return 1;
        }
        KIO::RestoreJob *job = KIO::restoreFromTrash(back, KIO::HideProgressInfo);
        job->setUiDelegate(nullptr);
        if (!job->exec()) {
            std::fprintf(stderr, "grassfield-files: %s\n", qUtf8Printable(job->errorString()));
            return 1;
        }
        return 0;
    }
    // The shell's Search (ADR-0027, amendment 2): the files of a search location, one JSON object a line, no window.
    if (argc >= 2 && qstrcmp(argv[1], "--search") == 0) {
        QCoreApplication core(argc, argv);
        const int status = SearchCommand::run(core.arguments().mid(2), [](const QByteArray &lines) {
            std::fwrite(lines.constData(), 1, size_t(lines.size()), stdout);
            std::fflush(stdout);
        });
        if (status == 2)
            std::fprintf(stderr, "usage: grassfield-files --search grassfield-search:/?…\n");
        return status;
    }
    // The documents of servers opened in apps go back to their servers (ADR-0093): no window, until the session ends or nothing is left.
    if (argc == 2 && qstrcmp(argv[1], "--server-documents") == 0) {
        QCoreApplication core(argc, argv);
        grassfield::i18n::installForApplication();
        return ServerDocuments::keep(core);
    }
    // QApplication (not QGuiApplication): KIO's widgets library (KDirLister, its job delegate class) expects one; its
    // dialogs are not used (Grassfield's sheets, ADR-0035 D-12 a, src/kioprompts.h).
    QApplication app(argc, argv);
    // The app's static text is rasterised natively (ADR-0039 Q5, step 19): distance-field glyphs carry 8 to 20 % less ink than
    // natively rasterised ones, so text read greyer and softer; no app text is scaled or animated (an item that is sets its own renderType).
    grassfield::apps::applyTextRenderType(); // native unless GRASSFIELD_TEXT_RENDER says otherwise (textrender.h)
    // Before any QML: no global menu item may hold Qt's first shortcut id (globalmenu.h).
    grassfield::apps::reserveFirstShortcutId(app);
    // ADR-0015: windows that draw their own chrome (QML property gfChromeRole) are tagged for the compositor plugin.
    new grassfield::apps::ChromeTagger(&app);
    grassfield::i18n::installForApplication(); // English source; fr via grassfield_fr.qm
    app.setApplicationName(QStringLiteral("grassfield-files"));
    app.setApplicationDisplayName(QObject::tr("Files"));
    app.setApplicationVersion(QStringLiteral(GRASSFIELD_VERSION));
    app.setOrganizationName(QStringLiteral("Grassfield"));
    // Wayland app_id: matches org.grassfield.Files.desktop.
    app.setDesktopFileName(QStringLiteral("org.grassfield.Files"));

    QCommandLineParser parser;
    parser.setApplicationDescription(QObject::tr("Browse and manage files"));
    parser.addHelpOption();
    parser.addVersionOption();
    parser.addPositionalArgument(QStringLiteral("locations"), QObject::tr("Folders or URLs to open, one window each."), QStringLiteral("[locations...]"));
    // --info: the Get Info window of each location instead of a browser window (the desktop's Get Info).
    const QCommandLineOption infoOption(QStringLiteral("info"), QObject::tr("Show the card of each location."));
    parser.addOption(infoOption);
    // --select: each location's folder, the location selected in it ("show in folder": grassfield-file-manager, the shell's Search).
    const QCommandLineOption selectOption(QStringLiteral("select"), QObject::tr("Show each location selected in its folder."));
    parser.addOption(selectOption);
    // --phone: the files of a phone Grassfield Connect can open, by its identifier there (Quick Settings › Open Its Files; FP-20b).
    const QCommandLineOption phoneOption(QStringLiteral("phone"), QObject::tr("Open the files of this phone, by its identifier in Connect."), QStringLiteral("id"));
    parser.addOption(phoneOption);
    // --open: each location opened as a double-click in Files opens it, through the same check (Glance's button, ADR-0083).
    const QCommandLineOption openOption(QStringLiteral("open"), QObject::tr("Open each location as a double-click does."));
    parser.addOption(openOption);
    // --folders: the locations come from another application (grassfield-file-manager): a file among them is shown in its folder, and
    // an archive is not expanded, as one opened with Files is (ADR-0082: what is received is shown, never opened).
    const QCommandLineOption foldersOption(QStringLiteral("folders"), QObject::tr("Show each location, and open no file."));
    parser.addOption(foldersOption);
    parser.process(app);
    // --info shows its window only once the folder listing ended: KIO jobs hold quit locks, and the last one released with
    // no window open yet would quit the app before the window appears. It quits when its last window closes instead.
    if (parser.isSet(infoOption))
        app.setQuitLockEnabled(false);

    QList<QUrl> urls;
    const QStringList args = parser.positionalArguments();
    for (const QString &arg : args) {
        // trash:/// (the Dock, gio) is listed as trash:/, the address kio_trash announces its changes under (NavLogic).
        const QUrl url = NavLogic::canonicalUrl(QUrl::fromUserInput(arg, QDir::currentPath(), QUrl::AssumeLocalFile));
        if (url.isValid())
            urls << url;
    }

    // One Files for all its windows (ADR-0086): a second start hands over what it was asked to show, and leaves. Not --open, nor an archive
    // given to Files, which it expands: no address that comes over the bus may reach that.
    FilesInstance instance;
    bool first = false;
    const QString how = parser.isSet(infoOption) ? QStringLiteral("info") : parser.isSet(selectOption) ? QStringLiteral("select") : QStringLiteral("windows");
    const bool expands = how == QLatin1String("windows") && !parser.isSet(foldersOption)
        && std::any_of(urls.cbegin(), urls.cend(), [](const QUrl &url) { return url.isLocalFile() && ArchiveLogic::isArchive(url.fileName()) && QFileInfo(url.toLocalFile()).isFile(); });
    if (!parser.isSet(openOption) && (!urls.isEmpty() || how == QLatin1String("windows"))) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        switch (claimOrHandOver(bus, &instance, urls, how, qEnvironmentVariable("XDG_ACTIVATION_TOKEN"), FilesInstance::kAnswerMs, !expands)) {
        case FilesLaunch::Leave:
            return 0;
        case FilesLaunch::Run: {
            first = true;
            // While it ends, a start takes the name instead of waiting for it.
            QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, [bus]() mutable { bus.unregisterService(FilesInstance::serviceName()); });
            // The terminal it was started from takes no window opened from elsewhere with it. A handler, not SIG_IGN, which every program
            // Files starts would inherit.
            struct sigaction ignored{};
            ignored.sa_handler = [](int) {};
            ignored.sa_flags = SA_RESTART;
            ::sigaction(SIGHUP, &ignored, nullptr);
            break;
        }
        case FilesLaunch::Alone:
            if (bus.isConnected() && !expands)
                qWarning("grassfield-files: the running Files does not answer; this one has its own windows");
            break;
        }
    }

    // KIO's trash change notifier (kded6's trashdirnotify module, package kded): it tells every KIO listing of trash:/, in Files
    // and in any other KDE application, that a trash folder changed, whoever changed it (gio, a GTK application). Outside Plasma
    // nothing starts kded6; it is D-Bus activatable (org.kde.kded6), so Files asks the bus to start it, without waiting for the
    // answer (audit 2026-11-30, 3.2). Files keeps its own watch of the trash folders too (PlacesModel), so nothing here depends
    // on it. Never from a dev session: its bus is the owner's.
    if (!grassfield::apps::runmode::dev()) {
        if (QDBusConnectionInterface *bus = QDBusConnection::sessionBus().interface())
            bus->asyncCall(QStringLiteral("StartServiceByName"), QStringLiteral("org.kde.kded6"), 0u);
    }

    // The backend outlives the engine (declared first, destroyed last): bindings that run while the engine tears the
    // windows down still see it.
    FilesApp files(urls);
    files.setRemembersWindows(first);
    if (first)
        files.startTrashAge();
    files.setSelectInitial(parser.isSet(selectOption));
    files.setWantedPhone(parser.value(phoneOption));
    files.setOpenInitial(parser.isSet(openOption));
    files.setShowOnly(parser.isSet(selectOption) || parser.isSet(foldersOption));

    QQmlApplicationEngine engine;
    // ADR-0039 step 17: the window keeps its key look while a shell menu or the Control Center holds the keyboard (keywindow.h).
    new grassfield::apps::KeyWindow(&engine);
    GrassfieldInput::keepSecrets();
    GrassfieldInput::followColors(&engine);
    GrassfieldDrag::keepPicture(); // the files held follow the pointer where they were taken (dragpicture.h)
    // The folder of each window, for whoever goes on with it on another computer (docs/specs/connect.md CN-14, CN-15).
    (new grassfield::apps::ShownWindows(&engine))->serve(QDBusConnection::sessionBus());
    // Installed Grassfield.Ui lives in the system QML directory; QML_IMPORT_PATH adds the repo in dev.
    engine.addImportPath(QStringLiteral("/usr/lib/qt6/qml"));
    // addImportPath puts a path before the ones searched so far, so the system directory above would shadow the tree's own
    // Grassfield.Ui in a dev session (a new token or Appearance property would not exist): add QML_IMPORT_PATH after it, in
    // reverse so that its first entry is searched first (same as Preview).
    const QStringList devPaths = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
    for (auto it = devPaths.crbegin(); it != devPaths.crend(); ++it)
        engine.addImportPath(*it);
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);
    engine.addImageProvider(QStringLiteral("appicon"), new AppIconProvider);
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, [] {
        AppIconProvider::shutdown();
        // A walk of the applications (a link to / can take seconds) must not overlap Qt's shutdown: waited for, bounded like the decoders.
        ApplicationsLogic::waitForListings(3500);
    });
    engine.addImageProvider(QStringLiteral("thumbnail"), new ThumbnailProvider);

    // A dev knob like the others (runmode.h): an installed Files never loads its interface from a directory the
    // environment names.
    QString qmlDir = grassfield::apps::runmode::devValue("FILES_QML");
    if (qmlDir.isEmpty())
        qmlDir = QStringLiteral(GRASSFIELD_FILES_QML_DIR);

    // Global menu (T1): the windows export their menus only while the registrar is there (globalmenu.h).
    engine.setInitialProperties({{QStringLiteral("app"), QVariant::fromValue(&files)},
                                 {QStringLiteral("globalMenu"), grassfield::apps::globalMenuAvailable()},
                                 {QStringLiteral("infoOnly"), parser.isSet(infoOption)}});
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    const auto showWindows = [&engine, &qmlDir, &instance, &app] {
        engine.load(QUrl::fromLocalFile(QDir(qmlDir).absoluteFilePath(QStringLiteral("Main.qml"))));
        if (engine.rootObjects().isEmpty())
            return false;
        // The registrar may appear later (an app started before the bridge) or restart: the menus follow it.
        QObject *root = engine.rootObjects().constFirst();
        grassfield::apps::followGlobalMenu(root, "globalMenu");
        QObject::connect(&instance, &FilesInstance::showRequested, root, [&app, root](const QList<QUrl> &asked, const QString &how, const QString &token) {
            // Started for a card (--info), Files now has windows, whose copies it waits for.
            if (how != QLatin1String("info"))
                app.setQuitLockEnabled(true);
            // The token for Qt's next activation request: a new window's, or that of the one brought forward.
            if (!token.isEmpty())
                qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
            QMetaObject::invokeMethod(root, "show", Q_ARG(QVariant, QVariant::fromValue(asked)), Q_ARG(QString, how));
        });
        return true;
    };
    files.followGit();
    if (files.opensWithoutWindow()) {
        // --open of documents their application opens: no window of Files. KIO's jobs hold the program until the documents are handed
        // over (their quit locks, and this one while the jobs are made), then it ends. What Files has to say about one of them
        // opens its folder, with the message.
        auto failed = std::make_shared<QMetaObject::Connection>();
        *failed = QObject::connect(&files, &FilesApp::operationFailed, &app, [&files, showWindows, failed](const QString &message) {
            QObject::disconnect(*failed);
            if (!showWindows())
                QCoreApplication::exit(1);
            QTimer::singleShot(0, &files, [&files, message] { emit files.operationFailed(message); });
        });
        QTimer::singleShot(0, &files, [&files] {
            const QEventLoopLocker lock;
            files.openInitialLocations();
        });
        return app.exec();
    }
    if (!showWindows())
        return 1;
    QTimer::singleShot(0, &files, &FilesApp::followPhones);
    QTimer::singleShot(0, &files, &FilesApp::openInitialLocations); // --open: with a window there for its sheet or its message
    return app.exec();
}
