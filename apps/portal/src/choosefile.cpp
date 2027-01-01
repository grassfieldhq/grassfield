#include "choosefile.h"

#include <QCoreApplication>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QRandomGenerator>
#include <QUrl>

#include <cstdio>
#include <cstring>

namespace grassfield::portal {

namespace {

const QString kService = QStringLiteral("org.freedesktop.portal.Desktop");
const QString kObject = QStringLiteral("/org/freedesktop/portal/desktop");
const QString kRequest = QStringLiteral("org.freedesktop.portal.Request");

} // namespace

ChooseFile::ChooseFile(const QDBusConnection &bus, const QString &title)
    : m_bus(bus)
    , m_title(title)
{
}

QString ChooseFile::requestPath(const QString &sender, const QString &token)
{
    QString name = sender;
    name.remove(QLatin1Char(':')).replace(QLatin1Char('.'), QLatin1Char('_'));
    return kObject + QStringLiteral("/request/") + name + QLatin1Char('/') + token;
}

ChooseExit ChooseFile::read(uint code, const QVariantMap &results, QString &path)
{
    if (code != 0)
        return code == 1 ? ChooseExit::GivenUp : ChooseExit::Failed;
    const QStringList uris = results.value(QStringLiteral("uris")).toStringList();
    const QString file = uris.size() == 1 ? QUrl(uris.first()).toLocalFile() : QString();
    // (its end is the end of the line)
    if (!file.startsWith(QLatin1Char('/')) || file.contains(QLatin1Char('\n')))
        return ChooseExit::Failed;
    path = file;
    return ChooseExit::Chosen;
}

bool ChooseFile::listen(const QString &path)
{
    m_listened = path;
    return m_bus.connect(kService, path, kRequest, QStringLiteral("Response"), this, SLOT(answered(uint, QVariantMap)));
}

void ChooseFile::answered(uint code, const QVariantMap &results)
{
    end(read(code, results, m_path));
}

void ChooseFile::end(ChooseExit exit)
{
    if (m_over)
        return;
    m_over = true;
    m_exit = exit;
    m_loop.quit();
}

ChooseExit ChooseFile::run(QString &path)
{
    const QString token = QStringLiteral("grassfield%1").arg(QRandomGenerator::system()->generate());
    if (!m_bus.isConnected() || !listen(requestPath(m_bus.baseService(), token)))
        return ChooseExit::Failed;
    // The panel is gone with the service that shows it.
    QDBusServiceWatcher watcher(kService, m_bus, QDBusServiceWatcher::WatchForUnregistration);
    connect(&watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] { end(ChooseExit::Failed); });
    QDBusMessage call = QDBusMessage::createMethodCall(kService, kObject, QStringLiteral("org.freedesktop.portal.FileChooser"), QStringLiteral("OpenFile"));
    call << QString() << m_title << QVariantMap{{QStringLiteral("handle_token"), token}, {QStringLiteral("multiple"), false}};
    QDBusPendingCallWatcher reply(m_bus.asyncCall(call));
    connect(&reply, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *done) {
        const QDBusPendingReply<QDBusObjectPath> handle = *done;
        if (handle.isError())
            end(ChooseExit::Failed);
        // A frontend older than handle_token names the object itself.
        else if (handle.value().path() != m_listened && !listen(handle.value().path()))
            end(ChooseExit::Failed);
    });
    if (!m_over)
        m_loop.exec();
    path = m_path;
    return m_exit;
}

bool isChooseFileInvocation(int argc, char **argv)
{
    return argc >= 2 && std::strcmp(argv[1], "--choose-file") == 0;
}

int chooseFileMain(int argc, char **argv)
{
    if (argc != 3) {
        std::fputs("usage: grassfield-portal --choose-file TITLE\n", stderr);
        return int(ChooseExit::Usage);
    }
    QCoreApplication app(argc, argv);
    QString path;
    ChooseFile chooser(QDBusConnection::sessionBus(), QString::fromUtf8(argv[2]));
    const ChooseExit exit = chooser.run(path);
    if (exit == ChooseExit::Chosen)
        std::printf("%s\n", path.toUtf8().constData());
    return int(exit);
}

} // namespace grassfield::portal
