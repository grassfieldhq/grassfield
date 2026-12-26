#include "Folders.h"

#include "Log.h"

#include <QDBusArgument>
#include <QDeadlineTimer>
#include <QDir>
#include <QFile>

#include <algorithm>
#include <utility>

namespace gf::connect {

    namespace {
        const QString kInterface = QStringLiteral("org.kde.kdeconnect.device.sftp");
        const QString kPlugin    = QStringLiteral("sftp");
        const QString kBrowse    = QStringLiteral("browse");
        constexpr int kNameLength = 64;

        qint64 now() { return QDeadlineTimer::current().deadline(); }
        bool   failed(const QDBusMessage& reply) { return reply.type() == QDBusMessage::ErrorMessage; }
    }

    Folders::Folders(Engine& engine, const QString& runtime, const QString& mounts, QObject* parent) : QObject(parent), m_engine(engine), m_runtime(runtime), m_mounts(mounts) {
        m_look.setInterval(kLookMs);
        connect(&m_look, &QTimer::timeout, this, &Folders::look);
        m_engine.hear(kInterface, QStringLiteral("unmounted"), this, SLOT(onUnmounted(QDBusMessage)));
        // The engine takes a phone's files away with the phone, and with the permission.
        connect(&m_engine, &Engine::changed, this, [this] {
            const QStringList ids = m_phones.keys();
            for (const QString& id : ids) {
                if (state(id) != State::Closed && !m_engine.may(id, kBrowse))
                    settle(id, State::Closed, QStringLiteral("failed"));
            }
        });
    }

    Folders::State Folders::state(const QString& id) const { return m_phones.value(id).state; }

    QList<Folders::Folder> Folders::folders(const QString& id) const { return m_phones.value(id).folders; }

    bool Folders::mountedAt(const QByteArray& table, const QString& path) {
        // "36 35 98:0 /root /mount/point options ... - fuse.sshfs source options"; neither the runtime folder nor an id has a space.
        const QByteArray point = path.toUtf8();
        for (const QByteArray& line : table.split('\n')) {
            const QList<QByteArray> fields = line.split(' ');
            const qsizetype         dash   = fields.indexOf("-");
            if (fields.value(4) == point && dash > 0 && fields.value(dash + 1).startsWith("fuse"))
                return true;
        }
        return false;
    }

    QList<Folders::Folder> Folders::foldersOf(const QVariantMap& directories, const QString& mount) {
        QList<Folder> out;
        for (auto it = directories.cbegin(); it != directories.cend() && out.size() < kMaxFolders; ++it) {
            const QString path = QDir::cleanPath(it.key());
            const QString name = cleanText(it.value().toString(), kNameLength);
            if ((path == mount || path.startsWith(mount + QLatin1Char('/'))) && !name.isEmpty())
                out.append({name, path});
        }
        // The phone's own storage first (Android's is /storage/emulated/0), before a card: opening the phone opens it.
        std::stable_partition(out.begin(), out.end(), [](const Folder& folder) { return folder.path.contains(QLatin1String("/storage/emulated/")); });
        if (out.isEmpty())
            out.append({QString(), mount});
        return out;
    }

    void Folders::open(const QString& id, Engine::Done done) {
        if (!m_engine.may(id, kBrowse))
            return done(QStringLiteral("unknown"));
        Phone& phone = m_phones[id];
        if (phone.state == State::Open)
            return done({});
        phone.waiting.append(std::move(done));
        if (phone.state == State::Opening)
            return;
        phone.state = State::Opening;
        phone.since = now();
        m_engine.ask(id, kPlugin, kInterface, QStringLiteral("mount"), {}, [this, id](const QDBusMessage& reply) {
            if (failed(reply))
                settle(id, State::Closed, QStringLiteral("failed"));
        });
        m_look.start();
        emit changed();
    }

    void Folders::close(const QString& id, Engine::Done done) {
        if (state(id) == State::Closed)
            return done({});
        m_engine.ask(id, kPlugin, kInterface, QStringLiteral("unmount"), {}, [this, id, done](const QDBusMessage& reply) {
            if (!failed(reply))
                settle(id, State::Closed, QStringLiteral("failed"));
            done(failed(reply) ? QStringLiteral("failed") : QString());
        });
    }

    void Folders::look() {
        QByteArray table;
        if (QFile file(m_mounts); file.open(QIODevice::ReadOnly))
            table = file.readAll();
        bool              opening = false;
        const QStringList ids     = m_phones.keys();
        for (const QString& id : ids) {
            Phone& phone = m_phones[id];
            if (phone.state != State::Opening)
                continue;
            if (mountedAt(table, mountOf(id))) {
                m_engine.ask(id, kPlugin, kInterface, QStringLiteral("getDirectories"), {}, [this, id](const QDBusMessage& reply) {
                    if (state(id) != State::Opening)
                        return;
                    m_phones[id].folders = foldersOf(qdbus_cast<QVariantMap>(reply.arguments().value(0)), mountOf(id));
                    settle(id, State::Open, {});
                });
            } else if (now() - phone.since > kPatienceMs) {
                log(QStringLiteral("a phone did not open its files in time"));
                m_engine.ask(id, kPlugin, kInterface, QStringLiteral("unmount"), {}, [](const QDBusMessage&) {});
                settle(id, State::Closed, QStringLiteral("failed"));
            } else {
                opening = true;
            }
        }
        if (!opening)
            m_look.stop();
    }

    void Folders::onUnmounted(const QDBusMessage& message) {
        const QString id = m_engine.deviceOf(message);
        if (state(id) != State::Closed)
            settle(id, State::Closed, QStringLiteral("failed"));
    }

    void Folders::settle(const QString& id, State state, const QString& error) {
        Phone& phone = m_phones[id];
        phone.state  = state;
        if (state == State::Closed)
            phone.folders.clear();
        const QList<Engine::Done> waiting = std::exchange(phone.waiting, {});
        emit                      changed();
        for (const Engine::Done& done : waiting)
            done(error);
    }

} // namespace gf::connect
