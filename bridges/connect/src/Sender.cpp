#include "Sender.h"

#include "Log.h"

#include <QDeadlineTimer>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>

namespace gf::connect {

    Sender::Sender(Engine& engine, Notices& notices, Activities& activities, Transfers& transfers, const QString& cacheHome, QObject* parent)
        : QObject(parent), m_engine(engine), m_notices(notices), m_activities(activities), m_transfers(transfers), m_cache(cacheHome + QStringLiteral("/outgoing")) {
        QDir(m_cache).removeRecursively();
        connect(&m_transfers, &Transfers::sent, this, &Sender::clean);
    }

    Sender::~Sender() {
        for (const Packing& packing : std::as_const(m_packing))
            packing.tar->kill();
        QDir(m_cache).removeRecursively();
    }

    QStringList Sender::checked(const QStringList& paths) {
        if (paths.isEmpty() || paths.size() > kMaxItems)
            return {};
        for (const QString& path : paths) {
            const QFileInfo item(path);
            if (!item.isAbsolute() || path.contains(QChar(0)) || !item.isReadable() || !(item.isFile() || (item.isDir() && !item.isRoot())))
                return {};
        }
        return paths;
    }

    void Sender::send(const QString& device, const QStringList& paths, Engine::Done done) {
        if (checked(paths).isEmpty())
            return done(QStringLiteral("invalid"));
        const Device* known = m_engine.device(device);
        if (!known || !known->reachable)
            return done(QStringLiteral("unknown"));
        Packing packing;
        packing.device = device;
        for (const QString& path : paths)
            (QFileInfo(path).isDir() ? packing.folders : packing.ready).append(QDir::cleanPath(path));
        if (packing.folders.isEmpty())
            return m_engine.shareFiles(device, packing.ready, done);
        const QString key = QStringLiteral("packing-%1").arg(++m_next);
        packing.into      = m_cache + QLatin1Char('/') + QString::number(m_next);
        if (!QDir().mkpath(packing.into) || QStandardPaths::findExecutable(QStringLiteral("bsdtar")).isEmpty())
            return done(QStringLiteral("failed"));
        QFile::setPermissions(m_cache, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        packing.tar = new QProcess(this);
        connect(packing.tar, &QProcess::finished, this, [this, key](int code, QProcess::ExitStatus status) {
            if (!m_packing.contains(key))
                return; // stopped
            if (code != 0 || status != QProcess::NormalExit) {
                log(QStringLiteral("a folder could not be packed"));
                const Device* to = m_engine.device(m_packing[key].device);
                m_notices.say(tr("Nothing was sent to “%1”").arg(to ? to->name : QString()), tr("A folder could not be packed. There may not be enough space on this computer."));
                return drop(key);
            }
            pack(key);
        });
        m_packing.insert(key, packing);
        done({});
        pack(key);
    }

    // One folder after the other; then everything goes at once.
    void Sender::pack(const QString& key) {
        Packing& packing = m_packing[key];
        if (packing.folders.isEmpty()) {
            const QString     device = packing.device, name = m_engine.device(device) ? m_engine.device(device)->name : QString();
            const QStringList files  = packing.ready;
            const QString     folder = packing.into;
            m_made.append({folder, QDeadlineTimer::current().deadline()});
            packing.tar->deleteLater();
            m_packing.remove(key);
            m_activities.end(key);
            m_engine.shareFiles(device, files, [this, name, folder](const QString& error) {
                if (error.isEmpty())
                    // A small one ends before the engine reports it: looked at once more, long after it would have begun.
                    return QTimer::singleShot(m_leftoversMs, Qt::PreciseTimer, this, &Sender::clean);
                m_notices.say(tr("Nothing was sent to “%1”").arg(name), tr("It is not connected any more."));
                m_made.removeIf([&folder](const Made& made) { return made.folder == folder; });
                QDir(folder).removeRecursively();
            });
            return;
        }
        const QFileInfo folder(packing.folders.takeFirst());
        QString         archive = packing.into + QLatin1Char('/') + folder.fileName() + QStringLiteral(".zip");
        for (int n = 2; QFileInfo::exists(archive); ++n)
            archive = packing.into + QStringLiteral("/%1 %2.zip").arg(folder.fileName()).arg(n);
        packing.ready.append(archive);
        const Device* to = m_engine.device(packing.device);
        Activity      activity;
        activity.kind     = QStringLiteral("progress");
        activity.title    = tr("Packing “%1”").arg(cleanText(folder.fileName(), 40));
        activity.subtitle = to ? tr("To send to “%1”").arg(to->name) : QString();
        activity.actions  = {{QStringLiteral("stop"), tr("Stop")}};
        m_activities.set(key, activity);
        // "./" keeps a name that begins with "@" or "-" a name (ArchiveLogic, ADR-0029); it is taken off inside the archive.
        packing.tar->start(QStringLiteral("bsdtar"), {QStringLiteral("--format"), QStringLiteral("zip"), QStringLiteral("-s"), QStringLiteral(",^\\./,,S"), QStringLiteral("-cf"), archive,
                                                      QStringLiteral("-C"), folder.path(), QStringLiteral("--"), QStringLiteral("./") + folder.fileName()});
    }

    void Sender::stop(const QString& key) {
        if (m_packing.contains(key))
            drop(key);
    }

    void Sender::drop(const QString& key) {
        const Packing packing = m_packing.take(key);
        packing.tar->disconnect(this);
        packing.tar->kill();
        packing.tar->waitForFinished(1000);
        packing.tar->deleteLater();
        QDir(packing.into).removeRecursively();
        m_activities.end(key);
    }

    void Sender::clean() {
        if (m_transfers.sending())
            return;
        // One that was handed over just now may not have begun: what ended was something else.
        const qint64 now = QDeadlineTimer::current().deadline();
        m_made.removeIf([this, now](const Made& made) { return now - made.at >= m_leftoversMs && (QDir(made.folder).removeRecursively(), true); });
    }

} // namespace gf::connect
