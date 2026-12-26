#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QLibraryInfo>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QUrl>

#include "globalmenu.h"
#include "keywindow.h"
#include "messagesapp.h"
#include "messagesinstance.h"
#include "textrender.h"
#include "translationloader.h"
#include "windowchrome.h"

#ifndef GRASSFIELD_MESSAGES_QML_DIR
#define GRASSFIELD_MESSAGES_QML_DIR "/usr/share/grassfield/messages/qml"
#endif
#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown" // the real one comes from VERSION (cmake/GrassfieldVersion.cmake, build-direct.sh)
#endif

int main(int argc, char *argv[])
{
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
    // ADR-0015: the window draws its own chrome (QML property gfChromeRole), tagged for the compositor.
    new grassfield::apps::ChromeTagger(&app);
    grassfield::i18n::installForApplication(); // English source; fr via grassfield_fr.qm
    app.setApplicationName(QStringLiteral("grassfield-messages"));
    app.setApplicationVersion(QStringLiteral(GRASSFIELD_VERSION));
    app.setOrganizationName(QStringLiteral("Grassfield"));
    app.setDesktopFileName(QStringLiteral("org.grassfield.Messages")); // Wayland app id: org.grassfield.Messages.desktop

    QCommandLineParser parser;
    parser.setApplicationDescription(QObject::tr("Read and answer your phone’s messages."));
    parser.addHelpOption();
    parser.addVersionOption();
    const QCommandLineOption phone(QStringLiteral("phone"), QObject::tr("The phone to show, by its identifier in Connect."), QStringLiteral("id"));
    parser.addOption(phone);
    parser.process(app);

    // One instance: a second launch brings the running app's window forward with its activation token.
    messages::MessagesInstance instance;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && messages::claimOrHandOver(bus, &instance, qEnvironmentVariable("XDG_ACTIVATION_TOKEN"), parser.value(phone)) == messages::Launch::Leave)
        return 0;

    // The backend outlives the engine (declared first, destroyed last).
    messages::MessagesApp backend(bus);
    backend.setPhone(parser.value(phone));

    QQmlApplicationEngine engine;
    // ADR-0039 step 17: the window keeps its key look while a shell menu holds the keyboard (keywindow.h).
    new grassfield::apps::KeyWindow(&engine);
    // Installed Grassfield.Ui lives in the system QML directory; QML_IMPORT_PATH (the tree's ui/ in a dev session) is added
    // after it in reverse, so that its first entry is searched first (as the other apps).
    engine.addImportPath(QStringLiteral("/usr/lib/qt6/qml"));
    const QStringList devPaths = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
    for (auto it = devPaths.crbegin(); it != devPaths.crend(); ++it)
        engine.addImportPath(*it);

    QString qmlDir = qEnvironmentVariable("GRASSFIELD_MESSAGES_QML");
    if (qmlDir.isEmpty())
        qmlDir = QStringLiteral(GRASSFIELD_MESSAGES_QML_DIR);
    engine.setInitialProperties({{QStringLiteral("backend"), QVariant::fromValue(&backend)},
                                 {QStringLiteral("globalMenu"), grassfield::apps::globalMenuAvailable()}});
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl::fromLocalFile(QDir(qmlDir).absoluteFilePath(QStringLiteral("Main.qml"))));
    if (engine.rootObjects().isEmpty())
        return 1;
    QObject *root = engine.rootObjects().constFirst();
    // The registrar may appear later or restart: the window's menus follow it.
    grassfield::apps::followGlobalMenu(root, "globalMenu");
    QObject::connect(&instance, &messages::MessagesInstance::activateRequested, root, [root, &backend](const QString &token, const QString &phone) {
        // The token for Qt's next activation request, then the window comes forward.
        if (!token.isEmpty())
            qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
        if (!phone.isEmpty())
            backend.setPhone(phone);
        QMetaObject::invokeMethod(root, "activate");
    });
    return app.exec();
}
