#pragma once

// The permissions Grassfield keeps itself, since the engine's own file says "closed" whenever the session is locked (Policy.h,
// whileUnlocked): ~/.config/grassfield/connect.json, {"version": 1, "granted": {"<device>": ["clipboard"]}}, 0600.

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

      private:
        bool save(const QMap<QString, QStringList>& granted);

        QString                    m_path;
        QMap<QString, QStringList> m_granted;
    };

} // namespace gf::connect
