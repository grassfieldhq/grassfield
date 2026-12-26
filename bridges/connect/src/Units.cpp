#include "Units.h"

#include "Log.h"

#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDeadlineTimer>

#include <utility>

namespace gf::connect {

    namespace {
        const QString kName = QStringLiteral("org.bluez.obex");
        const QString kBus  = QStringLiteral("org.freedesktop.DBus");
        const QString kPath = QStringLiteral("/org/freedesktop/DBus");
    }

    Obex::Obex(const QDBusConnection& sessionBus, Units units, QObject* parent) : QObject(parent), m_units(std::move(units)) {
        QDBusConnection bus = sessionBus;
        bus.connect(kBus, kPath, kBus, QStringLiteral("NameOwnerChanged"), {kName}, QString(), this, SLOT(onOwner(QString, QString, QString)));
        // Without starting it: its own activation would offer this computer's files to every paired device.
        QDBusMessage ask = QDBusMessage::createMethodCall(kBus, kPath, kBus, QStringLiteral("GetNameOwner"));
        ask.setArguments({kName});
        auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(ask), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            watcher->deleteLater();
            const QDBusPendingReply<QString> reply = *watcher;
            if (!m_known)
                onOwner(kName, {}, reply.isError() ? QString() : reply.value());
        });
    }

    void Obex::onOwner(const QString&, const QString&, const QString& now) {
        const bool first = !std::exchange(m_known, true);
        if (now == m_owner && !first)
            return;
        m_owner = now;
        // The person's own has gone; ours is started again by systemd.
        if (m_wanted && !m_ours && m_owner.isEmpty()) {
            m_ours = true;
            m_units(kUnit, QStringLiteral("StartUnit"));
        }
        emit changed();
    }

    void Obex::want(bool on) {
        if (on == m_wanted)
            return;
        m_wanted = on;
        if (on && m_known && m_owner.isEmpty() && !m_ours) {
            m_ours = true;
            m_units(kUnit, QStringLiteral("StartUnit"));
        } else if (!on && std::exchange(m_ours, false)) {
            m_units(kUnit, QStringLiteral("StopUnit"));
        }
    }

    HandsFree::HandsFree(Bluetooth& bluetooth, Units units, QObject* parent) : QObject(parent), m_bluetooth(bluetooth), m_units(std::move(units)) {
        m_wait.setSingleShot(true);
        m_wait.setInterval(kAgainMs);
        connect(&m_wait, &QTimer::timeout, this, &HandsFree::review);
        connect(&m_bluetooth, &Bluetooth::changed, this, &HandsFree::review);
    }

    void HandsFree::want(bool on) {
        if (on == m_wanted)
            return;
        m_wanted = on;
        m_tried  = 0;
        if (!on) {
            m_wait.stop();
            if (std::exchange(m_ours, false))
                m_units(kUnit, QStringLiteral("StopUnit"));
        }
        review();
    }

    void HandsFree::review() {
        if (m_owner != m_bluetooth.owner()) {
            m_owner = m_bluetooth.owner();
            m_tried = 0;
        }
        const quint32 now  = m_bluetooth.adapterClass();
        const bool    ours = (now & kClassMask) == kClass;
        // 0: the adapter is off, or did not say it. Once on it is a new start, and so is a kind that is lost after it stayed: the tries are
        // counted for a bluetoothd that does not keep it.
        const qint64 clock = QDeadlineTimer::current().deadline();
        if (now == 0 || (!ours && m_since > 0 && clock - m_since >= m_heldMs))
            m_tried = 0;
        m_since = !ours ? 0 : m_since > 0 ? m_since : clock;
        if (!m_wanted || now == 0 || ours || m_wait.isActive() || m_tried >= kTries)
            return;
        if (++m_tried == kTries)
            log(QStringLiteral("this computer's Bluetooth does not keep the kind an iPhone gives its messages to"));
        m_ours = true;
        m_wait.start();
        m_units(kUnit, QStringLiteral("RestartUnit"));
    }

} // namespace gf::connect
