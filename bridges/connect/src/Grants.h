#pragma once

// The permissions Grassfield keeps itself, since the engine's own file says "closed" whenever the session is locked (Policy.h,
// whileUnlocked), and the phones whose calls stay on them, known by their Bluetooth address: ~/.config/grassfield/connect.json,
// {"version": 1, "granted": {"<device>": ["clipboard"]}, "withoutCalls": ["AA:BB:CC:DD:EE:FF"]}, 0600.

#include <QMap>
#include <QString>
#include <QStringList>

namespace gf::connect {

    class Grants {
      public:
        // `configHome`: $XDG_CONFIG_HOME or ~/.config.
        explicit Grants(const QString& configHome);

        QStringList of(const QString& device) const { return m_granted.value(device); }
        // False when it cannot be written: nothing changed then.
        bool set(const QString& device, const QString& permission, bool on);
        bool forget(const QString& device);
        // A phone connected over Bluetooth, which the person did in Bluetooth settings: its calls show here until they say otherwise.
        bool calls(const QString& address) const { return !m_withoutCalls.contains(address); }
        bool setCalls(const QString& address, bool on);

        static constexpr int kMaxWithoutCalls = 64;

      private:
        bool save(const QMap<QString, QStringList>& granted, const QStringList& withoutCalls);

        QString                    m_path;
        QMap<QString, QStringList> m_granted;
        QStringList                m_withoutCalls;
    };

} // namespace gf::connect
