#pragma once

// A phone's own files (ADR-0093 lot C6, CN-18). The engine mounts them with sshfs in the session's runtime folder and says so as soon as it
// has *started* that; here they are open once the system's table of mounts has them. Nothing is mounted until the person asks.

#include "Engine.h"

#include <QTimer>

namespace gf::connect {

    class Folders : public QObject {
        Q_OBJECT

      public:
        struct Folder {
            QString name;
            QString path;
        };
        enum class State { Closed, Opening, Open };

        // `runtime`: $XDG_RUNTIME_DIR, where the engine mounts; `mounts`: the table of mounts (/proc/self/mountinfo).
        Folders(Engine& engine, const QString& runtime, const QString& mounts, QObject* parent = nullptr);

        State         state(const QString& id) const;
        // While they are open: at least one, the first is where to start.
        QList<Folder> folders(const QString& id) const;

        // "" once they can be read, "unknown", or "failed": the phone did not answer, or its owner has not allowed it there.
        void open(const QString& id, Engine::Done done);
        void close(const QString& id, Engine::Done done);

        static constexpr int kLookMs     = 200;
        static constexpr int kPatienceMs = 15000; // the engine gives up after 10 s
        static constexpr int kMaxFolders = 16;

        // The names and paths the engine gives, checked: a path outside of `mount` is left out. Pure.
        static QList<Folder> foldersOf(const QVariantMap& directories, const QString& mount);
        // Whether sshfs is mounted there, from the text of the table. Pure.
        static bool mountedAt(const QByteArray& table, const QString& path);

      signals:
        void changed();

      private slots:
        void onUnmounted(const QDBusMessage& message);

      private:
        struct Phone {
            State               state = State::Closed;
            QList<Folder>       folders;
            QList<Engine::Done> waiting;
            qint64              since = 0;
        };
        QString mountOf(const QString& id) const { return m_runtime + QLatin1Char('/') + id; }
        void    look();
        void    settle(const QString& id, State state, const QString& error);

        Engine&               m_engine;
        QString               m_runtime;
        QString               m_mounts;
        QHash<QString, Phone> m_phones;
        QTimer                m_look;
    };

} // namespace gf::connect
