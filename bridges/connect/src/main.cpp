// SPDX-License-Identifier: MIT
// grassfield-connect: phones and other computers (ADR-0103, docs/specs/connect.md). It decides what each device may do, tells the
// engine (kdeconnectd, its own unit) and serves org.grassfield.Connect1 to Settings and Files. It opens no network socket itself.
//
// Usage: grassfield-connect [--version]
// Environment:
//   GRASSFIELD_SESSION=1             required in the Grassfield session (the systemd unit checks it)
//   GRASSFIELD_DEV=1                 development run (ADR-0019): refused on the owner's default session bus and on any bus with
//                                    the systemd user manager; it must be given its own XDG_CONFIG_HOME
//   GRASSFIELD_CONNECT_PLUGIN_DIR    development run only: the engine's plugins (default: Qt's plugin folder, kdeconnect/)
//   GRASSFIELD_CONNECT_INPUT         development run only: grassfield-connect-input (default: the installed one, /usr/lib/grassfield)
//   GRASSFIELD_CONNECT_MOUNTS        development run only: the table of mounts (default: /proc/self/mountinfo)
//   GRASSFIELD_CONNECT_SOCKET        development run only: the socket to the shell (default: $XDG_RUNTIME_DIR/grassfield/connect.sock;
//                                    a development run without it has none)
// Exit status: 0 stopped by a signal, 1 the session bus closed (the unit restarts it), 2 environment error, 3 refused.

#include "Calls.h"
#include "Folders.h"
#include "Log.h"
#include "PhoneAlerts.h"
#include "PhoneNotes.h"
#include "Service.h"
#include "SharedInput.h"
#include "Shell.h"
#include "Texts.h"
#include "Wake.h"

#include "BusLoss.h"
#include "Safety.h"
#include "translationloader.h"
#include "watchdog.h"

#include <QCoreApplication>
#include <QDBusConnectionInterface>
#include <QDir>
#include <QElapsedTimer>
#include <QLibraryInfo>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QTimer>

#include <csignal>
#include <cstdio>
#include <limits>
#include <cstring>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

using namespace gf::connect;

namespace {
    int stop(int code, const QString& why) {
        log(why);
        return code;
    }

    // sd_notify(3)'s one message, without libsystemd: the engine's unit starts only after it, once the policy is written.
    void tellReady() {
        const QByteArray path = qgetenv("NOTIFY_SOCKET");
        sockaddr_un      address{};
        if (path.isEmpty() || (path[0] != '/' && path[0] != '@') || size_t(path.size()) >= sizeof(address.sun_path))
            return;
        address.sun_family = AF_UNIX;
        std::memcpy(address.sun_path, path.constData(), size_t(path.size()));
        if (path[0] == '@')
            address.sun_path[0] = '\0';
        const int fd = ::socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
        if (fd < 0)
            return;
        const char ready[] = "READY=1";
        if (::sendto(fd, ready, sizeof(ready) - 1, MSG_NOSIGNAL, reinterpret_cast<sockaddr*>(&address), socklen_t(offsetof(sockaddr_un, sun_path) + size_t(path.size()))) < 0)
            log(QStringLiteral("cannot tell systemd that the service is ready"));
        ::close(fd);
    }
}

