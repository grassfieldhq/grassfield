#pragma once

// After a wake or a change of network the engine is asked to look again (docs/specs/connect.md, Fluidity), from logind's and
// NetworkManager's signals: nothing polls. Without a system bus nothing happens, and the engine's own checks remain.

#include <QDBusConnection>
#include <QObject>
#include <QTimer>

#include <functional>

namespace gf::connect {

    class Wake : public QObject {
        Q_OBJECT

      public:
        explicit Wake(std::function<void()> look, QObject* parent = nullptr) : QObject(parent) {
            // The network is up a moment after either signal, and NetworkManager sends several.
            m_settle.setSingleShot(true);
            m_settle.setInterval(kSettleMs);
            connect(&m_settle, &QTimer::timeout, this, std::move(look));
        }

        void follow(QDBusConnection bus) {
            bus.connect(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"),
                        QStringLiteral("PrepareForSleep"), this, SLOT(onSleep(bool)));
            bus.connect(QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"), QStringLiteral("org.freedesktop.NetworkManager"),
                        QStringLiteral("StateChanged"), this, SLOT(onNetwork(uint)));
        }

      public slots:
        void onSleep(bool starting) {
            if (!starting)
                m_settle.start();
        }
        void onNetwork(uint state) {
            // NM_STATE_CONNECTED_LOCAL and above: a home network without the internet is enough.
            if (state >= 50)
                m_settle.start();
        }

      private:
        static constexpr int kSettleMs = 1500;
        QTimer               m_settle;
    };

} // namespace gf::connect
