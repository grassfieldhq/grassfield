#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDir>
#include <QGuiApplication>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QUrl>
#include <QWindow>

#include "translationloader.h"
#include "backend.h"
#include "busjobs.h"
#include "globalmenu.h"
#include "accountpictureprovider.h"
#include "iconprovider.h"
#include "settingsinstance.h"
#include "inputcolors.h"
#include "inputsecrets.h"
#include "keywindow.h"
#include "windowchrome.h"
#include "textrender.h"

#ifndef GRASSFIELD_SETTINGS_QML_DIR
#define GRASSFIELD_SETTINGS_QML_DIR "/usr/share/grassfield/settings/qml"
#endif
#ifndef GRASSFIELD_VERSION
#define GRASSFIELD_VERSION "unknown" // the real one comes from VERSION (cmake/GrassfieldVersion.cmake, build-direct.sh)
#endif

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    // The app's static text is rasterised natively (ADR-0039 Q5, step 19): distance-field glyphs carry 8 to 20 % less ink than
    // natively rasterised ones, so text read greyer and softer; no app text is scaled or animated (an item that is sets its own renderType).
    grassfield::apps::applyTextRenderType(); // native unless GRASSFIELD_TEXT_RENDER says otherwise (textrender.h)
    // Before any QML: no global menu item may hold Qt's first shortcut id (globalmenu.h).
    grassfield::apps::reserveFirstShortcutId(app);
    // ADR-0015: windows that draw their own chrome (QML property gfChromeRole) are tagged for the compositor plugin.
    new grassfield::apps::ChromeTagger(&app);
    grassfield::i18n::installForApplication(); // English source; fr via grassfield_fr.qm
    app.setApplicationName(QStringLiteral("Grassfield Settings")); // i18n-ignore: the application name
    app.setApplicationVersion(QStringLiteral(GRASSFIELD_VERSION));
    app.setOrganizationName(QStringLiteral("Grassfield"));
    // Wayland app_id: matches org.grassfield.Settings.desktop.
    app.setDesktopFileName(QStringLiteral("org.grassfield.Settings"));

    // The command line's help and version, as every app of Grassfield; nothing else is refused (the shell opens panes by name).
    QCommandLineParser parser;
    parser.setApplicationDescription(QCoreApplication::translate("main", "Change how this computer looks and works."));
    const QCommandLineOption help = parser.addHelpOption();
    const QCommandLineOption version = parser.addVersionOption();
    parser.addOption({QStringLiteral("section"), QCoreApplication::translate("main", "Open this page first, for example wifi or appearance."), QStringLiteral("page")});
    parser.addOption({QStringLiteral("display"), QCoreApplication::translate("main", "With --section=wallpaper: the display whose background to change."), QStringLiteral("name")});
    parser.addOption({QStringLiteral("font"), QCoreApplication::translate("main", "Show this font file and offer to install it."), QStringLiteral("file")});
    parser.addOption({QStringLiteral("about"), QCoreApplication::translate("main", "Open About Grassfield.")});
    parser.parse(app.arguments());
    if (parser.isSet(help))
        parser.showHelp();
    if (parser.isSet(version))
        parser.showVersion();

    // --section=<id> opens that section first (screenshots, tests); unknown ids fall back to Appearance.
    // --about opens the About This Computer window (AboutWindow.qml, ADR-0040 ID-19; the shell's Grassfield menu).
    // --display=<output name> (with --section=wallpaper): that pane opens on that display ("wallpaper@<output>" to the instance).
    QString startSection;
    QString startDisplay;
    bool about = false;
    // --font <file>: General > Fonts, with the sheet that shows the font and installs it (org.grassfield.Settings.Fonts.desktop: a
    // font opened from Files).
    const QString font = parser.value(QStringLiteral("font")).isEmpty() ? QString() : QFileInfo(parser.value(QStringLiteral("font"))).absoluteFilePath();
    if (!font.isEmpty())
        startSection = QStringLiteral("fonts"); // i18n-ignore: a pane's id
    for (const QString &arg : app.arguments().mid(1)) {
        if (arg.startsWith(QLatin1String("--section=")))
            startSection = arg.mid(10);
        else if (arg.startsWith(QLatin1String("--display=")))
            startDisplay = arg.mid(10);
        else if (arg == QLatin1String("--about"))
            about = true;
    }
    if (!startSection.isEmpty() && !startDisplay.isEmpty())
        startSection += QLatin1Char('@') + startDisplay;
    // One Settings per user (settingsinstance.h): a second launch hands its request and its activation token to the running
    // one and leaves, however late that one answers (still starting); without a session bus it runs itself.
    using grassfield::settings::SettingsInstance;
    SettingsInstance instance;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        const QString token = qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        const QString method = about ? QStringLiteral("About") : font.isEmpty() ? QStringLiteral("Open") : QStringLiteral("Font"); // i18n-ignore: D-Bus methods
        const QVariantList arguments = about ? QVariantList{token} : QVariantList{font.isEmpty() ? startSection : font, token};
        if (grassfield::settings::claimOrHandOver(bus, &instance, method, arguments) == grassfield::settings::Launch::Leave)
            return 0;
    }

    // The backend outlives the engine (declared first, destroyed last): bindings that run while the engine tears the
    // window down still see it.
    Backend backend;

    QQmlApplicationEngine engine;
    // ADR-0039 step 17: the window keeps its key look while a shell menu or the Control Center holds the keyboard (keywindow.h).
    new grassfield::apps::KeyWindow(&engine);
    GrassfieldInput::keepSecrets();
    GrassfieldInput::followColors(&engine);
    // The language of the words, for the QML that names a language or picks a translated name (Qt.uiLanguage): the default locale
    // follows the region chosen (Backend::applyRegion).
    engine.setUiLanguage(grassfield::i18n::uiLocale().name());
    // Installed Grassfield.Ui lives in the system QML directory; QML_IMPORT_PATH adds the repo in dev.
    engine.addImportPath(QStringLiteral("/usr/lib/qt6/qml"));
    // addImportPath puts a path before the ones searched so far, so the system directory above would shadow the tree's own
    // Grassfield.Ui in a dev session (a new token or Appearance property would not exist): add QML_IMPORT_PATH after it, in
    // reverse so that its first entry is searched first (same as Preview).
    const QStringList devPaths = qEnvironmentVariable("QML_IMPORT_PATH").split(QDir::listSeparator(), Qt::SkipEmptyParts);
    for (auto it = devPaths.crbegin(); it != devPaths.crend(); ++it)
        engine.addImportPath(*it);

    // GRASSFIELD_SETTINGS_QML overrides the QML directory (dev); the default is baked in at build time.
    QString qmlDir = qEnvironmentVariable("GRASSFIELD_SETTINGS_QML");
    if (qmlDir.isEmpty())
        qmlDir = QStringLiteral(GRASSFIELD_SETTINGS_QML_DIR);

    // Login Items: the applications' icons (the engine owns the provider).
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);
    // Users (ADR-0077): an account's picture, never decoded by sniffing (accountpictureprovider.h).
    engine.addImageProvider(QStringLiteral("accountpicture"), new AccountPictureProvider);
    // A window that cannot be made leaves the app only when it has no other.
    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app,
        [&engine] {
            if (engine.rootObjects().isEmpty())
                QCoreApplication::exit(1);
        },
        Qt::QueuedConnection);

    // The two windows, each made when first asked for and then kept: closing one hides it, and the app quits when the last
    // shown one closes.
    QPointer<QWindow> settingsWindow;
    QPointer<QWindow> aboutWindow;
    const auto load = [&engine, &qmlDir](const QString &file, const QVariantMap &properties) -> QWindow * {
        engine.setInitialProperties(properties);
        const auto before = engine.rootObjects().size();
        engine.load(QUrl::fromLocalFile(QDir(qmlDir).absoluteFilePath(file)));
        return engine.rootObjects().size() > before ? qobject_cast<QWindow *>(engine.rootObjects().constLast()) : nullptr;
    };
    // The Settings window, on `section` when one is given (an unknown one falls back to Appearance).
    const auto showSettings = [&](const QString &section, const QString &token) {
        if (!settingsWindow) {
            // Global menu (T1): the window exports its menus only while the registrar is there (globalmenu.h).
            settingsWindow = load(QStringLiteral("Main.qml"), {{QStringLiteral("backend"), QVariant::fromValue(&backend)},
                                                               {QStringLiteral("globalMenu"), grassfield::apps::globalMenuAvailable()},
                                                               {QStringLiteral("startSection"), section}});
            // The registrar may appear later (an app started before the bridge) or restart: the menus follow it.
            grassfield::apps::followGlobalMenu(settingsWindow, "globalMenu");
            if (settingsWindow && !token.isEmpty())
                grassfield::settings::activateWindow(settingsWindow, token);
            return;
        }
        if (!section.isEmpty())
            QMetaObject::invokeMethod(settingsWindow.data(), "select", Q_ARG(QString, section));
        grassfield::settings::activateWindow(settingsWindow, token);
    };
    // About This Computer: it maps itself once its facts are in (ADR-0040 P-2); asked again meanwhile, it is still coming.
    const auto showAbout = [&](const QString &token) {
        if (!aboutWindow) {
            aboutWindow = load(QStringLiteral("AboutWindow.qml"), {{QStringLiteral("backend"), QVariant::fromValue(&backend)},
                                                                  {QStringLiteral("instance"), QVariant::fromValue(&instance)}});
            return;
        }
        if (aboutWindow->property("ready").toBool())
            grassfield::settings::activateWindow(aboutWindow, token);
    };
    const auto showFont = [&](const QString &path, const QString &token) {
        showSettings(QStringLiteral("fonts"), token); // i18n-ignore: a pane's id
        if (settingsWindow)
            QMetaObject::invokeMethod(settingsWindow.data(), "offerFont", Q_ARG(QString, path));
    };
    QObject::connect(&instance, &SettingsInstance::fontRequested, &app, showFont);
    QObject::connect(&instance, &SettingsInstance::settingsRequested, &app, showSettings);
    QObject::connect(&instance, &SettingsInstance::aboutRequested, &app, showAbout);

    if (about)
        showAbout(QString());
    else if (!font.isEmpty())
        showFont(font, QString());
    else
        showSettings(startSection, QString());
    if (engine.rootObjects().isEmpty()) {
        grassfield::settings::BusJobs::setExitCode(1); // the same code if a D-Bus job were abandoned on the way out
        return 1;
    }
    const int code = app.exec();
    grassfield::settings::BusJobs::setExitCode(code); // a D-Bus job stuck at exit abandons the process with the app's own code
    return code;
}