int main(int argc, char** argv) {
    // Read from a signalfd in the event loop; blocked before any thread exists so that every thread inherits the mask.
    sigset_t blocked;
    sigemptyset(&blocked);
    sigaddset(&blocked, SIGTERM);
    sigaddset(&blocked, SIGINT);
    pthread_sigmask(SIG_BLOCK, &blocked, nullptr);
    const int signalFd = signalfd(-1, &blocked, SFD_CLOEXEC | SFD_NONBLOCK);
    if (signalFd < 0)
        pthread_sigmask(SIG_UNBLOCK, &blocked, nullptr);

    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("grassfield-connect"));
    if (argc == 2 && qstrcmp(argv[1], "--version") == 0) {
        std::printf("grassfield-connect %s\n", GRASSFIELD_VERSION);
        return 0;
    }
    if (argc != 1) {
        std::fprintf(stderr, "usage: grassfield-connect [--version]\n");
        return 2;
    }

    // The menu bridge's guards: one copy of the run-mode rule and of "whose bus is this" (bridges/menu-bridge/src/Safety.h).
    namespace guard = gf::menubridge;
    const bool dev  = guard::devRun(qgetenv("GRASSFIELD_DEV"), qgetenv("GRASSFIELD_SESSION"));
    if (!dev && !guard::sessionRun(qgetenv("GRASSFIELD_SESSION")))
        return stop(3, QStringLiteral("refused: neither a Grassfield session (GRASSFIELD_SESSION=1) nor a development run (GRASSFIELD_DEV=1)"));
    if (dev) {
        // The owner's devices are never touched by a development run: neither their bus nor their pairings.
        if (guard::isDefaultSessionBus(qEnvironmentVariable("DBUS_SESSION_BUS_ADDRESS"), ::getuid()))
            return stop(3, QStringLiteral("refused: a development run on the owner's session bus"));
        if (qEnvironmentVariable("XDG_CONFIG_HOME").isEmpty() || QDir(qEnvironmentVariable("XDG_CONFIG_HOME")) == QDir(QDir::homePath() + QStringLiteral("/.config")))
            return stop(3, QStringLiteral("refused: a development run needs an XDG_CONFIG_HOME of its own"));
    }

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return stop(2, QStringLiteral("no session bus"));
    if (dev && bus.interface()->isServiceRegistered(QStringLiteral("org.freedesktop.systemd1")).value())
        return stop(3, QStringLiteral("refused: a development run on a bus with the systemd user manager"));

    grassfield::i18n::install(grassfield::i18n::systemLanguage());

    const QString      plugins = dev ? qEnvironmentVariable("GRASSFIELD_CONNECT_PLUGIN_DIR") : QString();
    const EngineConfig config(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation),
                              plugins.isEmpty() ? QLibraryInfo::path(QLibraryInfo::PluginsPath) + QStringLiteral("/kdeconnect") : plugins,
                              QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));

    // Before anything else, and before the engine runs: a device paired earlier, here or with KDE Connect itself, gets the policy.
    Grants grants(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
    if (!Engine::settle(config, grants))
        return stop(2, QStringLiteral("cannot write the permissions of a paired device: the engine is not started"));

    // A program started from a notification runs in a unit of its own: this service's limits are not its limits.
    Notices notices(bus, [dev](const QStringList& argv) {
        if (dev)
            return log(QStringLiteral("development run: not started: %1").arg(argv.first()));
        QProcess::startDetached(QStringLiteral("systemd-run"), QStringList{QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"), QStringLiteral("--")} + argv);
    });
    Engine     engine(bus, config, grants);
    Activities activities;
    Transfers  transfers(bus, engine, activities);
    Sender     sender(engine, notices, activities, transfers, QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/grassfield/connect"));
    PhoneNotes notes(engine, notices);

    // The calls of the phones connected over Bluetooth (lot C3). A development run asks a system bus of its own only.
    Telephony      telephony(bus);
    Bluetooth      bluetooth(dev && qEnvironmentVariable("DBUS_SYSTEM_BUS_ADDRESS").isEmpty() ? QDBusConnection(QStringLiteral("none")) : QDBusConnection::systemBus());
    MediaPause     media(bus);
    CallLink       callLink(bluetooth, telephony, grants);
    // systemd's own manager of this session, which runs what is not this program's to run. A development run has none.
    const auto units = [&bus, dev](const QString& unit, const QString& verb) {
        if (dev)
            return log(QStringLiteral("development run: not done: %1 %2").arg(verb, unit));
        QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.systemd1"), QStringLiteral("/org/freedesktop/systemd1"),
                                                              QStringLiteral("org.freedesktop.systemd1.Manager"), verb);
        message.setArguments({unit, QStringLiteral("replace")});
        bus.asyncCall(message);
    };
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    Obex          obex(bus, units);
    PhoneBooks    books(bus, obex, runtime + QStringLiteral("/grassfield/contacts"));
    Calls         calls(telephony, activities, notices, grants, bluetooth, media, callLink, books);
    // The messages (lot C7) and the notifications (lot C5) an iPhone gives over Bluetooth by itself.
    PhoneTexts    phoneTexts(bluetooth, grants, obex, books, bus, runtime + QStringLiteral("/grassfield/iphone"), units);
    PhoneAlerts   alerts(bluetooth, calls, notices, grants, phoneTexts);
    // Continue and resume, between two Grassfield computers (lot C4).
    Shown    shown(bus);
    Sessions sessions(engine, notices, shown, transfers, QDir::homePath());

    // A phone's files and SMS, and one pointer for several devices (lot C6).
    const auto    inDev = [dev](const char* name, const QString& otherwise) { return dev ? qEnvironmentVariable(name, otherwise) : otherwise; };
    Folders       folders(engine, runtime, inDev("GRASSFIELD_CONNECT_MOUNTS", QStringLiteral("/proc/self/mountinfo")));
    People        people(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation));
    Texts         texts(engine, people, runtime + QStringLiteral("/grassfield/messages"));
    SharedInput   input(engine, inDev("GRASSFIELD_CONNECT_INPUT", QStringLiteral("/usr/lib/grassfield/grassfield-connect-input")));
    Service       service(engine, notices, sender, calls, alerts, sessions, folders, texts, phoneTexts, input);

    // Two engines that start at the same moment can leave one listing a device it does not serve; and one whose way to the pointer is gone
    // does not ask for another. It is started again: at once the first times, then later and later (Engine::restartDelayMs), and
    // never for the last time. While one start waits, what else asks for one is the same start.
    int           restarted = 0;
    QElapsedTimer sinceAsked;
    QTimer        restartLater;
    restartLater.setSingleShot(true);
    QObject::connect(&restartLater, &QTimer::timeout, &app, [&units] { units(QStringLiteral("grassfield-connect-engine.service"), QStringLiteral("RestartUnit")); });
    const auto restart = [&units, &restarted, &sinceAsked, &restartLater, dev](const QString& why) {
        if (dev || restartLater.isActive())
            return;
        if (sinceAsked.isValid() && sinceAsked.elapsed() >= Engine::kRestartQuietMs)
            restarted = 0;
        sinceAsked.start();
        const int wait = Engine::restartDelayMs(restarted);
        if (restarted < std::numeric_limits<int>::max())
            ++restarted;
        if (wait == 0) {
            log(why + QStringLiteral(": the engine is started again"));
            units(QStringLiteral("grassfield-connect-engine.service"), QStringLiteral("RestartUnit"));
            return;
        }
        log(why + QStringLiteral(": the engine is started again in %1 s").arg(wait / 1000));
        restartLater.start(wait);
    };
    QObject::connect(&engine, &Engine::confused, &app, [&restart] { restart(QStringLiteral("the engine lists a device it does not serve")); });
    QObject::connect(&input, &SharedInput::lost, &app, [&restart] { restart(QStringLiteral("the program that moves the pointer ended")); });

    if (!bus.registerObject(QLatin1String(kConnectPath), &service, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals)
        || !bus.registerService(QLatin1String(kConnectService)))
        return stop(2, QStringLiteral("%1 is already served on this bus").arg(QLatin1String(kConnectService)));

    if (!transfers.serve())
        log(QStringLiteral("another program shows the progress of transfers in this session"));

    const QString socket = dev ? qEnvironmentVariable("GRASSFIELD_CONNECT_SOCKET") : qEnvironmentVariable("XDG_RUNTIME_DIR") + QStringLiteral("/grassfield/connect.sock");
    ShellLink     link(socket);
    Shell         shell(bus, engine, link, activities, transfers, sender, notices, calls, sessions, texts, phoneTexts);
    if (!socket.isEmpty() || !dev) {
        // Connect still works from Settings and Files without it.
        if (const QString error = link.listen(); !error.isEmpty())
            log(QStringLiteral("no socket for the shell: %1").arg(error));
    }

    Wake wake([&engine] { engine.refresh(); }, [&callLink] { callLink.look(); });
    if (!dev)
        wake.follow(QDBusConnection::systemBus());

    if (signalFd >= 0)
        QObject::connect(new QSocketNotifier(signalFd, QSocketNotifier::Read, &app), &QSocketNotifier::activated, &app, [] { QCoreApplication::quit(); });
    guard::BusLoss loss([] {
        log(QStringLiteral("the session bus closed: stopping"));
        QCoreApplication::exit(1);
    });
    bus.connect(QString(), QStringLiteral("/org/freedesktop/DBus/Local"), QStringLiteral("org.freedesktop.DBus.Local"), QStringLiteral("Disconnected"), &loss, SLOT(disconnected()));

    engine.start();
    telephony.start();
    bluetooth.start();
    tellReady();
    // ... and from here on that this thread's event loop goes round (the unit's WatchdogSec=; apps/watchdog.h).
    grassfield::apps::watchdog::start(&app);
    log(QStringLiteral("%1, %2").arg(QLatin1String(GRASSFIELD_VERSION), dev ? QStringLiteral("development, private bus") : QStringLiteral("session")));
    const int code = QCoreApplication::exec();
    // The engine can start without this service (KDE Connect's own menu entry): what is open at an unlocked session only is closed in its files.
    if (!Engine::settle(config, grants))
        log(QStringLiteral("the permissions of a paired device could not be written when stopping"));
    return code;
}
