#pragma once

// One phone's notification service while it is connected (AlertProtocol.h). BlueZ gives two private channels (AcquireNotify): the
// usual subscription would put the text of every notification in signals of the system bus, where any program of this computer reads
// them (R12). A phone says nothing before its owner allowed it there, and does not say so: the channels are then opened again, less
// and less often.

#include "AlertProtocol.h"
#include "Bluetooth.h"

#include <QObject>
#include <QSocketNotifier>
#include <QTimer>

#include <functional>
#include <memory>

namespace gf::connect {

    class AlertSession : public QObject {
        Q_OBJECT

      public:
        AlertSession(const QDBusConnection& systemBus, const QString& owner, const Bluetooth::Phone& phone, QObject* parent = nullptr);
        ~AlertSession() override;

        const Bluetooth::Phone& phone() const { return m_phone; }
        // It has said something: its owner allows it.
        bool live() const { return m_live; }
        // `on`: somebody waits in front of the screen, it is tried again often.
        void hurry(bool on);
        // `done` gets "" or an error.
        void act(quint32 id, bool positive, const std::function<void(const QString& error)>& done);

        static constexpr int kFirstRetryMs = 4000;
        static constexpr int kLastRetryMs  = 600000;
        static constexpr int kAnswerMs     = 5000;
        static constexpr int kMaxWaiting   = 256;
        static constexpr int kMaxApps      = 256;

      signals:
        void heard(); // once
        // A notification that came or changed, with its texts and the name of its app ("" when the phone does not give it).
        void came(const alerts::Event& event, const alerts::Texts& texts, const QString& app);
        void gone(quint32 id);

      private:
        // One of the two channels.
        struct Channel {
            int                              fd = -1;
            std::unique_ptr<QSocketNotifier> notifier;

            void close();
        };
        struct Wanted {
            alerts::Event                event;
            std::optional<alerts::Texts> texts; // then only the app's name is missing
        };

        void open();
        void acquire(const QString& characteristic, Channel& channel, void (AlertSession::*read)(const QByteArray&), const std::function<void()>& then);
        void release();
        void retry();
        void readSource(const QByteArray& packet);
        void readData(const QByteArray& packet);
        void next();
        void finish(); // the first of the queue is over
        void write(const QByteArray& bytes, const std::function<void(const QString&)>& done);

        QDBusConnection               m_bus;
        QString                       m_owner;
        Bluetooth::Phone              m_phone;
        Channel                       m_source;
        Channel                       m_data;
        bool                          m_live = false;
        bool                          m_hurried = false;
        int                           m_retryMs = kFirstRetryMs;
        int                           m_opening = 0; // what BlueZ has not answered yet
        QTimer                        m_retry;
        QTimer                        m_late;
        QList<Wanted>                 m_queue; // the first is being asked while m_answer is there
        std::optional<alerts::Answer> m_answer;
        quint64                       m_question = 0;
        QHash<QString, QString>       m_apps;
    };

} // namespace gf::connect
