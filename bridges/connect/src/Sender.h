#pragma once

// Sends files and folders to a device (CN-9). A folder goes as one zip archive, made in the cache folder and removed once nothing is
// being sent: the engine sends files only.

#include "Activities.h"
#include "Engine.h"
#include "Notices.h"
#include "Transfers.h"

#include <QProcess>

namespace gf::connect {

    class Sender : public QObject {
        Q_OBJECT

      public:
        // `cacheHome`: where the archives are made ($XDG_CACHE_HOME/grassfield/connect); its leftovers go first.
        Sender(Engine& engine, Notices& notices, Activities& activities, Transfers& transfers, const QString& cacheHome, QObject* parent = nullptr);
        ~Sender() override;

        static constexpr int kMaxItems    = 500;
        static constexpr int kLeftoversMs = 60000;
        // The paths as given when each one can be sent (an absolute path to a readable file or folder), else nothing.
        static QStringList checked(const QStringList& paths);

        // `done` tells when the engine has taken them, or a folder began to be packed: "invalid" for paths that cannot be sent.
        void send(const QString& device, const QStringList& paths, Engine::Done done);
        void stop(const QString& key);

      private:
        struct Packing {
            QString     device;
            QStringList ready;   // files, and the archives made
            QStringList folders; // still to pack
            QString     into;
            QProcess*   tar = nullptr;
        };
        void pack(const QString& key);
        void drop(const QString& key);
        void clean();

        Engine&                 m_engine;
        Notices&                m_notices;
        Activities&             m_activities;
        Transfers&              m_transfers;
        QString                 m_cache;
        QHash<QString, Packing> m_packing;
        QStringList             m_made; // folders of archives handed to the engine
        int                     m_next = 0;
    };

} // namespace gf::connect
