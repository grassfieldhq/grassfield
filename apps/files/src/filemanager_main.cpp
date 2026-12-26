// grassfield-file-manager (ADR-0082): answers org.freedesktop.FileManager1 ("show in folder") for the whole Grassfield session with
// Files. No window, no file read, no KIO: it checks a call and starts grassfield-files. Its unit: grassfield-file-manager.service.
#include "filemanager.h"
#include "runmode.h"
#include "testbus.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QProcess>

#include <cstdio>

int main(int argc, char *argv[])
{
    namespace runmode = grassfield::apps::runmode;
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("grassfield-file-manager"));
    if (!runmode::session() && !runmode::dev()) {
        std::fputs("grassfield-file-manager: refused: not a Grassfield session\n", stderr);
        return 2;
    }
    // A dev run (the tests) never serves the user's own bus, where it could take the name from the real one (ADR-0019).
    if (runmode::dev()
        && (qgetenv("GF_TEST_BUS") != "1"
            || !grassfield::apps::isPrivateTestBus(qEnvironmentVariable("DBUS_SESSION_BUS_ADDRESS"), qEnvironmentVariable("GF_TEST_BUS_DIR")))) {
        std::fputs("grassfield-file-manager: refused: a dev session runs it only on a private test bus (GF_TEST_BUS=1, GF_TEST_BUS_DIR)\n", stderr);
        return 2;
    }
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        std::fputs("grassfield-file-manager: no session bus\n", stderr);
        return 1;
    }
    // A dev run starts only what the test gives it in systemd-run's place: the real one would open Files on the owner's desktop.
    const QString devRun = runmode::devValue("FILE_MANAGER_RUN");
    FileManager manager([&devRun](const QStringList &command) {
        if (runmode::dev() && devRun.isEmpty())
            return false;
        QProcess process;
        process.setProgram(devRun.isEmpty() ? command.first() : devRun);
        process.setArguments(command.mid(1));
        process.setStandardInputFile(QProcess::nullDevice());
        return process.startDetached();
    });
    if (!bus.registerObject(QLatin1String(FileManager::kPath), &manager, QDBusConnection::ExportScriptableSlots))
        return 1;
    // Never taken from an owner that is there (a Folio window left from another session): it is waited for.
    const auto reply = bus.interface()->registerService(QLatin1String(FileManager::kService), QDBusConnectionInterface::QueueService,
                                                        QDBusConnectionInterface::DontAllowReplacement);
    if (!reply.isValid() || reply.value() == QDBusConnectionInterface::ServiceNotRegistered) {
        std::fprintf(stderr, "grassfield-file-manager: the name %s is refused\n", FileManager::kService);
        return 1;
    }
    if (reply.value() == QDBusConnectionInterface::ServiceQueued)
        std::fprintf(stderr, "grassfield-file-manager: another program answers %s; waiting for it to end\n", FileManager::kService);
    return app.exec();
}
