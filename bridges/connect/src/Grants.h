#pragma once

// The permissions Grassfield keeps itself, since the engine's own file says "closed" whenever the session is locked (Policy.h,
// kept), and what the phones known over Bluetooth may, by their address: ~/.config/grassfield/connect.json,
// {"version": 1, "granted": {"<device>": ["clipboard"]}, "withoutCalls": ["AA:BB:CC:DD:EE:FF"], "alerts": ["AA:BB:CC:DD:EE:FF"]}, 0600.

#include <QMap>
#include <QString>
#include <QStringList>

namespace gf::connect {

    class Grants {
      public:
        // `configHome`: $XDG_CONFIG_HOME or ~/.config.
        explicit Grants(const QString& configHome);

        QStringList of(const QString& device) const { return m_now.granted.value(device); }
        // False when it cannot be written: nothing changed then.
        bool set(const QString& device, const QString& permission, bool on);
        bool forget(const QString& device);
        // A phone connected over Bluetooth, which the person did in Bluetooth settings: its calls show here until they say otherwise.
        bool calls(const QString& address) const { return !m_now.withoutCalls.contains(address); }
        bool setCalls(const QString& address, bool on);

        // Its notifications come over Bluetooth, without an app on it: only once the person asked for it.
        const QStringList& alerts() const { return m_now.alerts; }
        bool               setAlerts(const QString& address, bool on);

        // The phones remembered for each: the oldest leaves.
        static constexpr int kMaxPhones = 64;

      private:
        struct Said {
            QMap<QString, QStringList> granted;
            QStringList                withoutCalls;
            QStringList                alerts;

            bool operator==(const Said&) const = default;
        };

        bool save(const Said& next);

        QString m_path;
        Said    m_now;
    };

} // namespace gf::connect
